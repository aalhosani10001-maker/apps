// المكتبة: واجهة سينمائية (صورة كبيرة متحركة، تابع المشاهدة، صفوف، ثم كل الأفلام مع الفرز والتصفية)
#import "CN.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface CNPageFooter : UICollectionReusableView
@property (nonatomic, strong) UIPageControl *dots;
@end
@implementation CNPageFooter
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.dots = [UIPageControl new];
        self.dots.userInteractionEnabled = NO;
        self.dots.pageIndicatorTintColor = [UIColor colorWithWhite:1 alpha:0.3];
        self.dots.currentPageIndicatorTintColor = UIColor.whiteColor;
        self.dots.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:self.dots];
        [NSLayoutConstraint activateConstraints:@[[self.dots.centerXAnchor constraintEqualToAnchor:self.centerXAnchor], [self.dots.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]]];
    }
    return self;
}
@end

@interface CNLibraryVC () <UICollectionViewDataSource, UICollectionViewDelegate, UIDocumentPickerDelegate>
@property (nonatomic, strong) UICollectionView *cv;
@property (nonatomic, strong) NSArray<NSDictionary *> *sections;   // {kind: hero|wide|row|grid|folders, title, entries}
@property (nonatomic, strong) NSArray *gridAll;                    // كل العناصر قبل التصفية (لقائمة الأنواع)
@property (nonatomic, strong) UISegmentedControl *seg;
@property (nonatomic, strong) UILabel *empty;
@property (nonatomic) BOOL copyImport;
@property (nonatomic, strong) UIDocumentPickerViewController *picker;
@property (nonatomic, strong) NSTimer *heroTimer;
@property (nonatomic) NSInteger heroPage;
@property (nonatomic, weak) CNPageFooter *footer;
@property (nonatomic) BOOL dirty, visible;
@end

@implementation CNLibraryVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = CNBg;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    UINavigationBarAppearance *clear = [UINavigationBarAppearance new];
    [clear configureWithTransparentBackground];
    UINavigationBarAppearance *blur = [UINavigationBarAppearance new];
    [blur configureWithDefaultBackground];
    blur.backgroundEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterialDark];
    blur.backgroundColor = [CNBg colorWithAlphaComponent:0.55];
    self.navigationItem.standardAppearance = blur;
    self.navigationItem.scrollEdgeAppearance = clear;
    self.navigationItem.compactAppearance = blur;
    self.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeMinimal;

    __weak CNLibraryVC *ws = self;
    UICollectionViewCompositionalLayout *layout = [[UICollectionViewCompositionalLayout alloc] initWithSectionProvider:^NSCollectionLayoutSection *(NSInteger s, id<NSCollectionLayoutEnvironment> env) {
        return [ws layoutFor:s env:env];
    }];
    self.cv = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    self.cv.backgroundColor = CNBg;
    self.cv.dataSource = self; self.cv.delegate = self;
    self.cv.alwaysBounceVertical = YES;
    self.cv.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.cv registerClass:CNPosterCell.class forCellWithReuseIdentifier:@"poster"];
    [self.cv registerClass:CNWideCell.class forCellWithReuseIdentifier:@"wide"];
    [self.cv registerClass:CNHeroCell.class forCellWithReuseIdentifier:@"hero"];
    [self.cv registerClass:CNHeaderView.class forSupplementaryViewOfKind:UICollectionElementKindSectionHeader withReuseIdentifier:@"h"];
    [self.cv registerClass:CNPageFooter.class forSupplementaryViewOfKind:UICollectionElementKindSectionFooter withReuseIdentifier:@"f"];
    self.cv.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.cv];
    [NSLayoutConstraint activateConstraints:@[
        [self.cv.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.cv.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.cv.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.cv.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];
    UIRefreshControl *rc = [UIRefreshControl new];
    rc.tintColor = UIColor.whiteColor;
    [rc addTarget:self action:@selector(pull:) forControlEvents:UIControlEventValueChanged];
    self.cv.refreshControl = rc;
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPress:)];
    [self.cv addGestureRecognizer:lp];

    self.seg = [[UISegmentedControl alloc] initWithItems:@[L(@"أفلام"), L(@"مسلسلات"), L(@"فيديوهاتي")]];
    self.seg.selectedSegmentIndex = MIN(2, MAX(0, [[CNStore.shared setting:@"tab"] integerValue]));
    self.seg.selectedSegmentTintColor = CNAccent;
    self.seg.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    [self.seg setTitleTextAttributes:@{NSForegroundColorAttributeName: UIColor.whiteColor, NSFontAttributeName: CNFont(13, UIFontWeightBold)} forState:UIControlStateSelected];
    [self.seg setTitleTextAttributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.85], NSFontAttributeName: CNFont(13, UIFontWeightRegular)} forState:UIControlStateNormal];
    [self.seg addTarget:self action:@selector(tabChanged) forControlEvents:UIControlEventValueChanged];
    [self.seg.widthAnchor constraintEqualToConstant:230].active = YES;
    self.navigationItem.titleView = self.seg;

    self.empty = [UILabel new];
    self.empty.numberOfLines = 0; self.empty.textAlignment = NSTextAlignmentCenter;
    self.empty.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    self.empty.font = CNFont(16, UIFontWeightRegular);
    self.empty.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.empty];
    [NSLayoutConstraint activateConstraints:@[
        [self.empty.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [self.empty.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:30],
        [self.empty.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-30],
    ]];

    UIBarButtonItem *add = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"plus"] style:UIBarButtonItemStylePlain target:self action:@selector(addMenu:)];
    UIBarButtonItem *gear = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"gearshape"] style:UIBarButtonItemStylePlain target:self action:@selector(settings)];
    UIBarButtonItem *find = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"] style:UIBarButtonItemStylePlain target:self action:@selector(openSearch)];
    self.navigationItem.rightBarButtonItems = @[add, gear];
    self.navigationItem.leftBarButtonItem = find;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed) name:CNLibraryChanged object:nil];
    [self refresh];
}

- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; self.visible = YES; [self refresh]; [self startHeroTimer]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; self.visible = NO; [self.heroTimer invalidate]; }
- (void)viewSafeAreaInsetsDidChange { [super viewSafeAreaInsetsDidChange]; [self.cv.collectionViewLayout invalidateLayout]; }
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

// تجميع التغييرات المتتالية (التعرف على عشرات الأفلام) في تحديث واحد
- (void)changed {
    if (!self.visible) { self.dirty = YES; return; }
    if (self.dirty) return;
    self.dirty = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self refresh]; });
}

- (void)tabChanged {
    [CNStore.shared setSetting:[NSString stringWithFormat:@"%ld", (long)self.seg.selectedSegmentIndex] key:@"tab"];
    [self refresh];
    [self.cv setContentOffset:CGPointZero animated:NO];
}

#pragma mark - البيانات

- (NSArray *)libraryItems {
    NSMutableArray *a = [NSMutableArray array];
    for (CNItem *i in CNStore.shared.items) if (![CNStore.shared folderOf:i]) [a addObject:i];  // الفيديوهات الخاصة لا تظهر هنا
    return a;
}

- (NSArray<NSDictionary *> *)showsFrom:(NSArray *)lib {
    NSMutableDictionary *shows = [NSMutableDictionary dictionary];
    NSMutableArray *order = [NSMutableArray array];
    for (CNItem *i in lib) {
        if (!CNIsEpisode(i)) continue;
        NSString *k = CNShowKey(i);
        if (!shows[k]) { shows[k] = [NSMutableArray array]; [order addObject:k]; }
        [shows[k] addObject:i];
    }
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *k in order) {
        NSArray *eps = CNEpisodesSorted(shows[k]);
        [out addObject:@{@"key": k, @"title": [eps.firstObject meta][@"title"] ?: k, @"items": eps}];
    }
    return out;
}

static NSArray *first(NSArray *a, NSUInteger n) { return a.count > n ? [a subarrayWithRange:NSMakeRange(0, n)] : a; }

- (void)refresh {
    self.dirty = NO;
    NSInteger tab = self.seg.selectedSegmentIndex;
    NSArray *lib = [self libraryItems];
    NSMutableArray *secs = [NSMutableArray array];
    NSDictionary *f = CNFilterLoad(tab);
    BOOL filtering = CNFilterActive(f);

    if (tab == 0) {
        NSMutableArray *movies = [NSMutableArray array];
        for (CNItem *i in lib) if (!CNIsEpisode(i)) [movies addObject:i];
        self.gridAll = movies;
        NSArray *byLast = [movies sortedArrayUsingComparator:^NSComparisonResult(CNItem *a, CNItem *b) {
            return [[CNStore.shared stateFor:b][@"last"] ?: NSDate.distantPast compare:[CNStore.shared stateFor:a][@"last"] ?: NSDate.distantPast];
        }];
        NSMutableArray *prog = [NSMutableArray array];
        for (CNItem *i in byLast) if (CNInProgress(i)) [prog addObject:i];
        NSArray *recent = CNFilterApply(movies, @{@"sort": @"added", @"asc": @NO, @"status": @"all", @"genre": @"", @"decade": @0, @"quality": @0, @"rating": @0});
        if (!filtering && movies.count) {
            NSMutableArray *hero = [NSMutableArray array];
            for (CNItem *i in [prog arrayByAddingObjectsFromArray:recent]) {
                if (hero.count >= 6) break;
                if (i.meta[@"imdb"] && ![hero containsObject:i]) [hero addObject:i];
            }
            if (hero.count) [secs addObject:@{@"kind": @"hero", @"entries": hero}];
            if (prog.count) [secs addObject:@{@"kind": @"wide", @"title": L(@"تابع المشاهدة"), @"entries": first(prog, 15)}];
            if (movies.count >= 8) {
                [secs addObject:@{@"kind": @"row", @"title": L(@"أضيفت مؤخراً"), @"entries": first(recent, 15)}];
                NSMutableArray *unseen = [NSMutableArray array], *top = [NSMutableArray array];
                for (CNItem *i in CNFilterApply(movies, @{@"sort": @"rating", @"asc": @NO, @"status": @"all", @"genre": @"", @"decade": @0, @"quality": @0, @"rating": @0})) {
                    if (!CNWatched(i) && !CNInProgress(i)) [unseen addObject:i];
                    if ([i.meta[@"vote"] doubleValue] >= 7.5) [top addObject:i];
                }
                if (unseen.count >= 3) [secs addObject:@{@"kind": @"row", @"title": L(@"لم تشاهدها بعد"), @"entries": first(unseen, 15)}];
                if (top.count >= 3) [secs addObject:@{@"kind": @"row", @"title": L(@"الأعلى تقييماً"), @"entries": first(top, 15)}];
                NSInteger gn = 0;
                for (NSString *g in CNGenresIn(movies)) {
                    if (gn >= 3) break;
                    NSArray *ga = CNFilterApply(movies, @{@"sort": @"rating", @"asc": @NO, @"status": @"all", @"genre": g, @"decade": @0, @"quality": @0, @"rating": @0});
                    if (ga.count < 4) break;
                    [secs addObject:@{@"kind": @"row", @"title": CNGenre(g), @"entries": first(ga, 15)}]; gn++;
                }
            }
        }
        if (movies.count) [secs addObject:@{@"kind": @"grid", @"title": L(@"كل الأفلام"), @"entries": CNFilterApply(movies, f), @"unit": L(@"فيلم")}];
        self.empty.text = lib.count == 0 ? L(@"لا توجد أفلام بعد.\n\nاضغط ＋ لإضافة أفلام من تطبيق الملفات،\nأو انسخ أفلامك إلى مجلد «سينما» في تطبيق الملفات،\nأو شارك أي فيلم من تطبيق آخر واختر «سينما».") : L(@"لا توجد أفلام.\nالحلقات تظهر في قسم المسلسلات.");
        self.empty.hidden = movies.count > 0;
    } else if (tab == 1) {
        NSArray *shows = [self showsFrom:lib];
        self.gridAll = shows;
        if (!filtering && shows.count) {
            NSArray *byAct = [shows sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [CNLastActivity(b[@"items"]) compare:CNLastActivity(a[@"items"])]; }];
            NSMutableArray *hero = [NSMutableArray array], *next = [NSMutableArray array];
            for (NSDictionary *s in byAct) {
                BOOL started = NO;
                CNItem *n = CNUpNext(s[@"items"], &started);
                if (started && n) [next addObject:n];
                if (hero.count < 6 && [[s[@"items"] firstObject] meta][@"imdb"]) [hero addObject:@{@"show": s, @"item": n ?: [s[@"items"] firstObject]}];
            }
            if (hero.count) [secs addObject:@{@"kind": @"hero", @"entries": hero}];
            if (next.count) [secs addObject:@{@"kind": @"wide", @"title": L(@"تابع المشاهدة"), @"entries": first(next, 15)}];
        }
        if (shows.count) [secs addObject:@{@"kind": @"grid", @"title": L(@"كل المسلسلات"), @"entries": CNFilterApply(shows, f), @"unit": L(@"مسلسل")}];
        self.empty.text = L(@"لا توجد مسلسلات.\nالحلقات تظهر هنا تلقائياً عندما يتعرف التطبيق عليها.");
        self.empty.hidden = shows.count > 0;
    } else {
        [secs addObject:@{@"kind": @"folders", @"entries": [CNStore.shared.folders arrayByAddingObject:@{@"new": @YES}]}];
        self.empty.hidden = YES;
    }
    self.sections = secs;
    [self.cv reloadData];
    self.heroPage = 0;
    [self startHeroTimer];
}

- (void)pull:(UIRefreshControl *)rc {
    [CNStore.shared reload];
    for (CNItem *i in CNStore.shared.items) if (!i.meta && ![CNStore.shared folderOf:i]) [CNMeta.shared identify:i force:YES completion:nil];
    [CNMeta.shared refreshAll];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [rc endRefreshing]; });
}

#pragma mark - التخطيط

- (NSCollectionLayoutBoundarySupplementaryItem *)header:(CGFloat)h {
    return [NSCollectionLayoutBoundarySupplementaryItem boundarySupplementaryItemWithLayoutSize:[NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1] heightDimension:[NSCollectionLayoutDimension absoluteDimension:h]] elementKind:UICollectionElementKindSectionHeader alignment:NSRectAlignmentTop];
}

- (NSCollectionLayoutSection *)layoutFor:(NSInteger)s env:(id<NSCollectionLayoutEnvironment>)env {
    if (s >= (NSInteger)self.sections.count) return nil;
    NSString *kind = self.sections[s][@"kind"];
    CGFloat W = env.container.effectiveContentSize.width;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat side = MAX(16, MAX(safe.left, safe.right) + 8);
    BOOL wide = W >= 600;
    CGFloat topPad = s == 0 && ![kind isEqualToString:@"hero"] ? safe.top + 8 : 0;
    NSCollectionLayoutSection *sec;
    if ([kind isEqualToString:@"hero"]) {
        CGFloat H = wide ? MIN(W * 0.5, 640) : MIN(MAX(W * 1.22, 440), 620);
        NSCollectionLayoutItem *it = [NSCollectionLayoutItem itemWithLayoutSize:[NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1] heightDimension:[NSCollectionLayoutDimension fractionalHeightDimension:1]]];
        NSCollectionLayoutGroup *g = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:[NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1] heightDimension:[NSCollectionLayoutDimension absoluteDimension:H]] subitems:@[it]];
        sec = [NSCollectionLayoutSection sectionWithGroup:g];
        sec.orthogonalScrollingBehavior = UICollectionLayoutSectionOrthogonalScrollingBehaviorGroupPaging;
        NSCollectionLayoutBoundarySupplementaryItem *ft = [NSCollectionLayoutBoundarySupplementaryItem boundarySupplementaryItemWithLayoutSize:[NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1] heightDimension:[NSCollectionLayoutDimension absoluteDimension:16]] elementKind:UICollectionElementKindSectionFooter alignment:NSRectAlignmentBottom absoluteOffset:CGPointMake(0, -12)];
        sec.boundarySupplementaryItems = @[ft];
        sec.contentInsets = NSDirectionalEdgeInsetsMake(0, 0, 4, 0);
        __weak CNLibraryVC *ws = self;
        sec.visibleItemsInvalidationHandler = ^(NSArray<id<NSCollectionLayoutVisibleItem>> *items, CGPoint off, id<NSCollectionLayoutEnvironment> e) {
            CGFloat w = e.container.contentSize.width, best = CGFLOAT_MAX; NSInteger page = 0;
            for (id<NSCollectionLayoutVisibleItem> v in items) {
                if (v.representedElementCategory != UICollectionElementCategoryCell) continue;
                CGFloat d = fabs(CGRectGetMidX(v.frame) - (off.x + w / 2));
                if (d < best) { best = d; page = v.indexPath.item; }
            }
            ws.heroPage = page;
            ws.footer.dots.currentPage = page;
        };
    } else if ([kind isEqualToString:@"wide"]) {
        CGFloat iw = wide ? 330 : floor(MIN(W * 0.8, 340));
        NSCollectionLayoutItem *it = [NSCollectionLayoutItem itemWithLayoutSize:[NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1] heightDimension:[NSCollectionLayoutDimension fractionalHeightDimension:1]]];
        NSCollectionLayoutGroup *g = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:[NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension absoluteDimension:iw] heightDimension:[NSCollectionLayoutDimension absoluteDimension:floor(iw * 9 / 16)]] subitems:@[it]];
        sec = [NSCollectionLayoutSection sectionWithGroup:g];
        sec.orthogonalScrollingBehavior = UICollectionLayoutSectionOrthogonalScrollingBehaviorContinuousGroupLeadingBoundary;
        sec.interGroupSpacing = 12;
        sec.contentInsets = NSDirectionalEdgeInsetsMake(topPad + 4, side, 22, side);
        sec.boundarySupplementaryItems = @[[self header:40]];
    } else if ([kind isEqualToString:@"row"]) {
        CGFloat iw = wide ? 150 : 116;
        NSCollectionLayoutItem *it = [NSCollectionLayoutItem itemWithLayoutSize:[NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1] heightDimension:[NSCollectionLayoutDimension fractionalHeightDimension:1]]];
        NSCollectionLayoutGroup *g = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:[NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension absoluteDimension:iw] heightDimension:[NSCollectionLayoutDimension absoluteDimension:iw * 1.5 + 42]] subitems:@[it]];
        sec = [NSCollectionLayoutSection sectionWithGroup:g];
        sec.orthogonalScrollingBehavior = UICollectionLayoutSectionOrthogonalScrollingBehaviorContinuous;
        sec.interGroupSpacing = 12;
        sec.contentInsets = NSDirectionalEdgeInsetsMake(topPad + 4, side, 20, side);
        sec.boundarySupplementaryItems = @[[self header:40]];
    } else {
        CGFloat usable = W - side * 2;
        NSInteger cols = MAX(3, (NSInteger)floor((usable + 12) / (wide ? 150 : 112)));
        CGFloat iw = floor((usable - (cols - 1) * 12) / cols);
        NSCollectionLayoutItem *it = [NSCollectionLayoutItem itemWithLayoutSize:[NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension absoluteDimension:iw] heightDimension:[NSCollectionLayoutDimension absoluteDimension:iw * 1.5 + 42]]];
        NSCollectionLayoutGroup *g = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:[NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1] heightDimension:[NSCollectionLayoutDimension absoluteDimension:iw * 1.5 + 42]] subitems:@[it]];
        g.interItemSpacing = [NSCollectionLayoutSpacing fixedSpacing:12];
        sec = [NSCollectionLayoutSection sectionWithGroup:g];
        sec.interGroupSpacing = 18;
        sec.contentInsets = NSDirectionalEdgeInsetsMake(topPad + 8, side, 40, side);
        if ([kind isEqualToString:@"grid"]) sec.boundarySupplementaryItems = @[[self header:52]];
    }
    return sec;
}

#pragma mark - المصدر

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)cv { return self.sections.count; }
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return [self.sections[s][@"entries"] count]; }

- (id)entryAt:(NSIndexPath *)ip { return self.sections[ip.section][@"entries"][ip.item]; }

- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    NSString *kind = self.sections[ip.section][@"kind"];
    id x = [self entryAt:ip];
    if ([kind isEqualToString:@"hero"]) {
        CNHeroCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"hero" forIndexPath:ip];
        CNItem *it = [x isKindOfClass:CNItem.class] ? x : x[@"item"];
        NSDictionary *show = [x isKindOfClass:NSDictionary.class] ? x[@"show"] : nil;
        [c setItem:it title:show[@"title"]];
        __weak CNLibraryVC *ws = self;
        c.onPlay = ^{ CNPlay(ws, it, NO); };
        c.onInfo = ^{ [ws open:show ?: it]; };
        return c;
    }
    if ([kind isEqualToString:@"wide"]) {
        CNWideCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"wide" forIndexPath:ip];
        [c setItem:x];
        return c;
    }
    CNPosterCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"poster" forIndexPath:ip];
    if ([x isKindOfClass:CNItem.class]) { [c setItem:x]; return c; }
    NSDictionary *d = x;
    if (d[@"items"]) {   // مسلسل: ملصق أول حلقة، والاسم، وعدد الحلقات
        NSArray *eps = d[@"items"];
        [c setItem:eps.firstObject];
        c.title.text = d[@"title"];
        NSUInteger w = 0; for (CNItem *i in eps) if (CNWatched(i)) w++;
        c.sub.text = w && w < eps.count ? [NSString stringWithFormat:L(@"%lu من %lu حلقة"), (unsigned long)w, (unsigned long)eps.count] : [NSString stringWithFormat:L(@"%lu حلقة"), (unsigned long)eps.count];
        c.bar.hidden = YES;
        c.check.hidden = w < eps.count;
    } else if (d[@"new"]) {
        [c setTitle:L(@"مجلد جديد") sub:L(@"للفيديوهات الخاصة") symbol:@"folder.badge.plus"];
    } else {
        NSUInteger n = [CNStore.shared itemsInFolder:d[@"id"]].count;
        BOOL locked = [d[@"locked"] boolValue];
        [c setTitle:d[@"name"] sub:[NSString stringWithFormat:L(@"%lu فيديو"), (unsigned long)n] symbol:locked ? @"lock.fill" : @"folder.fill"];
    }
    return c;
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)cv viewForSupplementaryElementOfKind:(NSString *)k atIndexPath:(NSIndexPath *)ip {
    if ([k isEqualToString:UICollectionElementKindSectionFooter]) {
        CNPageFooter *f = [cv dequeueReusableSupplementaryViewOfKind:k withReuseIdentifier:@"f" forIndexPath:ip];
        f.dots.numberOfPages = [self.sections[ip.section][@"entries"] count];
        f.dots.hidden = f.dots.numberOfPages < 2;
        f.dots.currentPage = self.heroPage;
        self.footer = f;
        return f;
    }
    CNHeaderView *h = [cv dequeueReusableSupplementaryViewOfKind:k withReuseIdentifier:@"h" forIndexPath:ip];
    NSDictionary *s = self.sections[ip.section];
    h.title.text = s[@"title"];
    BOOL grid = [s[@"kind"] isEqualToString:@"grid"];
    h.buttons.hidden = !grid;
    h.detail.hidden = !grid;
    if (grid) {
        NSInteger tab = self.seg.selectedSegmentIndex;
        NSDictionary *f = CNFilterLoad(tab);
        h.detail.text = [NSString stringWithFormat:@"%lu %@", (unsigned long)[s[@"entries"] count], s[@"unit"]];
        [h setPill:h.sortBtn text:CNSortName(f[@"sort"]) active:NO];
        int n = 0; for (NSString *x in @[@"status", @"genre", @"decade", @"quality", @"rating"]) { id v = f[x]; if (([v isKindOfClass:NSString.class] && [v length] && ![v isEqualToString:@"all"]) || ([v isKindOfClass:NSNumber.class] && [v intValue])) n++; }
        [h setPill:h.filterBtn text:n ? [NSString stringWithFormat:L(@"تصفية · %d"), n] : L(@"تصفية") active:n > 0];
        __weak CNLibraryVC *ws = self;
        h.onSort = ^(UIView *src) { [ws sortMenu:src]; };
        h.onFilter = ^(UIView *src) { [ws filterSheet]; };
    }
    return h;
}

#pragma mark - الواجهة الكبيرة: تقليب تلقائي

- (void)startHeroTimer {
    [self.heroTimer invalidate];
    if (![self.sections.firstObject[@"kind"] isEqualToString:@"hero"] || [self.sections.firstObject[@"entries"] count] < 2) return;
    __weak CNLibraryVC *ws = self;
    self.heroTimer = [NSTimer scheduledTimerWithTimeInterval:8 repeats:YES block:^(NSTimer *t) { [ws advanceHero]; }];
}
- (void)advanceHero {
    if (!self.visible || self.cv.isDragging || self.cv.isDecelerating || self.presentedViewController || self.cv.contentOffset.y > 200) return;
    NSInteger n = [self.sections.firstObject[@"entries"] count];
    if (n < 2) return;
    NSInteger next = (self.heroPage + 1) % n;
    [self.cv scrollToItemAtIndexPath:[NSIndexPath indexPathForItem:next inSection:0] atScrollPosition:UICollectionViewScrollPositionCenteredHorizontally animated:YES];
}

#pragma mark - اللمس

- (void)open:(id)x {
    if ([x isKindOfClass:CNItem.class]) { [self.navigationController pushViewController:[[CNDetailVC alloc] initWithItem:x] animated:YES]; return; }
    NSDictionary *d = x;
    if (d[@"items"]) { [self.navigationController pushViewController:[[CNShowVC alloc] initWithTitle:d[@"title"] items:d[@"items"]] animated:YES]; return; }
    if (d[@"new"]) { [self newFolderThen:nil]; return; }
    [self openFolder:d[@"id"]];
}

- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    NSString *kind = self.sections[ip.section][@"kind"];
    id x = [self entryAt:ip];
    if ([kind isEqualToString:@"wide"]) { CNPlay(self, x, NO); return; }   // تابع المشاهدة: يكمل مباشرة
    if ([kind isEqualToString:@"hero"]) { [self open:[x isKindOfClass:CNItem.class] ? x : x[@"show"]]; return; }
    [self open:x];
}

- (void)longPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *ip = [self.cv indexPathForItemAtPoint:[g locationInView:self.cv]];
    if (!ip) return;
    id x = [self entryAt:ip];
    UIView *src = [self.cv cellForItemAtIndexPath:ip];
    if ([x isKindOfClass:NSDictionary.class] && x[@"item"]) x = x[@"item"];
    if ([x isKindOfClass:CNItem.class]) { CNItem *it = x; CNItemActions(self, it, src, ^{ [self moveToFolder:it]; }); return; }
    NSDictionary *d = x;
    if (d[@"id"]) [self folderOptions:d];
    else if (d[@"items"]) [self showActions:d from:src];
}

- (void)showActions:(NSDictionary *)show from:(UIView *)src {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:show[@"title"] message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    BOOL started = NO;
    CNItem *n = CNUpNext(show[@"items"], &started);
    if (n) [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"تشغيل %@"), n.displayTitle] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { CNPlay(self, n, NO); }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"تحديد كل الحلقات كمُشاهَدة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { for (CNItem *i in show[@"items"]) CNSetWatched(i, YES); }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"تحديد كل الحلقات كغير مُشاهَدة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { for (CNItem *i in show[@"items"]) CNSetWatched(i, NO); }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = src ?: self.view;
    a.popoverPresentationController.sourceRect = src ? src.bounds : self.view.bounds;
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark - الفرز والتصفية

- (void)sortMenu:(UIView *)src {
    NSInteger tab = self.seg.selectedSegmentIndex;
    NSMutableDictionary *f = [CNFilterLoad(tab) mutableCopy];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"الترتيب حسب") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *keys = tab == 1 ? @[@"added", @"title", @"year", @"rating", @"last"] : @[@"added", @"title", @"year", @"rating", @"runtime", @"size", @"last"];
    for (NSString *k in keys) {
        NSString *t = [NSString stringWithFormat:@"%@%@", [f[@"sort"] isEqualToString:k] ? @"✓ " : @"", CNSortName(k)];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            if ([f[@"sort"] isEqualToString:k]) f[@"asc"] = @(![f[@"asc"] boolValue]); else { f[@"sort"] = k; f[@"asc"] = @NO; }
            CNFilterSave(tab, f); [self refresh];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:[f[@"asc"] boolValue] ? L(@"✓ عكس الترتيب") : L(@"عكس الترتيب") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        f[@"asc"] = @(![f[@"asc"] boolValue]); CNFilterSave(tab, f); [self refresh];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = src;
    a.popoverPresentationController.sourceRect = src.bounds;
    [self presentViewController:a animated:YES completion:nil];
}

- (void)filterSheet {
    NSInteger tab = self.seg.selectedSegmentIndex;
    __weak CNLibraryVC *ws = self;
    CNFilterVC *fv = [[CNFilterVC alloc] initWithTab:tab entries:self.gridAll ?: @[] onChange:^{ [ws refresh]; }];
    UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:fv];
    n.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        n.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
        n.sheetPresentationController.prefersGrabberVisible = YES;
    }
    [self presentViewController:n animated:YES completion:nil];
}

- (void)openSearch { [self.navigationController pushViewController:[[CNSearchVC alloc] initWithQuery:nil] animated:YES]; }

#pragma mark - المجلدات الخاصة

- (void)openFolder:(NSString *)fid {
    NSDictionary *f = [CNStore.shared folderWithID:fid];
    if (!f) return;
    if (![f[@"locked"] boolValue]) { [self.navigationController pushViewController:[[CNFolderVC alloc] initWithFolder:fid] animated:YES]; return; }
    CNUnlock([NSString stringWithFormat:L(@"فتح المجلد «%@»"), f[@"name"]], ^(BOOL ok, NSString *err) {
        if (ok) [self.navigationController pushViewController:[[CNFolderVC alloc] initWithFolder:fid] animated:YES];
        else if (err) [self presentViewController:CNAlert(L(@"المجلد مقفل"), err) animated:YES completion:nil];
    });
}

- (void)newFolderThen:(void (^)(NSString *fid))done {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"مجلد جديد") message:L(@"الفيديوهات داخل المجلدات خاصة: لا تظهر في المكتبة ولا في تطبيق الملفات، ويمكن قفل المجلد بالوجه أو رمز الجهاز.") preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *t) { t.placeholder = L(@"اسم المجلد"); }];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إنشاء") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSString *fid = [CNStore.shared addFolder:a.textFields.firstObject.text];
        [self refresh];
        if (done) done(fid);
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)folderOptions:(NSDictionary *)f {
    NSString *fid = f[@"id"];
    BOOL locked = [f[@"locked"] boolValue];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:f[@"name"] message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:locked ? L(@"إلغاء القفل") : L(@"قفل بالوجه أو رمز الجهاز") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        CNUnlock(locked ? L(@"إلغاء قفل المجلد") : L(@"قفل المجلد"), ^(BOOL ok, NSString *err) {
            if (ok) [CNStore.shared updateFolder:fid name:nil locked:@(!locked)];
            else if (err) [self presentViewController:CNAlert(nil, err) animated:YES completion:nil];
        });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إعادة التسمية") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        UIAlertController *r = [UIAlertController alertControllerWithTitle:L(@"إعادة التسمية") message:nil preferredStyle:UIAlertControllerStyleAlert];
        [r addTextFieldWithConfigurationHandler:^(UITextField *t) { t.text = f[@"name"]; }];
        [r addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
        [r addAction:[UIAlertAction actionWithTitle:L(@"حفظ") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [CNStore.shared updateFolder:fid name:r.textFields.firstObject.text locked:nil]; }]];
        [self presentViewController:r animated:YES completion:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حذف المجلد (ترجع الفيديوهات للمكتبة)") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) {
        void (^go)(void) = ^{ dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ [CNStore.shared removeFolder:fid]; }); };
        if (!locked) { go(); return; }
        CNUnlock(L(@"حذف المجلد"), ^(BOOL ok, NSString *err) { if (ok) go(); });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

// نقل فيلم أو حلقة إلى مجلد خاص
- (void)moveToFolder:(CNItem *)it {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"نقل إلى مجلد خاص") message:it.displayTitle preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary *f in CNStore.shared.folders) {
        [a addAction:[UIAlertAction actionWithTitle:f[@"name"] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ [CNStore.shared moveItem:it toFolder:f[@"id"]]; });
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"مجلد جديد…") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [self newFolderThen:^(NSString *fid) { dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ [CNStore.shared moveItem:it toFolder:fid]; }); }];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark - الإضافة

- (void)addMenu:(UIBarButtonItem *)b {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"إضافة") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إضافة من الملفات (نسخ إلى التطبيق)") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self pick:YES]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إضافة من الملفات (تشغيل من مكانه)") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self pick:NO]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"تشغيل رابط بث") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self addURL]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.barButtonItem = b;
    [self presentViewController:a animated:YES completion:nil];
}

- (void)pick:(BOOL)copy {
    self.copyImport = copy;
    NSArray *types = @[UTTypeMovie, UTTypeVideo, UTTypeAudiovisualContent, UTTypeData];
    // النسخ: النظام ينسخ الملف بنفسه (أضمن)، التشغيل من مكانه: إشارة للملف الأصلي
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:copy];
    p.allowsMultipleSelection = YES;
    p.delegate = self;
    self.picker = p;
    UIViewController *top = self.navigationController ?: self;
    while (top.presentedViewController) top = top.presentedViewController;
    CNLog(@"picker open copy=%d from %@", copy, NSStringFromClass(top.class));
    [top presentViewController:p animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    CNLog(@"picker picked %lu: %@", (unsigned long)urls.count, [urls valueForKey:@"lastPathComponent"]);
    self.picker = nil;
    [CNStore.shared importURLs:urls copy:self.copyImport];
    if (self.copyImport) [self presentViewController:CNAlert(L(@"جاري النسخ"), L(@"تظهر الأفلام في المكتبة بعد انتهاء النسخ. الأفلام الكبيرة قد تأخذ دقيقة.")) animated:YES completion:nil];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)c { CNLog(@"picker cancelled"); self.picker = nil; }

- (void)addURL {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"تشغيل رابط بث") message:L(@"الصق رابط الفيلم المباشر") preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *t) {
        t.placeholder = @"https://"; t.keyboardType = UIKeyboardTypeURL; t.autocapitalizationType = UITextAutocapitalizationTypeNone;
        t.text = UIPasteboard.generalPasteboard.hasURLs ? UIPasteboard.generalPasteboard.URL.absoluteString : @"";
    }];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إضافة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSString *u = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (u.length) [CNStore.shared addRemote:u];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)settings { [self.navigationController pushViewController:[CNSettingsVC new] animated:YES]; }

@end
