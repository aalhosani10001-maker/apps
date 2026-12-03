// البث الحقيقي إلى أبل تي في (مثل إنفيوز):
// المحرك الداخلي يرسم الصورة بنفسه فلا يعرف نظام البث عنها شيئاً وينقل الصوت فقط.
// لذلك عند اختيار جهاز بث: نعيد تغليف الفيلم أثناء التشغيل (بدون إعادة ترميز) إلى مقاطع بث قياسية،
// ونقدّمها من خادم صغير داخل التطبيق على شبكة البيت، ونسلّمها لمشغّل أبل الذي ينقل الصورة والصوت للتلفزيون.
#import "CN.h"
#import <libavformat/avformat.h>
#import <libavutil/avutil.h>
#import <libavcodec/avcodec.h>
#import <stdatomic.h>
#import <sys/socket.h>
#import <netinet/in.h>
#import <arpa/inet.h>
#import <ifaddrs.h>
#import <net/if.h>

#pragma mark - إعادة التغليف

@interface CNRemux : NSObject
@property (nonatomic, copy) NSString *src, *dir, *err;
@property (nonatomic) double start, startAbs, produced, total;
@property (nonatomic) int preferAudio;
@property (atomic) BOOL done, failed, ready, ended, initDone;
@property (nonatomic, strong) NSMutableArray *segs;
- (void)run;
- (void)cancel;
@end

@implementation CNRemux {
    atomic_int _cancel;
}
- (void)cancel { atomic_store(&_cancel, 1); }

static int cnInterrupt(void *opaque) { return atomic_load((atomic_int *)opaque); }

static BOOL cnAudioOK(enum AVCodecID c) {
    return c == AV_CODEC_ID_AAC || c == AV_CODEC_ID_AC3 || c == AV_CODEC_ID_EAC3 || c == AV_CODEC_ID_MP3 || c == AV_CODEC_ID_ALAC;
}

- (void)fail:(NSString *)m { self.err = m; self.failed = YES; CNLog(@"remux fail: %@", m); }

static int cnWritePacket(void *opaque, const uint8_t *buf, int size) {
    [(__bridge NSMutableData *)opaque appendBytes:buf length:(NSUInteger)size];
    return size;
}

// يقفل المقطع الحالي ويحفظه، وأول مرة يفصل جزء التعريف (قبل أول moof) في ملف مستقل
- (BOOL)cutSegment:(AVFormatContext *)oc data:(NSMutableData *)out at:(double)sec from:(double)from {
    if (av_write_frame(oc, NULL) < 0) { [self fail:L(@"توقف تجهيز البث بسبب خطأ في الملف.")]; return NO; }
    avio_flush(oc->pb);
    NSData *d = [out copy];
    out.length = 0;
    if (!d.length) return YES;
    if (!self.initDone) {
        const uint8_t *b = d.bytes; NSUInteger off = 0, cut = NSNotFound;
        NSMutableString *boxes = [NSMutableString string];
        while (off + 8 <= d.length) {
            uint32_t sz = (uint32_t)b[off] << 24 | (uint32_t)b[off + 1] << 16 | (uint32_t)b[off + 2] << 8 | b[off + 3];
            [boxes appendFormat:@"%.4s(%u) ", (const char *)(b + off + 4), sz];
            if (!memcmp(b + off + 4, "moof", 4) || !memcmp(b + off + 4, "styp", 4)) { cut = off; break; }
            if (sz < 8) break;
            off += sz;
        }
        CNLog(@"first flush %lu bytes: %@", (unsigned long)d.length, boxes);
        if (cut == 0) { [self fail:L(@"تعذّر تجهيز بداية البث.")]; return NO; }
        if (cut == NSNotFound) {
            // مع تأخير جزء التعريف: أول قفل يكتب التعريف فقط، والعينات تُكتب في القفل التالي
            [d writeToFile:[self.dir stringByAppendingPathComponent:@"init.mp4"] atomically:YES];
            self.initDone = YES;
            CNLog(@"init %lu bytes, flushing first fragment", (unsigned long)d.length);
            if (av_write_frame(oc, NULL) < 0) { [self fail:L(@"توقف تجهيز البث بسبب خطأ في الملف.")]; return NO; }
            avio_flush(oc->pb);
            d = [out copy];
            out.length = 0;
            if (!d.length) { [self fail:L(@"تعذّر تجهيز بداية البث.")]; return NO; }
        } else {
            [[d subdataWithRange:NSMakeRange(0, cut)] writeToFile:[self.dir stringByAppendingPathComponent:@"init.mp4"] atomically:YES];
            d = [d subdataWithRange:NSMakeRange(cut, d.length - cut)];
            self.initDone = YES;
        }
    }
    NSString *name = [NSString stringWithFormat:@"s%lu.m4s", (unsigned long)self.segs.count];
    [d writeToFile:[self.dir stringByAppendingPathComponent:name] atomically:YES];
    [self.segs addObject:@[name, @(MAX(0.1, sec - from))]];
    [self writePlaylist];
    return YES;
}

- (void)writePlaylist {
    NSMutableString *m = [NSMutableString stringWithString:@"#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:15\n#EXT-X-MEDIA-SEQUENCE:0\n#EXT-X-PLAYLIST-TYPE:EVENT\n#EXT-X-INDEPENDENT-SEGMENTS\n#EXT-X-START:TIME-OFFSET=0,PRECISE=YES\n#EXT-X-MAP:URI=\"init.mp4\"\n"];
    for (NSArray *s in self.segs) [m appendFormat:@"#EXTINF:%.3f,\n%@\n", [s[1] doubleValue], s[0]];
    if (self.ended) [m appendString:@"#EXT-X-ENDLIST\n"];
    [m writeToFile:[self.dir stringByAppendingPathComponent:@"v.m3u8"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

- (void)run {
    AVFormatContext *ic = NULL, *oc = NULL;
    AVPacket *pkt = av_packet_alloc();
    AVDictionary *in = NULL, *mo = NULL;
    int vIn = -1, aIn = -1;
    int map[2] = {0, 1};
    int64_t base[2] = {AV_NOPTS_VALUE, AV_NOPTS_VALUE};
    double baseSec = -1;
    enum AVCodecID vc = AV_CODEC_ID_NONE;
    double t0 = 0;
    NSMutableData *out = nil;
    uint8_t *iobuf = NULL;
    double segStart = 0, lastSec = 0;
    int64_t lastDts[2] = {INT64_MIN, INT64_MIN};
    BOOL wroteAny = NO;
    atomic_store(&_cancel, 0);
    self.segs = [NSMutableArray array];

    av_dict_set(&in, "user_agent", "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1", 0);
    ic = avformat_alloc_context();
    ic->interrupt_callback.callback = cnInterrupt;
    ic->interrupt_callback.opaque = &_cancel;
    if (avformat_open_input(&ic, self.src.UTF8String, NULL, &in) < 0) { ic = NULL; [self fail:L(@"تعذّر فتح ملف الفيلم للبث.")]; goto end; }
    if (avformat_find_stream_info(ic, NULL) < 0) { [self fail:L(@"تعذّر قراءة معلومات الملف.")]; goto end; }

    vIn = av_find_best_stream(ic, AVMEDIA_TYPE_VIDEO, -1, -1, NULL, 0);
    if (vIn < 0) { [self fail:L(@"لا توجد صورة في هذا الملف.")]; goto end; }
    vc = ic->streams[vIn]->codecpar->codec_id;
    if (vc != AV_CODEC_ID_H264 && vc != AV_CODEC_ID_HEVC) {
        [self fail:[NSString stringWithFormat:L(@"نوع الصورة في هذا الملف (%s) لا يدعمه أبل تي في. استخدم «انعكاس الشاشة» من مركز التحكم."), avcodec_get_name(vc)]]; goto end;
    }
    // الصوت: نفس المسار المختار في المشغّل إن كان مدعوماً، وإلا أول مسار مدعوم
    if (self.preferAudio >= 0 && self.preferAudio < (int)ic->nb_streams && ic->streams[self.preferAudio]->codecpar->codec_type == AVMEDIA_TYPE_AUDIO && cnAudioOK(ic->streams[self.preferAudio]->codecpar->codec_id)) aIn = self.preferAudio;
    if (aIn < 0) {
        int best = av_find_best_stream(ic, AVMEDIA_TYPE_AUDIO, -1, vIn, NULL, 0);
        if (best >= 0 && cnAudioOK(ic->streams[best]->codecpar->codec_id)) aIn = best;
    }
    if (aIn < 0) for (unsigned i = 0; i < ic->nb_streams; i++) {
        AVCodecParameters *p = ic->streams[i]->codecpar;
        if (p->codec_type == AVMEDIA_TYPE_AUDIO && cnAudioOK(p->codec_id)) { aIn = i; break; }
    }
    if (aIn < 0) {
        BOOL any = NO; enum AVCodecID ac = AV_CODEC_ID_NONE;
        for (unsigned i = 0; i < ic->nb_streams; i++) if (ic->streams[i]->codecpar->codec_type == AVMEDIA_TYPE_AUDIO) { any = YES; ac = ic->streams[i]->codecpar->codec_id; break; }
        if (any) { [self fail:[NSString stringWithFormat:L(@"نوع الصوت في هذا الملف (%s) لا يدعمه أبل تي في. استخدم «انعكاس الشاشة» من مركز التحكم."), avcodec_get_name(ac)]]; goto end; }
    }
    self.total = ic->duration > 0 ? ic->duration / (double)AV_TIME_BASE : 0;
    t0 = ic->start_time != AV_NOPTS_VALUE ? ic->start_time / (double)AV_TIME_BASE : 0;
    if (self.start > 1) av_seek_frame(ic, -1, (int64_t)((self.start + t0) * AV_TIME_BASE), AVSEEK_FLAG_BACKWARD);

    if (avformat_alloc_output_context2(&oc, NULL, "mp4", NULL) < 0 || !oc) { oc = NULL; [self fail:L(@"أداة تجهيز البث غير متوفرة في هذه النسخة.")]; goto end; }
    out = [NSMutableData data];
    iobuf = av_malloc(65536);
    oc->pb = avio_alloc_context(iobuf, 65536, 1, (__bridge void *)out, NULL, cnWritePacket, NULL);
    int inIdx[2] = {vIn, aIn};
    for (int k = 0; k < 2; k++) {
        if (inIdx[k] < 0) continue;
        AVStream *is = ic->streams[inIdx[k]];
        AVStream *os = avformat_new_stream(oc, NULL);
        avcodec_parameters_copy(os->codecpar, is->codecpar);
        os->codecpar->codec_tag = 0;
        if (k == 0 && vc == AV_CODEC_ID_HEVC) os->codecpar->codec_tag = MKTAG('h', 'v', 'c', '1');
        os->time_base = is->time_base;
        map[k] = os->index;
    }
    // مقاطع بث من نوع الحاويات المجزأة: نقطع يدوياً عند الإطارات المفتاحية كل 6 ثوانٍ تقريباً
    av_dict_set(&mo, "movflags", "frag_custom+delay_moov+default_base_moof+skip_trailer+skip_sidx", 0);
    if (avformat_write_header(oc, &mo) < 0) { [self fail:L(@"تعذّر تجهيز البث لهذا الملف.")]; goto end; }

    while (!atomic_load(&_cancel)) {
        int r = av_read_frame(ic, pkt);
        if (r < 0) break;
        int k = pkt->stream_index == vIn ? 0 : (pkt->stream_index == aIn ? 1 : -1);
        if (k < 0) { av_packet_unref(pkt); continue; }
        AVStream *is = ic->streams[pkt->stream_index];
        if (pkt->dts == AV_NOPTS_VALUE) pkt->dts = pkt->pts;
        if (pkt->pts == AV_NOPTS_VALUE) pkt->pts = pkt->dts;
        // نبدأ من أول إطار مفتاحي للصورة، ونجعل الوقت يبدأ من الصفر
        if (baseSec < 0) {
            if (k != 0 || !(pkt->flags & AV_PKT_FLAG_KEY) || pkt->dts == AV_NOPTS_VALUE) { av_packet_unref(pkt); continue; }
            baseSec = pkt->dts * av_q2d(is->time_base);
            self.startAbs = MAX(0, baseSec - t0);
        }
        if (pkt->dts == AV_NOPTS_VALUE) { av_packet_unref(pkt); continue; }
        if (base[k] == AV_NOPTS_VALUE) base[k] = (int64_t)llround(baseSec / av_q2d(is->time_base));
        double sec = pkt->dts * av_q2d(is->time_base) - baseSec;
        if (sec < 0) { av_packet_unref(pkt); continue; }
        if (k == 0 && (pkt->flags & AV_PKT_FLAG_KEY) && sec - segStart >= 6 && wroteAny) {
            if (![self cutSegment:oc data:out at:sec from:segStart]) { av_packet_unref(pkt); break; }
            segStart = sec;
        }
        pkt->pts -= base[k]; pkt->dts -= base[k];
        AVStream *os = oc->streams[map[k]];
        av_packet_rescale_ts(pkt, is->time_base, os->time_base);
        pkt->stream_index = map[k];
        pkt->pos = -1;
        // الوقت يجب أن يتقدّم دائماً في كل مسار
        if (pkt->dts <= lastDts[k]) { av_packet_unref(pkt); continue; }
        lastDts[k] = pkt->dts;
        if (pkt->pts < pkt->dts) pkt->pts = pkt->dts;
        if (k == 0) self.produced = sec;
        lastSec = MAX(lastSec, sec);
        if (av_write_frame(oc, pkt) < 0) { av_packet_unref(pkt); [self fail:L(@"توقف تجهيز البث بسبب خطأ في الملف.")]; break; }
        wroteAny = YES;
        av_packet_unref(pkt);
    }
    if (!self.failed && !atomic_load(&_cancel) && wroteAny) {
        [self cutSegment:oc data:out at:lastSec + 0.05 from:segStart];
        self.ended = YES;
        [self writePlaylist];
    }
    self.done = YES;
end:
    av_packet_free(&pkt);
    av_dict_free(&in); av_dict_free(&mo);
    if (oc && oc->pb) { av_freep(&oc->pb->buffer); avio_context_free(&oc->pb); }
    if (oc) avformat_free_context(oc);
    if (ic) avformat_close_input(&ic);
    self.done = YES;
}
@end

#pragma mark - الخادم الصغير

@interface CNHTTP : NSObject
@property (nonatomic, copy) NSString *dir;
@property (nonatomic) int sock;
@property (nonatomic) uint16_t port;
@property (nonatomic, strong) dispatch_source_t src;
@property (atomic) BOOL stopped;
@property (atomic) int logged;
@end

@implementation CNHTTP
- (BOOL)start {
    int s = socket(AF_INET, SOCK_STREAM, 0);
    if (s < 0) return NO;
    int one = 1;
    setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    setsockopt(s, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one);
    struct sockaddr_in a = {0};
    a.sin_len = sizeof a; a.sin_family = AF_INET; a.sin_addr.s_addr = htonl(INADDR_ANY); a.sin_port = 0;
    if (bind(s, (struct sockaddr *)&a, sizeof a) < 0 || listen(s, 32) < 0) { close(s); return NO; }
    socklen_t len = sizeof a;
    getsockname(s, (struct sockaddr *)&a, &len);
    self.port = ntohs(a.sin_port);
    self.sock = s;
    dispatch_queue_t q = dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0);
    self.src = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, s, 0, q);
    __weak CNHTTP *weakSelf = self;
    dispatch_source_set_event_handler(self.src, ^{
        int c = accept(s, NULL, NULL);
        if (c < 0) return;
        int one2 = 1; setsockopt(c, SOL_SOCKET, SO_NOSIGPIPE, &one2, sizeof one2);
        dispatch_async(q, ^{ [weakSelf handle:c]; });
    });
    dispatch_source_set_cancel_handler(self.src, ^{ close(s); });
    dispatch_resume(self.src);
    return YES;
}
- (void)stop { self.stopped = YES; if (self.src) dispatch_source_cancel(self.src); self.src = nil; }

static BOOL cnWriteAll(int fd, const void *buf, size_t n) {
    const char *p = buf;
    while (n > 0) { ssize_t w = write(fd, p, n); if (w <= 0) return NO; p += w; n -= (size_t)w; }
    return YES;
}

- (void)handle:(int)c {
    struct timeval tv = {15, 0};
    setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
    NSMutableData *req = [NSMutableData data];
    char buf[4096];
    while (req.length < 16384) {
        ssize_t r = read(c, buf, sizeof buf);
        if (r <= 0) break;
        [req appendBytes:buf length:(NSUInteger)r];
        if (strnstr((const char *)req.bytes, "\r\n\r\n", req.length)) break;
    }
    NSString *head = [[NSString alloc] initWithData:req encoding:NSISOLatin1StringEncoding] ?: @"";
    NSArray *lines = [head componentsSeparatedByString:@"\r\n"];
    NSArray *first = [lines.firstObject componentsSeparatedByString:@" "];
    if (first.count < 2) { close(c); return; }
    BOOL isHead = [first[0] isEqualToString:@"HEAD"];
    NSString *name = [[first[1] componentsSeparatedByString:@"?"].firstObject lastPathComponent];
    long long rs = -1, re = -1;
    for (NSString *l in lines) if ([l.lowercaseString hasPrefix:@"range: bytes="]) {
        NSArray *p = [[l substringFromIndex:13] componentsSeparatedByString:@"-"];
        if (p.count == 2) { rs = [p[0] longLongValue]; re = [p[1] length] ? [p[1] longLongValue] : -1; }
    }
    NSString *path = [self.dir stringByAppendingPathComponent:name];
    if (self.logged++ < 25) CNLog(@"http %@ %@ range %lld", first[0], name, rs);
    NSString *type = [name hasSuffix:@".m3u8"] ? @"application/vnd.apple.mpegurl" : [name hasSuffix:@".vtt"] ? @"text/vtt; charset=utf-8" : @"video/mp4";
    // الملف قد لا يكون جاهزاً بعد: ننتظره قليلاً
    for (int i = 0; i < 100 && !self.stopped && ![NSFileManager.defaultManager fileExistsAtPath:path]; i++) usleep(200000);
    NSData *body = nil;
    if ([name isEqualToString:@"v.m3u8"]) {
        NSString *s = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
        if (s && ![s containsString:@"#EXT-X-START"]) s = [s stringByReplacingOccurrencesOfString:@"#EXTM3U\n" withString:@"#EXTM3U\n#EXT-X-START:TIME-OFFSET=0,PRECISE=YES\n"];
        body = [s dataUsingEncoding:NSUTF8StringEncoding];
    }
    NSFileHandle *fh = body ? nil : [NSFileHandle fileHandleForReadingAtPath:path];
    if (!body && !fh) {
        const char *nf = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
        cnWriteAll(c, nf, strlen(nf)); close(c); return;
    }
    long long size = body ? (long long)body.length : (long long)[fh seekToEndOfFile];
    long long from = 0, to = size - 1;
    BOOL partial = rs >= 0 && rs < size;
    if (partial) { from = rs; if (re >= 0 && re < size) to = re; }
    long long n = MAX(0, to - from + 1);
    NSString *h = [NSString stringWithFormat:@"HTTP/1.1 %@\r\nContent-Type: %@\r\nContent-Length: %lld\r\nAccept-Ranges: bytes\r\n%@Access-Control-Allow-Origin: *\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n",
                   partial ? @"206 Partial Content" : @"200 OK", type, n,
                   partial ? [NSString stringWithFormat:@"Content-Range: bytes %lld-%lld/%lld\r\n", from, to, size] : @""];
    NSData *hd = [h dataUsingEncoding:NSUTF8StringEncoding];
    BOOL ok = cnWriteAll(c, hd.bytes, hd.length);
    if (ok && !isHead) {
        if (body) ok = cnWriteAll(c, (const char *)body.bytes + from, (size_t)n);
        else {
            [fh seekToFileOffset:(unsigned long long)from];
            long long left = n;
            while (ok && left > 0 && !self.stopped) {
                @autoreleasepool {
                    NSData *d = [fh readDataOfLength:(NSUInteger)MIN(left, 256 * 1024)];
                    if (!d.length) break;
                    ok = cnWriteAll(c, d.bytes, d.length);
                    left -= (long long)d.length;
                }
            }
        }
    }
    [fh closeFile];
    close(c);
}
@end

#pragma mark - الترجمة

static NSString *cnVTTTime(double t) {
    if (t < 0) t = 0;
    int ms = (int)llround(t * 1000);
    return [NSString stringWithFormat:@"%02d:%02d:%02d.%03d", ms / 3600000, (ms / 60000) % 60, (ms / 1000) % 60, ms % 1000];
}
static double cnParseTime(NSString *s) {
    s = [[s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] stringByReplacingOccurrencesOfString:@"," withString:@"."];
    NSArray *p = [s componentsSeparatedByString:@":"];
    double v = 0;
    for (NSString *x in p) v = v * 60 + x.doubleValue;
    return v;
}
static NSString *cnReadText(NSString *path) {
    NSData *d = [NSData dataWithContentsOfFile:path];
    if (!d) return nil;
    NSString *s = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
    if (!s) s = [[NSString alloc] initWithData:d encoding:CFStringConvertEncodingToNSStringEncoding(kCFStringEncodingWindowsArabic)];
    if (!s) s = [[NSString alloc] initWithData:d encoding:NSISOLatin1StringEncoding];
    return s;
}

// يحوّل ملف ترجمة (نصي أو بصيغة الويب) إلى ترجمة بث تبدأ من نقطة البداية
static BOOL cnWriteVTT(NSString *src, double offset, double dur, NSString *dir) {
    NSString *s = cnReadText(src);
    if (!s) return NO;
    s = [[s stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];
    if ([s hasPrefix:@"﻿"]) s = [s substringFromIndex:1];
    NSMutableString *out = [NSMutableString stringWithString:@"WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:0,LOCAL:00:00:00.000\n\n"];
    NSRegularExpression *tags = [NSRegularExpression regularExpressionWithPattern:@"</?font[^>]*>|\\{\\\\[^}]*\\}" options:NSRegularExpressionCaseInsensitive error:nil];
    int count = 0;
    for (NSString *block in [s componentsSeparatedByString:@"\n\n"]) {
        NSArray *ls = [block componentsSeparatedByString:@"\n"];
        NSUInteger ti = NSNotFound;
        for (NSUInteger i = 0; i < ls.count; i++) if ([ls[i] containsString:@"-->"]) { ti = i; break; }
        if (ti == NSNotFound) continue;
        NSArray *tt = [ls[ti] componentsSeparatedByString:@"-->"];
        double a = cnParseTime(tt[0]) - offset;
        double b = cnParseTime([[tt[1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] componentsSeparatedByString:@" "].firstObject) - offset;
        if (b <= 0) continue;
        NSString *text = [[ls subarrayWithRange:NSMakeRange(ti + 1, ls.count - ti - 1)] componentsJoinedByString:@"\n"];
        text = [tags stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@""];
        text = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!text.length) continue;
        [out appendFormat:@"%@ --> %@\n%@\n\n", cnVTTTime(a), cnVTTTime(b), text];
        count++;
    }
    if (!count) return NO;
    int d = (int)ceil(MAX(dur, 60));
    NSString *pl = [NSString stringWithFormat:@"#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:%d\n#EXT-X-MEDIA-SEQUENCE:0\n#EXT-X-PLAYLIST-TYPE:VOD\n#EXTINF:%d.000,\nsubs.vtt\n#EXT-X-ENDLIST\n", d, d];
    return [out writeToFile:[dir stringByAppendingPathComponent:@"subs.vtt"] atomically:YES encoding:NSUTF8StringEncoding error:nil]
        && [pl writeToFile:[dir stringByAppendingPathComponent:@"subs.m3u8"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

static NSString *cnWifiIP(void) {
    struct ifaddrs *list = NULL, *i;
    NSString *best = nil, *other = nil;
    if (getifaddrs(&list) != 0) return nil;
    for (i = list; i; i = i->ifa_next) {
        if (!i->ifa_addr || i->ifa_addr->sa_family != AF_INET || (i->ifa_flags & IFF_LOOPBACK) || !(i->ifa_flags & IFF_UP)) continue;
        char b[INET_ADDRSTRLEN];
        inet_ntop(AF_INET, &((struct sockaddr_in *)i->ifa_addr)->sin_addr, b, sizeof b);
        NSString *n = @(i->ifa_name);
        if ([n isEqualToString:@"en0"]) best = @(b);
        else if (!other && ([n hasPrefix:@"en"] || [n hasPrefix:@"bridge"])) other = @(b);
    }
    freeifaddrs(list);
    return best ?: other;
}

#pragma mark - مدير البث

@interface CNAirPlay ()
@property (nonatomic, strong) CNRemux *remux;
@property (nonatomic, strong) CNHTTP *http;
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) id timeObs;
@property (nonatomic, copy) NSString *source, *subtitle, *dir;
@property (nonatomic) double dur, lastAbs;
@property (nonatomic) int audioIndex;
@property (nonatomic) NSInteger session;
@property (nonatomic) BOOL hasSubs, wasExternal, observing;
@end

@implementation CNAirPlay

+ (BOOL)routeIsAirPlay {
    for (AVAudioSessionPortDescription *o in AVAudioSession.sharedInstance.currentRoute.outputs)
        if ([o.portType isEqualToString:AVAudioSessionPortAirPlay]) return YES;
    return NO;
}
+ (NSString *)routeName {
    for (AVAudioSessionPortDescription *o in AVAudioSession.sharedInstance.currentRoute.outputs)
        if ([o.portType isEqualToString:AVAudioSessionPortAirPlay]) return o.portName;
    return nil;
}

- (void)startWithSource:(NSString *)source at:(double)pos duration:(double)dur audioIndex:(int)audio subtitle:(NSString *)sub {
    self.source = source; self.dur = dur; self.audioIndex = audio; self.subtitle = sub;
    self.active = YES;
    [self beginAt:pos];
}

- (void)beginAt:(double)pos {
    [self teardown];
    NSInteger sess = ++self.session;
    self.lastAbs = pos;
    NSString *rootDir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"airplay"];
    [NSFileManager.defaultManager removeItemAtPath:rootDir error:nil];
    self.dir = [rootDir stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    [NSFileManager.defaultManager createDirectoryAtPath:self.dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *ip = cnWifiIP();
    CNLog(@"airplay begin at %.1f ip %@ src %@", pos, ip, self.source.lastPathComponent);
    if (!ip) { [self failWith:L(@"الجوال غير متصل بشبكة واي فاي، والبث يحتاج نفس شبكة التلفزيون.")]; return; }
    self.http = [CNHTTP new]; self.http.dir = self.dir;
    if (![self.http start]) { [self failWith:L(@"تعذّر تشغيل خادم البث داخل التطبيق.")]; return; }
    [self.host airplayStatus:[NSString stringWithFormat:L(@"جارٍ تجهيز البث إلى %@…"), [CNAirPlay routeName] ?: L(@"التلفزيون")] busy:YES];

    CNRemux *rx = [CNRemux new];
    rx.src = self.source; rx.dir = self.dir; rx.start = pos; rx.preferAudio = self.audioIndex; rx.startAbs = pos;
    self.remux = rx;
    NSString *dir = self.dir;
    [NSThread detachNewThreadWithBlock:^{ @autoreleasepool { [rx run]; } }];
    // ننتظر أول مقطعين ثم نسلّم للمشغّل
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *pl = [dir stringByAppendingPathComponent:@"v.m3u8"];
        for (int i = 0; i < 300; i++) {
            if (rx.failed || sess != self.session) break;
            NSString *s = [NSString stringWithContentsOfFile:pl encoding:NSUTF8StringEncoding error:nil];
            NSUInteger n = s ? [s componentsSeparatedByString:@"#EXTINF"].count - 1 : 0;
            if (n >= 2 || (rx.done && n >= 1)) break;
            usleep(100000);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (sess != self.session) return;
            if (rx.failed) { [self failWith:rx.err]; return; }
            CNLog(@"segments ready: start %.2f produced %.1f total %.1f", rx.startAbs, rx.produced, rx.total);
            [self playFromIP:ip];
        });
    });
}

- (void)playFromIP:(NSString *)ip {
    CNRemux *rx = self.remux;
    double remain = (rx.total > 0 ? rx.total : self.dur) - rx.startAbs;
    self.hasSubs = self.subtitle.length && cnWriteVTT(self.subtitle, rx.startAbs, remain, self.dir);
    NSMutableString *m = [NSMutableString stringWithString:@"#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-INDEPENDENT-SEGMENTS\n"];
    if (self.hasSubs) [m appendString:@"#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID=\"subs\",NAME=\"الترجمة\",LANGUAGE=\"ar\",DEFAULT=YES,AUTOSELECT=YES,FORCED=NO,URI=\"subs.m3u8\"\n"];
    [m appendFormat:@"#EXT-X-STREAM-INF:BANDWIDTH=12000000%@\nv.m3u8\n", self.hasSubs ? @",SUBTITLES=\"subs\"" : @""];
    [m writeToFile:[self.dir stringByAppendingPathComponent:@"master.m3u8"] atomically:YES encoding:NSUTF8StringEncoding error:nil];

    NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"http://%@:%u/master.m3u8", ip, self.http.port]];
    CNLog(@"player url %@ subs %d", u, self.hasSubs);
    AVPlayerItem *it = [AVPlayerItem playerItemWithURL:u];
    self.player = [AVPlayer playerWithPlayerItem:it];
    self.player.allowsExternalPlayback = YES;
    self.player.usesExternalPlaybackWhileExternalScreenIsActive = YES;
    [it addObserver:self forKeyPath:@"status" options:0 context:NULL];
    [self.player addObserver:self forKeyPath:@"externalPlaybackActive" options:0 context:NULL];
    [self.player addObserver:self forKeyPath:@"timeControlStatus" options:0 context:NULL];
    self.observing = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(itemEnded:) name:AVPlayerItemDidPlayToEndTimeNotification object:it];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(itemFailed:) name:AVPlayerItemFailedToPlayToEndTimeNotification object:it];
    __weak CNAirPlay *weakSelf = self;
    self.timeObs = [self.player addPeriodicTimeObserverForInterval:CMTimeMake(1, 2) queue:dispatch_get_main_queue() usingBlock:^(CMTime t) { [weakSelf reportTime]; }];
    [self.player play];
    // إذا لم يتحول المشغّل للعرض على جهاز خارجي (مثل سماعة بث)، نرجع للتشغيل على الجوال
    NSInteger sess = self.session;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 12 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (sess == self.session && self.player && !self.player.externalPlaybackActive && !self.wasExternal)
            [self finish:L(@"هذا الجهاز يستقبل الصوت فقط، فبقيت الصورة على الجوال.")];
    });
}

- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.player) return;
        if ([k isEqualToString:@"status"]) {
            AVPlayerItem *it = self.player.currentItem;
            CNLog(@"item status %ld err %@", (long)it.status, it.error);
            if (it.status == AVPlayerItemStatusFailed) { [self failWith:[NSString stringWithFormat:L(@"تعذّر البث: %@"), it.error.localizedDescription ?: @""]]; return; }
            if (it.status == AVPlayerItemStatusReadyToPlay && self.hasSubs) {
                AVMediaSelectionGroup *g = [it.asset mediaSelectionGroupForMediaCharacteristic:AVMediaCharacteristicLegible];
                AVMediaSelectionOption *opt = nil;
                for (AVMediaSelectionOption *x in g.options) if (![x hasMediaCharacteristic:AVMediaCharacteristicContainsOnlyForcedSubtitles]) { opt = x; break; }
                if (g && opt) [it selectMediaOption:opt inMediaSelectionGroup:g];
            }
        } else if ([k isEqualToString:@"externalPlaybackActive"]) {
            CNLog(@"externalPlaybackActive %d", self.player.externalPlaybackActive);
            if (self.player.externalPlaybackActive) {
                self.wasExternal = YES;
                [self.host airplayStatus:[NSString stringWithFormat:L(@"يُعرض الآن على %@"), [CNAirPlay routeName] ?: L(@"التلفزيون")] busy:NO];
            } else if (self.wasExternal) {
                [self finish:nil]; // رجع المستخدم للجوال
            }
        } else if ([k isEqualToString:@"timeControlStatus"]) {
            [self reportTime];
        }
    });
}

- (double)position {
    if (!self.player) return self.lastAbs;
    double t = CMTimeGetSeconds(self.player.currentTime);
    if (!isfinite(t) || t < 0) t = 0;
    return self.remux.startAbs + t;
}

- (void)reportTime {
    if (!self.player) return;
    self.lastAbs = [self position];
    double d = self.remux.total > 0 ? self.remux.total : self.dur;
    BOOL paused = self.player.timeControlStatus == AVPlayerTimeControlStatusPaused;
    [self.host airplayPos:self.lastAbs dur:d paused:paused];
    if (self.wasExternal || self.player.externalPlaybackActive)
        [self.host airplayStatus:self.player.timeControlStatus == AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate ? L(@"جارٍ التحميل على التلفزيون…") : [NSString stringWithFormat:L(@"يُعرض الآن على %@"), [CNAirPlay routeName] ?: L(@"التلفزيون")] busy:self.player.timeControlStatus == AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate];
}

- (void)togglePause {
    if (!self.player) return;
    if (self.player.timeControlStatus == AVPlayerTimeControlStatusPaused) [self.player play]; else [self.player pause];
}
- (void)setPaused:(BOOL)p { if (p) [self.player pause]; else [self.player play]; }

- (void)seekTo:(double)abs {
    double d = self.remux.total > 0 ? self.remux.total : self.dur;
    if (d > 0) abs = MIN(abs, d - 2);
    abs = MAX(0, abs);
    double rel = abs - self.remux.startAbs;
    if (self.player && rel >= 0 && (self.remux.done || rel < self.remux.produced - 8)) {
        [self.player seekToTime:CMTimeMakeWithSeconds(rel, 600) toleranceBefore:kCMTimeZero toleranceAfter:CMTimeMakeWithSeconds(1, 600)];
    } else {
        // خارج الجزء الجاهز: نعيد التجهيز من النقطة الجديدة
        BOOL ext = self.wasExternal;
        [self beginAt:abs];
        self.wasExternal = ext;
    }
}

- (void)itemEnded:(NSNotification *)n {
    if (!self.remux.done) return;
    [self finish:nil];
}
- (void)itemFailed:(NSNotification *)n {
    NSError *e = n.userInfo[AVPlayerItemFailedToPlayToEndTimeErrorKey];
    [self failWith:[NSString stringWithFormat:L(@"توقف البث: %@"), e.localizedDescription ?: @""]];
}

- (void)failWith:(NSString *)msg {
    if (!self.active) return;
    CNLog(@"airplay failed: %@", msg);
    double pos = self.player ? [self position] : self.lastAbs;
    [self teardown];
    self.active = NO;
    [self.host airplayFailed:msg ?: L(@"تعذّر البث.") pos:pos];
}
- (void)finish:(NSString *)note {
    if (!self.active) return;
    CNLog(@"airplay finished: %@", note ?: @"back to phone");
    double pos = self.player ? [self position] : self.lastAbs;
    [self teardown];
    self.active = NO;
    [self.host airplayEnded:pos note:note];
}
- (void)stop { [self finish:nil]; }
- (void)cancel { [self teardown]; self.active = NO; }

- (void)teardown {
    self.session++;
    self.wasExternal = NO;
    if (self.player) {
        if (self.timeObs) [self.player removeTimeObserver:self.timeObs];
        self.timeObs = nil;
        if (self.observing) {
            [self.player.currentItem removeObserver:self forKeyPath:@"status"];
            [self.player removeObserver:self forKeyPath:@"externalPlaybackActive"];
            [self.player removeObserver:self forKeyPath:@"timeControlStatus"];
            self.observing = NO;
        }
        [NSNotificationCenter.defaultCenter removeObserver:self];
        [self.player pause];
        [self.player replaceCurrentItemWithPlayerItem:nil];
        self.player = nil;
    }
    [self.remux cancel];
    [self.http stop];
    self.http = nil;
    CNRemux *rx = self.remux; NSString *dir = self.dir;
    self.remux = nil;
    if (dir) dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        for (int i = 0; i < 100 && rx && !rx.done; i++) usleep(100000);
        [NSFileManager.defaultManager removeItemAtPath:dir error:nil];
    });
}

- (void)dealloc { [self teardown]; }
@end
