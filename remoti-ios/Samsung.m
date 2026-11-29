#import "RMPriv.h"

// تلفزيونات سامسونج (نظام تايزن): اتصال ويب سوكت على المنفذ ٨٠٠٢ المشفّر أو ٨٠٠١

// معلومات الجهاز من واجهة التلفزيون المحلية (الاسم، الموديل، عنوان الإيقاظ)
NSDictionary *RMSamsungInfo(NSString *ip, double timeout) {
    NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"http://%@:8001/api/v2/", ip]];
    if (!u) return nil;
    NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    c.timeoutIntervalForRequest = timeout; c.timeoutIntervalForResource = timeout + 1;
    NSURLSession *s = [NSURLSession sessionWithConfiguration:c];
    __block NSDictionary *out = nil;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    [[s dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        id j = d ? RMClean([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
        NSDictionary *dev = [j isKindOfClass:NSDictionary.class] && [j[@"device"] isKindOfClass:NSDictionary.class] ? j[@"device"] : nil;
        if (dev) {
            NSMutableDictionary *m = [NSMutableDictionary dictionary];
            NSString *model = [dev[@"modelName"] isKindOfClass:NSString.class] ? dev[@"modelName"] : ([dev[@"model"] isKindOfClass:NSString.class] ? dev[@"model"] : nil);
            if (model) m[@"model"] = model;
            if ([dev[@"wifiMac"] isKindOfClass:NSString.class]) m[@"mac"] = [dev[@"wifiMac"] uppercaseString];
            if ([dev[@"name"] isKindOfClass:NSString.class]) m[@"name"] = dev[@"name"];
            if ([dev[@"PowerState"] isKindOfClass:NSString.class]) m[@"power"] = dev[@"PowerState"];
            out = m;
        }
        dispatch_semaphore_signal(sem);
    }] resume];
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)((timeout + 1.5) * NSEC_PER_SEC)));
    [s finishTasksAndInvalidate];
    return out;
}

// أسماء أزرار الريموت ← رموز سامسونج
static NSString *sgKey(NSString *n) {
    static NSDictionary *m; static dispatch_once_t o;
    dispatch_once(&o, ^{
        m = @{@"UP": @"KEY_UP", @"DOWN": @"KEY_DOWN", @"LEFT": @"KEY_LEFT", @"RIGHT": @"KEY_RIGHT", @"ENTER": @"KEY_ENTER",
              @"BACK": @"KEY_RETURN", @"HOME": @"KEY_HOME", @"MENU": @"KEY_MENU", @"EXIT": @"KEY_EXIT", @"QMENU": @"KEY_TOOLS",
              @"MUTE": @"KEY_MUTE", @"VOLUMEUP": @"KEY_VOLUP", @"VOLUMEDOWN": @"KEY_VOLDOWN", @"CHANNELUP": @"KEY_CHUP", @"CHANNELDOWN": @"KEY_CHDOWN",
              @"PLAY": @"KEY_PLAY", @"PAUSE": @"KEY_PAUSE", @"REWIND": @"KEY_REWIND", @"FASTFORWARD": @"KEY_FF", @"STOP": @"KEY_STOP",
              @"RED": @"KEY_RED", @"GREEN": @"KEY_GREEN", @"YELLOW": @"KEY_YELLOW", @"BLUE": @"KEY_CYAN",
              @"INPUT_HUB": @"KEY_SOURCE", @"INFO": @"KEY_INFO", @"GUIDE": @"KEY_GUIDE", @"POWER": @"KEY_POWER", @"DASH": @"KEY_MINUS"};
    });
    if ([n hasPrefix:@"KEY_"]) return n;
    if (n.length == 1 && [n characterAtIndex:0] >= '0' && [n characterAtIndex:0] <= '9') return [@"KEY_" stringByAppendingString:n];
    return m[n];
}

// تطبيقات معروفة لو التلفزيون ما رجّع قائمته
static NSArray *sgKnownApps(void) {
    return @[@{@"id": @"3201907018807", @"title": @"نتفليكس", @"bgColor": @"#E50914"},
             @{@"id": @"111299001912", @"title": @"يوتيوب", @"bgColor": @"#FF0000"},
             @{@"id": @"3201910019365", @"title": @"برايم فيديو", @"bgColor": @"#00A8E1"},
             @{@"id": @"3201901017640", @"title": @"ديزني بلس", @"bgColor": @"#113CCF"},
             @{@"id": @"3201807016597", @"title": @"أبل تي في", @"bgColor": @"#222222"},
             @{@"id": @"3201606009684", @"title": @"سبوتيفاي", @"bgColor": @"#1DB954"}];
}

@implementation RMLG (Samsung)

- (BOOL)sg { return [self.device.kind isEqualToString:@"samsung"]; }

- (void)sgOpen {
    RMTrace([NSString stringWithFormat:@"sg open alt=%d", self.alt]);
    self.state = RMConnConnecting;
    NSString *name = [[@"Remoti iPhone" dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
    name = [name stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
    NSString *u = !self.alt
        ? [NSString stringWithFormat:@"wss://%@:8002/api/v2/channels/samsung.remote.control?name=%@%@", self.device.ip, name, self.device.key.length ? [@"&token=" stringByAppendingString:self.device.key] : @""]
        : [NSString stringWithFormat:@"ws://%@:8001/api/v2/channels/samsung.remote.control?name=%@", self.device.ip, name];
    NSURL *wu = [NSURL URLWithString:u];
    if (!wu) { self.error = @"عنوان التلفزيون غير صالح."; self.state = RMConnFailed; return; }
    RMSocket *sock = [[RMSocket alloc] initWithURL:wu];
    self.ws = sock;
    __weak typeof(self) w = self; __weak RMSocket *ws = sock;
    sock.onOpen = ^{
        RMTrace(@"sg socket open");
        // إذا ما عندنا إذن من قبل، التلفزيون يعرض طلب السماح الحين
        if (!w.device.key.length && w.state == RMConnConnecting) w.state = RMConnPairing;
    };
    sock.onMessage = ^(NSString *t) {
        if (ws != w.ws) return;
        id j = RMClean([NSJSONSerialization JSONObjectWithData:[t dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil]);
        if ([j isKindOfClass:NSDictionary.class]) [w sgHandle:j];
    };
    sock.onClose = ^(NSString *why) { if (ws == w.ws) [w failed:why]; };
    [sock start];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (ws && ws == w.ws && w.state == RMConnConnecting) { [ws close]; [w failed:@"التلفزيون ما رد"]; }
    });
    // انتظار الموافقة على التلفزيون له حد
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (ws && ws == w.ws && w.state == RMConnPairing) { w.ws = nil; [ws close]; w.error = @"ما وصلت الموافقة من التلفزيون. اضغط «إعادة» واختر «سماح» على الشاشة."; w.state = RMConnFailed; }
    });
    [self schedulePing:sock];
}

- (void)sgHandle:(NSDictionary *)m {
    NSString *ev = [m[@"event"] isKindOfClass:NSString.class] ? m[@"event"] : @"";
    RMTrace([@"sg rx " stringByAppendingString:ev]);
    NSDictionary *data = [m[@"data"] isKindOfClass:NSDictionary.class] ? m[@"data"] : @{};
    if ([ev isEqualToString:@"ms.channel.connect"]) {
        if ([data[@"token"] isKindOfClass:NSString.class] && [data[@"token"] length]) self.device.key = data[@"token"];
        else if ([data[@"token"] respondsToSelector:@selector(stringValue)]) self.device.key = [data[@"token"] stringValue];
        [RMStore.shared saveDevice:self.device];
        self.attempt = 0;
        self.state = RMConnReady;
        [self sgAfterConnect];
        return;
    }
    if ([ev isEqualToString:@"ms.channel.unauthorized"]) {
        self.ws = nil;
        self.error = @"التلفزيون رفض الاتصال. اضغط «إعادة» واختر «سماح» على الشاشة، أو من إعدادات التلفزيون: عام ← مدير الأجهزة الخارجية ← قائمة اتصال الأجهزة، واسمح للآيفون.";
        if (self.device.key.length) { self.device.key = @""; [RMStore.shared saveDevice:self.device]; }
        self.state = RMConnFailed;
        return;
    }
    if ([ev isEqualToString:@"ms.channel.timeOut"]) {
        self.ws = nil; self.error = @"انتهت مهلة الموافقة على التلفزيون. اضغط «إعادة» واختر «سماح».";
        self.state = RMConnFailed; return;
    }
    if ([ev isEqualToString:@"ed.installedApp.get"]) {
        NSArray *list = [data[@"data"] isKindOfClass:NSArray.class] ? data[@"data"] : @[];
        NSMutableArray *ok = [NSMutableArray array];
        for (NSDictionary *a in list) {
            if (![a isKindOfClass:NSDictionary.class] || ![a[@"appId"] isKindOfClass:NSString.class] || ![a[@"name"] isKindOfClass:NSString.class]) continue;
            self.sgApps[a[@"appId"]] = a[@"app_type"] ?: @2;
            [ok addObject:@{@"id": a[@"appId"], @"title": a[@"name"]}];
        }
        if (ok.count) { self.apps = ok; [self changed]; }
    }
}

- (void)sgAfterConnect {
    RMTrace(@"sg afterConnect");
    if (!self.sgApps) self.sgApps = [NSMutableDictionary dictionary];
    self.apps = sgKnownApps();
    self.inputs = @[@{@"id": @"KEY_SOURCE", @"label": @"المصادر"}, @{@"id": @"KEY_HDMI1", @"label": @"إتش دي إم آي ١"}, @{@"id": @"KEY_HDMI2", @"label": @"إتش دي إم آي ٢"},
                    @{@"id": @"KEY_HDMI3", @"label": @"إتش دي إم آي ٣"}, @{@"id": @"KEY_HDMI4", @"label": @"إتش دي إم آي ٤"}, @{@"id": @"KEY_TV", @"label": @"التلفزيون"}];
    [self changed];
    [self sgSend:@{@"method": @"ms.channel.emit", @"params": @{@"event": @"ed.installedApp.get", @"to": @"host"}}];
    RMDevice *d = self.device; NSString *ip = d.ip;
    __weak typeof(self) w = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSDictionary *info = RMSamsungInfo(ip, 3);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!info || w.device != d) return;
            if ([info[@"model"] length]) d.model = info[@"model"];
            if ([info[@"mac"] length] >= 17) d.mac = info[@"mac"];
            [RMStore.shared saveDevice:d]; [w changed];
        });
    });
}

- (void)sgSend:(NSDictionary *)d {
    if (!self.ws || self.state != RMConnReady) return;
    NSData *j = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
    [self.ws send:[[NSString alloc] initWithData:j encoding:NSUTF8StringEncoding]];
}
- (void)sgButton:(NSString *)name {
    NSString *k = sgKey(name);
    if (!k) { RMTrace([@"sg no key " stringByAppendingString:name ?: @""]); return; }
    [self sgSend:@{@"method": @"ms.remote.control", @"params": @{@"Cmd": @"Click", @"DataOfCmd": k, @"Option": @"false", @"TypeOfRemote": @"SendRemoteKey"}}];
}
- (void)sgMove:(CGFloat)dx dy:(CGFloat)dy {
    [self sgSend:@{@"method": @"ms.remote.control", @"params": @{@"Cmd": @"Move", @"Position": @{@"x": @((int)round(dx)), @"y": @((int)round(dy)), @"Time": [NSString stringWithFormat:@"%.0f", NSDate.date.timeIntervalSince1970 * 1000]}, @"TypeOfRemote": @"ProcessMouseDevice"}}];
}
- (void)sgClick {
    [self sgSend:@{@"method": @"ms.remote.control", @"params": @{@"Cmd": @"LeftClick", @"TypeOfRemote": @"ProcessMouseDevice"}}];
}
- (void)sgLaunch:(NSString *)appId {
    id type = self.sgApps[appId];
    NSString *action = type && [type integerValue] == 4 ? @"NATIVE_LAUNCH" : @"DEEP_LINK";
    [self sgSend:@{@"method": @"ms.channel.emit", @"params": @{@"event": @"ed.apps.launch", @"to": @"host", @"data": @{@"appId": appId, @"action_type": action}}}];
}
- (void)sgType:(NSString *)t {
    NSString *b = [[t dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
    [self sgSend:@{@"method": @"ms.remote.control", @"params": @{@"Cmd": b, @"DataOfCmd": @"base64", @"TypeOfRemote": @"SendInputString"}}];
    [self sgSend:@{@"method": @"ms.remote.control", @"params": @{@"TypeOfRemote": @"SendInputEnd"}}];
}
@end
