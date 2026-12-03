// نقل قائمتي من أرقام المصدر القديم إلى أرقام القاعدة الرسمية، عن طريق رقم آي إم دي بي لكل عمل.
// يحفظ نسخة كاملة من البيانات القديمة قبل أي تغيير، ويعمل تلقائياً كلما وُجدت أعمال بالأرقام القديمة
// (مثلاً بعد استرجاع نسخة احتياطية قديمة)
#import "MN.h"

static BOOL gRunning;
static NSMutableArray *gWaiters;
// أعمال حاولنا نقلها ولم نجد لها مطابقة: لا نعيد المحاولة قبل يوم (حتى لا يتكرر النقل بلا نهاية)
static BOOL recentlyFailed(NSString *k) { return NSDate.date.timeIntervalSince1970 - [[NSUserDefaults.standardUserDefaults dictionaryForKey:@"mn_migFailed"][k] doubleValue] < 86400; }

static BOOL isOld(NSString *k) { return [k isKindOfClass:NSString.class] && k.length && ![k containsString:@":"]; }

@implementation MNMigrate
+ (BOOL)needed {
    MNStore *st = MNStore.shared;
    for (NSString *b in @[@"list", @"watched", @"rated"]) {
        NSDictionary *d = [st.state[b] isKindOfClass:NSDictionary.class] ? st.state[b] : @{};
        for (NSString *k in d) if (isOld(k) && !recentlyFailed(k)) return YES;
    }
    for (NSString *p in st.platforms) if ([p rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location != NSNotFound) return YES;
    return NO;
}

// المنصات المختارة: رموز المصدر القديم ← أرقام القاعدة الرسمية بالاسم
+ (NSArray *)mapPlatforms:(NSArray *)codes old:(NSDictionary *)oldPkgs {
    NSMutableArray *o = [NSMutableArray array];
    for (NSString *c in codes) {
        if ([c rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location == NSNotFound) { if (![o containsObject:c]) [o addObject:c]; continue; }
        NSString *name = [oldPkgs[c][@"name"] lowercaseString];
        if (!name) continue;
        NSString *n1 = [[name componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet] componentsJoinedByString:@""];
        NSDictionary *hit = nil;
        for (NSDictionary *p in MNAPI.shared.allPackages) if ([[p[@"name"] lowercaseString] isEqualToString:name]) { hit = p; break; }
        if (!hit) for (NSDictionary *p in MNAPI.shared.allPackages) { NSString *t = p[@"tech"]; if (t.length > 3 && ([t hasPrefix:n1] || [n1 hasPrefix:t])) { hit = p; break; } }
        if (hit && ![o containsObject:hit[@"shortName"]]) [o addObject:hit[@"shortName"]];
    }
    return o;
}

+ (void)runIfNeeded:(void (^)(BOOL changed))done {
    if (gRunning) { if (done) [gWaiters addObject:[done copy]]; return; }
    if (![self needed]) { if (done) done(NO); return; }
    if (!MNAPI.shared.allPackages.count) {   // نحتاج قائمة المنصات الجديدة أولاً
        [MNAPI.shared loadPackages:^(NSString *err) { if (err) { if (done) done(NO); } else [self runIfNeeded:done]; }];
        return;
    }
    gRunning = YES;
    gWaiters = [NSMutableArray array];
    if (done) [gWaiters addObject:[done copy]];
    MNStore *st = MNStore.shared;
    // نسخة كاملة من البيانات القديمة (للاحتياط)
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *bk = [docs stringByAppendingPathComponent:@"mansati-before-3.0.json"];
    if (![NSFileManager.defaultManager fileExistsAtPath:bk]) [[NSJSONSerialization dataWithJSONObject:st.state options:0 error:nil] writeToFile:bk atomically:YES];

    // كل الأعمال بالأرقام القديمة مع بياناتها المحفوظة
    NSMutableDictionary *olds = [NSMutableDictionary dictionary];
    for (NSString *b in @[@"rated", @"watched", @"list"]) {
        NSDictionary *d = [st.state[b] isKindOfClass:NSDictionary.class] ? st.state[b] : @{};
        for (NSString *k in d) if (isOld(k) && [d[k] isKindOfClass:NSDictionary.class]) olds[k] = d[k];
    }
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    __block NSInteger pending = olds.count;
    void (^finish)(void) = ^{
        [self apply:map];
        NSMutableDictionary *failed = [[NSUserDefaults.standardUserDefaults dictionaryForKey:@"mn_migFailed"] mutableCopy] ?: [NSMutableDictionary dictionary];
        for (NSString *k in olds) if (!map[k]) failed[k] = @(NSDate.date.timeIntervalSince1970);
        [NSUserDefaults.standardUserDefaults setObject:failed forKey:@"mn_migFailed"];
        gRunning = NO;
        NSDictionary *oldPkgs = [st.state[@"pkgCache"] isKindOfClass:NSDictionary.class] ? st.state[@"pkgCache"] : @{};
        NSArray *pl = [self mapPlatforms:st.platforms old:oldPkgs];
        NSArray *vp = [self mapPlatforms:st.viewPlatforms ?: @[] old:oldPkgs];
        st.state[@"vplat"] = vp;
        st.platforms = pl.count ? pl : [MNAPI.shared defaultPlatforms];
        [st cachePackages:MNAPI.shared.allPackages];
        [st save];
        [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
        [NSNotificationCenter.defaultCenter postNotificationName:MNViewChanged object:nil];
        // نجيب المنصات والحلقات من المصدر الجديد مباشرة
        [MNAPI.shared checkUpdates:nil];
        NSArray *w = gWaiters; gWaiters = nil;
        for (void (^cb)(BOOL) in w) cb(YES);
    };
    if (!pending) { finish(); return; }
    for (NSString *k in olds) {
        NSDictionary *d = olds[k];
        BOOL show = [d[@"kind"] isEqual:@"SHOW"];
        void (^got)(MNTitle *) = ^(MNTitle *t) { if (t) map[k] = t; if (--pending == 0) finish(); };
        NSString *tt = d[@"imdbId"];
        if ([tt isKindOfClass:NSString.class] && [tt hasPrefix:@"tt"]) {
            [MNAPI.shared findIMDb:tt kind:show ? @"tv" : @"movie" done:^(MNTitle *t) {
                if (t) { got(t); return; }
                [self search:d show:show done:got];
            }];
        } else [self search:d show:show done:got];
    }
}
// بدون رقم آي إم دي بي: بالاسم والسنة
+ (void)search:(NSDictionary *)d show:(BOOL)show done:(void (^)(MNTitle *))done {
    NSString *title = d[@"title"];
    if (![title isKindOfClass:NSString.class] || !title.length) { done(nil); return; }
    NSMutableDictionary *p = [@{@"query": title, @"language": @"en-US"} mutableCopy];
    if ([d[@"year"] integerValue]) p[show ? @"first_air_date_year" : @"year"] = d[@"year"];
    [MNNet.shared get:MNTMDBURL(show ? @"/search/tv" : @"/search/movie", p) maxAge:30 * 86400 low:NO done:^(id j, NSString *err) {
        NSDictionary *r = [j[@"results"] isKindOfClass:NSArray.class] ? [j[@"results"] firstObject] : nil;
        done(MNTitleFromTMDB(r, show ? @"tv" : @"movie"));
    }];
}

+ (void)apply:(NSDictionary<NSString *, MNTitle *> *)map {
    MNStore *st = MNStore.shared;
    NSMutableDictionary *state = st.state;
    // علامات الحلقات: الحلقة القديمة ← (الموسم، الحلقة) ← رقم الحلقة الجديد
    NSMutableDictionary *epMap = [NSMutableDictionary dictionary];
    NSDictionary *cache = [state[@"epsCache"] isKindOfClass:NSDictionary.class] ? state[@"epsCache"] : @{};
    for (NSString *old in map) {
        NSArray *eps = [cache[old] isKindOfClass:NSDictionary.class] && [cache[old][@"eps"] isKindOfClass:NSArray.class] ? cache[old][@"eps"] : @[];
        for (NSDictionary *e in eps) {
            if (![e isKindOfClass:NSDictionary.class] || !e[@"id"] || ![e[@"s"] integerValue] || ![e[@"n"] integerValue]) continue;
            epMap[e[@"id"]] = [NSString stringWithFormat:@"%@:%@:%@", map[old].jwid, e[@"s"], e[@"n"]];
        }
    }
    for (NSString *bucket in @[@"eps", @"notified"]) {
        NSDictionary *src = [state[bucket] isKindOfClass:NSDictionary.class] ? state[bucket] : @{};
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        for (NSString *k in src) { NSString *nk = epMap[k] ?: ([k containsString:@":"] ? k : nil); if (nk) out[nk] = src[k]; }
        state[bucket] = out;
    }
    // الأعمال: ننقل كل شيء للرقم الجديد ونبقي تاريخ الإضافة واسم العمل كما عرفته
    for (NSString *bucket in @[@"list", @"watched", @"rated"]) {
        NSDictionary *src = [state[bucket] isKindOfClass:NSDictionary.class] ? state[bucket] : @{};
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        for (NSString *k in src) {
            if (!isOld(k)) { out[k] = src[k]; continue; }
            MNTitle *t = map[k];
            if (!t) { out[k] = src[k]; continue; }   // لم نجد مطابقة: يبقى كما هو ونحاول مرة أخرى لاحقاً
            NSMutableDictionary *d = [t.dict mutableCopy];
            NSDictionary *o = src[k];
            for (NSString *f in @[@"added", @"descAr"]) if (o[f] && !d[f]) d[f] = o[f];
            if (!d[@"poster"] && o[@"poster"]) d[@"poster"] = o[@"poster"];
            out[t.jwid] = d;
        }
        state[bucket] = out;
    }
    for (NSString *bucket in @[@"activity", @"ratings", @"notes", @"isNew"]) {
        NSDictionary *src = [state[bucket] isKindOfClass:NSDictionary.class] ? state[bucket] : @{};
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        for (NSString *k in src) { NSString *nk = map[k] ? map[k].jwid : k; out[nk] = src[k]; }
        state[bucket] = out;
    }
    // تُبنى من جديد من المصدر الرسمي
    state[@"track"] = [NSMutableDictionary dictionary];
    state[@"epsCache"] = [NSMutableDictionary dictionary];
    for (NSString *b in @[@"list", @"watched", @"eps", @"track", @"isNew", @"activity", @"notified", @"epsCache", @"ratings", @"notes"])
        if (![state[b] isKindOfClass:NSMutableDictionary.class]) state[b] = [state[b] mutableCopy] ?: [NSMutableDictionary dictionary];
}
@end
