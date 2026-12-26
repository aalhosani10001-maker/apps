#import "CN.h"

@interface CNMeta ()
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSCache *imgCache;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic) BOOL running;
@end

@implementation CNMeta

+ (instancetype)shared { static CNMeta *m; static dispatch_once_t o; dispatch_once(&o, ^{ m = [CNMeta new]; }); return m; }

- (instancetype)init {
    if ((self = [super init])) {
        NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration;
        c.timeoutIntervalForRequest = 20;
        self.session = [NSURLSession sessionWithConfiguration:c];
        self.imgCache = [NSCache new];
        self.imgCache.countLimit = 300;
        self.queue = dispatch_queue_create("meta", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

#pragma mark - تحليل اسم الملف

+ (NSDictionary *)parseName:(NSString *)file {
    NSString *s = file.stringByDeletingPathExtension;
    s = [s stringByReplacingOccurrencesOfString:@"[._]" withString:@" " options:NSRegularExpressionSearch range:NSMakeRange(0, s.length)];
    NSMutableDictionary *r = [NSMutableDictionary dictionary];
    NSRegularExpression *ep = [NSRegularExpression regularExpressionWithPattern:@"\\b(?:S(\\d{1,2})\\s?E(\\d{1,3})|(\\d{1,2})x(\\d{2,3}))\\b" options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *m = [ep firstMatchInString:s options:0 range:NSMakeRange(0, s.length)];
    NSUInteger cut = s.length;
    if (m) {
        NSRange sr = [m rangeAtIndex:1].location != NSNotFound ? [m rangeAtIndex:1] : [m rangeAtIndex:3];
        NSRange er = [m rangeAtIndex:2].location != NSNotFound ? [m rangeAtIndex:2] : [m rangeAtIndex:4];
        r[@"season"] = @([[s substringWithRange:sr] intValue]);
        r[@"episode"] = @([[s substringWithRange:er] intValue]);
        cut = m.range.location;
    }
    NSRegularExpression *yr = [NSRegularExpression regularExpressionWithPattern:@"[\\(\\[ ]((?:19|20)\\d{2})(?:[\\)\\] ]|$)" options:0 error:nil];
    for (NSTextCheckingResult *y in [yr matchesInString:s options:0 range:NSMakeRange(0, s.length)]) {
        if (y.range.location == 0) continue;
        r[@"year"] = @([[s substringWithRange:[y rangeAtIndex:1]] intValue]);
        cut = MIN(cut, y.range.location);
        break;
    }
    NSRegularExpression *tags = [NSRegularExpression regularExpressionWithPattern:@"\\b(2160p|1080p|720p|480p|4k|uhd|bluray|blu ray|brrip|bdrip|web ?dl|webrip|web|hdrip|dvdrip|hdtv|x264|x265|h264|h265|hevc|hdr|hdr10|dv|aac|ac3|dts|atmos|remux|proper|repack|extended|unrated|imax|10bit|multi|dubbed|arabic)\\b" options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *t = [tags firstMatchInString:s options:0 range:NSMakeRange(0, s.length)];
    if (t && t.range.location > 0) cut = MIN(cut, t.range.location);
    NSString *title = [s substringToIndex:cut];
    title = [title stringByReplacingOccurrencesOfString:@"\\[[^\\]]*\\]|\\([^\\)]*\\)" withString:@" " options:NSRegularExpressionSearch range:NSMakeRange(0, title.length)];
    title = [title stringByReplacingOccurrencesOfString:@"\\s+" withString:@" " options:NSRegularExpressionSearch range:NSMakeRange(0, title.length)];
    title = [title stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" -"]];
    r[@"title"] = title.length ? title : s;
    return r;
}

#pragma mark - المصادر المجانية: بحث آي إم دي بي + تفاصيل مجانية بنفس رقم آي إم دي بي

static NSString *str(id v) { return [v isKindOfClass:NSString.class] && [v length] ? v : nil; }

// يحذف القيم الفارغة من الرد حتى لا تكسر الحفظ أو العرض
static id CNStrip(id v) {
    if ([v isKindOfClass:NSDictionary.class]) { NSMutableDictionary *o = [NSMutableDictionary dictionary]; [v enumerateKeysAndObjectsUsingBlock:^(id k, id x, BOOL *st) { id y = CNStrip(x); if (y) o[k] = y; }]; return o; }
    if ([v isKindOfClass:NSArray.class]) { NSMutableArray *o = [NSMutableArray array]; for (id x in v) { id y = CNStrip(x); if (y) [o addObject:y]; } return o; }
    return [v isKindOfClass:NSNull.class] ? nil : v;
}

- (id)json:(NSString *)url headers:(NSDictionary *)h code:(NSInteger *)code {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    [r setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [r setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X)" forHTTPHeaderField:@"User-Agent"];
    for (NSString *k in h) [r setValue:h[k] forHTTPHeaderField:k];
    __block id out = nil; __block NSInteger cd = 0;
    dispatch_semaphore_t s = dispatch_semaphore_create(0);
    [[self.session dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *res, NSError *e) {
        cd = ((NSHTTPURLResponse *)res).statusCode;
        if (d) out = CNStrip([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]);
        dispatch_semaphore_signal(s);
    }] resume];
    dispatch_semaphore_wait(s, DISPATCH_TIME_FOREVER);
    if (code) *code = cd;
    return cd == 200 ? out : nil;
}

static NSString *enc(NSString *s) { return [s stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet] ?: @""; }

// بحث في آي إم دي بي (بدون مفتاح)
- (NSArray *)searchSync:(NSString *)q year:(id)year tv:(BOOL)tv err:(NSString **)err {
    NSString *qq = [[q lowercaseString] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (!qq.length) return @[];
    unichar c = [qq characterAtIndex:0];
    NSString *first = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') ? [NSString stringWithCharacters:&c length:1] : @"x";
    NSDictionary *d = [self json:[NSString stringWithFormat:@"https://v3.sg.media-imdb.com/suggestion/%@/%@.json", first, enc(qq)] headers:nil code:nil];
    if (!d) { if (err) *err = L(@"تعذّر الاتصال بموقع آي إم دي بي. تأكد من الإنترنت."); return nil; }
    NSArray *ok = @[@"movie", @"tvSeries", @"tvMiniSeries", @"tvMovie", @"tvSpecial", @"video", @"short"];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *x in d[@"d"]) {
        if (![x[@"id"] hasPrefix:@"tt"] || ![ok containsObject:x[@"qid"] ?: @""]) continue;
        BOOL isTv = [x[@"qid"] hasPrefix:@"tvSeries"] || [x[@"qid"] isEqualToString:@"tvMiniSeries"];
        NSMutableDictionary *m = [NSMutableDictionary dictionary];
        m[@"id"] = x[@"id"]; m[@"title"] = str(x[@"l"]) ?: @""; m[@"_tv"] = @(isTv);
        if (x[@"y"]) m[@"year"] = x[@"y"];
        if (str(x[@"i"][@"imageUrl"])) m[@"poster"] = x[@"i"][@"imageUrl"];
        if (str(x[@"s"])) m[@"stars"] = x[@"s"];
        // الأولوية: نفس النوع ونفس السنة
        int score = 0;
        if (isTv == tv) score += 2;
        if (year && x[@"y"] && abs([x[@"y"] intValue] - [year intValue]) <= 1) score += 3;
        m[@"_score"] = @(score);
        [out addObject:m];
    }
    [out sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [b[@"_score"] compare:a[@"_score"]]; }];
    return out;
}

- (void)search:(NSString *)q tv:(BOOL)tv completion:(void (^)(NSArray<NSDictionary *> *, NSString *))done {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *e = nil;
        NSArray *all = [self searchSync:q year:nil tv:tv err:&e] ?: @[];
        dispatch_async(dispatch_get_main_queue(), ^{ done(all, all.count ? nil : e); });
    });
}

// تفاصيل كاملة بنفس رقم آي إم دي بي: القصة، التقييم، الممثلين، الحلقات
- (NSDictionary *)detailsSync:(NSDictionary *)hit season:(NSNumber *)season episode:(NSNumber *)episode err:(NSString **)err {
    NSString *imdb = hit[@"id"];
    BOOL tv = [hit[@"_tv"] boolValue] || season != nil;
    NSDictionary *d = [self json:[NSString stringWithFormat:@"https://v3-cinemeta.strem.io/meta/%@/%@.json", tv ? @"series" : @"movie", imdb] headers:nil code:nil][@"meta"];
    if (!d && !tv) d = [self json:[NSString stringWithFormat:@"https://v3-cinemeta.strem.io/meta/series/%@.json", imdb] headers:nil code:nil][@"meta"];
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    m[@"imdb"] = imdb; m[@"type"] = tv ? @"tv" : @"movie";
    m[@"title"] = str(d[@"name"]) ?: hit[@"title"] ?: @"";
    NSString *yr = str(d[@"releaseInfo"]) ?: str(d[@"year"]);
    if (yr.length >= 4) m[@"year"] = @([[yr substringToIndex:4] intValue]); else if (hit[@"year"]) m[@"year"] = hit[@"year"];
    m[@"overview"] = str(d[@"description"]) ?: @"";
    m[@"poster"] = str(d[@"poster"]) ?: hit[@"poster"] ?: @"";
    if (str(d[@"background"])) m[@"backdrop"] = d[@"background"];
    m[@"vote"] = @([d[@"imdbRating"] doubleValue]);
    m[@"genres"] = [d[@"genres"] isKindOfClass:NSArray.class] ? d[@"genres"] : ([d[@"genre"] isKindOfClass:NSArray.class] ? d[@"genre"] : @[]);
    NSString *rt = str(d[@"runtime"]);
    if (rt.intValue > 0) m[@"runtime"] = @(rt.intValue);
    NSMutableArray *cast = [NSMutableArray array];
    if ([d[@"cast"] isKindOfClass:NSArray.class]) for (NSString *c in d[@"cast"]) if (str(c)) [cast addObject:@{@"name": c, @"role": @""}];
    if (!cast.count && hit[@"stars"]) for (NSString *c in [hit[@"stars"] componentsSeparatedByString:@", "]) [cast addObject:@{@"name": c, @"role": @""}];
    m[@"cast"] = cast;
    if ([d[@"director"] isKindOfClass:NSArray.class] && [d[@"director"] count]) m[@"director"] = [d[@"director"] componentsJoinedByString:@"، "];
    // نسخة 2: الشعار والإعلانات وتفاصيل أكثر
    m[@"v"] = @2;
    if (str(d[@"logo"])) m[@"logo"] = d[@"logo"];
    if ([d[@"writer"] isKindOfClass:NSArray.class] && [d[@"writer"] count]) m[@"writer"] = [d[@"writer"] componentsJoinedByString:@"، "];
    if (str(d[@"country"])) m[@"country"] = d[@"country"];
    if (str(d[@"awards"])) m[@"awards"] = d[@"awards"];
    if (str(d[@"released"]) && [d[@"released"] length] >= 10) m[@"released"] = [d[@"released"] substringToIndex:10];
    NSMutableArray *tr = [NSMutableArray array];
    for (NSDictionary *t in ([d[@"trailerStreams"] isKindOfClass:NSArray.class] ? d[@"trailerStreams"] : @[])) if ([t isKindOfClass:NSDictionary.class] && str(t[@"ytId"])) [tr addObject:t[@"ytId"]];
    if (!tr.count) for (NSDictionary *t in ([d[@"trailers"] isKindOfClass:NSArray.class] ? d[@"trailers"] : @[])) if ([t isKindOfClass:NSDictionary.class] && str(t[@"source"])) [tr addObject:t[@"source"]];
    if (tr.count) m[@"trailers"] = tr;
    if (tv && season && episode) {
        m[@"season"] = season; m[@"episode"] = episode;
        for (NSDictionary *v in d[@"videos"]) {
            if ([v[@"season"] intValue] == season.intValue && [(v[@"episode"] ?: v[@"number"]) intValue] == episode.intValue) {
                if (str(v[@"name"])) m[@"epTitle"] = v[@"name"];
                if (str(v[@"overview"])) m[@"epOverview"] = v[@"overview"];
                if (str(v[@"thumbnail"])) m[@"still"] = v[@"thumbnail"];
                break;
            }
        }
    }
    // اختياري: القصة والعنوان بالعربي إذا أُضيف مفتاح قاعدة بيانات الأفلام
    NSString *k = [CNStore.shared setting:@"tmdb"];
    if (k.length && CNIsArabic()) {
        BOOL bearer = k.length > 40;
        NSString *u = [NSString stringWithFormat:@"https://api.themoviedb.org/3/find/%@?external_source=imdb_id&language=ar-SA%@", imdb, bearer ? @"" : [@"&api_key=" stringByAppendingString:k]];
        NSDictionary *f = [self json:u headers:bearer ? @{@"Authorization": [@"Bearer " stringByAppendingString:k]} : nil code:nil];
        NSDictionary *x = [f[tv ? @"tv_results" : @"movie_results"] firstObject];
        if (str(x[@"overview"])) m[@"overview"] = x[@"overview"];
        if (str(x[tv ? @"name" : @"title"])) m[@"titleAr"] = x[tv ? @"name" : @"title"];
    }
    if (!d && !hit[@"title"]) { if (err) *err = L(@"تعذّر جلب المعلومات."); return nil; }
    return m;
}

- (void)identify:(CNItem *)item force:(BOOL)force completion:(void (^)(BOOL, NSString *))done {
    dispatch_async(self.queue, ^{
        NSString *err = nil; BOOL ok = NO;
        if (force || !item.meta) {
            NSDictionary *p = [CNMeta parseName:item.name];
            BOOL tv = p[@"season"] != nil;
            NSArray *res = [self searchSync:p[@"title"] year:p[@"year"] tv:tv err:&err];
            NSDictionary *best = res.firstObject;
            if (best) {
                NSDictionary *m = [self detailsSync:best season:tv ? p[@"season"] : nil episode:tv ? p[@"episode"] : nil err:&err];
                if (m) { [CNStore.shared setState:m key:@"meta" item:item]; ok = YES; }
            } else if (!err) err = L(@"لم أتعرف على هذا الفيلم. استخدم «تصحيح المعلومات» وابحث باسمه.");
            if (!ok && !err.length) err = L(@"تعذّر جلب المعلومات.");
            if (!ok) [CNStore.shared setState:NSDate.date key:@"metaTried" item:item];
        } else ok = YES;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (ok) [NSNotificationCenter.defaultCenter postNotificationName:CNLibraryChanged object:item];
            if (done) done(ok, err);
        });
    });
}

// تحديث معلومات قديمة (قبل نسخة 2) بنفس العمل بدون بحث جديد
- (void)refresh:(CNItem *)item {
    NSDictionary *old = item.meta;
    if (!old[@"imdb"] || [old[@"v"] intValue] >= 2 || [CNStore.shared folderOf:item]) return;
    NSDate *tried = [CNStore.shared stateFor:item][@"refreshTried"];
    if (tried && -tried.timeIntervalSinceNow < 21600) return;
    [CNStore.shared setState:NSDate.date key:@"refreshTried" item:item];
    dispatch_async(self.queue, ^{
        BOOL tv = [old[@"type"] isEqualToString:@"tv"] || old[@"season"];
        NSDictionary *m = [self detailsSync:@{@"id": old[@"imdb"], @"_tv": @(tv), @"title": old[@"title"] ?: @""} season:old[@"season"] episode:old[@"episode"] err:nil];
        if (!m) return;
        NSMutableDictionary *mm = [m mutableCopy];
        if (old[@"titleAr"] && !mm[@"titleAr"]) mm[@"titleAr"] = old[@"titleAr"];
        [CNStore.shared setState:mm key:@"meta" item:item];
        dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:CNLibraryChanged object:item]; });
    });
}

- (void)refreshAll {
    for (CNItem *i in CNStore.shared.items) [self refresh:i];
}

// صورة الممثل من آي إم دي بي (تُحفظ حتى لا تتكرر)
- (void)person:(NSString *)name completion:(void (^)(NSString *imageURL, NSString *imdbID))done {
    static NSMutableDictionary *mem; static dispatch_once_t o;
    NSString *file = [CNSupport() stringByAppendingPathComponent:@"people.plist"];
    dispatch_once(&o, ^{ mem = [NSMutableDictionary dictionaryWithContentsOfFile:file] ?: [NSMutableDictionary dictionary]; });
    if (!name.length) { done(nil, nil); return; }
    NSDictionary *hit; @synchronized (mem) { hit = mem[name]; }
    if (hit) { done([hit[@"img"] length] ? hit[@"img"] : nil, hit[@"id"]); return; }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSString *q = [[name lowercaseString] stringByReplacingOccurrencesOfString:@" " withString:@"_"];
        unichar c = q.length ? [q characterAtIndex:0] : 'x';
        NSString *first = (c >= 'a' && c <= 'z') ? [NSString stringWithCharacters:&c length:1] : @"x";
        NSDictionary *d = [self json:[NSString stringWithFormat:@"https://v3.sg.media-imdb.com/suggestion/%@/%@.json", first, enc(q)] headers:nil code:nil];
        NSString *img = @"", *pid = @"";
        for (NSDictionary *x in ([d[@"d"] isKindOfClass:NSArray.class] ? d[@"d"] : @[])) {
            if (![x isKindOfClass:NSDictionary.class] || ![str(x[@"id"]) hasPrefix:@"nm"]) continue;
            pid = x[@"id"];
            if ([x[@"i"] isKindOfClass:NSDictionary.class] && str(x[@"i"][@"imageUrl"])) img = x[@"i"][@"imageUrl"];
            break;
        }
        if (d) @synchronized (mem) { mem[name] = @{@"img": img, @"id": pid}; [mem writeToFile:file atomically:YES]; }
        dispatch_async(dispatch_get_main_queue(), ^{ done(img.length ? img : nil, pid.length ? pid : nil); });
    });
}

- (void)identifyAll {
    for (CNItem *i in CNStore.shared.items) {
        if ([CNStore.shared folderOf:i]) continue; // الفيديوهات الخاصة لا تُرسل أسماؤها للإنترنت
        NSDate *tried = [CNStore.shared stateFor:i][@"metaTried"];
        if ((i.meta && i.meta[@"imdb"]) || (tried && -tried.timeIntervalSinceNow < 3600)) continue;
        [self identify:i force:YES completion:nil];
    }
}

- (void)apply:(NSDictionary *)result toItem:(CNItem *)item completion:(void (^)(BOOL, NSString *))done {
    dispatch_async(self.queue, ^{
        NSString *err = nil;
        NSDictionary *p = [CNMeta parseName:item.name];
        BOOL tv = [result[@"_tv"] boolValue];
        NSDictionary *m = [self detailsSync:result season:tv ? p[@"season"] : nil episode:tv ? p[@"episode"] : nil err:&err];
        if (m) [CNStore.shared setState:m key:@"meta" item:item];
        dispatch_async(dispatch_get_main_queue(), ^{
            [NSNotificationCenter.defaultCenter postNotificationName:CNLibraryChanged object:item];
            done(m != nil, err);
        });
    });
}

#pragma mark - الصور

- (void)image:(NSString *)path size:(NSString *)size completion:(void (^)(UIImage *))done {
    if (!path.length) { done(nil); return; }
    NSString *k = [size stringByAppendingString:path];
    UIImage *c = [self.imgCache objectForKey:k];
    if (c) { done(c); return; }
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"img"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *file = [dir stringByAppendingPathComponent:CNMD5(k)];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        UIImage *img = [UIImage imageWithContentsOfFile:file];
        if (img) {
            [self.imgCache setObject:img forKey:k];
            dispatch_async(dispatch_get_main_queue(), ^{ done(img); });
            return;
        }
        NSString *full = path;
        if (![path hasPrefix:@"http"]) full = [NSString stringWithFormat:@"https://image.tmdb.org/t/p/%@%@", size, path];
        else if ([path containsString:@"media-amazon.com"] && [path containsString:@"._V1_"]) {
            NSRange r = [path rangeOfString:@"._V1_" options:NSBackwardsSearch];
            full = [[path substringToIndex:r.location] stringByAppendingString:[size isEqualToString:@"w185"] ? @"._V1_QL75_UX220_.jpg" : ([size isEqualToString:@"w342"] ? @"._V1_QL75_UX400_.jpg" : @"._V1_QL75_UX1280_.jpg")];
        }
        NSURL *u = [NSURL URLWithString:full];
        [[self.session dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
            UIImage *im = d ? [UIImage imageWithData:d] : nil;
            if (im) { [d writeToFile:file atomically:YES]; [self.imgCache setObject:im forKey:k]; }
            dispatch_async(dispatch_get_main_queue(), ^{ done(im); });
        }] resume];
    });
}

@end
