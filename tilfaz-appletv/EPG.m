#import "TV.h"
#import <zlib.h>

@implementation TVProgram @end

// دليل البرامج: الآن والتالي لكل قناة
@interface TVEPG () <NSXMLParserDelegate>
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSArray<TVProgram *> *> *xml;  // قناة ← برامج
@property (nonatomic, strong) NSMutableDictionary *shortCache;
@property (nonatomic) NSInteger xmlState; // 0 لم يبدأ، 1 جاري، 2 جاهز، 3 فشل
@property (nonatomic, strong) NSMutableArray *waiting;
// أثناء القراءة
@property (nonatomic, strong) NSMutableDictionary *tmp;
@property (nonatomic, strong) TVProgram *curProg;
@property (nonatomic, copy) NSString *curChannel;
@property (nonatomic, strong) NSMutableString *text;
@property (nonatomic, strong) NSDateFormatter *fmt;
@property (nonatomic, strong) NSDate *winStart, *winEnd;
@end

@implementation TVEPG

+ (instancetype)shared { static TVEPG *e; static dispatch_once_t o; dispatch_once(&o, ^{ e = [TVEPG new]; }); return e; }

- (instancetype)init {
    if ((self = [super init])) {
        NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration;
        c.timeoutIntervalForRequest = 30; c.timeoutIntervalForResource = 180;
        self.session = [NSURLSession sessionWithConfiguration:c];
        self.shortCache = [NSMutableDictionary dictionary];
        self.waiting = [NSMutableArray array];
    }
    return self;
}

- (void)reset { @synchronized (self) { self.xml = nil; self.xmlState = 0; [self.shortCache removeAllObjects]; } }

static NSString *b64(id v) {
    if (![v isKindOfClass:NSString.class] || ![v length]) return nil;
    NSData *d = [[NSData alloc] initWithBase64EncodedString:v options:NSDataBase64DecodingIgnoreUnknownCharacters];
    NSString *s = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil;
    return s.length ? s : v;
}

static NSArray *nowNextOf(NSArray<TVProgram *> *all) {
    NSDate *now = NSDate.date;
    NSMutableArray *out = [NSMutableArray array];
    for (TVProgram *p in all) {
        if ([p.stop compare:now] == NSOrderedAscending) continue;
        [out addObject:p];
        if (out.count == 2) break;
    }
    return out;
}

- (void)nowNext:(TVItem *)ch completion:(void (^)(NSArray<TVProgram *> *))done {
    if (!ch) { done(@[]); return; }
    NSDictionary *pl = TVStore.shared.active;
    if ([pl[@"type"] isEqualToString:@"xtream"] && ch.streamId) {
        NSString *key = ch.streamId;
        NSDictionary *c = self.shortCache[key];
        if (c && -[c[@"t"] timeIntervalSinceNow] < 300) { done(nowNextOf(c[@"p"])); return; }
        NSString *u = [TVStore.shared xtreamAPI:@"get_short_epg" extra:[NSString stringWithFormat:@"&stream_id=%@&limit=4", ch.streamId]];
        [[self.session dataTaskWithURL:[NSURL URLWithString:u] completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
            NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            NSMutableArray *progs = [NSMutableArray array];
            if ([j isKindOfClass:NSDictionary.class] && [j[@"epg_listings"] isKindOfClass:NSArray.class]) {
                for (NSDictionary *x in j[@"epg_listings"]) {
                    TVProgram *p = [TVProgram new];
                    p.title = b64(x[@"title"]) ?: @"";
                    p.desc = b64(x[@"description"]);
                    double st = [x[@"start_timestamp"] doubleValue], en = [x[@"stop_timestamp"] doubleValue];
                    if (st <= 0 || en <= 0) continue;
                    p.start = [NSDate dateWithTimeIntervalSince1970:st]; p.stop = [NSDate dateWithTimeIntervalSince1970:en];
                    [progs addObject:p];
                }
            }
            @synchronized (self) { self.shortCache[key] = @{@"t": NSDate.date, @"p": progs}; }
            NSArray *nn = nowNextOf(progs);
            if (nn.count || !ch.epgId) { dispatch_async(dispatch_get_main_queue(), ^{ done(nn); }); return; }
            [self fromXML:ch done:done];
        }] resume];
        return;
    }
    [self fromXML:ch done:done];
}

- (void)fromXML:(TVItem *)ch done:(void (^)(NSArray<TVProgram *> *))done {
    if (!ch.epgId.length || !TVStore.shared.epgURL.length) { dispatch_async(dispatch_get_main_queue(), ^{ done(@[]); }); return; }
    @synchronized (self) {
        if (self.xmlState == 2) { NSArray *nn = nowNextOf(self.xml[ch.epgId.lowercaseString]); dispatch_async(dispatch_get_main_queue(), ^{ done(nn); }); return; }
        if (self.xmlState == 3) { dispatch_async(dispatch_get_main_queue(), ^{ done(@[]); }); return; }
        [self.waiting addObject:@[ch.epgId.lowercaseString, [done copy]]];
        if (self.xmlState == 1) return;
        self.xmlState = 1;
    }
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:TVStore.shared.epgURL]];
    [r setValue:TVStore.shared.userAgent forHTTPHeaderField:@"User-Agent"];
    [[self.session dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *res, NSError *e) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ [self parseXML:d]; });
    }] resume];
}

static NSData *gunzip(NSData *d) {
    if (d.length < 2) return d;
    const uint8_t *b = d.bytes;
    if (!(b[0] == 0x1f && b[1] == 0x8b)) return d;
    z_stream z = {0};
    if (inflateInit2(&z, 16 + MAX_WBITS) != Z_OK) return nil;
    NSMutableData *out = [NSMutableData dataWithLength:d.length * 6];
    z.next_in = (Bytef *)d.bytes; z.avail_in = (uInt)d.length;
    int rc;
    do {
        if (z.total_out >= out.length) out.length += d.length * 2;
        z.next_out = (Bytef *)out.mutableBytes + z.total_out;
        z.avail_out = (uInt)(out.length - z.total_out);
        rc = inflate(&z, Z_SYNC_FLUSH);
    } while (rc == Z_OK);
    out.length = z.total_out;
    inflateEnd(&z);
    return rc == Z_STREAM_END || out.length ? out : nil;
}

- (void)parseXML:(NSData *)raw {
    NSData *d = gunzip(raw);
    self.tmp = [NSMutableDictionary dictionary];
    self.fmt = [NSDateFormatter new];
    self.fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    self.fmt.dateFormat = @"yyyyMMddHHmmss Z";
    self.winStart = [NSDate dateWithTimeIntervalSinceNow:-3 * 3600];
    self.winEnd = [NSDate dateWithTimeIntervalSinceNow:18 * 3600];
    BOOL ok = NO;
    if (d.length) {
        NSXMLParser *p = [[NSXMLParser alloc] initWithData:d];
        p.delegate = self;
        ok = [p parse] || self.tmp.count;
    }
    for (NSString *k in self.tmp) [self.tmp[k] sortUsingComparator:^NSComparisonResult(TVProgram *a, TVProgram *b) { return [a.start compare:b.start]; }];
    NSArray *waiting;
    @synchronized (self) {
        self.xml = self.tmp; self.tmp = nil;
        self.xmlState = ok ? 2 : 3;
        waiting = [self.waiting copy]; [self.waiting removeAllObjects];
    }
    for (NSArray *w in waiting) {
        NSArray *nn = nowNextOf(self.xml[w[0]]);
        void (^cb)(NSArray *) = w[1];
        dispatch_async(dispatch_get_main_queue(), ^{ cb(nn); });
    }
}

- (NSDate *)date:(NSString *)s {
    if (s.length < 14) return nil;
    NSString *t = s.length >= 20 ? s : [[s substringToIndex:14] stringByAppendingString:@" +0000"];
    return [self.fmt dateFromString:t] ?: [self.fmt dateFromString:[[s substringToIndex:14] stringByAppendingString:@" +0000"]];
}

- (void)parser:(NSXMLParser *)p didStartElement:(NSString *)el namespaceURI:(NSString *)ns qualifiedName:(NSString *)q attributes:(NSDictionary *)a {
    if ([el isEqualToString:@"programme"]) {
        NSDate *st = [self date:a[@"start"]], *en = [self date:a[@"stop"]];
        if (!st || !en || [en compare:self.winStart] == NSOrderedAscending || [st compare:self.winEnd] == NSOrderedDescending) { self.curProg = nil; return; }
        self.curProg = [TVProgram new]; self.curProg.start = st; self.curProg.stop = en;
        self.curChannel = [a[@"channel"] lowercaseString];
    } else if (self.curProg && ([el isEqualToString:@"title"] || [el isEqualToString:@"desc"])) {
        self.text = [NSMutableString string];
    }
}
- (void)parser:(NSXMLParser *)p foundCharacters:(NSString *)s { [self.text appendString:s]; }
- (void)parser:(NSXMLParser *)p didEndElement:(NSString *)el namespaceURI:(NSString *)ns qualifiedName:(NSString *)q {
    if (!self.curProg) return;
    if ([el isEqualToString:@"title"] && !self.curProg.title) self.curProg.title = [self.text copy];
    else if ([el isEqualToString:@"desc"] && !self.curProg.desc) self.curProg.desc = [self.text copy];
    else if ([el isEqualToString:@"programme"]) {
        if (self.curChannel) {
            NSMutableArray *a = self.tmp[self.curChannel];
            if (!a) { a = [NSMutableArray array]; self.tmp[self.curChannel] = a; }
            [a addObject:self.curProg];
        }
        self.curProg = nil;
    }
    self.text = nil;
}

@end
