#import "MN.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#pragma mark - مصادر إضافية

static NSURLSession *xs(void) {
    static NSURLSession *s; static dispatch_once_t o;
    dispatch_once(&o, ^{ NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration; c.timeoutIntervalForRequest = 25; s = [NSURLSession sessionWithConfiguration:c]; });
    return s;
}
static NSString *SS(id v) { return [v isKindOfClass:NSString.class] && [v length] ? v : nil; }
// صور آي إم دي بي بحجم مناسب
static NSString *imdbImg(NSString *u, int w) {
    if (!u.length) return nil;
    NSRange r = [u rangeOfString:@"._V1_" options:NSBackwardsSearch];
    if (r.location == NSNotFound) return u;
    return [[u substringToIndex:r.location] stringByAppendingFormat:@"._V1_QL80_UX%d_.jpg", w];
}

static void imdbGQL(NSString *q, void (^done)(NSDictionary *data)) {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://caching.graphql.imdb.com/"]];
    r.HTTPMethod = @"POST";
    [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [r setValue:@"imdb-web-next" forHTTPHeaderField:@"x-imdb-client-name"];
    [r setValue:@"en-US" forHTTPHeaderField:@"x-imdb-user-language"];
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{@"query": q} options:0 error:nil];
    [[xs() dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *res, NSError *e) {
        NSDictionary *j = d ? MNStripNulls([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
        NSDictionary *data = [j isKindOfClass:NSDictionary.class] && [j[@"data"] isKindOfClass:NSDictionary.class] ? j[@"data"] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ done(data); });
    }] resume];
}
static void getJSON(NSString *url, void (^done)(id j)) {
    NSURL *u = [NSURL URLWithString:url];
    if (!u) { done(nil); return; }
    [[xs() dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        id j = d ? MNStripNulls([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ done(j); });
    }] resume];
}

@implementation MNExtra
+ (void)cast:(NSString *)imdbId done:(void (^)(NSArray<NSDictionary *> *))done {
    if (!imdbId.length) { done(@[]); return; }
    NSString *q = [NSString stringWithFormat:@"{ title(id: \"%@\") { credits(first: 30, filter: {categories: [\"actor\", \"actress\"]}) { edges { node { name { id nameText { text } primaryImage { url } } ... on Cast { characters { name } } } } } } }", imdbId];
    imdbGQL(q, ^(NSDictionary *data) {
        NSArray *edges = [data[@"title"][@"credits"][@"edges"] isKindOfClass:NSArray.class] ? data[@"title"][@"credits"][@"edges"] : nil;
        NSMutableArray *out = [NSMutableArray array];
        for (NSDictionary *e in edges) {
            NSDictionary *n = [e isKindOfClass:NSDictionary.class] ? e[@"node"] : nil;
            NSDictionary *nm = [n[@"name"] isKindOfClass:NSDictionary.class] ? n[@"name"] : nil;
            if (!SS(nm[@"id"])) continue;
            NSMutableDictionary *p = [NSMutableDictionary dictionary];
            p[@"id"] = nm[@"id"]; p[@"name"] = SS(nm[@"nameText"][@"text"]) ?: @"";
            if (SS(nm[@"primaryImage"][@"url"])) p[@"photo"] = imdbImg(nm[@"primaryImage"][@"url"], 240);
            NSArray *ch = [n[@"characters"] isKindOfClass:NSArray.class] ? n[@"characters"] : @[];
            if ([ch.firstObject isKindOfClass:NSDictionary.class] && SS(ch.firstObject[@"name"])) p[@"role"] = ch.firstObject[@"name"];
            [out addObject:p];
        }
        if (out.count) { done(out); return; }
        // بديل: أسماء الممثلين من مصدر ثانٍ
        getJSON([NSString stringWithFormat:@"https://v3-cinemeta.strem.io/meta/movie/%@.json", imdbId], ^(id j) {
            NSArray *cast = [j[@"meta"][@"cast"] isKindOfClass:NSArray.class] ? j[@"meta"][@"cast"] : nil;
            void (^fin)(NSArray *) = ^(NSArray *names) {
                NSMutableArray *o = [NSMutableArray array];
                for (NSString *n in names) if ([n isKindOfClass:NSString.class]) [o addObject:@{@"name": n}];
                done(o);
            };
            if (cast.count) { fin(cast); return; }
            getJSON([NSString stringWithFormat:@"https://v3-cinemeta.strem.io/meta/series/%@.json", imdbId], ^(id j2) {
                fin([j2[@"meta"][@"cast"] isKindOfClass:NSArray.class] ? j2[@"meta"][@"cast"] : @[]);
            });
        });
    });
}

// معرّف الممثل وصورته من اسمه
+ (void)findPerson:(NSString *)name done:(void (^)(NSString *nm, NSString *photo))done {
    NSString *clean = [[name.lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet] componentsJoinedByString:@"_"];
    NSString *first = clean.length ? [clean substringToIndex:1] : @"a";
    getJSON([NSString stringWithFormat:@"https://v3.sg.media-imdb.com/suggestion/%@/%@.json", first, [clean stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet]], ^(id j) {
        for (NSDictionary *d in ([j[@"d"] isKindOfClass:NSArray.class] ? j[@"d"] : @[])) {
            if ([d isKindOfClass:NSDictionary.class] && [SS(d[@"id"]) hasPrefix:@"nm"]) { done(d[@"id"], imdbImg(SS(d[@"i"][@"imageUrl"]), 300)); return; }
        }
        done(nil, nil);
    });
}

+ (void)filmography:(NSString *)nm done:(void (^)(NSArray<NSDictionary *> *, NSString *))done {
    NSString *q = [NSString stringWithFormat:@"{ name(id: \"%@\") { credits(first: 250, filter: {categories: [\"actor\", \"actress\"]}) { edges { node { title { id titleText { text } releaseYear { year } ratingsSummary { aggregateRating voteCount } primaryImage { url } titleType { id } } } } } } }", nm];
    imdbGQL(q, ^(NSDictionary *data) {
        NSArray *edges = [data[@"name"][@"credits"][@"edges"] isKindOfClass:NSArray.class] ? data[@"name"][@"credits"][@"edges"] : nil;
        if (!edges) { done(nil, @"تعذّر تحميل أعمال الممثل الآن."); return; }
        NSMutableArray *out = [NSMutableArray array]; NSMutableSet *seen = [NSMutableSet set];
        NSSet *ok = [NSSet setWithArray:@[@"movie", @"tvSeries", @"tvMiniSeries", @"tvMovie"]];
        for (NSDictionary *e in edges) {
            NSDictionary *t = [e isKindOfClass:NSDictionary.class] && [e[@"node"] isKindOfClass:NSDictionary.class] ? e[@"node"][@"title"] : nil;
            if (![t isKindOfClass:NSDictionary.class] || !SS(t[@"id"]) || [seen containsObject:t[@"id"]]) continue;
            NSString *type = SS(t[@"titleType"][@"id"]);
            if (type && ![ok containsObject:type]) continue;
            [seen addObject:t[@"id"]];
            NSMutableDictionary *m = [NSMutableDictionary dictionary];
            m[@"imdb"] = t[@"id"]; m[@"title"] = SS(t[@"titleText"][@"text"]) ?: @"";
            m[@"year"] = @([t[@"releaseYear"][@"year"] integerValue]);
            NSDictionary *rs = [t[@"ratingsSummary"] isKindOfClass:NSDictionary.class] ? t[@"ratingsSummary"] : @{};
            m[@"rating"] = @([rs[@"aggregateRating"] doubleValue]); m[@"votes"] = @([rs[@"voteCount"] integerValue]);
            if (SS(t[@"primaryImage"][@"url"])) m[@"poster"] = imdbImg(t[@"primaryImage"][@"url"], 400);
            m[@"show"] = @([type hasPrefix:@"tvS"] || [type isEqualToString:@"tvMiniSeries"]);
            [out addObject:m];
        }
        done(out, nil);
    });
}

+ (void)trailer:(MNTitle *)t done:(void (^)(NSString *))done {
    NSString *search = [NSString stringWithFormat:@"https://www.youtube.com/results?search_query=%@", [[NSString stringWithFormat:@"%@ %ld official trailer", t.title, (long)t.year] stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]];
    if (!t.imdbId) { done(search); return; }
    getJSON([NSString stringWithFormat:@"https://v3-cinemeta.strem.io/meta/%@/%@.json", t.isShow ? @"series" : @"movie", t.imdbId], ^(id j) {
        NSArray *tr = [j[@"meta"][@"trailers"] isKindOfClass:NSArray.class] ? j[@"meta"][@"trailers"] : @[];
        for (NSDictionary *x in tr) if ([x isKindOfClass:NSDictionary.class] && SS(x[@"source"])) { done([@"https://www.youtube.com/watch?v=" stringByAppendingString:x[@"source"]]); return; }
        done(search);
    });
}

// عمل من آي إم دي بي ← نفس العمل في مصدر المنصات
+ (void)resolve:(MNTitle *)t done:(void (^)(MNTitle *found))done {
    MNQuery *q = [MNQuery new];
    q.search = t.title; q.allPlatforms = YES; q.type = t.isShow ? 2 : 1;
    [MNAPI.shared titles:q offset:0 count:12 done:^(NSArray<MNTitle *> *items, NSString *err) {
        MNTitle *hit = nil;
        NSString *want = [t.jwid hasPrefix:@"imdb:"] ? [t.jwid substringFromIndex:5] : t.imdbId;
        for (MNTitle *x in items) if (want && [x.imdbId isEqualToString:want]) { hit = x; break; }
        if (!hit) for (MNTitle *x in items) if (t.year && labs(x.year - t.year) <= 1 && [x.title.lowercaseString isEqualToString:t.title.lowercaseString]) { hit = x; break; }
        done(hit);
    }];
}
+ (void)openIMDbTitle:(NSDictionary *)item from:(UIViewController *)vc {
    MNTitle *t = [MNTitle new];
    t.jwid = [@"imdb:" stringByAppendingString:item[@"imdb"]]; t.imdbId = item[@"imdb"]; t.title = item[@"title"]; t.year = [item[@"year"] integerValue];
    t.kind = [item[@"show"] boolValue] ? @"SHOW" : @"MOVIE"; t.poster = item[@"poster"]; t.imdb = [item[@"rating"] doubleValue];
    [vc.navigationController pushViewController:[[MNDetailVC alloc] initWithTitle:t] animated:YES];
}
@end

#pragma mark - صفحة الممثل

@interface MNPersonVC ()
@property (nonatomic, copy) NSString *name, *nm, *photo;
@property (nonatomic, strong) NSArray<NSDictionary *> *all;
@property (nonatomic, strong) MNGridVC *grid;
@property (nonatomic, strong) UIImageView *face;
@property (nonatomic, strong) UILabel *nameLabel, *countLabel;
@property (nonatomic, strong) UISegmentedControl *sort, *type;
@property (nonatomic, strong) UIActivityIndicatorView *spin;
@end

@implementation MNPersonVC
- (instancetype)initWithName:(NSString *)name imdbId:(NSString *)nm photo:(NSString *)photo {
    if ((self = [super init])) { _name = name; _nm = nm; _photo = photo; self.title = name; }
    return self;
}
- (UISegmentedControl *)seg:(NSArray *)items {
    UISegmentedControl *s = [[UISegmentedControl alloc] initWithItems:items];
    s.selectedSegmentIndex = 0; s.selectedSegmentTintColor = MNAccent;
    [s setTitleTextAttributes:@{NSFontAttributeName: MNFont(13, UIFontWeightSemibold), NSForegroundColorAttributeName: UIColor.whiteColor} forState:UIControlStateNormal];
    [s addTarget:self action:@selector(apply) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:s];
    return s;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MNBg;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.face = [UIImageView new]; self.face.layer.cornerRadius = 40; self.face.clipsToBounds = YES; self.face.contentMode = UIViewContentModeScaleAspectFill; self.face.backgroundColor = MNCard2;
    [self.view addSubview:self.face];
    self.nameLabel = [UILabel new]; self.nameLabel.font = MNFont(22, UIFontWeightHeavy); self.nameLabel.textColor = UIColor.whiteColor; self.nameLabel.text = self.name; self.nameLabel.numberOfLines = 2;
    [self.view addSubview:self.nameLabel];
    self.countLabel = [UILabel new]; self.countLabel.font = MNFont(13, UIFontWeightRegular); self.countLabel.textColor = MNDim;
    [self.view addSubview:self.countLabel];
    self.sort = [self seg:@[@"الأحدث", @"الأعلى تقييماً", @"الأقدم"]];
    self.type = [self seg:@[@"الكل", @"أفلام", @"مسلسلات"]];
    self.grid = [[MNGridVC alloc] initWithItems:@[] title:nil];
    [self addChildViewController:self.grid]; [self.view addSubview:self.grid.view]; [self.grid didMoveToParentViewController:self];
    self.spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge]; self.spin.color = UIColor.whiteColor;
    [self.view addSubview:self.spin]; [self.spin startAnimating];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"safari"] style:UIBarButtonItemStylePlain target:self action:@selector(openIMDb)];
    if (self.photo) MNImage(self.face, self.photo, 80);
    if (self.nm) [self load];
    else [MNExtra findPerson:self.name done:^(NSString *nm, NSString *photo) {
        self.nm = nm; if (!self.photo && photo) { self.photo = photo; MNImage(self.face, photo, 80); }
        if (nm) [self load]; else { [self.spin stopAnimating]; self.grid.emptyText = @"لم نجد أعمال هذا الممثل."; [self.grid setItems:@[]]; }
    }];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, top = self.view.safeAreaInsets.top + 10;
    self.face.frame = CGRectMake(w - 16 - 80, top, 80, 80);
    self.nameLabel.frame = CGRectMake(16, top + 10, w - 32 - 92, 56);
    self.nameLabel.textAlignment = NSTextAlignmentRight;
    self.countLabel.frame = CGRectMake(16, top + 62, w - 32 - 92, 18);
    self.countLabel.textAlignment = NSTextAlignmentRight;
    top += 92;
    self.sort.frame = CGRectMake(16, top, w - 32, 32); top += 40;
    self.type.frame = CGRectMake(16, top, w - 32, 32); top += 40;
    self.grid.view.frame = CGRectMake(0, top, w, self.view.bounds.size.height - top);
    self.spin.center = CGPointMake(w / 2, top + 120);
}
- (void)load {
    [MNExtra filmography:self.nm done:^(NSArray *titles, NSString *err) {
        [self.spin stopAnimating];
        self.all = titles ?: @[];
        if (!titles) self.grid.emptyText = err;
        [self apply];
    }];
}
- (void)apply {
    NSInteger ty = self.type.selectedSegmentIndex, so = self.sort.selectedSegmentIndex;
    NSMutableArray *f = [NSMutableArray array];
    for (NSDictionary *d in self.all) {
        BOOL show = [d[@"show"] boolValue];
        if ((ty == 1 && show) || (ty == 2 && !show)) continue;
        [f addObject:d];
    }
    [f sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        if (so == 1) {
            // الأعلى تقييماً مع تقديم الأعمال ذات التقييمات الكثيرة
            BOOL ra = [a[@"votes"] integerValue] >= 1000, rb = [b[@"votes"] integerValue] >= 1000;
            if (ra != rb) return ra ? NSOrderedAscending : NSOrderedDescending;
            return [b[@"rating"] compare:a[@"rating"]];
        }
        NSInteger ya = [a[@"year"] integerValue] ?: 9999, yb = [b[@"year"] integerValue] ?: 9999;
        return so == 2 ? (ya < yb ? NSOrderedAscending : ya > yb ? NSOrderedDescending : NSOrderedSame) : (ya > yb ? NSOrderedAscending : ya < yb ? NSOrderedDescending : NSOrderedSame);
    }];
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *d in f) {
        MNTitle *t = [MNTitle new];
        t.jwid = [@"imdb:" stringByAppendingString:d[@"imdb"]]; t.imdbId = d[@"imdb"]; t.title = d[@"title"]; t.year = [d[@"year"] integerValue];
        t.kind = [d[@"show"] boolValue] ? @"SHOW" : @"MOVIE"; t.poster = d[@"poster"]; t.imdb = [d[@"rating"] doubleValue]; t.votes = [d[@"votes"] integerValue];
        if (t.year > [NSCalendar.currentCalendar component:NSCalendarUnitYear fromDate:NSDate.date] || !t.year) t.note = t.year ? [NSString stringWithFormat:@"%ld · قادم", (long)t.year] : @"قادم";
        [items addObject:t];
    }
    self.countLabel.text = self.all.count ? MNCount(items.count, @"title") : nil;
    if (!items.count && !self.grid.emptyText) self.grid.emptyText = @"لا توجد أعمال بهذا الاختيار.";
    [self.grid setItems:items];
}
- (void)openIMDb {
    MNOpenURL(self.nm ? [NSString stringWithFormat:@"https://www.imdb.com/name/%@/", self.nm] : [@"https://www.imdb.com/find/?q=" stringByAppendingString:[self.name stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]]);
}
@end

#pragma mark - إحصائياتي

@interface MNStatsVC ()
@end

@implementation MNStatsVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"إحصائياتي";
    self.view.backgroundColor = MNBg;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    NSDictionary *s = MNStore.shared.stats;
    UIScrollView *sc = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    sc.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:sc];
    UIStackView *st = [UIStackView new]; st.axis = UILayoutConstraintAxisVertical; st.spacing = 14; st.translatesAutoresizingMaskIntoConstraints = NO;
    [sc addSubview:st];
    [NSLayoutConstraint activateConstraints:@[[st.topAnchor constraintEqualToAnchor:sc.contentLayoutGuide.topAnchor constant:16], [st.bottomAnchor constraintEqualToAnchor:sc.contentLayoutGuide.bottomAnchor constant:-30],
        [st.leadingAnchor constraintEqualToAnchor:sc.frameLayoutGuide.leadingAnchor constant:16], [st.trailingAnchor constraintEqualToAnchor:sc.frameLayoutGuide.trailingAnchor constant:-16]]];
    NSString *(^hours)(double) = ^NSString *(double m) {
        if (m < 60) return [NSString stringWithFormat:@"%.0f دقيقة", m];
        return [NSString stringWithFormat:@"%.0f ساعة", round(m / 60)];
    };
    [st addArrangedSubview:[self header:@"هذا الشهر"]];
    [st addArrangedSubview:[self row:@[@[hours([s[@"monthMinutes"] doubleValue]), @"وقت المشاهدة"], @[@([s[@"monthEps"] integerValue]).stringValue, @"حلقة"], @[@([s[@"monthMovies"] integerValue]).stringValue, @"فيلم"]]]];
    [st addArrangedSubview:[self header:@"منذ بدأت"]];
    [st addArrangedSubview:[self row:@[@[hours([s[@"minutes"] doubleValue]), @"وقت المشاهدة"], @[@([s[@"eps"] integerValue]).stringValue, @"حلقة"], @[@([s[@"movies"] integerValue]).stringValue, @"فيلم"]]]];
    NSArray *g = s[@"genres"];
    if (g.count) {
        [st addArrangedSubview:[self header:@"أكثر ما تشاهده"]];
        double maxW = [s[@"genreW"][g.firstObject] doubleValue];
        for (NSString *code in [g subarrayWithRange:NSMakeRange(0, MIN(6, g.count))]) [st addArrangedSubview:[self bar:MNGenreName(code) value:[s[@"genreW"][code] doubleValue] / MAX(1, maxW)]];
    }
    NSArray *p = s[@"platforms"];
    if (p.count) {
        [st addArrangedSubview:[self header:@"أكثر منصة"]];
        double maxW = [s[@"platW"][p.firstObject] doubleValue];
        for (NSString *n in p) [st addArrangedSubview:[self bar:n value:[s[@"platW"][n] doubleValue] / MAX(1, maxW)]];
    }
    UILabel *note = [UILabel new]; note.numberOfLines = 0; note.font = MNFont(12, UIFontWeightRegular); note.textColor = MNDim;
    note.text = @"الوقت محسوب من الحلقات التي علّمتها والأفلام التي علّمتها كمشاهَدة.";
    [st addArrangedSubview:note];
}
- (UILabel *)header:(NSString *)t { UILabel *l = [UILabel new]; l.text = t; l.font = MNFont(19, UIFontWeightBold); l.textColor = UIColor.whiteColor; return l; }
- (UIView *)row:(NSArray<NSArray *> *)cells {
    UIStackView *h = [UIStackView new]; h.spacing = 10; h.distribution = UIStackViewDistributionFillEqually;
    for (NSArray *c in cells) {
        UIView *b = [UIView new]; b.backgroundColor = MNCard; b.layer.cornerRadius = 14;
        UILabel *v = [UILabel new]; v.text = c[0]; v.font = MNFont(22, UIFontWeightHeavy); v.textColor = UIColor.whiteColor; v.textAlignment = NSTextAlignmentCenter; v.adjustsFontSizeToFitWidth = YES; v.minimumScaleFactor = 0.6;
        UILabel *k = [UILabel new]; k.text = c[1]; k.font = MNFont(12, UIFontWeightMedium); k.textColor = MNDim; k.textAlignment = NSTextAlignmentCenter;
        v.translatesAutoresizingMaskIntoConstraints = NO; k.translatesAutoresizingMaskIntoConstraints = NO;
        [b addSubview:v]; [b addSubview:k];
        [NSLayoutConstraint activateConstraints:@[[b.heightAnchor constraintEqualToConstant:82], [v.topAnchor constraintEqualToAnchor:b.topAnchor constant:14], [v.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:6], [v.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-6],
            [k.topAnchor constraintEqualToAnchor:v.bottomAnchor constant:6], [k.leadingAnchor constraintEqualToAnchor:b.leadingAnchor], [k.trailingAnchor constraintEqualToAnchor:b.trailingAnchor]]];
        [h addArrangedSubview:b];
    }
    return h;
}
- (UIView *)bar:(NSString *)name value:(double)v {
    UIView *row = [UIView new];
    UILabel *l = [UILabel new]; l.text = name; l.font = MNFont(14, UIFontWeightSemibold); l.textColor = UIColor.whiteColor; l.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *track = [UIView new]; track.backgroundColor = MNCard2; track.layer.cornerRadius = 5; track.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *fill = [UIView new]; fill.backgroundColor = MNAccent; fill.layer.cornerRadius = 5; fill.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:l]; [row addSubview:track]; [track addSubview:fill];
    [NSLayoutConstraint activateConstraints:@[[row.heightAnchor constraintEqualToConstant:30],
        [l.leadingAnchor constraintEqualToAnchor:row.leadingAnchor], [l.centerYAnchor constraintEqualToAnchor:row.centerYAnchor], [l.widthAnchor constraintEqualToConstant:110],
        [track.leadingAnchor constraintEqualToAnchor:l.trailingAnchor constant:8], [track.trailingAnchor constraintEqualToAnchor:row.trailingAnchor], [track.centerYAnchor constraintEqualToAnchor:row.centerYAnchor], [track.heightAnchor constraintEqualToConstant:10],
        [fill.leadingAnchor constraintEqualToAnchor:track.leadingAnchor], [fill.topAnchor constraintEqualToAnchor:track.topAnchor], [fill.bottomAnchor constraintEqualToAnchor:track.bottomAnchor],
        [fill.widthAnchor constraintEqualToAnchor:track.widthAnchor multiplier:MAX(0.03, MIN(1, v))]]];
    return row;
}
@end

#pragma mark - استيراد سجل نتفليكس

@interface MNImportVC ()
@property (nonatomic, copy) NSString *csv;
@property (nonatomic, strong) UILabel *status, *detail;
@property (nonatomic, strong) UIProgressView *bar;
@property (nonatomic, strong) UIButton *doneBtn;
@property (nonatomic, strong) NSMutableArray *jobs;   // {kind, title, eps:[{season, ep}]}
@property (nonatomic) NSInteger index, matchedShows, matchedEps, matchedMovies, missed;
@property (nonatomic) BOOL cancelled;
@end

@implementation MNImportVC
- (instancetype)initWithCSV:(NSString *)csv { if ((self = [super init])) { _csv = csv; } return self; }

// قراءة ملف بصيغة الجدول مع علامات التنصيص
static NSArray<NSArray<NSString *> *> *parseCSV(NSString *s) {
    NSMutableArray *rows = [NSMutableArray array]; NSMutableArray *row = [NSMutableArray array]; NSMutableString *f = [NSMutableString string];
    BOOL q = NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (q) {
            if (c == '"') { if (i + 1 < s.length && [s characterAtIndex:i + 1] == '"') { [f appendString:@"\""]; i++; } else q = NO; }
            else [f appendFormat:@"%C", c];
        } else if (c == '"') q = YES;
        else if (c == ',') { [row addObject:[f copy]]; [f setString:@""]; }
        else if (c == '\n' || c == '\r') {
            if (c == '\r' && i + 1 < s.length && [s characterAtIndex:i + 1] == '\n') i++;
            [row addObject:[f copy]]; [f setString:@""];
            if (row.count > 1 || [row.firstObject length]) [rows addObject:row];
            row = [NSMutableArray array];
        } else [f appendFormat:@"%C", c];
    }
    if (f.length || row.count) { [row addObject:[f copy]]; [rows addObject:row]; }
    return rows;
}
static NSString *norm(NSString *s) {
    NSString *l = [[s lowercaseString] stringByFoldingWithOptions:NSDiacriticInsensitiveSearch locale:nil];
    return [[l componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet] componentsJoinedByString:@""];
}
static NSInteger firstNumber(NSString *s) {
    NSMutableString *m = [NSMutableString string]; BOOL in = NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c >= 0x0660 && c <= 0x0669) c = '0' + c - 0x0660;
        if (c >= '0' && c <= '9') { [m appendFormat:@"%C", c]; in = YES; } else if (in) break;
    }
    return m.integerValue;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"استيراد سجل نتفليكس";
    self.view.backgroundColor = MNBg;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"إيقاف" style:UIBarButtonItemStylePlain target:self action:@selector(stop)];
    self.status = [UILabel new]; self.status.font = MNFont(18, UIFontWeightBold); self.status.textColor = UIColor.whiteColor; self.status.numberOfLines = 0; self.status.textAlignment = NSTextAlignmentCenter;
    self.detail = [UILabel new]; self.detail.font = MNFont(14, UIFontWeightRegular); self.detail.textColor = MNDim; self.detail.numberOfLines = 0; self.detail.textAlignment = NSTextAlignmentCenter;
    self.bar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault]; self.bar.progressTintColor = MNAccent;
    self.doneBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.doneBtn setTitle:@"تم" forState:UIControlStateNormal]; self.doneBtn.titleLabel.font = MNFont(17, UIFontWeightBold);
    self.doneBtn.backgroundColor = MNAccent; [self.doneBtn setTitleColor:UIColor.whiteColor forState:UIControlStateNormal]; self.doneBtn.layer.cornerRadius = 14; self.doneBtn.hidden = YES;
    [self.doneBtn addTarget:self action:@selector(stop) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[self.status, self.detail, self.bar, self.doneBtn]) [self.view addSubview:v];
    [self prepare];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, y = self.view.bounds.size.height / 2 - 120;
    self.status.frame = CGRectMake(24, y, w - 48, 60);
    self.bar.frame = CGRectMake(32, y + 76, w - 64, 6);
    self.detail.frame = CGRectMake(24, y + 96, w - 48, 110);
    self.doneBtn.frame = CGRectMake(w / 2 - 100, y + 220, 200, 50);
}

- (void)prepare {
    NSArray *rows = parseCSV(self.csv ?: @"");
    if (rows.count < 2) { [self finish:@"الملف فارغ أو ليس سجل مشاهدات نتفليكس."]; return; }
    NSInteger col = 0;
    NSArray *head = rows.firstObject;
    for (NSInteger i = 0; i < (NSInteger)head.count; i++) if ([[head[i] lowercaseString] containsString:@"title"] || [head[i] containsString:@"العنوان"]) { col = i; break; }
    NSMutableDictionary *shows = [NSMutableDictionary dictionary]; NSMutableOrderedSet *movies = [NSMutableOrderedSet orderedSet];
    for (NSArray *r in [rows subarrayWithRange:NSMakeRange(1, rows.count - 1)]) {
        if (col >= (NSInteger)r.count) continue;
        NSString *t = [r[col] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!t.length) continue;
        NSArray *parts = [t componentsSeparatedByString:@": "];
        if (parts.count >= 3) {
            // مسلسل: الاسم: الموسم: اسم الحلقة
            NSString *show = parts[0];
            NSInteger season = firstNumber(parts[1]);
            NSString *ep = [[parts subarrayWithRange:NSMakeRange(2, parts.count - 2)] componentsJoinedByString:@": "];
            if (!shows[show]) shows[show] = [NSMutableArray array];
            [shows[show] addObject:@{@"season": @(season), @"ep": ep, @"seasonText": parts[1]}];
        } else [movies addObject:t];
    }
    self.jobs = [NSMutableArray array];
    for (NSString *s in shows) [self.jobs addObject:@{@"kind": @"show", @"title": s, @"eps": shows[s]}];
    for (NSString *m in movies) [self.jobs addObject:@{@"kind": @"movie", @"title": m}];
    if (!self.jobs.count) { [self finish:@"لم نجد عناوين في الملف."]; return; }
    self.status.text = [NSString stringWithFormat:@"جاري مطابقة %@…", MNCount(self.jobs.count, @"title")];
    [self next];
}

- (void)next {
    if (self.cancelled) return;
    if (self.index >= (NSInteger)self.jobs.count) {
        [self finish:[NSString stringWithFormat:@"تم الاستيراد ✓\n%@، %@، %@", MNCount(self.matchedShows, @"series"), MNCount(self.matchedEps, @"episode"), MNCount(self.matchedMovies, @"movie")]];
        if (self.missed) self.detail.text = [NSString stringWithFormat:@"%@ لم نجد لها مطابقة، غالباً لأنها لم تعد موجودة على المنصات.", MNCount(self.missed, @"title")];
        return;
    }
    NSDictionary *job = self.jobs[self.index];
    self.bar.progress = (float)self.index / self.jobs.count;
    self.detail.text = job[@"title"];
    BOOL show = [job[@"kind"] isEqualToString:@"show"];
    MNQuery *q = [MNQuery new]; q.search = job[@"title"]; q.allPlatforms = YES; q.type = show ? 2 : 1;
    [MNAPI.shared titles:q offset:0 count:5 done:^(NSArray<MNTitle *> *items, NSString *err) {
        if (self.cancelled) return;
        MNTitle *hit = nil;
        for (MNTitle *t in items) if ([norm(t.title) isEqualToString:norm(job[@"title"])]) { hit = t; break; }
        if (!hit) hit = items.firstObject;
        if (!hit) { self.missed++; self.index++; [self next]; return; }
        if (!show) {
            if (![MNStore.shared watched:hit.jwid]) [MNStore.shared setWatched:YES title:hit];
            self.matchedMovies++; self.index++; [self next]; return;
        }
        [MNAPI.shared showEpisodes:hit.jwid low:YES done:^(NSArray *eps, NSString *e2) {
            if (self.cancelled) return;
            NSInteger got = 0;
            for (NSDictionary *w in job[@"eps"]) {
                NSString *want = norm(w[@"ep"]); NSInteger s = [w[@"season"] integerValue];
                NSDictionary *match = nil;
                for (NSDictionary *e in eps) {
                    if (s && [e[@"s"] integerValue] != s) continue;
                    NSString *et = norm(e[@"title"] ?: @"");
                    if (et.length && ([et isEqualToString:want] || (want.length > 5 && ([et containsString:want] || [want containsString:et])))) { match = e; break; }
                }
                // «الحلقة ٣» بدون اسم: نطابق بالرقم
                if (!match) { NSInteger n = firstNumber(w[@"ep"]); if (n && ([w[@"ep"] hasPrefix:@"Episode"] || [w[@"ep"] hasPrefix:@"الحلقة"])) for (NSDictionary *e in eps) if ((!s || [e[@"s"] integerValue] == s) && [e[@"n"] integerValue] == n) { match = e; break; } }
                if (match && ![MNStore.shared episodeSeen:match[@"id"]]) { [MNStore.shared setEpisode:match[@"id"] seen:YES show:hit]; got++; }
                else if (match) got++;
            }
            if (got) { self.matchedShows++; self.matchedEps += got; } else self.missed++;
            self.index++; [self next];
        }];
    }];
}
- (void)finish:(NSString *)msg {
    self.status.text = msg; self.bar.progress = 1; self.doneBtn.hidden = NO;
    self.navigationItem.rightBarButtonItem = nil;
    [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
}
- (void)stop { self.cancelled = YES; [self.navigationController dismissViewControllerAnimated:YES completion:nil]; }
@end
