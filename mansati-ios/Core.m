#import "MN.h"
#import <CommonCrypto/CommonDigest.h>
#import <UserNotifications/UserNotifications.h>

#pragma mark - أدوات عامة

static UIColor *mnHex(unsigned v) { return [UIColor colorWithRed:((v >> 16) & 255) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1]; }
UIColor *MNColor(int i) {
    static NSArray *cache; static dispatch_once_t o;
    dispatch_once(&o, ^{
        // ليل: الثيم السابق. نهار: ورقي دافئ مع أخضر بترولي (اختاره المستخدم 4.0)
        unsigned night[] = {0x5EC4B6, 0x0E2B27, 0xE6E8EB, 0xF2C94C, 0x12151C, 0x1B2029, 0x252B36, 0x8A93A3, 0x0F1218};
        unsigned day[]   = {0x0F766E, 0xFFFFFF, 0x1B1B1B, 0xC98A0B, 0xF6F4EF, 0xFFFFFF, 0xECE8E0, 0x77736B, 0xFFFFFF};
        NSMutableArray *a = [NSMutableArray array];
        for (int k = 0; k < 9; k++) {
            UIColor *n = mnHex(night[k]), *d = mnHex(day[k]);
            [a addObject:[UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) { return tc.userInterfaceStyle == UIUserInterfaceStyleLight ? d : n; }]];
        }
        cache = a;
    });
    return cache[i];
}
// 4.2: الافتراضي «نهار» (التصميم اللي اختاره)
NSInteger MNThemeMode(void) { id v = [NSUserDefaults.standardUserDefaults objectForKey:@"mn_theme"]; return v ? [v integerValue] : 2; }
void MNSetThemeMode(NSInteger m) { [NSUserDefaults.standardUserDefaults setInteger:m forKey:@"mn_theme"]; [NSNotificationCenter.defaultCenter postNotificationName:MNThemeChanged object:nil]; }
// 4.2: خط العناوين كوفي عريض، وخط النصوص بلكس العربي (نفس صورة التصميم)
UIFont *MNFont(CGFloat size, UIFontWeight w) {
    NSString *n;
    if (size >= 18 && w >= UIFontWeightBold) n = w >= UIFontWeightHeavy ? @"NotoKufiArabic-ExtraBold" : @"NotoKufiArabic-Bold";
    else n = w >= UIFontWeightBold ? @"IBMPlexSansArabic-Bold" : w >= UIFontWeightSemibold ? @"IBMPlexSansArabic-SemiBold" : w >= UIFontWeightMedium ? @"IBMPlexSansArabic-Medium" : @"IBMPlexSansArabic-Regular";
    UIFont *f = [UIFont fontWithName:n size:size];
    return f ?: [UIFont systemFontOfSize:size weight:w];
}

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
        @"act": @"أكشن", @"ani": @"رسوم متحركة", @"anm": @"أنمي", @"cmy": @"كوميدي", @"crm": @"جريمة", @"doc": @"وثائقي",
        @"drm": @"دراما", @"eur": @"إنتاج أوروبي", @"fml": @"عائلي وأطفال", @"fnt": @"فانتازيا", @"hrr": @"رعب",
        @"hst": @"تاريخي", @"msc": @"موسيقي", @"rly": @"برامج واقع", @"rma": @"رومانسي", @"scf": @"خيال علمي",
        @"spt": @"رياضة", @"trl": @"إثارة وغموض", @"war": @"حرب", @"wsn": @"غرب أمريكي" }; });
    return m[code] ?: code;
}
NSArray<NSString *> *MNGenreCodes(void) {
    return @[@"act", @"drm", @"cmy", @"trl", @"crm", @"scf", @"fnt", @"hrr", @"rma", @"anm", @"ani", @"fml", @"doc", @"hst", @"war", @"spt", @"msc", @"rly", @"wsn", @"eur"];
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
        @[@"pg", @"عائلي +9", @[@"PG", @"TV-PG", @"9", @"9+", @"10", @"10+", @"PG9"]],
        @[@"teen", @"+13", @[@"PG-13", @"TV-14", @"12", @"12+", @"12A", @"13", @"13+", @"14", @"PG13", @"PG-15", @"PG15"]],
        @[@"15", @"+15", @[@"15", @"15+", @"16", @"16+", @"MA15+"]],
        @[@"adult", @"+18", @[@"R", @"NC-17", @"TV-MA", @"18", @"18+", @"18TC", @"21", @"21+", @"R18+", @"R21"]],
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
    // 3.10.1: ثلاث طرق بالترتيب — إذا تعطلت وحدة نجرب اللي بعدها
    NSArray *urls = @[
        [NSString stringWithFormat:@"https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=%@&dt=t&q=%@", lang, q],
        [NSString stringWithFormat:@"https://clients5.google.com/translate_a/t?client=dict-chrome-ex&sl=auto&tl=%@&q=%@", lang, q],
        [NSString stringWithFormat:@"https://api.mymemory.translated.net/get?langpair=en%%7C%@&q=%@", lang, q],
    ];
    __block void (^attempt)(NSUInteger) = nil;
    void (^finish)(NSString *) = ^(NSString *out) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (out) { cache[k] = out; [cache writeToFile:file atomically:YES]; }
            done(out);
        });
    };
    attempt = ^(NSUInteger i) {
        if (i >= urls.count || (i == 2 && text.length > 480)) { attempt = nil; finish(nil); return; }
        NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urls[i]] cachePolicy:NSURLRequestUseProtocolCachePolicy timeoutInterval:8];
        [[imgSession() dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *res, NSError *e) {
            NSMutableString *m = [NSMutableString string];
            id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            if (i == 0 && [j isKindOfClass:NSArray.class] && [[j firstObject] isKindOfClass:NSArray.class]) {
                for (id part in [j firstObject]) if ([part isKindOfClass:NSArray.class] && [[part firstObject] isKindOfClass:NSString.class]) [m appendString:[part firstObject]];
            } else if (i == 1 && [j isKindOfClass:NSArray.class]) {
                id f = [j firstObject];
                if ([f isKindOfClass:NSString.class]) [m appendString:f];
                else if ([f isKindOfClass:NSArray.class] && [[f firstObject] isKindOfClass:NSString.class]) [m appendString:[f firstObject]];
            } else if (i == 2 && [j isKindOfClass:NSDictionary.class]) {
                NSString *t = j[@"responseData"][@"translatedText"];
                if ([t isKindOfClass:NSString.class] && [j[@"responseStatus"] integerValue] == 200) [m appendString:t];
            }
            if (m.length) { attempt = nil; finish(m); } else attempt(i + 1);
        }] resume];
    };
    attempt(0);
}

#pragma mark - النماذج

@implementation MNOffer
@end

static NSString *S(id v) { if ([v isKindOfClass:NSString.class]) return [v length] ? v : nil; if ([v isKindOfClass:NSNumber.class]) return [v stringValue]; return nil; }
static NSString *IMG(id v) { NSString *s = S(v); if (!s) return nil; return [s hasPrefix:@"http"] ? s : [@"https://images.justwatch.com" stringByAppendingString:s]; }

@implementation MNTitle
// التقييم دائماً من ملف آي إم دي بي الرسمي إذا وُجد، وإلا آخر قيمة محفوظة
- (double)imdb { double r = [MNRatings rating:self.imdbId votes:NULL]; return r > 0 ? r : _imdb; }
- (NSInteger)votes { NSInteger v = 0; double r = [MNRatings rating:self.imdbId votes:&v]; return r > 0 ? v : _votes; }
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
    for (NSString *k in @[@"jwid", @"kind", @"title", @"descEn", @"descAr", @"age", @"poster", @"backdrop", @"imdbId", @"path", @"released"]) if ([self valueForKey:k]) d[k] = [self valueForKey:k];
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
    for (NSString *k in @[@"jwid", @"kind", @"title", @"descEn", @"descAr", @"age", @"poster", @"backdrop", @"imdbId", @"path", @"released"]) if (S(d[k])) [t setValue:d[k] forKey:k];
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
    q.yearMin = _yearMin; q.yearMax = _yearMax; q.imdbMin = _imdbMin; q.sort = _sort; q.search = _search; q.allPlatforms = _allPlatforms; q.notMine = _notMine;
    return q;
}
- (NSInteger)activeCount {
    return (self.type ? 1 : 0) + self.packages.count + self.genres.count + self.excludeGenres.count + self.countries.count + self.ages.count + (self.yearMin || self.yearMax ? 1 : 0) + (self.imdbMin > 0 ? 1 : 0) + (self.notMine ? 1 : 0);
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
static NSArray *backupKeys(void) { return @[@"list", @"watched", @"eps", @"activity", @"ratings", @"notes", @"track", @"platforms", @"country", @"rent", @"notify", @"vtype", @"vplat", @"rated", @"lists", @"eprate"]; }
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
        // 3.6.1: الدمج لا يحذف منصات أضفتها بعد النسخة — نجمع الاثنين
        if (merge && [k isEqualToString:@"platforms"] && [v isKindOfClass:NSArray.class]) {
            NSMutableOrderedSet *u = [NSMutableOrderedSet orderedSetWithArray:self.platforms];
            [u addObjectsFromArray:v];
            self.state[k] = u.array;
            continue;
        }
        if (merge && [v isKindOfClass:NSDictionary.class] && [self.state[k] isKindOfClass:NSDictionary.class]) {
            NSMutableDictionary *m = [self.state[k] mutableCopy];
            [m addEntriesFromDictionary:v];   // الأحدث من الملف يضاف لما هو موجود
            self.state[k] = m;
        } else self.state[k] = v;
    }
    // 4.9: لا نمسح حلقات المسلسلات المحفوظة عند المزامنة — كان يفضّي «مسلسلاتي» دقيقة كاملة لين ترجع تتحمّل
    [self save];
    [MNMigrate runIfNeeded:nil];   // نسخة قديمة بأرقام المصدر السابق: تُنقل تلقائياً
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
    double ys = [cal dateFromComponents:[cal components:NSCalendarUnitYear fromDate:NSDate.date]].timeIntervalSince1970;
    double minutes = 0, monthMinutes = 0, yearMinutes = 0; NSInteger eps = 0, monthEps = 0, movies = 0, monthMovies = 0, yearEps = 0, yearMovies = 0;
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
        if (ts > 1000 && ts >= ys) { yearEps++; yearMinutes += rt; }
        if (info) showMinutes[info[0]] = @([showMinutes[info[0]] doubleValue] + rt);
    }
    NSMutableArray *titles = [NSMutableArray array];
    for (NSString *k in self.state[@"watched"]) {
        MNTitle *t = [MNTitle fromDict:self.state[@"watched"][k]];
        [titles addObject:@[t, @(t.isShow ? 0 : (t.runtime ?: 110))]];
        if (!t.isShow) { movies++; minutes += t.runtime ?: 110; if ([self.state[@"watched"][k][@"added"] doubleValue] >= ms) { monthMovies++; monthMinutes += t.runtime ?: 110; } if ([self.state[@"watched"][k][@"added"] doubleValue] >= ys) { yearMovies++; yearMinutes += t.runtime ?: 110; } }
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
    return @{@"minutes": @(minutes), @"monthMinutes": @(monthMinutes), @"eps": @(eps), @"monthEps": @(monthEps), @"movies": @(movies), @"monthMovies": @(monthMovies), @"yearMinutes": @(yearMinutes), @"yearEps": @(yearEps), @"yearMovies": @(yearMovies),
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
// تحديث بيانات عمل محفوظ في قائمتي أو ما شاهدته (روابط المنصات وتواريخ المغادرة)
- (void)updateStored:(MNTitle *)t {
    BOOL any = NO;
    for (NSString *b in @[@"list", @"watched"]) {
        NSDictionary *old = self.state[b][t.jwid];
        if (![old isKindOfClass:NSDictionary.class]) continue;
        NSMutableDictionary *d = [t.dict mutableCopy];
        if (old[@"added"]) d[@"added"] = old[@"added"];
        if (!d[@"descAr"] && old[@"descAr"]) d[@"descAr"] = old[@"descAr"];
        self.state[b][t.jwid] = d; any = YES;
    }
    if (any) [self save];
}
- (BOOL)watched:(NSString *)jwid { return self.state[@"watched"][jwid] != nil; }
- (void)setWatched:(BOOL)w title:(MNTitle *)t {
    if (w && t.isShow) {
        double now = NSDate.date.timeIntervalSince1970;
        NSArray *eps = [self episodesOf:t.jwid];
        NSInteger la = [self lastAiredIndex:eps];
        for (NSInteger i = 0; i < (NSInteger)eps.count; i++) if (![self isFuture:eps index:i lastAired:la] && !self.state[@"eps"][eps[i][@"id"]]) self.state[@"eps"][eps[i][@"id"]] = @(now);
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
// هل نزلت الحلقة؟ بتاريخها، وإن لم يكن لها تاريخ: نزلت فقط إذا كانت قبل آخر حلقة معروف أنها نزلت
- (NSInteger)lastAiredIndex:(NSArray *)eps {
    NSInteger last = -1;
    for (NSInteger i = 0; i < (NSInteger)eps.count; i++) { NSInteger d = MNDaysUntil(eps[i][@"date"]); if (d != NSNotFound && d <= 0) last = i; }
    return last;
}
- (BOOL)isFuture:(NSArray *)eps index:(NSInteger)i lastAired:(NSInteger)la { NSInteger d = MNDaysUntil(eps[i][@"date"]); return d != NSNotFound ? d > 0 : i > la; }
// حلقة لم تنزل بعد لا يمكن أن تكون مشاهدة: نزيل أي علامة عليها (إصلاح علامات قديمة خاطئة)
- (BOOL)dropFutureSeen:(NSString *)jwid {
    NSArray *eps = [self episodesOf:jwid];
    NSInteger la = [self lastAiredIndex:eps];
    BOOL changed = NO;
    for (NSInteger i = 0; i < (NSInteger)eps.count; i++)
        if (self.state[@"eps"][eps[i][@"id"]] && [self isFuture:eps index:i lastAired:la]) { [self.state[@"eps"] removeObjectForKey:eps[i][@"id"]]; changed = YES; }
    return changed;
}
- (void)repairFutureSeen {
    BOOL changed = NO;
    for (NSString *k in [self.epsCache allKeys]) if ([self dropFutureSeen:k]) changed = YES;
    if (changed) { [self save]; [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil]; }
}
// مسلسل في «شاهدته»: كل حلقة نزلت قبل ما أعلّمه تُحسب مشاهدة (حتى لو انجابت الحلقات بعدين)
- (void)applyWatched:(NSString *)jwid {
    NSDictionary *w = self.state[@"watched"][jwid];
    if (!w) return;
    double added = [w[@"added"] doubleValue] ?: NSDate.date.timeIntervalSince1970;
    NSInteger ago = (NSInteger)floor((NSDate.date.timeIntervalSince1970 - added) / 86400.0);
    NSArray *eps = [self episodesOf:jwid];
    NSInteger la = [self lastAiredIndex:eps];
    for (NSInteger i = 0; i < (NSInteger)eps.count; i++) {
        NSDictionary *e = eps[i];
        if (self.state[@"eps"][e[@"id"]]) continue;
        NSInteger d = MNDaysUntil(e[@"date"]);
        if (d != NSNotFound ? d <= -ago : i <= la) self.state[@"eps"][e[@"id"]] = @(added);
    }
}
- (void)setEpisodes:(NSArray<NSDictionary *> *)eps of:(NSString *)jwid {
    if (!eps.count) return;
    self.epsCache[jwid] = [@{@"t": @(NSDate.date.timeIntervalSince1970), @"eps": eps} mutableCopy];
    [self dropFutureSeen:jwid];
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
    if (s && show) {   // حلقة لم تنزل بعد لا تُعلَّم
        NSArray *eps = [self episodesOf:show.jwid];
        NSInteger la = [self lastAiredIndex:eps];
        for (NSInteger i = 0; i < (NSInteger)eps.count; i++) if ([eps[i][@"id"] isEqual:epId] && [self isFuture:eps index:i lastAired:la]) return;
    }
    if (s) self.state[@"eps"][epId] = @(NSDate.date.timeIntervalSince1970); else [self.state[@"eps"] removeObjectForKey:epId];
    if (s && show) [self touch:show];
    [self clearNew:show.jwid];
    [self save];
    [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
}
- (void)markThrough:(NSString *)epId show:(MNTitle *)show {
    NSArray *eps = [self episodesOf:show.jwid];
    double now = NSDate.date.timeIntervalSince1970;
    NSInteger la = [self lastAiredIndex:eps];
    for (NSInteger i = 0; i < (NSInteger)eps.count; i++) { NSDictionary *e = eps[i]; if ([self isFuture:eps index:i lastAired:la]) break; if (!self.state[@"eps"][e[@"id"]]) self.state[@"eps"][e[@"id"]] = @(now); if ([e[@"id"] isEqualToString:epId]) break; }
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

