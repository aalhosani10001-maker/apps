#import "RMPriv.h"

// أجهزة وتلفزيونات روكو (تي سي إل وهايسنس وغيرها): أوامر بسيطة على المنفذ ٨٠٦٠

static NSString *rkKey(NSString *n) {
    static NSDictionary *m; static dispatch_once_t o;
    dispatch_once(&o, ^{
        m = @{@"UP": @"Up", @"DOWN": @"Down", @"LEFT": @"Left", @"RIGHT": @"Right", @"ENTER": @"Select", @"BACK": @"Back", @"HOME": @"Home",
              @"MENU": @"Info", @"QMENU": @"Info", @"SETTINGS": @"Info", @"PICMODE": @"Info", @"EXIT": @"Home", @"MUTE": @"VolumeMute",
              @"VOLUMEUP": @"VolumeUp", @"VOLUMEDOWN": @"VolumeDown", @"CHANNELUP": @"ChannelUp", @"CHANNELDOWN": @"ChannelDown",
              @"PLAY": @"Play", @"PAUSE": @"Play", @"STOP": @"Play", @"REWIND": @"Rev", @"FASTFORWARD": @"Fwd", @"INFO": @"Info",
              @"POWER": @"PowerOff", @"INPUT_HUB": @"Home", @"GUIDE": @"Info", @"SEARCH": @"Search", @"REPLAY": @"InstantReplay"};
    });
    if (n.length == 1 && [n characterAtIndex:0] >= '0' && [n characterAtIndex:0] <= '9') return [@"Lit_" stringByAppendingString:n];
    return m[n] ?: n;
}

@implementation RMLG (Roku)

- (NSString *)rkBase { return [NSString stringWithFormat:@"http://%@:8060", self.device.ip]; }

- (void)rkOpen {
    RMTrace(@"roku open");
    self.state = RMConnConnecting;
    NSInteger g = self.gen;
    __weak typeof(self) w = self;
    RMHTTP(@"GET", [self.rkBase stringByAppendingString:@"/query/device-info"], nil, nil, 5, ^(NSInteger st, NSData *d) {
        if (w.gen != g) return;
        if (st == 403) { w.error = @"الجهاز رفض التحكم. في روكو: الإعدادات ← النظام ← إعدادات النظام المتقدمة ← التحكم من تطبيقات الجوال ← اختر «مسموح».";
            w.state = RMConnFailed; return; }
        NSString *x = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil;
        if (st != 200 || ![x containsString:@"<device-info"]) { w.error = @"تعذّر الاتصال بجهاز روكو. تأكد إنه شغّال وعلى نفس الواي فاي."; w.state = RMConnFailed; return; }
        w.state = RMConnReady;
        [w rkAfterConnect];
    });
}
- (void)rkAfterConnect {
    NSInteger g = self.gen;
    __weak typeof(self) w = self;
    RMHTTP(@"GET", [self.rkBase stringByAppendingString:@"/query/apps"], nil, nil, 5, ^(NSInteger st, NSData *d) {
        if (w.gen != g || !d) return;
        NSString *x = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] ?: @"";
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"<app id=\"([^\"]+)\"[^>]*>([^<]+)</app>" options:0 error:nil];
        NSMutableArray *apps = [NSMutableArray array], *inputs = [NSMutableArray array];
        for (NSTextCheckingResult *m in [re matchesInString:x options:0 range:NSMakeRange(0, x.length)]) {
            NSString *aid = [x substringWithRange:[m rangeAtIndex:1]];
            NSString *t = [[[x substringWithRange:[m rangeAtIndex:2]] stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if ([aid hasPrefix:@"tvinput."]) { [inputs addObject:@{@"id": aid, @"label": t}]; continue; }
            [apps addObject:@{@"id": aid, @"title": t, @"icon": [NSString stringWithFormat:@"%@/query/icon/%@", w.rkBase, aid]}];
        }
        w.apps = apps;
        w.inputs = inputs.count ? inputs : @[@{@"id": @"tvinput.hdmi1", @"label": @"إتش دي إم آي ١"}, @{@"id": @"tvinput.hdmi2", @"label": @"إتش دي إم آي ٢"}, @{@"id": @"tvinput.hdmi3", @"label": @"إتش دي إم آي ٣"}];
        [w changed];
    });
    [self rkPoll];
}
- (void)rkPoll {
    NSInteger g = self.gen;
    __weak typeof(self) w = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (w.gen != g || w.state != RMConnReady) return;
        RMHTTP(@"GET", [w.rkBase stringByAppendingString:@"/query/active-app"], nil, nil, 4, ^(NSInteger st, NSData *d) {
            if (w.gen != g) return;
            if (st < 0) { w.error = @"انقطع الاتصال بجهاز روكو."; w.state = RMConnFailed; return; }
            NSString *x = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : @"";
            NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"<app id=\"([^\"]+)\"" options:0 error:nil];
            NSTextCheckingResult *m = [re firstMatchInString:x options:0 range:NSMakeRange(0, x.length)];
            w.foregroundApp = m ? [x substringWithRange:[m rangeAtIndex:1]] : nil; [w changed];
            [w rkPoll];
        });
    });
}
- (void)rkClose {}
- (void)rkButton:(NSString *)name {
    NSString *k = rkKey(name);
    RMHTTP(@"POST", [NSString stringWithFormat:@"%@/keypress/%@", self.rkBase, k], nil, [NSData data], 4, nil);
}
- (void)rkLaunch:(NSString *)appId {
    NSString *e = [appId stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet];
    RMHTTP(@"POST", [NSString stringWithFormat:@"%@/launch/%@", self.rkBase, e], nil, [NSData data], 4, nil);
}
- (void)rkType:(NSString *)t {
    NSString *base = self.rkBase;
    [t enumerateSubstringsInRange:NSMakeRange(0, t.length) options:NSStringEnumerationByComposedCharacterSequences usingBlock:^(NSString *ch, NSRange r, NSRange er, BOOL *stop) {
        NSString *e = [ch stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(r.location * 0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            RMHTTP(@"POST", [NSString stringWithFormat:@"%@/keypress/Lit_%@", base, e], nil, [NSData data], 4, nil);
        });
    }];
}
- (void)rkWake { RMHTTP(@"POST", [self.rkBase stringByAppendingString:@"/keypress/PowerOn"], nil, [NSData data], 4, nil); }
@end
