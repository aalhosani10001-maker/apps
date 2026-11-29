#import "RM.h"
#import <Network/Network.h>
#import <CommonCrypto/CommonDigest.h>

// اتصال «ويب سوكت» مكتوب يدوياً فوق اتصال الشبكة مباشرة،
// حتى نتحكم بالتشفير (نقبل شهادة التلفزيون وإصداراته القديمة) وبرسالة البداية بالضبط

@implementation RMSocket {
    nw_connection_t _conn;
    NSMutableData *_buf;
    BOOL _open, _closed;
    NSString *_key;
    NSMutableData *_frag;
}

- (instancetype)initWithURL:(NSURL *)url {
    if ((self = [super init])) { _url = url; _buf = [NSMutableData data]; }
    return self;
}

- (void)fail:(NSString *)why {
    if (_closed) return;
    _closed = YES;
    if (_conn) nw_connection_cancel(_conn);
    void (^cb)(NSString *) = self.onClose;
    dispatch_async(dispatch_get_main_queue(), ^{ if (cb) cb(why); });
}

- (void)start {
    BOOL tls = [self.url.scheme isEqualToString:@"wss"];
    NSString *host = self.url.host;
    NSString *port = [NSString stringWithFormat:@"%@", self.url.port ?: (tls ? @443 : @80)];
    nw_endpoint_t ep = nw_endpoint_create_host(host.UTF8String, port.UTF8String);
    nw_parameters_t params;
    if (tls) {
        params = nw_parameters_create_secure_tcp(^(nw_protocol_options_t o) {
            sec_protocol_options_t so = nw_tls_copy_sec_protocol_options(o);
            sec_protocol_options_set_min_tls_protocol_version(so, tls_protocol_version_TLSv10);
            sec_protocol_options_set_verify_block(so, ^(sec_protocol_metadata_t m, sec_trust_t t, sec_protocol_verify_complete_t done) { done(true); }, dispatch_get_main_queue());
        }, ^(nw_protocol_options_t o) { nw_tcp_options_set_connection_timeout(o, 6); });
    } else {
        params = nw_parameters_create_secure_tcp(NW_PARAMETERS_DISABLE_PROTOCOL, ^(nw_protocol_options_t o) { nw_tcp_options_set_connection_timeout(o, 6); });
    }
    _conn = nw_connection_create(ep, params);
    nw_connection_set_queue(_conn, dispatch_get_main_queue());
    __weak typeof(self) w = self;
    nw_connection_set_state_changed_handler(_conn, ^(nw_connection_state_t st, nw_error_t err) {
        if (st == nw_connection_state_ready) [w handshake];
        else if (st == nw_connection_state_failed) [w fail:[NSString stringWithFormat:@"فشل الاتصال (%d)", err ? nw_error_get_error_code(err) : 0]];
        else if (st == nw_connection_state_waiting) [w fail:[NSString stringWithFormat:@"التلفزيون ما رد (%d)", err ? nw_error_get_error_code(err) : 0]];
    });
    nw_connection_start(_conn);
}

- (void)rawSend:(NSData *)d {
    if (!_conn || _closed) return;
    dispatch_data_t dd = dispatch_data_create(d.bytes, d.length, dispatch_get_main_queue(), DISPATCH_DATA_DESTRUCTOR_DEFAULT);
    nw_connection_send(_conn, dd, NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT, true, ^(nw_error_t e) {});
}

- (void)handshake {
    uint8_t k[16]; arc4random_buf(k, 16);
    _key = [[NSData dataWithBytes:k length:16] base64EncodedStringWithOptions:0];
    NSString *path = self.url.path.length ? self.url.path : @"/";
    if (self.url.query.length) path = [path stringByAppendingFormat:@"?%@", self.url.query];
    NSString *req = [NSString stringWithFormat:@"GET %@ HTTP/1.1\r\nHost: %@:%@\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: %@\r\nSec-WebSocket-Version: 13\r\n\r\n",
                     path, self.url.host, self.url.port, _key];
    [self rawSend:[req dataUsingEncoding:NSUTF8StringEncoding]];
    [self readMore];
}

- (void)readMore {
    if (!_conn || _closed) return;
    __weak typeof(self) w = self;
    nw_connection_receive(_conn, 1, 1 << 20, ^(dispatch_data_t content, nw_content_context_t ctx, bool complete, nw_error_t err) {
        typeof(self) s = w; if (!s || s->_closed) return;
        if (content) dispatch_data_apply(content, ^bool(dispatch_data_t r, size_t off, const void *buf, size_t len) { [s->_buf appendBytes:buf length:len]; return true; });
        [s process];
        if (err || (complete && !content)) { [s fail:@"أغلق التلفزيون الاتصال"]; return; }
        [s readMore];
    });
}

- (void)process {
    if (!_open) {
        NSRange end = [_buf rangeOfData:[@"\r\n\r\n" dataUsingEncoding:NSUTF8StringEncoding] options:0 range:NSMakeRange(0, _buf.length)];
        if (end.location == NSNotFound) return;
        NSString *head = [[NSString alloc] initWithData:[_buf subdataWithRange:NSMakeRange(0, end.location)] encoding:NSUTF8StringEncoding] ?: @"";
        [_buf replaceBytesInRange:NSMakeRange(0, NSMaxRange(end)) withBytes:NULL length:0];
        NSString *first = [head componentsSeparatedByString:@"\r\n"].firstObject;
        if (![first containsString:@" 101"]) { [self fail:[NSString stringWithFormat:@"رد التلفزيون: %@", first]]; return; }
        _open = YES;
        void (^cb)(void) = self.onOpen; if (cb) cb();
    }
    // قراءة الإطارات
    while (_buf.length >= 2) {
        const uint8_t *b = _buf.bytes;
        BOOL fin = b[0] & 0x80; int op = b[0] & 0x0F; BOOL masked = b[1] & 0x80;
        uint64_t len = b[1] & 0x7F; size_t hdr = 2;
        if (len == 126) { if (_buf.length < 4) return; len = (b[2] << 8) | b[3]; hdr = 4; }
        else if (len == 127) { if (_buf.length < 10) return; len = 0; for (int i = 0; i < 8; i++) len = (len << 8) | b[2 + i]; hdr = 10; }
        size_t mk = masked ? 4 : 0;
        if (_buf.length < hdr + mk + len) return;
        NSMutableData *payload = [[_buf subdataWithRange:NSMakeRange(hdr + mk, (NSUInteger)len)] mutableCopy];
        if (masked) { uint8_t *p = payload.mutableBytes; const uint8_t *m = b + hdr; for (uint64_t i = 0; i < len; i++) p[i] ^= m[i % 4]; }
        [_buf replaceBytesInRange:NSMakeRange(0, hdr + mk + (NSUInteger)len) withBytes:NULL length:0];
        if (op == 0x9) { [self sendFrame:0xA data:payload]; continue; }       // ping → pong
        if (op == 0xA) continue;
        if (op == 0x8) { [self fail:@"أغلق التلفزيون الاتصال"]; return; }
        if (op == 0x1 || op == 0x2) _frag = payload; else if (op == 0x0) [_frag appendData:payload];
        if (fin && _frag) {
            NSString *t = [[NSString alloc] initWithData:_frag encoding:NSUTF8StringEncoding];
            _frag = nil;
            void (^cb)(NSString *) = self.onMessage; if (t && cb) cb(t);
        }
    }
}

- (void)sendFrame:(int)op data:(NSData *)d {
    NSMutableData *f = [NSMutableData data];
    uint8_t h0 = 0x80 | op; [f appendBytes:&h0 length:1];
    NSUInteger n = d.length;
    if (n < 126) { uint8_t h1 = 0x80 | n; [f appendBytes:&h1 length:1]; }
    else if (n < 65536) { uint8_t h[3] = {0x80 | 126, (n >> 8) & 255, n & 255}; [f appendBytes:h length:3]; }
    else { uint8_t h[9]; h[0] = 0x80 | 127; for (int i = 0; i < 8; i++) h[1 + i] = (n >> (56 - 8 * i)) & 255; [f appendBytes:h length:9]; }
    uint8_t m[4]; arc4random_buf(m, 4); [f appendBytes:m length:4];
    NSMutableData *p = [d mutableCopy]; uint8_t *pp = p.mutableBytes; for (NSUInteger i = 0; i < n; i++) pp[i] ^= m[i % 4];
    [f appendData:p];
    [self rawSend:f];
}
- (void)send:(NSString *)text { if (_open) [self sendFrame:0x1 data:[text dataUsingEncoding:NSUTF8StringEncoding]]; }
- (void)ping { if (_open) [self sendFrame:0x9 data:[NSData data]]; }
- (BOOL)isOpen { return _open && !_closed; }
- (void)close {
    if (_closed) return;
    if (_open) [self sendFrame:0x8 data:[NSData data]];
    _closed = YES; self.onClose = nil; self.onMessage = nil; self.onOpen = nil;
    if (_conn) nw_connection_cancel(_conn);
}
@end
