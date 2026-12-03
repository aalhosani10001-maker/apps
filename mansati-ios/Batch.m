// تجميع الطلبات: بدل طلب لكل صف أو عمل أو مسلسل، طلب واحد يحمل عدة أسئلة (أسماء مستعارة)
// هذا يخفض عدد الطلبات على مصدر البيانات أكثر من عشر مرات، وهو أصل مشكلة الحجب
#import "MN.h"

static NSArray *MNChunks(NSArray *a, NSUInteger n) {
    NSMutableArray *o = [NSMutableArray array];
    for (NSUInteger i = 0; i < a.count; i += n) [o addObject:[a subarrayWithRange:NSMakeRange(i, MIN(n, a.count - i))]];
    return o;
}
static NSString *MNNiceErr(NSString *err) {
    if ([err hasPrefix:@"GQL:"]) return @"مصدر البيانات رفض الطلب.";
    return err ?: @"تعذّر التحميل";
}

@implementation MNAPI (Batch)

#pragma mark صفوف الأعمال
- (NSArray *)rowsQuery:(NSArray<MNQuery *> *)qs count:(NSInteger)count {
    NSMutableString *defs = [@"$country: Country!, $lang: Language!, $langAr: Language!, $first: Int!" mutableCopy];
    NSMutableString *body = [NSMutableString string];
    NSMutableDictionary *v = [self.vars mutableCopy];
    v[@"first"] = @(count);
    for (NSUInteger i = 0; i < qs.count; i++) {
        NSString *sort = [self sortFor:qs[i]];
        [defs appendFormat:@", $f%lu: TitleFilter", (unsigned long)i];
        v[[NSString stringWithFormat:@"f%lu", (unsigned long)i]] = [self filterFor:qs[i]];
        [body appendFormat:@" r%lu: popularTitles(country: $country, first: $first, offset: 0, filter: $f%lu, sortBy: %@, sortRandomSeed: %d) { edges { node { ...T } } }\n",
            (unsigned long)i, (unsigned long)i, sort, [sort isEqualToString:@"RANDOM"] ? (int)(NSDate.date.timeIntervalSince1970 / 3600) : 0];
    }
    return @[[NSString stringWithFormat:@"query R(%@) {\n%@}\n%@", defs, body, self.titleFragment], v];
}
- (NSArray *)rowsFrom:(NSDictionary *)data count:(NSUInteger)n {
    NSMutableArray *out = [NSMutableArray array];
    for (NSUInteger i = 0; i < n; i++) {
        NSDictionary *r = data[[NSString stringWithFormat:@"r%lu", (unsigned long)i]];
        NSArray *edges = [r isKindOfClass:NSDictionary.class] && [r[@"edges"] isKindOfClass:NSArray.class] ? r[@"edges"] : nil;
        if (!edges) { [out addObject:NSNull.null]; continue; }
        NSMutableArray *items = [NSMutableArray array];
        for (NSDictionary *e in edges) { MNTitle *t = [e isKindOfClass:NSDictionary.class] ? [MNTitle fromNode:e[@"node"]] : nil; if (t) [items addObject:t]; }
        [out addObject:items];
    }
    return out;
}
// مجموعة صفوف في طلب واحد؛ إذا رفض المصدر شرطاً نحذفه ونعيد، وإذا رفض الطلب كله نقسمه نصفين
- (void)rowsChunk:(NSArray<MNQuery *> *)qs count:(NSInteger)count maxAge:(double)maxAge attempt:(int)attempt done:(void (^)(NSArray *results, NSString *err))done {
    NSArray *qv = [self rowsQuery:qs count:count];
    [self gql:qv[0] vars:qv[1] low:NO maxAge:maxAge done:^(NSDictionary *data, NSString *err) {
        if (!data && [err hasPrefix:@"GQL:"] && attempt < 6) {
            for (MNQuery *q in qs) {
                NSString *bad = [self badFieldIn:err filter:[self filterFor:q] sort:[self sortFor:q]];
                if (bad) { [self markUnsupported:bad]; [self rowsChunk:qs count:count maxAge:maxAge attempt:attempt + 1 done:done]; return; }
            }
            if (qs.count > 1) {
                NSUInteger h = qs.count / 2;
                __block NSArray *a = nil, *b = nil; __block NSString *e1 = nil;
                void (^join)(void) = ^{ if (a && b) done([a arrayByAddingObjectsFromArray:b], e1); };
                [self rowsChunk:[qs subarrayWithRange:NSMakeRange(0, h)] count:count maxAge:maxAge attempt:attempt + 1 done:^(NSArray *r, NSString *e) { a = r; e1 = e1 ?: e; join(); }];
                [self rowsChunk:[qs subarrayWithRange:NSMakeRange(h, qs.count - h)] count:count maxAge:maxAge attempt:attempt + 1 done:^(NSArray *r, NSString *e) { b = r; e1 = e1 ?: e; join(); }];
                return;
            }
        }
        if (!data) { NSMutableArray *r = [NSMutableArray array]; for (NSUInteger i = 0; i < qs.count; i++) [r addObject:NSNull.null]; done(r, MNNiceErr(err)); return; }
        done([self rowsFrom:data count:qs.count], nil);
    }];
}
- (void)rows:(NSArray<MNQuery *> *)qs count:(NSInteger)count maxAge:(double)maxAge each:(void (^)(NSUInteger idx, NSArray<MNTitle *> *items, NSString *err))each {
    NSUInteger base = 0;
    for (NSArray *chunk in MNChunks(qs, 6)) {
        NSUInteger start = base; base += chunk.count;
        [self rowsChunk:chunk count:count maxAge:maxAge attempt:0 done:^(NSArray *results, NSString *err) {
            for (NSUInteger i = 0; i < results.count; i++) {
                id r = results[i];
                each(start + i, [r isKindOfClass:NSArray.class] ? r : nil, [r isKindOfClass:NSArray.class] ? nil : (err ?: @"تعذّر التحميل"));
            }
        }];
    }
}
- (double)peekRows:(NSArray<MNQuery *> *)qs count:(NSInteger)count each:(void (^)(NSUInteger idx, NSArray<MNTitle *> *items))each {
    double oldest = 0; NSUInteger base = 0;
    for (NSArray *chunk in MNChunks(qs, 6)) {
        NSArray *qv = [self rowsQuery:chunk count:count];
        double age = 0;
        NSDictionary *data = [self peekGQL:qv[0] vars:qv[1] age:&age];
        oldest = MAX(oldest, age);
        if (data) { NSArray *rs = [self rowsFrom:data count:chunk.count]; for (NSUInteger i = 0; i < rs.count; i++) if ([rs[i] isKindOfClass:NSArray.class]) each(base + i, rs[i]); }
        base += chunk.count;
    }
    return oldest;
}

#pragma mark تفاصيل عدة أعمال (فحص الجديد)
- (void)detailsBatch:(NSArray<NSString *> *)ids done:(void (^)(NSDictionary *got))done {
    NSMutableDictionary *got = [NSMutableDictionary dictionary];
    NSArray *chunks = MNChunks(ids, 15);
    if (!chunks.count) { done(got); return; }
    __block NSInteger pending = chunks.count;
    for (NSArray *chunk in chunks) {
        NSMutableString *defs = [@"$country: Country!, $lang: Language!, $langAr: Language!" mutableCopy];
        NSMutableString *body = [NSMutableString string];
        NSMutableDictionary *v = [self.vars mutableCopy];
        for (NSUInteger i = 0; i < chunk.count; i++) {
            [defs appendFormat:@", $i%lu: ID!", (unsigned long)i];
            v[[NSString stringWithFormat:@"i%lu", (unsigned long)i]] = chunk[i];
            [body appendFormat:@" n%lu: node(id: $i%lu) { ...T ... on Show { seasons(sortDirection: ASC) { id totalEpisodeCount content(country: $country, language: $lang) { title ... on SeasonContent { seasonNumber } } } } }\n", (unsigned long)i, (unsigned long)i];
        }
        NSString *q = [NSString stringWithFormat:@"query D(%@) {\n%@}\n%@", defs, body, self.titleFragment];
        [self gql:q vars:v low:YES maxAge:2 * 3600 done:^(NSDictionary *data, NSString *err) {
            for (NSUInteger i = 0; i < chunk.count; i++) {
                NSArray *r = [self parseDetails:data[[NSString stringWithFormat:@"n%lu", (unsigned long)i]] jwid:chunk[i]];
                if (r) got[chunk[i]] = r;
            }
            if (--pending == 0) done(got);
        }];
    }
}

#pragma mark حلقات عدة مسلسلات
- (void)episodesBatch:(NSArray<NSString *> *)ids done:(void (^)(NSDictionary *got))done {
    NSMutableDictionary *got = [NSMutableDictionary dictionary];
    NSArray *chunks = MNChunks(ids, 5);
    if (!chunks.count) { done(got); return; }
    __block NSInteger pending = chunks.count;
    for (NSArray *chunk in chunks) {
        NSMutableString *defs = [@"$country: Country!, $lang: Language!" mutableCopy];
        NSMutableString *body = [NSMutableString string];
        NSMutableDictionary *v = [@{@"country": MNStore.shared.country ?: @"AE", @"lang": @"en"} mutableCopy];
        for (NSUInteger i = 0; i < chunk.count; i++) {
            [defs appendFormat:@", $i%lu: ID!", (unsigned long)i];
            v[[NSString stringWithFormat:@"i%lu", (unsigned long)i]] = chunk[i];
            [body appendFormat:@" n%lu: node(id: $i%lu) { id %@ }\n", (unsigned long)i, (unsigned long)i, self.seasonsSelection];
        }
        NSString *q = [NSString stringWithFormat:@"query E(%@) {\n%@}", defs, body];
        [self gql:q vars:v low:YES maxAge:3600 done:^(NSDictionary *data, NSString *err) {
            for (NSUInteger i = 0; i < chunk.count; i++) {
                NSDictionary *n = data[[NSString stringWithFormat:@"n%lu", (unsigned long)i]];
                if (![n isKindOfClass:NSDictionary.class] || ![n[@"id"] isEqual:chunk[i]]) continue;   // حماية: لا نقبل حلقات مسلسل ثاني
                NSArray *eps = [self parseShowSeasons:n[@"seasons"]];
                if (!eps) continue;
                [MNStore.shared setEpisodes:eps of:chunk[i]];
                got[chunk[i]] = eps;
            }
            if (--pending == 0) done(got);
        }];
    }
}
@end
