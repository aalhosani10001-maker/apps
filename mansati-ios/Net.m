// طبقة الاتصال الموحّدة للمصادر الرسمية: طابور محدود، حفظ الردود على الجهاز،
// عرض آخر نسخة محفوظة إذا فشل الاتصال، ودمج الطلبات المتطابقة — لا شيء يعلق
#import "MN.h"
#import <CommonCrypto/CommonDigest.h>

@interface MNNet ()
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) dispatch_queue_t q;
@property (nonatomic, strong) NSMutableArray *top, *hi, *lo, *sent;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray *> *waiting;   // طلبات متطابقة تنتظر نفس الرد
@property (nonatomic) int active;
@property (nonatomic) BOOL timer;
@property (nonatomic) double pauseUntil;
@property (nonatomic, strong) NSCache *mem;
@property (nonatomic, copy) NSString *dir;
@end

static NSString *netKey(NSString *s) {
    NSData *d = [s dataUsingEncoding:NSUTF8StringEncoding];
    uint8_t dg[CC_SHA256_DIGEST_LENGTH]; CC_SHA256(d.bytes, (CC_LONG)d.length, dg);
    NSMutableString *k = [NSMutableString string]; for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [k appendFormat:@"%02x", dg[i]];
    return k;
}

@implementation MNNet
+ (instancetype)shared { static MNNet *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [MNNet new]; }); return s; }
- (instancetype)init {
    if ((self = [super init])) {
        NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration;
        c.timeoutIntervalForRequest = 10;      // لا ننتظر أي طلب أكثر من 10 ثوانٍ
        c.timeoutIntervalForResource = 20;
        c.HTTPMaximumConnectionsPerHost = 8;
        c.URLCache = nil;
        _session = [NSURLSession sessionWithConfiguration:c];
        _q = dispatch_queue_create("mn.net", DISPATCH_QUEUE_SERIAL);
        _top = [NSMutableArray array]; _hi = [NSMutableArray array]; _lo = [NSMutableArray array]; _sent = [NSMutableArray array];
        _waiting = [NSMutableDictionary dictionary];
        _mem = [NSCache new]; _mem.countLimit = 600;
        _dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"mnnet"];
        NSFileManager *fm = NSFileManager.defaultManager;
        [fm createDirectoryAtPath:_dir withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *dir = _dir;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{   // تنظيف ما مضى عليه أكثر من 30 يوماً
            for (NSString *f in [fm contentsOfDirectoryAtPath:dir error:nil]) {
                NSString *p = [dir stringByAppendingPathComponent:f];
                NSDate *m = [fm attributesOfItemAtPath:p error:nil].fileModificationDate;
                if (m && -m.timeIntervalSinceNow > 30 * 86400) [fm removeItemAtPath:p error:nil];
            }
        });
    }
    return self;
}

// @[وقت الحفظ, البيانات]
- (NSArray *)lookup:(NSString *)key {
    NSArray *hit = [self.mem objectForKey:key];
    if (hit) return hit;
    NSData *raw = [NSData dataWithContentsOfFile:[self.dir stringByAppendingPathComponent:key]];
    NSDictionary *j = raw ? [NSJSONSerialization JSONObjectWithData:raw options:0 error:nil] : nil;
    if (![j isKindOfClass:NSDictionary.class] || !j[@"d"]) return nil;
    hit = @[@([j[@"t"] doubleValue]), j[@"d"]];
    [self.mem setObject:hit forKey:key];
    return hit;
}
- (void)store:(NSString *)key json:(id)json {
    double t = NSDate.date.timeIntervalSince1970;
    [self.mem setObject:@[@(t), json] forKey:key];
    NSString *path = [self.dir stringByAppendingPathComponent:key];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSData *raw = [NSJSONSerialization dataWithJSONObject:@{@"t": @(t), @"d": json} options:0 error:nil];
        [raw writeToFile:path atomically:YES];
    });
}
- (id)peek:(NSString *)url age:(double *)age {
    NSArray *hit = [self lookup:netKey(url)];
    if (age) *age = hit ? NSDate.date.timeIntervalSince1970 - [hit[0] doubleValue] : 1e12;
    return hit[1];
}

- (void)get:(NSString *)url maxAge:(double)maxAge low:(BOOL)low done:(void (^)(id json, NSString *err))done {
    [self request:url body:nil headers:nil maxAge:maxAge low:low done:done];
}
// 3.10.1: ما تفتحه الآن (صفحة عمل، ترجمة) يتقدّم على تحميل الخلفية
- (void)getNow:(NSString *)url maxAge:(double)maxAge done:(void (^)(id json, NSString *err))done {
    [self request:url body:nil headers:nil maxAge:maxAge lane:0 done:done];
}
- (void)request:(NSString *)url body:(NSData *)body headers:(NSDictionary *)headers maxAge:(double)maxAge low:(BOOL)low done:(void (^)(id json, NSString *err))done {
    [self request:url body:body headers:headers maxAge:maxAge lane:low ? 2 : 1 done:done];
}
- (void)request:(NSString *)url body:(NSData *)body headers:(NSDictionary *)headers maxAge:(double)maxAge lane:(int)lane done:(void (^)(id json, NSString *err))done {
    NSString *key = netKey(body ? [url stringByAppendingString:[[NSString alloc] initWithData:body encoding:NSUTF8StringEncoding] ?: @""] : url);
    NSArray *hit = [self lookup:key];
    if (hit && NSDate.date.timeIntervalSince1970 - [hit[0] doubleValue] < maxAge) { done(hit[1], nil); return; }
    void (^cb)(id, NSString *) = [done copy];
    // فشل الاتصال: نرجّع آخر نسخة محفوظة بدل الخطأ، فالشاشة لا تفرغ أبداً
    void (^fin)(id, NSString *) = ^(id json, NSString *err) { if (!json && hit) cb(hit[1], nil); else cb(json, err); };
    dispatch_async(self.q, ^{
        NSMutableArray *w = self.waiting[key];
        if (w) {   // نفس الطلب ماشي: ننتظر رده بدل إرسال طلب ثانٍ، ونقدّمه لو صار مستعجلاً
            [w addObject:[fin copy]];
            if (lane == 0) for (NSMutableArray *qq in @[self.hi, self.lo]) for (NSUInteger i = 0; i < qq.count; i++) if ([qq[i][@"key"] isEqualToString:key]) { [self.top addObject:qq[i]]; [qq removeObjectAtIndex:i]; [self pump]; return; }
            return;
        }
        self.waiting[key] = [NSMutableArray arrayWithObject:[fin copy]];
        NSMutableDictionary *item = [@{@"url": url, @"key": key, @"try": @0} mutableCopy];
        if (body) item[@"body"] = body;
        if (headers) item[@"headers"] = headers;
        [(lane == 0 ? self.top : lane == 2 ? self.lo : self.hi) addObject:item];
        [self pump];
    });
}

- (void)pump {   // على طابور الاتصال فقط
    while ((self.active < 8 || (self.top.count && self.active < 11)) && (self.top.count || self.hi.count || self.lo.count)) {
        double now = NSDate.date.timeIntervalSince1970;
        while (self.sent.count && now - [self.sent[0] doubleValue] > 1) [self.sent removeObjectAtIndex:0];
        double at = self.pauseUntil;
        if (self.sent.count >= 30) at = MAX(at, [self.sent[self.sent.count - 30] doubleValue] + 1.01);   // 30 طلب بالثانية كحد أعلى (المسموح 50)
        if (at > now) {
            if (!self.timer) { self.timer = YES; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((at - now) * NSEC_PER_SEC)), self.q, ^{ self.timer = NO; [self pump]; }); }
            return;
        }
        NSMutableArray *src = self.top.count ? self.top : self.hi.count ? self.hi : self.lo;
        NSMutableDictionary *item = src.firstObject; [src removeObjectAtIndex:0];
        self.active++; [self.sent addObject:@(now)];
        [self send:item];
    }
}

- (void)send:(NSMutableDictionary *)item {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:item[@"url"]]];
    if (item[@"body"]) { r.HTTPMethod = @"POST"; r.HTTPBody = item[@"body"]; [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"]; }
    [r setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    for (NSString *h in item[@"headers"]) [r setValue:item[@"headers"][h] forHTTPHeaderField:h];
    if (!r.URL) { dispatch_async(self.q, ^{ self.active--; [self pump]; }); [self finish:item json:nil err:@"رابط غير صالح."]; return; }
    [[self.session dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *res, NSError *e) {
        NSInteger code = [(NSHTTPURLResponse *)res statusCode];
        int tries = [item[@"try"] intValue];
        if (!e && code == 429 && tries < 2) {   // المصدر طلب مهلة قصيرة: نحترمها ثم نعيد
            double wait = [[(NSHTTPURLResponse *)res valueForHTTPHeaderField:@"Retry-After"] doubleValue];
            if (wait <= 0 || wait > 5) wait = 1.5;
            dispatch_async(self.q, ^{
                self.active--; item[@"try"] = @(tries + 1);
                self.pauseUntil = MAX(self.pauseUntil, NSDate.date.timeIntervalSince1970 + wait);
                [self.hi insertObject:item atIndex:0];
                [self pump];
            });
            return;
        }
        id j = d.length ? MNStripNulls([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
        NSString *err = nil;
        if (e) err = e.code == NSURLErrorNotConnectedToInternet ? @"الجهاز غير متصل بالإنترنت." : e.code == NSURLErrorTimedOut ? @"المصدر ما رد في الوقت، اسحب للأسفل للتحديث." : @"تعذّر الاتصال بالمصدر.";
        else if (code == 401) err = @"مفتاح قاعدة البيانات غير صالح.";
        else if (code == 404) err = @"غير موجود.";
        else if (code >= 400 || !j) err = [NSString stringWithFormat:@"رد غير متوقع من المصدر (رمز %ld).", (long)code];
        dispatch_async(self.q, ^{ self.active--; [self pump]; });
        if (!err) [self store:item[@"key"] json:j];
        [self finish:item json:err ? nil : j err:err];
    }] resume];
}
- (void)finish:(NSDictionary *)item json:(id)j err:(NSString *)err {
    dispatch_async(self.q, ^{
        NSArray *cbs = self.waiting[item[@"key"]] ?: @[];
        [self.waiting removeObjectForKey:item[@"key"]];
        dispatch_async(dispatch_get_main_queue(), ^{ for (void (^cb)(id, NSString *) in cbs) cb(j, err); });
    });
}
@end
