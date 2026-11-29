#import "MN.h"
#import <AuthenticationServices/AuthenticationServices.h>
#import <CommonCrypto/CommonDigest.h>
#import <compression.h>

// تسجيل الدخول بقوقل + حفظ بياناتي في السحابة (فايربيس، بدون مكتبات خارجية)

static NSString *b64url(NSData *d) {
    return [[[[d base64EncodedStringWithOptions:0] stringByReplacingOccurrencesOfString:@"+" withString:@"-"] stringByReplacingOccurrencesOfString:@"/" withString:@"_"] stringByReplacingOccurrencesOfString:@"=" withString:@""];
}
static NSString *formEnc(NSDictionary *d) {
    NSMutableArray *p = [NSMutableArray array];
    NSMutableCharacterSet *ok = [NSCharacterSet.alphanumericCharacterSet mutableCopy]; [ok addCharactersInString:@"-._~"];
    for (NSString *k in d) [p addObject:[NSString stringWithFormat:@"%@=%@", k, [d[k] stringByAddingPercentEncodingWithAllowedCharacters:ok]]];
    return [p componentsJoinedByString:@"&"];
}
static NSData *zip(NSData *src) {
    size_t cap = src.length + 1024; uint8_t *buf = malloc(cap);
    size_t n = compression_encode_buffer(buf, cap, src.bytes, src.length, NULL, COMPRESSION_ZLIB);
    if (!n) { free(buf); return nil; }
    return [NSData dataWithBytesNoCopy:buf length:n freeWhenDone:YES];
}
static NSData *unzip(NSData *src, NSUInteger raw) {
    if (!raw) return nil;
    uint8_t *buf = malloc(raw);
    size_t n = compression_decode_buffer(buf, raw, src.bytes, src.length, NULL, COMPRESSION_ZLIB);
    if (n != raw) { free(buf); return nil; }
    return [NSData dataWithBytesNoCopy:buf length:n freeWhenDone:YES];
}

@interface MNCloud () <ASWebAuthenticationPresentationContextProviding>
@property (nonatomic, strong) NSDictionary *cfg;
@property (nonatomic, strong) ASWebAuthenticationSession *auth;
@property (nonatomic, copy) NSString *idToken;
@property (nonatomic) double tokenExp;
@property (nonatomic) BOOL suppress, busy, pending;
@property (nonatomic, strong) NSData *lastPushed;
@end

@implementation MNCloud
+ (instancetype)shared { static MNCloud *c; static dispatch_once_t o; dispatch_once(&o, ^{ c = [MNCloud new]; }); return c; }
- (instancetype)init {
    if ((self = [super init])) {
        NSString *p = [NSBundle.mainBundle pathForResource:@"GoogleService-Info" ofType:@"plist"];
        NSDictionary *d = p ? [NSDictionary dictionaryWithContentsOfFile:p] : nil;
        if ([d[@"API_KEY"] length] && [d[@"PROJECT_ID"] length] && [d[@"CLIENT_ID"] length] && [d[@"REVERSED_CLIENT_ID"] length]) _cfg = d;
    }
    return self;
}
- (NSUserDefaults *)ud { return NSUserDefaults.standardUserDefaults; }
- (BOOL)available { return self.cfg != nil; }
- (BOOL)signedIn { return [[self.ud stringForKey:@"cl_uid"] length] > 0; }
- (NSString *)email { return [self.ud stringForKey:@"cl_email"]; }
- (NSString *)name { return [self.ud stringForKey:@"cl_name"]; }
- (NSDate *)lastSync { double t = [self.ud doubleForKey:@"cl_seen"]; return t ? [NSDate dateWithTimeIntervalSince1970:t] : nil; }
- (NSString *)device {
    NSString *d = [self.ud stringForKey:@"cl_dev"];
    if (!d) { d = NSUUID.UUID.UUIDString; [self.ud setObject:d forKey:@"cl_dev"]; }
    return d;
}
- (void)changed { dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:MNCloudChanged object:nil]; }); }

#pragma mark الشبكة
- (void)call:(NSString *)method url:(NSString *)url json:(id)body form:(NSDictionary *)form token:(NSString *)tok done:(void (^)(NSDictionary *res, NSInteger code))done {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    r.HTTPMethod = method; r.timeoutInterval = 30;
    if (tok) [r setValue:[@"Bearer " stringByAppendingString:tok] forHTTPHeaderField:@"Authorization"];
    if (body) { r.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil]; [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"]; }
    if (form) { r.HTTPBody = [formEnc(form) dataUsingEncoding:NSUTF8StringEncoding]; [r setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"]; }
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *resp, NSError *e) {
        NSInteger code = [(NSHTTPURLResponse *)resp statusCode];
        id j = d.length ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ done([j isKindOfClass:NSDictionary.class] ? j : @{}, e ? -1 : code); });
    }] resume];
}
- (NSString *)errText:(NSDictionary *)r code:(NSInteger)code {
    if (code == -1) return @"لا يوجد اتصال بالإنترنت.";
    NSString *m = [r[@"error"] isKindOfClass:NSDictionary.class] ? r[@"error"][@"message"] : r[@"error_description"];
    if ([m containsString:@"OPERATION_NOT_ALLOWED"]) return @"تسجيل الدخول بقوقل غير مفعّل في مشروع فايربيس. فعّله من «المصادقة».";
    if ([m containsString:@"PERMISSION_DENIED"] || code == 403) return @"قاعدة البيانات رفضت الطلب. تأكد من نشر القواعد في «فايرستور».";
    if (code == 404) return @"قاعدة البيانات غير موجودة. أنشئها من «فايرستور».";
    return [NSString stringWithFormat:@"تعذّر الاتصال بالحساب (%ld).", (long)code];
}
// رمز دخول صالح (يتجدد تلقائياً كل ساعة)
- (void)token:(void (^)(NSString *tok, NSString *err))done {
    if (self.idToken && self.tokenExp > NSDate.date.timeIntervalSince1970 + 60) { done(self.idToken, nil); return; }
    NSString *rt = [self.ud stringForKey:@"cl_rt"];
    if (!rt) { done(nil, @"سجّل الدخول من جديد."); return; }
    [self call:@"POST" url:[@"https://securetoken.googleapis.com/v1/token?key=" stringByAppendingString:self.cfg[@"API_KEY"]] json:nil form:@{@"grant_type": @"refresh_token", @"refresh_token": rt} token:nil done:^(NSDictionary *r, NSInteger code) {
        if (![r[@"id_token"] length]) {
            if (code == 400) { [self signOut]; done(nil, @"انتهت جلسة الدخول، سجّل الدخول من جديد."); }
            else done(nil, [self errText:r code:code]);
            return;
        }
        self.idToken = r[@"id_token"]; self.tokenExp = NSDate.date.timeIntervalSince1970 + [r[@"expires_in"] doubleValue];
        if ([r[@"refresh_token"] length]) [self.ud setObject:r[@"refresh_token"] forKey:@"cl_rt"];
        done(self.idToken, nil);
    }];
}
- (NSString *)docURL { return [NSString stringWithFormat:@"https://firestore.googleapis.com/v1/projects/%@/databases/(default)/documents/users/%@", self.cfg[@"PROJECT_ID"], [self.ud stringForKey:@"cl_uid"]]; }

#pragma mark تسجيل الدخول
- (ASPresentationAnchor)presentationAnchorForWebAuthenticationSession:(ASWebAuthenticationSession *)s {
    for (UIWindowScene *sc in UIApplication.sharedApplication.connectedScenes) for (UIWindow *w in sc.windows) if (w.isKeyWindow) return w;
    return UIApplication.sharedApplication.windows.firstObject;
}
- (void)signIn:(void (^)(NSString *err))done {
    if (!self.cfg) { done(@"إعدادات الحساب غير موجودة في هذه النسخة."); return; }
    uint8_t rnd[32]; arc4random_buf(rnd, 32);
    NSString *verifier = b64url([NSData dataWithBytes:rnd length:32]);
    uint8_t h[CC_SHA256_DIGEST_LENGTH]; NSData *vd = [verifier dataUsingEncoding:NSUTF8StringEncoding]; CC_SHA256(vd.bytes, (CC_LONG)vd.length, h);
    NSString *challenge = b64url([NSData dataWithBytes:h length:sizeof h]);
    NSString *scheme = self.cfg[@"REVERSED_CLIENT_ID"], *redirect = [scheme stringByAppendingString:@":/oauth2redirect"];
    NSString *u = [@"https://accounts.google.com/o/oauth2/v2/auth?" stringByAppendingString:formEnc(@{@"client_id": self.cfg[@"CLIENT_ID"], @"redirect_uri": redirect, @"response_type": @"code", @"scope": @"openid email profile", @"code_challenge": challenge, @"code_challenge_method": @"S256", @"prompt": @"select_account"})];
    __weak typeof(self) w = self;
    self.auth = [[ASWebAuthenticationSession alloc] initWithURL:[NSURL URLWithString:u] callbackURLScheme:scheme completionHandler:^(NSURL *cb, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (e) { done(e.code == ASWebAuthenticationSessionErrorCodeCanceledLogin ? nil : @"تعذّر فتح صفحة قوقل."); return; }
            NSString *code = nil;
            for (NSURLQueryItem *q in [NSURLComponents componentsWithURL:cb resolvingAgainstBaseURL:NO].queryItems) if ([q.name isEqualToString:@"code"]) code = q.value;
            if (!code) { done(@"لم يكتمل تسجيل الدخول."); return; }
            [w exchange:code verifier:verifier redirect:redirect done:done];
        });
    }];
    self.auth.presentationContextProvider = self;
    [self.auth start];
}
- (void)exchange:(NSString *)code verifier:(NSString *)v redirect:(NSString *)redirect done:(void (^)(NSString *))done {
    [self call:@"POST" url:@"https://oauth2.googleapis.com/token" json:nil form:@{@"code": code, @"client_id": self.cfg[@"CLIENT_ID"], @"redirect_uri": redirect, @"grant_type": @"authorization_code", @"code_verifier": v} token:nil done:^(NSDictionary *r, NSInteger st) {
        NSString *gid = r[@"id_token"];
        if (!gid.length) { done([self errText:r code:st]); return; }
        NSDictionary *body = @{@"postBody": [NSString stringWithFormat:@"id_token=%@&providerId=google.com", gid], @"requestUri": @"http://localhost", @"returnSecureToken": @YES, @"returnIdpCredential": @YES};
        [self call:@"POST" url:[@"https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=" stringByAppendingString:self.cfg[@"API_KEY"]] json:body form:nil token:nil done:^(NSDictionary *f, NSInteger st2) {
            if (![f[@"localId"] length]) { done([self errText:f code:st2]); return; }
            [self.ud setObject:f[@"localId"] forKey:@"cl_uid"];
            [self.ud setObject:f[@"refreshToken"] forKey:@"cl_rt"];
            [self.ud setObject:f[@"email"] ?: @"" forKey:@"cl_email"];
            [self.ud setObject:f[@"displayName"] ?: f[@"fullName"] ?: @"" forKey:@"cl_name"];
            [self.ud removeObjectForKey:@"cl_seen"];
            self.idToken = f[@"idToken"]; self.tokenExp = NSDate.date.timeIntervalSince1970 + [f[@"expiresIn"] doubleValue];
            self.lastPushed = nil;
            [self changed];
            // أول دخول: ندمج ما في السحابة مع ما في الجهاز ثم نرفع الناتج
            [self pullMerge:YES done:^(NSString *err) { [self push:^(NSString *e2) { done(err ?: e2); }]; }];
        }];
    }];
}
- (void)signOut {
    for (NSString *k in @[@"cl_uid", @"cl_rt", @"cl_email", @"cl_name", @"cl_seen"]) [self.ud removeObjectForKey:k];
    self.idToken = nil; self.lastPushed = nil;
    [self changed];
}
- (void)deleteAccount:(void (^)(NSString *))done {
    [self token:^(NSString *tok, NSString *err) {
        if (!tok) { done(err); return; }
        [self call:@"DELETE" url:[self docURL] json:nil form:nil token:tok done:^(NSDictionary *r, NSInteger c) {
            if (c != 200 && c != 404) { done([self errText:r code:c]); return; }
            [self call:@"POST" url:[@"https://identitytoolkit.googleapis.com/v1/accounts:delete?key=" stringByAppendingString:self.cfg[@"API_KEY"]] json:@{@"idToken": tok} form:nil token:nil done:^(NSDictionary *r2, NSInteger c2) {
                [self signOut];
                done(nil);
            }];
        }];
    }];
}

#pragma mark المزامنة
- (NSData *)payload {
    NSMutableDictionary *b = [[NSJSONSerialization JSONObjectWithData:MNStore.shared.backupData options:NSJSONReadingMutableContainers error:nil] mutableCopy];
    [b removeObjectForKey:@"date"];
    return [NSJSONSerialization dataWithJSONObject:b options:NSJSONWritingSortedKeys error:nil];
}
- (void)localChanged {
    if (!self.signedIn || self.suppress || !self.cfg) return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(pushQuiet) object:nil];
    [self performSelector:@selector(pushQuiet) withObject:nil afterDelay:4];
}
- (void)pushQuiet { [self push:nil]; }
- (void)push:(void (^)(NSString *err))done {
    if (!self.signedIn || !self.cfg) { if (done) done(nil); return; }
    if (self.busy) { self.pending = YES; if (done) done(nil); return; }
    NSData *raw = self.payload;
    if (!done && [raw isEqualToData:self.lastPushed]) return;
    NSData *z = zip(raw);
    if (!z) { if (done) done(@"تعذّر تجهيز البيانات."); return; }
    if (z.length > 900000) { if (done) done(@"بياناتك أكبر من المسموح في السحابة."); return; }
    self.busy = YES;
    [self token:^(NSString *tok, NSString *err) {
        if (!tok) { self.busy = NO; if (done) done(err); return; }
        double now = NSDate.date.timeIntervalSince1970;
        NSDictionary *body = @{@"fields": @{@"data": @{@"bytesValue": [z base64EncodedStringWithOptions:0]}, @"raw": @{@"integerValue": [NSString stringWithFormat:@"%lu", (unsigned long)raw.length]}, @"updated": @{@"doubleValue": @(now)}, @"device": @{@"stringValue": self.device}, @"v": @{@"integerValue": @"1"}}};
        [self call:@"PATCH" url:[self docURL] json:body form:nil token:tok done:^(NSDictionary *r, NSInteger c) {
            self.busy = NO;
            if (c == 200) { self.lastPushed = raw; [self.ud setDouble:now forKey:@"cl_seen"]; [self changed]; }
            if (done) done(c == 200 ? nil : [self errText:r code:c]);
            if (self.pending) { self.pending = NO; [self localChanged]; }
        }];
    }];
}
// merge = نعم عند أول دخول (نجمع الاثنين)، لا عند فتح التطبيق (نأخذ الأحدث من جهاز آخر)
- (void)pullMerge:(BOOL)merge done:(void (^)(NSString *err))done {
    if (!self.signedIn || !self.cfg) { if (done) done(nil); return; }
    [self token:^(NSString *tok, NSString *err) {
        if (!tok) { if (done) done(err); return; }
        [self call:@"GET" url:[self docURL] json:nil form:nil token:tok done:^(NSDictionary *r, NSInteger c) {
            if (c == 404) { if (done) done(nil); return; }
            if (c != 200) { if (done) done([self errText:r code:c]); return; }
            NSDictionary *f = r[@"fields"];
            double upd = [f[@"updated"][@"doubleValue"] doubleValue];
            NSString *dev = f[@"device"][@"stringValue"];
            BOOL newer = upd > [self.ud doubleForKey:@"cl_seen"] + 0.5 && ![dev isEqualToString:self.device];
            if (merge || newer) {
                NSData *z = [[NSData alloc] initWithBase64EncodedString:f[@"data"][@"bytesValue"] ?: @"" options:0];
                NSData *raw = unzip(z, (NSUInteger)[f[@"raw"][@"integerValue"] longLongValue]);
                if (raw) {
                    self.suppress = YES;
                    [MNStore.shared restore:raw merge:merge];
                    self.suppress = NO;
                    if (!merge) self.lastPushed = self.payload;
                }
                [self.ud setDouble:upd forKey:@"cl_seen"];
                [self changed];
            }
            if (done) done(nil);
        }];
    }];
}
- (void)syncNow:(void (^)(NSString *err))done {
    [self pullMerge:NO done:^(NSString *e) { if (e) { done(e); return; } self.lastPushed = nil; [self push:done]; }];
}
@end
