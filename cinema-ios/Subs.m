#import "CN.h"
#import <zlib.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#define OS_BASE @"https://api.opensubtitles.com/api/v1"
#define OS_UA @"Cinema v1.0"

@interface CNSubs ()
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, copy) NSString *osToken, *osBase;
@end

@implementation CNSubs

+ (instancetype)shared { static CNSubs *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [CNSubs new]; }); return s; }

- (instancetype)init {
    if ((self = [super init])) {
        NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration;
        c.timeoutIntervalForRequest = 30;
        self.session = [NSURLSession sessionWithConfiguration:c];
    }
    return self;
}

- (NSData *)send:(NSMutableURLRequest *)r code:(NSInteger *)code {
    __block NSData *out = nil; __block NSInteger cd = 0;
    dispatch_semaphore_t s = dispatch_semaphore_create(0);
    [[self.session dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *res, NSError *e) {
        cd = ((NSHTTPURLResponse *)res).statusCode; out = d; dispatch_semaphore_signal(s);
    }] resume];
    dispatch_semaphore_wait(s, DISPATCH_TIME_FOREVER);
    if (code) *code = cd;
    return out;
}

static NSString *str(id v) { return [v isKindOfClass:NSString.class] && [v length] ? v : nil; }

#pragma mark - بصمة الملف (لمطابقة الترجمة مع نسخة الفيلم نفسها)

- (NSString *)movieHash:(NSString *)path {
    NSFileHandle *h = [NSFileHandle fileHandleForReadingAtPath:path];
    if (!h) return nil;
    unsigned long long size = [h seekToEndOfFile];
    if (size < 131072) { [h closeFile]; return nil; }
    uint64_t hash = size;
    [h seekToFileOffset:0];
    NSData *a = [h readDataOfLength:65536];
    [h seekToFileOffset:size - 65536];
    NSData *b = [h readDataOfLength:65536];
    [h closeFile];
    const uint64_t *pa = a.bytes, *pb = b.bytes;
    for (int i = 0; i < 8192; i++) hash += pa[i] + pb[i];
    return [NSString stringWithFormat:@"%016llx", hash];
}

#pragma mark - أوبن سبتايتلز

- (NSMutableURLRequest *)osReq:(NSString *)path method:(NSString *)m body:(NSDictionary *)body {
    NSString *base = self.osBase ?: OS_BASE;
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[base stringByAppendingString:path]]];
    r.HTTPMethod = m;
    [r setValue:[CNStore.shared setting:@"oskey"] forHTTPHeaderField:@"Api-Key"];
    [r setValue:OS_UA forHTTPHeaderField:@"User-Agent"];
    [r setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if (self.osToken) [r setValue:[@"Bearer " stringByAppendingString:self.osToken] forHTTPHeaderField:@"Authorization"];
    if (body) { [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"]; r.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil]; }
    return r;
}

- (void)osLogin {
    NSString *u = [CNStore.shared setting:@"osuser"], *p = [CNStore.shared setting:@"ospass"];
    if (self.osToken || !u.length || !p.length) return;
    NSInteger code = 0;
    NSData *d = [self send:[self osReq:@"/login" method:@"POST" body:@{@"username": u, @"password": p}] code:&code];
    NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    if (str(j[@"token"])) {
        self.osToken = j[@"token"];
        if (str(j[@"base_url"])) self.osBase = [NSString stringWithFormat:@"https://%@/api/v1", j[@"base_url"]];
    }
}

- (NSArray *)osSearch:(CNItem *)item langs:(NSArray *)langs err:(NSString **)err {
    if (![CNStore.shared setting:@"oskey"].length) return @[];
    NSDictionary *m = item.meta;
    NSMutableDictionary *q = [NSMutableDictionary dictionary];
    q[@"languages"] = [[langs componentsJoinedByString:@","] lowercaseString];
    NSString *imdb = m[@"imdb"];
    if (m[@"season"] && imdb) {
        q[@"parent_imdb_id"] = [imdb stringByReplacingOccurrencesOfString:@"tt" withString:@""];
        q[@"season_number"] = m[@"season"]; q[@"episode_number"] = m[@"episode"];
    } else if (imdb) q[@"imdb_id"] = [imdb stringByReplacingOccurrencesOfString:@"tt" withString:@""];
    else {
        NSDictionary *p = [CNMeta parseName:item.name];
        q[@"query"] = p[@"title"];
        if (p[@"season"]) { q[@"season_number"] = p[@"season"]; q[@"episode_number"] = p[@"episode"]; }
    }
    NSURL *u = [item openURL];
    if (u.isFileURL) { NSString *h = [self movieHash:u.path]; if (h) q[@"moviehash"] = h; }
    NSURLComponents *c = [NSURLComponents componentsWithString:@"/subtitles"];
    NSMutableArray *qi = [NSMutableArray array];
    for (NSString *k in [q.allKeys sortedArrayUsingSelector:@selector(compare:)]) [qi addObject:[NSURLQueryItem queryItemWithName:k value:[q[k] description]]];
    c.queryItems = qi;
    NSInteger code = 0;
    NSData *d = [self send:[self osReq:c.string method:@"GET" body:nil] code:&code];
    NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    if (code == 401 || code == 403) { if (err) *err = L(@"مفتاح أوبن سبتايتلز غير صحيح."); return @[]; }
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *x in j[@"data"]) {
        NSDictionary *a = x[@"attributes"];
        NSDictionary *f = [a[@"files"] firstObject];
        if (!f[@"file_id"]) continue;
        [out addObject:@{@"source": @"os", @"name": str(a[@"release"]) ?: str(f[@"file_name"]) ?: @"", @"lang": str(a[@"language"]) ?: @"",
                         @"downloads": a[@"download_count"] ?: @0, @"file_id": f[@"file_id"], @"match": @([a[@"moviehash_match"] boolValue])}];
    }
    return out;
}

- (NSString *)osDownload:(NSDictionary *)r err:(NSString **)err {
    [self osLogin];
    NSInteger code = 0;
    NSData *d = [self send:[self osReq:@"/download" method:@"POST" body:@{@"file_id": r[@"file_id"], @"sub_format": @"srt"}] code:&code];
    NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    NSString *link = str(j[@"link"]);
    if (!link) {
        NSString *msg = str(j[@"message"]) ?: str(j[@"errors"]);
        if (err) *err = code == 406 || code == 401 ? L(@"وصلت للحد اليومي للتحميل أو تحتاج تسجيل الدخول في أوبن سبتايتلز من الإعدادات.") : (msg ?: L(@"تعذّر تحميل الترجمة."));
        return nil;
    }
    NSMutableURLRequest *g = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:link]];
    NSData *sub = [self send:g code:&code];
    if (!sub.length) { if (err) *err = L(@"تعذّر تحميل الترجمة."); return nil; }
    return [self saveText:sub ext:@"srt" tag:[NSString stringWithFormat:@"os-%@-%@", r[@"lang"], r[@"file_id"]]];
}

#pragma mark - سب دي إل

- (NSArray *)subdlSearch:(CNItem *)item langs:(NSArray *)langs err:(NSString **)err {
    NSString *key = [CNStore.shared setting:@"subdlkey"];
    if (!key.length) return @[];
    NSDictionary *m = item.meta;
    NSURLComponents *c = [NSURLComponents componentsWithString:@"https://api.subdl.com/api/v1/subtitles"];
    NSMutableArray *q = [NSMutableArray arrayWithArray:@[[NSURLQueryItem queryItemWithName:@"api_key" value:key],
                                                         [NSURLQueryItem queryItemWithName:@"languages" value:[[langs componentsJoinedByString:@","] uppercaseString]],
                                                         [NSURLQueryItem queryItemWithName:@"subs_per_page" value:@"30"]]];
    NSDictionary *p = [CNMeta parseName:item.name];
    NSNumber *season = m[@"season"] ?: p[@"season"], *episode = m[@"episode"] ?: p[@"episode"];
    if (m[@"imdb"]) [q addObject:[NSURLQueryItem queryItemWithName:@"imdb_id" value:m[@"imdb"]]];
    else [q addObject:[NSURLQueryItem queryItemWithName:@"film_name" value:p[@"title"]]];
    [q addObject:[NSURLQueryItem queryItemWithName:@"type" value:season ? @"tv" : @"movie"]];
    if (season) { [q addObject:[NSURLQueryItem queryItemWithName:@"season_number" value:season.stringValue]]; [q addObject:[NSURLQueryItem queryItemWithName:@"episode_number" value:episode.stringValue]]; }
    c.queryItems = q;
    NSInteger code = 0;
    NSData *d = [self send:[NSMutableURLRequest requestWithURL:c.URL] code:&code];
    NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    if (![j[@"status"] boolValue]) { if (err && str(j[@"error"])) *err = j[@"error"]; return @[]; }
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *x in j[@"subtitles"]) {
        if (!str(x[@"url"])) continue;
        [out addObject:@{@"source": @"subdl", @"name": str(x[@"release_name"]) ?: str(x[@"name"]) ?: @"", @"lang": [str(x[@"lang"]) ?: str(x[@"language"]) ?: @"" lowercaseString],
                         @"downloads": @0, @"url": x[@"url"]}];
    }
    return out;
}

// فك ضغط ملف مضغوط واستخراج أول ملف ترجمة
static NSData *unzipFirstSub(NSData *zip, NSString **outName) {
    const uint8_t *p = zip.bytes; size_t n = zip.length;
    if (n < 22) return nil;
    size_t eocd = SIZE_MAX;
    for (size_t i = n - 22; i > 0 && i + 65557 > n; i--) if (p[i] == 0x50 && p[i + 1] == 0x4b && p[i + 2] == 5 && p[i + 3] == 6) { eocd = i; break; }
    if (eocd == SIZE_MAX) return nil;
    uint16_t count = p[eocd + 10] | (p[eocd + 11] << 8);
    uint32_t cd = p[eocd + 16] | (p[eocd + 17] << 8) | (p[eocd + 18] << 16) | ((uint32_t)p[eocd + 19] << 24);
    size_t off = cd;
    for (int e = 0; e < count && off + 46 <= n; e++) {
        if (!(p[off] == 0x50 && p[off + 1] == 0x4b && p[off + 2] == 1 && p[off + 3] == 2)) break;
        uint16_t method = p[off + 10] | (p[off + 11] << 8);
        uint32_t csize = p[off + 20] | (p[off + 21] << 8) | (p[off + 22] << 16) | ((uint32_t)p[off + 23] << 24);
        uint32_t usize = p[off + 24] | (p[off + 25] << 8) | (p[off + 26] << 16) | ((uint32_t)p[off + 27] << 24);
        uint16_t nl = p[off + 28] | (p[off + 29] << 8), xl = p[off + 30] | (p[off + 31] << 8), cl = p[off + 32] | (p[off + 33] << 8);
        uint32_t lho = p[off + 42] | (p[off + 43] << 8) | (p[off + 44] << 16) | ((uint32_t)p[off + 45] << 24);
        NSString *name = [[NSString alloc] initWithBytes:p + off + 46 length:nl encoding:NSUTF8StringEncoding] ?: @"sub.srt";
        off += 46 + nl + xl + cl;
        NSString *ext = name.pathExtension.lowercaseString;
        if (![@[@"srt", @"ass", @"ssa", @"vtt", @"sub"] containsObject:ext]) continue;
        if (lho + 30 > n) continue;
        uint16_t lnl = p[lho + 26] | (p[lho + 27] << 8), lxl = p[lho + 28] | (p[lho + 29] << 8);
        size_t data = lho + 30 + lnl + lxl;
        if (data + csize > n) continue;
        if (outName) *outName = name;
        if (method == 0) return [NSData dataWithBytes:p + data length:csize];
        if (method != 8) continue;
        NSMutableData *out = [NSMutableData dataWithLength:usize ?: csize * 6];
        z_stream z = {0};
        if (inflateInit2(&z, -15) != Z_OK) continue;
        z.next_in = (Bytef *)(p + data); z.avail_in = csize;
        z.next_out = out.mutableBytes; z.avail_out = (uInt)out.length;
        int rc = inflate(&z, Z_FINISH);
        size_t got = z.total_out;
        inflateEnd(&z);
        if (rc == Z_STREAM_END || got > 0) { out.length = got; return out; }
    }
    return nil;
}

- (NSString *)subdlDownload:(NSDictionary *)r err:(NSString **)err {
    NSString *u = [@"https://dl.subdl.com" stringByAppendingString:r[@"url"]];
    NSInteger code = 0;
    NSData *z = [self send:[NSMutableURLRequest requestWithURL:[NSURL URLWithString:u]] code:&code];
    if (!z.length) { if (err) *err = L(@"تعذّر تحميل الترجمة."); return nil; }
    NSString *name = nil;
    NSData *sub = unzipFirstSub(z, &name);
    if (!sub) { if (err) *err = L(@"الملف المضغوط لا يحتوي ترجمة."); return nil; }
    return [self saveText:sub ext:name.pathExtension.lowercaseString ?: @"srt" tag:[NSString stringWithFormat:@"subdl-%@-%@", r[@"lang"], CNMD5(r[@"url"])]];
}

#pragma mark - المصدر المجاني (قاعدة أوبن سبتايتلز بدون مفتاح)

- (NSArray *)freeSearch:(CNItem *)item langs:(NSArray *)langs err:(NSString **)err {
    NSDictionary *m = item.meta;
    NSString *imdb = m[@"imdb"];
    if (!imdb) { if (err) *err = L(@"لم يتم التعرف على الفيلم بعد. انتظر ظهور معلوماته أو استخدم «تصحيح المعلومات»."); return @[]; }
    BOOL tv = m[@"season"] != nil;
    NSString *vid = tv ? [NSString stringWithFormat:@"%@:%@:%@", imdb, m[@"season"], m[@"episode"]] : imdb;
    NSString *extra = @"";
    NSURL *u = [item openURL];
    if (u.isFileURL) {
        NSString *h = [self movieHash:u.path];
        unsigned long long sz = [[NSFileManager.defaultManager attributesOfItemAtPath:u.path error:nil] fileSize];
        if (h) extra = [NSString stringWithFormat:@"/videoHash=%@&videoSize=%llu", h, sz];
    }
    NSString *url = [NSString stringWithFormat:@"https://opensubtitles-v3.strem.io/subtitles/%@/%@%@.json", tv ? @"series" : @"movie", vid, extra];
    NSInteger code = 0;
    NSData *d = [self send:[NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]] code:&code];
    NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
    if (!j) { if (err) *err = L(@"تعذّر الاتصال بموقع الترجمة. تأكد من الإنترنت."); return @[]; }
    NSDictionary *map = @{@"ar": @[@"ara", @"ar"], @"en": @[@"eng", @"en"]};
    NSMutableSet *want = [NSMutableSet set];
    for (NSString *l in langs) [want addObjectsFromArray:map[l] ?: @[l]];
    NSMutableArray *out = [NSMutableArray array];
    NSInteger rank = 0;
    for (NSDictionary *x in j[@"subtitles"]) {
        NSString *lang = str(x[@"lang"]) ?: @"";
        if (![want containsObject:lang] || !str(x[@"url"])) continue;
        NSString *two = [lang isEqualToString:@"ara"] ? @"ar" : [lang isEqualToString:@"eng"] ? @"en" : lang;
        [out addObject:@{@"source": @"free", @"name": str(x[@"subtitleFileName"]) ?: str(x[@"movieReleaseName"]) ?: [NSString stringWithFormat:L(@"ترجمة %@"), CNNum(++rank, 0)],
                         @"lang": two, @"downloads": @0, @"url": x[@"url"], @"match": @(extra.length && [x[@"m"] isEqualToString:@"h"])}];
    }
    return out;
}

- (NSString *)freeDownload:(NSDictionary *)r err:(NSString **)err {
    NSInteger code = 0;
    NSData *sub = [self send:[NSMutableURLRequest requestWithURL:[NSURL URLWithString:r[@"url"]]] code:&code];
    if (!sub.length || code >= 400) { if (err) *err = L(@"تعذّر تحميل الترجمة."); return nil; }
    NSString *ext = [[r[@"name"] pathExtension] lowercaseString];
    if (![@[@"srt", @"ass", @"ssa", @"vtt", @"sub"] containsObject:ext]) ext = @"srt";
    return [self saveText:sub ext:ext tag:[NSString stringWithFormat:@"%@-%@", r[@"lang"], CNMD5(r[@"url"])]];
}

#pragma mark - مشترك

- (NSString *)saveText:(NSData *)d ext:(NSString *)ext tag:(NSString *)tag {
    // يُحفظ مؤقتاً، ثم يُنقل لمجلد ترجمات الفيلم
    NSString *p = [NSTemporaryDirectory() stringByAppendingPathComponent:[tag stringByAppendingPathExtension:ext.length ? ext : @"srt"]];
    [d writeToFile:p atomically:YES];
    return p;
}

- (void)searchFor:(CNItem *)item langs:(NSArray<NSString *> *)langs completion:(void (^)(NSArray<NSDictionary *> *, NSString *))done {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        __block NSString *e1 = nil, *e2 = nil, *e0 = nil;
        __block NSArray *a = @[], *b = @[], *f = @[];
        dispatch_group_t g = dispatch_group_create();
        dispatch_group_async(g, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ NSString *e = nil; f = [self freeSearch:item langs:langs err:&e] ?: @[]; e0 = e; });
        dispatch_group_async(g, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ NSString *e = nil; a = [self osSearch:item langs:langs err:&e] ?: @[]; e1 = e; });
        dispatch_group_async(g, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ NSString *e = nil; b = [self subdlSearch:item langs:langs err:&e] ?: @[]; e2 = e; });
        dispatch_group_wait(g, DISPATCH_TIME_FOREVER);
        NSMutableArray *all = [NSMutableArray arrayWithArray:f];
        [all addObjectsFromArray:a];
        [all addObjectsFromArray:b];
        [all sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *x, NSDictionary *y) {
            if ([x[@"match"] boolValue] != [y[@"match"] boolValue]) return [x[@"match"] boolValue] ? NSOrderedAscending : NSOrderedDescending;
            return [y[@"downloads"] compare:x[@"downloads"]];
        }];
        [item closeURL];
        dispatch_async(dispatch_get_main_queue(), ^{ done(all, all.count ? nil : (e0 ?: e1 ?: e2 ?: L(@"لا توجد ترجمات لهذا الفيلم بهذه اللغة. جرّب لغة أخرى من الأعلى."))); });
    });
}

- (void)download:(NSDictionary *)r forItem:(CNItem *)item completion:(void (^)(NSString *, NSString *))done {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *err = nil;
        NSString *tmp = [r[@"source"] isEqualToString:@"free"] ? [self freeDownload:r err:&err] : [r[@"source"] isEqualToString:@"os"] ? [self osDownload:r err:&err] : [self subdlDownload:r err:&err];
        NSString *final = nil;
        if (tmp) {
            final = [[CNStore.shared subsDirFor:item] stringByAppendingPathComponent:tmp.lastPathComponent];
            [NSFileManager.defaultManager removeItemAtPath:final error:nil];
            [NSFileManager.defaultManager moveItemAtPath:tmp toPath:final error:nil];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(final, err); });
    });
}

@end

#pragma mark - شاشة البحث عن الترجمة

@interface CNSubsVC () <UIDocumentPickerDelegate>
@property (nonatomic, strong) CNItem *item;
@property (nonatomic, copy) void (^onLoaded)(NSString *);
@property (nonatomic, strong) NSArray<NSDictionary *> *results;
@property (nonatomic, strong) UISegmentedControl *seg;
@property (nonatomic, copy) NSString *message;
@property (nonatomic) BOOL loading;
@end

@implementation CNSubsVC

- (instancetype)initWithItem:(CNItem *)item onLoaded:(void (^)(NSString *))onLoaded {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) { self.item = item; self.onLoaded = onLoaded; }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = L(@"الترجمة");
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(done)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"folder"] style:UIBarButtonItemStylePlain target:self action:@selector(pickFile)];
    self.seg = [[UISegmentedControl alloc] initWithItems:@[L(@"العربية"), @"English", L(@"الاثنتان")]];
    NSString *def = [CNStore.shared setting:@"sublang"] ?: @"ar";
    self.seg.selectedSegmentIndex = [def isEqualToString:@"en"] ? 1 : 0;
    [self.seg addTarget:self action:@selector(search) forControlEvents:UIControlEventValueChanged];
    self.navigationItem.titleView = self.seg;
    [self search];
}

- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }

- (NSArray *)langs { return self.seg.selectedSegmentIndex == 0 ? @[@"ar"] : self.seg.selectedSegmentIndex == 1 ? @[@"en"] : @[@"ar", @"en"]; }

- (void)search {
    self.loading = YES; self.results = @[]; self.message = L(@"جاري البحث في مواقع الترجمة…");
    [self.tableView reloadData];
    [CNSubs.shared searchFor:self.item langs:self.langs completion:^(NSArray *res, NSString *err) {
        self.loading = NO; self.results = res; self.message = err;
        [self.tableView reloadData];
    }];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 1; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return self.results.count; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s { return self.results.count ? L(@"العلامة ✓ تعني أن الترجمة مطابقة لنسخة الفيلم نفسها. زر المجلد يضيف ترجمة من ملفاتك.") : self.message; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    NSDictionary *r = self.results[ip.row];
    c.textLabel.text = [NSString stringWithFormat:@"%@%@", [r[@"match"] boolValue] ? @"✓ " : @"", r[@"name"]];
    c.textLabel.numberOfLines = 2;
    c.textLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    NSString *src = [r[@"source"] isEqualToString:@"sub" "dl"] ? L(@"سب دي إل") : L(@"أوبن سبتايتلز");
    NSString *lang = [[NSLocale localeWithLocaleIdentifier:CNIsArabic() ? @"ar" : @"en"] localizedStringForLanguageCode:r[@"lang"]] ?: r[@"lang"];
    NSString *dl = [r[@"downloads"] intValue] > 0 ? [NSString stringWithFormat:L(@" · %@ تحميل"), CNNum([r[@"downloads"] intValue], 0)] : @"";
    c.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@%@", lang, src, dl];
    c.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    c.imageView.image = [UIImage systemImageNamed:@"captions.bubble"];
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *r = self.results[ip.row];
    UIAlertController *w = [UIAlertController alertControllerWithTitle:nil message:L(@"جاري تحميل الترجمة…") preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:w animated:YES completion:nil];
    [CNSubs.shared download:r forItem:self.item completion:^(NSString *path, NSString *err) {
        [w dismissViewControllerAnimated:YES completion:^{
            if (!path) { [self presentViewController:CNAlert(nil, err ?: L(@"تعذّر تحميل الترجمة.")) animated:YES completion:nil]; return; }
            if (self.onLoaded) self.onLoaded(path);
            [self done];
        }];
    }];
}

- (void)pickFile {
    NSArray *types = @[[UTType typeWithFilenameExtension:@"srt"] ?: UTTypeText, [UTType typeWithFilenameExtension:@"ass"] ?: UTTypeText, UTTypeText, UTTypeData];
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
    p.delegate = self;
    [self presentViewController:p animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *u = urls.firstObject;
    if (!u) return;
    NSString *dest = [[CNStore.shared subsDirFor:self.item] stringByAppendingPathComponent:u.lastPathComponent];
    [NSFileManager.defaultManager removeItemAtPath:dest error:nil];
    [NSFileManager.defaultManager copyItemAtURL:u toURL:[NSURL fileURLWithPath:dest] error:nil];
    if (self.onLoaded) self.onLoaded(dest);
    [self done];
}

@end
