// المصدر الرسمي للتصفح والبحث والمنصات والحلقات: قاعدة بيانات الأفلام الرسمية (بمفتاح مجاني)
// التقييم من ملف آي إم دي بي الرسمي (Ratings.m)، وروابط فتح المنصات فقط من المصدر القديم (Watch.m)
#import "MN.h"
#import <UserNotifications/UserNotifications.h>

#ifndef TMDB_KEY
#define TMDB_KEY @"a78e9302f1dbcd3fd9146db34ac51bb2"
#endif

static NSString *TS(id v) { if ([v isKindOfClass:NSString.class]) return [v length] ? v : nil; if ([v isKindOfClass:NSNumber.class]) return [v stringValue]; return nil; }
static NSString *tmImg(id p, NSString *size) { NSString *s = TS(p); return s ? [NSString stringWithFormat:@"https://image.tmdb.org/t/p/%@%@", size, s] : nil; }
static BOOL hasArabic(NSString *s) { return s && [s rangeOfCharacterFromSet:[NSCharacterSet characterSetWithRange:NSMakeRange(0x0600, 0x100)]].location != NSNotFound; }

NSString *MNTMDBURL(NSString *path, NSDictionary *params) {
    NSURLComponents *c = [NSURLComponents componentsWithString:[@"https://api.themoviedb.org/3" stringByAppendingString:path]];
    NSMutableArray *qi = [NSMutableArray arrayWithObject:[NSURLQueryItem queryItemWithName:@"api_key" value:TMDB_KEY]];
    for (NSString *k in [params.allKeys sortedArrayUsingSelector:@selector(compare:)]) [qi addObject:[NSURLQueryItem queryItemWithName:k value:[NSString stringWithFormat:@"%@", params[k]]]];
    c.queryItems = qi;
    return c.URL.absoluteString;
}
NSString *MNKindOf(NSString *jwid) { return [jwid hasPrefix:@"s:"] ? @"tv" : [jwid hasPrefix:@"m:"] ? @"movie" : nil; }
NSString *MNTMDBId(NSString *jwid) { NSArray *p = [jwid componentsSeparatedByString:@":"]; return p.count >= 2 ? p[1] : nil; }

#pragma mark الأنواع: رموز التطبيق ← أرقام القاعدة (تختلف بين الأفلام والمسلسلات)
static NSDictionary *genreMap(BOOL tv) {
    static NSDictionary *m, *t; static dispatch_once_t o;
    dispatch_once(&o, ^{
        m = @{@"act": @[@28, @12], @"ani": @[@16], @"anm": @[@16], @"cmy": @[@35], @"crm": @[@80], @"doc": @[@99], @"drm": @[@18], @"fml": @[@10751],
              @"fnt": @[@14], @"hrr": @[@27], @"hst": @[@36], @"msc": @[@10402], @"rma": @[@10749], @"scf": @[@878], @"trl": @[@53, @9648],
              @"war": @[@10752], @"wsn": @[@37]};
        t = @{@"act": @[@10759], @"ani": @[@16], @"anm": @[@16], @"cmy": @[@35], @"crm": @[@80], @"doc": @[@99], @"drm": @[@18], @"fml": @[@10751, @10762],
              @"fnt": @[@10765], @"rly": @[@10764], @"rma": @[@10766], @"scf": @[@10765], @"trl": @[@9648], @"war": @[@10768], @"wsn": @[@37]};
    });
    return tv ? t : m;
}
static NSArray *codesForGenre(NSInteger g) {
    switch (g) {
        case 28: case 12: case 10759: return @[@"act"];
        case 16: return @[@"ani"]; case 35: return @[@"cmy"]; case 80: return @[@"crm"]; case 99: return @[@"doc"]; case 18: return @[@"drm"];
        case 10751: case 10762: return @[@"fml"];
        case 14: return @[@"fnt"]; case 10765: return @[@"scf", @"fnt"];
        case 27: return @[@"hrr"]; case 36: return @[@"hst"]; case 10402: return @[@"msc"]; case 10764: return @[@"rly"];
        case 10749: case 10766: return @[@"rma"]; case 878: return @[@"scf"]; case 53: case 9648: return @[@"trl"];
        case 10752: case 10768: return @[@"war"]; case 37: return @[@"wsn"];
    }
    return @[];
}
static NSString *const kEurope = @"GB|FR|DE|IT|ES|SE|DK|NO|BE|IE|PL|NL|FI|AT|CH|PT|IS|CZ";

#pragma mark خريطة دائمة: العمل ← رقمه في آي إم دي بي (لا تتغير أبداً)
static NSMutableDictionary *imdbMap(void) {
    static NSMutableDictionary *m; static dispatch_once_t o;
    dispatch_once(&o, ^{
        NSString *p = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"imdb/map.plist"];
        m = [[NSDictionary dictionaryWithContentsOfFile:p] mutableCopy] ?: [NSMutableDictionary dictionary];
    });
    return m;
}
static void saveImdbMapSoon(void) {
    static BOOL pending;
    if (pending) return;
    pending = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        pending = NO;
        NSString *d = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"imdb"];
        [NSFileManager.defaultManager createDirectoryAtPath:d withIntermediateDirectories:YES attributes:nil error:nil];
        [[imdbMap() copy] writeToFile:[d stringByAppendingPathComponent:@"map.plist"] atomically:YES];
    });
}

#pragma mark تحويل رد القاعدة إلى عمل
static NSString *certFrom(NSDictionary *j, BOOL tv) {
    NSArray *order = @[MNStore.shared.country ?: @"AE", @"AE", @"US", @"GB"];
    if (tv) {
        NSArray *r = [j[@"content_ratings"][@"results"] isKindOfClass:NSArray.class] ? j[@"content_ratings"][@"results"] : @[];
        for (NSString *c in order) for (NSDictionary *x in r) if ([x isKindOfClass:NSDictionary.class] && [x[@"iso_3166_1"] isEqual:c] && TS(x[@"rating"])) return x[@"rating"];
    } else {
        NSArray *r = [j[@"release_dates"][@"results"] isKindOfClass:NSArray.class] ? j[@"release_dates"][@"results"] : @[];
        for (NSString *c in order) for (NSDictionary *x in r) {
            if (![x isKindOfClass:NSDictionary.class] || ![x[@"iso_3166_1"] isEqual:c]) continue;
            for (NSDictionary *d in ([x[@"release_dates"] isKindOfClass:NSArray.class] ? x[@"release_dates"] : @[])) if ([d isKindOfClass:NSDictionary.class] && TS(d[@"certification"])) return d[@"certification"];
        }
    }
    return nil;
}
MNTitle *MNTitleFromTMDB(NSDictionary *j, NSString *kind) {
    if (![j isKindOfClass:NSDictionary.class]) return nil;
    if (!kind) kind = TS(j[@"media_type"]);
    if (![kind isEqualToString:@"movie"] && ![kind isEqualToString:@"tv"]) return nil;
    NSString *idn = TS(j[@"id"]);
    if (!idn) return nil;
    BOOL tv = [kind isEqualToString:@"tv"];
    MNTitle *t = [MNTitle new];
    t.jwid = [(tv ? @"s:" : @"m:") stringByAppendingString:idn];
    t.kind = tv ? @"SHOW" : @"MOVIE";
    t.title = TS(tv ? j[@"name"] : j[@"title"]) ?: TS(tv ? j[@"original_name"] : j[@"original_title"]) ?: @"";
    NSString *date = TS(tv ? j[@"first_air_date"] : j[@"release_date"]);
    if (date.length >= 4) t.year = [[date substringToIndex:4] integerValue];
    if (!tv && date.length >= 10) t.released = [date substringToIndex:10];
    t.descEn = TS(j[@"overview"]);
    t.poster = tmImg(j[@"poster_path"], @"w342");
    t.backdrop = tmImg(j[@"backdrop_path"], @"w780");
    t.pop = [j[@"popularity"] doubleValue]; t.vote = [j[@"vote_average"] doubleValue];
    NSMutableOrderedSet *g = [NSMutableOrderedSet orderedSet];
    for (id x in ([j[@"genre_ids"] isKindOfClass:NSArray.class] ? j[@"genre_ids"] : @[])) [g addObjectsFromArray:codesForGenre([x integerValue])];
    for (NSDictionary *x in ([j[@"genres"] isKindOfClass:NSArray.class] ? j[@"genres"] : @[])) if ([x isKindOfClass:NSDictionary.class]) [g addObjectsFromArray:codesForGenre([x[@"id"] integerValue])];
    if ([g containsObject:@"ani"] && [TS(j[@"original_language"]) isEqualToString:@"ja"]) [g insertObject:@"anm" atIndex:0];   // 4.1: أنمي
    t.genres = g.array;
    NSMutableArray *origin = [NSMutableArray array];
    for (id c in ([j[@"origin_country"] isKindOfClass:NSArray.class] ? j[@"origin_country"] : @[])) if (TS(c)) [origin addObject:c];
    for (NSDictionary *c in ([j[@"production_countries"] isKindOfClass:NSArray.class] ? j[@"production_countries"] : @[])) if ([c isKindOfClass:NSDictionary.class] && TS(c[@"iso_3166_1"]) && ![origin containsObject:c[@"iso_3166_1"]]) [origin addObject:c[@"iso_3166_1"]];
    t.origin = origin;
    if (tv) {
        NSArray *rt = [j[@"episode_run_time"] isKindOfClass:NSArray.class] ? j[@"episode_run_time"] : @[];
        t.runtime = [rt.firstObject integerValue];
        t.seasons = [j[@"number_of_seasons"] integerValue];
    } else t.runtime = [j[@"runtime"] integerValue];
    // رقم آي إم دي بي: من الرد أو من الخريطة المحفوظة
    NSString *tt = TS(j[@"imdb_id"]) ?: TS([j[@"external_ids"] isKindOfClass:NSDictionary.class] ? j[@"external_ids"][@"imdb_id"] : nil);
    if ([tt hasPrefix:@"tt"]) { if (![imdbMap()[t.jwid] isEqualToString:tt]) { imdbMap()[t.jwid] = tt; saveImdbMapSoon(); } }
    else tt = imdbMap()[t.jwid];
    t.imdbId = tt;
    t.age = certFrom(j, tv);
    NSDictionary *tr = [j[@"translations"] isKindOfClass:NSDictionary.class] ? j[@"translations"] : nil;
    for (NSDictionary *x in ([tr[@"translations"] isKindOfClass:NSArray.class] ? tr[@"translations"] : @[])) {
        if (![x isKindOfClass:NSDictionary.class] || ![x[@"iso_639_1"] isEqual:@"ar"]) continue;
        NSString *ov = TS(x[@"data"][@"overview"]);
        if (hasArabic(ov)) { t.descAr = ov; break; }
    }
    // المنصات في دولة المستخدم
    NSDictionary *wp = [j[@"watch/providers"] isKindOfClass:NSDictionary.class] ? j[@"watch/providers"] : nil;
    if (wp) {
        t.full = YES;
        NSDictionary *r = [wp[@"results"] isKindOfClass:NSDictionary.class] ? wp[@"results"][MNStore.shared.country ?: @"AE"] : nil;
        NSMutableArray *of = [NSMutableArray array];
        NSMutableSet *seen = [NSMutableSet set];
        NSDictionary *types = @{@"flatrate": @"FLATRATE", @"free": @"FREE", @"ads": @"ADS", @"rent": @"RENT", @"buy": @"BUY"};
        for (NSString *k in @[@"flatrate", @"free", @"ads", @"rent", @"buy"]) {
            for (NSDictionary *p in ([r isKindOfClass:NSDictionary.class] && [r[k] isKindOfClass:NSArray.class] ? r[k] : @[])) {
                if (![p isKindOfClass:NSDictionary.class] || !TS(p[@"provider_id"])) continue;
                NSString *sk = [TS(p[@"provider_id"]) stringByAppendingString:k];
                if ([seen containsObject:sk]) continue;
                [seen addObject:sk];
                MNOffer *o = [MNOffer new];
                o.pkg = TS(p[@"provider_id"]); o.name = TS(p[@"provider_name"]) ?: @""; o.icon = tmImg(p[@"logo_path"], @"w92"); o.type = types[k];
                [of addObject:o];
            }
        }
        t.offers = of;
    } else t.offers = @[];
    return t;
}

@interface MNAPI ()
@property (nonatomic, strong, readwrite) NSArray<NSDictionary *> *allPackages;
@property (nonatomic, strong) NSCache *feeds;
@property (nonatomic) BOOL refreshing;
@property (nonatomic) double freshUntil;   // بعد السحب للتحديث: نتجاوز المحفوظ لنصف دقيقة
@end

@implementation MNAPI
+ (instancetype)shared { static MNAPI *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [MNAPI new]; }); return s; }
- (instancetype)init { if ((self = [super init])) { _feeds = [NSCache new]; _feeds.countLimit = 80; } return self; }
- (void)forceFresh { self.freshUntil = NSDate.date.timeIntervalSince1970 + 30; [self.feeds removeAllObjects]; }
- (double)age:(double)normal { return NSDate.date.timeIntervalSince1970 < self.freshUntil ? 0 : normal; }
- (NSString *)country { return MNStore.shared.country ?: @"AE"; }

#pragma mark المنصات
- (void)loadPackages:(void (^)(NSString *))done {
    NSString *c = self.country;
    __block NSInteger pending = 2;
    __block NSString *anyErr = nil;
    NSMutableDictionary *byId = [NSMutableDictionary dictionary];
    NSMutableDictionary *rank = [NSMutableDictionary dictionary];
    void (^fin)(void) = ^{
        if (!byId.count) { done(anyErr ?: @"تعذّر تحميل المنصات."); return; }
        NSArray *ids = [byId.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) { return [rank[a] compare:rank[b]]; }];
        NSMutableArray *out = [NSMutableArray array];
        for (NSString *k in ids) [out addObject:byId[k]];
        self.allPackages = out;
        [MNStore.shared cachePackages:out];
        if (!MNStore.shared.platforms.count) MNStore.shared.platforms = [self defaultPlatforms];
        [self addRequestedPlatformsOnce];
        done(nil);
    };
    for (NSString *kind in @[@"movie", @"tv"]) {
        [MNNet.shared get:MNTMDBURL([NSString stringWithFormat:@"/watch/providers/%@", kind], @{@"watch_region": c, @"language": @"en-US"}) maxAge:3 * 86400 low:NO done:^(id j, NSString *err) {
            if (err) anyErr = err;
            for (NSDictionary *p in ([j[@"results"] isKindOfClass:NSArray.class] ? j[@"results"] : @[])) {
                NSString *pid = [p isKindOfClass:NSDictionary.class] ? TS(p[@"provider_id"]) : nil;
                if (!pid || byId[pid]) continue;
                NSString *name = TS(p[@"provider_name"]) ?: pid;
                NSMutableDictionary *m = [NSMutableDictionary dictionary];
                m[@"shortName"] = pid; m[@"name"] = name;
                m[@"tech"] = [[name.lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet] componentsJoinedByString:@""];
                if (tmImg(p[@"logo_path"], @"w92")) m[@"icon"] = tmImg(p[@"logo_path"], @"w92");
                m[@"types"] = @[];
                byId[pid] = m;
                id pr = [p[@"display_priorities"] isKindOfClass:NSDictionary.class] ? p[@"display_priorities"][c] : nil;
                rank[pid] = @(pr ? [pr integerValue] : [p[@"display_priority"] integerValue] + 1000);
            }
            if (--pending == 0) fin();
        }];
    }
}
// 3.6: طلبه — إضافة ستارز بلاي وشاهد وتود لمنصاتي (مرة واحدة)
- (void)addRequestedPlatformsOnce {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    if ([ud boolForKey:@"mn_add362"] || !self.allPackages.count) return;
    NSMutableArray *mine = [MNStore.shared.platforms mutableCopy] ?: [NSMutableArray array];
    for (NSArray *names in @[@[@"starzplay", @"starz play", @"starz"], @[@"shahid vip", @"shahid"], @[@"tod"]]) {
        NSString *pick = nil;
        for (NSString *n in names) {
            for (NSDictionary *p in self.allPackages) {
                NSString *nm = [p[@"name"] lowercaseString];
                if ([nm containsString:@"store"] || [nm containsString:@"kids"] || [nm containsString:@"channel"] || [nm containsString:@"amazon"]) continue;
                if ([nm hasPrefix:n]) { pick = p[@"shortName"]; break; }
            }
            if (pick) break;
        }
        if (pick && ![mine containsObject:pick]) [mine addObject:pick];
    }
    MNStore.shared.platforms = mine;
    [ud setBool:YES forKey:@"mn_add362"];
}
// الاختيار الأول: نتفليكس، أو إس إن، أمازون برايم، آبل تي في
- (NSArray *)defaultPlatforms {
    NSMutableArray *o = [NSMutableArray array];
    NSArray *wanted = @[@[@"netflix"], @[@"osn"], @[@"amazon prime video", @"prime video"], @[@"apple tv+", @"apple tv plus", @"apple tv"]];
    for (NSArray *names in wanted) {
        NSDictionary *pick = nil;
        for (NSString *n in names) {
            for (NSDictionary *p in self.allPackages) {
                NSString *nm = [p[@"name"] lowercaseString];
                if ([nm containsString:@"store"] || [nm containsString:@"kids"] || [nm containsString:@"channel"] || [nm containsString:@"with ads"]) continue;
                if ([nm hasPrefix:n]) { pick = p; break; }
            }
            if (pick) break;
        }
        if (pick && ![o containsObject:pick[@"shortName"]]) [o addObject:pick[@"shortName"]];
    }
    return o;
}

#pragma mark روابط الطلبات
- (NSString *)enrichURL:(NSString *)jwid {
    NSString *k = MNKindOf(jwid), *idn = MNTMDBId(jwid);
    if (!k || !idn) return nil;
    BOOL tv = [k isEqualToString:@"tv"];
    return MNTMDBURL([NSString stringWithFormat:@"/%@/%@", k, idn], @{@"language": @"en-US", @"append_to_response": tv ? @"external_ids,watch/providers,content_ratings" : @"external_ids,watch/providers,release_dates"});
}
- (NSString *)fullURL:(NSString *)jwid {
    NSString *k = MNKindOf(jwid), *idn = MNTMDBId(jwid);
    if (!k || !idn) return nil;
    BOOL tv = [k isEqualToString:@"tv"];
    return MNTMDBURL([NSString stringWithFormat:@"/%@/%@", k, idn], @{@"language": @"en-US", @"include_video_language": @"en,ar,null",
        @"append_to_response": tv ? @"external_ids,watch/providers,content_ratings,translations,videos,credits" : @"external_ids,watch/providers,release_dates,translations,videos,credits"});
}
- (void)fullDetailsJSON:(NSString *)jwid done:(void (^)(NSDictionary *j, NSString *err))done {
    NSString *u = [self fullURL:jwid];
    if (!u) { done(nil, @"تعذّر تحميل التفاصيل."); return; }
    [MNNet.shared getNow:u maxAge:[self age:6 * 3600] done:^(id j, NSString *err) { done([j isKindOfClass:NSDictionary.class] ? j : nil, err); }];
}

#pragma mark إكمال بيانات الأعمال: المنصات ورقم آي إم دي بي والفئة العمرية
- (void)enrich:(NSArray<MNTitle *> *)items low:(BOOL)low done:(void (^)(void))done {
    NSMutableArray *need = [NSMutableArray array];
    for (MNTitle *t in items) if (!t.full && MNKindOf(t.jwid)) [need addObject:t];
    if (!need.count) { done(); return; }
    __block NSInteger pending = need.count;
    for (MNTitle *t in need) {
        [MNNet.shared get:[self enrichURL:t.jwid] maxAge:[self age:24 * 3600] low:low done:^(id j, NSString *err) {
            MNTitle *x = MNTitleFromTMDB(j, MNKindOf(t.jwid));
            if (x && [x.jwid isEqualToString:t.jwid]) [t absorb:x];
            if (--pending == 0) done();
        }];
    }
}

#pragma mark قوائم الأعمال (تصفح وبحث) مع التصفية على الجهاز
- (NSArray *)idsFor:(NSArray *)codes tv:(BOOL)tv all:(BOOL)all {
    NSMutableArray *o = [NSMutableArray array];
    for (NSString *c in codes) { NSArray *ids = genreMap(tv)[c]; if (!ids.count) continue; if (all) [o addObject:ids.firstObject]; else [o addObjectsFromArray:ids]; }
    return o;
}
- (NSArray *)packagesFor:(MNQuery *)q { if (q.notMine) return @[]; return q.packages.count ? q.packages : (q.allPlatforms ? @[] : MNStore.shared.platforms); }
- (NSString *)pageURL:(MNQuery *)q kind:(NSString *)kind page:(NSInteger)page {
    if (q.search.length) {
        NSString *path = [kind isEqualToString:@"multi"] ? @"/search/multi" : [NSString stringWithFormat:@"/search/%@", kind];
        return MNTMDBURL(path, @{@"query": q.search, @"page": @(page), @"include_adult": @"false", @"language": @"en-US"});
    }
    BOOL tv = [kind isEqualToString:@"tv"];
    NSMutableDictionary *p = [@{@"page": @(page), @"include_adult": @"false", @"language": @"en-US"} mutableCopy];
    NSArray *codes = [q.genres filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF != 'eur'"]];
    if (codes.count) {
        NSArray *ids = [self idsFor:codes tv:tv all:q.matchAll];
        if (!ids.count) return nil;   // النوع المطلوب غير موجود لهذا الصنف
        p[@"with_genres"] = [ids componentsJoinedByString:q.matchAll ? @"," : @"|"];
    }
    // 4.1: أنمي = رسوم متحركة يابانية
    if ([q.genres containsObject:@"anm"]) p[@"with_original_language"] = @"ja";
    NSArray *ex = [self idsFor:[q.excludeGenres filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF != 'anm'"]] tv:tv all:NO];
    if (ex.count) p[@"without_genres"] = [ex componentsJoinedByString:@","];
    NSMutableArray *countries = [q.countries mutableCopy] ?: [NSMutableArray array];
    if ([q.genres containsObject:@"eur"]) [countries addObjectsFromArray:[kEurope componentsSeparatedByString:@"|"]];
    if (countries.count) p[@"with_origin_country"] = [countries componentsJoinedByString:@"|"];
    NSArray *pk = [self packagesFor:q];
    p[@"watch_region"] = self.country;
    if (pk.count) {
        p[@"with_watch_providers"] = [pk componentsJoinedByString:@"|"];
        p[@"with_watch_monetization_types"] = MNStore.shared.includeRent ? @"flatrate|free|ads|rent|buy" : @"flatrate|free|ads";
    }
    NSString *dateKey = tv ? @"first_air_date" : @"primary_release_date";
    NSDateFormatter *df = [NSDateFormatter new]; df.dateFormat = @"yyyy-MM-dd"; df.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    NSString *today = [df stringFromDate:NSDate.date];
    if (q.yearMin) p[[dateKey stringByAppendingString:@".gte"]] = [NSString stringWithFormat:@"%ld-01-01", (long)q.yearMin];
    if (q.yearMax) p[[dateKey stringByAppendingString:@".lte"]] = [NSString stringWithFormat:@"%ld-12-31", (long)q.yearMax];
    if (q.imdbMin > 0) { p[@"vote_average.gte"] = @(MAX(0, q.imdbMin - 1.3)); p[@"vote_count.gte"] = @(40); }
    NSString *s = q.sort ?: @"POPULAR";
    if ([s isEqualToString:@"IMDB_SCORE"]) { p[@"sort_by"] = @"vote_average.desc"; p[@"vote_count.gte"] = @(tv ? 150 : 300); }
    else if ([s isEqualToString:@"RELEASE_YEAR"]) { p[@"sort_by"] = [dateKey stringByAppendingString:@".desc"]; if (!q.yearMax) p[[dateKey stringByAppendingString:@".lte"]] = today; }
    else if ([s isEqualToString:@"ALPHABETICAL"]) p[@"sort_by"] = tv ? @"name.asc" : @"title.asc";
    else if ([s isEqualToString:@"TRENDING"]) {
        p[@"sort_by"] = @"popularity.desc";
        if (!q.yearMin) p[[dateKey stringByAppendingString:@".gte"]] = [df stringFromDate:[NSDate dateWithTimeIntervalSinceNow:-240 * 86400.0]];
        if (!q.yearMax) p[[dateKey stringByAppendingString:@".lte"]] = today;
    }
    else p[@"sort_by"] = @"popularity.desc";
    if ([s isEqualToString:@"RANDOM"]) p[@"page"] = @(((NSInteger)(NSDate.date.timeIntervalSince1970 / 3600) * 7 + page * 3) % 15 + 1);
    return MNTMDBURL([NSString stringWithFormat:@"/discover/%@", kind], p);
}
- (NSArray *)kindsFor:(MNQuery *)q {
    if (q.search.length) return q.type == 1 ? @[@"movie"] : q.type == 2 ? @[@"tv"] : @[@"multi"];
    return q.type == 1 ? @[@"movie"] : q.type == 2 ? @[@"tv"] : @[@"movie", @"tv"];
}
- (NSString *)signature:(MNQuery *)q {
    NSArray *parts = @[@(q.type), q.packages ?: @[], q.genres ?: @[], q.excludeGenres ?: @[], q.countries ?: @[], q.ages ?: @[], @(q.yearMin), @(q.yearMax), @(q.imdbMin),
                       q.sort ?: @"", q.search ?: @"", @(q.allPlatforms), @(q.matchAll), @(q.notMine), self.country, @(MNStore.shared.includeRent), MNStore.shared.platforms ?: @[]];
    return [parts description];
}
// هل يطابق العمل شروط البحث التي لا يطبّقها المصدر نفسه
- (BOOL)passes:(MNTitle *)t q:(MNQuery *)q {
    if (q.imdbMin > 0) {
        double r = t.imdb;
        if (r <= 0 && ![MNRatings ready]) r = t.vote;   // ملف التقييمات لم يصل بعد (أول تشغيل): مؤقتاً بتقييم القاعدة
        if (r < q.imdbMin) return NO;
    }
    if (q.ages.count) {
        NSMutableSet *ok = [NSMutableSet set];
        for (NSArray *b in MNAgeBands()) if ([q.ages containsObject:b[0]]) [ok addObjectsFromArray:b[2]];
        if (!t.age || ![ok containsObject:t.age]) return NO;
    }
    // 3.4: «ليس على منصاتي» — متاح في مكان آخر أو غير متاح للمشاهدة بعد
    if (q.notMine && [self onPlatforms:t pk:MNStore.shared.platforms ?: @[]]) return NO;
    if (!q.search.length) return YES;
    if ((q.type == 1 && t.isShow) || (q.type == 2 && !t.isShow)) return NO;
    NSArray *codes = [q.genres filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF != 'eur'"]];
    if (codes.count) {
        BOOL any = NO, all = YES;
        for (NSString *g in codes) { if ([t.genres containsObject:g]) any = YES; else all = NO; }
        if (q.matchAll ? !all : !any) return NO;
    }
    for (NSString *g in q.excludeGenres) if ([t.genres containsObject:g]) return NO;
    if (q.yearMin && t.year && t.year < q.yearMin) return NO;
    if (q.yearMax && t.year && t.year > q.yearMax) return NO;
    if (q.countries.count && t.origin.count) { BOOL hit = NO; for (NSString *c in t.origin) if ([q.countries containsObject:c]) hit = YES; if (!hit) return NO; }
    NSArray *pk = [self packagesFor:q];
    if (pk.count && ![self onPlatforms:t pk:pk]) {
        // 3.2.3: البحث بدون اختيار منصة محددة يعرض كل الأعمال بنفس الاسم (مثل أجزاء ديكستر)،
        // وما ليس على منصاتي يظهر بعدها مع سطر «ليس على منصاتك»
        if (!q.packages.count) return YES;   // الإشارة «ليس على منصاتك» ترسمها البطاقة نفسها (Views.m)
        return NO;
    }
    return YES;
}
- (BOOL)onPlatforms:(MNTitle *)t pk:(NSArray *)pk {
    for (MNOffer *o in t.offers) if ([pk containsObject:o.pkg] && (MNStore.shared.includeRent || ![@[@"RENT", @"BUY"] containsObject:o.type])) return YES;
    return NO;
}
- (void)sortBatch:(NSMutableArray<MNTitle *> *)b q:(MNQuery *)q {
    NSString *s = q.search.length ? @"" : (q.sort ?: @"POPULAR");
    if ([s isEqualToString:@"IMDB_SCORE"]) [b sortUsingComparator:^NSComparisonResult(MNTitle *x, MNTitle *y) { return [@(y.imdb) compare:@(x.imdb)]; }];
    else if ([s isEqualToString:@"RELEASE_YEAR"]) [b sortUsingComparator:^NSComparisonResult(MNTitle *x, MNTitle *y) { return [@(y.year) compare:@(x.year)]; }];
    else if ([s isEqualToString:@"ALPHABETICAL"]) [b sortUsingComparator:^NSComparisonResult(MNTitle *x, MNTitle *y) { return [x.title caseInsensitiveCompare:y.title]; }];
    else if (!q.search.length && [self kindsFor:q].count > 1) [b sortUsingComparator:^NSComparisonResult(MNTitle *x, MNTitle *y) { return [@(y.pop) compare:@(x.pop)]; }];
    // في البحث: ما على منصاتي أولاً، ثم الباقي بنفس ترتيب المصدر
    if (q.search.length && [self packagesFor:q].count) {
        NSArray *pk = [self packagesFor:q];
        NSMutableArray *mine = [NSMutableArray array], *rest = [NSMutableArray array];
        for (MNTitle *t in b) [([self onPlatforms:t pk:pk] ? mine : rest) addObject:t];
        [b setArray:[mine arrayByAddingObjectsFromArray:rest]];
    }
}
- (void)fill:(NSMutableDictionary *)f q:(MNQuery *)q need:(NSInteger)need rounds:(int)rounds done:(void (^)(NSString *err))done {
    NSMutableArray *items = f[@"items"];
    NSMutableArray *kinds = [NSMutableArray array];
    for (NSString *k in [self kindsFor:q]) if (![f[@"done"][k] boolValue]) [kinds addObject:k];
    if (items.count >= need || !kinds.count || rounds >= 6) { f[@"more"] = @(kinds.count > 0); done(f[@"err"]); return; }
    NSMutableArray *batch = [NSMutableArray array];
    __block NSInteger pending = kinds.count;
    void (^next)(void) = ^{
        void (^go)(void) = ^{
            NSMutableArray *ok = [NSMutableArray array];
            for (MNTitle *t in batch) if (![f[@"seen"] containsObject:t.jwid] && [self passes:t q:q]) { [f[@"seen"] addObject:t.jwid]; [ok addObject:t]; }
            [self sortBatch:ok q:q];
            [items addObjectsFromArray:ok];
            [self fill:f q:q need:need rounds:rounds + 1 done:done];
        };
        // نكمل البيانات قبل العرض فقط إذا كانت الشروط تحتاجها (تقييم، عمر، منصات في البحث)
        if ([self needsEnrich:q]) [self enrich:batch low:NO done:go]; else go();
    };
    for (NSString *k in kinds) {
        NSInteger page = [f[@"page"][k] integerValue] + 1;
        NSString *url = [self pageURL:q kind:k page:page];
        if (!url) { f[@"done"][k] = @YES; if (--pending == 0) next(); continue; }
        [MNNet.shared get:url maxAge:[self age:6 * 3600] low:NO done:^(id j, NSString *err) {
            f[@"page"][k] = @(page);
            NSArray *res = [j[@"results"] isKindOfClass:NSArray.class] ? j[@"results"] : nil;
            if (!res) { f[@"done"][k] = @YES; if (!items.count) f[@"err"] = err ?: @"تعذّر التحميل."; }
            else {
                if (!res.count || page >= MIN([j[@"total_pages"] integerValue], 100) || [q.sort isEqualToString:@"RANDOM"]) f[@"done"][k] = @YES;
                for (NSDictionary *r in res) { MNTitle *t = MNTitleFromTMDB(r, [k isEqualToString:@"multi"] ? nil : k); if (t) [batch addObject:t]; }
            }
            if (--pending == 0) next();
        }];
    }
}
- (void)titles:(MNQuery *)q offset:(NSInteger)offset count:(NSInteger)count done:(void (^)(NSArray<MNTitle *> *, NSString *))done {
    NSString *sig = [self signature:q];
    NSMutableDictionary *f = offset ? [self.feeds objectForKey:sig] : nil;
    if (!f) {
        f = [@{@"items": [NSMutableArray array], @"seen": [NSMutableSet set], @"page": [NSMutableDictionary dictionary], @"done": [NSMutableDictionary dictionary]} mutableCopy];
        [self.feeds setObject:f forKey:sig];
    }
    [self fill:f q:q need:offset + count rounds:0 done:^(NSString *err) {
        NSArray *items = f[@"items"];
        if (!items.count && err) { done(nil, err); return; }
        if (offset >= (NSInteger)items.count) { done(@[], nil); return; }
        NSArray *slice = [items subarrayWithRange:NSMakeRange(offset, MIN(count, (NSInteger)items.count - offset))];
        done(slice, nil);
        // تظهر الأعمال فوراً، ثم تكتمل شعارات المنصات وتقييمات آي إم دي بي
        [self enrich:slice low:NO done:^{ [self postEnriched]; }];
    }];
}
- (BOOL)needsEnrich:(MNQuery *)q { return q.notMine || q.imdbMin > 0 || q.ages.count || [q.sort isEqualToString:@"IMDB_SCORE"] || (q.search.length && [self packagesFor:q].count); }
- (void)postEnriched {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(fireEnriched) object:nil];
    [self performSelector:@selector(fireEnriched) withObject:nil afterDelay:0.3];
}
- (void)fireEnriched { [NSNotificationCenter.defaultCenter postNotificationName:MNTitlesEnriched object:nil]; }
- (BOOL)hasMore:(MNQuery *)q { NSMutableDictionary *f = [self.feeds objectForKey:[self signature:q]]; return [f[@"more"] boolValue]; }

#pragma mark التفاصيل والحلقات
- (void)details:(NSString *)jwid done:(void (^)(MNTitle *, NSArray<NSDictionary *> *, NSString *))done {
    [self fullDetailsJSON:jwid done:^(NSDictionary *j, NSString *err) {
        MNTitle *t = MNTitleFromTMDB(j, MNKindOf(jwid));
        if (!t || ![t.jwid isEqualToString:jwid]) { done(nil, nil, err ?: @"تعذّر تحميل التفاصيل."); return; }
        NSMutableArray *ss = [NSMutableArray array];
        for (NSDictionary *s in ([j[@"seasons"] isKindOfClass:NSArray.class] ? j[@"seasons"] : @[])) {
            if (![s isKindOfClass:NSDictionary.class]) continue;
            NSInteger n = [s[@"season_number"] integerValue];
            if (n <= 0) continue;
            [ss addObject:@{@"id": [NSString stringWithFormat:@"%@:%ld", jwid, (long)n], @"n": @(n), @"title": TS(s[@"name"]) ?: @"", @"eps": @([s[@"episode_count"] integerValue])}];
        }
        if (ss.count && !t.seasons) t.seasons = ss.count;
        done(t, ss, nil);
    }];
}
- (NSArray *)parseEpisodes:(NSArray *)eps show:(NSString *)jwid season:(NSInteger)sn {
    NSMutableArray *o = [NSMutableArray array];
    for (NSDictionary *e in ([eps isKindOfClass:NSArray.class] ? eps : @[])) {
        if (![e isKindOfClass:NSDictionary.class]) continue;
        NSInteger n = [e[@"episode_number"] integerValue], s = [e[@"season_number"] integerValue] ?: sn;
        if (!n || s <= 0) continue;
        NSMutableDictionary *m = [NSMutableDictionary dictionary];
        m[@"id"] = [NSString stringWithFormat:@"%@:%ld:%ld", jwid, (long)s, (long)n];
        m[@"s"] = @(s); m[@"n"] = @(n); m[@"season"] = [NSString stringWithFormat:@"%@:%ld", jwid, (long)s];
        m[@"title"] = TS(e[@"name"]) ?: @"";
        if (TS(e[@"overview"])) m[@"desc"] = e[@"overview"];
        if (TS(e[@"air_date"])) m[@"date"] = e[@"air_date"];
        if ([e[@"runtime"] integerValue]) { m[@"rt"] = @([e[@"runtime"] integerValue]); m[@"runtime"] = m[@"rt"]; }
        [o addObject:m];
    }
    return o;
}
// حلقات موسم واحد لصفحة العمل (بالإنجليزي وبالعربي إن وُجد)
- (void)episodes:(NSString *)seasonId done:(void (^)(NSArray<NSDictionary *> *, NSString *))done {
    NSArray *p = [seasonId componentsSeparatedByString:@":"];
    if (p.count != 3) { done(nil, @"تعذّر تحميل الحلقات."); return; }
    NSString *jwid = [NSString stringWithFormat:@"%@:%@", p[0], p[1]];
    NSInteger sn = [p[2] integerValue];
    NSString *path = [NSString stringWithFormat:@"/tv/%@/season/%ld", p[1], (long)sn];
    __block id en = nil, ar = nil; __block NSString *e1 = nil; __block NSInteger pending = 2;
    void (^fin)(void) = ^{
        NSArray *eps = [self parseEpisodes:en[@"episodes"] show:jwid season:sn];
        if (!eps.count) { done(nil, e1 ?: @"لا توجد معلومات عن الحلقات."); return; }
        NSMutableDictionary *arByN = [NSMutableDictionary dictionary];
        for (NSDictionary *e in ([ar[@"episodes"] isKindOfClass:NSArray.class] ? ar[@"episodes"] : @[])) if ([e isKindOfClass:NSDictionary.class] && hasArabic(TS(e[@"overview"]))) arByN[@([e[@"episode_number"] integerValue])] = e[@"overview"];
        NSMutableArray *o = [NSMutableArray array];
        for (NSDictionary *e in eps) { NSMutableDictionary *m = [e mutableCopy]; if (arByN[e[@"n"]]) m[@"descAr"] = arByN[e[@"n"]]; [o addObject:m]; }
        done(o, nil);
    };
    [MNNet.shared getNow:MNTMDBURL(path, @{@"language": @"en-US"}) maxAge:[self age:6 * 3600] done:^(id j, NSString *err) { en = j; e1 = err; if (--pending == 0) fin(); }];
    [MNNet.shared getNow:MNTMDBURL(path, @{@"language": @"ar"}) maxAge:[self age:24 * 3600] done:^(id j, NSString *err) { ar = j; if (--pending == 0) fin(); }];
}
// كل حلقات المسلسل لمتابعة التقدم: طلب للمواسم ثم طلب لكل 20 موسماً
- (void)showEpisodes:(NSString *)jwid done:(void (^)(NSArray<NSDictionary *> *, NSString *))done { [self showEpisodes:jwid low:NO done:done]; }
- (void)showEpisodes:(NSString *)jwid low:(BOOL)low done:(void (^)(NSArray<NSDictionary *> *, NSString *))done {
    if (![MNKindOf(jwid) isEqualToString:@"tv"]) { done(nil, @"تعذّر تحميل الحلقات."); return; }
    NSString *idn = MNTMDBId(jwid);
    [MNNet.shared get:[self enrichURL:jwid] maxAge:[self age:6 * 3600] low:low done:^(id base, NSString *err) {
        NSMutableArray *nums = [NSMutableArray array];
        for (NSDictionary *s in ([base[@"seasons"] isKindOfClass:NSArray.class] ? base[@"seasons"] : @[])) if ([s isKindOfClass:NSDictionary.class] && [s[@"season_number"] integerValue] > 0) [nums addObject:@([s[@"season_number"] integerValue])];
        if (!nums.count) { done(nil, err ?: @"تعذّر تحميل الحلقات."); return; }
        NSMutableArray *chunks = [NSMutableArray array];
        for (NSUInteger i = 0; i < nums.count; i += 20) [chunks addObject:[nums subarrayWithRange:NSMakeRange(i, MIN(20, nums.count - i))]];
        NSMutableArray *all = [NSMutableArray array];
        __block NSInteger pending = chunks.count; __block BOOL failed = NO;
        for (NSArray *chunk in chunks) {
            NSMutableArray *app = [NSMutableArray array]; for (NSNumber *n in chunk) [app addObject:[NSString stringWithFormat:@"season/%@", n]];
            [MNNet.shared get:MNTMDBURL([NSString stringWithFormat:@"/tv/%@", idn], @{@"language": @"en-US", @"append_to_response": [app componentsJoinedByString:@","]}) maxAge:[self age:3 * 3600] low:low done:^(id j, NSString *e2) {
                if (!j) failed = YES;
                for (NSNumber *n in chunk) {
                    NSDictionary *s = [j[[NSString stringWithFormat:@"season/%@", n]] isKindOfClass:NSDictionary.class] ? j[[NSString stringWithFormat:@"season/%@", n]] : nil;
                    [all addObjectsFromArray:[self parseEpisodes:s[@"episodes"] show:jwid season:n.integerValue]];
                }
                if (--pending) return;
                if (failed || !all.count) { done(nil, e2 ?: @"تعذّر تحميل الحلقات."); return; }
                [all sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { NSComparisonResult r = [a[@"s"] compare:b[@"s"]]; return r != NSOrderedSame ? r : [a[@"n"] compare:b[@"n"]]; }];
                [MNStore.shared setEpisodes:all of:jwid];
                done(all, nil);
            }];
        }
    }];
}

#pragma mark تحديث المفضلة والتنبيهات
- (void)refreshShows:(BOOL)force done:(void (^)(void))done {
    MNStore *st = MNStore.shared;
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    if (self.refreshing) { if (done) done(); return; }
    NSMutableArray *shows = [NSMutableArray array];
    NSMutableSet *ids = [NSMutableSet set];
    NSDictionary *failed = [ud dictionaryForKey:@"mn_epsTry3"] ?: @{};
    double now = NSDate.date.timeIntervalSince1970;
    for (MNTitle *t in [[st list:NO] arrayByAddingObjectsFromArray:[st list:YES]]) {
        if (!t.isShow || !MNKindOf(t.jwid) || [ids containsObject:t.jwid]) continue;
        if (!force && [st episodesAge:t.jwid] < 12 * 3600) continue;
        if (!force && now - [failed[t.jwid] doubleValue] < 2 * 3600) continue;
        [ids addObject:t.jwid]; [shows addObject:t];
    }
    [shows sortUsingComparator:^NSComparisonResult(MNTitle *a, MNTitle *b) { return [@([st episodesAge:b.jwid]) compare:@([st episodesAge:a.jwid])]; }];
    BOOL more = shows.count > 25;
    if (more) [shows removeObjectsInRange:NSMakeRange(25, shows.count - 25)];
    if (!shows.count) { [self scheduleReminders]; if (done) done(); return; }
    self.refreshing = YES;
    __block NSInteger pending = shows.count, okCount = 0;
    for (MNTitle *t in shows) {
        [self showEpisodes:t.jwid low:YES done:^(NSArray *eps, NSString *err) {
            if (eps) okCount++;
            else { NSMutableDictionary *f = [[ud dictionaryForKey:@"mn_epsTry3"] mutableCopy] ?: [NSMutableDictionary dictionary]; f[t.jwid] = @(NSDate.date.timeIntervalSince1970); [ud setObject:f forKey:@"mn_epsTry3"]; }
            if (--pending) return;
            self.refreshing = NO;
            [self scheduleReminders];
            [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
            if (done) done();
            if (more && okCount) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self refreshShows:NO done:nil]; });
        }];
    }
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
                // تذكير قبل النزول بيومين وبيوم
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
            // تذكير قبل أن يغادر عمل في مفضّلتي منصتي (إذا عرفنا تاريخ المغادرة)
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
    c.title = MNT(@"منصّاتي"); c.body = MNT(body); c.sound = UNNotificationSound.defaultSound; c.userInfo = @{@"jwid": jwid};
    UNNotificationTrigger *tr = when ? [UNCalendarNotificationTrigger triggerWithDateMatchingComponents:when repeats:NO] : nil;
    [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:[UNNotificationRequest requestWithIdentifier:ident content:c trigger:tr] withCompletionHandler:nil];
}

// فحص الجديد لقائمتي: موسم جديد، حلقة جديدة، صار متاحاً على منصتي
- (void)checkUpdates:(void (^)(NSInteger))done {
    MNStore *st = MNStore.shared;
    NSMutableArray *items = [NSMutableArray array];
    for (MNTitle *t in [st list:NO]) if (MNKindOf(t.jwid)) [items addObject:t];
    if (!items.count) { if (done) done(0); return; }
    __block NSInteger pending = items.count, found = 0;
    for (MNTitle *old in items) {
        [MNNet.shared get:[self enrichURL:old.jwid] maxAge:2 * 3600 low:YES done:^(id j, NSString *err) {
            MNTitle *t = MNTitleFromTMDB(j, MNKindOf(old.jwid));
            if (t && [t.jwid isEqualToString:old.jwid] && st.state[@"list"][old.jwid]) {
                NSDictionary *tr = st.track[old.jwid] ?: @{};
                NSInteger oldSeasons = [tr[@"seasons"] integerValue], oldEps = [tr[@"lastEps"] integerValue];
                NSArray *oldAvail = [tr[@"avail"] isKindOfClass:NSArray.class] ? tr[@"avail"] : @[];
                NSDictionary *last = nil;
                for (NSDictionary *s in ([j[@"seasons"] isKindOfClass:NSArray.class] ? j[@"seasons"] : @[])) if ([s isKindOfClass:NSDictionary.class] && [s[@"season_number"] integerValue] > 0) last = s;
                NSInteger lastEps = [last[@"episode_count"] integerValue];
                NSString *msg = nil;
                BOOL started = [st started:old.jwid];   // ما بدأته يُتابَع حلقةً حلقة في تحديث الحلقات
                if (t.isShow && oldSeasons && t.seasons > oldSeasons && !started) msg = [NSString stringWithFormat:@"نزل الموسم %ld من «%@»", (long)t.seasons, t.title];
                else if (t.isShow && oldEps && lastEps > oldEps && t.seasons == oldSeasons && !started) msg = [NSString stringWithFormat:@"حلقة جديدة من «%@» — الحلقة %ld", t.title, (long)lastEps];
                NSMutableArray *nowAvail = [NSMutableArray array];
                for (MNOffer *o in t.myOffers) [nowAvail addObject:o.pkg];
                if (!msg && tr[@"avail"] && !oldAvail.count && nowAvail.count) {
                    NSDictionary *p = [st packageInfo:nowAvail.firstObject];
                    msg = [NSString stringWithFormat:@"«%@» صار متاحاً على %@", t.title, p[@"name"] ? MNPlatformName(p[@"name"]) : @"منصتك"];
                }
                st.track[old.jwid] = @{@"seasons": @(t.seasons), @"avail": nowAvail, @"lastEps": @(lastEps), @"status": TS(j[@"status"]) ?: @""};
                // نحدّث بيانات العمل المحفوظة ونبقي ما عرفناه من روابط وتواريخ مغادرة
                MNTitle *keep = [MNTitle fromDict:st.state[@"list"][old.jwid]];
                for (MNOffer *o in t.offers) for (MNOffer *k in keep.offers) if ([k.pkg isEqualToString:o.pkg] && [k.type isEqualToString:o.type]) { o.url = k.url; o.availableTo = k.availableTo; o.arabicSubs = k.arabicSubs; o.arabicAudio = k.arabicAudio; }
                if (!t.descAr) t.descAr = keep.descAr;
                NSMutableDictionary *d = [t.dict mutableCopy];
                d[@"added"] = st.state[@"list"][old.jwid][@"added"] ?: @(NSDate.date.timeIntervalSince1970);
                st.state[@"list"][old.jwid] = d;
                if (msg) {
                    found++;
                    [st markNew:old.jwid text:msg];
                    if (st.notify) [self notify:msg id:[@"new-" stringByAppendingString:old.jwid] jwid:old.jwid at:nil];
                }
            }
            if (--pending) return;
            [st save];
            NSInteger before = [st.state[@"isNew"] count];
            [self refreshShows:NO done:^{
                NSInteger extra = MAX(0, (NSInteger)[st.state[@"isNew"] count] - before);
                [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
                if (done) done(found + extra);
            }];
        }];
    }
}

#pragma mark الممثلون والإعلان والبحث برقم آي إم دي بي
- (void)cast:(NSString *)jwid done:(void (^)(NSArray<NSDictionary *> *))done {
    [self fullDetailsJSON:jwid done:^(NSDictionary *j, NSString *err) {
        NSMutableArray *o = [NSMutableArray array];
        for (NSDictionary *c in ([j[@"credits"][@"cast"] isKindOfClass:NSArray.class] ? j[@"credits"][@"cast"] : @[])) {
            if (![c isKindOfClass:NSDictionary.class] || !TS(c[@"id"])) continue;
            NSMutableDictionary *p = [NSMutableDictionary dictionary];
            p[@"id"] = [@"p" stringByAppendingString:TS(c[@"id"])]; p[@"name"] = TS(c[@"name"]) ?: @"";
            if (tmImg(c[@"profile_path"], @"w185")) p[@"photo"] = tmImg(c[@"profile_path"], @"w185");
            if (TS(c[@"character"])) p[@"role"] = c[@"character"];
            [o addObject:p];
            if (o.count >= 30) break;
        }
        done(o);
    }];
}
- (void)trailer:(MNTitle *)t done:(void (^)(NSString *))done {
    NSString *search = [NSString stringWithFormat:@"https://www.youtube.com/results?search_query=%@", [[NSString stringWithFormat:@"%@ %ld official trailer", t.title, (long)t.year] stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]];
    [self fullDetailsJSON:t.jwid done:^(NSDictionary *j, NSString *err) {
        NSArray *v = [j[@"videos"][@"results"] isKindOfClass:NSArray.class] ? j[@"videos"][@"results"] : @[];
        for (NSString *want in @[@"Trailer", @"Teaser"]) for (NSDictionary *x in v)
            if ([x isKindOfClass:NSDictionary.class] && [x[@"site"] isEqual:@"YouTube"] && [x[@"type"] isEqual:want] && TS(x[@"key"])) { done([@"https://www.youtube.com/watch?v=" stringByAppendingString:x[@"key"]]); return; }
        done(search);
    }];
}
- (void)findIMDb:(NSString *)tt kind:(NSString *)kind done:(void (^)(MNTitle *))done {
    if (![tt hasPrefix:@"tt"]) { done(nil); return; }
    [MNNet.shared get:MNTMDBURL([NSString stringWithFormat:@"/find/%@", tt], @{@"external_source": @"imdb_id", @"language": @"en-US"}) maxAge:30 * 86400 low:NO done:^(id j, NSString *err) {
        NSArray *mv = [j[@"movie_results"] isKindOfClass:NSArray.class] ? j[@"movie_results"] : @[], *tv = [j[@"tv_results"] isKindOfClass:NSArray.class] ? j[@"tv_results"] : @[];
        NSArray *order = [kind isEqualToString:@"tv"] ? @[@[tv, @"tv"], @[mv, @"movie"]] : @[@[mv, @"movie"], @[tv, @"tv"]];
        for (NSArray *o in order) { MNTitle *t = MNTitleFromTMDB([o[0] firstObject], o[1]); if (t) { imdbMap()[t.jwid] = tt; saveImdbMapSoon(); t.imdbId = tt; done(t); return; } }
        done(nil);
    }];
}
// أعمال الممثل
- (void)person:(NSString *)pid done:(void (^)(NSArray<MNTitle *> *, NSString *))done {
    NSString *n = [pid hasPrefix:@"p"] ? [pid substringFromIndex:1] : pid;
    [MNNet.shared get:MNTMDBURL([NSString stringWithFormat:@"/person/%@/combined_credits", n], @{@"language": @"en-US"}) maxAge:7 * 86400 low:NO done:^(id j, NSString *err) {
        NSArray *cast = [j[@"cast"] isKindOfClass:NSArray.class] ? j[@"cast"] : nil;
        if (!cast) { done(nil, @"تعذّر تحميل أعمال الممثل الآن."); return; }
        NSMutableArray *o = [NSMutableArray array]; NSMutableSet *seen = [NSMutableSet set];
        for (NSDictionary *c in cast) {
            MNTitle *t = MNTitleFromTMDB(c, nil);
            if (!t || [seen containsObject:t.jwid]) continue;
            // نستبعد البرامج الحوارية والأخبار التي ظهر فيها ضيفاً
            NSArray *g = [c[@"genre_ids"] isKindOfClass:NSArray.class] ? c[@"genre_ids"] : @[];
            if ([g containsObject:@10767] || [g containsObject:@10763]) continue;
            [seen addObject:t.jwid]; [o addObject:t];
        }
        [o sortUsingComparator:^NSComparisonResult(MNTitle *a, MNTitle *b) { return [@(b.pop) compare:@(a.pop)]; }];
        NSArray *top = [o subarrayWithRange:NSMakeRange(0, MIN(120, o.count))];
        [self enrich:top low:NO done:^{ done(top, nil); }];   // لتظهر تقييمات آي إم دي بي
    }];
}
- (void)findPerson:(NSString *)name done:(void (^)(NSString *pid, NSString *photo))done {
    [MNNet.shared get:MNTMDBURL(@"/search/person", @{@"query": name ?: @"", @"language": @"en-US"}) maxAge:7 * 86400 low:NO done:^(id j, NSString *err) {
        NSDictionary *p = [j[@"results"] isKindOfClass:NSArray.class] ? [j[@"results"] firstObject] : nil;
        if (![p isKindOfClass:NSDictionary.class] || !TS(p[@"id"])) { done(nil, nil); return; }
        done([@"p" stringByAppendingString:TS(p[@"id"])], tmImg(p[@"profile_path"], @"w342"));
    }];
}
@end

@implementation MNTitle (Fill)
- (void)absorb:(MNTitle *)x {
    if (!self.title.length && x.title.length) self.title = x.title;   // 3.6: أعمال الجوائز تبدأ برقم فقط
    if (!self.year) self.year = x.year;
    if (!self.pop) self.pop = x.pop;
    if (!self.vote) self.vote = x.vote;
    if (!self.descAr) self.descAr = x.descAr;
    if (x.imdbId) self.imdbId = x.imdbId;
    if (x.age) self.age = x.age;
    if (x.runtime) self.runtime = x.runtime;
    if (x.seasons) self.seasons = x.seasons;
    if (x.genres.count) self.genres = x.genres;
    if (x.origin.count) self.origin = x.origin;
    if (x.released) self.released = x.released;
    if (!self.descEn) self.descEn = x.descEn;
    if (!self.poster) self.poster = x.poster;
    if (!self.backdrop) self.backdrop = x.backdrop;
    if (x.full) { self.offers = x.offers; self.full = YES; }
}
@end
