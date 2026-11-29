#import "VG.h"
#import <CoreMedia/CoreMedia.h>
#import <AudioToolbox/AudioToolbox.h>

// يحوّل ملف بث (إم بي إي جي تي إس) أو صوت إيه دي تي إس إلى إم بي فور بدون إعادة ترميز

typedef void (^PESBlock)(BOOL video, int64_t pts, int64_t dts, const uint8_t *p, size_t n);

static const int kRates[] = {96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350, 0, 0, 0};

static int64_t readTS(const uint8_t *b) {
    return ((int64_t)(b[0] & 0x0E) << 29) | ((int64_t)b[1] << 22) | ((int64_t)(b[2] & 0xFE) << 14) | ((int64_t)b[3] << 7) | (b[4] >> 1);
}

@interface VGSample : NSObject
@property (nonatomic, strong) NSData *data;
@property (nonatomic) CMTime pts, dts, dur;
@property (nonatomic) BOOL key, video;
@end
@implementation VGSample @end

@implementation TSRemuxer

// يمر على حزم الملف ويجمع كل حزمة صوت أو صورة كاملة
static BOOL walkTS(const uint8_t *p, size_t len, BOOL *hevc, PESBlock cb) {
    size_t off = 0;
    while (off + 376 < len && !(p[off] == 0x47 && p[off + 188] == 0x47)) off++;
    if (off + 188 > len) return NO;
    int pmtPid = -1, vPid = -1, aPid = -1;
    NSMutableData *vBuf = nil, *aBuf = nil;
    void (^flush)(NSMutableData *, BOOL) = ^(NSMutableData *buf, BOOL video) {
        if (buf.length < 9) return;
        const uint8_t *b = buf.bytes;
        if (!(b[0] == 0 && b[1] == 0 && b[2] == 1)) return;
        int flags = b[7], hl = b[8];
        if (9 + hl > (int)buf.length) return;
        int64_t pts = -1, dts = -1;
        if (flags & 0x80) pts = readTS(b + 9);
        if (flags & 0x40) dts = readTS(b + 14); else dts = pts;
        cb(video, pts, dts, b + 9 + hl, buf.length - 9 - hl);
    };
    for (; off + 188 <= len; off += 188) {
        const uint8_t *k = p + off;
        if (k[0] != 0x47) { // فقدان التزامن: ابحث عن البداية التالية
            size_t n = off + 1; while (n + 188 <= len && p[n] != 0x47) n++;
            off = n - 188; continue;
        }
        int pid = ((k[1] & 0x1F) << 8) | k[2];
        BOOL pusi = (k[1] & 0x40) != 0;
        int afc = (k[3] >> 4) & 3;
        int pos = 4;
        if (afc & 2) pos += 1 + k[4];
        if (!(afc & 1) || pos >= 188) continue;
        const uint8_t *pl = k + pos; int plen = 188 - pos;
        if (pid == 0 && pusi) {
            const uint8_t *s = pl + 1 + pl[0];
            int slen = ((s[1] & 0x0F) << 8) | s[2];
            for (int i = 8; i + 4 <= 3 + slen - 4 && i + 4 < plen; i += 4) {
                int prog = (s[i] << 8) | s[i + 1];
                if (prog != 0) { pmtPid = ((s[i + 2] & 0x1F) << 8) | s[i + 3]; break; }
            }
            continue;
        }
        if (pid == pmtPid && pusi && vPid < 0 && aPid < 0) {
            const uint8_t *s = pl + 1 + pl[0];
            int slen = ((s[1] & 0x0F) << 8) | s[2];
            int pil = ((s[10] & 0x0F) << 8) | s[11];
            int end = 3 + slen - 4;
            for (int i = 12 + pil; i + 5 <= end && i + 5 < plen; ) {
                int st = s[i], epid = ((s[i + 1] & 0x1F) << 8) | s[i + 2], eil = ((s[i + 3] & 0x0F) << 8) | s[i + 4];
                if (st == 0x1B && vPid < 0) vPid = epid;
                else if (st == 0x24 || st == 0x27) { if (hevc) *hevc = YES; }
                else if (st == 0x0F && aPid < 0) aPid = epid;
                i += 5 + eil;
            }
            continue;
        }
        if (pid == vPid || pid == aPid) {
            BOOL video = pid == vPid;
            NSMutableData *__strong *buf = video ? &vBuf : &aBuf;
            if (pusi) { if (*buf) flush(*buf, video); *buf = [NSMutableData dataWithCapacity:video ? 65536 : 4096]; }
            if (*buf) [*buf appendBytes:pl length:plen];
        }
    }
    if (vBuf) flush(vBuf, YES);
    if (aBuf) flush(aBuf, NO);
    return vPid >= 0 || aPid >= 0;
}

typedef void (^ADTSBlock)(const uint8_t *raw, size_t n, int sfi, int chan, int obj);
static void walkADTS(const uint8_t *p, size_t n, ADTSBlock cb) {
    size_t i = 0;
    while (i + 7 <= n) {
        if (p[i] == 'I' && i + 10 <= n && p[i + 1] == 'D' && p[i + 2] == '3') {
            size_t sz = ((p[i + 6] & 0x7F) << 21) | ((p[i + 7] & 0x7F) << 14) | ((p[i + 8] & 0x7F) << 7) | (p[i + 9] & 0x7F);
            i += 10 + sz; continue;
        }
        if (!(p[i] == 0xFF && (p[i + 1] & 0xF0) == 0xF0)) { i++; continue; }
        int prot = p[i + 1] & 1, obj = ((p[i + 2] >> 6) & 3) + 1, sfi = (p[i + 2] >> 2) & 0xF;
        int chan = ((p[i + 2] & 1) << 2) | (p[i + 3] >> 6);
        size_t flen = ((p[i + 3] & 3) << 11) | (p[i + 4] << 3) | (p[i + 5] >> 5);
        size_t hl = prot ? 7 : 9;
        if (flen < hl || i + flen > n) break;
        cb(p + i + hl, flen - hl, sfi, chan, obj);
        i += flen;
    }
}

// يحوّل بيانات الصورة من صيغة البث إلى صيغة إم بي فور
static NSData *annexBToAVCC(const uint8_t *p, size_t n, BOOL *key, NSData *__strong *sps, NSData *__strong *pps) {
    NSMutableData *out = [NSMutableData data];
    size_t i = 0, start = SIZE_MAX;
    void (^emit)(size_t, size_t) = ^(size_t s, size_t e) {
        while (e > s && p[e - 1] == 0) e--;
        if (e <= s) return;
        int t = p[s] & 0x1F;
        if (t == 7) { if (!*sps) *sps = [NSData dataWithBytes:p + s length:e - s]; return; }
        if (t == 8) { if (!*pps) *pps = [NSData dataWithBytes:p + s length:e - s]; return; }
        if (t == 9 || t == 12) return;
        if (t == 5) *key = YES;
        uint32_t L = CFSwapInt32HostToBig((uint32_t)(e - s));
        [out appendBytes:&L length:4];
        [out appendBytes:p + s length:e - s];
    };
    while (i + 3 <= n) {
        if (p[i] == 0 && p[i + 1] == 0 && p[i + 2] == 1) {
            if (start != SIZE_MAX) emit(start, i);
            i += 3; start = i;
        } else i++;
    }
    if (start != SIZE_MAX) emit(start, n);
    return out;
}

static CMSampleBufferRef makeSample(VGSample *s, CMFormatDescriptionRef fmt) {
    CMBlockBufferRef bb = NULL;
    size_t n = s.data.length;
    if (CMBlockBufferCreateWithMemoryBlock(NULL, NULL, n, kCFAllocatorDefault, NULL, 0, n, kCMBlockBufferAssureMemoryNowFlag, &bb) != noErr) return NULL;
    CMBlockBufferReplaceDataBytes(s.data.bytes, bb, 0, n);
    CMSampleTimingInfo ti = {s.dur, s.pts, s.dts};
    CMSampleBufferRef sb = NULL;
    CMSampleBufferCreateReady(NULL, bb, fmt, 1, 1, &ti, 1, &n, &sb);
    CFRelease(bb);
    if (sb && s.video && !s.key) {
        CFArrayRef arr = CMSampleBufferGetSampleAttachmentsArray(sb, true);
        if (arr && CFArrayGetCount(arr)) CFDictionarySetValue((CFMutableDictionaryRef)CFArrayGetValueAtIndex(arr, 0), kCMSampleAttachmentKey_NotSync, kCFBooleanTrue);
    }
    return sb;
}

+ (BOOL)remux:(NSString *)inPath to:(NSString *)outPath error:(NSString **)err {
    NSData *file = [NSData dataWithContentsOfFile:inPath options:NSDataReadingMappedIfSafe error:nil];
    if (!file.length) { if (err) *err = @"empty"; return NO; }
    const uint8_t *p = file.bytes; size_t len = file.length;
    BOOL isTS = p[0] == 0x47 || (len > 400 && memchr(p, 0x47, 188) != NULL && !(p[0] == 'I' && p[1] == 'D' && p[2] == '3'));

    // المرور الأول: معرفة صيغة الصورة والصوت وبداية الوقت
    __block NSData *sps = nil, *pps = nil;
    __block int sfi = -1, chan = 2, obj = 2;
    __block int64_t firstV = INT64_MAX, firstA = INT64_MAX;
    __block BOOL hasV = NO, hasA = NO;
    BOOL hevc = NO;
    if (isTS) {
        BOOL ok = walkTS(p, len, &hevc, ^(BOOL video, int64_t pts, int64_t dts, const uint8_t *b, size_t n) {
            if (video) {
                hasV = YES; if (dts >= 0 && dts < firstV) firstV = dts;
                if (!sps || !pps) { BOOL k = NO; NSData *s2 = sps, *p2 = pps; annexBToAVCC(b, n, &k, &s2, &p2); sps = s2; pps = p2; }
            } else {
                hasA = YES; if (pts >= 0 && pts < firstA) firstA = pts;
                if (sfi < 0) walkADTS(b, n, ^(const uint8_t *r, size_t rn, int s, int c, int o) { if (sfi < 0) { sfi = s; chan = c; obj = o; } });
            }
        });
        if (!ok || hevc) { if (err) *err = hevc ? @"hevc" : @"no streams"; return NO; }
    } else {
        walkADTS(p, len, ^(const uint8_t *r, size_t rn, int s, int c, int o) { if (sfi < 0) { sfi = s; chan = c; obj = o; } });
        hasA = sfi >= 0; firstA = 0;
    }
    if (hasV && (!sps || !pps)) hasV = NO;
    if (hasA && (sfi < 0 || !kRates[sfi])) hasA = NO;
    if (!hasV && !hasA) { if (err) *err = @"no formats"; return NO; }

    CMFormatDescriptionRef vfmt = NULL, afmt = NULL;
    if (hasV) {
        const uint8_t *ps[2] = {sps.bytes, pps.bytes}; size_t sz[2] = {sps.length, pps.length};
        if (CMVideoFormatDescriptionCreateFromH264ParameterSets(NULL, 2, ps, sz, 4, &vfmt) != noErr) hasV = NO;
    }
    int rate = hasA ? kRates[sfi] : 0;
    if (hasA) {
        AudioStreamBasicDescription asbd = {0};
        asbd.mSampleRate = rate; asbd.mFormatID = kAudioFormatMPEG4AAC; asbd.mFramesPerPacket = 1024; asbd.mChannelsPerFrame = chan ?: 2;
        uint8_t asc[2] = {(uint8_t)((obj << 3) | (sfi >> 1)), (uint8_t)(((sfi & 1) << 7) | ((chan ?: 2) << 3))};
        if (CMAudioFormatDescriptionCreate(NULL, &asbd, 0, NULL, 2, asc, NULL, &afmt) != noErr) hasA = NO;
    }
    if (!hasV && !hasA) { if (err) *err = @"format"; return NO; }

    [NSFileManager.defaultManager removeItemAtPath:outPath error:nil];
    NSError *we = nil;
    AVAssetWriter *w = [AVAssetWriter assetWriterWithURL:[NSURL fileURLWithPath:outPath] fileType:AVFileTypeMPEG4 error:&we];
    if (!w) { if (err) *err = we.localizedDescription; return NO; }
    w.shouldOptimizeForNetworkUse = YES;
    AVAssetWriterInput *vi = nil, *ai = nil;
    if (hasV) { vi = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:nil sourceFormatHint:vfmt]; vi.expectsMediaDataInRealTime = NO; [w addInput:vi]; }
    if (hasA) { ai = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:nil sourceFormatHint:afmt]; ai.expectsMediaDataInRealTime = NO; [w addInput:ai]; }
    if (![w startWriting]) { if (err) *err = w.error.localizedDescription; return NO; }
    [w startSessionAtSourceTime:kCMTimeZero];

    int64_t base = MIN(hasV ? firstV : INT64_MAX, hasA ? firstA : INT64_MAX);
    if (base == INT64_MAX) base = 0;
    NSMutableArray<VGSample *> *vq = [NSMutableArray array], *aq = [NSMutableArray array];
    __block VGSample *pendV = nil;
    __block BOOL broken = NO;
    __block int64_t lastDts = INT64_MIN, vOffset = 0, step = 3000; // بوحدات ٩٠ ألف
    __block int64_t aCount = 0;
    CMTime audioStart = hasA ? CMTimeMake(MAX(firstA - base, 0), 90000) : kCMTimeZero;

    BOOL (^appendOne)(VGSample *) = ^BOOL(VGSample *s) {
        AVAssetWriterInput *in = s.video ? vi : ai;
        if (!in) return YES;
        NSDate *t0 = NSDate.date;
        while (!in.readyForMoreMediaData) {
            if (w.status != AVAssetWriterStatusWriting || -[t0 timeIntervalSinceNow] > 20) return NO;
            [NSThread sleepForTimeInterval:0.002];
        }
        if (w.status != AVAssetWriterStatusWriting) return NO;
        CMSampleBufferRef sb = makeSample(s, s.video ? vfmt : afmt);
        if (!sb) return YES;
        BOOL ok = NO;
        @try { ok = [in appendSampleBuffer:sb]; } @catch (NSException *e) { ok = NO; }
        CFRelease(sb);
        return ok && w.status == AVAssetWriterStatusWriting;
    };
    void (^drain)(BOOL) = ^(BOOL all) {
        while (!broken) {
            VGSample *n = nil;
            if (vq.count && aq.count) n = CMTimeCompare(vq[0].dts, aq[0].dts) <= 0 ? vq[0] : aq[0];
            else if (all || !hasA || !hasV) n = vq.count ? vq[0] : aq.firstObject;
            if (!n) break;
            [n.video ? vq : aq removeObjectAtIndex:0];
            if (!appendOne(n)) broken = YES;
        }
    };
    // الصوت بتوقيت متصل دائماً حتى لا يرجع الوقت للخلف
    void (^addAudio)(const uint8_t *, size_t) = ^(const uint8_t *b, size_t n) {
        walkADTS(b, n, ^(const uint8_t *r, size_t rn, int s, int c, int o) {
            VGSample *x = [VGSample new]; x.video = NO; x.key = YES;
            x.data = [NSData dataWithBytes:r length:rn];
            CMTime t = CMTimeAdd(audioStart, CMTimeMake(aCount * 1024, rate));
            x.pts = t; x.dts = t; x.dur = CMTimeMake(1024, rate);
            [aq addObject:x]; aCount++;
        });
    };

    if (isTS) {
        walkTS(p, len, NULL, ^(BOOL video, int64_t pts, int64_t dts, const uint8_t *b, size_t n) {
            if (broken) return;
            if (video) {
                if (!hasV || pts < 0) return;
                BOOL key = NO; NSData *s2 = sps, *p2 = pps;
                NSData *avcc = annexBToAVCC(b, n, &key, &s2, &p2);
                if (!avcc.length) return;
                if (dts < 0) dts = pts;
                int64_t d = dts - base + vOffset, pt = pts - base + vOffset;
                // انقطاع في التوقيت (إعلان أو بداية جزء جديد): نكمل من آخر نقطة
                if (lastDts != INT64_MIN && (d <= lastDts || d > lastDts + 90000 * 5)) {
                    int64_t shift = (lastDts + step) - d;
                    vOffset += shift; d += shift; pt += shift;
                }
                if (pt < d) pt = d;
                if (lastDts != INT64_MIN && d - lastDts > 0 && d - lastDts < 90000) step = d - lastDts;
                lastDts = d;
                VGSample *x = [VGSample new]; x.video = YES; x.key = key; x.data = avcc;
                x.pts = CMTimeMake(MAX(pt, 0), 90000); x.dts = CMTimeMake(MAX(d, 0), 90000);
                if (pendV) { pendV.dur = CMTimeSubtract(x.dts, pendV.dts); [vq addObject:pendV]; }
                pendV = x;
            } else if (hasA) addAudio(b, n);
            drain(NO);
        });
    } else {
        addAudio(p, len);
    }
    if (pendV && !broken) { pendV.dur = CMTimeMake(step, 90000); [vq addObject:pendV]; }
    drain(YES);
    if (vfmt) CFRelease(vfmt);
    if (afmt) CFRelease(afmt);
    if (broken || w.status != AVAssetWriterStatusWriting) {
        @try { [w cancelWriting]; } @catch (NSException *e) {}
        if (err) *err = w.error.localizedDescription ?: @"write";
        return NO;
    }
    @try {
        [vi markAsFinished]; [ai markAsFinished];
        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        [w finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(sem); }];
        dispatch_semaphore_wait(sem, DISPATCH_TIME_FOREVER);
    } @catch (NSException *e) { if (err) *err = e.reason; return NO; }
    if (w.status != AVAssetWriterStatusCompleted) { if (err) *err = w.error.localizedDescription ?: @"write"; return NO; }
    return YES;
}

@end
