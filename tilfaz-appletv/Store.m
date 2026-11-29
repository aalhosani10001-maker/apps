#import "TV.h"

@implementation TVItem
- (NSDictionary *)dict {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"k"] = @(self.kind);
    for (NSString *f in @[@"uid", @"name", @"logo", @"group", @"url", @"epgId", @"streamId", @"seriesId", @"ext", @"plot", @"rating", @"year"]) { id v = [self valueForKey:f]; if (v) d[f] = v; }
    if (self.season) d[@"se"] = @(self.season);
    if (self.episode) d[@"ep"] = @(self.episode);
    if (self.number) d[@"n"] = @(self.number);
    if (self.episodes.count) { NSMutableArray *a = [NSMutableArray array]; for (TVItem *e in self.episodes) [a addObject:e.dict]; d[@"eps"] = a; }
    return d;
}
+ (instancetype)fromDict:(NSDictionary *)d {
    TVItem *i = [TVItem new];
    i.kind = [d[@"k"] integerValue];
    for (NSString *f in @[@"uid", @"name", @"logo", @"group", @"url", @"epgId", @"streamId", @"seriesId", @"ext", @"plot", @"rating", @"year"]) { id v = d[f]; if ([v isKindOfClass:NSString.class]) [i setValue:v forKey:f]; }
    i.season = [d[@"se"] intValue]; i.episode = [d[@"ep"] intValue]; i.number = [d[@"n"] integerValue];
    if (d[@"eps"]) { NSMutableArray *a = [NSMutableArray array]; for (NSDictionary *e in d[@"eps"]) [a addObject:[TVItem fromDict:e]]; i.episodes = a; }
    return i;
}
@end

static NSString *S(id v) {
    if ([v isKindOfClass:NSString.class]) return [v length] ? v : nil;
    if ([v isKindOfClass:NSNumber.class]) return [v stringValue];
    return nil;
}

@interface TVStore () <NSURLSessionDelegate>
@property (nonatomic, strong, readwrite) NSArray<NSDictionary *> *playlists;
@property (nonatomic, strong, readwrite) NSDictionary *active;
@property (nonatomic, readwrite) BOOL loading;
@property (nonatomic, copy, readwrite) NSString *loadError;
@property (nonatomic, strong, readwrite) NSDictionary *account;
@property (nonatomic, copy, readwrite) NSString *epgURL;
@property (nonatomic, strong) NSMutableDictionary *state;
@property (nonatomic, strong) NSArray *byKind;       // [live, movie, series]
@property (nonatomic, strong) NSArray *groupsByKind;
@property (nonatomic, strong) NSDictionary *byUid;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic) NSInteger loadToken;
@end

@implementation TVStore

+ (instancetype)shared { static TVStore *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [TVStore new]; }); return s; }

- (NSString *)dir {
    NSString *p = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"Tilfaz"];
    [NSFileManager.defaultManager createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil];
    return p;
}
- (NSString *)statePath { return [self.dir stringByAppendingPathComponent:@"state.plist"]; }
- (NSString *)cachePath:(NSString *)pid { return [self.dir stringByAppendingPathComponent:[NSString stringWithFormat:@"list-%@.json", pid]]; }

- (instancetype)init {
    if ((self = [super init])) {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:self.statePath] ?: @{};
        self.state = [NSMutableDictionary dictionary];
        for (NSString *k in d) self.state[k] = [d[k] respondsToSelector:@selector(mutableCopy)] ? [d[k] mutableCopy] : d[k];
        for (NSString *k in @[@"favs", @"recents", @"resume", @"prefs"]) if (![self.state[k] isKindOfClass:NSMutableDictionary.class]) self.state[k] = [NSMutableDictionary dictionary];
        if (![self.state[@"playlists"] isKindOfClass:NSArray.class]) self.state[@"playlists"] = [NSMutableArray array];
        self.playlists = self.state[@"playlists"];
        NSString *aid = self.state[@"active"];
        for (NSDictionary *p in self.playlists) if ([p[@"id"] isEqualToString:aid]) self.active = p;
        if (!self.active) self.active = self.playlists.firstObject;
        self.byKind = @[@[], @[], @[]]; self.groupsByKind = @[@[], @[], @[]]; self.byUid = @{};
        NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration;
        c.timeoutIntervalForRequest = 90; c.timeoutIntervalForResource = 600;
        c.HTTPMaximumConnectionsPerHost = 4; c.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        self.session = [NSURLSession sessionWithConfiguration:c delegate:self delegateQueue:nil];
    }
    return self;
}

- (void)save {
    @synchronized (self) {
        self.state[@"playlists"] = self.playlists ?: @[];
        if (self.active[@"id"]) self.state[@"active"] = self.active[@"id"];
        [self.state writeToFile:self.statePath atomically:YES];
    }
}

- (void)notify { dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:TVChanged object:nil]; }); }

#pragma mark - الإعدادات العامة

- (NSString *)pref:(NSString *)k { return self.state[@"prefs"][k]; }
- (void)setPref:(NSString *)v key:(NSString *)k { if (v.length) self.state[@"prefs"][k] = v; else [self.state[@"prefs"] removeObjectForKey:k]; [self save]; }
- (NSString *)userAgent {
    NSString *ua = self.active[@"ua"];
    if (ua.length) return ua;
    NSString *w = [self pref:[@"ua_" stringByAppendingString:self.active[@"id"] ?: @""]];
    return w.length ? w : @"VLC/3.0.20 LibVLC/3.0.20";
}
// الاسم الذي نجح مع هذا السيرفر يُحفظ ويُستخدم أيضاً في التشغيل
- (void)rememberUA:(NSString *)ua {
    NSString *k = [@"ua_" stringByAppendingString:self.active[@"id"] ?: @""];
    dispatch_async(dispatch_get_main_queue(), ^{ [self setPref:ua key:k]; });
}

#pragma mark - القوائم

- (void)addPlaylist:(NSDictionary *)p {
    NSMutableDictionary *m = [p mutableCopy];
    if (!m[@"id"]) m[@"id"] = NSUUID.UUID.UUIDString;
    self.playlists = [self.playlists arrayByAddingObject:m];
    self.active = m;
    [self save];
    [self reload:YES];
}
- (void)updatePlaylist:(NSDictionary *)p {
    NSMutableArray *a = [NSMutableArray array];
    for (NSDictionary *x in self.playlists) [a addObject:[x[@"id"] isEqualToString:p[@"id"]] ? p : x];
    self.playlists = a;
    if ([self.active[@"id"] isEqualToString:p[@"id"]]) { self.active = p; [self save]; [self reload:YES]; }
    else [self save];
}
- (void)removePlaylist:(NSString *)pid {
    NSMutableArray *a = [NSMutableArray array];
    for (NSDictionary *x in self.playlists) if (![x[@"id"] isEqualToString:pid]) [a addObject:x];
    self.playlists = a;
    [NSFileManager.defaultManager removeItemAtPath:[self cachePath:pid] error:nil];
    [self.state[@"favs"] removeObjectForKey:pid]; [self.state[@"recents"] removeObjectForKey:pid];
    if ([self.active[@"id"] isEqualToString:pid]) { self.active = a.firstObject; [self save]; [self reload:NO]; }
    else { [self save]; [self notify]; }
}
- (void)activate:(NSString *)pid {
    for (NSDictionary *p in self.playlists) if ([p[@"id"] isEqualToString:pid]) self.active = p;
    [self save];
    [TVEPG.shared reset];
    [self reload:NO];
}

- (void)importFile:(NSURL *)url name:(NSString *)name {
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSString *pid = NSUUID.UUID.UUIDString;
    NSString *dest = [self.dir stringByAppendingPathComponent:[NSString stringWithFormat:@"file-%@.m3u", pid]];
    [NSFileManager.defaultManager copyItemAtURL:url toURL:[NSURL fileURLWithPath:dest] error:nil];
    if (scoped) [url stopAccessingSecurityScopedResource];
    [self addPlaylist:@{@"id": pid, @"type": @"file", @"name": name.length ? name : L(@"قائمة من ملف"), @"path": dest.lastPathComponent}];
}

#pragma mark - الوصول للمحتوى

- (NSArray<TVItem *> *)items:(TVKind)kind { return self.byKind[kind]; }
- (NSArray<NSString *> *)groups:(TVKind)kind { return self.groupsByKind[kind]; }
- (TVItem *)itemWithUid:(NSString *)uid { return self.byUid[uid]; }

- (void)install:(NSDictionary *)lists {
    NSMutableArray *kinds = [NSMutableArray array], *groups = [NSMutableArray array];
    NSMutableDictionary *uids = [NSMutableDictionary dictionary];
    for (NSString *k in @[@"live", @"movie", @"series"]) {
        NSMutableArray *a = [NSMutableArray array];
        NSMutableOrderedSet *g = [NSMutableOrderedSet orderedSet];
        for (NSDictionary *d in lists[k]) {
            TVItem *i = [TVItem fromDict:d];
            [a addObject:i];
            if (i.uid) uids[i.uid] = i;
            if (i.group.length) [g addObject:i.group];
        }
        [kinds addObject:a]; [groups addObject:g.array];
    }
    @synchronized (self) {
        self.byKind = kinds; self.groupsByKind = groups; self.byUid = uids;
        self.account = lists[@"account"];
        self.epgURL = lists[@"epg"];
    }
}

- (void)reload:(BOOL)force {
    NSDictionary *p = self.active;
    NSInteger token = ++self.loadToken;
    if (!p) { [self install:@{}]; self.loading = NO; self.loadError = nil; [self notify]; return; }
    NSString *cache = [self cachePath:p[@"id"]];
    NSDictionary *at = [NSFileManager.defaultManager attributesOfItemAtPath:cache error:nil];
    BOOL fresh = at && -at.fileModificationDate.timeIntervalSinceNow < 3600 * 12;
    if (at && !force) {
        // عرض النسخة المحفوظة فوراً
        NSData *d = [NSData dataWithContentsOfFile:cache];
        NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if (j) { [self install:j]; self.loadError = nil; [self notify]; if (fresh) return; }
    } else {
        [self install:@{}];
    }
    self.loading = YES; self.loadError = nil;
    [self notify];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *err = nil;
        NSDictionary *lists = nil;
        @try {
            lists = [p[@"type"] isEqualToString:@"xtream"] ? [self loadXtream:p err:&err] : [self loadM3U:p err:&err];
        } @catch (NSException *e) { err = L(@"حدث خطأ أثناء قراءة القائمة."); }
        if (token != self.loadToken) return;
        if (lists) {
            NSData *js = [NSJSONSerialization dataWithJSONObject:lists options:0 error:nil];
            [js writeToFile:cache atomically:YES];
            [self install:lists];
        }
        self.loading = NO;
        self.loadError = lists ? nil : err;
        [self notify];
    });
}

// قبول شهادات السيرفرات الخاصة (كثير من سيرفرات القنوات شهادتها غير موثّقة، والتطبيقات الأخرى تقبلها)
- (void)URLSession:(NSURLSession *)session didReceiveChallenge:(NSURLAuthenticationChallenge *)ch completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))done {
    if ([ch.protectionSpace.authenticationMethod isEqualToString:NSURLAuthenticationMethodServerTrust] && ch.protectionSpace.serverTrust)
        done(NSURLSessionAuthChallengeUseCredential, [NSURLCredential credentialForTrust:ch.protectionSpace.serverTrust]);
    else done(NSURLSessionAuthChallengePerformDefaultHandling, nil);
}

- (NSData *)fetch:(NSURL *)u ua:(NSString *)ua code:(NSInteger *)code error:(NSError **)error {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:u];
    [r setValue:ua forHTTPHeaderField:@"User-Agent"];
    [r setValue:@"*/*" forHTTPHeaderField:@"Accept"];
    __block NSData *out = nil; __block NSInteger c = 0; __block NSError *ne = nil;
    dispatch_semaphore_t s = dispatch_semaphore_create(0);
    [[self.session dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *res, NSError *e) {
        c = [res isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)res).statusCode : 0; out = d; ne = e; dispatch_semaphore_signal(s);
    }] resume];
    dispatch_semaphore_wait(s, DISPATCH_TIME_FOREVER);
    *code = c; *error = ne;
    return out;
}

- (NSData *)get:(NSString *)url err:(NSString **)err {
    NSURL *u = [NSURL URLWithString:url];
    if (!u) u = [NSURL URLWithString:[url stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]];
    if (!u) { if (err) *err = L(@"الرابط غير صحيح."); return nil; }
    // بعض السيرفرات ترفض أسماء برامج معيّنة، فنجرب أكثر من اسم، ونجرب البروتوكول الآخر إذا فشل الاتصال الآمن
    NSMutableArray *uas = [NSMutableArray arrayWithObject:self.userAgent];
    for (NSString *x in @[@"IPTVSmartersPro", @"VLC/3.0.20 LibVLC/3.0.20", @"okhttp/4.12.0", @"Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"]) if (![uas containsObject:x]) [uas addObject:x];
    NSMutableArray<NSURL *> *urls = [NSMutableArray arrayWithObject:u];
    NSURLComponents *alt = [NSURLComponents componentsWithURL:u resolvingAgainstBaseURL:NO];
    if ([alt.scheme.lowercaseString isEqualToString:@"https"]) { alt.scheme = @"http"; if (alt.URL) [urls addObject:alt.URL]; }
    NSData *out = nil; NSInteger code = 0; NSError *ne = nil;
    for (NSURL *tu in urls) {
        for (NSString *ua in uas) {
            out = [self fetch:tu ua:ua code:&code error:&ne];
            if (!ne && code < 400 && out.length) { if (![ua isEqualToString:self.userAgent]) [self rememberUA:ua]; return out; }
            // خطأ الاسم أو الإنترنت لا يتغير بتغيير اسم البرنامج
            if (ne && (ne.code == NSURLErrorNotConnectedToInternet || ne.code == NSURLErrorCannotFindHost || ne.code == NSURLErrorDNSLookupFailed || ne.code == NSURLErrorTimedOut)) break;
            if (code == 404 || code == 401) break;
        }
        if (ne && (ne.code == NSURLErrorNotConnectedToInternet || ne.code == NSURLErrorCannotFindHost || ne.code == NSURLErrorDNSLookupFailed)) break;
    }
    if (err) {
        if (code == 401 || code == 403) *err = L(@"السيرفر رفض الدخول. تأكد من اسم المستخدم وكلمة السر أو أن الاشتراك فعّال.");
        else if (code == 404) *err = L(@"الرابط غير موجود على السيرفر.");
        else if (code >= 400) *err = [NSString stringWithFormat:L(@"السيرفر أعاد خطأ (رمز %@)."), TVNum(code, 0)];
        else if (ne) {
            NSString *why;
            switch (ne.code) {
                case NSURLErrorNotConnectedToInternet: why = L(@"الجهاز غير متصل بالإنترنت، أو أن التطبيق ممنوع من استخدام البيانات في إعدادات الجهاز."); break;
                case NSURLErrorCannotFindHost: case NSURLErrorDNSLookupFailed: why = L(@"لم يُعثر على عنوان السيرفر. تأكد من كتابة الرابط بدون أخطاء."); break;
                case NSURLErrorCannotConnectToHost: why = L(@"السيرفر لا يستجيب على هذا المنفذ. تأكد من رقم المنفذ بعد النقطتين."); break;
                case NSURLErrorTimedOut: why = L(@"انتهت مهلة الاتصال، السيرفر بطيء أو متوقف الآن."); break;
                case NSURLErrorNetworkConnectionLost: why = L(@"انقطع الاتصال بالسيرفر أثناء التحميل."); break;
                case NSURLErrorSecureConnectionFailed: case NSURLErrorServerCertificateUntrusted: case NSURLErrorServerCertificateHasBadDate: case NSURLErrorServerCertificateNotYetValid: case NSURLErrorServerCertificateHasUnknownRoot: why = L(@"فشل الاتصال الآمن بالسيرفر. جرّب كتابة الرابط بـ http بدل https."); break;
                case NSURLErrorAppTransportSecurityRequiresSecureConnection: why = L(@"النظام منع الاتصال غير الآمن."); break;
                default: why = L(@"تعذّر الاتصال بالسيرفر. تأكد من الإنترنت ومن رابط السيرفر.");
            }
            *err = [NSString stringWithFormat:@"%@\n(%@ %@)", why, L(@"رمز الخطأ"), @(ne.code)];
        } else *err = L(@"السيرفر لم يُرجع أي بيانات.");
    }
    return nil;
}

#pragma mark - إم ثري يو

static NSDictionary *parseAttrs(NSString *line) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    static NSRegularExpression *re; static dispatch_once_t o;
    dispatch_once(&o, ^{ re = [NSRegularExpression regularExpressionWithPattern:@"([A-Za-z0-9_-]+)=\"([^\"]*)\"" options:0 error:nil]; });
    for (NSTextCheckingResult *m in [re matchesInString:line options:0 range:NSMakeRange(0, line.length)])
        d[[[line substringWithRange:[m rangeAtIndex:1]] lowercaseString]] = [line substringWithRange:[m rangeAtIndex:2]];
    return d;
}

static NSString *nameAfterComma(NSString *line) {
    // الاسم بعد آخر فاصلة خارج علامات التنصيص
    BOOL inQ = NO; NSInteger idx = -1;
    for (NSUInteger i = 0; i < line.length; i++) { unichar c = [line characterAtIndex:i]; if (c == '"') inQ = !inQ; else if (c == ',' && !inQ) idx = i; }
    if (idx < 0) return @"";
    return [[line substringFromIndex:idx + 1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
}

static TVKind classify(NSString *url, NSString *group) {
    NSString *u = url.lowercaseString;
    if ([u containsString:@"/series/"]) return TVKindSeries;
    if ([u containsString:@"/movie/"]) return TVKindMovie;
    NSString *path = [[u componentsSeparatedByString:@"?"].firstObject pathExtension];
    if ([@[@"mp4", @"mkv", @"avi", @"mov", @"m4v", @"wmv", @"flv", @"webm"] containsObject:path]) return TVKindMovie;
    return TVKindLive;
}

- (NSDictionary *)loadM3U:(NSDictionary *)p err:(NSString **)err {
    NSData *data;
    if ([p[@"type"] isEqualToString:@"file"]) data = [NSData dataWithContentsOfFile:[self.dir stringByAppendingPathComponent:p[@"path"]]];
    else data = [self get:TVCleanURL(p[@"url"]) err:err];
    if (!data) { if (err && !*err) *err = L(@"تعذّر قراءة القائمة."); return nil; }
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    if (![text containsString:@"#EXTINF"]) { if (err) *err = L(@"الملف ليس قائمة قنوات صحيحة."); return nil; }
    return [TVStore parseM3U:text pid:p[@"id"]];
}

+ (NSDictionary *)parseM3U:(NSString *)text pid:(NSString *)pid {
    NSMutableArray *live = [NSMutableArray array], *movies = [NSMutableArray array];
    NSMutableDictionary *shows = [NSMutableDictionary dictionary];
    NSMutableArray *showOrder = [NSMutableArray array];
    __block NSDictionary *cur = nil; __block NSString *curName = nil, *grp = nil, *epg = nil;
    __block NSInteger n = 0;
    NSRegularExpression *se = [NSRegularExpression regularExpressionWithPattern:@"^(.*?)[\\s._-]*S(\\d{1,2})\\s*E(\\d{1,3})" options:NSRegularExpressionCaseInsensitive error:nil];
    [text enumerateLinesUsingBlock:^(NSString *raw, BOOL *stop) {
        NSString *line = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!line.length) return;
        if ([line hasPrefix:@"#EXTM3U"]) { NSDictionary *a = parseAttrs(line); epg = a[@"url-tvg"] ?: a[@"x-tvg-url"]; return; }
        if ([line hasPrefix:@"#EXTINF"]) { cur = parseAttrs(line); curName = nameAfterComma(line); grp = nil; return; }
        if ([line hasPrefix:@"#EXTGRP:"]) { grp = [line substringFromIndex:8]; return; }
        if ([line hasPrefix:@"#"]) return;
        if (!cur) return;
        NSString *name = curName.length ? curName : (cur[@"tvg-name"] ?: L(@"بدون اسم"));
        NSString *group = cur[@"group-title"] ?: grp ?: L(@"بدون تصنيف");
        TVKind k = classify(line, group);
        NSMutableDictionary *d = [@{@"k": @(k), @"name": name, @"group": group, @"url": line, @"uid": TVMD5(line)} mutableCopy];
        if ([cur[@"tvg-logo"] length]) d[@"logo"] = cur[@"tvg-logo"];
        if ([cur[@"tvg-id"] length]) d[@"epgId"] = cur[@"tvg-id"];
        if (k == TVKindLive) { d[@"n"] = @(++n); [live addObject:d]; }
        else if (k == TVKindMovie) [movies addObject:d];
        else {
            NSTextCheckingResult *m = [se firstMatchInString:name options:0 range:NSMakeRange(0, name.length)];
            NSString *show = m ? [[name substringWithRange:[m rangeAtIndex:1]] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] : name;
            if (!show.length) show = name;
            d[@"se"] = m ? @([[name substringWithRange:[m rangeAtIndex:2]] intValue]) : @1;
            d[@"ep"] = m ? @([[name substringWithRange:[m rangeAtIndex:3]] intValue]) : @(shows[show] ? [shows[show][@"eps"] count] + 1 : 1);
            NSMutableDictionary *s = shows[show];
            if (!s) {
                s = [@{@"k": @(TVKindSeries), @"name": show, @"group": group, @"uid": TVMD5([@"show:" stringByAppendingString:show]), @"eps": [NSMutableArray array]} mutableCopy];
                if (d[@"logo"]) s[@"logo"] = d[@"logo"];
                shows[show] = s; [showOrder addObject:show];
            }
            [s[@"eps"] addObject:d];
        }
        cur = nil;
    }];
    NSMutableArray *series = [NSMutableArray array];
    for (NSString *k in showOrder) [series addObject:shows[k]];
    NSMutableDictionary *out = [@{@"live": live, @"movie": movies, @"series": series} mutableCopy];
    if (epg.length) out[@"epg"] = [epg componentsSeparatedByString:@","].firstObject;
    return out;
}

#pragma mark - إكستريم (اشتراكات السيرفرات: مباشر، أفلام، مسلسلات)

// تنظيف رابط السيرفر: علامات الاتجاه المخفية، الأرقام العربية، المسافات، والمسارات الزائدة
NSString *TVCleanURL(NSString *s) {
    if (!s) return @"";
    NSMutableString *m = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c == 0x200E || c == 0x200F || c == 0x061C || (c >= 0x202A && c <= 0x202E) || (c >= 0x2066 && c <= 0x2069) || c == 0xFEFF || c == 0x200B || c == ' ' || c == '\n' || c == '\t' || c == 0xA0) continue;
        if (c >= 0x0660 && c <= 0x0669) c = '0' + (c - 0x0660);
        else if (c >= 0x06F0 && c <= 0x06F9) c = '0' + (c - 0x06F0);
        else if (c == 0xFF1A || c == 0x061B) c = ':';
        else if (c == 0x060C) c = ',';
        [m appendFormat:@"%C", c];
    }
    return m;
}

- (NSString *)base:(NSDictionary *)p {
    NSString *s = TVCleanURL(p[@"server"]);
    if (![s.lowercaseString hasPrefix:@"http://"] && ![s.lowercaseString hasPrefix:@"https://"]) {
        NSRange r = [s rangeOfString:@"://"];
        if (r.location != NSNotFound) s = [s substringFromIndex:NSMaxRange(r)];
        s = [@"http://" stringByAppendingString:s];
    }
    NSURLComponents *c = [NSURLComponents componentsWithString:s];
    if (c) {
        c.query = nil; c.fragment = nil;
        NSString *path = c.path ?: @"";
        for (NSString *end in @[@"/player_api.php", @"/get.php", @"/xmltv.php", @"/panel_api.php", @"/live/", @"/movie/", @"/series/", @"/c/", @"/portal.php", @"/stalker_portal"]) {
            NSRange r = [path rangeOfString:end options:NSCaseInsensitiveSearch];
            if (r.location != NSNotFound) { path = [path substringToIndex:r.location]; break; }
        }
        c.path = path;
        s = c.string ?: s;
    }
    while ([s hasSuffix:@"/"]) s = [s substringToIndex:s.length - 1];
    return s;
}
static NSString *qenc(NSString *s) {
    NSMutableString *m = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) { unichar c = [s characterAtIndex:i]; if (c == 0x200E || c == 0x200F || c == 0x061C || (c >= 0x202A && c <= 0x202E) || (c >= 0x2066 && c <= 0x2069) || c == 0xFEFF || c == 0x200B) continue; [m appendFormat:@"%C", c]; }
    NSString *t = [m stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return [t stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet] ?: @"";
}

- (NSString *)xtreamAPI:(NSString *)action extra:(NSString *)extra {
    NSDictionary *p = self.active;
    NSString *u = [NSString stringWithFormat:@"%@/player_api.php?username=%@&password=%@", [self base:p], qenc(p[@"user"]), qenc(p[@"pass"])];
    if (action) u = [u stringByAppendingFormat:@"&action=%@", action];
    if (extra) u = [u stringByAppendingString:extra];
    return u;
}

- (id)xjson:(NSDictionary *)p action:(NSString *)action err:(NSString **)err {
    NSString *u = [NSString stringWithFormat:@"%@/player_api.php?username=%@&password=%@%@", [self base:p], qenc(p[@"user"]), qenc(p[@"pass"]), action ? [@"&action=" stringByAppendingString:action] : @""];
    NSData *d = [self get:u err:err];
    return d ? [NSJSONSerialization JSONObjectWithData:d options:NSJSONReadingAllowFragments error:nil] : nil;
}

- (NSDictionary *)loadXtream:(NSDictionary *)p err:(NSString **)err {
    NSDictionary *auth = [self xjson:p action:nil err:err];
    if (![auth isKindOfClass:NSDictionary.class] || !auth[@"user_info"]) { if (err && !*err) *err = L(@"تعذّر الدخول إلى السيرفر. تأكد من الرابط واسم المستخدم وكلمة السر."); return nil; }
    NSDictionary *ui = auth[@"user_info"];
    if ([ui[@"auth"] intValue] == 0) { if (err) *err = L(@"اسم المستخدم أو كلمة السر غير صحيحة."); return nil; }
    NSString *status = S(ui[@"status"]) ?: @"";
    if (status.length && ![status.lowercaseString isEqualToString:@"active"]) { if (err) *err = [NSString stringWithFormat:L(@"الاشتراك غير فعّال (%@)."), status]; return nil; }
    NSMutableDictionary *account = [NSMutableDictionary dictionary];
    account[@"status"] = status;
    if (S(ui[@"exp_date"])) account[@"exp"] = S(ui[@"exp_date"]);
    if (S(ui[@"max_connections"])) account[@"max"] = S(ui[@"max_connections"]);
    if (S(ui[@"active_cons"])) account[@"active"] = S(ui[@"active_cons"]);
    NSArray *formats = [ui[@"allowed_output_formats"] isKindOfClass:NSArray.class] ? ui[@"allowed_output_formats"] : @[];
    NSString *fmtPref = [self pref:@"livefmt"] ?: @"ts";
    NSString *liveExt = [formats containsObject:fmtPref] || !formats.count ? fmtPref : ([formats containsObject:@"ts"] ? @"ts" : formats.firstObject ?: @"ts");
    NSString *b = [self base:p], *u = qenc(p[@"user"]), *pw = qenc(p[@"pass"]);
    NSString *pid = p[@"id"];

    NSMutableDictionary *(^cats)(NSString *) = ^NSMutableDictionary *(NSString *action) {
        NSMutableDictionary *m = [NSMutableDictionary dictionary];
        NSArray *a = [self xjson:p action:action err:nil];
        if ([a isKindOfClass:NSArray.class]) for (NSDictionary *c in a) if (S(c[@"category_id"])) m[S(c[@"category_id"])] = S(c[@"category_name"]) ?: @"";
        return m;
    };
    // ترتيب التصنيفات كما في السيرفر
    NSArray *(^catOrder)(NSString *) = ^NSArray *(NSString *action) {
        NSMutableArray *o = [NSMutableArray array];
        NSArray *a = [self xjson:p action:action err:nil];
        if ([a isKindOfClass:NSArray.class]) for (NSDictionary *c in a) if (S(c[@"category_name"])) [o addObject:S(c[@"category_name"])];
        return o;
    };

    NSMutableArray *live = [NSMutableArray array], *movies = [NSMutableArray array], *series = [NSMutableArray array];
    NSDictionary *lc = cats(@"get_live_categories");
    NSArray *ls = [self xjson:p action:@"get_live_streams" err:nil];
    if ([ls isKindOfClass:NSArray.class]) for (NSDictionary *x in ls) {
        NSString *sid = S(x[@"stream_id"]); if (!sid) continue;
        NSMutableDictionary *d = [@{@"k": @(TVKindLive), @"name": S(x[@"name"]) ?: @"", @"streamId": sid, @"uid": [NSString stringWithFormat:@"x:%@:l:%@", pid, sid],
                                    @"group": lc[S(x[@"category_id"]) ?: @""] ?: L(@"بدون تصنيف"),
                                    @"url": [NSString stringWithFormat:@"%@/live/%@/%@/%@.%@", b, u, pw, sid, liveExt]} mutableCopy];
        if (S(x[@"stream_icon"])) d[@"logo"] = S(x[@"stream_icon"]);
        if (S(x[@"epg_channel_id"])) d[@"epgId"] = S(x[@"epg_channel_id"]);
        if (S(x[@"num"])) d[@"n"] = @([S(x[@"num"]) integerValue]);
        [live addObject:d];
    }
    NSDictionary *vc = cats(@"get_vod_categories");
    NSArray *vs = [self xjson:p action:@"get_vod_streams" err:nil];
    if ([vs isKindOfClass:NSArray.class]) for (NSDictionary *x in vs) {
        NSString *sid = S(x[@"stream_id"]); if (!sid) continue;
        NSString *ext = S(x[@"container_extension"]) ?: @"mp4";
        NSMutableDictionary *d = [@{@"k": @(TVKindMovie), @"name": S(x[@"name"]) ?: @"", @"streamId": sid, @"ext": ext, @"uid": [NSString stringWithFormat:@"x:%@:m:%@", pid, sid],
                                    @"group": vc[S(x[@"category_id"]) ?: @""] ?: L(@"بدون تصنيف"),
                                    @"url": [NSString stringWithFormat:@"%@/movie/%@/%@/%@.%@", b, u, pw, sid, ext]} mutableCopy];
        if (S(x[@"stream_icon"])) d[@"logo"] = S(x[@"stream_icon"]);
        if (S(x[@"rating"]) && [S(x[@"rating"]) doubleValue] > 0) d[@"rating"] = S(x[@"rating"]);
        if (S(x[@"year"])) d[@"year"] = S(x[@"year"]);
        [movies addObject:d];
    }
    NSDictionary *sc = cats(@"get_series_categories");
    NSArray *ss = [self xjson:p action:@"get_series" err:nil];
    if ([ss isKindOfClass:NSArray.class]) for (NSDictionary *x in ss) {
        NSString *sid = S(x[@"series_id"]); if (!sid) continue;
        NSMutableDictionary *d = [@{@"k": @(TVKindSeries), @"name": S(x[@"name"]) ?: @"", @"seriesId": sid, @"uid": [NSString stringWithFormat:@"x:%@:s:%@", pid, sid],
                                    @"group": sc[S(x[@"category_id"]) ?: @""] ?: L(@"بدون تصنيف")} mutableCopy];
        if (S(x[@"cover"])) d[@"logo"] = S(x[@"cover"]);
        if (S(x[@"plot"])) d[@"plot"] = S(x[@"plot"]);
        if (S(x[@"rating"]) && [S(x[@"rating"]) doubleValue] > 0) d[@"rating"] = S(x[@"rating"]);
        NSString *rd = S(x[@"releaseDate"]) ?: S(x[@"release_date"]);
        if (rd.length >= 4) d[@"year"] = [rd substringToIndex:4];
        [series addObject:d];
    }
    if (!live.count && !movies.count && !series.count) { if (err) *err = L(@"السيرفر لم يرسل أي محتوى."); return nil; }
    // ترتيب العناصر حسب ترتيب التصنيفات في السيرفر
    void (^sortBy)(NSMutableArray *, NSArray *) = ^(NSMutableArray *arr, NSArray *order) {
        NSMutableDictionary *rank = [NSMutableDictionary dictionary];
        [order enumerateObjectsUsingBlock:^(NSString *g, NSUInteger i, BOOL *st) { if (!rank[g]) rank[g] = @(i); }];
        [arr sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b2) {
            return [rank[a[@"group"]] ?: @(NSIntegerMax) compare:rank[b2[@"group"]] ?: @(NSIntegerMax)];
        }];
    };
    sortBy(live, catOrder(@"get_live_categories"));
    sortBy(movies, catOrder(@"get_vod_categories"));
    sortBy(series, catOrder(@"get_series_categories"));
    return @{@"live": live, @"movie": movies, @"series": series, @"account": account,
             @"epg": [NSString stringWithFormat:@"%@/xmltv.php?username=%@&password=%@", b, u, pw]};
}

- (void)seriesInfo:(TVItem *)s completion:(void (^)(NSDictionary *, NSArray<TVItem *> *, NSString *))done {
    if (s.episodes.count || !s.seriesId) {
        NSArray *eps = [s.episodes sortedArrayUsingComparator:^NSComparisonResult(TVItem *a, TVItem *b) {
            if (a.season != b.season) return a.season < b.season ? NSOrderedAscending : NSOrderedDescending;
            return a.episode < b.episode ? NSOrderedAscending : a.episode > b.episode ? NSOrderedDescending : NSOrderedSame;
        }];
        done(@{}, eps ?: @[], nil); return;
    }
    NSDictionary *p = self.active;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *err = nil;
        NSDictionary *j = [self xjson:p action:[@"get_series_info&series_id=" stringByAppendingString:s.seriesId] err:&err];
        NSMutableArray *eps = [NSMutableArray array];
        NSMutableDictionary *info = [NSMutableDictionary dictionary];
        if ([j isKindOfClass:NSDictionary.class]) {
            NSDictionary *in = [j[@"info"] isKindOfClass:NSDictionary.class] ? j[@"info"] : @{};
            for (NSString *k in @[@"plot", @"genre", @"cast", @"director", @"rating", @"releaseDate", @"cover", @"backdrop_path"]) {
                id v = in[k];
                if ([v isKindOfClass:NSArray.class]) v = [v firstObject];
                if (S(v)) info[k] = S(v);
            }
            NSString *b = [self base:p], *u = qenc(p[@"user"]), *pw = qenc(p[@"pass"]);
            id E = j[@"episodes"];
            NSMutableArray *groups = [NSMutableArray array];
            if ([E isKindOfClass:NSDictionary.class]) for (NSString *k in E) [groups addObject:@[k, E[k]]];
            else if ([E isKindOfClass:NSArray.class]) [E enumerateObjectsUsingBlock:^(id o, NSUInteger i, BOOL *st) { [groups addObject:@[[NSString stringWithFormat:@"%lu", (unsigned long)i + 1], o]]; }];
            for (NSArray *g in groups) {
                if (![g[1] isKindOfClass:NSArray.class]) continue;
                for (NSDictionary *e in g[1]) {
                    NSString *eid = S(e[@"id"]); if (!eid) continue;
                    TVItem *it = [TVItem new];
                    it.kind = TVKindSeries;
                    it.ext = S(e[@"container_extension"]) ?: @"mp4";
                    it.streamId = eid;
                    it.uid = [NSString stringWithFormat:@"x:%@:e:%@", p[@"id"], eid];
                    it.season = [S(e[@"season"]) ?: g[0] intValue];
                    it.episode = [S(e[@"episode_num"]) intValue];
                    it.name = S(e[@"title"]) ?: [NSString stringWithFormat:L(@"الحلقة %@"), TVNum(it.episode, 0)];
                    NSDictionary *ei = [e[@"info"] isKindOfClass:NSDictionary.class] ? e[@"info"] : @{};
                    it.plot = S(ei[@"plot"]);
                    it.logo = S(ei[@"movie_image"]) ?: S(info[@"cover"]);
                    it.rating = S(ei[@"duration"]);
                    it.url = [NSString stringWithFormat:@"%@/series/%@/%@/%@.%@", b, u, pw, eid, it.ext];
                    it.group = s.name;
                    [eps addObject:it];
                }
            }
            [eps sortUsingComparator:^NSComparisonResult(TVItem *a, TVItem *b2) {
                if (a.season != b2.season) return a.season < b2.season ? NSOrderedAscending : NSOrderedDescending;
                return a.episode < b2.episode ? NSOrderedAscending : a.episode > b2.episode ? NSOrderedDescending : NSOrderedSame;
            }];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(info, eps, eps.count ? nil : (err ?: L(@"لا توجد حلقات لهذا المسلسل."))); });
    });
}

#pragma mark - المفضلة والسجل

- (NSString *)pid { return self.active[@"id"] ?: @"none"; }
- (NSMutableArray *)listFor:(NSString *)key {
    NSMutableArray *a = self.state[key][self.pid];
    if (![a isKindOfClass:NSMutableArray.class]) { a = [NSMutableArray arrayWithArray:a ?: @[]]; self.state[key][self.pid] = a; }
    return a;
}
- (BOOL)isFav:(TVItem *)i { for (NSDictionary *d in [self listFor:@"favs"]) if ([d[@"uid"] isEqualToString:i.uid]) return YES; return NO; }
- (void)toggleFav:(TVItem *)i {
    NSMutableArray *a = [self listFor:@"favs"];
    NSUInteger idx = [a indexOfObjectPassingTest:^BOOL(NSDictionary *d, NSUInteger x, BOOL *s) { return [d[@"uid"] isEqualToString:i.uid]; }];
    if (idx != NSNotFound) [a removeObjectAtIndex:idx]; else [a addObject:i.dict];
    [self save];
    dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:TVFavsChanged object:nil]; });
}
- (NSArray<TVItem *> *)fromDicts:(NSArray *)arr kind:(TVKind)kind {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *d in arr) {
        if ([d[@"k"] integerValue] != kind) continue;
        TVItem *live = self.byUid[d[@"uid"]];
        [out addObject:live ?: [TVItem fromDict:d]];
    }
    return out;
}
- (NSArray<TVItem *> *)favorites:(TVKind)kind { return [self fromDicts:[self listFor:@"favs"] kind:kind]; }
- (void)addRecent:(TVItem *)i {
    NSMutableArray *a = [self listFor:@"recents"];
    NSUInteger idx = [a indexOfObjectPassingTest:^BOOL(NSDictionary *d, NSUInteger x, BOOL *s) { return [d[@"uid"] isEqualToString:i.uid]; }];
    if (idx != NSNotFound) [a removeObjectAtIndex:idx];
    NSMutableDictionary *d = [i.dict mutableCopy]; [d removeObjectForKey:@"eps"];
    [a insertObject:d atIndex:0];
    while (a.count > 40) [a removeLastObject];
    [self save];
}
- (NSArray<TVItem *> *)recents:(TVKind)kind { return [self fromDicts:[self listFor:@"recents"] kind:kind]; }
- (double)resumeFor:(NSString *)uid { return [self.state[@"resume"][uid][@"p"] doubleValue]; }
- (float)progressFor:(NSString *)uid {
    NSDictionary *r = self.state[@"resume"][uid];
    double p = [r[@"p"] doubleValue], d = [r[@"d"] doubleValue];
    return d > 0 ? (float)MIN(1, p / d) : 0;
}
- (void)setResume:(double)pos duration:(double)dur forUid:(NSString *)uid {
    if (!uid) return;
    if (dur > 0 && pos > dur - 60) [self.state[@"resume"] removeObjectForKey:uid];
    else self.state[@"resume"][uid] = @{@"p": @(pos), @"d": @(dur)};
    [self save];
}

@end
