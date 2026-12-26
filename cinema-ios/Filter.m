// الفرز والتصفية الذكية، وشاشة البحث الشامل (بالاسم والممثل والمخرج والنوع والسنة)
#import "CN.h"

#pragma mark - الإعداد المحفوظ

NSDictionary *CNFilterLoad(NSInteger tab) {
    NSString *j = [CNStore.shared setting:[NSString stringWithFormat:@"filter%ld", (long)tab]];
    NSDictionary *d = j.length ? [NSJSONSerialization JSONObjectWithData:[j dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil] : nil;
    NSMutableDictionary *f = [@{@"sort": @"added", @"asc": @NO, @"status": @"all", @"genre": @"", @"decade": @0, @"quality": @0, @"rating": @0} mutableCopy];
    if ([d isKindOfClass:NSDictionary.class]) [d enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *s) { if (![v isKindOfClass:NSNull.class]) f[k] = v; }];
    return f;
}
void CNFilterSave(NSInteger tab, NSDictionary *f) {
    NSData *d = [NSJSONSerialization dataWithJSONObject:f options:0 error:nil];
    [CNStore.shared setSetting:[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] key:[NSString stringWithFormat:@"filter%ld", (long)tab]];
}
BOOL CNFilterActive(NSDictionary *f) {
    return ![f[@"status"] isEqualToString:@"all"] || [f[@"genre"] length] || [f[@"decade"] intValue] || [f[@"quality"] intValue] || [f[@"rating"] intValue];
}
NSString *CNSortName(NSString *k) {
    NSDictionary *d = @{@"added": L(@"أضيفت مؤخراً"), @"title": L(@"الاسم"), @"year": L(@"سنة الإصدار"), @"rating": L(@"التقييم"),
                        @"runtime": L(@"المدة"), @"size": L(@"حجم الملف"), @"last": L(@"آخر مشاهدة")};
    return d[k] ?: d[@"added"];
}

#pragma mark - قيم كل عنصر (فيلم أو مسلسل)

static NSArray<CNItem *> *itemsOf(id e) { return [e isKindOfClass:CNItem.class] ? @[e] : e[@"items"]; }
static NSDictionary *metaOf(id e) { return [itemsOf(e).firstObject meta]; }
static NSString *titleOf(id e) { return [e isKindOfClass:CNItem.class] ? [e displayTitle] : e[@"title"]; }
static NSDate *addedOf(id e) { NSDate *b = NSDate.distantPast; for (CNItem *i in itemsOf(e)) if (i.added && [i.added compare:b] == NSOrderedDescending) b = i.added; return b; }
static double sizeOf(id e) { double s = 0; for (CNItem *i in itemsOf(e)) s += i.size; return s; }
// 0 لم يُشاهد، 1 جاري، 2 شوهد بالكامل
static int statusOf(id e) {
    NSArray *it = itemsOf(e); NSUInteger w = 0; BOOL p = NO;
    for (CNItem *i in it) { if (CNWatched(i)) w++; if (CNInProgress(i)) p = YES; }
    if (w == it.count && it.count) return 2;
    return (w || p) ? 1 : 0;
}

NSArray<NSString *> *CNGenresIn(NSArray *entries) {
    NSCountedSet *c = [NSCountedSet set];
    for (id e in entries) for (NSString *g in metaOf(e)[@"genres"]) if ([g isKindOfClass:NSString.class]) [c addObject:g];
    return [c.allObjects sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSUInteger x = [c countForObject:a], y = [c countForObject:b];
        return x == y ? [a compare:b] : (x > y ? NSOrderedAscending : NSOrderedDescending);
    }];
}

NSArray *CNFilterApply(NSArray *entries, NSDictionary *f) {
    NSString *st = f[@"status"], *genre = f[@"genre"];
    int decade = [f[@"decade"] intValue], quality = [f[@"quality"] intValue], rating = [f[@"rating"] intValue];
    NSMutableArray *out = [NSMutableArray array];
    for (id e in entries) {
        NSDictionary *m = metaOf(e);
        if ([st isEqualToString:@"unwatched"] && statusOf(e) != 0) continue;
        if ([st isEqualToString:@"progress"] && statusOf(e) != 1) continue;
        if ([st isEqualToString:@"watched"] && statusOf(e) != 2) continue;
        if (genre.length && ![m[@"genres"] containsObject:genre]) continue;
        int y = [m[@"year"] intValue];
        if (decade == 1 && (y == 0 || y >= 1990)) continue;
        if (decade > 1 && (y < decade || y > decade + 9)) continue;
        if (rating && [m[@"vote"] doubleValue] < rating) continue;
        if (quality) {
            BOOL ok = NO;
            for (CNItem *i in itemsOf(e)) { NSInteger r = CNResolution(i); if (quality == 480 ? (r == 480) : r == quality) ok = YES; }
            if (!ok) continue;
        }
        [out addObject:e];
    }
    NSString *k = f[@"sort"]; BOOL asc = [f[@"asc"] boolValue];
    [out sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(id a, id b) {
        NSComparisonResult r;
        if ([k isEqualToString:@"title"]) r = [titleOf(a) localizedStandardCompare:titleOf(b)];
        else if ([k isEqualToString:@"year"]) r = [@([metaOf(a)[@"year"] intValue]) compare:@([metaOf(b)[@"year"] intValue])];
        else if ([k isEqualToString:@"rating"]) r = [@([metaOf(a)[@"vote"] doubleValue]) compare:@([metaOf(b)[@"vote"] doubleValue])];
        else if ([k isEqualToString:@"runtime"]) r = [@([metaOf(a)[@"runtime"] intValue]) compare:@([metaOf(b)[@"runtime"] intValue])];
        else if ([k isEqualToString:@"size"]) r = [@(sizeOf(a)) compare:@(sizeOf(b))];
        else if ([k isEqualToString:@"last"]) r = [CNLastActivity(itemsOf(a)) compare:CNLastActivity(itemsOf(b))];
        else r = [addedOf(a) compare:addedOf(b)];
        if (r == NSOrderedSame && ![k isEqualToString:@"title"]) return [titleOf(a) localizedStandardCompare:titleOf(b)];
        // الاسم يبدأ تصاعدياً بطبيعته، والباقي تنازلياً (الأحدث والأعلى أولاً)
        BOOL natural = [k isEqualToString:@"title"] ? !asc : asc;
        return natural ? r : -r;
    }];
    return out;
}

#pragma mark - شاشة التصفية

@interface CNFilterVC ()
@property (nonatomic) NSInteger tab;
@property (nonatomic, strong) NSMutableDictionary *f;
@property (nonatomic, strong) NSArray *genres, *sections;
@property (nonatomic, copy) void (^onChange)(void);
@end

@implementation CNFilterVC
- (instancetype)initWithTab:(NSInteger)tab entries:(NSArray *)entries onChange:(void (^)(void))onChange {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        self.tab = tab; self.onChange = onChange;
        self.f = [CNFilterLoad(tab) mutableCopy];
        self.genres = CNGenresIn(entries);
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = L(@"تصفية");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:L(@"تم") style:UIBarButtonItemStyleDone target:self action:@selector(done)];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:L(@"إعادة الضبط") style:UIBarButtonItemStylePlain target:self action:@selector(reset)];
    NSMutableArray *g = [NSMutableArray arrayWithObject:@[@"", L(@"كل الأنواع")]];
    for (NSString *x in self.genres) [g addObject:@[x, CNGenre(x)]];
    self.sections = @[
        @{@"k": @"status", @"t": L(@"حالة المشاهدة"), @"o": @[@[@"all", L(@"الكل")], @[@"unwatched", L(@"لم تُشاهد")], @[@"progress", L(@"قيد المشاهدة")], @[@"watched", L(@"شوهدت")]]},
        @{@"k": @"genre", @"t": L(@"النوع"), @"o": g},
        @{@"k": @"decade", @"t": L(@"سنة الإصدار"), @"o": @[@[@0, L(@"كل السنوات")], @[@2020, @"2020+"], @[@2010, @"2010 – 2019"], @[@2000, @"2000 – 2009"], @[@1990, @"1990 – 1999"], @[@1, L(@"قبل 1990")]]},
        @{@"k": @"quality", @"t": L(@"الجودة"), @"o": @[@[@0, L(@"كل الجودات")], @[@2160, @"4K"], @[@1080, @"1080p"], @[@720, @"720p"], @[@480, L(@"جودة عادية")]]},
        @{@"k": @"rating", @"t": L(@"التقييم"), @"o": @[@[@0, L(@"كل التقييمات")], @[@6, @"★ 6+"], @[@7, @"★ 7+"], @[@8, @"★ 8+"]]},
    ];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return [self.sections[s][@"o"] count]; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return self.sections[s][@"t"]; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"c"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"c"];
    NSDictionary *s = self.sections[ip.section];
    NSArray *o = s[@"o"][ip.row];
    c.textLabel.text = o[1];
    c.textLabel.font = CNFont(15, UIFontWeightRegular);
    c.accessoryType = [[self.f[s[@"k"]] description] isEqualToString:[o[0] description]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *s = self.sections[ip.section];
    self.f[s[@"k"]] = s[@"o"][ip.row][0];
    [self save];
    [t reloadSections:[NSIndexSet indexSetWithIndex:ip.section] withRowAnimation:UITableViewRowAnimationNone];
}
- (void)save { CNFilterSave(self.tab, self.f); if (self.onChange) self.onChange(); }
- (void)reset {
    for (NSString *k in @[@"genre"]) self.f[k] = @"";
    self.f[@"status"] = @"all";
    for (NSString *k in @[@"decade", @"quality", @"rating"]) self.f[k] = @0;
    [self save]; [self.tableView reloadData];
}
- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

#pragma mark - البحث الشامل

@interface CNSearchVC () <UICollectionViewDataSource, UICollectionViewDelegate, UISearchBarDelegate>
@property (nonatomic, copy) NSString *initial;
@property (nonatomic, strong) UISearchBar *bar;
@property (nonatomic, strong) UICollectionView *cv;
@property (nonatomic, strong) NSArray *results;
@property (nonatomic, strong) UIScrollView *chips;
@property (nonatomic, strong) UILabel *empty;
@end

@implementation CNSearchVC
- (instancetype)initWithQuery:(NSString *)q { if ((self = [super init])) { self.initial = q; } return self; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = CNBg;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.bar = [UISearchBar new];
    self.bar.placeholder = L(@"فيلم، مسلسل، ممثل، مخرج، نوع، سنة");
    self.bar.searchBarStyle = UISearchBarStyleMinimal;
    self.bar.delegate = self;
    self.bar.text = self.initial;
    self.navigationItem.titleView = self.bar;

    UICollectionViewFlowLayout *fl = [UICollectionViewFlowLayout new];
    fl.minimumInteritemSpacing = 12; fl.minimumLineSpacing = 20;
    fl.sectionInset = UIEdgeInsetsMake(12, 16, 30, 16);
    self.cv = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:fl];
    self.cv.backgroundColor = CNBg; self.cv.dataSource = self; self.cv.delegate = self;
    self.cv.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.cv.alwaysBounceVertical = YES;
    [self.cv registerClass:CNPosterCell.class forCellWithReuseIdentifier:@"c"];
    self.chips = [UIScrollView new];
    self.chips.showsHorizontalScrollIndicator = NO;
    self.empty = [UILabel new];
    self.empty.font = CNFont(15, UIFontWeightRegular); self.empty.textColor = [UIColor colorWithWhite:1 alpha:0.5];
    self.empty.textAlignment = NSTextAlignmentCenter; self.empty.numberOfLines = 0;
    for (UIView *v in @[self.chips, self.cv, self.empty]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:v]; }
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.chips.topAnchor constraintEqualToAnchor:g.topAnchor constant:6],
        [self.chips.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [self.chips.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [self.chips.heightAnchor constraintEqualToConstant:38],
        [self.cv.topAnchor constraintEqualToAnchor:self.chips.bottomAnchor constant:4],
        [self.cv.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [self.cv.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [self.cv.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.empty.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [self.empty.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:30],
        [self.empty.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-30],
    ]];
    [self buildChips];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPress:)];
    [self.cv addGestureRecognizer:lp];
    [self run];
}
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; if (!self.initial.length) [self.bar becomeFirstResponder]; }

- (NSArray<CNItem *> *)library {
    NSMutableArray *a = [NSMutableArray array];
    for (CNItem *i in CNStore.shared.items) if (![CNStore.shared folderOf:i]) [a addObject:i];
    return a;
}

// اقتراحات سريعة: أكثر الأنواع في مكتبتك
- (void)buildChips {
    UIStackView *s = [UIStackView new];
    s.spacing = 8; s.translatesAutoresizingMaskIntoConstraints = NO;
    NSArray *gs = CNGenresIn([self library]);
    for (NSString *g in [gs subarrayWithRange:NSMakeRange(0, MIN(12, gs.count))]) {
        UIButtonConfiguration *c = [UIButtonConfiguration grayButtonConfiguration];
        c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        c.baseBackgroundColor = CNCard; c.baseForegroundColor = UIColor.whiteColor;
        c.attributedTitle = [[NSAttributedString alloc] initWithString:CNGenre(g) attributes:@{NSFontAttributeName: CNFont(13, UIFontWeightBold)}];
        c.contentInsets = NSDirectionalEdgeInsetsMake(7, 14, 7, 14);
        UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *_) { self.bar.text = CNGenre(g); [self.bar resignFirstResponder]; [self run]; }]];
        [s addArrangedSubview:b];
    }
    [self.chips addSubview:s];
    [NSLayoutConstraint activateConstraints:@[
        [s.leadingAnchor constraintEqualToAnchor:self.chips.contentLayoutGuide.leadingAnchor constant:16],
        [s.trailingAnchor constraintEqualToAnchor:self.chips.contentLayoutGuide.trailingAnchor constant:-16],
        [s.topAnchor constraintEqualToAnchor:self.chips.contentLayoutGuide.topAnchor],
        [s.bottomAnchor constraintEqualToAnchor:self.chips.contentLayoutGuide.bottomAnchor],
        [s.heightAnchor constraintEqualToAnchor:self.chips.frameLayoutGuide.heightAnchor],
    ]];
}

static NSString *fold(NSString *s) {
    if (!s.length) return @"";
    NSString *x = [s stringByFoldingWithOptions:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch locale:nil];
    // توحيد الهمزات والتاء المربوطة والألف المقصورة
    NSDictionary *r = @{@"أ": @"ا", @"إ": @"ا", @"آ": @"ا", @"ة": @"ه", @"ى": @"ي"};
    for (NSString *k in r) x = [x stringByReplacingOccurrencesOfString:k withString:r[k]];
    return x;
}

- (void)run {
    NSString *q = fold([self.bar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]);
    self.chips.hidden = q.length > 0;
    if (!q.length) { self.results = @[]; self.empty.text = L(@"ابحث في مكتبتك بالاسم أو الممثل أو المخرج أو النوع أو السنة."); self.empty.hidden = NO; [self.cv reloadData]; return; }
    NSMutableArray *hits = [NSMutableArray array];
    for (CNItem *i in [self library]) {
        NSDictionary *m = i.meta;
        NSMutableArray *hay = [NSMutableArray arrayWithObjects:i.displayTitle ?: @"", i.name ?: @"", m[@"original"] ?: @"", m[@"titleAr"] ?: @"", m[@"epTitle"] ?: @"", m[@"director"] ?: @"", m[@"writer"] ?: @"", nil];
        if (m[@"year"]) [hay addObject:[m[@"year"] description]];
        for (NSDictionary *c in m[@"cast"]) if ([c isKindOfClass:NSDictionary.class] && c[@"name"]) [hay addObject:c[@"name"]];
        for (NSString *g in m[@"genres"]) { [hay addObject:g]; [hay addObject:CNGenre(g)]; }
        for (NSString *h in hay) if ([fold(h) containsString:q]) { [hits addObject:i]; break; }
    }
    self.results = CNFilterApply(hits, @{@"sort": @"rating", @"asc": @NO, @"status": @"all", @"genre": @"", @"decade": @0, @"quality": @0, @"rating": @0});
    self.empty.text = L(@"لا توجد نتائج في مكتبتك.");
    self.empty.hidden = self.results.count > 0;
    [self.cv reloadData];
}
- (void)searchBar:(UISearchBar *)b textDidChange:(NSString *)t { [self run]; }
- (void)searchBarSearchButtonClicked:(UISearchBar *)b { [b resignFirstResponder]; }

- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l sizeForItemAtIndexPath:(NSIndexPath *)ip {
    CGFloat w = cv.bounds.size.width - 32;
    NSInteger cols = MAX(3, (NSInteger)floor((w + 12) / 130));
    CGFloat iw = floor((w - (cols - 1) * 12) / cols);
    return CGSizeMake(iw, iw * 1.5 + 44);
}
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return self.results.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    CNPosterCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"c" forIndexPath:ip];
    [c setItem:self.results[ip.item]];
    return c;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    [self.navigationController pushViewController:[[CNDetailVC alloc] initWithItem:self.results[ip.item]] animated:YES];
}
- (void)longPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *ip = [self.cv indexPathForItemAtPoint:[g locationInView:self.cv]];
    if (!ip) return;
    CNItemActions(self, self.results[ip.item], [self.cv cellForItemAtIndexPath:ip], nil);
}
@end
