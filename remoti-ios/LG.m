#import "RMPriv.h"
#import <ifaddrs.h>
#import <arpa/inet.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <fcntl.h>
#import <poll.h>
#import <sys/resource.h>
#import <unistd.h>

#import <signal.h>
#import <execinfo.h>

// تقرير الأعطال: آخر الخطوات + سبب العطل، يظهر في التشغيل التالي
static char gTrail[2048];
void RMTrace(NSString *msg) {
    NSString *cur = [NSString stringWithUTF8String:gTrail] ?: @"";
    NSString *n = [[cur stringByAppendingFormat:@"%@\n", msg] copy];
    if (n.length > 1500) n = [n substringFromIndex:n.length - 1500];
    strlcpy(gTrail, n.UTF8String ?: "", sizeof gTrail);
    static NSString *tp; static dispatch_once_t o;
    dispatch_once(&o, ^{ tp = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"trail.txt"]; });
    [n writeToFile:tp atomically:NO encoding:NSUTF8StringEncoding error:nil];
}
NSString *RMLastTrail(void) {
    NSString *tp = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"trail.txt"];
    return [NSString stringWithContentsOfFile:tp encoding:NSUTF8StringEncoding error:nil];
}
static NSString *crashPath(void) { return [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"crash.txt"]; }
static char gCrashPath[1024];
static void onException(NSException *e) {
    NSString *r = [NSString stringWithFormat:@"%@: %@\n\n%@\n\n%@", e.name, e.reason, [NSString stringWithUTF8String:gTrail], [[e.callStackSymbols subarrayWithRange:NSMakeRange(0, MIN(25, e.callStackSymbols.count))] componentsJoinedByString:@"\n"]];
    [r writeToFile:crashPath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
static void onSignal(int sig) {
    int fd = open(gCrashPath, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd >= 0) {
        char head[64]; int n = snprintf(head, sizeof head, "signal %d\n\n", sig); write(fd, head, n);
        write(fd, gTrail, strlen(gTrail)); write(fd, "\n", 1);
        void *bt[30]; int c = backtrace(bt, 30); backtrace_symbols_fd(bt, c, fd);
        close(fd);
    }
    signal(sig, SIG_DFL); raise(sig);
}
void RMInstallCrashReporter(void) {
    static char altstack[65536]; stack_t ss = {0}; ss.ss_sp = altstack; ss.ss_size = sizeof altstack; sigaltstack(&ss, NULL);
    strlcpy(gCrashPath, crashPath().UTF8String, sizeof gCrashPath);
    NSSetUncaughtExceptionHandler(&onException);
    int sigs[] = {SIGSEGV, SIGBUS, SIGABRT, SIGILL, SIGFPE, SIGTRAP};
    for (int i = 0; i < 6; i++) { struct sigaction sa = {0}; sa.sa_handler = onSignal; sa.sa_flags = SA_ONSTACK; sigaction(sigs[i], &sa, NULL); }
    signal(SIGPIPE, SIG_IGN);
}
NSString *RMTakeCrash(void) {
    NSString *s = [NSString stringWithContentsOfFile:crashPath() encoding:NSUTF8StringEncoding error:nil];
    [NSFileManager.defaultManager removeItemAtPath:crashPath() error:nil];
    return s;
}
// بيانات التلفزيون فيها قيم فارغة أحياناً: نحذفها قبل الاستخدام
id RMClean(id o) {
    if ([o isKindOfClass:NSDictionary.class]) { NSMutableDictionary *d = [NSMutableDictionary dictionary]; [(NSDictionary *)o enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *st) { if (v != NSNull.null) d[k] = RMClean(v); }]; return d; }
    if ([o isKindOfClass:NSArray.class]) { NSMutableArray *a = [NSMutableArray array]; for (id v in o) if (v != NSNull.null) [a addObject:RMClean(v)]; return a; }
    return o;
}

UIFont *RMFont(CGFloat s, UIFontWeight w) { return [UIFont systemFontOfSize:s weight:w]; }
NSString *RMNum(NSInteger n) {
    NSString *s = [NSString stringWithFormat:@"%ld", (long)n];
    NSMutableString *o = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) { unichar c = [s characterAtIndex:i]; if (c >= '0' && c <= '9') c = 0x0660 + (c - '0'); [o appendFormat:@"%C", c]; }
    return o;
}
void RMHaptic(int k) {
    if (k == 2) [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    else [[[UIImpactFeedbackGenerator alloc] initWithStyle:k == 1 ? UIImpactFeedbackStyleMedium : UIImpactFeedbackStyleLight] impactOccurred];
}
UIAlertController *RMAlert(NSString *t, NSString *m) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:t message:m preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"حسناً" style:UIAlertActionStyleCancel handler:nil]];
    return a;
}

#pragma mark - الأجهزة المحفوظة

@implementation RMDevice
- (NSDictionary *)dict {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (NSString *k in @[@"uid", @"name", @"ip", @"model", @"key", @"mac", @"kind"]) { id v = [self valueForKey:k]; if (v) d[k] = v; }
    return d;
}
+ (instancetype)fromDict:(NSDictionary *)d {
    RMDevice *x = [RMDevice new];
    for (NSString *k in @[@"uid", @"name", @"ip", @"model", @"key", @"mac", @"kind"]) if ([d[k] isKindOfClass:NSString.class]) [x setValue:d[k] forKey:k];
    if (!x.uid) x.uid = NSUUID.UUID.UUIDString;
    return x;
}
@end

@implementation RMStore
+ (instancetype)shared { static RMStore *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [RMStore new]; }); return s; }
- (NSUserDefaults *)ud { return NSUserDefaults.standardUserDefaults; }
- (NSArray<RMDevice *> *)devices {
    NSMutableArray *o = [NSMutableArray array];
    for (NSDictionary *d in [self.ud arrayForKey:@"rm_devices"] ?: @[]) [o addObject:[RMDevice fromDict:d]];
    return o;
}
- (RMDevice *)current {
    NSString *u = [self.ud stringForKey:@"rm_current"];
    for (RMDevice *d in self.devices) if ([d.uid isEqualToString:u]) return d;
    return self.devices.firstObject;
}
- (void)setCurrent:(RMDevice *)d { [self.ud setObject:d.uid forKey:@"rm_current"]; }
- (void)saveDevice:(RMDevice *)d {
    NSMutableArray *a = [[self.ud arrayForKey:@"rm_devices"] ?: @[] mutableCopy];
    NSInteger i = [a indexOfObjectPassingTest:^BOOL(NSDictionary *x, NSUInteger j, BOOL *s) { return [x[@"uid"] isEqual:d.uid] || [x[@"ip"] isEqual:d.ip]; }];
    if (i == NSNotFound) [a addObject:d.dict]; else { if (!d.key) d.key = a[i][@"key"]; d.uid = a[i][@"uid"]; a[i] = d.dict; }
    [self.ud setObject:a forKey:@"rm_devices"];
}
- (void)removeDevice:(RMDevice *)d {
    NSMutableArray *a = [[self.ud arrayForKey:@"rm_devices"] ?: @[] mutableCopy];
    [a filterUsingPredicate:[NSPredicate predicateWithFormat:@"uid != %@", d.uid]];
    [self.ud setObject:a forKey:@"rm_devices"];
}
- (NSArray *)presetsFor:(RMDevice *)d { return [self.ud arrayForKey:[@"rm_presets_" stringByAppendingString:d.uid ?: @""]] ?: @[]; }
- (void)setPresets:(NSArray *)p for:(RMDevice *)d { [self.ud setObject:p forKey:[@"rm_presets_" stringByAppendingString:d.uid ?: @""]]; }
@end

#pragma mark - تصريح الاقتران (نفس تطبيق إل جي الرسمي)

static NSDictionary *registerPayload(NSString *key) {
    NSString *sig = @"eyJhbGdvcml0aG0iOiJSU0EtU0hBMjU2Iiwia2V5SWQiOiJ0ZXN0LXNpZ25pbmctY2VydCIsInNpZ25hdHVyZVZlcnNpb24iOjF9.hrVRgjCwXVvE2OOSpDZ58hR+59aFNwYDyjQgKk3auukd7pcegmE2CzPCa0bJ0ZsRAcKkCTJrWo5iDzNhMBWRyaMOv5zWSrthlf7G128qvIlpMT0YNY+n/FaOHE73uLrS/g7swl3/qH/BGFG2Hu4RlL48eb3lLKqTt2xKHdCs6Cd4RMfJPYnzgvI4BNrFUKsjkcu+WD4OO2A27Pq1n50cMchmcaXadJhGrOqH5YmHdOCj5NSHzJYrsW0HPlpuAx/ECMeIZYDh6RMqaFM2DXzdKX9NmmyqzJ3o/0lkk/N97gfVRLW5hA29yeAwaCViZNCP8iC9aO0q9fQojoa7NQnAtw==";
    NSDictionary *manifest = @{
        @"appVersion": @"1.1", @"manifestVersion": @1,
        @"permissions": @[@"LAUNCH", @"LAUNCH_WEBAPP", @"APP_TO_APP", @"CLOSE", @"TEST_OPEN", @"TEST_PROTECTED", @"CONTROL_AUDIO", @"CONTROL_DISPLAY",
                          @"CONTROL_INPUT_JOYSTICK", @"CONTROL_INPUT_MEDIA_RECORDING", @"CONTROL_INPUT_MEDIA_PLAYBACK", @"CONTROL_INPUT_TV", @"CONTROL_POWER",
                          @"CONTROL_TV_SCREEN", @"READ_APP_STATUS", @"READ_CURRENT_CHANNEL", @"READ_INPUT_DEVICE_LIST", @"READ_NETWORK_STATE", @"READ_RUNNING_APPS",
                          @"READ_TV_CHANNEL_LIST", @"WRITE_NOTIFICATION_TOAST", @"READ_POWER_STATE", @"READ_COUNTRY_INFO", @"CONTROL_INPUT_TEXT",
                          @"CONTROL_MOUSE_AND_KEYBOARD", @"READ_INSTALLED_APPS", @"READ_SETTINGS", @"READ_STORAGE_DEVICE_LIST"],
        @"signatures": @[@{@"signature": sig, @"signatureVersion": @1}],
        @"signed": @{@"appId": @"com.lge.test", @"created": @"20140509",
                     @"localizedAppNames": @{@"": @"LG Remote App", @"ko-KR": @"리모컨 앱", @"zxx-XX": @"ЛГ Rэмotэ AПП"},
                     @"localizedVendorNames": @{@"": @"LG Electronics"},
                     @"permissions": @[@"TEST_SECURE", @"CONTROL_INPUT_TEXT", @"CONTROL_MOUSE_AND_KEYBOARD", @"READ_INSTALLED_APPS", @"READ_LGE_SDX",
                                       @"READ_NOTIFICATIONS", @"SEARCH", @"WRITE_SETTINGS", @"WRITE_NOTIFICATION_ALERT", @"CONTROL_POWER",
                                       @"READ_CURRENT_CHANNEL", @"READ_RUNNING_APPS", @"READ_UPDATE_INFO", @"UPDATE_FROM_REMOTE_APP",
                                       @"READ_LGE_TV_INPUT_EVENTS", @"READ_TV_CURRENT_TIME"],
                     @"serial": @"2f930e2d2cfe083771f68e4fe7bb07", @"vendorId": @"com.lge"}};
    NSMutableDictionary *p = [@{@"forcePairing": @NO, @"pairingType": @"PROMPT", @"manifest": manifest} mutableCopy];
    if (key.length) p[@"client-key"] = key;
    return p;
}

#pragma mark - الاتصال



@implementation RMLG
+ (instancetype)shared { static RMLG *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [RMLG new]; }); return s; }
- (instancetype)init {
    if ((self = [super init])) {
        NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration;
        _session = [NSURLSession sessionWithConfiguration:c];
        _handlers = [NSMutableDictionary dictionary]; _subs = [NSMutableDictionary dictionary];
        _volume = -1;
    }
    return self;
}
- (void)changed { [NSNotificationCenter.defaultCenter postNotificationName:RMStateChanged object:nil]; }
- (void)setState:(RMConn)s { _state = s; [self changed]; }

- (void)connect:(RMDevice *)d {
    RMTrace([NSString stringWithFormat:@"connect %@ key=%d", d.ip, d.key.length > 0]);
    [self disconnect];
    self.device = d; self.error = nil; self.attempt = 0; self.firstError = nil;
    self.apps = @[]; self.inputs = @[]; _picture = @{}; self.volume = -1; self.foregroundApp = nil; self.soundMode = nil; self.alt = NO; self.needCode = nil; self.ext = [NSMutableDictionary dictionary];
    if (d.key.length || (d.kind.length && ![d.kind isEqualToString:@"lg"])) { [self open]; return; }
    // جهاز ما تم ربطه بعد: نتأكد هل هو سامسونج قبل ما نحاول
    self.state = RMConnConnecting;
    NSString *ip = d.ip;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *info = RMDetect(ip);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.device != d) return;
            if (info && ![info[@"kind"] isEqualToString:@"lg"]) {
                d.kind = info[@"kind"];
                if (!d.name.length || [d.name isEqualToString:@"تلفزيون إل جي"]) d.name = [info[@"name"] length] ? info[@"name"] : RMKindName(d.kind);
                if ([info[@"model"] length]) d.model = info[@"model"];
                if ([info[@"mac"] length]) d.mac = info[@"mac"];
                [RMStore.shared saveDevice:d];
                RMTrace([@"detected " stringByAppendingString:d.kind]);
            }
            [self open];
        });
    });
}
- (void)open {
    if (self.notLG) { [self xOpen]; return; }
    RMTrace([NSString stringWithFormat:@"open alt=%d", self.alt]);
    self.state = RMConnConnecting;
    // الأجهزة الجديدة تقبل الاتصال المشفّر فقط، والقديمة غير المشفّر
    NSString *u = !self.alt ? [NSString stringWithFormat:@"wss://%@:3001/", self.device.ip] : [NSString stringWithFormat:@"ws://%@:3000/", self.device.ip];
    NSURL *wu = [NSURL URLWithString:u];
    if (!wu) { self.error = @"عنوان التلفزيون غير صالح."; self.state = RMConnFailed; return; }
    RMSocket *sock = [[RMSocket alloc] initWithURL:wu];
    self.ws = sock;
    __weak typeof(self) w = self; __weak RMSocket *ws = sock;
    sock.onOpen = ^{
        RMTrace(@"socket open");
        [w sendJSON:@{@"type": @"register", @"id": @"register_0", @"payload": registerPayload(w.device.key)}];
    };
    sock.onMessage = ^(NSString *t) {
        if (ws != w.ws) return;
        id j = RMClean([NSJSONSerialization JSONObjectWithData:[t dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil]);
        RMTrace([NSString stringWithFormat:@"rx %@ %@", [j isKindOfClass:NSDictionary.class] ? j[@"type"] : @"?", [j isKindOfClass:NSDictionary.class] ? j[@"id"] : @""]);
        if ([j isKindOfClass:NSDictionary.class]) [w handle:j];
    };
    sock.onClose = ^(NSString *why) { if (ws == w.ws) [w failed:why]; };
    [sock start];
    // إذا ما رد خلال ٨ ثوانٍ نجرب الطريقة الثانية
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (ws && ws == w.ws && w.state == RMConnConnecting) { [ws close]; [w failed:@"التلفزيون ما رد"]; }
    });
    [self schedulePing:sock];
}
// نبض كل ٢٠ ثانية حتى ما ينقطع الاتصال وأنت فاتح التطبيق
- (void)schedulePing:(RMSocket *)t {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (t != self.ws) return;
        [t ping]; [self.pointer ping];
        [self schedulePing:t];
    });
}
- (void)disconnect {
    if (self.device) [self xClose];
    self.gen++; self.needCode = nil;
    RMSocket *a = self.ws, *b = self.pointer;
    self.ws = nil; self.pointer = nil;
    [a close]; [b close];
    [self.handlers removeAllObjects]; [self.subs removeAllObjects];
    _state = RMConnOff;
}
- (void)sendJSON:(NSDictionary *)d {
    NSData *j = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
    [self.ws send:[[NSString alloc] initWithData:j encoding:NSUTF8StringEncoding]];
}
- (void)failed:(NSString *)why {
    RMTrace([@"failed: " stringByAppendingString:why ?: @""]);
    self.ws = nil;
    if (self.state == RMConnReady && self.attempt < 3) { self.attempt++; [self open]; return; }   // انقطع بعد ما كان شغّال
    if (self.state == RMConnConnecting && self.attempt < 1) { self.firstError = why; self.attempt++; self.alt = !self.alt; [self open]; return; }
    self.error = [NSString stringWithFormat:@"تعذّر الاتصال بالتلفزيون. تأكد إنه شغّال وعلى نفس الواي فاي.\n(%@%@)", self.firstError ? [self.firstError stringByAppendingString:@" / "] : @"", why ?: @""];
    self.state = RMConnFailed;
}
- (void)handle:(NSDictionary *)m {
    NSString *type = [m[@"type"] isKindOfClass:NSString.class] ? m[@"type"] : @"", *mid = [m[@"id"] description];
    NSDictionary *payload = [m[@"payload"] isKindOfClass:NSDictionary.class] ? m[@"payload"] : @{};
    if ([mid isEqualToString:@"register_0"]) {
        if ([type isEqualToString:@"response"] && [payload[@"pairingType"] isEqual:@"PROMPT"]) { self.state = RMConnPairing; return; }
        if ([type isEqualToString:@"registered"]) {
            if ([payload[@"client-key"] isKindOfClass:NSString.class]) self.device.key = payload[@"client-key"];
            [RMStore.shared saveDevice:self.device];
            self.attempt = 0;
            self.state = RMConnReady;
            [self afterConnect];
            return;
        }
        if ([type isEqualToString:@"error"]) {
            NSString *er = [m[@"error"] isKindOfClass:NSString.class] ? m[@"error"] : @"";
            self.error = [er containsString:@"rejected"] || [er containsString:@"cancel"] ? @"تم رفض الاقتران من التلفزيون." : [NSString stringWithFormat:@"التلفزيون رفض الاتصال: %@", er];
            if (self.device.key.length) { self.device.key = nil; [RMStore.shared saveDevice:self.device]; }
            self.state = RMConnFailed;
            return;
        }
    }
    void (^sub)(NSDictionary *) = self.subs[mid];
    if (sub) { sub(payload); return; }
    void (^h)(NSDictionary *, NSString *) = self.handlers[mid];
    if (h) {
        [self.handlers removeObjectForKey:mid];
        BOOL ok = ![type isEqualToString:@"error"] && ![payload[@"returnValue"] isEqual:@NO];
        h(payload, ok ? nil : @"تعذّر تنفيذ الأمر");
    }
}
- (void)request:(NSString *)uri payload:(NSDictionary *)p done:(void (^)(NSDictionary *, NSString *))done {
    if (self.notLG) { if (done) done(nil, @"غير مدعوم"); return; }
    if (!self.ws || self.state != RMConnReady) { if (done) done(nil, @"غير متصل"); return; }
    NSString *mid = [NSString stringWithFormat:@"r%ld", (long)++self.seq];
    if (done) self.handlers[mid] = [done copy];
    [self sendJSON:@{@"type": @"request", @"id": mid, @"uri": [@"ssap://" stringByAppendingString:uri], @"payload": p ?: @{}}];
}
- (void)subscribe:(NSString *)uri payload:(NSDictionary *)p handler:(void (^)(NSDictionary *))h {
    NSString *mid = [NSString stringWithFormat:@"s%ld", (long)++self.seq];
    self.subs[mid] = [h copy];
    [self sendJSON:@{@"type": @"subscribe", @"id": mid, @"uri": [@"ssap://" stringByAppendingString:uri], @"payload": p ?: @{}}];
}

- (void)afterConnect {
    RMTrace(@"afterConnect");
    __weak typeof(self) w = self;
    [self request:@"com.webos.service.networkinput/getPointerInputSocket" payload:nil done:^(NSDictionary *r, NSString *e) {
        [w openPointer:r[@"socketPath"] then:nil];
    }];
    [self request:@"system/getSystemInfo" payload:nil done:^(NSDictionary *r, NSString *e) {
        if ([r[@"modelName"] isKindOfClass:NSString.class]) { w.device.model = r[@"modelName"]; [RMStore.shared saveDevice:w.device]; [w changed]; }
    }];
    [self request:@"com.webos.service.connectionmanager/getinfo" payload:nil done:^(NSDictionary *r, NSString *e) {
        NSDictionary *wired = [r[@"wiredInfo"] isKindOfClass:NSDictionary.class] ? r[@"wiredInfo"] : @{}, *wifi = [r[@"wifiInfo"] isKindOfClass:NSDictionary.class] ? r[@"wifiInfo"] : @{};
        NSString *mac = wired[@"macAddress"]; if (![mac isKindOfClass:NSString.class] || [mac hasPrefix:@"00:00"]) mac = wifi[@"macAddress"];
        if ([mac isKindOfClass:NSString.class] && mac.length >= 17) { w.device.mac = mac; [RMStore.shared saveDevice:w.device]; }
    }];
    [self subscribe:@"audio/getVolume" payload:nil handler:^(NSDictionary *p) {
        NSDictionary *v = [p[@"volumeStatus"] isKindOfClass:NSDictionary.class] ? p[@"volumeStatus"] : p;
        id vol = v[@"volume"]; if ([vol respondsToSelector:@selector(integerValue)]) w.volume = [vol integerValue];
        id mu = v[@"muteStatus"] ?: v[@"muted"]; if ([mu respondsToSelector:@selector(boolValue)]) w.muted = [mu boolValue];
        [w changed];
    }];
    [self subscribe:@"com.webos.applicationManager/getForegroundAppInfo" payload:nil handler:^(NSDictionary *p) { w.foregroundApp = [p[@"appId"] isKindOfClass:NSString.class] ? p[@"appId"] : nil; [w changed]; }];
    [self request:@"com.webos.applicationManager/listLaunchPoints" payload:nil done:^(NSDictionary *r, NSString *e) {
        NSArray *a = [r[@"launchPoints"] isKindOfClass:NSArray.class] ? r[@"launchPoints"] : @[];
        NSMutableArray *ok = [NSMutableArray array];
        for (NSDictionary *x in a) if ([x isKindOfClass:NSDictionary.class] && [x[@"title"] isKindOfClass:NSString.class] && [x[@"id"] isKindOfClass:NSString.class] && [x[@"title"] length]) [ok addObject:x];
        w.apps = ok; [w changed];
    }];
    [self request:@"tv/getExternalInputList" payload:nil done:^(NSDictionary *r, NSString *e) {
        NSMutableArray *ok = [NSMutableArray array];
        for (NSDictionary *x in [r[@"devices"] isKindOfClass:NSArray.class] ? r[@"devices"] : @[]) if ([x isKindOfClass:NSDictionary.class] && [x[@"id"] isKindOfClass:NSString.class]) [ok addObject:x];
        w.inputs = ok; [w changed];
    }];
    [self refreshPicture];
}
- (void)openPointer:(NSString *)path then:(NSString *)msg {
    if (![path isKindOfClass:NSString.class] || !path.length) return;
    NSURL *pu = [NSURL URLWithString:path]; if (!pu) return;
    RMSocket *p = [[RMSocket alloc] initWithURL:pu];
    __weak typeof(self) w = self; __weak RMSocket *wp = p;
    p.onOpen = ^{ RMTrace(@"pointer open"); if (msg) [wp send:msg]; };
    p.onClose = ^(NSString *why) { if (w.pointer == wp) w.pointer = nil; };
    self.pointer = p;
    [p start];
}
- (void)refreshPicture {
    if (self.notLG) { [self xRefreshPicture]; return; }
    __weak typeof(self) w = self;
    [self request:@"settings/getSystemSettings" payload:@{@"category": @"picture", @"keys": @[@"pictureMode", @"backlight", @"brightness", @"contrast", @"color", @"sharpness"]} done:^(NSDictionary *r, NSString *e) {
        if ([r[@"settings"] isKindOfClass:NSDictionary.class]) { w.picture = r[@"settings"]; [w changed]; }
        RMTrace(@"picture ok");
    }];
    [self request:@"settings/getSystemSettings" payload:@{@"category": @"sound", @"keys": @[@"soundMode"]} done:^(NSDictionary *r, NSString *e) {
        NSDictionary *st = [r[@"settings"] isKindOfClass:NSDictionary.class] ? r[@"settings"] : @{};
        if ([st[@"soundMode"] isKindOfClass:NSString.class]) { w.soundMode = st[@"soundMode"]; [w changed]; }
    }];
}

#pragma mark أزرار الريموت والمؤشر

- (void)pointerSend:(NSString *)s {
    if (!self.pointer.isOpen) {
        // المؤشر غير جاهز: نطلبه من جديد ونرسل بعد ما يفتح
        __weak typeof(self) w = self;
        [self request:@"com.webos.service.networkinput/getPointerInputSocket" payload:nil done:^(NSDictionary *r, NSString *e) { [w openPointer:r[@"socketPath"] then:s]; }];
        return;
    }
    [self.pointer send:s];
}
- (void)button:(NSString *)name { if (self.notLG) { [self xButton:name]; return; } [self pointerSend:[NSString stringWithFormat:@"type:button\nname:%@\n\n", name]]; }
- (void)move:(CGFloat)dx dy:(CGFloat)dy { if (self.notLG) { [self xMove:dx dy:dy]; return; } [self pointerSend:[NSString stringWithFormat:@"type:move\ndx:%d\ndy:%d\ndown:0\n\n", (int)round(dx), (int)round(dy)]]; }
- (void)click { if (self.notLG) { [self xClick]; return; } [self pointerSend:@"type:click\n\n"]; }
- (void)scroll:(CGFloat)dy { if (self.notLG) return; [self pointerSend:[NSString stringWithFormat:@"type:scroll\ndx:0\ndy:%d\n\n", (int)round(dy)]]; }

#pragma mark إعدادات النظام (الصورة والصوت)

// أوامر النظام الداخلية تمر عبر نافذة تنبيه مخفية تُغلق فوراً (نفس طريقة المكتبات المفتوحة المعروفة)
- (void)luna:(NSString *)uri params:(NSDictionary *)params {
    if (self.notLG) return;
    NSString *l = [@"luna://" stringByAppendingString:uri];
    NSDictionary *p = @{@"message": @" ", @"buttons": @[@{@"label": @"", @"onClick": l, @"params": params}],
                        @"onclose": @{@"uri": l, @"params": params}, @"onfail": @{@"uri": l, @"params": params}};
    __weak typeof(self) w = self;
    [self request:@"system.notifications/createAlert" payload:p done:^(NSDictionary *r, NSString *e) {
        if (r[@"alertId"]) [w request:@"system.notifications/closeAlert" payload:@{@"alertId": r[@"alertId"]} done:nil];
    }];
}
- (void)changePicture:(NSDictionary *)settings {
    if (self.notLG) { [self xChangePicture:settings]; return; }
    NSMutableDictionary *pic = [self.picture mutableCopy] ?: [NSMutableDictionary dictionary];
    [pic addEntriesFromDictionary:settings]; self.picture = pic; [self changed];
    [self luna:@"com.webos.settingsservice/setSystemSettings" params:@{@"category": @"picture", @"settings": settings}];
    // بعد تغيير النظام القيم تختلف: نقرأها من جديد
    if (settings[@"pictureMode"]) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self refreshPicture]; });
}
- (void)changeSound:(NSDictionary *)settings {
    if (self.notLG) return;
    if (settings[@"soundMode"]) { self.soundMode = settings[@"soundMode"]; [self changed]; }
    [self luna:@"com.webos.settingsservice/setSystemSettings" params:@{@"category": @"sound", @"settings": settings}];
}
- (void)powerOff { if (self.notLG) { [self xPowerOff]; return; } [self request:@"system/turnOff" payload:nil done:nil]; }
- (void)launch:(NSString *)appId { if (self.notLG) { [self xLaunch:appId]; return; } [self request:@"system.launcher/launch" payload:@{@"id": appId} done:nil]; }
- (void)switchInput:(NSString *)i { if (self.notLG) { [self xInput:i]; return; } [self request:@"tv/switchInput" payload:@{@"inputId": i} done:nil]; }
- (void)typeText:(NSString *)t {
    if (self.notLG) { [self xType:t]; return; }
    [self request:@"com.webos.service.ime/insertText" payload:@{@"text": t, @"replace": @0} done:nil];
}
- (NSString *)kind { return self.device.kind.length ? self.device.kind : @"lg"; }
- (void)submitCode:(NSString *)c { [self xSubmitCode:c]; }
- (void)toast:(NSString *)msg { if (self.notLG) return; [self request:@"system.notifications/createToast" payload:@{@"message": msg} done:nil]; }

// التشغيل: رسالة إيقاظ عبر الشبكة (يحتاج تفعيل «التشغيل عبر الواي فاي» في التلفزيون)
- (void)wake:(RMDevice *)d {
    if (self.device == d && self.notLG) { [self xWake:d]; return; }
    RMWakeOnLan(d.mac, d.ip);
}
void RMWakeOnLan(NSString *macS, NSString *ip) {
    RMDevice *d = [RMDevice new]; d.mac = macS; d.ip = ip;
    if (d.mac.length < 17) return;
    NSArray *hex = [d.mac componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@":-"]];
    if (hex.count != 6) return;
    uint8_t mac[6]; for (int i = 0; i < 6; i++) mac[i] = (uint8_t)strtoul([hex[i] UTF8String], NULL, 16);
    NSMutableData *pd = [NSMutableData dataWithLength:102]; uint8_t *pp = pd.mutableBytes;
    memset(pp, 0xFF, 6); for (int i = 1; i <= 16; i++) memcpy(pp + i * 6, mac, 6);
    NSData *pkt = pd;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        int s = socket(AF_INET, SOCK_DGRAM, 0); if (s < 0) return;
        int yes = 1; setsockopt(s, SOL_SOCKET, SO_BROADCAST, &yes, sizeof yes);
        NSMutableArray *targets = [NSMutableArray arrayWithObjects:@"255.255.255.255", nil];
        NSArray *parts = [ip componentsSeparatedByString:@"."];
        if (parts.count == 4) { [targets addObject:[NSString stringWithFormat:@"%@.%@.%@.255", parts[0], parts[1], parts[2]]]; [targets addObject:ip]; }
        for (int round = 0; round < 3; round++) for (NSString *t in targets) for (NSNumber *port in @[@9, @7]) {
            struct sockaddr_in a = {0}; a.sin_family = AF_INET; a.sin_port = htons(port.intValue); inet_pton(AF_INET, t.UTF8String, &a.sin_addr);
            sendto(s, pkt.bytes, pkt.length, 0, (struct sockaddr *)&a, sizeof a);
        }
        close(s);
    });
}
@end

#pragma mark - البحث في الشبكة

NSString *RMLocalIP(void) {
    struct ifaddrs *ifs = NULL; NSString *ip = nil;
    if (getifaddrs(&ifs) == 0) {
        for (struct ifaddrs *i = ifs; i; i = i->ifa_next) {
            if (!i->ifa_addr || i->ifa_addr->sa_family != AF_INET) continue;
            if (strncmp(i->ifa_name, "en0", 3)) continue;
            char b[INET_ADDRSTRLEN]; inet_ntop(AF_INET, &((struct sockaddr_in *)i->ifa_addr)->sin_addr, b, sizeof b);
            ip = @(b);
        }
        freeifaddrs(ifs);
    }
    return ip;
}

// نجرب كل عناوين الشبكة مرة وحدة على منفذ تلفزيونات إل جي
NSArray<NSString *> *RMProbe(NSArray<NSString *> *ips, int port, int ms) {
    NSInteger n = ips.count; int *fds = calloc(n, sizeof(int)); struct pollfd *pf = calloc(n, sizeof(struct pollfd));
    for (NSInteger i = 0; i < n; i++) {
        int s = socket(AF_INET, SOCK_STREAM, 0); fds[i] = s;
        if (s < 0) { pf[i].fd = -1; continue; }
        fcntl(s, F_SETFL, fcntl(s, F_GETFL) | O_NONBLOCK);
        struct sockaddr_in a = {0}; a.sin_family = AF_INET; a.sin_port = htons(port); inet_pton(AF_INET, ips[i].UTF8String, &a.sin_addr);
        connect(s, (struct sockaddr *)&a, sizeof a);
        pf[i].fd = s; pf[i].events = POLLOUT;
    }
    NSMutableSet *ok = [NSMutableSet set];
    double end = CFAbsoluteTimeGetCurrent() + ms / 1000.0;
    while (CFAbsoluteTimeGetCurrent() < end) {
        int left = (int)((end - CFAbsoluteTimeGetCurrent()) * 1000); if (left <= 0) break;
        if (poll(pf, (nfds_t)n, left) <= 0) break;
        for (NSInteger i = 0; i < n; i++) {
            if (pf[i].fd < 0 || !(pf[i].revents & (POLLOUT | POLLERR | POLLHUP))) continue;
            int err = 0; socklen_t l = sizeof err; getsockopt(pf[i].fd, SOL_SOCKET, SO_ERROR, &err, &l);
            if (!err && (pf[i].revents & POLLOUT)) [ok addObject:ips[i]];
            close(pf[i].fd); pf[i].fd = -1;
        }
    }
    for (NSInteger i = 0; i < n; i++) if (pf[i].fd >= 0) close(pf[i].fd);
    free(fds); free(pf);
    return ok.allObjects;
}

void RMScan(void (^found)(NSString *, NSString *), void (^done)(void)) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        struct rlimit rl; if (getrlimit(RLIMIT_NOFILE, &rl) == 0 && rl.rlim_cur < 1024) { rl.rlim_cur = MIN((rlim_t)1024, rl.rlim_max); setrlimit(RLIMIT_NOFILE, &rl); }
        NSString *me = RMLocalIP();
        NSArray *p = [me componentsSeparatedByString:@"."];
        if (p.count == 4) {
            NSMutableArray *ips = [NSMutableArray array];
            for (int i = 1; i < 255; i++) { NSString *x = [NSString stringWithFormat:@"%@.%@.%@.%d", p[0], p[1], p[2], i]; if (![x isEqualToString:me]) [ips addObject:x]; }
            NSMutableSet *seen = [NSMutableSet set];
            // منافذ كل شركة: سامسونج ٨٠٠١، إل جي ٣٠٠١/٣٠٠٠، أندرويد وقوقل تي في ٦٤٦٦، روكو ٨٠٦٠
            for (NSNumber *port in @[@8001, @3001, @6466, @8060, @3000]) for (NSUInteger c = 0; c < ips.count; c += 200) {
                NSArray *chunk = [ips subarrayWithRange:NSMakeRange(c, MIN(200, ips.count - c))];
                for (NSString *ip in RMProbe(chunk, port.intValue, 900)) {
                    if ([seen containsObject:ip]) continue;
                    NSString *kind = @"lg";
                    if (port.intValue != 3001 && port.intValue != 3000) { NSDictionary *info = RMDetect(ip); if (!info) continue; kind = info[@"kind"]; }
                    [seen addObject:ip];
                    dispatch_async(dispatch_get_main_queue(), ^{ found(ip, kind); });
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(); });
    });
}
