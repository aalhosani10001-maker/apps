#import "RMPriv.h"
#import <Network/Network.h>
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>

// أندرويد تي في وقوقل تي في (شاومي، تي سي إل، هايسنس، فيليبس، شارب، سوني الجديدة…)
// نفس طريقة تطبيق قوقل الرسمي: ربط مرة وحدة برمز يظهر على الشاشة (منفذ ٦٤٦٧) ثم التحكم (منفذ ٦٤٦٦)

#pragma mark - ترميز الرسائل

static void pbVar(NSMutableData *d, uint64_t v) { while (v >= 0x80) { uint8_t b = (v & 0x7F) | 0x80; [d appendBytes:&b length:1]; v >>= 7; } uint8_t b = (uint8_t)v; [d appendBytes:&b length:1]; }
static void pbInt(NSMutableData *d, int f, uint64_t v) { pbVar(d, (uint64_t)f << 3); pbVar(d, v); }
static void pbData(NSMutableData *d, int f, NSData *x) { pbVar(d, ((uint64_t)f << 3) | 2); pbVar(d, x.length); [d appendData:x]; }
static void pbStr(NSMutableData *d, int f, NSString *s) { pbData(d, f, [s dataUsingEncoding:NSUTF8StringEncoding]); }
static BOOL rdVar(const uint8_t *p, size_t n, size_t *i, uint64_t *out) {
    uint64_t v = 0; int sh = 0;
    while (*i < n) { uint8_t b = p[(*i)++]; v |= (uint64_t)(b & 0x7F) << sh; if (!(b & 0x80)) { *out = v; return YES; } sh += 7; if (sh > 63) return NO; }
    return NO;
}
// الحقول: رقم الحقل ← رقم أو بيانات
static NSDictionary *pbParse(NSData *d) {
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    const uint8_t *p = d.bytes; size_t n = d.length, i = 0;
    while (i < n) {
        uint64_t key; if (!rdVar(p, n, &i, &key)) break;
        int f = (int)(key >> 3), t = key & 7;
        if (t == 0) { uint64_t v; if (!rdVar(p, n, &i, &v)) break; m[@(f)] = @(v); }
        else if (t == 2) { uint64_t l; if (!rdVar(p, n, &i, &l) || i + l > n) break; m[@(f)] = [d subdataWithRange:NSMakeRange(i, (NSUInteger)l)]; i += l; }
        else if (t == 5) i += 4; else if (t == 1) i += 8; else break;
    }
    return m;
}
static NSDictionary *pbSub(NSDictionary *m, int f) { return [m[@(f)] isKindOfClass:NSData.class] ? pbParse(m[@(f)]) : nil; }
static NSString *pbS(NSDictionary *m, int f) { return [m[@(f)] isKindOfClass:NSData.class] ? [[NSString alloc] initWithData:m[@(f)] encoding:NSUTF8StringEncoding] : nil; }

#pragma mark - الشهادات

static SecIdentityRef clientIdentity(void) {
    static SecIdentityRef ident; static dispatch_once_t o;
    dispatch_once(&o, ^{
        NSData *p12 = [NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"client" ofType:@"p12"]];
        if (!p12) return;
        CFArrayRef items = NULL;
        OSStatus st = SecPKCS12Import((__bridge CFDataRef)p12, (__bridge CFDictionaryRef)@{(__bridge id)kSecImportExportPassphrase: @"remoti"}, &items);
        if (st == errSecSuccess && items && CFArrayGetCount(items)) {
            NSDictionary *it = ((__bridge NSArray *)items)[0];
            ident = (__bridge SecIdentityRef)it[(__bridge id)kSecImportItemIdentity];
            if (ident) CFRetain(ident);
        }
        if (items) CFRelease(items);
        RMTrace([NSString stringWithFormat:@"p12 %d", (int)st]);
    });
    return ident;
}
static NSData *derNext(const uint8_t *p, size_t n, size_t *i, uint8_t *tag) {
    if (*i + 2 > n) return nil;
    *tag = p[(*i)++]; size_t len = p[(*i)++];
    if (len & 0x80) { int c = len & 0x7F; len = 0; while (c-- && *i < n) len = (len << 8) | p[(*i)++]; }
    if (*i + len > n) return nil;
    NSData *v = [NSData dataWithBytes:p + *i length:len]; *i += len; return v;
}
static NSData *stripZeros(NSData *d) { const uint8_t *b = d.bytes; NSUInteger k = 0; while (k + 1 < d.length && b[k] == 0) k++; return [d subdataWithRange:NSMakeRange(k, d.length - k)]; }
// المفتاح العام: المعامل والأس
static NSArray<NSData *> *rsaParts(SecCertificateRef cert) {
    if (!cert) return nil;
    SecKeyRef k = SecCertificateCopyKey(cert); if (!k) return nil;
    NSData *der = (__bridge_transfer NSData *)SecKeyCopyExternalRepresentation(k, NULL); CFRelease(k);
    if (!der) return nil;
    const uint8_t *p = der.bytes; size_t i = 0; uint8_t tag;
    NSData *seq = derNext(p, der.length, &i, &tag); if (!seq || tag != 0x30) return nil;
    p = seq.bytes; i = 0;
    NSData *nn = derNext(p, seq.length, &i, &tag), *ee = derNext(p, seq.length, &i, &tag);
    if (!nn || !ee) return nil;
    return @[stripZeros(nn), stripZeros(ee)];
}

#pragma mark - اتصال مشفّر بشهادة

@interface RMStream : NSObject
@property (nonatomic, copy) void (^onReady)(void);
@property (nonatomic, copy) void (^onMessage)(NSData *msg);
@property (nonatomic, copy) void (^onClose)(NSString *why, BOOL wasReady);
@property (nonatomic) SecCertificateRef serverCert;
@end
@implementation RMStream {
    nw_connection_t _conn; NSMutableData *_buf; BOOL _closed, _ready;
}
- (instancetype)initHost:(NSString *)host port:(int)port {
    if ((self = [super init])) {
        _buf = [NSMutableData data];
        nw_endpoint_t ep = nw_endpoint_create_host(host.UTF8String, [NSString stringWithFormat:@"%d", port].UTF8String);
        __weak typeof(self) w = self;
        SecIdentityRef ident = clientIdentity();
        nw_parameters_t params = nw_parameters_create_secure_tcp(^(nw_protocol_options_t o) {
            sec_protocol_options_t so = nw_tls_copy_sec_protocol_options(o);
            if (ident) sec_protocol_options_set_local_identity(so, sec_identity_create(ident));
            sec_protocol_options_set_verify_block(so, ^(sec_protocol_metadata_t m, sec_trust_t t, sec_protocol_verify_complete_t done) {
                SecTrustRef tr = sec_trust_copy_ref(t);
                if (tr && SecTrustGetCertificateCount(tr) > 0) {
                    SecCertificateRef c = SecTrustGetCertificateAtIndex(tr, 0);
                    typeof(self) s = w; if (s && c) { if (s->_serverCert) CFRelease(s->_serverCert); s->_serverCert = (SecCertificateRef)CFRetain(c); }
                }
                if (tr) CFRelease(tr);
                done(true);
            }, dispatch_get_main_queue());
        }, ^(nw_protocol_options_t o) { nw_tcp_options_set_connection_timeout(o, 6); });
        _conn = nw_connection_create(ep, params);
        nw_connection_set_queue(_conn, dispatch_get_main_queue());
        nw_connection_set_state_changed_handler(_conn, ^(nw_connection_state_t st, nw_error_t err) {
            typeof(self) s = w; if (!s) return;
            if (st == nw_connection_state_ready) { s->_ready = YES; [s readMore]; if (s.onReady) s.onReady(); }
            else if (st == nw_connection_state_failed || st == nw_connection_state_waiting) [s fail:[NSString stringWithFormat:@"%d", err ? nw_error_get_error_code(err) : 0]];
        });
    }
    return self;
}
- (void)dealloc { if (_serverCert) CFRelease(_serverCert); }
- (void)start { nw_connection_start(_conn); }
- (void)fail:(NSString *)why {
    if (_closed) return; _closed = YES;
    nw_connection_cancel(_conn);
    void (^cb)(NSString *, BOOL) = self.onClose; BOOL r = _ready;
    if (cb) cb(why, r);
}
- (void)close { if (_closed) return; _closed = YES; self.onClose = nil; nw_connection_cancel(_conn); }
- (void)readMore {
    __weak typeof(self) w = self;
    nw_connection_receive(_conn, 1, 1 << 16, ^(dispatch_data_t content, nw_content_context_t ctx, bool complete, nw_error_t err) {
        typeof(self) s = w; if (!s || s->_closed) return;
        if (content) dispatch_data_apply(content, ^bool(dispatch_data_t r, size_t off, const void *buf, size_t len) { [s->_buf appendBytes:buf length:len]; return true; });
        [s process];
        if (err || (complete && !content)) { [s fail:@"أغلق الجهاز الاتصال"]; return; }
        [s readMore];
    });
}
- (void)process {
    while (_buf.length) {
        size_t i = 0; uint64_t len;
        if (!rdVar(_buf.bytes, _buf.length, &i, &len)) return;
        if (_buf.length < i + len) return;
        NSData *msg = [_buf subdataWithRange:NSMakeRange(i, (NSUInteger)len)];
        [_buf replaceBytesInRange:NSMakeRange(0, i + (NSUInteger)len) withBytes:NULL length:0];
        if (self.onMessage) self.onMessage(msg);
        if (_closed) return;
    }
}
- (void)send:(NSData *)msg {
    if (_closed) return;
    NSMutableData *f = [NSMutableData data]; pbVar(f, msg.length); [f appendData:msg];
    dispatch_data_t dd = dispatch_data_create(f.bytes, f.length, dispatch_get_main_queue(), DISPATCH_DATA_DESTRUCTOR_DEFAULT);
    nw_connection_send(_conn, dd, NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT, true, ^(nw_error_t e) {});
}
@end

#pragma mark - أزرار

static NSNumber *atKey(NSString *n) {
    static NSDictionary *m; static dispatch_once_t o;
    dispatch_once(&o, ^{
        m = @{@"UP": @19, @"DOWN": @20, @"LEFT": @21, @"RIGHT": @22, @"ENTER": @23, @"BACK": @4, @"HOME": @3, @"MENU": @176, @"SETTINGS": @176,
              @"QMENU": @82, @"EXIT": @111, @"MUTE": @164, @"VOLUMEUP": @24, @"VOLUMEDOWN": @25, @"CHANNELUP": @166, @"CHANNELDOWN": @167,
              @"PLAY": @126, @"PAUSE": @127, @"STOP": @86, @"REWIND": @89, @"FASTFORWARD": @90, @"RED": @183, @"GREEN": @184, @"YELLOW": @185,
              @"BLUE": @186, @"INPUT_HUB": @178, @"INFO": @165, @"GUIDE": @172, @"POWER": @26, @"SEARCH": @84, @"PICMODE": @176,
              @"HDMI1": @243, @"HDMI2": @244, @"HDMI3": @245, @"HDMI4": @246, @"TV": @170, @"CAPTIONS": @175};
    });
    if (n.length == 1 && [n characterAtIndex:0] >= '0' && [n characterAtIndex:0] <= '9') return @(7 + [n characterAtIndex:0] - '0');
    return m[n];
}
static NSString *vendorName(NSString *v) {
    NSString *l = v.lowercaseString;
    NSDictionary *m = @{@"xiaomi": @"شاومي", @"tcl": @"تي سي إل", @"hisense": @"هايسنس", @"sony": @"سوني", @"philips": @"فيليبس", @"sharp": @"شارب",
                        @"toshiba": @"توشيبا", @"nvidia": @"إنفيديا", @"google": @"قوقل", @"skyworth": @"سكاي ورث", @"haier": @"هاير",
                        @"panasonic": @"باناسونيك", @"jvc": @"جي في سي", @"nokia": @"نوكيا", @"realme": @"ريلمي", @"oneplus": @"ون بلس", @"motorola": @"موتورولا",
                        @"tpv": @"فيليبس", @"mediatek": nil ?: @"", @"amlogic": @""};
    for (NSString *k in m) if ([l containsString:k] && [m[k] length]) return m[k];
    return nil;
}

@implementation RMLG (Android)

- (RMStream *)atS { return [self.stream isKindOfClass:RMStream.class] ? self.stream : nil; }

- (void)atOpen {
    RMTrace([NSString stringWithFormat:@"android open paired=%d", [self.device.key isEqualToString:@"paired"]]);
    if (!clientIdentity()) { self.error = @"خلل في ملف الشهادة داخل التطبيق."; self.state = RMConnFailed; return; }
    if ([self.device.key isEqualToString:@"paired"]) [self atRemote]; else [self atPair];
}
- (void)atClose { [self.atS close]; self.stream = nil; }

#pragma mark الربط

- (NSData *)pairMsg:(int)field body:(NSData *)b {
    NSMutableData *m = [NSMutableData data]; pbInt(m, 1, 2); pbInt(m, 2, 200); pbData(m, field, b); return m;
}
- (NSData *)encoding { NSMutableData *e = [NSMutableData data]; pbInt(e, 1, 3); pbInt(e, 2, 6); return e; }

- (void)atPair {
    [self atClose];
    self.state = RMConnConnecting;
    RMStream *s = [[RMStream alloc] initHost:self.device.ip port:6467];
    self.stream = s;
    __weak typeof(self) w = self; __weak RMStream *ws = s;
    s.onReady = ^{
        NSMutableData *b = [NSMutableData data]; pbStr(b, 1, @"atvremote"); pbStr(b, 2, @"Remoti iPhone");
        [ws send:[w pairMsg:10 body:b]];
    };
    s.onMessage = ^(NSData *msg) {
        if (ws != w.stream) return;
        NSDictionary *m = pbParse(msg);
        NSInteger st = [m[@2] integerValue];
        RMTrace([NSString stringWithFormat:@"pair rx st=%ld keys=%@", (long)st, [m.allKeys componentsJoinedByString:@","]]);
        if (st && st != 200) {
            [ws close]; w.stream = nil; w.needCode = nil;
            w.error = st == 402 || st == 401 ? @"الرمز غلط. اضغط «إعادة» وحاول مرة ثانية." : [NSString stringWithFormat:@"الجهاز رفض الربط (%ld). اضغط «إعادة».", (long)st];
            w.state = RMConnFailed; return;
        }
        if (m[@11]) {   // استلم طلب الربط
            NSMutableData *b = [NSMutableData data]; pbData(b, 1, [w encoding]); pbInt(b, 3, 1);
            [ws send:[w pairMsg:20 body:b]];
        } else if (m[@20]) {
            NSMutableData *b = [NSMutableData data]; pbData(b, 1, [w encoding]); pbInt(b, 2, 1);
            [ws send:[w pairMsg:30 body:b]];
        } else if (m[@31]) {   // الرمز ظهر على الشاشة
            w.needCode = @"android"; w.state = RMConnPairing;
        } else if (m[@41]) {   // تم الربط
            [ws close]; w.stream = nil; w.needCode = nil;
            w.device.key = @"paired"; [RMStore.shared saveDevice:w.device];
            [w atRemote];
        }
    };
    s.onClose = ^(NSString *why, BOOL ready) {
        if (ws != w.stream) return;
        w.stream = nil; w.needCode = nil;
        w.error = [NSString stringWithFormat:@"تعذّر الاتصال بجهاز الأندرويد. تأكد إنه شغّال وعلى نفس الواي فاي.\n(%@)", why];
        w.state = RMConnFailed;
    };
    [s start];
}
- (void)atSubmitCode:(NSString *)raw {
    NSString *code = [[raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] uppercaseString];
    RMStream *s = self.atS;
    if (code.length != 6 || !s) { self.error = @"الرمز لازم يكون ٦ خانات مثل الظاهر على الشاشة."; self.state = RMConnFailed; self.needCode = nil; return; }
    uint8_t cb[3];
    for (int i = 0; i < 3; i++) cb[i] = (uint8_t)strtoul([[code substringWithRange:NSMakeRange(i * 2, 2)] UTF8String], NULL, 16);
    SecCertificateRef mine = NULL; SecIdentityCopyCertificate(clientIdentity(), &mine);
    NSArray *c = rsaParts(mine), *sv = rsaParts(s.serverCert);
    if (mine) CFRelease(mine);
    if (!c || !sv) { self.error = @"تعذّر قراءة شهادة الجهاز."; self.state = RMConnFailed; self.needCode = nil; return; }
    NSMutableData *all = [NSMutableData data];
    [all appendData:c[0]]; [all appendData:c[1]]; [all appendData:sv[0]]; [all appendData:sv[1]]; [all appendBytes:cb + 1 length:2];
    uint8_t h[CC_SHA256_DIGEST_LENGTH]; CC_SHA256(all.bytes, (CC_LONG)all.length, h);
    if (h[0] != cb[0]) { self.error = @"الرمز غلط. تأكد من الحروف والأرقام وحاول مرة ثانية."; self.needCode = @"android"; self.state = RMConnPairing; [self changed]; return; }
    self.needCode = nil; self.state = RMConnConnecting;
    NSMutableData *b = [NSMutableData data]; pbData(b, 1, [NSData dataWithBytes:h length:sizeof h]);
    [s send:[self pairMsg:40 body:b]];
}

#pragma mark التحكم

- (void)atRemote {
    [self atClose];
    self.state = RMConnConnecting;
    RMStream *s = [[RMStream alloc] initHost:self.device.ip port:6466];
    self.stream = s;
    self.ext[@"rx"] = @0;
    __weak typeof(self) w = self; __weak RMStream *ws = s;
    s.onMessage = ^(NSData *msg) {
        if (ws != w.stream) return;
        w.ext[@"rx"] = @(CFAbsoluteTimeGetCurrent());
        [w atHandle:pbParse(msg) stream:ws];
    };
    s.onClose = ^(NSString *why, BOOL ready) {
        if (ws != w.stream) return;
        w.stream = nil;
        BOOL gotData = [w.ext[@"rx"] doubleValue] > 0;
        if (!gotData && w.state == RMConnConnecting) {
            // الجهاز ما قبل الشهادة: نحتاج نربط من جديد
            NSInteger tries = [w.ext[@"tries"] integerValue];
            if (tries < 1) { w.ext[@"tries"] = @(tries + 1); [w atRemote]; return; }
            w.ext[@"tries"] = @0; w.device.key = @""; [RMStore.shared saveDevice:w.device];
            [w atPair]; return;
        }
        if (w.state == RMConnReady && [w.ext[@"drops"] integerValue] < 3) { w.ext[@"drops"] = @([w.ext[@"drops"] integerValue] + 1); [w atRemote]; return; }
        w.error = [NSString stringWithFormat:@"انقطع الاتصال بجهاز الأندرويد. (%@)", why]; w.state = RMConnFailed;
    };
    [s start];
    NSInteger g = self.gen;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (w.gen == g && ws == w.stream && w.state == RMConnConnecting) { [ws close]; w.stream = nil; w.error = @"جهاز الأندرويد ما رد. تأكد إنه شغّال."; w.state = RMConnFailed; }
    });
    [self atWatch:s];
}
// الجهاز يرسل نبض كل ٥ ثوانٍ تقريباً؛ إذا سكت طويلاً نعيد الاتصال
- (void)atWatch:(RMStream *)s {
    __weak typeof(self) w = self; __weak RMStream *ws = s;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!ws || ws != w.stream) return;
        double rx = [w.ext[@"rx"] doubleValue];
        if (w.state == RMConnReady && rx > 0 && CFAbsoluteTimeGetCurrent() - rx > 20) { [ws close]; w.stream = nil; [w atRemote]; return; }
        [w atWatch:ws];
    });
}
- (void)atHandle:(NSDictionary *)m stream:(RMStream *)s {
    if (m[@1]) {   // إعدادات الجهاز
        NSDictionary *info = pbSub(pbSub(m, 1), 2);
        NSString *model = pbS(info, 1), *vendor = pbS(info, 2);
        if (model.length) {
            self.device.model = vendor.length ? [NSString stringWithFormat:@"%@ %@", vendor, model] : model;
            NSString *vn = vendorName([NSString stringWithFormat:@"%@ %@", vendor ?: @"", model]);
            if (vn && (!self.device.name.length || [self.device.name isEqualToString:RMKindName(@"android")])) self.device.name = [@"تلفزيون " stringByAppendingString:vn];
            [RMStore.shared saveDevice:self.device]; [self changed];
        }
        NSMutableData *di = [NSMutableData data]; pbStr(di, 1, @"iPhone"); pbStr(di, 2, @"Apple"); pbInt(di, 3, 1); pbStr(di, 4, @"1"); pbStr(di, 5, @"atvremote"); pbStr(di, 6, @"1.0.0");
        NSMutableData *cfg = [NSMutableData data]; pbInt(cfg, 1, 622); pbData(cfg, 2, di);
        NSMutableData *o = [NSMutableData data]; pbData(o, 1, cfg); [s send:o];
    }
    if (m[@2]) {
        NSMutableData *a = [NSMutableData data]; pbInt(a, 1, 622);
        NSMutableData *o = [NSMutableData data]; pbData(o, 2, a); [s send:o];
        [self atReady];
    }
    if (m[@8]) {   // نبض
        NSDictionary *p = pbSub(m, 8);
        NSMutableData *a = [NSMutableData data]; pbInt(a, 1, [p[@1] unsignedLongLongValue]);
        NSMutableData *o = [NSMutableData data]; pbData(o, 9, a); [s send:o];
    }
    if (m[@40]) [self atReady];
    if (m[@50]) {
        NSDictionary *v = pbSub(m, 50);
        if (v[@7]) self.volume = [v[@7] integerValue];
        self.muted = [v[@8] boolValue];
        [self changed];
    }
    if (m[@3]) RMTrace(@"android remote error msg");
}
- (void)atReady {
    if (self.state == RMConnReady) return;
    self.ext[@"tries"] = @0; self.ext[@"drops"] = @0;
    self.state = RMConnReady;
    self.apps = @[@{@"id": @"https://www.netflix.com/title", @"title": @"نتفليكس", @"bgColor": @"#E50914"},
                  @{@"id": @"https://www.youtube.com", @"title": @"يوتيوب", @"bgColor": @"#FF0000"},
                  @{@"id": @"https://app.primevideo.com", @"title": @"برايم فيديو", @"bgColor": @"#00A8E1"},
                  @{@"id": @"https://www.disneyplus.com", @"title": @"ديزني بلس", @"bgColor": @"#113CCF"},
                  @{@"id": @"https://tv.apple.com", @"title": @"أبل تي في", @"bgColor": @"#222222"},
                  @{@"id": @"https://shahid.mbc.net", @"title": @"شاهد", @"bgColor": @"#2CB34A"},
                  @{@"id": @"spotify://", @"title": @"سبوتيفاي", @"bgColor": @"#1DB954"}];
    self.inputs = @[@{@"id": @"INPUT_HUB", @"label": @"المصادر"}, @{@"id": @"HDMI1", @"label": @"إتش دي إم آي ١"}, @{@"id": @"HDMI2", @"label": @"إتش دي إم آي ٢"},
                    @{@"id": @"HDMI3", @"label": @"إتش دي إم آي ٣"}, @{@"id": @"HDMI4", @"label": @"إتش دي إم آي ٤"}, @{@"id": @"TV", @"label": @"التلفزيون"}];
    [self changed];
}
- (void)atButton:(NSString *)name {
    NSNumber *k = atKey(name);
    if (!k || !self.atS || self.state != RMConnReady) return;
    NSMutableData *a = [NSMutableData data]; pbInt(a, 1, k.unsignedLongLongValue); pbInt(a, 2, 3);
    NSMutableData *o = [NSMutableData data]; pbData(o, 10, a); [self.atS send:o];
}
- (void)atLaunch:(NSString *)link {
    if (!self.atS || self.state != RMConnReady) return;
    NSMutableData *a = [NSMutableData data]; pbStr(a, 1, link);
    NSMutableData *o = [NSMutableData data]; pbData(o, 90, a); [self.atS send:o];
}
@end
