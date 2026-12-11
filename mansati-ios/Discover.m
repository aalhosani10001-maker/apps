#import "MN.h"

static NSString *sortName(NSString *s) {
    NSDictionary *m = @{@"POPULAR": @"الأكثر شعبية", @"TRENDING": @"الرائج الآن", @"IMDB_SCORE": @"الأعلى تقييماً", @"RELEASE_YEAR": @"الأحدث", @"ALPHABETICAL": @"أبجدياً", @"RANDOM": @"عشوائي"};
    return m[s] ?: m[@"POPULAR"];
}

// نص مختصر لكل فلتر مفعّل، مع طريقة إزالته
static NSArray<NSArray *> *activeChips(MNQuery *q) {
    NSMutableArray *o = [NSMutableArray array];
    for (NSString *g in q.genres) [o addObject:@[[@"g:" stringByAppendingString:g], MNGenreName(g)]];
    for (NSString *g in q.excludeGenres) [o addObject:@[[@"x:" stringByAppendingString:g], [@"بدون " stringByAppendingString:MNGenreName(g)]]];
    for (NSString *c in q.countries) {
        NSString *n = c; for (NSArray *x in MNCountries()) if ([x[0] isEqualToString:c]) n = x[1];
        [o addObject:@[[@"c:" stringByAppendingString:c], [NSString stringWithFormat:@"%@ %@", MNFlag(c), n]]];
    }
    for (NSString *a in q.ages) for (NSArray *b in MNAgeBands()) if ([b[0] isEqualToString:a]) [o addObject:@[[@"a:" stringByAppendingString:a], b[1]]];
    if (q.yearMin || q.yearMax) {
        NSString *t = q.yearMin && q.yearMax ? (q.yearMin == q.yearMax ? @(q.yearMin).stringValue : [NSString stringWithFormat:@"%ld–%ld", (long)q.yearMin, (long)q.yearMax]) : q.yearMin ? [NSString stringWithFormat:@"من %ld", (long)q.yearMin] : [NSString stringWithFormat:@"حتى %ld", (long)q.yearMax];
        [o addObject:@[@"y:", t]];
    }
    if (q.imdbMin > 0) [o addObject:@[@"i:", [NSString stringWithFormat:@"آي إم دي بي %.1f+", q.imdbMin]]];
    return o;
}

#pragma mark - شاشة الاكتشاف والبحث

@interface MNDiscoverVC () <UISearchBarDelegate, UISearchResultsUpdating>
@property (nonatomic, strong) MNQuery *query;
@property (nonatomic, strong) MNGridVC *grid;
@property (nonatomic, strong) MNQuickBar *bar;
@property (nonatomic, strong) UIButton *filterBtn, *sortBtn;
@property (nonatomic, strong) UIScrollView *chipScroll;
@property (nonatomic, strong) MNChips *chips;
@property (nonatomic, strong) UILabel *countLabel;
@property (nonatomic, strong) UISearchController *sc;
@property (nonatomic, strong) NSTimer *debounce;
@end

@implementation MNDiscoverVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MNBg;
    self.query = [MNQuery new];
    NSData *saved = [NSUserDefaults.standardUserDefaults dataForKey:@"mn_lastq"];
    if (saved) {
        NSDictionary *d = [NSJSONSerialization JSONObjectWithData:saved options:0 error:nil];
        if ([d isKindOfClass:NSDictionary.class]) [self restore:d];
    }

    self.sc = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.sc.obscuresBackgroundDuringPresentation = NO;
    self.sc.searchResultsUpdater = self;
    self.sc.searchBar.placeholder = @"ابحث باسم الفيلم أو المسلسل";
    self.sc.searchBar.delegate = self;
    self.sc.searchBar.searchTextField.textAlignment = NSTextAlignmentRight;
    self.navigationItem.searchController = self.sc;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    // النوع والمنصات من الشريط العلوي المشترك مع الرئيسية
    self.query.type = MNStore.shared.viewType;
    self.query.packages = MNStore.shared.viewPlatforms;
    self.bar = [MNQuickBar new];
    [self.view addSubview:self.bar];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

    self.filterBtn = [self pill:@"line.3.horizontal.decrease.circle" action:@selector(openFilters)];
    self.sortBtn = [self pill:@"arrow.up.arrow.down" action:@selector(openSort)];
    [self.view addSubview:self.filterBtn];
    [self.view addSubview:self.sortBtn];

    self.chipScroll = [UIScrollView new];
    self.chipScroll.showsHorizontalScrollIndicator = NO;
    [self.view addSubview:self.chipScroll];
    self.chips = [MNChips new];
    __weak typeof(self) w = self;
    self.chips.onChange = ^{ [w removeChip]; };
    [self.chipScroll addSubview:self.chips];

    self.countLabel = [UILabel new];
    self.countLabel.font = MNFont(12, UIFontWeightMedium); self.countLabel.textColor = MNDim; self.countLabel.textAlignment = NSTextAlignmentRight;
    [self.view addSubview:self.countLabel];

    self.grid = [[MNGridVC alloc] initWithQuery:self.query title:nil];
    self.grid.onCount = ^(NSInteger n, BOOL more) {
        if ([w.countLabel.text hasPrefix:@"بحثنا عن"]) return;
        w.countLabel.text = n ? [NSString stringWithFormat:@"%@%@", more ? @"أكثر من " : @"", MNCount(n, @"title")] : nil;
    };
    [self addChildViewController:self.grid];
    [self.view addSubview:self.grid.view];
    [self.grid didMoveToParentViewController:self];
    [self refreshBar];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(viewChanged) name:MNPlatformsChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(viewChanged) name:MNViewChanged object:nil];
}
- (UIButton *)pill:(NSString *)icon action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setImage:[UIImage systemImageNamed:icon] forState:UIControlStateNormal];
    b.backgroundColor = MNCard2; b.layer.cornerRadius = 16; b.tintColor = UIColor.whiteColor;
    b.titleLabel.font = MNFont(14, UIFontWeightSemibold);
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 12);
    b.titleEdgeInsets = UIEdgeInsetsMake(0, -4, 0, 4);
    if (sel) [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, top = self.view.safeAreaInsets.top + 6;
    self.bar.frame = CGRectMake(0, top, w, MNQuickBar.height);
    top += MNQuickBar.height + 8;
    [self.filterBtn sizeToFit]; [self.sortBtn sizeToFit];
    CGFloat fw = self.filterBtn.bounds.size.width + 8, sw = self.sortBtn.bounds.size.width + 8;
    self.filterBtn.frame = CGRectMake(w - 16 - fw, top, fw, 34);
    self.sortBtn.frame = CGRectMake(16, top, sw, 34);
    top += 42;
    BOOL hasChips = self.chips.options.count > 0;
    self.chipScroll.hidden = !hasChips;
    if (hasChips) {
        // كل الأزرار في سطر واحد قابل للتمرير
        CGFloat total = 0;
        for (UIView *v in self.chips.subviews) total += [v sizeThatFits:CGSizeMake(1000, 34)].width + 8;
        total = MAX(total, w - 32);
        self.chipScroll.frame = CGRectMake(0, top, w, 34);
        self.chipScroll.contentSize = CGSizeMake(total + 32, 34);
        self.chips.frame = CGRectMake(16, 0, total, 34);
        self.chipScroll.contentOffset = CGPointMake(MAX(0, total + 32 - w), 0);
        top += 42;
    }
    self.countLabel.frame = CGRectMake(16, top - 4, w - 32, 16);
    top += 14;
    self.grid.view.frame = CGRectMake(0, top, w, self.view.bounds.size.height - top);
}

// قائمة الترتيب كورقة إجراءات (القوائم المنبثقة من النظام تقلب العربي)
- (void)openSort {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"الترتيب" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *s in @[@"POPULAR", @"TRENDING", @"IMDB_SCORE", @"RELEASE_YEAR", @"ALPHABETICAL", @"RANDOM"]) {
        BOOL on = [self.query.sort ?: @"POPULAR" isEqualToString:s];
        [a addAction:[UIAlertAction actionWithTitle:on ? [@"✓ " stringByAppendingString:sortName(s)] : sortName(s) style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { self.query.sort = s; [self apply]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.sortBtn;
    [self presentViewController:a animated:YES completion:nil];
}
- (void)refreshBar {
    NSInteger n = self.query.activeCount - (self.query.type ? 1 : 0) - self.query.packages.count;
    [self.filterBtn setTitle:n ? [NSString stringWithFormat:@" الفلاتر (%ld)", (long)n] : @" الفلاتر" forState:UIControlStateNormal];
    self.filterBtn.backgroundColor = n ? MNAccent : MNCard2;
    [self.filterBtn setTitleColor:n ? MNOnAccent : MNText forState:UIControlStateNormal]; self.filterBtn.tintColor = n ? MNOnAccent : MNText;
    [self.sortBtn setTitle:[@" " stringByAppendingString:sortName(self.query.sort)] forState:UIControlStateNormal];
    NSArray *ch = activeChips(self.query);
    NSMutableArray *opts = [NSMutableArray array];
    for (NSArray *c in ch) [opts addObject:@[c[0], [c[1] stringByAppendingString:@"  ✕"]]];
    if (ch.count > 1) [opts addObject:@[@"clear", @"مسح الكل"]];
    self.chips.multi = YES;
    [self.chips.selected removeAllObjects];
    for (NSArray *c in ch) [self.chips.selected addObject:c[0]];
    self.chips.options = opts;
    [self.view setNeedsLayout];
}

- (void)removeChip {
    // الزر الذي تغيّر هو الذي لم يعد مختاراً
    NSString *gone = nil;
    for (NSArray *c in self.chips.options) if (![self.chips.selected containsObject:c[0]]) { gone = c[0]; break; }
    if ([self.chips.selected containsObject:@"clear"] || [gone isEqualToString:@"clear"]) {
        MNQuery *q = [MNQuery new]; q.type = self.query.type; q.packages = self.query.packages; q.sort = self.query.sort; q.search = self.query.search;
        self.query = q;
    } else if (gone) {
        NSString *v = [gone substringFromIndex:2];
        unichar k = [gone characterAtIndex:0];
        MNQuery *q = self.query;
        NSMutableArray *(^minus)(NSArray *) = ^NSMutableArray *(NSArray *a) { NSMutableArray *m = [a mutableCopy]; [m removeObject:v]; return m; };
        if (k == 'p') q.packages = minus(q.packages);
        else if (k == 'g') q.genres = minus(q.genres);
        else if (k == 'x') q.excludeGenres = minus(q.excludeGenres);
        else if (k == 'c') q.countries = minus(q.countries);
        else if (k == 'a') q.ages = minus(q.ages);
        else if (k == 'y') { q.yearMin = 0; q.yearMax = 0; }
        else if (k == 'i') q.imdbMin = 0;
    }
    [self apply];
}

- (void)viewChanged {
    self.query.type = MNStore.shared.viewType;
    self.query.packages = MNStore.shared.viewPlatforms;
    [self apply];
}
- (void)apply {
    [self refreshBar];
    [self.grid reload:self.query];
    [self persist];
}
- (void)persist {
    MNQuery *q = self.query;
    NSDictionary *d = @{@"type": @(q.type), @"packages": q.packages, @"genres": q.genres, @"excludeGenres": q.excludeGenres, @"countries": q.countries, @"ages": q.ages,
                        @"yearMin": @(q.yearMin), @"yearMax": @(q.yearMax), @"imdbMin": @(q.imdbMin), @"sort": q.sort ?: @"POPULAR", @"matchAll": @(q.matchAll)};
    [NSUserDefaults.standardUserDefaults setObject:[NSJSONSerialization dataWithJSONObject:d options:0 error:nil] forKey:@"mn_lastq"];
}
- (void)restore:(NSDictionary *)d {
    MNQuery *q = self.query;
    q.type = [d[@"type"] integerValue];
    for (NSString *k in @[@"packages", @"genres", @"excludeGenres", @"countries", @"ages"]) if ([d[k] isKindOfClass:NSArray.class]) [q setValue:d[k] forKey:k];
    q.yearMin = [d[@"yearMin"] integerValue]; q.yearMax = [d[@"yearMax"] integerValue]; q.imdbMin = [d[@"imdbMin"] doubleValue];
    if ([d[@"sort"] isKindOfClass:NSString.class]) q.sort = d[@"sort"];
    q.matchAll = [d[@"matchAll"] boolValue];
}

- (void)openFilters {
    MNFilterVC *f = [[MNFilterVC alloc] initWithQuery:self.query done:^(MNQuery *q) {
        self.query = q;
        // النوع والمنصات تنعكس على الشريط العلوي والرئيسية أيضاً
        [MNStore.shared setViewType:q.type platforms:q.packages];
    }];
    UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:f];
    UIViewController *c = MNRTL(n);
    if (@available(iOS 15.0, *)) { c.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.largeDetent]; c.sheetPresentationController.prefersGrabberVisible = YES; }
    [self presentViewController:c animated:YES completion:nil];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)sc {
    NSString *t = [sc.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if ([t isEqualToString:self.query.search ?: @""]) return;
    [self.debounce invalidate];
    self.debounce = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:NO block:^(NSTimer *x) {
        // القاعدة الرسمية تبحث بالاسم العربي والإنجليزي مباشرة
        self.query.search = t.length ? t : nil; self.countLabel.text = nil; [self.grid reload:self.query];
    }];
}
- (void)searchBarSearchButtonClicked:(UISearchBar *)sb { [sb resignFirstResponder]; }
@end

#pragma mark - شاشة الفلاتر

@interface MNFilterVC ()
@property (nonatomic, strong) MNQuery *q;
@property (nonatomic, copy) void (^done)(MNQuery *);
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) NSMutableArray<NSArray *> *sections;   // [عنوان، عرض، شرح]
@property (nonatomic, strong) MNChips *platforms, *genres, *countries, *ages, *years, *imdb, *type;
@property (nonatomic, strong) UISwitch *matchAll, *allPlat, *notMineSw;
@property (nonatomic, strong) UIView *matchRow, *allRow;
@property (nonatomic, strong) UIButton *applyBtn;
@property (nonatomic) NSInteger previewGen;
@property (nonatomic, strong) NSMutableArray<UIView *> *views;
@end

@implementation MNFilterVC
- (instancetype)initWithQuery:(MNQuery *)q done:(void (^)(MNQuery *))done {
    if ((self = [super init])) { _q = [q copy]; _done = done; }
    return self;
}
- (MNChips *)chips:(NSArray *)opts multi:(BOOL)multi selected:(NSArray *)sel {
    MNChips *c = [MNChips new];
    c.multi = multi;
    [c.selected addObjectsFromArray:sel ?: @[]];
    c.options = opts;
    __weak typeof(self) w = self;
    c.onChange = ^{ [w changed]; };
    return c;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"الفلاتر";
    self.view.backgroundColor = MNBg;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"إعادة ضبط" style:UIBarButtonItemStylePlain target:self action:@selector(reset)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(close)];
    self.scroll = [UIScrollView new];
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];
    [self build];
    self.applyBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.applyBtn.backgroundColor = MNAccent; self.applyBtn.layer.cornerRadius = 14;
    self.applyBtn.titleLabel.font = MNFont(17, UIFontWeightBold);
    [self.applyBtn setTitleColor:MNOnAccent forState:UIControlStateNormal];
    [self.applyBtn setTitle:@"عرض النتائج" forState:UIControlStateNormal];
    [self.applyBtn addTarget:self action:@selector(apply) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.applyBtn];
}

- (UIView *)switchRow:(NSString *)text sw:(UISwitch *)sw {
    UIView *v = [UIView new];
    UILabel *l = [UILabel new]; l.text = text; l.textColor = MNText; l.font = MNFont(15, UIFontWeightMedium); l.numberOfLines = 2; l.tag = 1; l.textAlignment = NSTextAlignmentRight;
    [v addSubview:l]; [v addSubview:sw];
    sw.onTintColor = MNAccent;
    [sw addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
    return v;
}

- (void)build {
    for (UIView *v in self.views) [v removeFromSuperview];
    self.views = [NSMutableArray array];
    self.sections = [NSMutableArray array];
    MNQuery *q = self.q;

    self.type = [self chips:@[@[@0, @"الكل"], @[@1, @"أفلام"], @[@2, @"مسلسلات"]] multi:NO selected:@[@(q.type)]];
    [self.sections addObject:@[@"النوع", self.type, @""]];

    NSMutableArray *po = [NSMutableArray array];
    NSArray *mine = MNStore.shared.platforms;
    for (NSString *code in mine) { NSDictionary *p = [MNStore.shared packageInfo:code]; [po addObject:@[code, MNPlatformName(p[@"name"] ?: code), p[@"icon"] ?: @""]]; }
    self.platforms = [self chips:po multi:YES selected:q.packages];
    [self.sections addObject:@[@"المنصة", self.platforms, @"بدون اختيار = كل منصاتك"]];
    self.allPlat = [UISwitch new]; self.allPlat.on = q.allPlatforms;
    self.allRow = [self switchRow:@"ابحث في كل المنصات وليس اشتراكاتي فقط" sw:self.allPlat];
    [self.sections addObject:@[@"", self.allRow, @""]];
    self.notMineSw = [UISwitch new]; self.notMineSw.on = q.notMine;
    [self.sections addObject:@[@"", [self switchRow:@"فقط الأعمال التي ليست على منصاتي" sw:self.notMineSw], @"أفلام ومسلسلات على منصات أخرى أو لم تصل للمنصات بعد"]];

    NSMutableArray *go = [NSMutableArray array];
    for (NSString *g in MNGenreCodes()) [go addObject:@[g, MNGenreName(g)]];
    self.genres = [self chips:go multi:YES selected:q.genres];
    self.genres.allowExclude = YES;
    [self.genres.excluded addObjectsFromArray:q.excludeGenres];
    self.genres.options = go;
    [self.sections addObject:@[@"التصنيف", self.genres, @"اختر نوعاً أو أكثر — اضغط مطولاً لاستبعاد نوع"]];
    self.matchAll = [UISwitch new]; self.matchAll.on = q.matchAll;
    self.matchRow = [self switchRow:@"الأعمال التي تجمع كل الأنواع المختارة معاً" sw:self.matchAll];
    [self.sections addObject:@[@"", self.matchRow, @""]];

    NSInteger y = [NSCalendar.currentCalendar component:NSCalendarUnitYear fromDate:NSDate.date];
    NSArray *yo = @[@[@"any", @"أي سنة"], @[@"this", @(y).stringValue], @[@"last", @(y - 1).stringValue], @[@"5", @"آخر 5 سنوات"], @[@"2010", @"2010–2019"], @[@"2000", @"2000–2009"], @[@"1990", @"التسعينات"], @[@"1980", @"الثمانينات"], @[@"old", @"قبل 1980"], @[@"custom", @"تحديد سنوات…"]];
    NSString *ysel = [self yearKey];
    NSMutableArray *yo2 = [yo mutableCopy];
    if ([ysel isEqualToString:@"custom"]) yo2[yo2.count - 1] = @[@"custom", [NSString stringWithFormat:@"%ld–%ld", (long)(q.yearMin ?: 1900), (long)(q.yearMax ?: y)]];
    self.years = [self chips:yo2 multi:NO selected:@[ysel ?: @"any"]];
    [self.sections addObject:@[@"سنة الإصدار", self.years, @""]];

    NSArray *io = @[@[@0, @"أي تقييم"], @[@6, @"6+"], @[@7, @"7+"], @[@7.5, @"7.5+"], @[@8, @"8+"], @[@8.5, @"8.5+"]];
    self.imdb = [self chips:io multi:NO selected:@[@(q.imdbMin)]];
    [self.sections addObject:@[@"تقييم آي إم دي بي", self.imdb, @""]];

    NSMutableArray *ao = [NSMutableArray array];
    for (NSArray *b in MNAgeBands()) [ao addObject:@[b[0], b[1]]];
    self.ages = [self chips:ao multi:YES selected:q.ages];
    [self.sections addObject:@[@"الفئة العمرية", self.ages, @"حسب تصنيف المنصة للعمل"]];

    NSMutableArray *co = [NSMutableArray array];
    for (NSArray *c in MNCountries()) [co addObject:@[c[0], [NSString stringWithFormat:@"%@ %@", MNFlag(c[0]), c[1]]]];
    self.countries = [self chips:co multi:YES selected:q.countries];
    [self.sections addObject:@[@"دولة الإنتاج", self.countries, @""]];

    for (NSArray *s in self.sections) {
        if ([s[0] length]) {
            UILabel *t = [UILabel new]; t.text = s[0]; t.font = MNFont(18, UIFontWeightBold); t.textColor = MNText; t.textAlignment = NSTextAlignmentRight;
            t.accessibilityTraits = UIAccessibilityTraitHeader;
            [self.scroll addSubview:t]; [self.views addObject:t];
        }
        if ([s[2] length]) { UILabel *h = [UILabel new]; h.text = s[2]; h.font = MNFont(12, UIFontWeightRegular); h.textColor = MNDim; h.textAlignment = NSTextAlignmentRight; [self.scroll addSubview:h]; [self.views addObject:h]; }
        [self.scroll addSubview:s[1]]; [self.views addObject:s[1]];
    }
    [self.view setNeedsLayout];
}

- (NSString *)yearKey {
    MNQuery *q = self.q;
    NSInteger y = [NSCalendar.currentCalendar component:NSCalendarUnitYear fromDate:NSDate.date];
    if (!q.yearMin && !q.yearMax) return nil;
    if (q.yearMin == y && (q.yearMax == y || !q.yearMax)) return @"this";
    if (q.yearMin == y - 1 && q.yearMax == y - 1) return @"last";
    if (q.yearMin == y - 4 && !q.yearMax) return @"5";
    for (NSNumber *d in @[@2010, @2000, @1990, @1980]) if (q.yearMin == d.integerValue && q.yearMax == d.integerValue + 9) return d.stringValue;
    if (!q.yearMin && q.yearMax == 1979) return @"old";
    return @"custom";
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, bottom = self.view.safeAreaInsets.bottom;
    self.applyBtn.frame = CGRectMake(16, self.view.bounds.size.height - bottom - 62, w - 32, 52);
    self.scroll.frame = CGRectMake(0, 0, w, CGRectGetMinY(self.applyBtn.frame) - 6);
    CGFloat y = 16, cw = w - 32;
    NSUInteger li = 0;
    NSArray *subs = self.views;
    for (NSArray *s in self.sections) {
        if ([s[0] length]) { UIView *t = subs[li++]; t.frame = CGRectMake(16, y, cw, 26); y += 30; }
        if ([s[2] length]) { UIView *h = subs[li++]; h.frame = CGRectMake(16, y, cw, 16); y += 22; }
        UIView *v = subs[li++];
        if ([v isKindOfClass:MNChips.class]) {
            CGFloat h = [(MNChips *)v heightForWidth:cw];
            v.frame = CGRectMake(16, y, cw, h); y += h + 26;
        } else {
            v.frame = CGRectMake(16, y - 14, cw, 44);
            UISwitch *sw = nil; for (UIView *x in v.subviews) if ([x isKindOfClass:UISwitch.class]) sw = (UISwitch *)x;
            sw.frame = CGRectMake(0, 6, 51, 31);
            [v viewWithTag:1].frame = CGRectMake(60, 0, cw - 60, 44);
            y += 44;
        }
    }
    self.scroll.contentSize = CGSizeMake(w, y + 10);
}

- (void)readBack {
    MNQuery *q = self.q;
    q.type = [self.type.selected.firstObject integerValue];
    q.packages = self.platforms.selected.array;
    q.allPlatforms = self.allPlat.on; q.notMine = self.notMineSw.on;
    q.genres = self.genres.selected.array;
    q.excludeGenres = self.genres.excluded.array;
    q.matchAll = self.matchAll.on;
    q.imdbMin = [self.imdb.selected.firstObject doubleValue];
    q.ages = self.ages.selected.array;
    q.countries = self.countries.selected.array;
    NSString *yk = self.years.selected.firstObject;
    NSInteger y = [NSCalendar.currentCalendar component:NSCalendarUnitYear fromDate:NSDate.date];
    if (!yk || [yk isEqualToString:@"any"]) { q.yearMin = 0; q.yearMax = 0; }
    else if ([yk isEqualToString:@"this"]) { q.yearMin = y; q.yearMax = y; }
    else if ([yk isEqualToString:@"last"]) { q.yearMin = y - 1; q.yearMax = y - 1; }
    else if ([yk isEqualToString:@"5"]) { q.yearMin = y - 4; q.yearMax = 0; }
    else if ([yk isEqualToString:@"old"]) { q.yearMin = 0; q.yearMax = 1979; }
    else if (![yk isEqualToString:@"custom"]) { q.yearMin = yk.integerValue; q.yearMax = yk.integerValue + 9; }
}

- (void)changed {
    if ([self.years.selected.firstObject isEqualToString:@"custom"] && ![[self yearKey] isEqualToString:@"custom"]) { [self askYears]; return; }
    [self readBack];
    [self.view setNeedsLayout];
    [self preview];
}

// نطاق سنوات مخصص
- (void)askYears {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"تحديد السنوات" message:@"اكتب سنة البداية والنهاية" preferredStyle:UIAlertControllerStyleAlert];
    NSInteger y = [NSCalendar.currentCalendar component:NSCalendarUnitYear fromDate:NSDate.date];
    [a addTextFieldWithConfigurationHandler:^(UITextField *t) { t.placeholder = @"من سنة (مثال 1995)"; t.keyboardType = UIKeyboardTypeNumberPad; t.textAlignment = NSTextAlignmentCenter; }];
    [a addTextFieldWithConfigurationHandler:^(UITextField *t) { t.placeholder = [NSString stringWithFormat:@"إلى سنة (مثال %ld)", (long)y]; t.keyboardType = UIKeyboardTypeNumberPad; t.textAlignment = NSTextAlignmentCenter; }];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) { [self.years.selected removeAllObjects]; [self.years.selected addObject:@"any"]; [self readBack]; [self build]; [self preview]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"تم" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSInteger (^num)(NSString *) = ^NSInteger(NSString *s) {
            NSMutableString *m = [NSMutableString string];
            for (NSUInteger i = 0; i < s.length; i++) { unichar c = [s characterAtIndex:i]; if (c >= 0x0660 && c <= 0x0669) c = '0' + c - 0x0660; if (c >= 0x06F0 && c <= 0x06F9) c = '0' + c - 0x06F0; if (c >= '0' && c <= '9') [m appendFormat:@"%C", c]; }
            return m.integerValue;
        };
        NSInteger a1 = num(a.textFields[0].text), a2 = num(a.textFields[1].text);
        if (a1 && a2 && a1 > a2) { NSInteger t = a1; a1 = a2; a2 = t; }
        [self readBack];
        self.q.yearMin = (a1 >= 1900 && a1 <= y + 1) ? a1 : 0;
        self.q.yearMax = (a2 >= 1900 && a2 <= y + 1) ? a2 : 0;
        [self build];
        [self preview];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

// عدد تقريبي للنتائج على زر العرض
- (void)preview {
    NSInteger gen = ++self.previewGen;
    [self.applyBtn setTitle:@"عرض النتائج…" forState:UIControlStateNormal];
    [MNAPI.shared titles:self.q offset:0 count:40 done:^(NSArray<MNTitle *> *items, NSString *err) {
        if (gen != self.previewGen) return;
        NSInteger n = items.count;
        if (self.q.matchAll && self.q.genres.count > 1) {
            n = 0; for (MNTitle *t in items) { BOOL all = YES; for (NSString *g in self.q.genres) if (![t.genres containsObject:g]) all = NO; if (all) n++; }
        }
        NSString *t = !items ? @"عرض النتائج" : n == 0 ? @"لا توجد نتائج — خفّف الفلاتر" : items.count >= 40 && n >= 40 ? @"عرض النتائج (أكثر من 40)" : [NSString stringWithFormat:@"عرض %@", MNCount(n, @"title")];
        [self.applyBtn setTitle:t forState:UIControlStateNormal];
    }];
}

- (void)reset {
    MNQuery *n = [MNQuery new]; n.sort = self.q.sort; n.search = self.q.search;
    self.q = n;
    [self build];
    [self preview];
}
- (void)close { [self.navigationController dismissViewControllerAnimated:YES completion:nil]; }
- (void)apply {
    if (![self.years.selected.firstObject isEqualToString:@"custom"]) [self readBack];
    else { NSInteger a = self.q.yearMin, b = self.q.yearMax; [self readBack]; self.q.yearMin = a; self.q.yearMax = b; }
    if (self.done) self.done(self.q);
    [self close];
}
@end
