#import "VG.h"
#import <Network/Network.h>
#import <dlfcn.h>

#pragma mark - التخزين: المواقع المحفوظة، السجل

static NSString *storeDir(void) {
    NSString *d = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"VG"];
    [NSFileManager.defaultManager createDirectoryAtPath:d withIntermediateDirectories:YES attributes:nil error:nil];
    return d;
}
static id cleanJSON(id o) {
    if ([o isKindOfClass:NSDictionary.class]) {
        NSMutableDictionary *m = [NSMutableDictionary dictionary];
        [o enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *s) { id c = cleanJSON(v); if (c) m[k] = c; }];
        return m;
    }
    if ([o isKindOfClass:NSArray.class]) {
        NSMutableArray *m = [NSMutableArray array];
        for (id v in o) { id c = cleanJSON(v); if (c) [m addObject:c]; }
        return m;
    }
    return [o isKindOfClass:NSNull.class] ? nil : o;
}
id VGCleanJSON(id o) { return cleanJSON(o); }

static NSMutableArray *loadArr(NSString *name) {
    NSData *d = [NSData dataWithContentsOfFile:[storeDir() stringByAppendingPathComponent:name]];
    id a = d ? cleanJSON([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
    return [a isKindOfClass:NSArray.class] ? [a mutableCopy] : [NSMutableArray array];
}
static void saveArr(NSArray *a, NSString *name) {
    NSData *d = [NSJSONSerialization dataWithJSONObject:a options:0 error:nil];
    [d writeToFile:[storeDir() stringByAppendingPathComponent:name] atomically:YES];
}

@implementation VGStore
+ (instancetype)shared {
    static VGStore *s; static dispatch_once_t o;
    dispatch_once(&o, ^{ s = [VGStore new]; s.bookmarks = loadArr(@"bookmarks.json"); s.history = loadArr(@"history.json"); });
    return s;
}
- (void)saveBookmarks { saveArr(self.bookmarks, @"bookmarks.json"); [NSNotificationCenter.defaultCenter postNotificationName:VGBookmarksChanged object:nil]; }
- (void)saveHistory { saveArr(self.history, @"history.json"); }
- (NSInteger)bookmarkIndex:(NSString *)url {
    if (!url.length) return NSNotFound;
    NSString *a = [url stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    for (NSUInteger i = 0; i < self.bookmarks.count; i++) {
        NSString *b = [self.bookmarks[i][@"url"] stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
        if ([a isEqualToString:b]) return i;
    }
    return NSNotFound;
}
- (void)addBookmark:(NSString *)url title:(NSString *)title {
    if (!url.length || [self bookmarkIndex:url] != NSNotFound) return;
    [self.bookmarks addObject:@{@"url": url, @"title": title.length ? title : ([NSURL URLWithString:url].host ?: url)}];
    [self saveBookmarks];
}
- (void)removeBookmark:(NSString *)url {
    NSInteger i = [self bookmarkIndex:url];
    if (i != NSNotFound) { [self.bookmarks removeObjectAtIndex:i]; [self saveBookmarks]; }
}
- (void)addHistory:(NSString *)url title:(NSString *)title {
    if (![url hasPrefix:@"http"]) return;
    NSDictionary *last = self.history.firstObject;
    double now = NSDate.date.timeIntervalSince1970;
    if ([last[@"url"] isEqualToString:url]) {
        self.history[0] = @{@"url": url, @"title": title.length ? title : (last[@"title"] ?: @""), @"t": @(now)};
    } else {
        [self.history insertObject:@{@"url": url, @"title": title ?: @"", @"t": @(now)} atIndex:0];
        if (self.history.count > 3000) [self.history removeObjectsInRange:NSMakeRange(3000, self.history.count - 3000)];
    }
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(saveHistory) object:nil];
    [self performSelector:@selector(saveHistory) withObject:nil afterDelay:1.5];
}
- (void)clearHistorySince:(double)t {
    if (t <= 0) [self.history removeAllObjects];
    else [self.history filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *h, NSDictionary *b) { return [h[@"t"] doubleValue] < t; }]];
    [self saveHistory];
}
@end

#pragma mark - الإعدادات

NSString *VGSearchURL(NSString *q) {
    NSString *e = [q stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];
    e = [e stringByReplacingOccurrencesOfString:@"&" withString:@"%26"];
    NSInteger engine = [NSUserDefaults.standardUserDefaults integerForKey:@"vg_engine"];
    if (engine == 1) return [@"https://duckduckgo.com/?q=" stringByAppendingString:e];
    if (engine == 2) return [@"https://www.bing.com/search?q=" stringByAppendingString:e];
    return [@"https://www.google.com/search?q=" stringByAppendingString:e];
}
NSString *VGEngineName(NSInteger i) {
    return @[L(@"جوجل"), L(@"دك دك غو (لا يتتبعك)"), L(@"بينغ")][MAX(0, MIN(2, i))];
}

#pragma mark - الاتصال الخاص (خادم وسيط يمر عبره كل التصفح والتحميل)

static WKWebsiteDataStore *gPrivStore;
WKWebsiteDataStore *VGPrivateStore(void) {
    if (!gPrivStore) { gPrivStore = WKWebsiteDataStore.nonPersistentDataStore; VGApplyProxy(); }
    return gPrivStore;
}
void VGForgetPrivateStore(void) { gPrivStore = nil; }

BOOL VGProxySupported(void) {
    return [NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){17, 0, 0}] && dlsym(RTLD_DEFAULT, "nw_proxy_config_create_socksv5") != NULL;
}
NSArray<NSDictionary *> *VGServers(void) {
    NSArray *a = cleanJSON([NSUserDefaults.standardUserDefaults arrayForKey:@"vg_servers"]);
    return [a isKindOfClass:NSArray.class] ? a : @[];
}
void VGSetServers(NSArray *a) { [NSUserDefaults.standardUserDefaults setObject:a forKey:@"vg_servers"]; }
NSDictionary *VGCurrentServer(void) {
    NSArray *s = VGServers();
    NSInteger i = [NSUserDefaults.standardUserDefaults integerForKey:@"vg_server_sel"];
    return (i >= 0 && i < (NSInteger)s.count) ? s[i] : s.firstObject;
}
BOOL VGProxyOn(void) { return [NSUserDefaults.standardUserDefaults boolForKey:@"vg_proxy_on"] && VGCurrentServer() && VGProxySupported(); }

static NSArray *configsFor(NSDictionary *srv) {
    if (!srv || !VGProxySupported()) return @[];
    NSString *host = srv[@"host"], *port = [NSString stringWithFormat:@"%@", srv[@"port"] ?: @""];
    if (!host.length || !port.integerValue) return @[];
    nw_endpoint_t ep = nw_endpoint_create_host(host.UTF8String, port.UTF8String);
    void *(*socks)(nw_endpoint_t) = dlsym(RTLD_DEFAULT, "nw_proxy_config_create_socksv5");
    void *(*http)(nw_endpoint_t, void *) = dlsym(RTLD_DEFAULT, "nw_proxy_config_create_http_connect");
    void (*cred)(void *, const char *, const char *) = dlsym(RTLD_DEFAULT, "nw_proxy_config_set_username_and_password");
    BOOL isHTTP = [srv[@"type"] isEqualToString:@"http"];
    void *raw = isHTTP ? (http ? http(ep, NULL) : NULL) : (socks ? socks(ep) : NULL);
    if (!raw) return @[];
    NSString *u = srv[@"user"], *p = srv[@"pass"];
    if (u.length && cred) cred(raw, u.UTF8String, (p ?: @"").UTF8String);
    id cfg = (__bridge_transfer id)raw;
    return @[cfg];
}
NSArray *VGProxyConfigs(void) { return VGProxyOn() ? configsFor(VGCurrentServer()) : @[]; }

void VGApplyProxyToSession(NSURLSessionConfiguration *c) {
    if (VGProxySupported() && [c respondsToSelector:NSSelectorFromString(@"setProxyConfigurations:")]) [c setValue:VGProxyConfigs() forKey:@"proxyConfigurations"];
}
void VGApplyProxy(void) {
    if (!VGProxySupported()) return;
    NSArray *cfg = VGProxyConfigs();
    for (WKWebsiteDataStore *s in gPrivStore ? @[WKWebsiteDataStore.defaultDataStore, gPrivStore] : @[WKWebsiteDataStore.defaultDataStore])
        if ([s respondsToSelector:NSSelectorFromString(@"setProxyConfigurations:")]) [s setValue:cfg forKey:@"proxyConfigurations"];
    [NSNotificationCenter.defaultCenter postNotificationName:VGProxyChanged object:nil];
}

// يفحص الخادم: يعيد عنوان الإنترنت الظاهر للمواقع والدولة
void VGTestServer(NSDictionary *srv, void (^done)(NSString *ip, NSString *country, NSString *err)) {
    NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    c.timeoutIntervalForRequest = 15;
    if (srv) {
        NSArray *cfg = configsFor(srv);
        if (!cfg.count) { done(nil, nil, L(@"بيانات الخادم غير مكتملة")); return; }
        [c setValue:cfg forKey:@"proxyConfigurations"];
    }
    NSURLSession *s = [NSURLSession sessionWithConfiguration:c];
    [[s dataTaskWithURL:[NSURL URLWithString:@"https://ipwho.is/?lang=ar"] completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSDictionary *j = d ? cleanJSON([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![j isKindOfClass:NSDictionary.class] || !j[@"ip"]) { done(nil, nil, e ? L(@"تعذّر الاتصال بالخادم. تأكد من العنوان والمنفذ واسم المستخدم وكلمة المرور.") : L(@"رد غير متوقع")); return; }
            NSString *flag = [j[@"flag"] isKindOfClass:NSDictionary.class] ? j[@"flag"][@"emoji"] : nil;
            NSString *country = [NSString stringWithFormat:@"%@ %@ — %@", flag ?: @"", j[@"country"] ?: @"", j[@"city"] ?: @""];
            done(j[@"ip"], country, nil);
        });
        [s finishTasksAndInvalidate];
    }] resume];
}

// يفهم رابط خادم مثل: socks5://user:pass@host:port أو host:port:user:pass
NSDictionary *VGParseServer(NSString *text) {
    NSString *s = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!s.length) return nil;
    NSString *type = @"socks";
    if ([s rangeOfString:@"://"].location != NSNotFound) {
        NSURL *u = [NSURL URLWithString:s];
        if (!u.host || !u.port) return nil;
        if ([u.scheme.lowercaseString hasPrefix:@"http"]) type = @"http";
        return @{@"name": u.host, @"type": type, @"host": u.host, @"port": u.port.stringValue,
                 @"user": u.user.stringByRemovingPercentEncoding ?: @"", @"pass": u.password.stringByRemovingPercentEncoding ?: @""};
    }
    NSArray *p = [s componentsSeparatedByString:@":"];
    if (p.count == 2 || p.count == 4) {
        if (![p[1] integerValue]) return nil;
        return @{@"name": p[0], @"type": type, @"host": p[0], @"port": p[1], @"user": p.count == 4 ? p[2] : @"", @"pass": p.count == 4 ? p[3] : @""};
    }
    return nil;
}
