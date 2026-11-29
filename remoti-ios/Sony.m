#import "RMPriv.h"

// تلفزيونات سوني برافيا: أوامر عبر الشبكة المحلية بالرمز المشترك (يُضبط في إعدادات التلفزيون)

static NSDictionary *snIRCCDefaults(void) {
    return @{@"Up": @"AAAAAQAAAAEAAAB0Aw==", @"Down": @"AAAAAQAAAAEAAAB1Aw==", @"Left": @"AAAAAQAAAAEAAAA0Aw==", @"Right": @"AAAAAQAAAAEAAAAzAw==",
             @"Confirm": @"AAAAAQAAAAEAAABlAw==", @"Return": @"AAAAAgAAAJcAAAAjAw==", @"Home": @"AAAAAQAAAAEAAABgAw==", @"Options": @"AAAAAgAAAJcAAAA2Aw==",
             @"Exit": @"AAAAAQAAAAEAAABjAw==", @"VolumeUp": @"AAAAAQAAAAEAAAASAw==", @"VolumeDown": @"AAAAAQAAAAEAAAATAw==", @"Mute": @"AAAAAQAAAAEAAAAUAw==",
             @"ChannelUp": @"AAAAAQAAAAEAAAAQAw==", @"ChannelDown": @"AAAAAQAAAAEAAAARAw==", @"Play": @"AAAAAgAAAJcAAAAaAw==", @"Pause": @"AAAAAgAAAJcAAAAZAw==",
             @"Stop": @"AAAAAgAAAJcAAAAYAw==", @"Rewind": @"AAAAAgAAAJcAAAAbAw==", @"Forward": @"AAAAAgAAAJcAAAAcAw==", @"Red": @"AAAAAgAAAJcAAAAlAw==",
             @"Green": @"AAAAAgAAAJcAAAAmAw==", @"Yellow": @"AAAAAgAAAJcAAAAnAw==", @"Blue": @"AAAAAgAAAJcAAAAkAw==", @"Input": @"AAAAAQAAAAEAAAAlAw==",
             @"PowerOff": @"AAAAAQAAAAEAAAAvAw==", @"Display": @"AAAAAQAAAAEAAAA6Aw==", @"GGuide": @"AAAAAQAAAAEAAAAOAw==", @"PictureMode": @"AAAAAQAAAAEAAABkAw==",
             @"ActionMenu": @"AAAAAgAAAMQAAABLAw==", @"Netflix": @"AAAAAgAAABoAAAB8Aw==",
             @"Num1": @"AAAAAQAAAAEAAAAAAw==", @"Num2": @"AAAAAQAAAAEAAAABAw==", @"Num3": @"AAAAAQAAAAEAAAACAw==", @"Num4": @"AAAAAQAAAAEAAAADAw==",
             @"Num5": @"AAAAAQAAAAEAAAAEAw==", @"Num6": @"AAAAAQAAAAEAAAAFAw==", @"Num7": @"AAAAAQAAAAEAAAAGAw==", @"Num8": @"AAAAAQAAAAEAAAAHAw==",
             @"Num9": @"AAAAAQAAAAEAAAAIAw==", @"Num0": @"AAAAAQAAAAEAAAAJAw=="};
}
static NSString *snName(NSString *n) {
    static NSDictionary *m; static dispatch_once_t o;
    dispatch_once(&o, ^{
        m = @{@"UP": @"Up", @"DOWN": @"Down", @"LEFT": @"Left", @"RIGHT": @"Right", @"ENTER": @"Confirm", @"BACK": @"Return", @"HOME": @"Home",
              @"MENU": @"ActionMenu", @"QMENU": @"Options", @"EXIT": @"Exit", @"MUTE": @"Mute", @"VOLUMEUP": @"VolumeUp", @"VOLUMEDOWN": @"VolumeDown",
              @"CHANNELUP": @"ChannelUp", @"CHANNELDOWN": @"ChannelDown", @"PLAY": @"Play", @"PAUSE": @"Pause", @"STOP": @"Stop", @"REWIND": @"Rewind",
              @"FASTFORWARD": @"Forward", @"RED": @"Red", @"GREEN": @"Green", @"YELLOW": @"Yellow", @"BLUE": @"Blue", @"INPUT_HUB": @"Input",
              @"INFO": @"Display", @"GUIDE": @"GGuide", @"POWER": @"PowerOff", @"PICMODE": @"PictureMode", @"SETTINGS": @"ActionMenu"};
    });
    if (n.length == 1 && [n characterAtIndex:0] >= '0' && [n characterAtIndex:0] <= '9') return [@"Num" stringByAppendingString:n];
    return m[n] ?: n;
}
// أنظمة الصورة في الواجهة ← أسماء سوني (بالأولوية)
static NSArray *snModesFor(NSString *ui) {
    NSDictionary *m = @{@"normal": @[@"standard"], @"vivid": @[@"vivid", @"dolbyVisionBright"], @"cinema": @[@"cinemaHome", @"cinema", @"dolbyVisionDark"],
                        @"filmMaker": @[@"cinemaPro", @"professional", @"custom"], @"sports": @[@"sports"], @"game": @[@"game"],
                        @"expert1": @[@"custom", @"cinemaPro"], @"expert2": @[@"cinemaPro", @"dolbyVisionDark"], @"eco": @[@"standard"]};
    return m[ui] ?: @[ui];
}
static NSString *snModeToUI(NSString *v) {
    NSDictionary *m = @{@"standard": @"normal", @"vivid": @"vivid", @"dolbyVisionBright": @"vivid", @"cinemaHome": @"cinema", @"cinema": @"cinema",
                        @"dolbyVisionDark": @"cinema", @"cinemaPro": @"filmMaker", @"professional": @"filmMaker", @"custom": @"expert1", @"sports": @"sports", @"game": @"game"};
    return m[v] ?: v;
}

@implementation RMLG (Sony)

- (NSDictionary *)snHeaders { return @{@"Content-Type": @"application/json; charset=UTF-8", @"X-Auth-PSK": self.device.key ?: @""}; }

- (void)sn:(NSString *)service method:(NSString *)method params:(NSArray *)params version:(NSString *)v done:(void (^)(NSArray *result, NSInteger err))done {
    NSDictionary *b = @{@"method": method, @"id": @(arc4random_uniform(1000) + 1), @"params": params ?: @[], @"version": v ?: @"1.0"};
    NSData *body = [NSJSONSerialization dataWithJSONObject:b options:0 error:nil];
    NSInteger g = self.gen;
    __weak typeof(self) w = self;
    RMHTTP(@"POST", [NSString stringWithFormat:@"http://%@/sony/%@", self.device.ip, service], self.snHeaders, body, 4, ^(NSInteger st, NSData *d) {
        if (w.gen != g) return;
        id j = d ? RMClean([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
        NSInteger err = st < 0 ? -1 : (st == 403 || st == 401 ? 403 : 0);
        if ([j isKindOfClass:NSDictionary.class] && [j[@"error"] isKindOfClass:NSArray.class] && [j[@"error"] count]) err = [j[@"error"][0] integerValue] ?: 1;
        NSArray *res = [j isKindOfClass:NSDictionary.class] && [j[@"result"] isKindOfClass:NSArray.class] ? j[@"result"] : nil;
        if (done) done(res, err);
    });
}

- (void)snOpen {
    RMTrace(@"sony open");
    if (!self.device.key.length) {
        self.needCode = @"sony"; self.state = RMConnPairing; return;
    }
    self.state = RMConnConnecting;
    __weak typeof(self) w = self;
    [self sn:@"system" method:@"getSystemInformation" params:nil version:@"1.0" done:^(NSArray *r, NSInteger err) {
        if (err == 403 || err == 40005) {
            w.device.key = @""; [RMStore.shared saveDevice:w.device];
            w.error = @"الرمز المشترك غير صحيح.";
            w.needCode = @"sony"; w.state = RMConnPairing; return;
        }
        if (err == -1 || (!r && err)) {
            w.error = @"تعذّر الاتصال بتلفزيون سوني. تأكد إنه شغّال وعلى نفس الواي فاي، وإن «التحكم عبر الشبكة» مفعّل فيه.";
            w.state = RMConnFailed; return;
        }
        NSDictionary *i = r.count && [r[0] isKindOfClass:NSDictionary.class] ? r[0] : @{};
        if ([i[@"model"] isKindOfClass:NSString.class]) w.device.model = i[@"model"];
        if ([i[@"macAddr"] isKindOfClass:NSString.class]) w.device.mac = [i[@"macAddr"] uppercaseString];
        [RMStore.shared saveDevice:w.device];
        w.state = RMConnReady;
        [w snAfterConnect];
    }];
}

- (void)snAfterConnect {
    __weak typeof(self) w = self;
    self.ext[@"ircc"] = snIRCCDefaults();
    [self sn:@"system" method:@"getRemoteControllerInfo" params:nil version:@"1.0" done:^(NSArray *r, NSInteger err) {
        if (r.count < 2 || ![r[1] isKindOfClass:NSArray.class]) return;
        NSMutableDictionary *m = [snIRCCDefaults() mutableCopy];
        for (NSDictionary *x in r[1]) if ([x isKindOfClass:NSDictionary.class] && [x[@"name"] isKindOfClass:NSString.class] && [x[@"value"] isKindOfClass:NSString.class]) m[x[@"name"]] = x[@"value"];
        w.ext[@"ircc"] = m;
    }];
    [self sn:@"appControl" method:@"getApplicationList" params:nil version:@"1.0" done:^(NSArray *r, NSInteger err) {
        NSArray *a = r.count && [r[0] isKindOfClass:NSArray.class] ? r[0] : @[];
        NSMutableArray *ok = [NSMutableArray array];
        for (NSDictionary *x in a) if ([x isKindOfClass:NSDictionary.class] && [x[@"uri"] isKindOfClass:NSString.class] && [x[@"title"] isKindOfClass:NSString.class])
            [ok addObject:@{@"id": x[@"uri"], @"title": x[@"title"], @"icon": [x[@"icon"] isKindOfClass:NSString.class] ? x[@"icon"] : @""}];
        w.apps = ok; [w changed];
    }];
    [self sn:@"avContent" method:@"getCurrentExternalInputsStatus" params:nil version:@"1.0" done:^(NSArray *r, NSInteger err) {
        NSArray *a = r.count && [r[0] isKindOfClass:NSArray.class] ? r[0] : @[];
        NSMutableArray *ok = [NSMutableArray array];
        for (NSDictionary *x in a) if ([x isKindOfClass:NSDictionary.class] && [x[@"uri"] isKindOfClass:NSString.class]) {
            NSString *t = [x[@"label"] isKindOfClass:NSString.class] && [x[@"label"] length] ? x[@"label"] : x[@"title"];
            [ok addObject:@{@"id": x[@"uri"], @"label": t ?: x[@"uri"], @"connected": x[@"connection"] ?: @NO}];
        }
        if (!ok.count) ok = [@[@{@"id": @"INPUT_HUB", @"label": @"المصادر"}] mutableCopy];
        w.inputs = ok; [w changed];
    }];
    [self snRefreshPicture];
    [self snPoll];
}
// متابعة الصوت كل ٥ ثوانٍ، ونعرف منها إذا انقطع التلفزيون
- (void)snPoll {
    NSInteger g = self.gen;
    __weak typeof(self) w = self;
    [self sn:@"audio" method:@"getVolumeInformation" params:nil version:@"1.0" done:^(NSArray *r, NSInteger err) {
        if (err == -1) {
            NSInteger miss = [w.ext[@"miss"] integerValue] + 1; w.ext[@"miss"] = @(miss);
            if (miss >= 2 && w.state == RMConnReady) { w.error = @"انقطع الاتصال بتلفزيون سوني."; w.state = RMConnFailed; return; }
        } else w.ext[@"miss"] = @0;
        NSArray *a = r.count && [r[0] isKindOfClass:NSArray.class] ? r[0] : @[];
        for (NSDictionary *x in a) if ([x isKindOfClass:NSDictionary.class] && ([x[@"target"] isEqual:@"speaker"] || a.count == 1)) {
            if ([x[@"volume"] respondsToSelector:@selector(integerValue)]) w.volume = [x[@"volume"] integerValue];
            if ([x[@"mute"] respondsToSelector:@selector(boolValue)]) w.muted = [x[@"mute"] boolValue];
            [w changed];
        }
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (w.gen == g && w.state == RMConnReady) [w snPoll];
    });
}
- (void)snClose {}

- (void)snButton:(NSString *)name {
    NSString *n = snName(name);
    NSString *code = self.ext[@"ircc"][n] ?: snIRCCDefaults()[n];
    if (!code && [n isEqualToString:@"ActionMenu"]) code = self.ext[@"ircc"][@"Options"] ?: snIRCCDefaults()[@"Options"];
    if (!code) { RMTrace([@"sony no key " stringByAppendingString:name ?: @""]); return; }
    NSString *xml = [NSString stringWithFormat:@"<?xml version=\"1.0\"?><s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\"><s:Body><u:X_SendIRCC xmlns:u=\"urn:schemas-sony-com:service:IRCC:1\"><IRCCCode>%@</IRCCCode></u:X_SendIRCC></s:Body></s:Envelope>", code];
    RMHTTP(@"POST", [NSString stringWithFormat:@"http://%@/sony/IRCC", self.device.ip],
           @{@"Content-Type": @"text/xml; charset=UTF-8", @"SOAPACTION": @"\"urn:schemas-sony-com:service:IRCC:1#X_SendIRCC\"", @"X-Auth-PSK": self.device.key ?: @""},
           [xml dataUsingEncoding:NSUTF8StringEncoding], 4, nil);
}
- (void)snLaunch:(NSString *)uri { [self sn:@"appControl" method:@"setActiveApp" params:@[@{@"uri": uri}] version:@"1.0" done:nil]; }
- (void)snType:(NSString *)t { [self sn:@"appControl" method:@"setTextForm" params:@[t] version:@"1.0" done:nil]; }
- (void)snInput:(NSString *)i {
    if ([i containsString:@"://"]) [self sn:@"avContent" method:@"setPlayContent" params:@[@{@"uri": i}] version:@"1.0" done:nil];
    else [self snButton:i];
}
- (void)snPowerOff { [self sn:@"system" method:@"setPowerStatus" params:@[@{@"status": @NO}] version:@"1.0" done:nil]; }
- (void)snWake {
    if (!self.device.key.length) return;
    NSData *body = [NSJSONSerialization dataWithJSONObject:@{@"method": @"setPowerStatus", @"id": @1, @"params": @[@{@"status": @YES}], @"version": @"1.0"} options:0 error:nil];
    RMHTTP(@"POST", [NSString stringWithFormat:@"http://%@/sony/system", self.device.ip], self.snHeaders, body, 4, nil);
}

#pragma mark الصورة

- (void)snRefreshPicture {
    __weak typeof(self) w = self;
    [self sn:@"video" method:@"getPictureQualitySettings" params:@[@{@"target": @""}] version:@"1.0" done:^(NSArray *r, NSInteger err) {
        NSArray *a = r.count && [r[0] isKindOfClass:NSArray.class] ? r[0] : @[];
        NSMutableDictionary *pic = [NSMutableDictionary dictionary], *maxes = [NSMutableDictionary dictionary];
        NSDictionary *map = @{@"brightness": @"backlight", @"contrast": @"contrast", @"color": @"color", @"sharpness": @"sharpness"};
        for (NSDictionary *x in a) {
            if (![x isKindOfClass:NSDictionary.class] || ![x[@"target"] isKindOfClass:NSString.class]) continue;
            NSString *t = x[@"target"]; id cur = x[@"currentValue"];
            if ([t isEqualToString:@"pictureMode"] && [cur isKindOfClass:NSString.class]) {
                pic[@"pictureMode"] = snModeToUI(cur);
                NSMutableArray *vals = [NSMutableArray array];
                for (NSDictionary *c in [x[@"candidate"] isKindOfClass:NSArray.class] ? x[@"candidate"] : @[]) if ([c isKindOfClass:NSDictionary.class] && [c[@"value"] isKindOfClass:NSString.class]) [vals addObject:c[@"value"]];
                w.ext[@"modes"] = vals;
            } else if (map[t] && [cur respondsToSelector:@selector(integerValue)]) {
                pic[map[t]] = @([cur integerValue]);
                NSDictionary *c0 = [x[@"candidate"] isKindOfClass:NSArray.class] && [x[@"candidate"] count] ? x[@"candidate"][0] : nil;
                if ([c0 isKindOfClass:NSDictionary.class] && [c0[@"max"] respondsToSelector:@selector(integerValue)]) maxes[map[t]] = @([c0[@"max"] integerValue]);
            }
        }
        w.ext[@"max"] = maxes;
        if (pic.count) { w.picture = pic; [w changed]; }
    }];
}
- (void)snChangePicture:(NSDictionary *)s {
    NSMutableDictionary *pic = [self.picture mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableArray *settings = [NSMutableArray array];
    NSDictionary *map = @{@"backlight": @"brightness", @"contrast": @"contrast", @"color": @"color", @"sharpness": @"sharpness"};
    NSDictionary *maxes = self.ext[@"max"];
    for (NSString *k in s) {
        if ([k isEqualToString:@"pictureMode"]) {
            NSString *ui = s[k]; NSArray *cands = self.ext[@"modes"]; NSString *pick = nil;
            for (NSString *c in snModesFor(ui)) if (!cands.count || [cands containsObject:c]) { pick = c; break; }
            if (!pick) pick = snModesFor(ui).firstObject;
            [settings addObject:@{@"target": @"pictureMode", @"value": pick}];
            pic[k] = ui;
        } else if (map[k]) {
            NSInteger v = [s[k] integerValue]; NSInteger mx = [maxes[k] integerValue];
            if (mx > 0 && v > mx) v = mx;
            [settings addObject:@{@"target": map[k], @"value": [NSString stringWithFormat:@"%ld", (long)v]}];
            pic[k] = @(v);
        }
    }
    if (!settings.count) return;
    self.picture = pic; [self changed];
    __weak typeof(self) w = self;
    [self sn:@"video" method:@"setPictureQualitySettings" params:@[@{@"settings": settings}] version:@"1.0" done:^(NSArray *r, NSInteger err) {
        if (s[@"pictureMode"]) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [w snRefreshPicture]; });
    }];
}
@end
