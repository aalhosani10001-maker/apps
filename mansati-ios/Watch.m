// فتح العمل في تطبيق المنصة. الرابط المباشر يأتي من المصدر القديم بطلب واحد فقط عند الحاجة
// (عند فتح صفحة العمل أو ضغط «شاهد»)، فلا يمكن أن يسبب حجباً. لو تعذّر: بحث المنصة عن اسم العمل
#import "MN.h"

static NSString *const kJW = @"https://apis.justwatch.com/graphql";
static NSDictionary *jwHeaders(void) {
    return @{@"User-Agent": @"Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
             @"Origin": @"https://www.justwatch.com", @"Referer": @"https://www.justwatch.com/"};
}
static NSString *norm(NSString *s) {
    NSString *l = [s.lowercaseString stringByReplacingOccurrencesOfString:@"+" withString:@"plus"];
    return [[l componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet] componentsJoinedByString:@""];
}
static void jwGQL(NSString *q, NSDictionary *vars, double maxAge, void (^done)(NSDictionary *data)) {
    NSData *body = [NSJSONSerialization dataWithJSONObject:@{@"query": q, @"variables": vars} options:NSJSONWritingSortedKeys error:nil];
    [MNNet.shared request:kJW body:body headers:jwHeaders() maxAge:maxAge low:NO done:^(id j, NSString *err) {
        done([j isKindOfClass:NSDictionary.class] && [j[@"data"] isKindOfClass:NSDictionary.class] ? j[@"data"] : nil);
    }];
}

@implementation MNWatch
// منصات المصدر القديم مرة كل شهر، لنعرف رمز كل منصة عنده
+ (void)packages:(void (^)(NSArray *pk))done {
    jwGQL(@"query P($country: Country!) { packages(country: $country, platform: WEB, includeAddons: true) { shortName clearName technicalName } }", @{@"country": MNStore.shared.country ?: @"AE"}, 30 * 86400, ^(NSDictionary *d) {
        done([d[@"packages"] isKindOfClass:NSArray.class] ? d[@"packages"] : @[]);
    });
}
+ (NSString *)jwCodeFor:(NSString *)providerName in:(NSArray *)pk {
    NSString *want = norm(providerName);
    if (!want.length) return nil;
    for (NSDictionary *p in pk) if ([p isKindOfClass:NSDictionary.class] && ([norm(p[@"clearName"]) isEqualToString:want] || [norm(p[@"technicalName"]) isEqualToString:want])) return p[@"shortName"];
    for (NSDictionary *p in pk) if ([p isKindOfClass:NSDictionary.class]) { NSString *n = norm(p[@"clearName"]); if (n.length > 3 && ([n hasPrefix:want] || [want hasPrefix:n])) return p[@"shortName"]; }
    return nil;
}

// يجلب من المصدر القديم: الرابط المباشر لكل منصة، تاريخ المغادرة، والترجمة/الدبلجة العربية
+ (void)enrich:(MNTitle *)t done:(void (^)(BOOL changed))done {
    if (!t.offers.count || !t.title.length) { done(NO); return; }
    [self packages:^(NSArray *pk) {
        NSString *q = @"query S($country: Country!, $lang: Language!, $filter: TitleFilter) { popularTitles(country: $country, first: 6, filter: $filter) { edges { node { id objectType content(country: $country, language: $lang) { title originalReleaseYear externalIds { imdbId } } offers(country: $country, platform: WEB) { monetizationType standardWebURL availableTo subtitleLanguages audioLanguages package { shortName clearName } } } } } }";
        NSDictionary *f = @{@"searchQuery": t.title, @"objectTypes": @[t.isShow ? @"SHOW" : @"MOVIE"], @"includeTitlesWithoutUrl": @YES};
        jwGQL(q, @{@"country": MNStore.shared.country ?: @"AE", @"lang": @"en", @"filter": f}, 12 * 3600, ^(NSDictionary *d) {
            NSArray *edges = [d[@"popularTitles"][@"edges"] isKindOfClass:NSArray.class] ? d[@"popularTitles"][@"edges"] : @[];
            NSDictionary *hit = nil;
            for (NSDictionary *e in edges) {   // المطابقة برقم آي إم دي بي أولاً ثم بالاسم والسنة
                NSDictionary *n = [e isKindOfClass:NSDictionary.class] ? e[@"node"] : nil;
                NSString *tt = [n[@"content"][@"externalIds"] isKindOfClass:NSDictionary.class] ? n[@"content"][@"externalIds"][@"imdbId"] : nil;
                if (t.imdbId && [tt isEqual:t.imdbId]) { hit = n; break; }
            }
            if (!hit) for (NSDictionary *e in edges) {
                NSDictionary *n = [e isKindOfClass:NSDictionary.class] ? e[@"node"] : nil;
                NSString *tl = n[@"content"][@"title"];
                if ([tl isKindOfClass:NSString.class] && [norm(tl) isEqualToString:norm(t.title)] && labs([n[@"content"][@"originalReleaseYear"] integerValue] - t.year) <= 1) { hit = n; break; }
            }
            NSArray *offers = [hit[@"offers"] isKindOfClass:NSArray.class] ? hit[@"offers"] : @[];
            BOOL changed = NO;
            for (MNOffer *o in t.offers) {
                NSString *code = [self jwCodeFor:o.name in:pk];
                if (!code) continue;
                NSDictionary *best = nil;
                for (NSDictionary *x in offers) {
                    if (![x isKindOfClass:NSDictionary.class] || ![x[@"package"][@"shortName"] isEqual:code] || ![x[@"standardWebURL"] isKindOfClass:NSString.class]) continue;
                    if (!best || [x[@"monetizationType"] isEqual:o.type]) best = x;
                }
                if (!best) continue;
                o.url = best[@"standardWebURL"];
                o.availableTo = [best[@"availableTo"] isKindOfClass:NSString.class] ? best[@"availableTo"] : nil;
                NSArray *subs = [best[@"subtitleLanguages"] isKindOfClass:NSArray.class] ? best[@"subtitleLanguages"] : @[];
                NSArray *aud = [best[@"audioLanguages"] isKindOfClass:NSArray.class] ? best[@"audioLanguages"] : @[];
                o.arabicSubs = [subs containsObject:@"ar"]; o.arabicAudio = [aud containsObject:@"ar"];
                changed = YES;
            }
            if (changed) [MNStore.shared updateStored:t];   // نحفظ الروابط والتواريخ مع العمل إذا كان في قائمتي
            done(changed);
        });
    }];
}

// بديل مضمون: صفحة بحث المنصة عن اسم العمل، أو صفحة المنصات في القاعدة الرسمية
+ (NSString *)fallbackFor:(MNTitle *)t offer:(MNOffer *)o {
    NSString *q = [t.title stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet] ?: @"";
    NSString *n = norm(o.name);
    if ([n hasPrefix:@"netflix"]) return [@"https://www.netflix.com/search?q=" stringByAppendingString:q];
    if ([n containsString:@"primevideo"] || [n hasPrefix:@"amazon"]) return [@"https://www.primevideo.com/search/?phrase=" stringByAppendingString:q];
    if ([n hasPrefix:@"appletv"]) return [@"https://tv.apple.com/search?term=" stringByAppendingString:q];
    if ([n hasPrefix:@"youtube"]) return [@"https://www.youtube.com/results?search_query=" stringByAppendingString:q];
    NSString *k = MNKindOf(t.jwid), *idn = MNTMDBId(t.jwid);
    if (k && idn) return [NSString stringWithFormat:@"https://www.themoviedb.org/%@/%@/watch?locale=%@", k, idn, MNStore.shared.country ?: @"AE"];
    return [@"https://www.google.com/search?q=" stringByAppendingString:[[NSString stringWithFormat:@"%@ %@", t.title, o.name] stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]];
}
+ (void)open:(MNTitle *)t offer:(MNOffer *)o {
    if (!o) return;
    if (o.url) { MNOpenURL(o.url); return; }
    [self enrich:t done:^(BOOL changed) {
        MNOffer *x = nil;
        for (MNOffer *y in t.offers) if ([y.pkg isEqualToString:o.pkg] && y.url) { x = y; break; }
        MNOpenURL(x.url ?: [self fallbackFor:t offer:o]);
    }];
}
@end
