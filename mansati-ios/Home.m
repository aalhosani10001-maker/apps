#import "MN.h"

// صف أفقي من الأعمال مع عنوان وزر «عرض الكل»

@implementation MNRowCell
- (instancetype)initWithStyle:(UITableViewCellStyle)s reuseIdentifier:(NSString *)r {
    if ((self = [super initWithStyle:s reuseIdentifier:r])) {
        self.backgroundColor = MNBg; self.selectionStyle = UITableViewCellSelectionStyleNone;
        _logo = [UIImageView new]; _logo.layer.cornerRadius = 6; _logo.clipsToBounds = YES;
        [self.contentView addSubview:_logo];
        _head = [UILabel new]; _head.font = [UIFont fontWithName:@"NotoKufiArabic-Bold" size:16] ?: MNFont(17, UIFontWeightBold); _head.textColor = MNText;
        [self.contentView addSubview:_head];
        _all = [UIButton buttonWithType:UIButtonTypeSystem];
        [_all setTitle:@"الكل ‹" forState:UIControlStateNormal];
        _all.titleLabel.font = MNFont(13, UIFontWeightSemibold);
        [self.contentView addSubview:_all];
        _cv = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:MNRowLayout()];
        _cv.backgroundColor = MNBg; _cv.showsHorizontalScrollIndicator = NO;
        _cv.dataSource = self; _cv.delegate = self;
        [_cv registerClass:MNPosterCell.class forCellWithReuseIdentifier:@"c"];
        [self.contentView addSubview:_cv]; MNRTLStart(_cv);
        __weak typeof(self) ws = self;
        MNAttachLongPress(_cv, ^NSArray *{ return ws.items; }, ^UIViewController *{
            UIResponder *r = ws; while (r && ![r isKindOfClass:UIViewController.class]) r = r.nextResponder; return (UIViewController *)r; });
        _spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _spin.color = MNDim; _spin.hidesWhenStopped = YES;
        [self.contentView addSubview:_spin];
        _note = [UILabel new]; _note.textColor = MNDim; _note.font = MNFont(14, UIFontWeightRegular); _note.textAlignment = NSTextAlignmentCenter; _note.numberOfLines = 2;
        [self.contentView addSubview:_note];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    BOOL hasLogo = self.logo.image || self.logo.accessibilityIdentifier.length;
    self.logo.frame = CGRectMake(w - 16 - 22, 7, 22, 22);
    self.logo.hidden = !hasLogo;
    CGFloat right = hasLogo ? 16 + 22 + 8 : 16;
    [self.all sizeToFit];
    self.all.frame = CGRectMake(12, 4, self.all.bounds.size.width + 8, 28);
    self.head.frame = CGRectMake(CGRectGetMaxX(self.all.frame) + 8, 0, w - right - CGRectGetMaxX(self.all.frame) - 8, 36);
    self.head.textAlignment = NSTextAlignmentRight;
    self.cv.frame = CGRectMake(0, 40, w, 150);
    self.spin.center = self.cv.center;
    self.note.frame = CGRectInset(self.cv.frame, 30, 40);
}
- (void)setItems:(NSArray<MNTitle *> *)items { _items = items; [self.cv reloadData]; MNRTLStart(self.cv); }
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return self.items.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    MNPosterCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"c" forIndexPath:ip];
    [c show:self.items[ip.item]];
    return c;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip { if (self.onPick) self.onPick(self.items[ip.item]); }
@end

#pragma mark - بطاقة «تابع المشاهدة» (4.0)

@interface MNHeroView : UIView
@property (nonatomic, strong) MNTitle *t;
@property (nonatomic, strong) NSDictionary *ep;
@property (nonatomic, strong) UIImageView *img, *done;
@property (nonatomic, strong) UILabel *kicker, *name, *sub;
@property (nonatomic, strong) UIButton *play, *seen;
@property (nonatomic, weak) UIViewController *host;
@end
@implementation MNHeroView
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        UIView *card = [UIView new]; card.tag = 9; card.layer.cornerRadius = 20; card.clipsToBounds = YES; card.backgroundColor = [UIColor colorWithRed:0.12 green:0.07 blue:0.1 alpha:1];
        [self addSubview:card];
        _img = [UIImageView new]; _img.contentMode = UIViewContentModeScaleAspectFill; _img.clipsToBounds = YES;
        [card addSubview:_img];
        CAGradientLayer *g = [CAGradientLayer layer]; g.name = @"shade";
        g.colors = @[(id)[UIColor colorWithWhite:0 alpha:0.1].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.78].CGColor];
        g.startPoint = CGPointMake(0.5, 0.2); g.endPoint = CGPointMake(0.5, 1);
        [card.layer addSublayer:g];
        _kicker = [UILabel new]; _kicker.font = MNFont(12, UIFontWeightBold); _kicker.textColor = [UIColor colorWithRed:1 green:0.84 blue:0.66 alpha:1];
        _name = [UILabel new]; _name.font = MNFont(22, UIFontWeightHeavy); _name.textColor = UIColor.whiteColor; _name.adjustsFontSizeToFitWidth = YES; _name.minimumScaleFactor = 0.6;
        _sub = [UILabel new]; _sub.font = MNFont(13, UIFontWeightMedium); _sub.textColor = [UIColor colorWithWhite:1 alpha:0.88];
        for (UILabel *l in @[_kicker, _name, _sub]) { l.textAlignment = NSTextAlignmentRight; [card addSubview:l]; }
        _play = [self pill:@"شاهد" icon:@"play.fill" bg:MNAccent fg:MNOnAccent];
        _seen = [self pill:@"شاهدت" icon:@"checkmark" bg:[UIColor colorWithWhite:1 alpha:0.2] fg:UIColor.whiteColor];
        [_play addTarget:self action:@selector(playTap) forControlEvents:UIControlEventTouchUpInside];
        [_seen addTarget:self action:@selector(seenTap) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:_play]; [card addSubview:_seen];
        _done = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:64 weight:UIImageSymbolWeightBold]]];
        _done.tintColor = MNAccent; _done.alpha = 0; [card addSubview:_done];
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openTap)];
        [card addGestureRecognizer:tap];
    }
    return self;
}
- (UIButton *)pill:(NSString *)t icon:(NSString *)ic bg:(UIColor *)bg fg:(UIColor *)fg {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    [b setTitle:[@" " stringByAppendingString:t] forState:UIControlStateNormal];
    [b setImage:[UIImage systemImageNamed:ic withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold]] forState:UIControlStateNormal];
    b.titleLabel.font = MNFont(14, UIFontWeightBold); [b setTitleColor:fg forState:UIControlStateNormal]; b.tintColor = fg;
    b.backgroundColor = bg; b.layer.cornerRadius = 18; b.semanticContentAttribute = MNEn() ? UISemanticContentAttributeForceLeftToRight : UISemanticContentAttributeForceRightToLeft;
    return b;
}
- (void)showTitle:(MNTitle *)t ep:(NSDictionary *)ep {
    self.t = t; self.ep = ep;
    self.img.image = nil;
    MNImage(self.img, t.backdrop ?: t.poster, 600);
    MNOffer *o = t.myOffers.firstObject;
    self.kicker.text = o ? [@"تابع المشاهدة · " stringByAppendingString:MNPlatformName(o.name)] : @"تابع المشاهدة";
    self.name.text = t.title;
    NSInteger d = MNDaysUntil(ep[@"date"]);
    NSString *when = d == NSNotFound ? @"" : d == 0 ? @" — نزلت اليوم" : d == -1 ? @" — نزلت أمس" : @"";
    BOOL future = d != NSNotFound && d > 0;
    if (future) { when = [@" — " stringByAppendingString:MNCountdown(d)]; self.kicker.text = @"الحلقة القادمة"; }
    self.seen.hidden = future;
    // 4.7: كم حلقة باقي ما شفتها
    NSInteger left = 0;
    for (NSDictionary *e in [MNStore.shared episodesOf:t.jwid]) { NSInteger dd = MNDaysUntil(e[@"date"]); if (dd != NSNotFound && dd <= 0 && ![MNStore.shared episodeSeen:e[@"id"]]) left++; }
    NSString *rest = !future && left > 1 ? [NSString stringWithFormat:@" · باقي %ld", (long)left] : @"";
    self.sub.text = [NSString stringWithFormat:@"الموسم %@ · الحلقة %@%@%@", ep[@"s"], ep[@"n"], when, rest];
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    UIView *card = [self viewWithTag:9];
    card.frame = CGRectMake(16, 6, self.bounds.size.width - 32, self.bounds.size.height - 12);
    CGFloat w = card.bounds.size.width, h = card.bounds.size.height;
    self.img.frame = card.bounds;
    for (CALayer *l in card.layer.sublayers) if ([l.name isEqualToString:@"shade"]) l.frame = card.bounds;
    self.play.frame = CGRectMake(w - 14 - 86, h - 12 - 32, 86, 32);
    self.seen.frame = CGRectMake(w - 14 - 86 - 8 - 96, h - 12 - 32, 96, 32);
    self.play.layer.cornerRadius = 16; self.seen.layer.cornerRadius = 16;
    self.sub.frame = CGRectMake(14, h - 12 - 32 - 6 - 20, w - 28, 20);
    self.name.frame = CGRectMake(14, CGRectGetMinY(self.sub.frame) - 38, w - 28, 38);
    self.kicker.frame = CGRectMake(14, CGRectGetMinY(self.name.frame) - 18, w - 28, 18);
    self.done.frame = CGRectMake(w / 2 - 40, h / 2 - 50, 80, 80);
}
- (void)openTap { if (self.t) [self.host.navigationController pushViewController:[[MNDetailVC alloc] initWithTitle:self.t] animated:YES]; }
- (void)playTap {
    MNOffer *o = self.t.myOffers.firstObject;
    if (o) [MNWatch open:self.t offer:o]; else [self openTap];
}
- (void)seenTap {
    if (!self.ep) return;
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    self.done.transform = CGAffineTransformMakeScale(0.3, 0.3);
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:0 animations:^{ self.done.alpha = 1; self.done.transform = CGAffineTransformIdentity; } completion:^(BOOL f) {
        [UIView animateWithDuration:0.25 delay:0.35 options:0 animations:^{ self.done.alpha = 0; } completion:^(BOOL f2) {
            [MNStore.shared setEpisode:self.ep[@"id"] seen:YES show:self.t];
        }];
    }];
}
@end


#pragma mark - شريط «تابع المشاهدة» يتقلّب (4.4)

@interface MNHeroCarousel : UIView <UIScrollViewDelegate>
@property (nonatomic, strong) NSArray<NSArray *> *items;   // [عمل، حلقة]
@property (nonatomic) NSInteger idx;
@property (nonatomic, strong) UIScrollView *sv;
@property (nonatomic, strong) NSArray<MNHeroView *> *pages;
@property (nonatomic, strong) UIPageControl *dots;
@property (nonatomic, weak) UIViewController *host;
@end
@implementation MNHeroCarousel
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _sv = [UIScrollView new]; _sv.pagingEnabled = YES; _sv.showsHorizontalScrollIndicator = NO; _sv.delegate = self;
        _sv.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;   // نرتّب الصفحات بأنفسنا
        [self addSubview:_sv];
        NSMutableArray *ps = [NSMutableArray array];
        for (int i = 0; i < 3; i++) { MNHeroView *v = [MNHeroView new]; [_sv addSubview:v]; [ps addObject:v]; }
        _pages = ps;
        _dots = [UIPageControl new]; _dots.hidesForSinglePage = YES; _dots.userInteractionEnabled = NO;
        _dots.currentPageIndicatorTintColor = UIColor.whiteColor; _dots.pageIndicatorTintColor = [UIColor colorWithWhite:1 alpha:0.35];
        if (@available(iOS 14.0, *)) _dots.backgroundStyle = UIPageControlBackgroundStyleMinimal;
        [self addSubview:_dots];
    }
    return self;
}
- (void)setHost:(UIViewController *)host { _host = host; for (MNHeroView *v in self.pages) v.host = host; }
- (NSInteger)wrap:(NSInteger)i { NSInteger n = self.items.count; return n ? ((i % n) + n) % n : 0; }
// العربي: التالي على اليسار. الإنجليزي: التالي على اليمين
- (NSInteger)leftStep { return MNEn() ? -1 : 1; }
- (void)setItems:(NSArray<NSArray *> *)items {
    NSString *cur = self.items.count ? [(MNTitle *)self.items[[self wrap:self.idx]][0] jwid] : nil;
    _items = items;
    NSInteger keep = NSNotFound;
    for (NSUInteger i = 0; i < items.count; i++) if ([[(MNTitle *)items[i][0] jwid] isEqualToString:cur]) { keep = i; break; }
    if (keep != NSNotFound) self.idx = keep; else self.idx = [self wrap:self.idx];
    [self fill];
}
- (void)fill {
    NSInteger n = self.items.count;
    self.sv.scrollEnabled = n > 1;
    self.dots.numberOfPages = n; self.dots.currentPage = self.idx;
    if (!n) return;
    NSArray *order = @[@([self wrap:self.idx + self.leftStep]), @(self.idx), @([self wrap:self.idx - self.leftStep])];
    for (int i = 0; i < 3; i++) { NSArray *it = self.items[[order[i] integerValue]]; [self.pages[i] showTitle:it[0] ep:it[1]]; }
    [self setNeedsLayout]; [self layoutIfNeeded];
    self.sv.contentOffset = CGPointMake(n > 1 ? self.sv.bounds.size.width : 0, 0);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    BOOL moving = self.sv.isDragging || self.sv.isDecelerating;
    self.sv.frame = self.bounds;
    self.sv.contentSize = CGSizeMake(self.items.count > 1 ? w * 3 : w, h);
    for (int i = 0; i < 3; i++) self.pages[i].frame = CGRectMake(self.items.count > 1 ? w * i : 0, 0, w, h);
    for (int i = 0; i < 3; i++) self.pages[i].hidden = self.items.count <= 1 && i != 1;
    if (self.items.count <= 1) self.pages[1].frame = CGRectMake(0, 0, w, h);
    else if (!moving && fabs(self.sv.contentOffset.x - w) > 0.5) self.sv.contentOffset = CGPointMake(w, 0);   // دايماً في الوسط
    CGSize ds = [self.dots sizeForNumberOfPages:MIN(self.items.count, 9)];
    self.dots.frame = MNEn() ? CGRectMake(w - 30 - ds.width, h - 34, ds.width, 22) : CGRectMake(30, h - 34, ds.width, 22);
}
- (void)scrollViewDidEndDecelerating:(UIScrollView *)s {
    CGFloat w = s.bounds.size.width; if (w < 1) return;
    NSInteger page = (NSInteger)round(s.contentOffset.x / w);
    if (page == 0) self.idx = [self wrap:self.idx + self.leftStep];
    else if (page == 2) self.idx = [self wrap:self.idx - self.leftStep];
    else return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self fill];
}
@end

#pragma mark - الرئيسية

@interface MNHomeVC () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tv;
@property (nonatomic, strong) NSArray<NSDictionary *> *rows;     // title, query, logo, key
@property (nonatomic, strong) NSMutableDictionary *results, *errors;
@property (nonatomic, strong) UIView *errorView;
@property (nonatomic, strong) UILabel *errorLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spin;
@property (nonatomic) NSInteger generation;
@property (nonatomic, strong) MNQuickBar *bar;
@property (nonatomic, strong) MNHeroCarousel *hero;
@property (nonatomic, strong) UIView *header;
@end

@implementation MNHomeVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MNBg;
    self.results = [NSMutableDictionary dictionary]; self.errors = [NSMutableDictionary dictionary];
    self.tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    self.tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tv.backgroundColor = MNBg; self.tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tv.dataSource = self; self.tv.delegate = self;
    [self.tv registerClass:MNRowCell.class forCellReuseIdentifier:@"r"];
    UIRefreshControl *rc = [UIRefreshControl new]; rc.tintColor = MNDim;
    [rc addTarget:self action:@selector(pull:) forControlEvents:UIControlEventValueChanged];
    self.tv.refreshControl = rc;
    [self.view addSubview:self.tv];
    // 4.0: بطاقة «تابع المشاهدة» ثم الشريط السريع، وتتحرك مع الصفحة
    self.header = [UIView new];
    self.hero = [MNHeroCarousel new]; self.hero.host = self;
    self.bar = [MNQuickBar new];
    [self.header addSubview:self.hero]; [self.header addSubview:self.bar];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

    self.spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.spin.color = MNDim; self.spin.hidesWhenStopped = YES;
    [self.view addSubview:self.spin];
    self.errorView = [UIView new]; self.errorView.hidden = YES;
    UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"wifi.exclamationmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:44]]];
    ic.tintColor = MNDim; ic.contentMode = UIViewContentModeCenter; ic.tag = 1;
    [self.errorView addSubview:ic];
    self.errorLabel = [UILabel new]; self.errorLabel.numberOfLines = 0; self.errorLabel.textAlignment = NSTextAlignmentCenter;
    self.errorLabel.textColor = MNDim; self.errorLabel.font = MNFont(15, UIFontWeightMedium);
    [self.errorView addSubview:self.errorLabel];
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem]; b.tag = 2;
    [b setTitle:@"إعادة المحاولة" forState:UIControlStateNormal]; b.titleLabel.font = MNFont(16, UIFontWeightBold);
    b.backgroundColor = MNAccent; [b setTitleColor:MNOnAccent forState:UIControlStateNormal]; b.layer.cornerRadius = 12;
    [b addTarget:self action:@selector(start) forControlEvents:UIControlEventTouchUpInside];
    [self.errorView addSubview:b];
    [self.view addSubview:self.errorView];

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"] style:UIBarButtonItemStylePlain target:self action:@selector(goSearch)];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"calendar"] style:UIBarButtonItemStylePlain target:self action:@selector(goCalendar)];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(start) name:MNPlatformsChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(viewChanged) name:MNViewChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(listChanged) name:MNListChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(loadRows) name:MNRatingsReady object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(loadRows) name:MNAwardsReady object:nil];
    [MNAwards.shared load];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(enriched) name:MNTitlesEnriched object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(listChanged) name:MNPicksReady object:nil];
    [MNPicks.shared refresh];
    [self start];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    CGFloat top = self.view.safeAreaInsets.top;
    self.tv.frame = CGRectMake(0, top, b.size.width, b.size.height - top);
    [self layoutHeader];
    self.tv.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.tv.contentInset = UIEdgeInsetsMake(0, 0, self.view.safeAreaInsets.bottom + 10, 0);
    self.spin.center = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
    self.errorView.frame = CGRectMake(24, CGRectGetMidY(b) - 140, b.size.width - 48, 280);
    [self.errorView viewWithTag:1].frame = CGRectMake(0, 0, self.errorView.bounds.size.width, 60);
    self.errorLabel.frame = CGRectMake(0, 70, self.errorView.bounds.size.width, 90);
    [self.errorView viewWithTag:2].frame = CGRectMake(self.errorView.bounds.size.width / 2 - 90, 180, 180, 46);
}
- (void)layoutHeader {
    CGFloat w = self.view.bounds.size.width, heroH = self.hero.items.count ? 164 : 0;
    self.hero.hidden = !self.hero.items.count;
    self.hero.frame = CGRectMake(0, 2, w, heroH);
    self.bar.frame = CGRectMake(0, heroH + 8, w, MNQuickBar.height);
    CGRect f = CGRectMake(0, 0, w, heroH + 8 + MNQuickBar.height + 6);
    if (!CGRectEqualToRect(self.header.frame, f) || self.tv.tableHeaderView != self.header) { self.header.frame = f; self.tv.tableHeaderView = self.header; }
}
// أول مسلسل في «مسلسلاتي» له حلقة نزلت ولم أشاهدها
// 4.4: كل المسلسلات اللي لها حلقة نازلة ما شفتها، بنفس ترتيب «مسلسلاتي» — تتقلّب بالسحب بلا نهاية
- (void)updateHero {
    MNStore *st = MNStore.shared;
    NSMutableArray *items = [NSMutableArray array], *soon = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSDictionary *sec in MNFollowSections()) for (MNTitle *t in sec[@"items"]) {
        if (!t.isShow || [seen containsObject:t.jwid]) continue;
        [seen addObject:t.jwid];
        NSDictionary *n = [st nextEpisode:t.jwid];
        NSInteger d = MNDaysUntil(n[@"date"]);
        if (n && d != NSNotFound && d <= 0) [items addObject:@[t, n]];
        else { NSDictionary *u = [st upcomingEpisode:t.jwid] ?: n; if (u) [soon addObject:@[t, u]]; }
    }
    // ما فيه حلقة نازلة: نعرض الحلقات القادمة حتى تبقى البطاقة
    self.hero.items = items.count ? items : [soon subarrayWithRange:NSMakeRange(0, MIN(soon.count, 10))];
    [self layoutHeader];
}
- (void)goCalendar { [self.navigationController pushViewController:[MNCalendarVC new] animated:YES]; }
- (void)viewChanged {
    [self loadRows];
    [self.tv setContentOffset:CGPointZero animated:NO];
}
- (void)goSearch { self.tabBarController.selectedIndex = 1; }
- (void)pull:(UIRefreshControl *)rc { self.errorView.hidden = YES; [MNAPI.shared forceFresh]; [MNAPI.shared refreshShows:NO done:nil]; [self loadRows]; [rc endRefreshing]; }
- (void)listChanged {
    [self buildRows];
    [self.tv reloadData];
}

- (void)start {
    self.errorView.hidden = YES;
    // أول تشغيل بعد التحديث: ننقل قائمتك للمصدر الرسمي قبل تحميل الصفوف
    if ([MNMigrate needed]) {
        [self.spin startAnimating];
        [MNMigrate runIfNeeded:^(BOOL changed) {
            [self.spin stopAnimating];
            if (changed || ![MNMigrate needed]) { [self start]; return; }
            self.errorLabel.text = @"تعذّر الاتصال بالمصدر لتحديث قائمتك. تأكد من الإنترنت ثم اضغط «إعادة المحاولة»."; self.errorView.hidden = NO;
        }];
        return;
    }
    [MNAPI.shared refreshShows:NO done:nil];
    if (!MNAPI.shared.allPackages.count) {
        [self.spin startAnimating];
        [MNAPI.shared loadPackages:^(NSString *err) {
            [self.spin stopAnimating];
            if (err && !MNStore.shared.platforms.count) { self.errorLabel.text = err; self.errorView.hidden = NO; return; }
            [self loadRows];
        }];
    } else [self loadRows];
}

- (void)buildRows {
    MNStore *st = MNStore.shared;
    NSInteger type = st.viewType;
    // يطابق النوع المختار والمنصات المختارة (لأقسام قائمتي أيضاً)
    NSSet *pickedPlats = [NSSet setWithArray:st.viewPlatforms ?: @[]];
    BOOL (^typeOK)(MNTitle *) = ^BOOL(MNTitle *t) {
        if (!(type == 0 || (type == 1 && !t.isShow) || (type == 2 && t.isShow))) return NO;
        if (!pickedPlats.count) return YES;
        for (MNOffer *o in t.offers) if ([pickedPlats containsObject:o.pkg]) return YES;
        return NO;
    };
    NSMutableArray *rows = [NSMutableArray array];
    // المتابعة أولاً: ما أكمله، والحلقات القادمة، وحلقات هذا الأسبوع
    // الرئيسية: «مسلسلاتي» فقط (الجديد ثم الأقرب موعداً)، والباقي في «قائمتي»
    for (NSDictionary *sec in MNFollowSections()) {
        if (![sec[@"key"] isEqualToString:@"mine"]) continue;
        NSArray *items = [sec[@"items"] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(MNTitle *t, id b) { return typeOK(t); }]];
        if (items.count) [rows addObject:@{@"key": sec[@"key"], @"title": sec[@"title"], @"local": items}];
    }

    // يغادر منصاتي قريباً من مفضّلتي
    NSMutableArray *leave = [NSMutableArray array];
    for (MNTitle *t in [st list:NO]) {
        if ([st watched:t.jwid] || !typeOK(t)) continue;
        NSDictionary *lv = [st leaving:t];
        if (!lv) continue;
        MNTitle *c = [MNTitle fromDict:t.dict];
        NSInteger d = [lv[@"days"] integerValue];
        c.badge = d == 0 ? @"آخر يوم" : [NSString stringWithFormat:@"يغادر بعد %@", d == 1 ? @"يوم" : d == 2 ? @"يومين" : [NSString stringWithFormat:@"%ld أيام", (long)d]];
        c.note = [@"من " stringByAppendingString:lv[@"name"]];
        [leave addObject:@[@(d), c]];
    }
    if (leave.count) {
        [leave sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [a[0] compare:b[0]]; }];
        NSMutableArray *items = [NSMutableArray array]; for (NSArray *p in leave) [items addObject:p[1]];
        [rows addObject:@{@"key": @"leaving", @"title": @"يغادر منصاتك قريباً — لا يفوتك", @"local": items}];
    }

    NSArray *plats = st.effectivePlatforms;
    NSString *what = type == 1 ? @"الأفلام" : type == 2 ? @"المسلسلات" : nil;
    NSString *where = st.viewPlatforms.count == 1 ? [@" على " stringByAppendingString:MNPlatformName([st packageInfo:plats.firstObject][@"name"] ?: @"")] : st.viewPlatforms.count ? @" على المنصات المختارة" : @" على منصاتك";
    MNQuery *top = [MNQuery new]; top.imdbMin = 7.5; top.type = type; top.packages = plats;
    [rows addObject:@{@"key": @"top", @"title": [NSString stringWithFormat:@"%@%@", what ? [NSString stringWithFormat:@"أعلى %@ تقييماً", what] : @"الأعلى تقييماً", where], @"query": top}];
    NSInteger year = [NSCalendar.currentCalendar component:NSCalendarUnitYear fromDate:NSDate.date];
    for (NSString *code in plats) {
        NSDictionary *p = [st packageInfo:code];
        NSString *name = MNPlatformName(p[@"name"] ?: code);
        MNQuery *pop = [MNQuery new]; pop.packages = @[code]; pop.type = type;
        NSString *t1 = what ? [NSString stringWithFormat:@"أكثر %@ مشاهدة على %@", what, name] : [NSString stringWithFormat:@"الأكثر مشاهدة على %@", name];
        [rows addObject:@{@"key": [@"pop-" stringByAppendingString:code], @"title": t1, @"query": pop, @"logo": p[@"icon"] ?: @""}];
        MNQuery *nw = [MNQuery new]; nw.packages = @[code]; nw.yearMin = year - 1; nw.sort = @"RELEASE_YEAR"; nw.type = type;
        NSString *t2 = what ? [NSString stringWithFormat:@"أحدث %@ على %@", what, name] : [NSString stringWithFormat:@"أحدث الإصدارات على %@", name];
        [rows addObject:@{@"key": [@"new-" stringByAppendingString:code], @"title": t2, @"query": nw, @"logo": p[@"icon"] ?: @""}];
    }
    // «لأنك شاهدت…»: من آخر ما قيّمته عالياً أو شاهدته
    MNTitle *seed = nil;
    NSDictionary *rated = [st.state[@"rated"] isKindOfClass:NSDictionary.class] ? st.state[@"rated"] : @{};
    for (NSString *k in rated) if ([st myRating:k] >= 4) { MNTitle *t = [MNTitle fromDict:rated[k]]; if (typeOK(t) && t.genres.count) { seed = t; break; } }
    if (!seed) for (MNTitle *t in [st list:YES]) if (typeOK(t) && t.genres.count) { seed = t; break; }
    if (!seed) { double best = 0; for (MNTitle *t in [st list:NO]) if (typeOK(t) && t.genres.count && [st activity:t.jwid] > best) { best = [st activity:t.jwid]; seed = t; } }
    if (seed) {
        MNQuery *sim = [MNQuery new];
        sim.genres = [seed.genres subarrayWithRange:NSMakeRange(0, MIN(2, seed.genres.count))]; sim.matchAll = sim.genres.count > 1;
        sim.type = seed.isShow ? 2 : 1; sim.imdbMin = 6.8; sim.packages = plats;
        [rows addObject:@{@"key": [@"because-" stringByAppendingString:seed.jwid], @"title": [NSString stringWithFormat:@"لأنك شاهدت «%@»", seed.title], @"query": sim, @"exclude": seed.jwid}];
    }
    if (type != 1) {
        MNQuery *series = [MNQuery new]; series.type = 2; series.sort = @"TRENDING"; series.packages = plats;
        [rows addObject:@{@"key": @"trend-shows", @"title": @"مسلسلات رائجة الآن", @"query": series}];
    }
    if (type != 2) {
        MNQuery *movies = [MNQuery new]; movies.type = 1; movies.sort = @"TRENDING"; movies.packages = plats;
        [rows addObject:@{@"key": @"trend-movies", @"title": @"أفلام رائجة الآن", @"query": movies}];
    }
    // 3.4: أفضل أعمال السنة من كل مكان، وما ليس على منصاتي
    BOOL shows = type == 2;
    NSString *kindW = shows ? @"مسلسلات" : @"أفلام";
    for (NSInteger y = year; y >= year - 1; y--) {
        MNQuery *b = [MNQuery new]; b.type = shows ? 2 : 1; b.yearMin = y; b.yearMax = y; b.sort = @"IMDB_SCORE"; b.allPlatforms = YES;
        [rows addObject:@{@"key": [NSString stringWithFormat:@"best-%ld", (long)y], @"title": [NSString stringWithFormat:@"أفضل %@ %ld", kindW, (long)y], @"query": b}];
    }
    if (MNAwards.shared.ready) {
        NSArray *aw = [MNAwards.shared titles:type group:-1 year:0];
        if (aw.count > 20) aw = [aw subarrayWithRange:NSMakeRange(0, 20)];
        if (aw.count) {
            [rows addObject:@{@"key": @"awards", @"title": @"الفائزون بالجوائز", @"local": aw}];
            [MNAPI.shared enrich:aw low:NO done:^{ [NSNotificationCenter.defaultCenter postNotificationName:MNTitlesEnriched object:nil]; }];
        }
    }
    MNQuery *off = [MNQuery new]; off.type = shows ? 2 : 1; off.notMine = YES; off.imdbMin = 7; off.yearMin = year - 2;
    [rows addObject:@{@"key": @"not-mine", @"title": [NSString stringWithFormat:@"%@ ليست على منصاتك", kindW], @"query": off}];
    // 4.0: مقترحة لك — من ترشيحات أعمال قيّمتها عالياً، على منصاتك فقط
    NSArray *picks = [MNPicks.shared itemsForType:type];
    if (picks.count) [rows insertObject:@{@"key": @"picks", @"title": @"مقترحة لك", @"local": picks} atIndex:MIN(rows.count, [rows.firstObject[@"key"] isEqualToString:@"mine"] ? 1 : 0)];
    self.rows = rows;
    [self updateHero];
}

- (void)loadRows {
    self.generation++;
    NSInteger gen = self.generation;
    [self.results removeAllObjects]; [self.errors removeAllObjects];
    [self buildRows];
    [self.tv reloadData];
    __weak typeof(self) w = self;
    // كل صف يظهر فوراً من المحفوظ، ويتحدث من المصدر الرسمي عند الحاجة
    for (NSDictionary *r in self.rows) {
        MNQuery *q = r[@"query"];
        if (!q) continue;
        [MNAPI.shared titles:q offset:0 count:20 done:^(NSArray<MNTitle *> *items, NSString *err) {
            typeof(self) s = w; if (!s || gen != s.generation) return;
            if (items && r[@"exclude"]) items = [items filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"jwid != %@", r[@"exclude"]]];
            if (items) s.results[r[@"key"]] = items; else s.errors[r[@"key"]] = err ?: @"تعذّر التحميل";
            NSUInteger i = [s.rows indexOfObject:r];
            if (i != NSNotFound) [s.tv reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:i inSection:0]] withRowAnimation:UITableViewRowAnimationNone];
            BOOL allFailed = s.errors.count && !s.results.count && s.errors.count + s.results.count >= [s queryRowCount];
            if (allFailed && ![s.rows filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"local != nil"]].count) { s.errorLabel.text = err; s.errorView.hidden = NO; }
        }];
    }
}
- (void)enriched { for (UITableViewCell *c in self.tv.visibleCells) if ([c isKindOfClass:MNRowCell.class]) [((MNRowCell *)c).cv reloadData]; }
- (NSInteger)queryRowCount { NSInteger n = 0; for (NSDictionary *r in self.rows) if (r[@"query"]) n++; return n; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return self.rows.count; }
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip { return 40 + 150 + 14; }   // 4.3: صفّان كاملان يبينان عند الفتح
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    MNRowCell *c = [tv dequeueReusableCellWithIdentifier:@"r" forIndexPath:ip];
    NSDictionary *r = self.rows[ip.row];
    c.head.text = r[@"title"];
    c.logo.image = nil; c.logo.accessibilityIdentifier = nil;
    if ([r[@"logo"] length]) MNImage(c.logo, r[@"logo"], 26);
    NSArray *items = r[@"local"] ?: self.results[r[@"key"]];
    c.items = items ?: @[];
    if (!items && !self.errors[r[@"key"]]) [c.spin startAnimating]; else [c.spin stopAnimating];
    c.note.text = self.errors[r[@"key"]] ?: (items && !items.count ? @"لا يوجد شيء هنا حالياً" : nil);
    __weak typeof(self) w = self;
    c.onPick = ^(MNTitle *t) { [w.navigationController pushViewController:[[MNDetailVC alloc] initWithTitle:t] animated:YES]; };
    c.all.tag = ip.row;
    [c.all removeTarget:nil action:NULL forControlEvents:UIControlEventAllEvents];
    [c.all addTarget:self action:@selector(showAll:) forControlEvents:UIControlEventTouchUpInside];
    [c setNeedsLayout];
    return c;
}
- (void)showAll:(UIButton *)b {
    NSDictionary *r = self.rows[b.tag];
    if ([r[@"key"] isEqualToString:@"awards"]) { [self.navigationController pushViewController:[[MNAwardsVC alloc] initWithType:0] animated:YES]; return; }
    if ([r[@"key"] isEqualToString:@"picks"]) { [self.navigationController pushViewController:[[MNGridVC alloc] initWithItems:r[@"local"] title:r[@"title"]] animated:YES]; return; }
    if (r[@"local"]) { self.tabBarController.selectedIndex = 2; return; }
    [self.navigationController pushViewController:[[MNGridVC alloc] initWithQuery:r[@"query"] title:r[@"title"]] animated:YES];
}
@end
