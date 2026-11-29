#import "RMPriv.h"

// الأسماء الافتراضية لكل نوع
NSString *RMKindName(NSString *kind) {
    if ([kind isEqualToString:@"samsung"]) return @"تلفزيون سامسونج";
    if ([kind isEqualToString:@"sony"]) return @"تلفزيون سوني";
    if ([kind isEqualToString:@"android"]) return @"تلفزيون أندرويد";
    if ([kind isEqualToString:@"roku"]) return @"تلفزيون روكو";
    return @"تلفزيون إل جي";
}

#pragma mark - طلبات الشبكة

static NSURLSession *httpSession(double timeout) {
    NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    c.timeoutIntervalForRequest = timeout; c.timeoutIntervalForResource = timeout + 2;
    c.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    return [NSURLSession sessionWithConfiguration:c];
}
static NSMutableURLRequest *makeReq(NSString *method, NSString *url, NSDictionary *headers, NSData *body) {
    NSURL *u = [NSURL URLWithString:url]; if (!u) return nil;
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:u];
    r.HTTPMethod = method; r.HTTPBody = body;
    [headers enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *s) { [r setValue:v forHTTPHeaderField:k]; }];
    return r;
}
void RMHTTP(NSString *method, NSString *url, NSDictionary *headers, NSData *body, double timeout, void (^done)(NSInteger, NSData *)) {
    NSMutableURLRequest *r = makeReq(method, url, headers, body);
    if (!r) { if (done) done(-1, nil); return; }
    NSURLSession *s = httpSession(timeout);
    [[s dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *e) {
        NSInteger st = e ? -1 : [(NSHTTPURLResponse *)resp statusCode];
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(st, d); });
    }] resume];
    [s finishTasksAndInvalidate];
}
NSData *RMHTTPSync(NSString *method, NSString *url, NSDictionary *headers, NSData *body, double timeout, NSInteger *status) {
    NSMutableURLRequest *r = makeReq(method, url, headers, body);
    if (!r) return nil;
    NSURLSession *s = httpSession(timeout);
    __block NSData *out = nil; __block NSInteger st = -1;
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    [[s dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *e) {
        if (!e) { out = d; st = [(NSHTTPURLResponse *)resp statusCode]; }
        dispatch_semaphore_signal(sem);
    }] resume];
    dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)((timeout + 2) * NSEC_PER_SEC)));
    [s finishTasksAndInvalidate];
    if (status) *status = st;
    return out;
}

static NSString *xmlTag(NSString *xml, NSString *tag) {
    NSRange a = [xml rangeOfString:[NSString stringWithFormat:@"<%@>", tag]]; if (a.location == NSNotFound) return nil;
    NSRange b = [xml rangeOfString:[NSString stringWithFormat:@"</%@>", tag] options:0 range:NSMakeRange(NSMaxRange(a), xml.length - NSMaxRange(a))];
    if (b.location == NSNotFound) return nil;
    return [xml substringWithRange:NSMakeRange(NSMaxRange(a), b.location - NSMaxRange(a))];
}

#pragma mark - كشف نوع الجهاز

NSDictionary *RMDetect(NSString *ip) {
    NSArray *one = @[ip];
    BOOL p8001 = RMProbe(one, 8001, 700).count, p8060 = RMProbe(one, 8060, 700).count, p6466 = RMProbe(one, 6466, 700).count,
         p80 = RMProbe(one, 80, 700).count, pLG = RMProbe(one, 3001, 700).count || RMProbe(one, 3000, 700).count;
    if (p8001) {
        NSDictionary *i = RMSamsungInfo(ip, 2);
        if (i) { NSMutableDictionary *m = [i mutableCopy]; m[@"kind"] = @"samsung"; [m removeObjectForKey:@"name"]; return m; }
    }
    if (p8060) {
        NSData *d = RMHTTPSync(@"GET", [NSString stringWithFormat:@"http://%@:8060/query/device-info", ip], nil, nil, 2, NULL);
        NSString *x = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil;
        if ([x containsString:@"<device-info"]) {
            NSMutableDictionary *m = [@{@"kind": @"roku"} mutableCopy];
            NSString *model = xmlTag(x, @"model-name"), *vendor = xmlTag(x, @"vendor-name"), *mac = xmlTag(x, @"wifi-mac") ?: xmlTag(x, @"ethernet-mac");
            if (model) m[@"model"] = vendor ? [NSString stringWithFormat:@"%@ %@", vendor, model] : model;
            if (mac) m[@"mac"] = mac.uppercaseString;
            return m;
        }
    }
    if (p80) {
        NSData *body = [@"{\"method\":\"getInterfaceInformation\",\"id\":1,\"params\":[],\"version\":\"1.0\"}" dataUsingEncoding:NSUTF8StringEncoding];
        NSData *d = RMHTTPSync(@"POST", [NSString stringWithFormat:@"http://%@/sony/system", ip], @{@"Content-Type": @"application/json"}, body, 2, NULL);
        id j = d ? RMClean([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
        NSArray *res = [j isKindOfClass:NSDictionary.class] && [j[@"result"] isKindOfClass:NSArray.class] ? j[@"result"] : nil;
        NSDictionary *r0 = res.count && [res[0] isKindOfClass:NSDictionary.class] ? res[0] : nil;
        if (r0 && ([r0[@"productCategory"] isEqual:@"tv"] || [r0[@"productName"] isEqual:@"BRAVIA"])) {
            NSMutableDictionary *m = [@{@"kind": @"sony"} mutableCopy];
            if ([r0[@"modelName"] isKindOfClass:NSString.class]) m[@"model"] = r0[@"modelName"];
            return m;
        }
    }
    if (p6466) return @{@"kind": @"android"};
    if (pLG) return @{@"kind": @"lg"};
    return nil;
}

#pragma mark - الموزّع

@implementation RMLG (Brands)
- (BOOL)notLG { return ![self.kind isEqualToString:@"lg"]; }
#define K(x) [self.kind isEqualToString:x]
- (void)xOpen {
    if (K(@"samsung")) [self sgOpen]; else if (K(@"sony")) [self snOpen]; else if (K(@"roku")) [self rkOpen]; else if (K(@"android")) [self atOpen];
}
- (void)xClose { if (K(@"sony")) [self snClose]; else if (K(@"roku")) [self rkClose]; else if (K(@"android")) [self atClose]; }
- (void)xButton:(NSString *)n {
    if (K(@"samsung")) [self sgButton:n]; else if (K(@"sony")) [self snButton:n]; else if (K(@"roku")) [self rkButton:n]; else if (K(@"android")) [self atButton:n];
}
- (void)xMove:(CGFloat)dx dy:(CGFloat)dy { if (K(@"samsung")) [self sgMove:dx dy:dy]; }
- (void)xClick { if (K(@"samsung")) [self sgClick]; else [self xButton:@"ENTER"]; }
- (void)xLaunch:(NSString *)a {
    if (K(@"samsung")) [self sgLaunch:a]; else if (K(@"sony")) [self snLaunch:a]; else if (K(@"roku")) [self rkLaunch:a]; else if (K(@"android")) [self atLaunch:a];
}
- (void)xType:(NSString *)t { if (K(@"samsung")) [self sgType:t]; else if (K(@"sony")) [self snType:t]; else if (K(@"roku")) [self rkType:t]; }
- (void)xInput:(NSString *)i {
    if (K(@"sony")) [self snInput:i]; else if (K(@"roku")) [self rkLaunch:i]; else [self xButton:i];
}
- (void)xPowerOff { if (K(@"sony")) [self snPowerOff]; else [self xButton:@"POWER"]; }
- (void)xWake:(RMDevice *)d {
    if (K(@"roku")) { [self rkWake]; return; }
    RMWakeOnLan(d.mac, d.ip);
    if (K(@"sony")) [self snWake];
}
- (void)xChangePicture:(NSDictionary *)s { if (K(@"sony")) [self snChangePicture:s]; }
- (void)xRefreshPicture { if (K(@"sony")) [self snRefreshPicture]; }
- (void)xSubmitCode:(NSString *)c {
    if (K(@"sony")) {
        self.device.key = c; [RMStore.shared saveDevice:self.device];
        self.needCode = nil; [self snOpen];
    } else if (K(@"android")) [self atSubmitCode:c];
}
@end
