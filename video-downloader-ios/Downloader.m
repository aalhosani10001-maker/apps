#import "VG.h"
#import <Photos/Photos.h>
#import <CommonCrypto/CommonCryptor.h>
#import <UserNotifications/UserNotifications.h>

@implementation DLJob
- (NSDictionary *)dict {
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    for (NSString *k in @[@"jid", @"title", @"status", @"filePath", @"url", @"referer", @"quality", @"vURL", @"aURL"]) if ([self valueForKey:k]) m[k] = [self valueForKey:k];
    m[@"height"] = @(self.height); m[@"progress"] = @(self.progress); m[@"state"] = @(self.state);
    m[@"bytes"] = @(self.bytes); m[@"total"] = @(self.total); m[@"created"] = @(self.created);
    return m;
}
+ (instancetype)fromDict:(NSDictionary *)d {
    DLJob *j = [DLJob new];
    for (NSString *k in @[@"jid", @"title", @"status", @"filePath", @"url", @"referer", @"quality", @"vURL", @"aURL"]) if ([d[k] isKindOfClass:NSString.class]) [j setValue:d[k] forKey:k];
    j.height = [d[@"height"] intValue]; j.progress = [d[@"progress"] floatValue]; j.state = [d[@"state"] integerValue];
    j.bytes = [d[@"bytes"] doubleValue]; j.total = [d[@"total"] doubleValue]; j.created = [d[@"created"] doubleValue];
    return j;
}
@end
@implementation HLSVariant @end
@implementation QOption @end

@interface HLSSeg : NSObject
@property (nonatomic, copy) NSString *url, *keyURL, *method;
@property (nonatomic, strong) NSData *iv;
@property (nonatomic) long long rangeLen, rangeOff;
@end
@implementation HLSSeg @end

@interface Downloader ()
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSMutableDictionary *keys;
@property (nonatomic, strong) AVAudioPlayer *keepAlive;
@property (nonatomic) UIBackgroundTaskIdentifier bgTask;
@property (nonatomic, strong) NSMutableDictionary *lastPing;
@end

// تشغيل صامت يبقي التطبيق يعمل في الخلفية أثناء التحميل
static NSData *silentWAV(void) {
    int rate = 8000, secs = 2, n = rate * secs;
    NSMutableData *d = [NSMutableData data];
    uint32_t sz = 36 + n * 2; uint16_t pcm = 1, ch = 1, bps = 16, ba = 2; uint32_t r = rate, br = rate * 2, dsz = n * 2, fmt = 16;
    [d appendBytes:"RIFF" length:4]; [d appendBytes:&sz length:4]; [d appendBytes:"WAVEfmt " length:8]; [d appendBytes:&fmt length:4];
    [d appendBytes:&pcm length:2]; [d appendBytes:&ch length:2]; [d appendBytes:&r length:4]; [d appendBytes:&br length:4];
    [d appendBytes:&ba length:2]; [d appendBytes:&bps length:2]; [d appendBytes:"data" length:4]; [d appendBytes:&dsz length:4];
    [d increaseLengthBy:n * 2];
    return d;
}
static NSString *appSupport(void) {
    NSString *p = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"VG"];
    [NSFileManager.defaultManager createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil];
    return p;
}

@implementation Downloader

+ (instancetype)shared {
    static Downloader *d; static dispatch_once_t o;
    dispatch_once(&o, ^{ d = [Downloader new]; });
    return d;
}

// جلسة التحميل: تمر عبر الاتصال الخاص إذا كان مفعّلاً
- (void)buildSession {
    NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration;
    c.HTTPAdditionalHeaders = @{@"User-Agent": VGUserAgent, @"Accept": @"*/*"};
    c.HTTPCookieStorage = NSHTTPCookieStorage.sharedHTTPCookieStorage;
    c.HTTPMaximumConnectionsPerHost = 8;
    c.timeoutIntervalForRequest = 60;
    VGApplyProxyToSession(c);
    NSURLSession *old = self.session;
    self.session = [NSURLSession sessionWithConfiguration:c];
    [old finishTasksAndInvalidate];
}

- (instancetype)init {
    if ((self = [super init])) {
        [self buildSession];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(buildSession) name:VGProxyChanged object:nil];
        self.jobs = [NSMutableArray array];
        self.keys = [NSMutableDictionary dictionary];
        self.lastPing = [NSMutableDictionary dictionary];
        self.bgTask = UIBackgroundTaskInvalid;
        // استرجاع التحميلات من آخر مرة
        NSData *data = [NSData dataWithContentsOfFile:[appSupport() stringByAppendingPathComponent:@"jobs.json"]];
        NSArray *arr = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        for (NSDictionary *x in ([arr isKindOfClass:NSArray.class] ? arr : @[])) {
            if (![x isKindOfClass:NSDictionary.class]) continue;
            DLJob *j = [DLJob fromDict:x];
            if (j.state == 1 || !j.jid) continue;
            if (j.state == 0) { j.state = 4; j.status = L(@"سيكمل تلقائياً…"); }
            [self.jobs addObject:j];
        }
    }
    return self;
}

#pragma mark - أدوات الشبكة

- (void)syncCookies:(void (^)(void))then {
    dispatch_async(dispatch_get_main_queue(), ^{
        [WKWebsiteDataStore.defaultDataStore.httpCookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *cs) {
            for (NSHTTPCookie *c in cs) [NSHTTPCookieStorage.sharedHTTPCookieStorage setCookie:c];
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), then);
        }];
    });
}

- (NSMutableURLRequest *)req:(NSString *)url referer:(NSString *)ref {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    if (ref.length) {
        [r setValue:ref forHTTPHeaderField:@"Referer"];
        NSURL *p = [NSURL URLWithString:ref];
        if (p.scheme && p.host) [r setValue:[NSString stringWithFormat:@"%@://%@", p.scheme, p.host] forHTTPHeaderField:@"Origin"];
    }
    return r;
}

- (NSData *)fetch:(NSString *)url referer:(NSString *)ref range:(NSString *)range response:(NSHTTPURLResponse **)resp {
    for (int attempt = 0; attempt < 3; attempt++) {
        NSMutableURLRequest *r = [self req:url referer:ref];
        if (range) [r setValue:range forHTTPHeaderField:@"Range"];
        __block NSData *out = nil; __block NSHTTPURLResponse *rs = nil;
        dispatch_semaphore_t s = dispatch_semaphore_create(0);
        [[self.session dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *res, NSError *e) {
            rs = (NSHTTPURLResponse *)res;
            if (!e && rs.statusCode < 400) out = d;
            dispatch_semaphore_signal(s);
        }] resume];
        dispatch_semaphore_wait(s, DISPATCH_TIME_FOREVER);
        if (resp) *resp = rs;
        if (out) return out;
        if (rs.statusCode == 403 || rs.statusCode == 404) break;
        [NSThread sleepForTimeInterval:0.6 * (attempt + 1)];
    }
    return nil;
}

- (NSString *)fetchText:(NSString *)url referer:(NSString *)ref {
    NSData *d = [self fetch:url referer:ref range:nil response:nil];
    return d ? ([[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] ?: [[NSString alloc] initWithData:d encoding:NSISOLatin1StringEncoding]) : nil;
}

static NSString *absURL(NSString *u, NSString *base) {
    u = [u stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSURL *r = [NSURL URLWithString:u relativeToURL:[NSURL URLWithString:base]];
    return r.absoluteString ?: u;
}

static NSDictionary *attrs(NSString *line) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    NSRange c = [line rangeOfString:@":"];
    if (c.location == NSNotFound) return d;
    NSString *s = [line substringFromIndex:c.location + 1];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"([A-Z0-9-]+)=(\"[^\"]*\"|[^,]*)" options:0 error:nil];
    for (NSTextCheckingResult *m in [re matchesInString:s options:0 range:NSMakeRange(0, s.length)]) {
        NSString *v = [s substringWithRange:[m rangeAtIndex:2]];
        if ([v hasPrefix:@"\""]) v = [v substringWithRange:NSMakeRange(1, v.length - 2)];
        d[[s substringWithRange:[m rangeAtIndex:1]]] = v;
    }
    return d;
}

static double playlistDuration(NSString *t) {
    double sum = 0;
    for (NSString *l in [t componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet])
        if ([l hasPrefix:@"#EXTINF:"]) sum += [[l substringFromIndex:8] doubleValue];
    return sum;
}

- (NSArray<HLSVariant *> *)parseMaster:(NSString *)t base:(NSString *)base {
    NSArray *lines = [t componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
    NSMutableDictionary *audio = [NSMutableDictionary dictionary];
    for (NSString *l in lines) {
        if (![l hasPrefix:@"#EXT-X-MEDIA:"]) continue;
        NSDictionary *a = attrs(l);
        if (![a[@"TYPE"] isEqualToString:@"AUDIO"] || !a[@"URI"] || !a[@"GROUP-ID"]) continue;
        if (!audio[a[@"GROUP-ID"]] || [a[@"DEFAULT"] isEqualToString:@"YES"]) audio[a[@"GROUP-ID"]] = absURL(a[@"URI"], base);
    }
    NSMutableArray *vs = [NSMutableArray array];
    for (NSUInteger i = 0; i < lines.count; i++) {
        NSString *l = lines[i];
        if (![l hasPrefix:@"#EXT-X-STREAM-INF:"]) continue;
        NSDictionary *a = attrs(l);
        NSString *uri = nil;
        for (NSUInteger j = i + 1; j < lines.count; j++) {
            NSString *n = [lines[j] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (n.length && ![n hasPrefix:@"#"]) { uri = n; break; }
        }
        if (!uri) continue;
        HLSVariant *v = [HLSVariant new];
        v.url = absURL(uri, base);
        v.bandwidth = [a[@"BANDWIDTH"] doubleValue];
        NSArray *res = [a[@"RESOLUTION"] componentsSeparatedByString:@"x"];
        if (res.count == 2) { v.width = [res[0] intValue]; v.height = [res[1] intValue]; }
        if (a[@"AUDIO"]) v.audioURL = audio[a[@"AUDIO"]];
        [vs addObject:v];
    }
    [vs sortUsingComparator:^NSComparisonResult(HLSVariant *x, HLSVariant *y) {
        if (x.height != y.height) return x.height > y.height ? NSOrderedAscending : NSOrderedDescending;
        return x.bandwidth > y.bandwidth ? NSOrderedAscending : NSOrderedDescending;
    }];
    NSMutableArray *uniq = [NSMutableArray array]; NSMutableSet *seen = [NSMutableSet set];
    for (HLSVariant *v in vs) {
        NSNumber *k = @(v.height ?: (int)v.bandwidth);
        if ([seen containsObject:k]) continue;
        [seen addObject:k]; [uniq addObject:v];
    }
    return uniq;
}

#pragma mark - الفحص

- (NSDictionary *)inspectSync:(NSString *)url referer:(NSString *)ref {
    NSHTTPURLResponse *rs = nil;
    NSData *head = [self fetch:url referer:ref range:@"bytes=0-2047" response:&rs];
    if (!head) return @{@"err": [NSString stringWithFormat:L(@"الموقع رفض الوصول للفيديو (رمز %ld). جرّب تشغيل الفيديو في الصفحة أولاً."), (long)rs.statusCode]};
    NSString *start = [[NSString alloc] initWithData:[head subdataWithRange:NSMakeRange(0, MIN(head.length, 64))] encoding:NSISOLatin1StringEncoding] ?: @"";
    NSString *mime = rs.MIMEType.lowercaseString ?: @"";
    if ([start containsString:@"#EXTM3U"] || [mime containsString:@"mpegurl"]) {
        NSString *t = [self fetchText:url referer:ref];
        if (!t) return @{@"err": L(@"تعذّر قراءة قائمة البث.")};
        if ([t containsString:@"#EXT-X-STREAM-INF"]) {
            NSArray *vs = [self parseMaster:t base:url];
            NSString *first = vs.count ? [self fetchText:((HLSVariant *)vs.firstObject).url referer:ref] : nil;
            if (!vs.count) return @{@"err": L(@"لم أجد جودات في هذا البث.")};
            return @{@"variants": vs, @"duration": @(first ? playlistDuration(first) : 0)};
        }
        HLSVariant *v = [HLSVariant new]; v.url = url;
        return @{@"variants": @[v], @"duration": @(playlistDuration(t)), @"media": @YES};
    }
    if ([mime hasPrefix:@"text/"] || [mime containsString:@"json"] || [mime containsString:@"javascript"]) return @{@"err": L(@"هذا الرابط صفحة وليس فيديو.")};
    double total = 0;
    NSString *cr = rs.allHeaderFields[@"Content-Range"];
    if (cr) total = [[cr componentsSeparatedByString:@"/"].lastObject doubleValue];
    if (total <= 0) total = rs.expectedContentLength;
    return @{@"size": @(total), @"mime": mime};
}

- (void)inspect:(NSString *)url referer:(NSString *)ref completion:(void (^)(NSArray<HLSVariant *> *, double, double, NSString *))done {
    [self syncCookies:^{
        NSDictionary *r = [self inspectSync:url referer:ref];
        dispatch_async(dispatch_get_main_queue(), ^{ done(r[@"variants"], [r[@"duration"] doubleValue], [r[@"size"] doubleValue], r[@"err"]); });
    }];
}

static int heightHint(NSString *url) {
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"(?:^|[^0-9])(2160|1440|1080|720|540|480|360|240|144)(?:p|[^0-9]|$)" options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:url options:0 range:NSMakeRange(0, url.length)];
    return m ? [[url substringWithRange:[m rangeAtIndex:1]] intValue] : 0;
}

// يقرأ مقاس الفيديو ومدته من الملف نفسه على السيرفر
- (void)assetInfo:(NSString *)url referer:(NSString *)ref height:(int *)h duration:(double *)d {
    NSMutableDictionary *hdr = [@{@"User-Agent": VGUserAgent} mutableCopy];
    if (ref) hdr[@"Referer"] = ref;
    AVURLAsset *a = [AVURLAsset URLAssetWithURL:[NSURL URLWithString:url] options:@{@"AVURLAssetHTTPHeaderFieldsKey": hdr}];
    dispatch_semaphore_t s = dispatch_semaphore_create(0);
    [a loadValuesAsynchronouslyForKeys:@[@"tracks", @"duration"] completionHandler:^{ dispatch_semaphore_signal(s); }];
    if (dispatch_semaphore_wait(s, dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC)) != 0) { [a cancelLoading]; return; }
    AVAssetTrack *t = [a tracksWithMediaType:AVMediaTypeVideo].firstObject;
    if (t) { CGSize z = CGSizeApplyAffineTransform(t.naturalSize, t.preferredTransform); *h = (int)MIN(fabs(z.width), fabs(z.height)); }
    double sec = CMTimeGetSeconds(a.duration);
    if (sec > 0 && !isnan(sec)) *d = sec;
}

- (void)probe:(NSArray<NSDictionary *> *)found completion:(void (^)(NSArray<QOption *> *, NSString *))done {
    [self syncCookies:^{
        NSMutableArray<QOption *> *opts = [NSMutableArray array];
        __block NSString *firstErr = nil;
        dispatch_group_t g = dispatch_group_create();
        NSUInteger n = 0;
        for (NSDictionary *f in found) {
            if (++n > 15) break;
            NSString *url = f[@"url"], *page = f[@"page"], *title = f[@"title"];
            if ([url.lowercaseString containsString:@".mpd"]) continue;
            dispatch_group_async(g, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                NSDictionary *r = [self inspectSync:url referer:page];
                NSMutableArray *mine = [NSMutableArray array];
                if (r[@"err"]) { @synchronized (opts) { if (!firstErr) firstErr = r[@"err"]; } return; }
                double dur = [r[@"duration"] doubleValue];
                for (HLSVariant *v in r[@"variants"]) {
                    QOption *o = [QOption new]; o.url = url; o.page = page; o.title = title; o.variant = v; o.duration = dur;
                    o.height = v.height ?: heightHint(v.url) ?: heightHint(url);
                    o.size = v.bandwidth > 0 && dur > 0 ? v.bandwidth * dur / 8.0 : 0;
                    o.kind = L(@"بث");
                    [mine addObject:o];
                }
                if (!r[@"variants"]) {
                    QOption *o = [QOption new]; o.url = url; o.page = page; o.title = title; o.size = [r[@"size"] doubleValue];
                    int h = 0; double d = 0;
                    [self assetInfo:url referer:page height:&h duration:&d];
                    o.height = h ?: heightHint(url); o.duration = d;
                    NSString *ext = [NSURL URLWithString:url].pathExtension.lowercaseString;
                    o.kind = [ext isEqualToString:@"webm"] ? L(@"ملف ويب إم") : [ext isEqualToString:@"mov"] ? L(@"ملف إم أو في") : L(@"ملف إم بي فور");
                    [mine addObject:o];
                }
                @synchronized (opts) { [opts addObjectsFromArray:mine]; }
            });
        }
        dispatch_group_wait(g, dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_SEC));
        NSArray *sorted;
        @synchronized (opts) {
            sorted = [opts sortedArrayUsingComparator:^NSComparisonResult(QOption *x, QOption *y) {
                if (x.height != y.height) return x.height > y.height ? NSOrderedAscending : NSOrderedDescending;
                return x.size > y.size ? NSOrderedAscending : NSOrderedDescending;
            }];
        }
        // حذف التكرار: نفس المقاس ونفس الحجم تقريباً
        NSMutableArray *uniq = [NSMutableArray array];
        for (QOption *o in sorted) {
            BOOL dup = NO;
            for (QOption *u in uniq) if (u.height == o.height && ((u.size == 0 && o.size == 0) || fabs(u.size - o.size) < MAX(u.size, o.size) * 0.03)) { dup = YES; break; }
            if (!dup) [uniq addObject:o];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(uniq, firstErr); });
    }];
}

#pragma mark - التحميل

- (void)notify {
    dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:VGJobsChanged object:nil]; });
}
// تحديث تقدّم تحميل واحد (بحد أقصى ٤ مرات في الثانية)
- (void)ping:(DLJob *)j {
    @synchronized (self.lastPing) {
        double now = CACurrentMediaTime(), last = [self.lastPing[j.jid] doubleValue];
        if (now - last < 0.25) return;
        self.lastPing[j.jid] = @(now);
    }
    dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:VGJobsChanged object:j]; });
}
- (void)job:(DLJob *)j status:(NSString *)s progress:(float)p {
    j.status = s; if (p >= 0) j.progress = p;
    [self ping:j];
}
- (void)save {
    NSMutableArray *a = [NSMutableArray array];
    @synchronized (self.jobs) { for (DLJob *j in self.jobs) if (j.state != 1) [a addObject:j.dict]; }
    [[NSJSONSerialization dataWithJSONObject:a options:0 error:nil] writeToFile:[appSupport() stringByAppendingPathComponent:@"jobs.json"] atomically:YES];
}

static NSString *safeName(NSString *t) {
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"/\\:*?\"<>|\n\r\t"];
    NSString *s = [[t componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@"-"];
    s = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (s.length > 60) s = [s substringToIndex:60];
    return s.length ? s : L(@"فيديو");
}

- (NSString *)outPath:(NSString *)title ext:(NSString *)ext {
    NSString *base = safeName(title);
    NSString *p = [VGDocs() stringByAppendingPathComponent:[base stringByAppendingPathExtension:ext]];
    int i = 2;
    while ([NSFileManager.defaultManager fileExistsAtPath:p])
        p = [VGDocs() stringByAppendingPathComponent:[[NSString stringWithFormat:@"%@ %d", base, i++] stringByAppendingPathExtension:ext]];
    return p;
}
// مجلد أجزاء كل تحميل: يبقى حتى الاكتمال ليُكمل من حيث توقف
- (NSString *)workDir:(DLJob *)j {
    NSString *p = [[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"VGParts"] stringByAppendingPathComponent:j.jid];
    [NSFileManager.defaultManager createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil];
    return p;
}

#pragma mark معلومات الملفات المكتملة
- (NSMutableDictionary *)meta {
    static NSMutableDictionary *m; static dispatch_once_t o;
    dispatch_once(&o, ^{
        NSData *d = [NSData dataWithContentsOfFile:[appSupport() stringByAppendingPathComponent:@"meta.json"]];
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:NSJSONReadingMutableContainers error:nil] : nil;
        m = [j isKindOfClass:NSMutableDictionary.class] ? j : [NSMutableDictionary dictionary];
    });
    return m;
}
- (void)saveMeta { @synchronized (self.meta) { [[NSJSONSerialization dataWithJSONObject:self.meta options:0 error:nil] writeToFile:[appSupport() stringByAppendingPathComponent:@"meta.json"] atomically:YES]; } }
- (NSDictionary *)metaFor:(NSString *)fileName { @synchronized (self.meta) { return self.meta[fileName]; } }
- (void)renameFile:(NSString *)path to:(NSString *)name {
    NSString *dest = [[path stringByDeletingLastPathComponent] stringByAppendingPathComponent:[safeName(name) stringByAppendingPathExtension:path.pathExtension]];
    if ([dest isEqualToString:path] || [NSFileManager.defaultManager fileExistsAtPath:dest]) return;
    if ([NSFileManager.defaultManager moveItemAtPath:path toPath:dest error:nil]) {
        @synchronized (self.meta) { id m = self.meta[path.lastPathComponent]; if (m) { self.meta[dest.lastPathComponent] = m; [self.meta removeObjectForKey:path.lastPathComponent]; } }
        [self saveMeta];
        NSString *thumbs = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"thumbs"];
        [NSFileManager.defaultManager removeItemAtPath:[thumbs stringByAppendingPathComponent:[path.lastPathComponent stringByAppendingString:@".jpg"]] error:nil];
    }
    [self notify];
}

#pragma mark إدارة القائمة
- (NSInteger)runningCount { NSInteger n = 0; @synchronized (self.jobs) { for (DLJob *j in self.jobs) if (j.state == 0) n++; } return n; }

- (void)download:(NSString *)url variant:(HLSVariant *)v referer:(NSString *)ref title:(NSString *)title {
    DLJob *j = [DLJob new];
    j.jid = NSUUID.UUID.UUIDString;
    j.title = title.length ? title : L(@"فيديو");
    j.url = url; j.referer = ref; j.vURL = v.url; j.aURL = v.audioURL; j.height = v.height;
    j.quality = v.height ? [NSString stringWithFormat:@"%dp", v.height] : nil;
    j.created = NSDate.date.timeIntervalSince1970;
    j.state = 4; j.status = L(@"في الانتظار…");
    @synchronized (self.jobs) { [self.jobs insertObject:j atIndex:0]; }
    [self save]; [self notify];
    [UNUserNotificationCenter.currentNotificationCenter requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound completionHandler:^(BOOL g, NSError *e) {}];
    [self pump];
}

// يشغّل تحميلين معاً كحد أقصى، والباقي ينتظر دوره
- (void)pump {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSArray *list; @synchronized (self.jobs) { list = [self.jobs copy]; }
        NSInteger running = self.runningCount;
        for (DLJob *j in list.reverseObjectEnumerator) {
            if (running >= 2) break;
            if (j.state == 4) { running++; [self start:j]; }
        }
        [self updateKeepAlive];
    });
}

- (void)pause:(DLJob *)j {
    if (j.state == 0) { j.pauseRequested = YES; [self job:j status:L(@"جاري الإيقاف المؤقت…") progress:-1]; }
    else if (j.state == 4) { j.state = 3; j.status = [NSString stringWithFormat:L(@"متوقف مؤقتاً · %@٪"), VGArNum(j.progress * 100, 0)]; [self save]; [self notify]; }
}
- (void)resume:(DLJob *)j {
    if (j.state == 0) return;
    j.state = 4; j.cancelled = NO; j.pauseRequested = NO; j.status = L(@"في الانتظار…");
    [self save]; [self notify]; [self pump];
}
- (void)stop:(DLJob *)j {
    if (j.state == 0) { j.cancelled = YES; [self job:j status:L(@"جاري الإيقاف…") progress:-1]; return; }
    [NSFileManager.defaultManager removeItemAtPath:[self workDir:j] error:nil];
    j.state = 2; j.status = L(@"تم إيقاف التحميل.");
    [self save]; [self notify];
}
- (void)remove:(DLJob *)j {
    if (j.state == 0) { j.cancelled = YES; }
    [NSFileManager.defaultManager removeItemAtPath:[self workDir:j] error:nil];
    @synchronized (self.jobs) { [self.jobs removeObject:j]; }
    [self save]; [self notify];
}
- (void)resumeInterrupted { [self pump]; }

- (void)start:(DLJob *)j {
    j.state = 0; j.cancelled = NO; j.pauseRequested = NO;
    [self job:j status:L(@"جاري البدء…") progress:-1];
    [self save]; [self notify];
    [self syncCookies:^{
        NSString *err = nil, *result = nil;
        @try {
            if (j.vURL.length) {
                HLSVariant *v = [HLSVariant new]; v.url = j.vURL; v.audioURL = j.aURL; v.height = j.height;
                result = [self runHLS:v referer:j.referer job:j error:&err];
            } else result = [self runDirect:j.url referer:j.referer job:j error:&err];
        } @catch (NSException *ex) { result = nil; err = L(@"حدث خطأ أثناء تجهيز الملف."); }
        if (j.cancelled) {
            [NSFileManager.defaultManager removeItemAtPath:[self workDir:j] error:nil];
            j.state = 2; [self job:j status:L(@"تم إيقاف التحميل.") progress:-1];
        } else if (j.pauseRequested) {
            j.state = 3; [self job:j status:[NSString stringWithFormat:L(@"متوقف مؤقتاً · %@٪"), VGArNum(j.progress * 100, 0)] progress:-1];
        } else if (!result) {
            j.state = 2; [self job:j status:err ?: L(@"تعذّر التحميل.") progress:-1];
        } else {
            [NSFileManager.defaultManager removeItemAtPath:[self workDir:j] error:nil];
            j.filePath = result;
            @synchronized (self.meta) { self.meta[result.lastPathComponent] = @{@"page": j.referer ?: @"", @"quality": j.quality ?: @"", @"date": @(NSDate.date.timeIntervalSince1970), @"title": j.title ?: @""}; }
            [self saveMeta];
            double sz = [[NSFileManager.defaultManager attributesOfItemAtPath:result error:nil] fileSize];
            NSNumber *np = [NSUserDefaults.standardUserDefaults objectForKey:@"vg_noPhotos"];
            BOOL photos = np ? !np.boolValue : !VGIsMac();   // على الماك: الملف يبقى في مجلد التنزيلات
            void (^finish)(NSString *) = ^(NSString *msg) {
                j.state = 1;
                [self job:j status:[NSString stringWithFormat:L(@"اكتمل · %@ · %@"), VGSize(sz), msg] progress:1];
                @synchronized (self.jobs) { [self.jobs removeObject:j]; }
                [self save]; [self notify];
                UNMutableNotificationContent *c = [UNMutableNotificationContent new];
                c.title = L(@"اكتمل التحميل ✓"); c.body = j.title; c.sound = UNNotificationSound.defaultSound;
                [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:[UNNotificationRequest requestWithIdentifier:j.jid content:c trigger:nil] withCompletionHandler:nil];
                [self pump];
            };
            if (photos) [self saveToPhotos:result completion:^(BOOL ok, NSString *msg) { finish(msg); }];
            else finish(VGIsMac() ? L(@"في مجلد التنزيلات") : L(@"محفوظ في التطبيق"));
            return;
        }
        [self save]; [self notify]; [self pump];
    }];
}

#pragma mark البقاء في الخلفية
- (void)updateKeepAlive {
    BOOL need = self.runningCount > 0;
    if (need && !self.keepAlive.playing) {
        [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback withOptions:AVAudioSessionCategoryOptionMixWithOthers error:nil];
        [AVAudioSession.sharedInstance setActive:YES error:nil];
        if (!self.keepAlive) { self.keepAlive = [[AVAudioPlayer alloc] initWithData:silentWAV() error:nil]; self.keepAlive.numberOfLoops = -1; self.keepAlive.volume = 0.01; }
        [self.keepAlive play];
    } else if (!need && self.keepAlive.playing) {
        [self.keepAlive stop];
        [AVAudioSession.sharedInstance setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
    }
    if (need && self.bgTask == UIBackgroundTaskInvalid) {
        __weak typeof(self) w = self;
        self.bgTask = [UIApplication.sharedApplication beginBackgroundTaskWithName:@"downloads" expirationHandler:^{
            // إذا أوقف النظام التطبيق: نحفظ التقدّم ونكمل لاحقاً
            [w save];
            [UIApplication.sharedApplication endBackgroundTask:w.bgTask];
            w.bgTask = UIBackgroundTaskInvalid;
        }];
    } else if (!need && self.bgTask != UIBackgroundTaskInvalid) {
        [UIApplication.sharedApplication endBackgroundTask:self.bgTask];
        self.bgTask = UIBackgroundTaskInvalid;
    }
}
- (void)appDidEnterBackground { [self save]; [self updateKeepAlive]; }

#pragma mark ملف مباشر (يكمل من حيث توقف)
- (NSString *)speedText:(DLJob *)j got:(double)got total:(double)total since:(NSDate *)t0 startBytes:(double)b0 {
    double el = MAX(0.5, -[t0 timeIntervalSinceNow]);
    j.speed = (got - b0) / el; j.bytes = got; j.total = total;
    NSMutableString *s = [NSMutableString string];
    if (total > 0) [s appendFormat:L(@"%@٪ · %@ من %@"), VGArNum(got * 100 / total, 0), VGSize(got), VGSize(total)];
    else [s appendFormat:L(@"تم تحميل %@"), VGSize(got)];
    if (j.speed > 0) [s appendFormat:L(@" · %@/ث"), VGSize(j.speed)];
    if (total > 0 && j.speed > 0) { double rem = (total - got) / j.speed; [s appendFormat:L(@" · باقي %@"), rem >= 60 ? [NSString stringWithFormat:L(@"%@ د"), VGArNum(ceil(rem / 60), 0)] : [NSString stringWithFormat:L(@"%@ ث"), VGArNum(ceil(rem), 0)]]; }
    return s;
}

- (NSString *)runDirect:(NSString *)url referer:(NSString *)ref job:(DLJob *)j error:(NSString **)err {
    NSString *ext = [NSURL URLWithString:url].pathExtension.lowercaseString;
    if (![@[@"mp4", @"m4v", @"mov", @"webm", @"mkv"] containsObject:ext]) ext = @"mp4";
    NSString *dir = [self workDir:j];
    // نعرف الحجم ونتأكد أن الموقع يسمح بالتحميل على أجزاء
    NSHTTPURLResponse *probe = nil;
    NSData *one = [self fetch:url referer:ref range:@"bytes=0-0" response:&probe];
    NSString *cr = probe.allHeaderFields[@"Content-Range"] ?: probe.allHeaderFields[@"content-range"];
    double total = 0;
    if (cr) { NSRange slash = [cr rangeOfString:@"/"]; if (slash.location != NSNotFound) total = [[cr substringFromIndex:slash.location + 1] doubleValue]; }
    if (!one && !probe) { *err = L(@"تعذّر الوصول للملف."); return nil; }
    if (probe.statusCode >= 400) { *err = [NSString stringWithFormat:L(@"الموقع رفض التحميل (رمز %ld)."), (long)probe.statusCode]; return nil; }
    if (probe.statusCode != 206 || total <= 0) return [self runDirectSingle:url referer:ref job:j ext:ext error:err];

    const double chunk = 4 * 1048576;
    NSInteger count = (NSInteger)ceil(total / chunk);
    __block double got = 0;
    for (NSInteger i = 0; i < count; i++) {
        NSString *p = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"c%06ld", (long)i]];
        double expect = MIN(chunk, total - i * chunk);
        if ([[NSFileManager.defaultManager attributesOfItemAtPath:p error:nil] fileSize] == (unsigned long long)expect) got += expect;
        else [NSFileManager.defaultManager removeItemAtPath:p error:nil];
    }
    double b0 = got; NSDate *t0 = NSDate.date;
    __block BOOL failed = NO;
    dispatch_semaphore_t limit = dispatch_semaphore_create(4);
    dispatch_group_t g = dispatch_group_create();
    for (NSInteger i = 0; i < count; i++) {
        if (failed || j.cancelled || j.pauseRequested) break;
        NSString *p = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"c%06ld", (long)i]];
        if ([NSFileManager.defaultManager fileExistsAtPath:p]) continue;
        dispatch_semaphore_wait(limit, DISPATCH_TIME_FOREVER);
        dispatch_group_async(g, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            if (!failed && !j.cancelled && !j.pauseRequested) {
                double a = i * chunk, b = MIN(total, a + chunk) - 1;
                NSData *d = [self fetch:url referer:ref range:[NSString stringWithFormat:@"bytes=%.0f-%.0f", a, b] response:nil];
                if (!d || d.length != (NSUInteger)(b - a + 1)) failed = YES;
                else {
                    [d writeToFile:p atomically:YES];
                    @synchronized (self) { got += d.length; [self job:j status:[self speedText:j got:got total:total since:t0 startBytes:b0] progress:got / total * 0.98]; }
                }
            }
            dispatch_semaphore_signal(limit);
        });
    }
    dispatch_group_wait(g, DISPATCH_TIME_FOREVER);
    if (j.cancelled || j.pauseRequested) return nil;
    if (failed) { *err = L(@"انقطع الاتصال أثناء التحميل. اضغط «إكمال» ليكمل من حيث توقف."); return nil; }
    [self job:j status:L(@"جاري تجهيز الملف…") progress:0.99];
    NSString *dest = [self outPath:j.title ext:ext];
    [NSFileManager.defaultManager createFileAtPath:dest contents:nil attributes:nil];
    NSFileHandle *out = [NSFileHandle fileHandleForWritingAtPath:dest];
    for (NSInteger i = 0; i < count; i++) {
        NSData *d = [NSData dataWithContentsOfFile:[dir stringByAppendingPathComponent:[NSString stringWithFormat:@"c%06ld", (long)i]] options:NSDataReadingMappedIfSafe error:nil];
        if (!d) { [out closeFile]; [NSFileManager.defaultManager removeItemAtPath:dest error:nil]; *err = L(@"جزء من الملف مفقود. حاول مرة ثانية."); return nil; }
        [out writeData:d];
    }
    [out closeFile];
    return dest;
}

// مواقع لا تسمح بالتحميل على أجزاء: تحميل واحد مع إمكانية الإيقاف
- (NSString *)runDirectSingle:(NSString *)url referer:(NSString *)ref job:(DLJob *)j ext:(NSString *)ext error:(NSString **)err {
    NSString *dest = [self outPath:j.title ext:ext];
    __block NSString *failed = nil;
    dispatch_semaphore_t s = dispatch_semaphore_create(0);
    NSURLSessionDownloadTask *t = [self.session downloadTaskWithRequest:[self req:url referer:ref] completionHandler:^(NSURL *loc, NSURLResponse *res, NSError *e) {
        NSInteger code = ((NSHTTPURLResponse *)res).statusCode;
        if (e || !loc || code >= 400) failed = code >= 400 ? [NSString stringWithFormat:L(@"الموقع رفض التحميل (رمز %ld)."), (long)code] : L(@"انقطع الاتصال أثناء التحميل.");
        else [NSFileManager.defaultManager moveItemAtURL:loc toURL:[NSURL fileURLWithPath:dest] error:nil];
        dispatch_semaphore_signal(s);
    }];
    [t resume];
    NSDate *t0 = NSDate.date;
    while (dispatch_semaphore_wait(s, dispatch_time(DISPATCH_TIME_NOW, 300 * NSEC_PER_MSEC)) != 0) {
        if (j.cancelled || j.pauseRequested) [t cancel];
        double got = t.countOfBytesReceived, all = t.countOfBytesExpectedToReceive;
        [self job:j status:[self speedText:j got:got total:all > 0 ? all : 0 since:t0 startBytes:0] progress:all > 0 ? got / all : -1];
    }
    if (j.cancelled || j.pauseRequested) { [NSFileManager.defaultManager removeItemAtPath:dest error:nil]; return nil; }
    if (failed) { *err = failed; return nil; }
    return dest;
}

- (NSData *)keyFor:(NSString *)url referer:(NSString *)ref {
    @synchronized (self.keys) { if (self.keys[url]) return self.keys[url]; }
    NSData *k = [self fetch:url referer:ref range:nil response:nil];
    if (k.length == 16) @synchronized (self.keys) { self.keys[url] = k; }
    return k.length == 16 ? k : nil;
}

static NSData *ivFromHex(NSString *h) {
    if ([h.lowercaseString hasPrefix:@"0x"]) h = [h substringFromIndex:2];
    while (h.length < 32) h = [@"0" stringByAppendingString:h];
    NSMutableData *d = [NSMutableData data];
    for (int i = 0; i < 32; i += 2) { unsigned v; [[NSScanner scannerWithString:[h substringWithRange:NSMakeRange(i, 2)]] scanHexInt:&v]; uint8_t b = v; [d appendBytes:&b length:1]; }
    return d;
}

static NSData *aesDecrypt(NSData *data, NSData *key, NSData *iv) {
    size_t outLen = 0; NSMutableData *out = [NSMutableData dataWithLength:data.length + kCCBlockSizeAES128];
    CCCryptorStatus st = CCCrypt(kCCDecrypt, kCCAlgorithmAES128, kCCOptionPKCS7Padding, key.bytes, 16, iv.bytes, data.bytes, data.length, out.mutableBytes, out.length, &outLen);
    if (st != kCCSuccess) return nil;
    out.length = outLen; return out;
}

// يحمّل قائمة بث كاملة ويجمعها في ملف واحد، ثم يحوله إلى إم بي فور
- (NSString *)fetchPlaylist:(NSString *)url referer:(NSString *)ref job:(DLJob *)j label:(NSString *)label sub:(NSString *)sub from:(float)p0 to:(float)p1 error:(NSString **)err {
    NSString *t = [self fetchText:url referer:ref];
    if (!t) { *err = L(@"تعذّر قراءة قائمة البث."); return nil; }
    if ([t containsString:@"#EXT-X-STREAM-INF"]) {
        HLSVariant *best = [self parseMaster:t base:url].firstObject;
        if (!best) { *err = L(@"قائمة البث فارغة."); return nil; }
        url = best.url; t = [self fetchText:url referer:ref];
        if (!t) { *err = L(@"تعذّر قراءة قائمة البث."); return nil; }
    }
    if ([t containsString:@"SAMPLE-AES"] || [t containsString:@"com.apple.streamingkeydelivery"] || [t containsString:@"KEYFORMAT=\"com.widevine"]) {
        *err = L(@"هذا الفيديو محمي بتشفير حقوق النشر ولا يمكن تحميله."); return nil;
    }
    NSMutableArray<HLSSeg *> *segs = [NSMutableArray array];
    NSString *keyURL = nil, *method = nil; NSData *iv = nil; NSString *mapURL = nil; long long mapLen = 0, mapOff = 0;
    long long seq = 0, nextOff = 0, pendLen = -1, pendOff = -1;
    for (NSString *raw in [t componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *l = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!l.length) continue;
        if ([l hasPrefix:@"#EXT-X-MEDIA-SEQUENCE:"]) seq = [[l substringFromIndex:22] longLongValue];
        else if ([l hasPrefix:@"#EXT-X-KEY:"]) {
            NSDictionary *a = attrs(l); method = a[@"METHOD"];
            keyURL = [method isEqualToString:@"NONE"] ? nil : absURL(a[@"URI"] ?: @"", url);
            iv = a[@"IV"] ? ivFromHex(a[@"IV"]) : nil;
        } else if ([l hasPrefix:@"#EXT-X-MAP:"]) {
            NSDictionary *a = attrs(l); mapURL = absURL(a[@"URI"], url);
            NSArray *br = [a[@"BYTERANGE"] componentsSeparatedByString:@"@"];
            if (br.count == 2) { mapLen = [br[0] longLongValue]; mapOff = [br[1] longLongValue]; }
        } else if ([l hasPrefix:@"#EXT-X-BYTERANGE:"]) {
            NSArray *br = [[l substringFromIndex:17] componentsSeparatedByString:@"@"];
            pendLen = [br[0] longLongValue]; pendOff = br.count > 1 ? [br[1] longLongValue] : nextOff;
            nextOff = pendOff + pendLen;
        } else if (![l hasPrefix:@"#"]) {
            HLSSeg *s = [HLSSeg new]; s.url = absURL(l, url); s.keyURL = keyURL; s.method = method;
            if (keyURL && !iv) { uint8_t b[16] = {0}; long long q = seq; for (int i = 15; i >= 8; i--) { b[i] = q & 0xff; q >>= 8; } s.iv = [NSData dataWithBytes:b length:16]; }
            else s.iv = iv;
            s.rangeLen = pendLen; s.rangeOff = pendOff; pendLen = pendOff = -1;
            [segs addObject:s]; seq++;
        }
    }
    if (!segs.count) { *err = L(@"لم أجد أجزاء في البث."); return nil; }

    // الأجزاء تُحفظ في مجلد التحميل، فإذا انقطع يكمل من حيث توقف
    NSString *tmp = [[self workDir:j] stringByAppendingPathComponent:sub];
    [NSFileManager.defaultManager createDirectoryAtPath:tmp withIntermediateDirectories:YES attributes:nil error:nil];
    __block NSInteger doneCount = 0; __block BOOL failed = NO; __block long long bytes = 0;
    for (NSUInteger i = 0; i < segs.count; i++) {
        NSString *p = [tmp stringByAppendingPathComponent:[NSString stringWithFormat:@"%06lu", (unsigned long)i]];
        unsigned long long sz = [[NSFileManager.defaultManager attributesOfItemAtPath:p error:nil] fileSize];
        if (sz > 0) { doneCount++; bytes += sz; }
    }
    NSInteger done0 = doneCount; long long bytes0 = bytes;
    dispatch_semaphore_t limit = dispatch_semaphore_create(6);
    dispatch_group_t g = dispatch_group_create();
    dispatch_queue_t q = dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0);
    NSDate *t0 = NSDate.date;
    for (NSUInteger i = 0; i < segs.count; i++) {
        if (failed || j.cancelled || j.pauseRequested) break;
        NSString *segPath = [tmp stringByAppendingPathComponent:[NSString stringWithFormat:@"%06lu", (unsigned long)i]];
        if ([[NSFileManager.defaultManager attributesOfItemAtPath:segPath error:nil] fileSize] > 0) continue;
        dispatch_semaphore_wait(limit, DISPATCH_TIME_FOREVER);
        dispatch_group_async(g, q, ^{
            HLSSeg *s = segs[i];
            if (!failed && !j.cancelled && !j.pauseRequested) {
                NSString *range = s.rangeLen >= 0 ? [NSString stringWithFormat:@"bytes=%lld-%lld", s.rangeOff, s.rangeOff + s.rangeLen - 1] : nil;
                NSData *d = [self fetch:s.url referer:ref range:range response:nil];
                if (d && s.keyURL && [s.method isEqualToString:@"AES-128"]) {
                    NSData *k = [self keyFor:s.keyURL referer:ref];
                    d = k ? aesDecrypt(d, k, s.iv) : nil;
                }
                if (!d) failed = YES;
                else {
                    [d writeToFile:segPath atomically:YES];
                    @synchronized (self) {
                        doneCount++; bytes += d.length;
                        double el = MAX(0.5, -[t0 timeIntervalSinceNow]), frac = (double)doneCount / segs.count;
                        double rate = (doneCount - done0) / el;          // أجزاء في الثانية
                        double rem = rate > 0 ? (segs.count - doneCount) / rate : 0;
                        j.speed = (bytes - bytes0) / el; j.bytes = bytes;
                        NSMutableString *st = [NSMutableString stringWithFormat:L(@"%@%@٪ · %@"), label, VGArNum(frac * 100, 0), VGSize(bytes)];
                        if (j.speed > 0) [st appendFormat:L(@" · %@/ث"), VGSize(j.speed)];
                        if (rem > 0 && doneCount - done0 > 3) [st appendFormat:L(@" · باقي %@"), rem >= 60 ? [NSString stringWithFormat:L(@"%@ د"), VGArNum(ceil(rem / 60), 0)] : [NSString stringWithFormat:L(@"%@ ث"), VGArNum(ceil(rem), 0)]];
                        [self job:j status:st progress:p0 + (p1 - p0) * frac];
                    }
                }
            }
            dispatch_semaphore_signal(limit);
        });
    }
    dispatch_group_wait(g, DISPATCH_TIME_FOREVER);
    if (j.cancelled || j.pauseRequested) return nil;
    if (failed) { *err = L(@"تعذّر تحميل بعض الأجزاء. اضغط «إكمال» ليكمل من حيث توقف."); return nil; }

    // تجميع الأجزاء بالترتيب
    NSString *joined = [tmp stringByAppendingPathComponent:@"joined.bin"];
    [NSFileManager.defaultManager createFileAtPath:joined contents:nil attributes:nil];
    NSFileHandle *out = [NSFileHandle fileHandleForWritingAtPath:joined];
    if (mapURL) {
        NSString *range = mapLen > 0 ? [NSString stringWithFormat:@"bytes=%lld-%lld", mapOff, mapOff + mapLen - 1] : nil;
        NSData *m = [self fetch:mapURL referer:ref range:range response:nil];
        if (!m) { *err = L(@"تعذّر تحميل بداية البث."); return nil; }
        [out writeData:m];
    }
    for (NSUInteger i = 0; i < segs.count; i++) {
        NSString *p = [tmp stringByAppendingPathComponent:[NSString stringWithFormat:@"%06lu", (unsigned long)i]];
        NSData *d = [NSData dataWithContentsOfFile:p options:NSDataReadingMappedIfSafe error:nil];
        if (!d) { [out closeFile]; *err = L(@"جزء من الفيديو مفقود. حاول مرة ثانية."); return nil; }
        [out writeData:d];
    }
    [out closeFile];

    NSData *head = [[NSFileHandle fileHandleForReadingAtPath:joined] readDataOfLength:12];
    const uint8_t *h = head.bytes;
    NSString *mp4 = [tmp stringByAppendingPathComponent:@"out.mp4"];
    [NSFileManager.defaultManager removeItemAtPath:mp4 error:nil];
    BOOL isTS = head.length > 0 && h[0] == 0x47;
    BOOL isADTS = head.length > 3 && ((h[0] == 'I' && h[1] == 'D' && h[2] == '3') || (h[0] == 0xFF && (h[1] & 0xF0) == 0xF0));
    if (isTS || isADTS) {
        [self job:j status:L(@"جاري تجهيز الملف…") progress:-1];
        NSString *e2 = nil;
        BOOL remuxed = NO;
        @try { remuxed = [TSRemuxer remux:joined to:mp4 error:&e2]; } @catch (NSException *ex) { remuxed = NO; }
        if (remuxed) { [NSFileManager.defaultManager removeItemAtPath:joined error:nil]; return mp4; }
        NSString *ts = [tmp stringByAppendingPathComponent:@"out.ts"];
        [NSFileManager.defaultManager moveItemAtPath:joined toPath:ts error:nil];
        return ts; // يحفظ كما هو إذا تعذّر التحويل
    }
    [NSFileManager.defaultManager moveItemAtPath:joined toPath:mp4 error:nil];
    return mp4;
}

- (BOOL)export:(AVAsset *)asset to:(NSString *)dest {
    @try { return [self export2:asset to:dest]; } @catch (NSException *e) { return NO; }
}
- (BOOL)export2:(AVAsset *)asset to:(NSString *)dest {
    AVAssetExportSession *ex = [AVAssetExportSession exportSessionWithAsset:asset presetName:AVAssetExportPresetPassthrough];
    if (!ex) return NO;
    ex.outputURL = [NSURL fileURLWithPath:dest];
    ex.outputFileType = [dest.pathExtension isEqualToString:@"mov"] ? AVFileTypeQuickTimeMovie : AVFileTypeMPEG4;
    ex.shouldOptimizeForNetworkUse = YES;
    dispatch_semaphore_t s = dispatch_semaphore_create(0);
    [ex exportAsynchronouslyWithCompletionHandler:^{ dispatch_semaphore_signal(s); }];
    dispatch_semaphore_wait(s, DISPATCH_TIME_FOREVER);
    return ex.status == AVAssetExportSessionStatusCompleted;
}

- (NSString *)runHLS:(HLSVariant *)v referer:(NSString *)ref job:(DLJob *)j error:(NSString **)err {
    BOOL hasAudio = v.audioURL.length > 0;
    NSString *video = [self fetchPlaylist:v.url referer:ref job:j label:hasAudio ? L(@"الصورة ") : @"" sub:@"v" from:0 to:hasAudio ? 0.85 : 0.98 error:err];
    if (!video) return nil;
    NSString *audio = nil;
    if (hasAudio) {
        audio = [self fetchPlaylist:v.audioURL referer:ref job:j label:L(@"الصوت ") sub:@"a" from:0.85 to:0.98 error:err];
        if (!audio) return nil;
    }
    if ([video.pathExtension isEqualToString:@"ts"]) {
        NSString *dest = [self outPath:j.title ext:@"ts"];
        [NSFileManager.defaultManager moveItemAtPath:video toPath:dest error:nil];
        return dest;
    }
    [self job:j status:L(@"جاري تجهيز الملف النهائي…") progress:0.99];
    NSString *dest = [self outPath:j.title ext:@"mp4"];
    AVURLAsset *va = [AVURLAsset assetWithURL:[NSURL fileURLWithPath:video]];
    if (audio) {
        AVURLAsset *aa = [AVURLAsset assetWithURL:[NSURL fileURLWithPath:audio]];
        AVMutableComposition *c = [AVMutableComposition composition];
        AVAssetTrack *vt = [va tracksWithMediaType:AVMediaTypeVideo].firstObject;
        AVAssetTrack *at = [aa tracksWithMediaType:AVMediaTypeAudio].firstObject;
        CMTime dur = CMTimeMinimum(va.duration, aa.duration);
        if (CMTIME_IS_INVALID(dur) || CMTimeGetSeconds(dur) <= 0) dur = va.duration;
        if (vt) [[c addMutableTrackWithMediaType:AVMediaTypeVideo preferredTrackID:kCMPersistentTrackID_Invalid] insertTimeRange:CMTimeRangeMake(kCMTimeZero, dur) ofTrack:vt atTime:kCMTimeZero error:nil];
        if (at) [[c addMutableTrackWithMediaType:AVMediaTypeAudio preferredTrackID:kCMPersistentTrackID_Invalid] insertTimeRange:CMTimeRangeMake(kCMTimeZero, dur) ofTrack:at atTime:kCMTimeZero error:nil];
        if (vt && [self export:c to:dest]) return dest;
    } else if ([self export:va to:dest]) {
        return dest;
    }
    // إذا فشل التصدير نحتفظ بالملف كما هو
    [NSFileManager.defaultManager removeItemAtPath:dest error:nil];
    [NSFileManager.defaultManager moveItemAtPath:video toPath:dest error:nil];
    return dest;
}

#pragma mark - الصور

// استخراج الصوت من فيديو محمّل إلى ملف صوتي بجانبه
- (void)extractAudio:(NSString *)path completion:(void (^)(NSString *out, NSString *err))done {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
    if (![asset tracksWithMediaType:AVMediaTypeAudio].count) { done(nil, L(@"هذا الفيديو لا يحتوي على صوت")); return; }
    AVAssetExportSession *ex = [AVAssetExportSession exportSessionWithAsset:asset presetName:AVAssetExportPresetAppleM4A];
    if (!ex) { done(nil, L(@"تعذّر استخراج الصوت من هذا الملف")); return; }
    NSString *out = [self outPath:path.lastPathComponent.stringByDeletingPathExtension ext:@"m4a"];
    ex.outputURL = [NSURL fileURLWithPath:out];
    ex.outputFileType = AVFileTypeAppleM4A;
    [ex exportAsynchronouslyWithCompletionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            if (ex.status == AVAssetExportSessionStatusCompleted) {
                NSDictionary *m = [self metaFor:path.lastPathComponent];
                if (m) { @synchronized (self.meta) { self.meta[out.lastPathComponent] = m; } [self saveMeta]; }
                done(out, nil);
            } else done(nil, ex.error.localizedDescription ?: L(@"تعذّر استخراج الصوت"));
        });
    }];
}

- (void)saveToPhotos:(NSString *)path completion:(void (^)(BOOL, NSString *))done {
    void (^fin)(BOOL, NSString *) = ^(BOOL ok, NSString *m) { dispatch_async(dispatch_get_main_queue(), ^{ done(ok, m); }); };
    if (!UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(path)) { fin(NO, L(@"محفوظ في تطبيق الملفات (صيغته لا تُحفظ في الصور)")); return; }
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus st) {
        if (st != PHAuthorizationStatusAuthorized && st != PHAuthorizationStatusLimited) { fin(NO, L(@"محفوظ في تطبيق الملفات (لم يُسمح بالوصول للصور)")); return; }
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            [PHAssetChangeRequest creationRequestForAssetFromVideoAtFileURL:[NSURL fileURLWithPath:path]];
        } completionHandler:^(BOOL ok, NSError *e) {
            fin(ok, ok ? L(@"محفوظ في الصور") : L(@"محفوظ في تطبيق الملفات"));
        }];
    }];
}

@end
