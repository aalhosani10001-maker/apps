#import "MN.h"
#import <CommonCrypto/CommonDigest.h>
#import <UserNotifications/UserNotifications.h>

#pragma mark - أدوات عامة

UIFont *MNFont(CGFloat size, UIFontWeight w) { return [UIFont systemFontOfSize:size weight:w]; }

id MNStripNulls(id j) {
    if ([j isKindOfClass:NSDictionary.class]) {
        NSMutableDictionary *m = [NSMutableDictionary dictionaryWithCapacity:[j count]];
        [(NSDictionary *)j enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *stop) { id c = MNStripNulls(v); if (c) m[k] = c; }];
        return m;
    }
    if ([j isKindOfClass:NSArray.class]) {
        NSMutableArray *a = [NSMutableArray arrayWithCapacity:[j count]];
        for (id v in (NSArray *)j) { id c = MNStripNulls(v); if (c) [a addObject:c]; }
        return a;
    }
    return [j isKindOfClass:NSNull.class] ? nil : j;
}

UIAlertController *MNAlert(NSString *title, NSString *msg) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"حسناً" style:UIAlertActionStyleCancel handler:nil]];
    return a;
}

static NSString *md5(NSString *s) {
    const char *c = s.UTF8String ?: ""; unsigned char r[CC_MD5_DIGEST_LENGTH];
    CC_MD5(c, (CC_LONG)strlen(c), r);
    NSMutableString *o = [NSMutableString string];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) [o appendFormat:@"%02x", r[i]];
    return o;
}

static NSCache *imgCache(void) { static NSCache *c; static dispatch_once_t o; dispatch_once(&o, ^{ c = [NSCache new]; c.totalCostLimit = 120 * 1024 * 1024; }); return c; }
static NSURLSession *imgSession(void) {
    static NSURLSession *s; static dispatch_once_t o;
    dispatch_once(&o, ^{ NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration; c.timeoutIntervalForRequest = 20; c.HTTPMaximumConnectionsPerHost = 8; s = [NSURLSession sessionWithConfiguration:c]; });
    return s;
}

// صور واضحة: تُحمّل بدقة كاملة وتُصغّر فقط لحجم الشاشة الفعلي
void MNImage(UIImageView *iv, NSString *url, CGFloat maxWidth) {
    iv.accessibilityIdentifier = url;
    if (!url.length) { iv.image = nil; return; }
    CGFloat px = maxWidth * UIScreen.mainScreen.scale;
    NSString *key = [NSString stringWithFormat:@"%@#%d", url, (int)px];
    UIImage *c = [imgCache() objectForKey:key];
    if (c) { iv.image = c; return; }
    iv.image = nil;
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"img"];
    NSString *file = [dir stringByAppendingPathComponent:md5(url)];
    void (^finish)(NSData *) = ^(NSData *d) {
        UIImage *im = d ? [UIImage imageWithData:d] : nil;
        if (!im) return;
        if (im.size.width * im.scale > px * 1.1) im = [im imageByPreparingThumbnailOfSize:CGSizeMake(px, px * im.size.height / im.size.width)] ?: im;
        else im = [im imageByPreparingForDisplay] ?: im;
        [imgCache() setObject:im forKey:key cost:(NSUInteger)(im.size.width * im.size.height * 4)];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![iv.accessibilityIdentifier isEqualToString:url]) return;
            iv.alpha = 0; iv.image = im;
            [UIView animateWithDuration:0.2 animations:^{ iv.alpha = 1; }];
        });
    };
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *d = [NSData dataWithContentsOfFile:file];
        if (d) { finish(d); return; }
        [[imgSession() dataTaskWithURL:[NSURL URLWithString:url] completionHandler:^(NSData *data, NSURLResponse *r, NSError *e) {
            if (!data.length || [(NSHTTPURLResponse *)r statusCode] >= 400) return;
            [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
            [data writeToFile:file atomically:YES];
            finish(data);
        }] resume];
    });
}

NSString *MNGenreName(NSString *code) {
    static NSDictionary *m;
    static dispatch_once_t o;
    dispatch_once(&o, ^{ m = @{
        @"act": @"أكشن", @"ani": @"رسوم متحركة", @"cmy": @"كوميدي", @"crm": @"جريمة", @"doc": @"وثائقي",
        @"drm": @"دراما", @"eur": @"إنتاج أوروبي", @"fml": @"عائلي وأطفال", @"fnt": @"فانتازيا", @"hrr": @"رعب",
        @"hst": @"تاريخي", @"msc": @"موسيقي", @"rly": @"برامج واقع", @"rma": @"رومانسي", @"scf": @"خيال علمي",
        @"spt": @"رياضة", @"trl": @"إثارة وغموض", @"war": @"حرب", @"wsn": @"غرب أمريكي" }; });
    return m[code] ?: code;
}
NSArray<NSString *> *MNGenreCodes(void) {
    return @[@"act", @"drm", @"cmy", @"trl", @"crm", @"scf", @"fnt", @"hrr", @"rma", @"ani", @"fml", @"doc", @"hst", @"war", @"spt", @"msc", @"rly", @"wsn", @"eur"];
}

NSArray<NSArray<NSString *> *> *MNCountries(void) {
    return @[@[@"US", @"أمريكا"], @[@"GB", @"بريطانيا"], @[@"KR", @"كوريا"], @[@"JP", @"اليابان"], @[@"TR", @"تركيا"],
             @[@"IN", @"الهند"], @[@"EG", @"مصر"], @[@"SA", @"السعودية"], @[@"AE", @"الإمارات"], @[@"KW", @"الكويت"],
             @[@"LB", @"لبنان"], @[@"SY", @"سوريا"], @[@"JO", @"الأردن"], @[@"MA", @"المغرب"], @[@"ES", @"إسبانيا"],
             @[@"FR", @"فرنسا"], @[@"DE", @"ألمانيا"], @[@"IT", @"إيطاليا"], @[@"MX", @"المكسيك"], @[@"CA", @"كندا"],
             @[@"AU", @"أستراليا"], @[@"CN", @"الصين"], @[@"TH", @"تايلاند"], @[@"BR", @"البرازيل"], @[@"SE", @"السويد"],
             @[@"DK", @"الدنمارك"], @[@"NO", @"النرويج"], @[@"BE", @"بلجيكا"], @[@"IE", @"أيرلندا"], @[@"PL", @"بولندا"],
             @[@"CO", @"كولومبيا"], @[@"AR", @"الأرجنتين"], @[@"PH", @"الفلبين"], @[@"ID", @"إندونيسيا"]];
}
NSString *MNFlag(NSString *code) {
    if (code.length != 2) return @"";
    NSString *u = code.uppercaseString;
    uint32_t a = 0x1F1E6 + ([u characterAtIndex:0] - 'A'), b = 0x1F1E6 + ([u characterAtIndex:1] - 'A');
    uint32_t chars[2] = {NSSwapHostIntToLittle(a), NSSwapHostIntToLittle(b)};
    return [[NSString alloc] initWithBytes:chars length:8 encoding:NSUTF32LittleEndianStringEncoding] ?: @"";
}

// الفئات العمرية: كل فئة تجمع رموز التصنيف المستخدمة في المنصات المختلفة
NSArray<NSArray *> *MNAgeBands(void) {
    return @[
        @[@"kids", @"أطفال", @[@"G", @"TV-Y", @"TV-Y7", @"TV-G", @"U", @"0", @"0+", @"6", @"7", @"7+", @"ALL", @"E"]],
        @[@"pg", @"عائلي +٩", @[@"PG", @"TV-PG", @"9", @"9+", @"10", @"10+", @"PG9"]],
        @[@"teen", @"+١٣", @[@"PG-13", @"TV-14", @"12", @"12+", @"12A", @"13", @"13+", @"14", @"PG13", @"PG-15", @"PG15"]],
        @[@"15", @"+١٥", @[@"15", @"15+", @"16", @"16+", @"MA15+"]],
        @[@"adult", @"+١٨", @[@"R", @"NC-17", @"TV-MA", @"18", @"18+", @"18TC", @"21", @"21+", @"R18+", @"R21"]],
    ];
}
NSString *MNAgeLabel(NSString *cert) {
    if (!cert.length) return nil;
    for (NSArray *b in MNAgeBands()) if ([b[2] containsObject:cert]) return [NSString stringWithFormat:@"%@ (%@)", b[1], cert];
    return cert;
}

NSString *MNCount(NSInteger n, NSString *unit) {
    NSDictionary *ar = @{
        @"movie":   @[@"فيلم واحد", @"فيلمان", @"أفلام", @"فيلماً", @"فيلم"],
        @"series":  @[@"مسلسل واحد", @"مسلسلان", @"مسلسلات", @"مسلسلاً", @"مسلسل"],
        @"title":   @[@"عمل واحد", @"عملان", @"أعمال", @"عملاً", @"عمل"],
        @"season":  @[@"موسم واحد", @"موسمان", @"مواسم", @"موسماً", @"موسم"],
        @"episode": @[@"حلقة واحدة", @"حلقتان", @"حلقات", @"حلقة", @"حلقة"],
        @"minute":  @[@"دقيقة واحدة", @"دقيقتان", @"دقائق", @"دقيقة", @"دقيقة"]};
    NSArray *f = ar[unit];
    if (!f) return @(n).stringValue;
    if (n == 1) return f[0];
    if (n == 2) return f[1];
    NSInteger r = n % 100;
    NSString *w = (r >= 3 && r <= 10) ? f[2] : (r >= 11 && r <= 99) ? f[3] : f[4];
    return [NSString stringWithFormat:@"%ld %@", (long)n, w];
}

NSString *MNPlatformName(NSString *name) {
    if (!name) return @"";
    NSString *l = name.lowercaseString;
    NSArray *m = @[@[@"netflix", @"نتفليكس"], @[@"osn", @"أو إس إن+"], @[@"amazon prime video", @"أمازون برايم"], @[@"prime video", @"أمازون برايم"],
                   @[@"apple tv+", @"آبل تي في+"], @[@"apple tv plus", @"آبل تي في+"], @[@"apple tv store", @"متجر آبل تي في"], @[@"apple tv", @"آبل تي في"],
                   @[@"shahid", @"شاهد"], @[@"disney", @"ديزني+"], @[@"starz", @"ستارز بلاي"], @[@"youtube", @"يوتيوب"], @[@"google play", @"قوقل بلاي"],
                   @[@"amazon video", @"متجر أمازون"], @[@"tod", @"تود"], @[@"crunchyroll", @"كرنشي رول"], @[@"mubi", @"موبي"], @[@"anghami", @"أنغامي"]];
    for (NSArray *x in m) if ([l hasPrefix:x[0]]) return x[1];
    return name;
}

NSInteger MNDaysUntil(NSString *date) {
    if (date.length < 10) return NSNotFound;
    static NSDateFormatter *f; static dispatch_once_t o;
    dispatch_once(&o, ^{ f = [NSDateFormatter new]; f.dateFormat = @"yyyy-MM-dd"; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; });
    NSDate *d = [f dateFromString:[date substringToIndex:10]];
    if (!d) return NSNotFound;
    NSCalendar *cal = NSCalendar.currentCalendar;
    return [cal components:NSCalendarUnitDay fromDate:[cal startOfDayForDate:NSDate.date] toDate:[cal startOfDayForDate:d] options:0].day;
}
NSString *MNCountdown(NSInteger days) {
    if (days == NSNotFound) return nil;
    if (days <= 0) return @"تعرض الآن";
    if (days == 1) return @"باقي يوم";
    if (days == 2) return @"باقي يومين";
    if (days <= 10) return [NSString stringWithFormat:@"باقي %ld أيام", (long)days];
    return [NSString stringWithFormat:@"باقي %ld يوماً", (long)days];
}
NSString *MNEpCode(NSDictionary *ep) {
    if (!ep) return @"";
    return [NSString stringWithFormat:@"الموسم %@ · الحلقة %@", ep[@"s"], ep[@"n"]];
}

// يفتح تطبيق المنصة مباشرة إذا كان مثبتاً، وإلا يفتح الصفحة في المتصفح
void MNOpenURL(NSString *url) {
    NSURL *u = [NSURL URLWithString:url];
    if (!u) return;
    [UIApplication.sharedApplication openURL:u options:@{UIApplicationOpenURLOptionUniversalLinksOnly: @YES} completionHandler:^(BOOL ok) {
        if (!ok) [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
    }];
}

// ترجمة تلقائية للعربي عندما لا يتوفر وصف عربي، مع حفظ الترجمة
void MNTranslate(NSString *text, void (^done)(NSString *ar)) { MNTranslateTo(text, @"ar", done); }
void MNTranslateTo(NSString *text, NSString *lang, void (^done)(NSString *ar)) {
    if (!text.length) { done(nil); return; }
    static NSMutableDictionary *cache; static NSString *file; static dispatch_once_t o;
    dispatch_once(&o, ^{
        file = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"tr.plist"];
        cache = [NSMutableDictionary dictionaryWithContentsOfFile:file] ?: [NSMutableDictionary dictionary];
    });
    NSString *k = md5([lang stringByAppendingString:text]);
    if (cache[k]) { done(cache[k]); return; }
    NSString *q = [text stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
    NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=%@&dt=t&q=%@", lang, q]];
    [[imgSession() dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSString *out = nil;
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if ([j isKindOfClass:NSArray.class] && [[j firstObject] isKindOfClass:NSArray.class]) {
            NSMutableString *m = [NSMutableString string];
            for (id part in [j firstObject]) if ([part isKindOfClass:NSArray.class] && [[part firstObject] isKindOfClass:NSString.class]) [m appendString:[part firstObject]];
            if (m.length) out = m;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (out) { cache[k] = out; [cache writeToFile:file atomically:YES]; }
            done(out);
        });
    }] resume];
}

#pragma mark - النماذج

@implementation MNOffer
@end

static NSString *S(id v) { if ([v isKindOfClass:NSString.class]) return [v length] ? v : nil; if ([v isKindOfClass:NSNumber.class]) return [v stringValue]; return nil; }
static NSString *IMG(id v) { NSString *s = S(v); if (!s) return nil; return [s hasPrefix:@"http"] ? s : [@"https://images.justwatch.com" stringByAppendingString:s]; }

@implementation MNTitle
- (BOOL)isShow { return [self.kind isEqualToString:@"SHOW"]; }

static NSInteger typeRank(NSString *t) {
    if ([t isEqualToString:@"FLATRATE"]) return 0;
    if ([t isEqualToString:@"FREE"] || [t isEqualToString:@"ADS"]) return 1;
    if ([t isEqualToString:@"RENT"]) return 2;
    return 3;
}
static NSInteger qualRank(NSString *q) { return [q isEqualToString:@"_4K"] ? 0 : [q isEqualToString:@"HD"] ? 1 : 2; }

// عرض واحد لكل منصة: أفضل جودة وأفضل نوع (اشتراك قبل الإيجار)
- (NSArray<MNOffer *> *)bestPerPackage:(BOOL)mine {
    NSArray *mineCodes = MNStore.shared.platforms;
    NSMutableDictionary<NSString *, MNOffer *> *best = [NSMutableDictionary dictionary];
    for (MNOffer *o in self.offers) {
        BOOL isMine = [mineCodes containsObject:o.pkg] && typeRank(o.type) <= 1;
        if (isMine != mine) continue;
        NSString *k = mine ? o.pkg : [o.pkg stringByAppendingString:o.type ?: @""];
        MNOffer *b = best[k];
        if (!b || typeRank(o.type) < typeRank(b.type) || (typeRank(o.type) == typeRank(b.type) && qualRank(o.quality) < qualRank(b.quality))) best[k] = o;
    }
    return [best.allValues sortedArrayUsingComparator:^NSComparisonResult(MNOffer *a, MNOffer *b) {
        NSInteger x = mine ? [mineCodes indexOfObject:a.pkg] : typeRank(a.type), y = mine ? [mineCodes indexOfObject:b.pkg] : typeRank(b.type);
        return x < y ? NSOrderedAscending : x > y ? NSOrderedDescending : [a.name compare:b.name];
    }];
}
- (NSArray<MNOffer *> *)myOffers { return [self bestPerPackage:YES]; }
- (NSArray<MNOffer *> *)otherOffers { return [self bestPerPackage:NO]; }

- (NSDictionary *)dict {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (NSString *k in @[@"jwid", @"kind", @"title", @"descEn", @"descAr", @"age", @"poster", @"backdrop", @"imdbId", @"path"]) if ([self valueForKey:k]) d[k] = [self valueForKey:k];
    d[@"year"] = @(self.year); d[@"runtime"] = @(self.runtime); d[@"seasons"] = @(self.seasons); d[@"imdb"] = @(self.imdb); d[@"votes"] = @(self.votes);
    if (self.genres) d[@"genres"] = self.genres;
    NSMutableArray *of = [NSMutableArray array];
    for (MNOffer *o in self.offers) {
        NSMutableDictionary *x = [NSMutableDictionary dictionary];
        for (NSString *k in @[@"pkg", @"name", @"icon", @"type", @"quality", @"url", @"availableTo"]) if ([o valueForKey:k]) x[k] = [o valueForKey:k];
        x[@"as"] = @(o.arabicSubs); x[@"aa"] = @(o.arabicAudio);
        [of addObject:x];
    }
    d[@"offers"] = of;
    return d;
}
+ (instancetype)fromDict:(NSDictionary *)d {
    MNTitle *t = [MNTitle new];
    for (NSString *k in @[@"jwid", @"kind", @"title", @"descEn", @"descAr", @"age", @"poster", @"backdrop", @"imdbId", @"path"]) if (S(d[k])) [t setValue:d[k] forKey:k];
    t.year = [d[@"year"] integerValue]; t.runtime = [d[@"runtime"] integerValue]; t.seasons = [d[@"seasons"] integerValue];
    t.imdb = [d[@"imdb"] doubleValue]; t.votes = [d[@"votes"] integerValue];
    t.genres = [d[@"genres"] isKindOfClass:NSArray.class] ? d[@"genres"] : @[];
    NSMutableArray *of = [NSMutableArray array];
    for (NSDictionary *x in d[@"offers"]) {
        if (![x isKindOfClass:NSDictionary.class]) continue;
        MNOffer *o = [MNOffer new];
        for (NSString *k in @[@"pkg", @"name", @"icon", @"type", @"quality", @"url", @"availableTo"]) if (S(x[k])) [o setValue:x[k] forKey:k];
        o.arabicSubs = [x[@"as"] boolValue]; o.arabicAudio = [x[@"aa"] boolValue];
        [of addObject:o];
    }
    t.offers = of;
    return t;
}

+ (instancetype)fromNode:(NSDictionary *)n {
    if (![n isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *c = [n[@"content"] isKindOfClass:NSDictionary.class] ? n[@"content"] : nil;
    if (!c || !S(n[@"id"])) return nil;
    MNTitle *t = [MNTitle new];
    t.jwid = S(n[@"id"]); t.kind = S(n[@"objectType"]) ?: @"MOVIE";
    t.title = S(c[@"title"]) ?: @"";
    t.year = [c[@"originalReleaseYear"] integerValue];
    t.runtime = [c[@"runtime"] integerValue];
    t.descEn = S(c[@"shortDescription"]);
    t.age = S(c[@"ageCertification"]);
    t.path = S(c[@"fullPath"]);
    t.poster = IMG(c[@"posterUrl"]);
    NSArray *bd = [c[@"backdrops"] isKindOfClass:NSArray.class] ? c[@"backdrops"] : @[];
    for (NSDictionary *b in bd) if ([b isKindOfClass:NSDictionary.class] && IMG(b[@"backdropUrl"])) { t.backdrop = IMG(b[@"backdropUrl"]); break; }
    NSMutableArray *g = [NSMutableArray array];
    for (NSDictionary *x in ([c[@"genres"] isKindOfClass:NSArray.class] ? c[@"genres"] : @[])) if ([x isKindOfClass:NSDictionary.class] && S(x[@"shortName"])) [g addObject:x[@"shortName"]];
    t.genres = g;
    NSDictionary *ext = [c[@"externalIds"] isKindOfClass:NSDictionary.class] ? c[@"externalIds"] : nil;
    t.imdbId = S(ext[@"imdbId"]);
    NSDictionary *sc = [c[@"scoring"] isKindOfClass:NSDictionary.class] ? c[@"scoring"] : nil;
    t.imdb = [sc[@"imdbScore"] isKindOfClass:NSNumber.class] ? [sc[@"imdbScore"] doubleValue] : 0;
    t.votes = [sc[@"imdbVotes"] isKindOfClass:NSNumber.class] ? [sc[@"imdbVotes"] integerValue] : 0;
    NSDictionary *ar = [n[@"ar"] isKindOfClass:NSDictionary.class] ? n[@"ar"] : nil;
    NSString *dAr = S(ar[@"shortDescription"]);
    // نعتمد الوصف العربي فقط إذا كان مكتوباً بالعربي فعلاً
    if (dAr && [dAr rangeOfCharacterFromSet:[NSCharacterSet characterSetWithRange:NSMakeRange(0x0600, 0x100)]].location != NSNotFound) t.descAr = dAr;
    t.seasons = [n[@"totalSeasonCount"] integerValue];
    NSMutableArray *of = [NSMutableArray array];
    for (NSDictionary *x in ([n[@"offers"] isKindOfClass:NSArray.class] ? n[@"offers"] : @[])) {
        if (![x isKindOfClass:NSDictionary.class] || ![x[@"package"] isKindOfClass:NSDictionary.class]) continue;
        MNOffer *o = [MNOffer new];
        NSDictionary *p = x[@"package"];
        o.pkg = S(p[@"shortName"]); o.name = S(p[@"clearName"]); o.icon = IMG(p[@"icon"]);
        o.type = S(x[@"monetizationType"]); o.quality = S(x[@"presentationType"]); o.url = S(x[@"standardWebURL"]); o.availableTo = S(x[@"availableTo"]);
        NSArray *subs = [x[@"subtitleLanguages"] isKindOfClass:NSArray.class] ? x[@"subtitleLanguages"] : @[];
        NSArray *aud = [x[@"audioLanguages"] isKindOfClass:NSArray.class] ? x[@"audioLanguages"] : @[];
        o.arabicSubs = [subs containsObject:@"ar"]; o.arabicAudio = [aud containsObject:@"ar"];
        if (o.pkg && o.url) [of addObject:o];
    }
    t.offers = of;
    return t;
}
@end

@implementation MNQuery
- (instancetype)init { if ((self = [super init])) { _sort = @"POPULAR"; _packages = @[]; _genres = @[]; _excludeGenres = @[]; _countries = @[]; _ages = @[]; } return self; }
- (id)copyWithZone:(NSZone *)z {
    MNQuery *q = [MNQuery new]; q.matchAll = _matchAll;
    q.type = _type; q.packages = _packages; q.genres = _genres; q.excludeGenres = _excludeGenres; q.countries = _countries; q.ages = _ages;
    q.yearMin = _yearMin; q.yearMax = _yearMax; q.imdbMin = _imdbMin; q.sort = _sort; q.search = _search; q.allPlatforms = _allPlatforms;
    return q;
}
- (NSInteger)activeCount {
    return (self.type ? 1 : 0) + self.packages.count + self.genres.count + self.excludeGenres.count + self.countries.count + self.ages.count + (self.yearMin || self.yearMax ? 1 : 0) + (self.imdbMin > 0 ? 1 : 0);
}
@end

#pragma mark - التخزين

@interface MNStore ()
@property (nonatomic, strong) NSMutableDictionary *state;
- (void)touch:(MNTitle *)show;
- (void)markNew:(NSString *)jwid text:(NSString *)txt;
- (NSMutableDictionary *)epsCache;
- (void)cachePackages:(NSArray *)pk;
- (void)remember:(MNTitle *)t;
@end

@implementation MNStore
+ (instancetype)shared { static MNStore *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [MNStore new]; }); return s; }
- (NSString *)file { return [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"mansati.json"]; }
- (instancetype)init {
    if ((self = [super init])) {
        NSData *d = [NSData dataWithContentsOfFile:self.file];
        id j = d ? [NSJSONSerialization JSONObjectWithData:d options:NSJSONReadingMutableContainers error:nil] : nil;
        _state = [j isKindOfClass:NSMutableDictionary.class] ? j : [NSMutableDictionary dictionary];
        for (NSString *k in @[@"list", @"watched", @"eps", @"track", @"isNew", @"activity", @"notified", @"epsCache", @"ratings", @"notes"]) if (![_state[k] isKindOfClass:NSMutableDictionary.class]) _state[k] = [NSMutableDictionary dictionary];
        if (!_state[@"country"]) _state[@"country"] = @"AE";
        if (!_state[@"notify"]) _state[@"notify"] = @YES;
    }
    return self;
}
- (void)save {
    NSData *d = [NSJSONSerialization dataWithJSONObject:self.state options:0 error:nil];
    [d writeToFile:self.file atomically:YES];
    [MNCloud.shared localChanged];
    if (self.state[@"bkFolder"]) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(backupNow) object:nil];
        [self performSelector:@selector(backupNow) withObject:nil afterDelay:4];
    }
}

#pragma mark النسخ الاحتياطي
static NSArray *backupKeys(void) { return @[@"list", @"watched", @"eps", @"activity", @"ratings", @"notes", @"track", @"platforms", @"country", @"rent", @"notify", @"vtype", @"vplat"]; }
- (NSData *)backupData {
    NSMutableDictionary *b = [NSMutableDictionary dictionary];
    b[@"app"] = @"mansati"; b[@"version"] = @1; b[@"date"] = @(NSDate.date.timeIntervalSince1970);
    for (NSString *k in backupKeys()) if (self.state[k]) b[k] = self.state[k];
    return [NSJSONSerialization dataWithJSONObject:b options:NSJSONWritingPrettyPrinted error:nil];
}
- (NSString *)restore:(NSData *)data merge:(BOOL)merge {
    id j = data ? [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:nil] : nil;
    if (![j isKindOfClass:NSDictionary.class] || ![j[@"app"] isEqualToString:@"mansati"]) return @"هذا الملف ليس نسخة احتياطية من «منصّاتي».";
    for (NSString *k in backupKeys()) {
        id v = j[k];
        if (!v) continue;
        if (merge && [v isKindOfClass:NSDictionary.class] && [self.state[k] isKindOfClass:NSDictionary.class]) {
            NSMutableDictionary *m = [self.state[k] mutableCopy];
            [m addEntriesFromDictionary:v];   // الأحدث من الملف يضاف لما هو موجود
            self.state[k] = m;
        } else self.state[k] = v;
    }
    [self.epsCache removeAllObjects];
    [self save];
    [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
    [NSNotificationCenter.defaultCenter postNotificationName:MNPlatformsChanged object:nil];
    [NSNotificationCenter.defaultCenter postNotificationName:MNViewChanged object:nil];
    return nil;
}
- (void)setBackupFolder:(NSURL *)url {
    if (!url) { [self.state removeObjectForKey:@"bkFolder"]; [self.state removeObjectForKey:@"bkName"]; [self save]; return; }
    BOOL ok = [url startAccessingSecurityScopedResource];
    NSData *bm = [url bookmarkDataWithOptions:0 includingResourceValuesForKeys:nil relativeToURL:nil error:nil];
    if (ok) [url stopAccessingSecurityScopedResource];
    if (!bm) return;
    self.state[@"bkFolder"] = [bm base64EncodedStringWithOptions:0];
    self.state[@"bkName"] = url.lastPathComponent ?: @"";
    [self save];
    [self backupNow];
}
- (NSString *)backupFolderName { return self.state[@"bkFolder"] ? self.state[@"bkName"] : nil; }
- (NSDate *)lastBackup { double t = [self.state[@"bkLast"] doubleValue]; return t ? [NSDate dateWithTimeIntervalSince1970:t] : nil; }
// يكتب نسخة في المجلد الذي اختاره المستخدم (مثلاً في آي كلاود درايف) فتبقى حتى لو حُذف التطبيق
- (BOOL)backupNow {
    NSString *b64 = self.state[@"bkFolder"];
    if (!b64) return NO;
    NSData *bm = [[NSData alloc] initWithBase64EncodedString:b64 options:0];
    BOOL stale = NO;
    NSURL *dir = bm ? [NSURL URLByResolvingBookmarkData:bm options:0 relativeToURL:nil bookmarkDataIsStale:&stale error:nil] : nil;
    if (!dir) return NO;
    BOOL ok = [dir startAccessingSecurityScopedResource];
    NSURL *f = [dir URLByAppendingPathComponent:@"منصاتي-نسخة-احتياطية.json"];
    __block BOOL wrote = NO;
    NSData *data = self.backupData;
    [[NSFileCoordinator new] coordinateWritingItemAtURL:f options:NSFileCoordinatorWritingForReplacing error:nil byAccessor:^(NSURL *u) { wrote = [data writeToURL:u atomically:YES]; }];
    if (ok) [dir stopAccessingSecurityScopedResource];
    if (wrote) {
        self.state[@"bkLast"] = @(NSDate.date.timeIntervalSince1970);
        NSData *d = [NSJSONSerialization dataWithJSONObject:self.state options:0 error:nil];
        [d writeToFile:self.file atomically:YES];
    }
    return wrote;
}

#pragma mark تقييمي وملاحظاتي
- (NSInteger)myRating:(NSString *)jwid { return [self.state[@"ratings"][jwid] integerValue]; }
- (void)setMyRating:(NSInteger)r title:(MNTitle *)t {
    if (r > 0) self.state[@"ratings"][t.jwid] = @(r); else [self.state[@"ratings"] removeObjectForKey:t.jwid];
    // نحفظ بيانات العمل لنستخدم تصنيفاته في الاقتراحات
    if (r > 0) { if (![self.state[@"rated"] isKindOfClass:NSMutableDictionary.class]) self.state[@"rated"] = [NSMutableDictionary dictionary]; self.state[@"rated"][t.jwid] = t.dict; }
    [self save];
}
- (NSString *)myNote:(NSString *)jwid { return self.state[@"notes"][jwid]; }
- (void)setMyNote:(NSString *)n jwid:(NSString *)jwid { if (n.length) self.state[@"notes"][jwid] = n; else [self.state[@"notes"] removeObjectForKey:jwid]; [self save]; }

#pragma mark يغادر المنصة قريباً
- (NSDictionary *)leaving:(MNTitle *)t {
    NSDictionary *best = nil;
    for (MNOffer *o in t.myOffers) {
        NSInteger d = MNDaysUntil(o.availableTo);
        if (d == NSNotFound || d < 0 || d > 30) continue;
        if (!best || d < [best[@"days"] integerValue]) best = @{@"days": @(d), @"name": MNPlatformName(o.name), @"date": o.availableTo};
    }
    return best;
}

#pragma mark إحصائياتي
- (NSDictionary *)stats {
    NSCalendar *cal = NSCalendar.currentCalendar;
    NSDate *monthStart = [cal dateFromComponents:[cal components:NSCalendarUnitYear | NSCalendarUnitMonth fromDate:NSDate.date]];
    double ms = monthStart.timeIntervalSince1970;
    double minutes = 0, monthMinutes = 0; NSInteger eps = 0, monthEps = 0, movies = 0, monthMovies = 0;
    NSMutableDictionary *genres = [NSMutableDictionary dictionary], *plats = [NSMutableDictionary dictionary];
    NSMutableDictionary *showOf = [NSMutableDictionary dictionary];   // حلقة ← مسلسل
    for (NSString *jw in self.epsCache) for (NSDictionary *e in self.epsCache[jw][@"eps"]) showOf[e[@"id"]] = @[jw, e[@"rt"] ?: @0];
    NSMutableDictionary *showMinutes = [NSMutableDictionary dictionary];
    for (NSString *eid in self.state[@"eps"]) {
        double ts = [self.state[@"eps"][eid] doubleValue];
        NSArray *info = showOf[eid];
        double rt = [info[1] doubleValue] ?: 45;
        eps++; minutes += rt;
        if (ts > 1000 && ts >= ms) { monthEps++; monthMinutes += rt; }
        if (info) showMinutes[info[0]] = @([showMinutes[info[0]] doubleValue] + rt);
    }
    NSMutableArray *titles = [NSMutableArray array];
    for (NSString *k in self.state[@"watched"]) {
        MNTitle *t = [MNTitle fromDict:self.state[@"watched"][k]];
        [titles addObject:@[t, @(t.isShow ? 0 : (t.runtime ?: 110))]];
        if (!t.isShow) { movies++; minutes += t.runtime ?: 110; if ([self.state[@"watched"][k][@"added"] doubleValue] >= ms) { monthMovies++; monthMinutes += t.runtime ?: 110; } }
    }
    for (NSString *k in showMinutes) { NSDictionary *d = self.state[@"list"][k] ?: self.state[@"watched"][k]; if (d) [titles addObject:@[[MNTitle fromDict:d], showMinutes[k]]]; }
    NSMutableSet *seenTitle = [NSMutableSet set];
    for (NSArray *p in titles) {
        MNTitle *t = p[0]; double w = MAX(1, [p[1] doubleValue]);
        if ([seenTitle containsObject:t.jwid] && !t.isShow) continue;
        [seenTitle addObject:t.jwid];
        for (NSString *g in t.genres) genres[g] = @([genres[g] doubleValue] + w);
        MNOffer *o = t.myOffers.firstObject;
        if (o) { NSString *n = MNPlatformName(o.name); plats[n] = @([plats[n] doubleValue] + w); }
    }
    NSArray *(^top)(NSDictionary *) = ^NSArray *(NSDictionary *m) { return [[m keysSortedByValueUsingSelector:@selector(compare:)] reverseObjectEnumerator].allObjects; };
    return @{@"minutes": @(minutes), @"monthMinutes": @(monthMinutes), @"eps": @(eps), @"monthEps": @(monthEps), @"movies": @(movies), @"monthMovies": @(monthMovies),
             @"genres": top(genres), @"platforms": top(plats), @"genreW": genres, @"platW": plats,
             @"shows": @([self.state[@"list"] count] + [self.state[@"watched"] count])};
}
- (NSString *)country { return self.state[@"country"]; }
- (void)setCountry:(NSString *)c { self.state[@"country"] = c; [self.state removeObjectForKey:@"platforms"]; [self save]; }
- (NSArray<NSString *> *)platforms { NSArray *p = self.state[@"platforms"]; return [p isKindOfClass:NSArray.class] ? p : @[]; }
- (void)setPlatforms:(NSArray<NSString *> *)p { self.state[@"platforms"] = p ?: @[]; [self save]; [NSNotificationCenter.defaultCenter postNotificationName:MNPlatformsChanged object:nil]; }
- (BOOL)includeRent { return [self.state[@"rent"] boolValue]; }
- (void)setIncludeRent:(BOOL)v { self.state[@"rent"] = @(v); [self save]; }
- (BOOL)notify { return [self.state[@"notify"] boolValue]; }
- (void)setNotify:(BOOL)v { self.state[@"notify"] = @(v); [self save]; }
- (NSInteger)viewType { return [self.state[@"vtype"] integerValue]; }
- (NSArray<NSString *> *)viewPlatforms {
    NSArray *a = [self.state[@"vplat"] isKindOfClass:NSArray.class] ? self.state[@"vplat"] : @[];
    // فقط المنصات التي ما زالت ضمن اشتراكاتي
    return [a filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF IN %@", self.platforms]];
}
- (void)setViewType:(NSInteger)type platforms:(NSArray<NSString *> *)platforms {
    self.state[@"vtype"] = @(type);
    // اختيار كل المنصات واحدة واحدة = الكل
    NSArray *p = platforms ?: @[];
    if (p.count && p.count == self.platforms.count && [[NSSet setWithArray:p] isEqualToSet:[NSSet setWithArray:self.platforms]]) p = @[];
    self.state[@"vplat"] = p;
    [self save];
    [NSNotificationCenter.defaultCenter postNotificationName:MNViewChanged object:nil];
}
- (NSArray<NSString *> *)effectivePlatforms {
    NSArray *v = self.viewPlatforms;
    if (!v.count) return self.platforms;
    // بترتيب منصاتي
    return [self.platforms filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF IN %@", v]];
}
- (NSDictionary *)packageInfo:(NSString *)code {
    for (NSDictionary *p in MNAPI.shared.allPackages) if ([p[@"shortName"] isEqualToString:code]) return p;
    NSDictionary *c = self.state[@"pkgCache"][code];
    return c;
}

- (BOOL)inList:(NSString *)jwid { return self.state[@"list"][jwid] != nil; }
- (void)toggleList:(MNTitle *)t {
    if ([self inList:t.jwid]) { [self.state[@"list"] removeObjectForKey:t.jwid]; [self.state[@"track"] removeObjectForKey:t.jwid]; }
    else {
        NSMutableDictionary *d = [t.dict mutableCopy]; d[@"added"] = @(NSDate.date.timeIntervalSince1970);
        self.state[@"list"][t.jwid] = d;
        [self remember:t];
    }
    [self save];
    [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
}
// نحفظ آخر حالة معروفة حتى نكتشف الجديد لاحقاً
- (void)remember:(MNTitle *)t {
    NSMutableDictionary *tr = [NSMutableDictionary dictionary];
    tr[@"seasons"] = @(t.seasons);
    NSMutableArray *mine = [NSMutableArray array];
    for (MNOffer *o in t.myOffers) [mine addObject:o.pkg];
    tr[@"avail"] = mine;
    self.state[@"track"][t.jwid] = tr;
}
- (BOOL)watched:(NSString *)jwid { return self.state[@"watched"][jwid] != nil; }
- (void)setWatched:(BOOL)w title:(MNTitle *)t {
    if (w && t.isShow) {
        double now = NSDate.date.timeIntervalSince1970;
        for (NSDictionary *e in [self episodesOf:t.jwid]) { NSInteger d = MNDaysUntil(e[@"date"]); if ((d == NSNotFound || d <= 0) && !self.state[@"eps"][e[@"id"]]) self.state[@"eps"][e[@"id"]] = @(now); }
    }
    if (w) { NSMutableDictionary *d = [t.dict mutableCopy]; d[@"added"] = @(NSDate.date.timeIntervalSince1970); self.state[@"watched"][t.jwid] = d; }
    else [self.state[@"watched"] removeObjectForKey:t.jwid];
    [self save];
    // إذا حلقاته ما انجابت بعد: نجيبها الحين وتتعلّم كلها مشاهدة أول ما توصل
    if (w && t.isShow && ![self episodesOf:t.jwid].count) [MNAPI.shared showEpisodes:t.jwid done:^(NSArray *eps, NSString *err) { if (eps) [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil]; }];
    [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
}
- (NSArray<MNTitle *> *)list:(BOOL)watched {
    NSDictionary *src = self.state[watched ? @"watched" : @"list"];
    NSArray *keys = [src keysSortedByValueUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [b[@"added"] compare:a[@"added"]]; }];
    NSMutableArray *o = [NSMutableArray array];
    for (NSString *k in keys) { MNTitle *t = [MNTitle fromDict:src[k]]; if (!t) continue; if (![t.jwid isEqualToString:k]) continue; [o addObject:t]; }
    // الأعمال التي فيها جديد تظهر أولاً
    if (!watched) [o sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(MNTitle *a, MNTitle *b) { return [@([self hasNew:b.jwid]) compare:@([self hasNew:a.jwid])]; }];
    return o;
}
- (BOOL)episodeSeen:(NSString *)epId { return [self.state[@"eps"][epId] boolValue]; }
- (void)setEpisode:(NSString *)epId seen:(BOOL)s { if (s) self.state[@"eps"][epId] = @(NSDate.date.timeIntervalSince1970); else [self.state[@"eps"] removeObjectForKey:epId]; [self save]; }

- (NSMutableDictionary *)epsCache { if (![self.state[@"epsCache"] isKindOfClass:NSMutableDictionary.class]) self.state[@"epsCache"] = [NSMutableDictionary dictionary]; return self.state[@"epsCache"]; }
- (NSArray<NSDictionary *> *)episodesOf:(NSString *)jwid { NSArray *a = self.epsCache[jwid][@"eps"]; return [a isKindOfClass:NSArray.class] ? a : @[]; }
- (double)episodesAge:(NSString *)jwid { double t = [self.epsCache[jwid][@"t"] doubleValue]; return t ? NSDate.date.timeIntervalSince1970 - t : 1e12; }
// مسلسل في «شاهدته»: كل حلقة نزلت قبل ما أعلّمه تُحسب مشاهدة (حتى لو انجابت الحلقات بعدين)
- (void)applyWatched:(NSString *)jwid {
    NSDictionary *w = self.state[@"watched"][jwid];
    if (!w) return;
    double added = [w[@"added"] doubleValue] ?: NSDate.date.timeIntervalSince1970;
    NSInteger ago = (NSInteger)floor((NSDate.date.timeIntervalSince1970 - added) / 86400.0);
    for (NSDictionary *e in [self episodesOf:jwid]) {
        if (self.state[@"eps"][e[@"id"]]) continue;
        NSInteger d = MNDaysUntil(e[@"date"]);
        if (d == NSNotFound || d <= -ago) self.state[@"eps"][e[@"id"]] = @(added);
    }
}
- (void)setEpisodes:(NSArray<NSDictionary *> *)eps of:(NSString *)jwid {
    if (!eps.count) return;
    self.epsCache[jwid] = [@{@"t": @(NSDate.date.timeIntervalSince1970), @"eps": eps} mutableCopy];
    [self applyWatched:jwid];
    [self save];
}
- (double)activity:(NSString *)jwid { return [self.state[@"activity"][jwid] doubleValue]; }
- (void)touch:(MNTitle *)show {
    if (![self.state[@"activity"] isKindOfClass:NSMutableDictionary.class]) self.state[@"activity"] = [NSMutableDictionary dictionary];
    self.state[@"activity"][show.jwid] = @(NSDate.date.timeIntervalSince1970);
    // من يبدأ مسلسلاً يضاف لمفضلته تلقائياً
    if (![self inList:show.jwid]) { NSMutableDictionary *d = [show.dict mutableCopy]; d[@"added"] = @(NSDate.date.timeIntervalSince1970); self.state[@"list"][show.jwid] = d; [self remember:show]; }
}
- (void)setEpisode:(NSString *)epId seen:(BOOL)s show:(MNTitle *)show {
    if (s) self.state[@"eps"][epId] = @(NSDate.date.timeIntervalSince1970); else [self.state[@"eps"] removeObjectForKey:epId];
    if (s && show) [self touch:show];
    [self clearNew:show.jwid];
    [self save];
    [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
}
- (void)markThrough:(NSString *)epId show:(MNTitle *)show {
    NSArray *eps = [self episodesOf:show.jwid];
    double now = NSDate.date.timeIntervalSince1970;
    for (NSDictionary *e in eps) { if (!self.state[@"eps"][e[@"id"]]) self.state[@"eps"][e[@"id"]] = @(now); if ([e[@"id"] isEqualToString:epId]) break; }
    [self touch:show];
    [self clearNew:show.jwid];
    [self save];
    [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
}
- (NSInteger)lastSeenIndex:(NSArray *)eps {
    NSInteger last = -1;
    for (NSInteger i = 0; i < (NSInteger)eps.count; i++) if ([self episodeSeen:eps[i][@"id"]]) last = i;
    return last;
}
- (BOOL)started:(NSString *)jwid { return [self lastSeenIndex:[self episodesOf:jwid]] >= 0; }
- (NSDictionary *)nextEpisode:(NSString *)jwid {
    NSArray *eps = [self episodesOf:jwid];
    NSInteger i = [self lastSeenIndex:eps] + 1;
    return i < (NSInteger)eps.count ? eps[i] : nil;
}
- (NSDictionary *)upcomingEpisode:(NSString *)jwid {
    for (NSDictionary *e in [self episodesOf:jwid]) { NSInteger d = MNDaysUntil(e[@"date"]); if (d != NSNotFound && d >= 0 && ![self episodeSeen:e[@"id"]]) return e; }
    return nil;
}
- (NSMutableDictionary *)track { return self.state[@"track"]; }
- (BOOL)hasNew:(NSString *)jwid { return self.state[@"isNew"][jwid] != nil; }
- (void)clearNew:(NSString *)jwid { if ([self hasNew:jwid]) { [self.state[@"isNew"] removeObjectForKey:jwid]; [self save]; [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil]; } }
- (void)markNew:(NSString *)jwid text:(NSString *)txt { self.state[@"isNew"][jwid] = txt; }
- (void)cachePackages:(NSArray *)pk {
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    for (NSDictionary *p in pk) if (p[@"shortName"]) m[p[@"shortName"]] = p;
    self.state[@"pkgCache"] = m; [self save];
}
@end

#pragma mark - مصدر البيانات

static NSString *const kTitleFragment =
@"fragment T on MovieOrShowOrSeasonOrEpisode {\n"
" id objectType\n"
" content(country: $country, language: $lang) {\n"
"  title originalReleaseYear runtime shortDescription\n"
"  ... on MovieOrShowOrSeasonContent { fullPath posterUrl(profile: S718, format: JPG) backdrops(profile: S1920, format: JPG) { backdropUrl } genres { shortName } externalIds { imdbId } scoring { imdbScore imdbVotes } }\n"
"  ... on MovieOrShowContent { ageCertification }\n"
" }\n"
" ar: content(country: $country, language: $langAr) { shortDescription }\n"
" ... on Show { totalSeasonCount }\n"
" offers(country: $country, platform: WEB, filter: {bestOnly: false}) { monetizationType presentationType standardWebURL availableTo subtitleLanguages audioLanguages package { shortName clearName technicalName icon(profile: S100, format: PNG) } }\n"
"}\n";

@interface MNAPI ()
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic) BOOL refreshing, repairing;
@property (nonatomic, strong, readwrite) NSArray<NSDictionary *> *allPackages;
@property (nonatomic, strong) NSMutableSet *unsupported;   // حقول بحث رفضها المصدر
@end

@implementation MNAPI
+ (instancetype)shared { static MNAPI *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [MNAPI new]; }); return s; }
- (instancetype)init {
    if ((self = [super init])) {
        NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration;
        c.timeoutIntervalForRequest = 12;
        c.URLCache = [[NSURLCache alloc] initWithMemoryCapacity:8 << 20 diskCapacity:60 << 20 directoryURL:nil];
        _session = [NSURLSession sessionWithConfiguration:c];
        _unsupported = [NSMutableSet setWithArray:[NSUserDefaults.standardUserDefaults arrayForKey:@"mn_unsupported"] ?: @[]];
    }
    return self;
}

// طابور الطلبات (بدون حجز أي خيط): ٣ طلبات بالتوازي، مسافة بسيطة بينها، طلبات الشاشة قبل تحديثات الخلفية،
// وانتظار تلقائي إذا قال المصدر «طلبات كثيرة»
static dispatch_queue_t gqlQ(void) { static dispatch_queue_t q; static dispatch_once_t o; dispatch_once(&o, ^{ q = dispatch_queue_create("mn.gql", DISPATCH_QUEUE_SERIAL); }); return q; }
static NSMutableArray *gqlHi, *gqlLo;
static int gqlActive = 0;
static BOOL gqlTimer = NO;
static double gqlCooldown = 0, gqlLast = 0;
static int gqlBusyHits = 0, gqlNetFails = 0;
static NSString *gqlLastErr = nil;
static NSCache *gqlCache(void) { static NSCache *c; static dispatch_once_t o; dispatch_once(&o, ^{ c = [NSCache new]; c.countLimit = 300; }); return c; }
static NSMutableArray *gqlSent;   // أوقات آخر الطلبات المرسلة (ميزانية الدقيقة)

// حفظ الردود على الجهاز: تفتح الشاشات فوراً، ولو المصدر رفض أو النت ضعيف نعرض آخر نسخة محفوظة
static NSString *gqlDir(void) {
    static NSString *d; static dispatch_once_t o;
    dispatch_once(&o, ^{
        d = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"mngql"];
        NSFileManager *fm = NSFileManager.defaultManager;
        [fm createDirectoryAtPath:d withIntermediateDirectories:YES attributes:nil error:nil];
        for (NSString *f in [fm contentsOfDirectoryAtPath:d error:nil]) {
            NSString *pth = [d stringByAppendingPathComponent:f];
            NSDate *m = [fm attributesOfItemAtPath:pth error:nil].fileModificationDate;
            if (m && -m.timeIntervalSinceNow > 14 * 86400) [fm removeItemAtPath:pth error:nil];
        }
    });
    return d;
}
static NSData *gqlBody(NSString *q, NSDictionary *vars) { return [NSJSONSerialization dataWithJSONObject:@{@"query": q, @"variables": vars ?: @{}} options:NSJSONWritingSortedKeys error:nil]; }
static NSString *gqlKey(NSData *body) {
    // مفتاح فريد للطلب (بصمة كاملة لمحتواه) — المفتاح القديم كان يخلط بين مسلسلات مختلفة
    uint8_t dg[CC_SHA256_DIGEST_LENGTH]; CC_SHA256(body.bytes, (CC_LONG)body.length, dg);
    NSMutableString *key = [NSMutableString string]; for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [key appendFormat:@"%02x", dg[i]];
    return key;
}
static NSArray *gqlLookup(NSString *key) {   // @[وقت, بيانات] من الذاكرة ثم من الجهاز
    NSArray *hit = [gqlCache() objectForKey:key];
    if (hit) return hit;
    NSData *raw = [NSData dataWithContentsOfFile:[gqlDir() stringByAppendingPathComponent:key]];
    NSDictionary *j = raw ? [NSJSONSerialization JSONObjectWithData:raw options:0 error:nil] : nil;
    if (![j isKindOfClass:NSDictionary.class] || ![j[@"d"] isKindOfClass:NSDictionary.class]) return nil;
    hit = @[@([j[@"t"] doubleValue]), j[@"d"]];
    [gqlCache() setObject:hit forKey:key];
    return hit;
}
static void gqlStore(NSString *key, NSDictionary *data) {
    double t = NSDate.date.timeIntervalSince1970;
    [gqlCache() setObject:@[@(t), data] forKey:key];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSData *raw = [NSJSONSerialization dataWithJSONObject:@{@"t": @(t), @"d": data} options:0 error:nil];
        [raw writeToFile:[gqlDir() stringByAppendingPathComponent:key] atomically:YES];
    });
}

- (void)gql:(NSString *)q vars:(NSDictionary *)vars done:(void (^)(NSDictionary *data, NSString *err))done { [self gql:q vars:vars low:NO done:done]; }
- (void)gql:(NSString *)q vars:(NSDictionary *)vars low:(BOOL)low done:(void (^)(NSDictionary *data, NSString *err))done { [self gql:q vars:vars low:low maxAge:600 done:done]; }
- (NSDictionary *)peekGQL:(NSString *)q vars:(NSDictionary *)vars age:(double *)age {
    NSArray *hit = gqlLookup(gqlKey(gqlBody(q, vars)));
    if (age) *age = hit ? NSDate.date.timeIntervalSince1970 - [hit[0] doubleValue] : 1e12;
    return hit[1];
}
- (void)gql:(NSString *)q vars:(NSDictionary *)vars low:(BOOL)low maxAge:(double)maxAge done:(void (^)(NSDictionary *data, NSString *err))done {
    NSData *body = gqlBody(q, vars);
    NSString *key = gqlKey(body);
    NSArray *hit = gqlLookup(key);
    if (hit && NSDate.date.timeIntervalSince1970 - [hit[0] doubleValue] < maxAge) { done(hit[1], nil); return; }
    void (^orig)(NSDictionary *, NSString *) = [done copy];
    void (^fin)(NSDictionary *, NSString *) = ^(NSDictionary *data, NSString *err) {
        // المصدر رفض أو النت ضعيف: الشاشة تعرض آخر نسخة محفوظة بدل رسالة خطأ
        if (!data && hit && !low && ![err hasPrefix:@"GQL:"]) { orig(hit[1], nil); return; }
        orig(data, err);
    };
    NSMutableDictionary *item = [@{@"body": body, @"key": key, @"attempt": @0, @"low": @(low), @"done": [fin copy]} mutableCopy];
    if (self.queueTag) item[@"tag"] = self.queueTag;
    dispatch_async(gqlQ(), ^{
        if (!gqlHi) { gqlHi = [NSMutableArray array]; gqlLo = [NSMutableArray array]; gqlSent = [NSMutableArray array]; }
        [(low ? gqlLo : gqlHi) addObject:item];
        [self gqlPump];
    });
}
// إلغاء الطلبات اللي ما بدأت لشاشة تغيّرت (مثلاً لما تبدّل بين الكل والأفلام والمسلسلات)
- (void)cancelTag:(NSString *)tag {
    dispatch_async(gqlQ(), ^{
        NSPredicate *keep = [NSPredicate predicateWithBlock:^BOOL(NSDictionary *it, id b) { return ![it[@"tag"] isEqualToString:tag]; }];
        [gqlHi filterUsingPredicate:keep]; [gqlLo filterUsingPredicate:keep];
    });
}
- (void)gqlPump {   // يعمل دائماً على طابور الطلبات
    while (gqlActive < 3 && (gqlHi.count || gqlLo.count)) {
        double now = NSDate.date.timeIntervalSince1970, at = MAX(gqlCooldown, gqlLast + 0.15);
        // المصدر رفض أكثر من مرة: نوقف كل شيء ونظهر زر إعادة المحاولة بدل دوائر تحميل بلا نهاية
        if (gqlBusyHits >= 3 && gqlCooldown > now) {
            NSArray *drop = [gqlHi arrayByAddingObjectsFromArray:gqlLo]; [gqlHi removeAllObjects]; [gqlLo removeAllObjects];
            for (NSDictionary *it in drop) { void (^d)(NSDictionary *, NSString *) = it[@"done"]; dispatch_async(dispatch_get_main_queue(), ^{ d(nil, @"مصدر البيانات موقف الطلبات من جهازك مؤقتاً لأنها كانت كثيرة. انتظر دقيقتين ثم اضغط «إعادة المحاولة»."); }); }
            return;
        }

        // ميزانية ثابتة: ٣٠ طلب بالدقيقة للشاشات و١٥ لتحديثات الخلفية — ما نوصل أبداً لحد الحجب
        while (gqlSent.count && now - [gqlSent[0] doubleValue] > 60) [gqlSent removeObjectAtIndex:0];
        NSUInteger cap = gqlHi.count ? 30 : 15;
        if (gqlSent.count >= cap) at = MAX(at, [gqlSent[gqlSent.count - cap] doubleValue] + 60.05);
        if (at > now) {
            if (!gqlTimer) { gqlTimer = YES; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((at - now) * NSEC_PER_SEC)), gqlQ(), ^{ gqlTimer = NO; [self gqlPump]; }); }
            return;
        }
        // المصدر حاجبنا: لا نرسل تحديثات الخلفية حتى لا يطول الحجب
        if (!gqlHi.count && gqlCooldown > now - 1 && gqlLo.count) {
            NSArray *drop = [gqlLo copy]; [gqlLo removeAllObjects];
            for (NSDictionary *it in drop) { void (^d)(NSDictionary *, NSString *) = it[@"done"]; dispatch_async(dispatch_get_main_queue(), ^{ d(nil, @"مؤجل"); }); }
            return;
        }
        NSMutableArray *src = gqlHi.count ? gqlHi : gqlLo;
        NSMutableDictionary *item = src.firstObject; [src removeObjectAtIndex:0];
        gqlActive++; gqlLast = now; [gqlSent addObject:@(now)];
        [self gqlSend:item];
    }
}
- (void)gqlSend:(NSMutableDictionary *)item {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://apis.justwatch.com/graphql"]];
    r.HTTPMethod = @"POST";
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [r setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1" forHTTPHeaderField:@"User-Agent"];
    [r setValue:@"https://www.justwatch.com" forHTTPHeaderField:@"Origin"];
    [r setValue:@"https://www.justwatch.com/" forHTTPHeaderField:@"Referer"];
    r.HTTPBody = item[@"body"];
    [[self.session dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *res, NSError *e) {
        NSInteger code = [(NSHTTPURLResponse *)res statusCode];
        int attempt = [item[@"attempt"] intValue];
        BOOL busy = !e && (code == 429 || code == 503 || code == 502);
        BOOL netRetry = e && (e.code == NSURLErrorNetworkConnectionLost || e.code == NSURLErrorSecureConnectionFailed);
        BOOL low = [item[@"low"] boolValue];
        if ((busy && !low && attempt < 2) || (netRetry && attempt < 2)) {
            double wait = busy ? [[(NSHTTPURLResponse *)res valueForHTTPHeaderField:@"Retry-After"] doubleValue] : 1.5;
            if (busy && (wait <= 0 || wait > 8)) wait = 2 + 3 * attempt + arc4random_uniform(600) / 1000.0;
            dispatch_async(gqlQ(), ^{
                gqlActive--;
                item[@"attempt"] = @(attempt + 1);
                if (busy) gqlBusyHits++;
                if (busy) gqlCooldown = MAX(gqlCooldown, NSDate.date.timeIntervalSince1970 + wait);
                [gqlHi insertObject:item atIndex:0];
                [self gqlPump];
            });
            return;
        }
        NSDictionary *j = d ? MNStripNulls([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
        NSString *err = nil;
        if (e) err = [NSString stringWithFormat:@"%@ (رمز %ld)", e.code == NSURLErrorNotConnectedToInternet ? @"الجهاز غير متصل بالإنترنت." : e.code == NSURLErrorTimedOut ? @"مصدر البيانات ما رد في الوقت." : (e.code == NSURLErrorCannotConnectToHost || e.code == NSURLErrorCannotFindHost || e.code == NSURLErrorDNSLookupFailed) ? @"ما قدر الجهاز يوصل لمصدر البيانات، غالباً محجوب من إعدادات منع الإعلانات." : @"تعذّر الاتصال بمصدر البيانات.", (long)e.code];
        else if (code == 429) err = @"مصدر البيانات موقف الطلبات من جهازك مؤقتاً لأنها كانت كثيرة. انتظر دقيقتين ثم اضغط «إعادة المحاولة».";
        else if (![j isKindOfClass:NSDictionary.class]) err = [NSString stringWithFormat:@"رد غير متوقع من مصدر البيانات (رمز %ld).", (long)code];
        else if ([j[@"errors"] isKindOfClass:NSArray.class] && [j[@"errors"] count] && ![j[@"data"] isKindOfClass:NSDictionary.class]) {
            NSDictionary *first = [j[@"errors"] firstObject];
            err = [NSString stringWithFormat:@"GQL:%@", [first isKindOfClass:NSDictionary.class] ? first[@"message"] : @"?"];
        }
        dispatch_async(gqlQ(), ^{
            gqlActive--;
            if (e) gqlLastErr = err;
            if (busy) { gqlBusyHits++; gqlCooldown = MAX(gqlCooldown, NSDate.date.timeIntervalSince1970 + 30); }   // استراحة نصف دقيقة قبل أي طلب جديد
            else if (!e && code == 200) gqlBusyHits = 0;
            if (e && e.code != NSURLErrorCancelled) gqlNetFails++; else if (!e) gqlNetFails = 0;
            // الاتصال فشل مرتين ورا بعض: نوقف الطابور كله ونظهر السبب فوراً بدل الانتظار
            if (gqlNetFails >= 2 && (gqlHi.count || gqlLo.count)) {
                NSArray *drop = [gqlHi arrayByAddingObjectsFromArray:gqlLo]; [gqlHi removeAllObjects]; [gqlLo removeAllObjects];
                NSString *msg = gqlLastErr;
                for (NSDictionary *it in drop) { void (^d)(NSDictionary *, NSString *) = it[@"done"]; dispatch_async(dispatch_get_main_queue(), ^{ d(nil, msg); }); }
                gqlNetFails = 0;
            }
            [self gqlPump];
        });
        NSDictionary *data = [j[@"data"] isKindOfClass:NSDictionary.class] ? j[@"data"] : nil;
        if (data && !err) gqlStore(item[@"key"], data);
        void (^done)(NSDictionary *, NSString *) = item[@"done"];
        dispatch_async(dispatch_get_main_queue(), ^{ done(data, err); });
    }] resume];
}

static NSString *friendly(NSString *err) {
    if ([err hasPrefix:@"GQL:"]) return @"مصدر البيانات رفض الطلب. جرّب تقليل شروط البحث.";
    return err;
}

- (NSString *)titleFragment { return kTitleFragment; }
- (void)markUnsupported:(NSString *)k { [self.unsupported addObject:k]; [NSUserDefaults.standardUserDefaults setObject:self.unsupported.allObjects forKey:@"mn_unsupported"]; }
- (NSString *)sortFor:(MNQuery *)q {
    NSArray *sorts = @[@"POPULAR", @"TRENDING", @"IMDB_SCORE", @"RELEASE_YEAR", @"ALPHABETICAL", @"RANDOM"];
    return [sorts containsObject:q.sort] && ![self.unsupported containsObject:[@"sort:" stringByAppendingString:q.sort]] ? q.sort : @"POPULAR";
}
- (NSDictionary *)vars { return @{@"country": MNStore.shared.country ?: @"AE", @"lang": @"en", @"langAr": @"ar"}; }

#pragma mark المنصات
- (void)loadPackages:(void (^)(NSString *))done {
    NSString *q = @"query P($country: Country!) { packages(country: $country, platform: WEB, includeAddons: false) { shortName clearName technicalName monetizationTypes icon(profile: S100, format: PNG) } }";
    [self gql:q vars:@{@"country": MNStore.shared.country ?: @"AE"} done:^(NSDictionary *data, NSString *err) {
        NSArray *a = [data[@"packages"] isKindOfClass:NSArray.class] ? data[@"packages"] : nil;
        if (!a.count) { done(friendly(err) ?: @"تعذّر تحميل المنصات."); return; }
        NSMutableArray *out = [NSMutableArray array];
        for (NSDictionary *p in a) {
            if (![p isKindOfClass:NSDictionary.class] || !S(p[@"shortName"])) continue;
            NSMutableDictionary *m = [NSMutableDictionary dictionary];
            m[@"shortName"] = p[@"shortName"]; m[@"name"] = S(p[@"clearName"]) ?: p[@"shortName"];
            m[@"tech"] = S(p[@"technicalName"]) ?: @""; if (IMG(p[@"icon"])) m[@"icon"] = IMG(p[@"icon"]);
            m[@"types"] = [p[@"monetizationTypes"] isKindOfClass:NSArray.class] ? p[@"monetizationTypes"] : @[];
            [out addObject:m];
        }
        self.allPackages = out;
        [MNStore.shared cachePackages:out];
        if (!MNStore.shared.platforms.count) MNStore.shared.platforms = [self defaultPlatforms];
        done(nil);
    }];
}

// الاختيار الأول: نتفليكس، أو إس إن، أمازون برايم، آبل تي في (الاشتراك وليس المتجر)
- (NSArray *)defaultPlatforms {
    NSMutableArray *o = [NSMutableArray array];
    NSArray *wanted = @[@[@"netflix"], @[@"osn"], @[@"amazon prime video", @"prime video", @"amazonprime"], @[@"apple tv+", @"apple tv plus", @"appletvplus", @"apple tv"]];
    for (NSArray *names in wanted) {
        NSDictionary *pick = nil;
        for (NSString *n in names) {
            for (NSDictionary *p in self.allPackages) {
                NSString *nm = [p[@"name"] lowercaseString], *tech = [p[@"tech"] lowercaseString];
                BOOL sub = [p[@"types"] containsObject:@"FLATRATE"] || [p[@"types"] count] == 0;
                if (!sub || [nm containsString:@"store"] || [nm containsString:@"kids"] || [nm containsString:@"channel"] || [nm containsString:@"with ads"]) continue;
                if ([nm hasPrefix:n] || [tech hasPrefix:[n stringByReplacingOccurrencesOfString:@" " withString:@""]]) { pick = p; break; }
            }
            if (pick) break;
        }
        if (pick && ![o containsObject:pick[@"shortName"]]) [o addObject:pick[@"shortName"]];
    }
    return o;
}

#pragma mark قوائم الأعمال

- (NSMutableDictionary *)filterFor:(MNQuery *)q {
    NSMutableDictionary *f = [NSMutableDictionary dictionary];
    f[@"includeTitlesWithoutUrl"] = @YES;
    if (q.type == 1) f[@"objectTypes"] = @[@"MOVIE"]; else if (q.type == 2) f[@"objectTypes"] = @[@"SHOW"]; else f[@"objectTypes"] = @[@"MOVIE", @"SHOW"];
    NSArray *pk = q.packages.count ? q.packages : (q.allPlatforms ? nil : MNStore.shared.platforms);
    if (pk.count) f[@"packages"] = pk;
    if (!MNStore.shared.includeRent && pk.count) f[@"monetizationTypes"] = @[@"FLATRATE", @"FREE", @"ADS"];
    if (q.genres.count) f[@"genres"] = q.genres;
    if (q.excludeGenres.count) f[@"excludeGenres"] = q.excludeGenres;
    if (q.countries.count) f[@"productionCountries"] = q.countries;
    if (q.ages.count) {
        NSMutableArray *c = [NSMutableArray array];
        for (NSArray *b in MNAgeBands()) if ([q.ages containsObject:b[0]]) [c addObjectsFromArray:b[2]];
        f[@"ageCertifications"] = c;
    }
    if (q.yearMin || q.yearMax) {
        NSMutableDictionary *y = [NSMutableDictionary dictionary];
        if (q.yearMin) y[@"min"] = @(q.yearMin);
        if (q.yearMax) y[@"max"] = @(q.yearMax);
        f[@"releaseYear"] = y;
    }
    if (q.imdbMin > 0) f[@"imdbScore"] = @{@"min": @(q.imdbMin)};
    if (q.search.length) f[@"searchQuery"] = q.search;
    for (NSString *k in self.unsupported) [f removeObjectForKey:k];
    return f;
}

- (void)titles:(MNQuery *)q offset:(NSInteger)offset count:(NSInteger)count done:(void (^)(NSArray<MNTitle *> *, NSString *))done {
    [self titles:q offset:offset count:count attempt:0 done:done];
}

- (void)titles:(MNQuery *)q offset:(NSInteger)offset count:(NSInteger)count attempt:(int)attempt done:(void (^)(NSArray<MNTitle *> *, NSString *))done {
    if (offset + count >= 2000) { done(@[], nil); return; }
    NSArray *sorts = @[@"POPULAR", @"TRENDING", @"IMDB_SCORE", @"RELEASE_YEAR", @"ALPHABETICAL", @"RANDOM"];
    NSString *sort = [sorts containsObject:q.sort] && ![self.unsupported containsObject:[@"sort:" stringByAppendingString:q.sort]] ? q.sort : @"POPULAR";
    NSString *query = [NSString stringWithFormat:@"query L($country: Country!, $lang: Language!, $langAr: Language!, $first: Int!, $offset: Int, $filter: TitleFilter) {\n popularTitles(country: $country, first: $first, offset: $offset, filter: $filter, sortBy: %@, sortRandomSeed: %d) { edges { node { ...T } } }\n}\n%@", sort, [sort isEqualToString:@"RANDOM"] ? (int)(NSDate.date.timeIntervalSince1970 / 3600) : 0, kTitleFragment];
    NSMutableDictionary *v = [self.vars mutableCopy];
    v[@"first"] = @(count); v[@"offset"] = @(offset); v[@"filter"] = [self filterFor:q];
    [self gql:query vars:v done:^(NSDictionary *data, NSString *err) {
        if (err && [err hasPrefix:@"GQL:"] && attempt < 6) {
            // إذا رفض المصدر شرطاً معيّناً نحذفه ونعيد المحاولة، ونتذكّر ذلك
            NSString *bad = [self badFieldIn:err filter:v[@"filter"] sort:sort];
            if (bad) {
                [self.unsupported addObject:bad];
                [NSUserDefaults.standardUserDefaults setObject:self.unsupported.allObjects forKey:@"mn_unsupported"];
                [self titles:q offset:offset count:count attempt:attempt + 1 done:done];
                return;
            }
        }
        NSArray *edges = [data[@"popularTitles"][@"edges"] isKindOfClass:NSArray.class] ? data[@"popularTitles"][@"edges"] : nil;
        if (!edges) { done(nil, friendly(err) ?: @"لا توجد نتائج."); return; }
        NSMutableArray *out = [NSMutableArray array];
        for (NSDictionary *e in edges) { MNTitle *t = [e isKindOfClass:NSDictionary.class] ? [MNTitle fromNode:e[@"node"]] : nil; if (t) [out addObject:t]; }
        done(out, nil);
    }];
}

- (NSString *)badFieldIn:(NSString *)err filter:(NSDictionary *)f sort:(NSString *)sort {
    if (![sort isEqualToString:@"POPULAR"] && [err containsString:sort]) return [@"sort:" stringByAppendingString:sort];
    for (NSString *k in @[@"excludeGenres", @"productionCountries", @"ageCertifications", @"imdbScore", @"monetizationTypes", @"genres", @"includeTitlesWithoutUrl"])
        if (f[k] && [err containsString:[NSString stringWithFormat:@"\"%@\"", k]]) return k;
    for (NSString *k in @[@"excludeGenres", @"productionCountries", @"ageCertifications", @"imdbScore", @"monetizationTypes"])
        if (f[k] && [err containsString:k]) return k;
    return nil;
}

#pragma mark التفاصيل
- (void)details:(NSString *)jwid done:(void (^)(MNTitle *, NSArray<NSDictionary *> *, NSString *))done {
    NSString *q = [NSString stringWithFormat:@"query D($id: ID!, $country: Country!, $lang: Language!, $langAr: Language!) {\n node(id: $id) { ...T ... on Show { seasons(sortDirection: ASC) { id totalEpisodeCount content(country: $country, language: $lang) { title ... on SeasonContent { seasonNumber } } } } }\n}\n%@", kTitleFragment];
    NSMutableDictionary *v = [self.vars mutableCopy]; v[@"id"] = jwid;
    [self gql:q vars:v done:^(NSDictionary *data, NSString *err) {
        NSArray *r = [self parseDetails:data[@"node"] jwid:jwid];   // حماية: لا نقبل بيانات عمل ثاني
        if (!r) { done(nil, nil, friendly(err) ?: @"تعذّر تحميل التفاصيل."); return; }
        done(r[0], r[1], nil);
    }];
}
- (NSArray *)parseDetails:(NSDictionary *)n jwid:(NSString *)jwid {
    if (![n isKindOfClass:NSDictionary.class]) return nil;
    MNTitle *t = [MNTitle fromNode:n];
    if (!t || ![t.jwid isEqualToString:jwid]) return nil;
    NSMutableArray *ss = [NSMutableArray array];
    for (NSDictionary *s in ([n[@"seasons"] isKindOfClass:NSArray.class] ? n[@"seasons"] : @[])) {
        if (![s isKindOfClass:NSDictionary.class] || !S(s[@"id"])) continue;
        NSDictionary *c = [s[@"content"] isKindOfClass:NSDictionary.class] ? s[@"content"] : @{};
        [ss addObject:@{@"id": s[@"id"], @"n": @([c[@"seasonNumber"] integerValue]), @"title": S(c[@"title"]) ?: @"", @"eps": @([s[@"totalEpisodeCount"] integerValue])}];
    }
    if (ss.count && !t.seasons) t.seasons = ss.count;
    return @[t, ss];
}

- (void)episodes:(NSString *)seasonId done:(void (^)(NSArray<NSDictionary *> *, NSString *))done {
    NSString *q = @"query E($id: ID!, $country: Country!, $lang: Language!, $langAr: Language!) { node(id: $id) { ... on Season { episodes(sortDirection: ASC) { id content(country: $country, language: $lang) { title shortDescription runtime originalReleaseDate ... on EpisodeContent { episodeNumber } } ar: content(country: $country, language: $langAr) { shortDescription } } } } }";
    NSMutableDictionary *v = [self.vars mutableCopy]; v[@"id"] = seasonId;
    [self gql:q vars:v done:^(NSDictionary *data, NSString *err) {
        NSArray *eps = [data[@"node"][@"episodes"] isKindOfClass:NSArray.class] ? data[@"node"][@"episodes"] : nil;
        if (!eps) { done(nil, friendly(err) ?: @"تعذّر تحميل الحلقات."); return; }
        NSMutableArray *o = [NSMutableArray array];
        for (NSDictionary *e in eps) {
            if (![e isKindOfClass:NSDictionary.class] || !S(e[@"id"])) continue;
            NSDictionary *c = [e[@"content"] isKindOfClass:NSDictionary.class] ? e[@"content"] : @{};
            NSDictionary *a = [e[@"ar"] isKindOfClass:NSDictionary.class] ? e[@"ar"] : @{};
            NSString *dAr = S(a[@"shortDescription"]);
            if (dAr && [dAr rangeOfCharacterFromSet:[NSCharacterSet characterSetWithRange:NSMakeRange(0x0600, 0x100)]].location == NSNotFound) dAr = nil;
            NSMutableDictionary *m = [NSMutableDictionary dictionary];
            m[@"id"] = e[@"id"]; m[@"n"] = @([c[@"episodeNumber"] integerValue]); m[@"title"] = S(c[@"title"]) ?: @"";
            if (S(c[@"shortDescription"])) m[@"desc"] = c[@"shortDescription"];
            if (dAr) m[@"descAr"] = dAr;
            if (S(c[@"originalReleaseDate"])) m[@"date"] = c[@"originalReleaseDate"];
            m[@"runtime"] = @([c[@"runtime"] integerValue]);
            [o addObject:m];
        }
        done(o, nil);
    }];
}

#pragma mark حلقات المسلسل كاملة
- (void)showEpisodes:(NSString *)jwid done:(void (^)(NSArray<NSDictionary *> *, NSString *))done { [self showEpisodes:jwid low:NO done:done]; }
- (void)showEpisodes:(NSString *)jwid low:(BOOL)low done:(void (^)(NSArray<NSDictionary *> *, NSString *))done {
    NSString *q = [NSString stringWithFormat:@"query S($id: ID!, $country: Country!, $lang: Language!) { node(id: $id) { id %@ } }", self.seasonsSelection];
    [self gql:q vars:@{@"id": jwid, @"country": MNStore.shared.country ?: @"AE", @"lang": @"en"} low:low done:^(NSDictionary *data, NSString *err) {
        NSDictionary *n = [data[@"node"] isKindOfClass:NSDictionary.class] ? data[@"node"] : nil;
        NSString *nid = S(n[@"id"]) ?: jwid;
        NSArray *out = n && [nid isEqualToString:jwid] ? [self parseShowSeasons:n[@"seasons"]] : nil;
        if (!out) { done(nil, friendly(err) ?: @"تعذّر تحميل الحلقات."); return; }
        [MNStore.shared setEpisodes:out of:jwid];
        done(out, nil);
    }];
}
- (NSString *)seasonsSelection { return @"... on Show { seasons(sortDirection: ASC) { id content(country: $country, language: $lang) { ... on SeasonContent { seasonNumber } } episodes(sortDirection: ASC) { id content(country: $country, language: $lang) { title originalReleaseDate runtime ... on EpisodeContent { episodeNumber seasonNumber } } } } }"; }
- (NSArray *)parseShowSeasons:(NSArray *)seasons {
    if (![seasons isKindOfClass:NSArray.class]) return nil;
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *s in seasons) {
        if (![s isKindOfClass:NSDictionary.class]) continue;
        NSInteger sn = [s[@"content"][@"seasonNumber"] integerValue];
        if (sn == 0) continue;   // الحلقات الخاصة لا تدخل في ترتيب المتابعة
        for (NSDictionary *e in ([s[@"episodes"] isKindOfClass:NSArray.class] ? s[@"episodes"] : @[])) {
            if (![e isKindOfClass:NSDictionary.class] || !S(e[@"id"])) continue;
            NSDictionary *c = [e[@"content"] isKindOfClass:NSDictionary.class] ? e[@"content"] : @{};
            NSMutableDictionary *m = [NSMutableDictionary dictionary];
            m[@"id"] = e[@"id"]; m[@"s"] = @([c[@"seasonNumber"] integerValue] ?: sn); m[@"n"] = @([c[@"episodeNumber"] integerValue]);
            m[@"season"] = S(s[@"id"]) ?: @"";
            if (S(c[@"title"])) m[@"title"] = c[@"title"];
            if (S(c[@"originalReleaseDate"])) m[@"date"] = c[@"originalReleaseDate"];
            if ([c[@"runtime"] integerValue]) m[@"rt"] = @([c[@"runtime"] integerValue]);
            [out addObject:m];
        }
    }
    [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSComparisonResult r = [a[@"s"] compare:b[@"s"]]; return r != NSOrderedSame ? r : [a[@"n"] compare:b[@"n"]];
    }];
    return out;
}

// تحديث حلقات المسلسلات في المفضلة، وجدولة التنبيهات، وتعليم الجديد
// إصلاح الأعمال اللي انحفظت ببيانات عمل ثاني (من خلل النسخة ٢٫٠): نجيب بياناتها الصحيحة
- (void)repairStored {
    MNStore *st = MNStore.shared;
    if (self.repairing) return;
    NSMutableArray *bad = [NSMutableArray array];
    for (NSString *bucket in @[@"list", @"watched", @"rated"]) {
        NSDictionary *src = [st.state[bucket] isKindOfClass:NSDictionary.class] ? st.state[bucket] : @{};
        for (NSString *k in src) { NSDictionary *d = src[k]; if ([d isKindOfClass:NSDictionary.class] && ![d[@"jwid"] isEqual:k]) [bad addObject:@[bucket, k]]; }
    }
    if (!bad.count) return;
    self.repairing = YES;
    for (NSArray *b in bad) [st.track removeObjectForKey:b[1]];
    __block NSInteger pending = bad.count;
    for (NSArray *b in bad) {
        NSString *bucket = b[0], *k = b[1];
        [self details:k done:^(MNTitle *t, NSArray *seasons, NSString *err) {
            if (t) {
                NSMutableDictionary *d = [t.dict mutableCopy];
                d[@"added"] = [st.state[bucket][k] objectForKey:@"added"] ?: @(NSDate.date.timeIntervalSince1970);
                st.state[bucket][k] = d;
            }
            if (--pending == 0) { self.repairing = NO; [st save]; [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil]; }
        }];
    }
}

- (void)refreshShows:(BOOL)force done:(void (^)(void))done {
    MNStore *st = MNStore.shared;
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [self repairStored];
    if (![ud boolForKey:@"mn_watchFix1"]) { for (NSString *k in [st.state[@"watched"] allKeys]) [st applyWatched:k]; [st save]; [ud setBool:YES forKey:@"mn_watchFix1"]; }
    // إصلاح لمرة واحدة: حلقات بعض المسلسلات انحفظت لمسلسلات ثانية بالغلط، فنمسحها ونجيبها من جديد
    if (![ud boolForKey:@"mn_epsFix1"]) { [st.epsCache removeAllObjects]; [st save]; [ud removeObjectForKey:@"mn_epsTry"]; [ud setBool:YES forKey:@"mn_epsFix1"]; }
    if (self.refreshing) { if (done) done(); return; }
    NSMutableArray *shows = [NSMutableArray array];
    NSMutableSet *ids = [NSMutableSet set];
    NSMutableDictionary *failed = [[ud dictionaryForKey:@"mn_epsTry"] mutableCopy] ?: [NSMutableDictionary dictionary];
    double now = NSDate.date.timeIntervalSince1970;
    for (MNTitle *t in [[st list:NO] arrayByAddingObjectsFromArray:[st list:YES]]) {
        if (!t.isShow || [ids containsObject:t.jwid]) continue;
        if (!force && [st episodesAge:t.jwid] < 12 * 3600) continue;
        if (!force && now - [failed[t.jwid] doubleValue] < 2 * 3600) continue;   // فشل قريباً
        [ids addObject:t.jwid]; [shows addObject:t];
    }
    // اللي ما عنده حلقات أبداً أولاً ثم الأقدم، و٢٠ مسلسل بالكثير في الدفعة، والباقي بعد ربع دقيقة
    [shows sortUsingComparator:^NSComparisonResult(MNTitle *a, MNTitle *b) { return [@([st episodesAge:b.jwid]) compare:@([st episodesAge:a.jwid])]; }];
    BOOL more = shows.count > 20;
    if (more) [shows removeObjectsInRange:NSMakeRange(20, shows.count - 20)];
    if (!shows.count) { [self scheduleReminders]; if (done) done(); return; }
    self.refreshing = YES;
    // كل ٥ مسلسلات في طلب واحد بدل طلب لكل مسلسل
    [self episodesBatch:[shows valueForKey:@"jwid"] done:^(NSDictionary *got) {
        NSMutableDictionary *f = [[ud dictionaryForKey:@"mn_epsTry"] mutableCopy] ?: [NSMutableDictionary dictionary];
        for (MNTitle *t in shows) if (!got[t.jwid]) f[t.jwid] = @(NSDate.date.timeIntervalSince1970);
        [ud setObject:f forKey:@"mn_epsTry"];
        self.refreshing = NO;
        [self scheduleReminders];
        [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
        if (done) done();
        if (more && got.count) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self refreshShows:NO done:nil]; });
    }];
}

- (void)scheduleReminders {
    MNStore *st = MNStore.shared;
    UNUserNotificationCenter *nc = UNUserNotificationCenter.currentNotificationCenter;
    if (![st.state[@"notified"] isKindOfClass:NSMutableDictionary.class]) st.state[@"notified"] = [NSMutableDictionary dictionary];
    NSMutableDictionary *notified = st.state[@"notified"];
    [nc getPendingNotificationRequestsWithCompletionHandler:^(NSArray<UNNotificationRequest *> *reqs) {
        NSMutableArray *old = [NSMutableArray array];
        for (UNNotificationRequest *r in reqs) if ([r.identifier hasPrefix:@"ep-"]) [old addObject:r.identifier];
        dispatch_async(dispatch_get_main_queue(), ^{
            [nc removePendingNotificationRequestsWithIdentifiers:old];
            BOOL changed = NO;
            for (MNTitle *t in [st list:NO]) {
                if (!t.isShow || ![st started:t.jwid]) continue;
                NSDictionary *next = [st nextEpisode:t.jwid];
                NSInteger days = MNDaysUntil(next[@"date"]);
                // نزلت الحلقة التالية لمسلسل بدأته: تظهر أولاً وتنبيه إذا لم ينبَّه عنها
                if (next && days != NSNotFound && days <= 0 && days > -14 && !notified[next[@"id"]]) {
                    notified[next[@"id"]] = @YES; changed = YES;
                    [st markNew:t.jwid text:[NSString stringWithFormat:@"نزلت %@", MNEpCode(next)]];
                    if (st.notify) [self notify:[NSString stringWithFormat:@"نزلت الحلقة %@ من «%@» — تعرض الآن", next[@"n"], t.title] id:[@"now-" stringByAppendingString:next[@"id"]] jwid:t.jwid at:nil];
                }
                // تذكير قبل النزول بيوم ويوم النزول
                NSDictionary *up = [st upcomingEpisode:t.jwid];
                NSInteger ud = MNDaysUntil(up[@"date"]);
                if (st.notify && up && ud != NSNotFound && ud >= 1 && ud <= 30) {
                    NSDateComponents *dc = [NSCalendar.currentCalendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:[NSDate dateWithTimeIntervalSinceNow:(ud - 1) * 86400.0]];
                    dc.hour = 20;
                    [self notify:[NSString stringWithFormat:@"باقي يوم: الحلقة %@ من «%@» تنزل غداً", up[@"n"], t.title] id:[NSString stringWithFormat:@"ep-%@-1", up[@"id"]] jwid:t.jwid at:dc];
                    if (ud >= 2) {
                        NSDateComponents *d2 = [NSCalendar.currentCalendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:[NSDate dateWithTimeIntervalSinceNow:(ud - 2) * 86400.0]];
                        d2.hour = 20;
                        [self notify:[NSString stringWithFormat:@"باقي يومين على الحلقة %@ من «%@»", up[@"n"], t.title] id:[NSString stringWithFormat:@"ep-%@-2", up[@"id"]] jwid:t.jwid at:d2];
                    }
                }
            }
            // تذكير قبل أن يغادر عمل في مفضّلتي منصتي
            if (st.notify) for (MNTitle *t in [st list:NO]) {
                if ([st watched:t.jwid]) continue;
                NSDictionary *lv = [st leaving:t];
                if (!lv) continue;
                NSInteger d = [lv[@"days"] integerValue];
                for (NSNumber *before in @[@7, @1]) {
                    if (d < before.integerValue) continue;
                    NSDateComponents *dc = [NSCalendar.currentCalendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:[NSDate dateWithTimeIntervalSinceNow:(d - before.integerValue) * 86400.0]];
                    dc.hour = 19;
                    NSString *body = before.integerValue == 1 ? [NSString stringWithFormat:@"آخر يوم: «%@» يغادر %@ غداً", t.title, lv[@"name"]] : [NSString stringWithFormat:@"«%@» يغادر %@ بعد أسبوع — لا يفوتك", t.title, lv[@"name"]];
                    [self notify:body id:[NSString stringWithFormat:@"ep-leave-%@-%@", t.jwid, before] jwid:t.jwid at:dc];
                }
            }
            if (changed) { [st save]; [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil]; }
        });
    }];
}

- (void)notify:(NSString *)body id:(NSString *)ident jwid:(NSString *)jwid at:(NSDateComponents *)when {
    UNMutableNotificationContent *c = [UNMutableNotificationContent new];
    c.title = @"منصّاتي"; c.body = body; c.sound = UNNotificationSound.defaultSound; c.userInfo = @{@"jwid": jwid};
    UNNotificationTrigger *tr = when ? [UNCalendarNotificationTrigger triggerWithDateMatchingComponents:when repeats:NO] : nil;
    [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:[UNNotificationRequest requestWithIdentifier:ident content:c trigger:tr] withCompletionHandler:nil];
}

#pragma mark متابعة الجديد لقائمتي
- (void)checkUpdates:(void (^)(NSInteger))done {
    MNStore *st = MNStore.shared;
    NSArray *items = [st list:NO];
    if (!items.count) { if (done) done(0); return; }
    // كل ١٥ عمل في طلب واحد، وتُعاد من المحفوظ إذا فُحصت خلال الساعتين الماضيتين
    [self detailsBatch:[items valueForKey:@"jwid"] done:^(NSDictionary *got) {
    __block NSInteger found = 0;
    for (MNTitle *old in items) {
            NSArray *pair = got[old.jwid];
            MNTitle *t = pair[0]; NSArray *seasons = pair[1];
            if (t) {
                NSDictionary *tr = st.track[old.jwid] ?: @{};
                NSInteger oldSeasons = [tr[@"seasons"] integerValue];
                NSArray *oldAvail = [tr[@"avail"] isKindOfClass:NSArray.class] ? tr[@"avail"] : @[];
                NSInteger oldEps = [tr[@"lastEps"] integerValue];
                NSDictionary *last = seasons.lastObject;
                NSInteger lastEps = [last[@"eps"] integerValue];
                NSString *msg = nil;
                // المسلسلات التي بدأتها تُتابَع حلقةً حلقة في تحديث الحلقات
                BOOL started = [st started:old.jwid];
                if (t.isShow && oldSeasons && t.seasons > oldSeasons && !started) msg = [NSString stringWithFormat:@"نزل الموسم %ld من «%@»", (long)t.seasons, t.title];
                else if (t.isShow && oldEps && lastEps > oldEps && t.seasons == oldSeasons && !started) msg = [NSString stringWithFormat:@"حلقة جديدة من «%@» — الحلقة %ld", t.title, (long)lastEps];
                NSMutableArray *nowAvail = [NSMutableArray array];
                for (MNOffer *o in t.myOffers) [nowAvail addObject:o.pkg];
                if (!msg && tr[@"avail"] && !oldAvail.count && nowAvail.count) {
                    NSDictionary *p = [st packageInfo:nowAvail.firstObject];
                    msg = [NSString stringWithFormat:@"«%@» صار متاحاً على %@", t.title, p[@"name"] ? MNPlatformName(p[@"name"]) : @"منصتك"];
                }
                NSMutableDictionary *ntr = [NSMutableDictionary dictionary];
                ntr[@"seasons"] = @(t.seasons); ntr[@"avail"] = nowAvail; ntr[@"lastEps"] = @(lastEps);
                st.track[old.jwid] = ntr;
                NSMutableDictionary *d = [t.dict mutableCopy]; d[@"added"] = [st.state[@"list"][old.jwid] objectForKey:@"added"] ?: @(NSDate.date.timeIntervalSince1970);
                if ([t.jwid isEqualToString:old.jwid]) st.state[@"list"][old.jwid] = d;
                if (msg) {
                    found++;
                    [st markNew:old.jwid text:msg];
                    if (st.notify) {
                        UNMutableNotificationContent *c = [UNMutableNotificationContent new];
                        c.title = @"منصّاتي"; c.body = msg; c.sound = UNNotificationSound.defaultSound; c.userInfo = @{@"jwid": old.jwid};
                        [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:[UNNotificationRequest requestWithIdentifier:[@"new-" stringByAppendingString:old.jwid] content:c trigger:nil] withCompletionHandler:nil];
                    }
                }
            }
    }
                [st save];
                NSInteger before = [st.state[@"isNew"] count];
                [self refreshShows:NO done:^{
                    NSInteger extra = MAX(0, (NSInteger)[st.state[@"isNew"] count] - before);
                    [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
                    if (done) done(found + extra);
                }];
    }];
}
@end
