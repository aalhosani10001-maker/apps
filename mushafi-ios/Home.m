#import "Q.h"
#import <UserNotifications/UserNotifications.h>

#define QGoTo @"QGoTo"

#pragma mark - حاوية الاتجاه العربي

@implementation QRTL
+ (instancetype)wrap:(UIViewController *)vc { QRTL *r = [QRTL new]; r.child = vc; return r; }
- (void)viewDidLoad {
    [super viewDidLoad];
    [self addChildViewController:self.child];
    self.child.view.frame = self.view.bounds; self.child.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.child.view]; [self.child didMoveToParentViewController:self];
    [self setOverrideTraitCollection:[UITraitCollection traitCollectionWithLayoutDirection:UITraitEnvironmentLayoutDirectionRightToLeft] forChildViewController:self.child];
}
- (UIViewController *)childViewControllerForStatusBarStyle { return self.child; }
- (UIViewController *)childViewControllerForStatusBarHidden { return self.child; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
@end

static void styleNav(UINavigationController *n) {
    QTheme *t = QTheme.current;
    UINavigationBarAppearance *a = [UINavigationBarAppearance new]; [a configureWithOpaqueBackground];
    a.backgroundColor = t.bg; a.shadowColor = UIColor.clearColor;
    a.titleTextAttributes = @{NSForegroundColorAttributeName: t.ink, NSFontAttributeName: QFont(17, UIFontWeightBold)};
    a.largeTitleTextAttributes = @{NSForegroundColorAttributeName: t.ink, NSFontAttributeName: QFont(30, UIFontWeightBold)};
    n.navigationBar.standardAppearance = n.navigationBar.scrollEdgeAppearance = a;
    n.navigationBar.tintColor = t.accent;
    n.overrideUserInterfaceStyle = t.dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
}
void QPresent(UIViewController *from, UIViewController *vc) {
    UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:vc];
    styleNav(n);
    vc.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:n action:@selector(q_close)];
    QRTL *w = [QRTL wrap:n];
    w.overrideUserInterfaceStyle = n.overrideUserInterfaceStyle;
    [from presentViewController:w animated:YES completion:nil];
}
@interface UINavigationController (QClose) @end
@implementation UINavigationController (QClose)
- (void)q_close { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

// فتح صفحة: إذا شاشة القراءة مفتوحة ننتقل فيها، وإلا نفتحها
static UIViewController *gRoot;
static BOOL isReader(UIViewController *v) { return [v isKindOfClass:QRTL.class] && [NSStringFromClass([((QRTL *)v).child class]) isEqualToString:@"QReaderVC"]; }
void QOpen(int page, int ayah, NSArray *memo) {
    UIViewController *top = gRoot.presentedViewController;
    NSMutableDictionary *info = [@{@"page": @(page)} mutableCopy]; if (ayah >= 0) info[@"ayah"] = @(ayah); if (memo) info[@"memo"] = memo;
    if (isReader(top)) {
        void (^go)(void) = ^{ [NSNotificationCenter.defaultCenter postNotificationName:QGoTo object:nil userInfo:info]; };
        if (top.presentedViewController) [top dismissViewControllerAnimated:YES completion:go]; else go();
        return;
    }
    void (^open)(void) = ^{
        UIViewController *r = QMakeReader(page, ayah);
        [gRoot presentViewController:r animated:YES completion:^{ if (ayah >= 0 || memo) [NSNotificationCenter.defaultCenter postNotificationName:QGoTo object:nil userInfo:info]; }];
    };
    if (top) [top dismissViewControllerAnimated:YES completion:open]; else open();
}

static UIView *card(void) { UIView *v = [UIView new]; v.backgroundColor = QTheme.current.card; v.layer.cornerRadius = 22; v.layer.cornerCurve = kCACornerCurveContinuous; return v; }
static UILabel *label(NSString *t, UIFont *f, UIColor *c) { UILabel *l = [UILabel new]; l.text = t; l.font = f; l.textColor = c; l.numberOfLines = 0; return l; }
static void pin(UIView *v, UIView *in, CGFloat m) {
    v.translatesAutoresizingMaskIntoConstraints = NO; [in addSubview:v];
    [NSLayoutConstraint activateConstraints:@[[v.topAnchor constraintEqualToAnchor:in.topAnchor constant:m], [v.bottomAnchor constraintEqualToAnchor:in.bottomAnchor constant:-m],
                                              [v.leadingAnchor constraintEqualToAnchor:in.leadingAnchor constant:m], [v.trailingAnchor constraintEqualToAnchor:in.trailingAnchor constant:-m]]];
}

#pragma mark - الرئيسية

@interface QHomeVC : UIViewController
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;
@end

@implementation QHomeVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.scroll = [UIScrollView new]; self.scroll.alwaysBounceVertical = YES;
    pin(self.scroll, self.view, 0);
    self.stack = [UIStackView new]; self.stack.axis = UILayoutConstraintAxisVertical; self.stack.spacing = 16;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO; [self.scroll addSubview:self.stack];
    [NSLayoutConstraint activateConstraints:@[[self.stack.topAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.topAnchor constant:12],
        [self.stack.bottomAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.bottomAnchor constant:-30],
        [self.stack.leadingAnchor constraintEqualToAnchor:self.scroll.frameLayoutGuide.leadingAnchor constant:18],
        [self.stack.trailingAnchor constraintEqualToAnchor:self.scroll.frameLayoutGuide.trailingAnchor constant:-18]]];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(build) name:QChanged object:nil];
    UILabel *wait = label(@"جاري تجهيز المصحف…", QFont(16, UIFontWeightMedium), UIColor.grayColor); [self.stack addArrangedSubview:wait];
    [QData.shared loadAsync:^{
        [self build];
        QSchedulePrayerAlerts();
        NSString *crash = QTakeCrash();
        if (crash.length) { [self showCrash:crash]; return; }
        // يفتح المصحف مباشرة مثل المصحف الورقي
        NSInteger lm = QStore.shared.launchMode;
        if (lm != 2) dispatch_async(dispatch_get_main_queue(), ^{ QOpen(lm == 1 ? 1 : QStore.shared.lastPage, -1, nil); });
    }];
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (QData.shared.ready) [self build]; }
- (UIStatusBarStyle)preferredStatusBarStyle { return QTheme.current.dark ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent; }
- (void)showCrash:(NSString *)c {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"توقف التطبيق المرة الماضية" message:@"انسخ التفاصيل وأرسلها لي عشان أصلحه." preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"نسخ التفاصيل" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { UIPasteboard.generalPasteboard.string = c; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إغلاق" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (UIButton *)bigButton:(NSString *)t icon:(NSString *)i filled:(BOOL)f action:(SEL)s {
    QTheme *th = QTheme.current;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c = f ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration tintedButtonConfiguration];
    c.title = t; c.image = [UIImage systemImageNamed:i]; c.imagePadding = 8; c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    c.baseBackgroundColor = th.accent; c.baseForegroundColor = f ? UIColor.whiteColor : th.accent;
    c.contentInsets = NSDirectionalEdgeInsetsMake(14, 16, 14, 16);
    c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) { NSMutableDictionary *m = [a mutableCopy]; m[NSFontAttributeName] = QFont(17, UIFontWeightBold); return m; };
    b.configuration = c; [b addTarget:self action:s forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (UIView *)tile:(NSString *)t icon:(NSString *)i badge:(NSInteger)badge action:(SEL)s {
    QTheme *th = QTheme.current;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c = [UIButtonConfiguration plainButtonConfiguration];
    c.image = [UIImage systemImageNamed:i]; c.imagePlacement = NSDirectionalRectEdgeTop; c.imagePadding = 10;
    c.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:28 weight:UIImageSymbolWeightMedium];
    c.title = t; c.baseForegroundColor = th.ink; c.imageColorTransformer = ^UIColor *(UIColor *x) { return th.accent; };
    c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) { NSMutableDictionary *m = [a mutableCopy]; m[NSFontAttributeName] = QFont(16, UIFontWeightSemibold); return m; };
    c.background.backgroundColor = th.card; c.background.cornerRadius = 22;
    c.contentInsets = NSDirectionalEdgeInsetsMake(20, 8, 18, 8);
    b.configuration = c; [b addTarget:self action:s forControlEvents:UIControlEventTouchUpInside];
    if (badge > 0) {
        UILabel *bd = label(QNum(badge), QFont(13, UIFontWeightBold), UIColor.whiteColor); bd.textAlignment = NSTextAlignmentCenter;
        bd.backgroundColor = UIColor.systemRedColor; bd.layer.cornerRadius = 12; bd.clipsToBounds = YES; bd.translatesAutoresizingMaskIntoConstraints = NO; [b addSubview:bd];
        [NSLayoutConstraint activateConstraints:@[[bd.topAnchor constraintEqualToAnchor:b.topAnchor constant:10], [bd.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:12], [bd.heightAnchor constraintEqualToConstant:24], [bd.widthAnchor constraintGreaterThanOrEqualToConstant:24]]];
    }
    return b;
}
- (void)build {
    if (!QData.shared.ready) return;
    QTheme *t = QTheme.current; QData *q = QData.shared; QStore *st = QStore.shared;
    self.view.backgroundColor = t.bg; self.view.tintColor = t.accent;
    self.view.window.overrideUserInterfaceStyle = t.dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
    [self setNeedsStatusBarAppearanceUpdate];
    for (UIView *v in self.stack.arrangedSubviews) [v removeFromSuperview];

    // العنوان والتاريخ
    NSCalendar *hc = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierIslamicUmmAlQura];
    NSDateFormatter *df = [NSDateFormatter new]; df.calendar = hc; df.locale = [NSLocale localeWithLocaleIdentifier:@"ar"]; df.dateFormat = @"EEEE d MMMM y";
    UILabel *title = label(@"مُصحفي", QFont(34, UIFontWeightHeavy), t.ink);
    UILabel *date = label([df stringFromDate:NSDate.date], QFont(15, UIFontWeightMedium), t.dim);
    UIStackView *head = [[UIStackView alloc] initWithArrangedSubviews:@[title, date]]; head.axis = UILayoutConstraintAxisVertical; head.spacing = 2;
    UIButton *gear = [UIButton systemButtonWithImage:[UIImage systemImageNamed:@"gearshape.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22]] target:self action:@selector(openSettings)];
    UIStackView *hrow = [[UIStackView alloc] initWithArrangedSubviews:@[head, [UIView new], gear]]; hrow.alignment = UIStackViewAlignmentTop;
    [self.stack addArrangedSubview:hrow];

    // الصلاة القادمة
    UIButton *pr = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *prc = [UIButtonConfiguration plainButtonConfiguration];
    prc.title = [@"الصلاة القادمة: " stringByAppendingString:QNextPrayerLine()]; prc.image = [UIImage systemImageNamed:@"clock.fill"]; prc.imagePadding = 8;
    prc.baseForegroundColor = t.ink; prc.background.backgroundColor = t.card; prc.background.cornerRadius = 18; prc.contentInsets = NSDirectionalEdgeInsetsMake(14, 16, 14, 16);
    prc.imageColorTransformer = ^UIColor *(UIColor *x) { return t.accent; };
    prc.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) { NSMutableDictionary *m = [a mutableCopy]; m[NSFontAttributeName] = QFont(15, UIFontWeightSemibold); return m; };
    pr.configuration = prc; pr.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading; [pr addTarget:self action:@selector(openPrayer) forControlEvents:UIControlEventTouchUpInside];
    [self.stack addArrangedSubview:pr];

    // يوم الجمعة
    if ([NSCalendar.currentCalendar component:NSCalendarUnitWeekday fromDate:NSDate.date] == 6) {
        UIView *fc = card(); fc.backgroundColor = [t.accent colorWithAlphaComponent:t.dark ? 0.22 : 0.14];
        UILabel *ft = label(@"جمعة مباركة 🌿", QFont(19, UIFontWeightBold), t.ink);
        UILabel *fs = label(@"من السنّة قراءة سورة الكهف يوم الجمعة، والإكثار من الصلاة على النبي ﷺ.", QFont(15, UIFontWeightRegular), t.dim);
        UIStackView *fb = [[UIStackView alloc] initWithArrangedSubviews:@[[self bigButton:@"اقرأ الكهف" icon:@"book.fill" filled:YES action:@selector(readKahf)], [self bigButton:@"استمع" icon:@"headphones" filled:NO action:@selector(listenKahf)]]];
        fb.spacing = 10; fb.distribution = UIStackViewDistributionFillEqually;
        UIStackView *fv = [[UIStackView alloc] initWithArrangedSubviews:@[ft, fs, fb]]; fv.axis = UILayoutConstraintAxisVertical; fv.spacing = 10;
        pin(fv, fc, 18); [self.stack addArrangedSubview:fc];
    }

    // أكمل القراءة
    int page = st.lastPage, sura = [q suraOfPage:page];
    UIView *c = card();
    UILabel *cap = label(@"أكمل القراءة", QFont(14, UIFontWeightSemibold), t.accent);
    UILabel *sn = label([@"سُورَةُ " stringByAppendingString:[q suraNameDecorated:sura]], QHafs(32), t.ink);
    UILabel *pg = label([NSString stringWithFormat:@"صفحة %@ • %@", QNum(page), [q juzName:[q juzOfPage:page]]], QFont(15, UIFontWeightMedium), t.dim);
    NSInteger read = st.readPages.count, left = 604 - read;
    UIProgressView *pv = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleBar]; pv.progress = read / 604.0; pv.progressTintColor = t.accent; pv.trackTintColor = t.line;
    pv.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft; [pv.heightAnchor constraintEqualToConstant:8].active = YES; pv.layer.cornerRadius = 4; pv.clipsToBounds = YES;
    NSString *prog = read ? [NSString stringWithFormat:@"الختمة: قرأت %@ من ٦٠٤ صفحة • المتبقي %@ صفحة (حوالي %@ جزء)", QNum(read), QNum(left), QNum((NSInteger)ceil(left / 20.0))] : @"الختمة: ابدأ القراءة، والتطبيق يحسب لك وين وصلت وكم باقي.";
    UILabel *pl = label(prog, QFont(14, UIFontWeightRegular), t.dim);
    UILabel *today = label([NSString stringWithFormat:@"قرأت اليوم: %@ %@", QNum(st.todayPages), st.todayPages == 1 ? @"صفحة" : @"صفحات"], QFont(14, UIFontWeightSemibold), t.ink);
    NSMutableArray *rows = [@[cap, sn, pg, pv, pl, today, [self bigButton:@"أكمل من الصفحة" icon:@"book.fill" filled:YES action:@selector(continueReading)], [self bigButton:@"افتح المصحف من البداية" icon:@"book.closed.fill" filled:NO action:@selector(fromStart)]] mutableCopy];
    if (st.stopAyah >= 0 && st.stopAyah < (int)q.ayat.count)
        [rows addObject:[self bigButton:[NSString stringWithFormat:@"وقفت عند: %@", [q ayahLabel:st.stopAyah]] icon:@"mappin.and.ellipse" filled:NO action:@selector(goStop)]];
    if (st.khatmaCount) [rows insertObject:label([NSString stringWithFormat:@"ختمات مكتملة: %@ ✨", QNum(st.khatmaCount)], QFont(14, UIFontWeightSemibold), t.accent) atIndex:5];
    UIStackView *cs = [[UIStackView alloc] initWithArrangedSubviews:rows]; cs.axis = UILayoutConstraintAxisVertical; cs.spacing = 8; [cs setCustomSpacing:14 afterView:pv.superview ? pv : pg];
    pin(cs, c, 20); [self.stack addArrangedSubview:c];

    // البلاطات
    NSArray *tiles = @[[self tile:@"الفهرس" icon:@"list.bullet.rectangle.portrait.fill" badge:0 action:@selector(openIndex)],
                       [self tile:@"البحث" icon:@"magnifyingglass" badge:0 action:@selector(openSearch)],
                       [self tile:@"الحفظ والمراجعة" icon:@"brain.head.profile" badge:st.dueCount action:@selector(openMemo)],
                       [self tile:@"العلامات" icon:@"bookmark.fill" badge:0 action:@selector(openMarks)],
                       [self tile:@"الاستماع" icon:@"headphones" badge:0 action:@selector(listen)],
                       [self tile:@"مواقيت الصلاة" icon:@"clock.fill" badge:0 action:@selector(openPrayer)],
                       [self tile:@"اتجاه القبلة" icon:@"location.north.line.fill" badge:0 action:@selector(openQibla)],
                       [self tile:@"الأذكار" icon:@"sun.and.horizon.fill" badge:0 action:@selector(openAdhkar)],
                       [self tile:@"المسبحة" icon:@"circle.grid.cross.fill" badge:0 action:@selector(openTasbih)],
                       [self tile:@"الإعدادات" icon:@"gearshape.fill" badge:0 action:@selector(openSettings)]];
    for (NSInteger i = 0; i < (NSInteger)tiles.count; i += 2) {
        UIStackView *r = [[UIStackView alloc] initWithArrangedSubviews:@[tiles[i], tiles[i + 1]]]; r.spacing = 14; r.distribution = UIStackViewDistributionFillEqually;
        [self.stack addArrangedSubview:r];
    }
    UILabel *src = label(@"نص المصحف وخطه من مجمع الملك فهد لطباعة المصحف الشريف بالمدينة المنورة، برواية حفص عن عاصم، طبعة ١٤٤١هـ.", QFont(12, UIFontWeightRegular), t.dim);
    src.textAlignment = NSTextAlignmentCenter; [self.stack addArrangedSubview:src];
}
- (void)continueReading { QOpen(QStore.shared.lastPage, -1, nil); }
- (void)fromStart { QOpen(1, -1, nil); }
- (void)openPrayer { QPresent(self, QMakePrayer()); }
- (void)openQibla { QPresent(self, QMakeQibla()); }
- (void)openAdhkar { QPresent(self, QMakeAdhkar()); }
- (void)openTasbih { QPresent(self, QMakeTasbih()); }
- (void)goStop { int a = QStore.shared.stopAyah; QOpen([QData.shared pageOfAyah:a], a, nil); }
- (void)readKahf { QOpen(293, -1, nil); }
- (void)listenKahf {
    QData *q = QData.shared; int a = [q ayahIndexSura:18 aya:1];
    QOpen(293, -1, nil);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [QAudio.shared playFrom:a to:[q ayahIndexSura:18 aya:110] repeatEach:1]; });
}
- (void)listen {
    QData *q = QData.shared; int p = QStore.shared.lastPage, a = [q firstAyahOfPage:p], s = [q suraOfAyah:a];
    QOpen(p, -1, nil);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [QAudio.shared playFrom:a to:[q ayahIndexSura:s aya:[q.surahs[s - 1][2] intValue]] repeatEach:QStore.shared.repeatCount]; });
}
- (void)openIndex { QPresent(self, QMakeIndex()); }
- (void)openSearch { QPresent(self, QMakeSearch()); }
- (void)openMemo { QPresent(self, QMakeMemo()); }
- (void)openMarks { QPresent(self, QMakeBookmarks()); }
- (void)openSettings { QPresent(self, QMakeSettings()); }
@end

#pragma mark - قائمة عامة

@interface QListVC : UITableViewController <UISearchBarDelegate>
@property (nonatomic) int mode;      // 0 فهرس، 1 بحث، 2 علامات، 3 حفظ، 4 إعدادات
@property (nonatomic) NSInteger seg;
@property (nonatomic, strong) NSArray *rows;
@property (nonatomic, strong) UISearchBar *bar;
@property (nonatomic, strong) UISegmentedControl *segc;
@end

@implementation QListVC
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    QTheme *t = QTheme.current;
    self.tableView.backgroundColor = t.bg; self.view.tintColor = t.accent;
    self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 64;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.title = @[@"الفهرس", @"البحث", @"العلامات", @"الحفظ والمراجعة", @"الإعدادات"][self.mode];
    if (self.mode == 0) {
        self.segc = [[UISegmentedControl alloc] initWithItems:@[@"السور", @"الأجزاء", @"الأحزاب"]]; self.segc.selectedSegmentIndex = 0;
        [self.segc addTarget:self action:@selector(segChanged) forControlEvents:UIControlEventValueChanged];
        self.navigationItem.titleView = self.segc;
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"صفحة…" style:UIBarButtonItemStylePlain target:self action:@selector(goPage)];
    }
    if (self.mode == 0 || self.mode == 1) {
        self.bar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, 300, 56)]; self.bar.delegate = self; self.bar.searchBarStyle = UISearchBarStyleMinimal;
        self.bar.placeholder = self.mode == 0 ? @"اسم السورة" : @"اكتب كلمة من الآية، أو «البقرة ٢٥٥»";
        self.tableView.tableHeaderView = self.bar;
    }
    if (self.mode == 3) self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addMemo)];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:QChanged object:nil];
    [self reload];
}
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; if (self.mode == 1) [self.bar becomeFirstResponder]; }
- (void)segChanged { self.seg = self.segc.selectedSegmentIndex; self.bar.hidden = self.seg != 0; self.tableView.tableHeaderView = self.seg == 0 ? self.bar : nil; [self reload]; }
- (void)searchBar:(UISearchBar *)b textDidChange:(NSString *)s { [self reload]; }
- (void)searchBarSearchButtonClicked:(UISearchBar *)b { [b resignFirstResponder]; }
- (void)reload {
    QData *q = QData.shared; NSMutableArray *r = [NSMutableArray array];
    QTheme *t = QTheme.current; self.tableView.backgroundColor = t.bg;
    if (self.mode == 0 && self.seg == 0) {
        NSString *f = self.bar.text ?: @"";
        for (int s = 1; s <= 114; s++) if (!f.length || [[q suraName:s] containsString:f] || [QNum(s) isEqualToString:f] || [@(s).stringValue isEqualToString:f]) [r addObject:@(s)];
    } else if (self.mode == 0 && self.seg == 1) { for (int j = 1; j <= 30; j++) [r addObject:@(j)]; }
    else if (self.mode == 0) { for (int h = 0; h < 240; h++) [r addObject:@(h)]; }
    else if (self.mode == 1) { if (self.bar.text.length >= 2) [r addObjectsFromArray:[q search:self.bar.text limit:300]]; }
    else if (self.mode == 2) { [r addObjectsFromArray:QStore.shared.bookmarks]; }
    else if (self.mode == 3) { [r addObjectsFromArray:QStore.shared.memo]; }
    self.rows = r;
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return self.mode == 4 ? 8 : (self.mode == 2 ? 2 : 1); }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    if (self.mode == 4) return @[@"المظهر", @"تقليب الصفحات", @"عند فتح التطبيق", @"القراءة", @"القارئ", @"الاستماع", @"التذكير", @"عن المصحف"][s];
    if (self.mode == 2) return s == 0 ? @"وقفت هنا" : @"العلامات";
    if (self.mode == 3) return self.rows.count ? [NSString stringWithFormat:@"للمراجعة اليوم: %@", QNum(QStore.shared.dueCount)] : nil;
    if (self.mode == 1 && self.bar.text.length >= 2) return [NSString stringWithFormat:@"النتائج: %@%@", QNum(self.rows.count), self.rows.count >= 300 ? @"+" : @""];
    return nil;
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (self.mode == 3 && !self.rows.count) return @"اضغط ＋ لإضافة سورة أو آيات تحفظها. التطبيق يذكّرك بموعد مراجعتها، وكل ما أتقنتها تتباعد المراجعة.";
    if (self.mode == 2 && s == 1 && !self.rows.count) return @"اضغط مطوّلاً على أي آية واختر «إضافة علامة».";
    if (self.mode == 4 && s == 1) return @"مثل المصحف الورقي: اسحب الصفحة من اليسار إلى اليمين لتنتقل للصفحة التالية.";
    if (self.mode == 4 && s == 7) return @"الخط والنص والترقيم من إصدارات مجمع الملك فهد لطباعة المصحف الشريف (رواية حفص عن عاصم، مصحف المدينة النبوية ١٤٤١هـ)، وترتيب الأسطر مطابق لبيانات المجمع في كل الصفحات والآيات. التلاوات من موقع «كل آية».";
    return nil;
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if (self.mode == 4) return [@[@5, @4, @3, @2, @1, @1, @1, @1][s] integerValue];
    if (self.mode == 2 && s == 0) return QStore.shared.stopAyah >= 0 ? 1 : 0;
    return self.rows.count;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    QTheme *t = QTheme.current; QData *q = QData.shared; QStore *st = QStore.shared;
    c.backgroundColor = t.card; c.tintColor = t.accent;
    UIListContentConfiguration *cf = [UIListContentConfiguration subtitleCellConfiguration];
    cf.textProperties.color = t.ink; cf.secondaryTextProperties.color = t.dim; cf.secondaryTextProperties.font = QFont(13, UIFontWeightRegular);
    cf.textProperties.font = QFont(17, UIFontWeightSemibold); cf.imageProperties.tintColor = t.accent;
    if (self.mode == 0 && self.seg == 0) {
        int s = [self.rows[ip.row] intValue]; NSArray *su = q.surahs[s - 1];
        cf.text = [NSString stringWithFormat:@"%@. سورة %@", QNum(s), [q suraName:s]];
        cf.secondaryText = [NSString stringWithFormat:@"%@ • %@ آية • صفحة %@", [su[1] boolValue] ? @"مكية" : @"مدنية", QNum([su[2] intValue]), QNum([su[3] intValue])];
    } else if (self.mode == 0 && self.seg == 1) {
        int j = [self.rows[ip.row] intValue], a = [q.juzStarts[j - 1] intValue];
        cf.text = [q juzName:j]; cf.secondaryText = [NSString stringWithFormat:@"يبدأ من %@ • صفحة %@", [q ayahLabel:a], QNum([q pageOfAyah:a])];
    } else if (self.mode == 0) {
        int h = [self.rows[ip.row] intValue], a = [q.quarters[h] intValue];
        NSArray *qn = @[@"", @"ربع ", @"نصف ", @"ثلاثة أرباع "];
        cf.text = [NSString stringWithFormat:@"%@الحزب %@", qn[h % 4], QNum(h / 4 + 1)];
        NSArray *w = [[q plainTextOfAyah:a] componentsSeparatedByString:@" "];
        cf.secondaryText = [NSString stringWithFormat:@"%@ … • %@ • صفحة %@", [[w subarrayWithRange:NSMakeRange(0, MIN(4, w.count))] componentsJoinedByString:@" "], [q ayahLabel:a], QNum([q pageOfAyah:a])];
        cf.secondaryTextProperties.font = QHafs(16);
        if (h % 4 == 0) cf.textProperties.color = t.accent;
    } else if (self.mode == 1) {
        int a = [self.rows[ip.row] intValue];
        cf.text = [q plainTextOfAyah:a]; cf.textProperties.font = QHafs(21); cf.textProperties.alignment = UIListContentTextAlignmentNatural;
        cf.secondaryText = [NSString stringWithFormat:@"%@ • صفحة %@", [q ayahLabel:a], QNum([q pageOfAyah:a])];
        cf.textToSecondaryTextVerticalPadding = 6;
    } else if (self.mode == 2) {
        int a = ip.section == 0 ? st.stopAyah : [self.rows[ip.row][@"a"] intValue];
        cf.image = [UIImage systemImageNamed:ip.section == 0 ? @"mappin.and.ellipse" : @"bookmark.fill"];
        cf.text = [q ayahLabel:a];
        NSArray *w = [[q plainTextOfAyah:a] componentsSeparatedByString:@" "];
        cf.secondaryText = [NSString stringWithFormat:@"%@ … • صفحة %@", [[w subarrayWithRange:NSMakeRange(0, MIN(6, w.count))] componentsJoinedByString:@" "], QNum([q pageOfAyah:a])];
        cf.secondaryTextProperties.font = QHafs(16);
    } else if (self.mode == 3) {
        NSDictionary *m = self.rows[ip.row]; int s = [m[@"s"] intValue], f = [m[@"f"] intValue], to = [m[@"t"] intValue], lv = [m[@"l"] intValue];
        int cnt = [q.surahs[s - 1][2] intValue];
        cf.text = (f == 1 && to == cnt) ? [NSString stringWithFormat:@"سورة %@ كاملة", [q suraName:s]] : [NSString stringWithFormat:@"سورة %@: %@–%@", [q suraName:s], QNum(f), QNum(to)];
        NSDate *nx = [NSDate dateWithTimeIntervalSince1970:[m[@"n"] doubleValue]];
        BOOL due = [nx timeIntervalSinceNow] < 86400 && [NSCalendar.currentCalendar compareDate:nx toDate:NSDate.date toUnitGranularity:NSCalendarUnitDay] != NSOrderedDescending;
        NSDateFormatter *df = [NSDateFormatter new]; df.locale = [NSLocale localeWithLocaleIdentifier:@"ar"]; df.dateFormat = @"EEEE d MMMM";
        NSMutableString *stars = [NSMutableString string]; for (int i = 0; i < 7; i++) [stars appendString:i < lv ? @"★" : @"☆"];
        cf.secondaryText = [NSString stringWithFormat:@"%@ • %@", stars, due ? @"راجعها اليوم" : [@"المراجعة القادمة: " stringByAppendingString:[df stringFromDate:nx]]];
        cf.image = [UIImage systemImageNamed:due ? @"clock.badge.exclamationmark.fill" : @"checkmark.seal.fill"];
        cf.imageProperties.tintColor = due ? UIColor.systemOrangeColor : t.accent;
    } else if (self.mode == 4) {
        NSInteger s = ip.section, r = ip.row;
        if (s == 0 && r < 4) { cf.text = QTheme.names[r]; c.accessoryType = st.theme == r ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone; }
        if (s == 0 && r == 4) {
            cf.text = @"مصحف التجويد الملوّن"; cf.secondaryText = @"ألوان أحكام التجويد من مجمع الملك فهد";
            UISwitch *sw = [UISwitch new]; sw.on = st.tajweed; sw.onTintColor = t.accent; sw.tag = 2;
            [sw addTarget:self action:@selector(sw:) forControlEvents:UIControlEventValueChanged]; c.accessoryView = sw; c.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        if (s == 1 && r < 2) { cf.text = r == 0 ? @"ورق (مثل المصحف)" : @"سحب"; c.accessoryType = st.flipStyle == r ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone; }
        if (s == 1 && r >= 2) { cf.text = r == 2 ? @"اسحب من اليسار لليمين (مثل المصحف)" : @"اسحب من اليمين لليسار"; c.accessoryType = st.flipFromRight == (r == 3) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone; }
        if (s == 2) { cf.text = @[@"افتح المصحف من آخر صفحة قرأتها", @"افتح المصحف من البداية (الفاتحة)", @"افتح الصفحة الرئيسية"][r]; c.accessoryType = st.launchMode == r ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone; }
        if (s == 3) {
            cf.text = r == 0 ? @"صفحتين جنب بعض في الشاشة العريضة" : @"إبقاء الشاشة مضاءة أثناء القراءة";
            UISwitch *sw = [UISwitch new]; sw.on = r == 0 ? st.spread : st.keepAwake; sw.onTintColor = t.accent; sw.tag = r;
            [sw addTarget:self action:@selector(sw:) forControlEvents:UIControlEventValueChanged]; c.accessoryView = sw; c.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        if (s == 4) { cf.text = QReciters()[st.reciter][0]; cf.secondaryText = @"اضغط للتغيير"; c.accessoryType = UITableViewCellAccessoryDisclosureIndicator; }
        if (s == 5) { cf.text = [NSString stringWithFormat:@"تكرار كل آية: %@", st.repeatCount == 1 ? @"بدون تكرار" : [QNum(st.repeatCount) stringByAppendingString:@" مرات"]]; c.accessoryType = UITableViewCellAccessoryDisclosureIndicator; }
        if (s == 6) {
            cf.text = @"تذكير يوم الجمعة بسورة الكهف";
            UISwitch *sw = [UISwitch new]; sw.on = st.fridayReminder; sw.onTintColor = t.accent; sw.tag = 9;
            [sw addTarget:self action:@selector(sw:) forControlEvents:UIControlEventValueChanged]; c.accessoryView = sw; c.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        if (s == 7) { cf.text = @"ابدأ ختمة جديدة"; cf.secondaryText = [NSString stringWithFormat:@"الختمة الحالية: %@ من ٦٠٤ صفحة", QNum(st.readPages.count)]; cf.textProperties.color = t.accent; }
    }
    c.contentConfiguration = cf;
    return c;
}
- (void)sw:(UISwitch *)s {
    if (s.tag == 0) QStore.shared.spread = s.on;
    else if (s.tag == 1) QStore.shared.keepAwake = s.on;
    else if (s.tag == 2) QStore.shared.tajweed = s.on;
    else if (s.tag == 9) {
        QStore.shared.fridayReminder = s.on;
        UNUserNotificationCenter *nc = UNUserNotificationCenter.currentNotificationCenter;
        [nc removePendingNotificationRequestsWithIdentifiers:@[@"kahf"]];
        if (s.on) [nc requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound completionHandler:^(BOOL ok, NSError *e) {
            if (!ok) return;
            UNMutableNotificationContent *ct = [UNMutableNotificationContent new]; ct.title = @"جمعة مباركة"; ct.body = @"لا تنسَ قراءة سورة الكهف، والإكثار من الصلاة على النبي ﷺ"; ct.sound = UNNotificationSound.defaultSound;
            NSDateComponents *dc = [NSDateComponents new]; dc.weekday = 6; dc.hour = 9; dc.minute = 0;
            [nc addNotificationRequest:[UNNotificationRequest requestWithIdentifier:@"kahf" content:ct trigger:[UNCalendarNotificationTrigger triggerWithDateMatchingComponents:dc repeats:YES]] withCompletionHandler:nil];
        }];
    }
}
- (UIAlertController *)sheet:(NSString *)t msg:(NSString *)m at:(NSIndexPath *)ip {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:t message:m preferredStyle:UIAlertControllerStyleActionSheet];
    UITableViewCell *cell = ip ? [self.tableView cellForRowAtIndexPath:ip] : nil;
    a.popoverPresentationController.sourceView = cell ?: self.view; a.popoverPresentationController.sourceRect = (cell ?: self.view).bounds;
    return a;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    QData *q = QData.shared; QStore *st = QStore.shared;
    void (^go)(int, int) = ^(int page, int ayah) { QHaptic(0); QOpen(page, ayah, nil); };
    if (self.mode == 0 && self.seg == 0) { int s = [self.rows[ip.row] intValue]; go([q.surahs[s - 1][3] intValue], -1); }
    else if (self.mode == 0 && self.seg == 1) { int a = [q.juzStarts[[self.rows[ip.row] intValue] - 1] intValue]; go([q pageOfAyah:a], a); }
    else if (self.mode == 0) { int a = [q.quarters[[self.rows[ip.row] intValue]] intValue]; go([q pageOfAyah:a], a); }
    else if (self.mode == 1) { int a = [self.rows[ip.row] intValue]; go([q pageOfAyah:a], a); }
    else if (self.mode == 2) { int a = ip.section == 0 ? st.stopAyah : [self.rows[ip.row][@"a"] intValue]; go([q pageOfAyah:a], a); }
    else if (self.mode == 3) {
        NSDictionary *m = self.rows[ip.row]; int s = [m[@"s"] intValue];
        int a = [q ayahIndexSura:s aya:[m[@"f"] intValue]], b = [q ayahIndexSura:s aya:[m[@"t"] intValue]];
        UIAlertController *x = [self sheet:[tv cellForRowAtIndexPath:ip].textLabel.text ?: @"المراجعة" msg:nil at:ip];
        [x addAction:[UIAlertAction actionWithTitle:@"🧠 سمّع الآن (الآيات مخفية)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { QOpen([q pageOfAyah:a], -1, @[@(a), @(b)]); }]];
        [x addAction:[UIAlertAction actionWithTitle:@"📖 اقرأها" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { go([q pageOfAyah:a], a); }]];
        [x addAction:[UIAlertAction actionWithTitle:@"🔁 استمع وكرر (٣ مرات لكل آية)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            QOpen([q pageOfAyah:a], -1, nil);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [QAudio.shared playFrom:a to:b repeatEach:3]; });
        }]];
        [x addAction:[UIAlertAction actionWithTitle:@"✅ راجعتها وكانت ممتازة" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [st reviewMemo:ip.row good:YES]; QHaptic(2); }]];
        [x addAction:[UIAlertAction actionWithTitle:@"⚠️ كانت صعبة (أعدها بكرة)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [st reviewMemo:ip.row good:NO]; }]];
        [x addAction:[UIAlertAction actionWithTitle:@"حذف من الحفظ" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { [st removeMemoAt:ip.row]; }]];
        [x addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:x animated:YES completion:nil];
    }
    else if (self.mode == 4) {
        NSInteger s = ip.section, r = ip.row;
        if (s == 0 && r < 4) { st.theme = r; [self restyle]; }
        if (s == 1 && r < 2) st.flipStyle = r;
        if (s == 1 && r >= 2) st.flipFromRight = r == 3;
        if (s == 2) st.launchMode = r;
        if (s == 4) {
            UIAlertController *x = [self sheet:@"اختر القارئ" msg:nil at:ip]; NSArray *rs = QReciters();
            for (NSInteger i = 0; i < (NSInteger)rs.count; i++) [x addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@%@", rs[i][0], st.reciter == i ? @"  ✓" : @""] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { st.reciter = i; }]];
            [x addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:x animated:YES completion:nil];
        }
        if (s == 5) {
            UIAlertController *x = [self sheet:@"تكرار كل آية" msg:@"مفيد للحفظ: القارئ يعيد الآية قبل ما ينتقل للي بعدها." at:ip];
            for (NSNumber *n in @[@1, @2, @3, @5, @7, @10]) [x addAction:[UIAlertAction actionWithTitle:n.intValue == 1 ? @"بدون تكرار" : [QNum(n.intValue) stringByAppendingString:@" مرات"] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { st.repeatCount = n.integerValue; [self reload]; }]];
            [x addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:x animated:YES completion:nil];
        }
        if (s == 7) {
            UIAlertController *x = [self sheet:@"ختمة جديدة" msg:@"يبدأ عدّاد الختمة من جديد. علاماتك وحفظك ما يتأثرون." at:ip];
            [x addAction:[UIAlertAction actionWithTitle:@"ابدأ ختمة جديدة" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { [st newKhatma]; }]];
            [x addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:x animated:YES completion:nil];
        }
        [self reload];
    }
}
- (void)restyle {
    QTheme *t = QTheme.current;
    if (self.navigationController) styleNav(self.navigationController);
    UIViewController *top = self.navigationController.parentViewController; top.overrideUserInterfaceStyle = t.dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
    self.view.tintColor = t.accent;
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (self.mode == 2) {
        return [UISwipeActionsConfiguration configurationWithActions:@[[UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"حذف" handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
            if (ip.section == 0) QStore.shared.stopAyah = -1; else [QStore.shared removeBookmarkAt:ip.row];
            done(YES);
        }]]];
    }
    return nil;
}
- (void)goPage {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"اذهب إلى صفحة" message:@"من ١ إلى ٦٠٤" preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *t) { t.keyboardType = UIKeyboardTypeNumberPad; t.textAlignment = NSTextAlignmentCenter; }];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"اذهب" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *raw = a.textFields.firstObject.text; NSMutableString *d = [NSMutableString string];
        for (NSUInteger i = 0; i < raw.length; i++) { unichar c = [raw characterAtIndex:i]; if (c >= 0x0660 && c <= 0x0669) c = '0' + c - 0x0660; if (c >= '0' && c <= '9') [d appendFormat:@"%C", c]; }
        int p = d.intValue; if (p >= 1 && p <= 604) QOpen(p, -1, nil);
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)addMemo { [self.navigationController pushViewController:[NSClassFromString(@"QMemoAddVC") new] animated:YES]; }
@end

#pragma mark - إضافة حفظ

@interface QMemoAddVC : UIViewController <UIPickerViewDataSource, UIPickerViewDelegate>
@property (nonatomic, strong) UIPickerView *picker;
@end
@implementation QMemoAddVC
- (void)viewDidLoad {
    [super viewDidLoad];
    QTheme *t = QTheme.current; self.view.backgroundColor = t.bg; self.title = @"إضافة للحفظ";
    UILabel *h = [UILabel new]; h.text = @"اختر السورة، ثم من أي آية إلى أي آية."; h.font = QFont(16, UIFontWeightMedium); h.textColor = t.dim; h.numberOfLines = 0;
    UILabel *cols = [UILabel new]; cols.text = @"السورة                    من            إلى"; cols.font = QFont(14, UIFontWeightSemibold); cols.textColor = t.accent;
    self.picker = [UIPickerView new]; self.picker.dataSource = self; self.picker.delegate = self;
    self.picker.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration]; c.title = @"إضافة"; c.baseBackgroundColor = t.accent; c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    c.contentInsets = NSDirectionalEdgeInsetsMake(14, 20, 14, 20); b.configuration = c; [b addTarget:self action:@selector(save) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[h, cols, self.picker, b]]; s.axis = UILayoutConstraintAxisVertical; s.spacing = 12;
    s.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:s];
    [NSLayoutConstraint activateConstraints:@[[s.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:20],
        [s.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20], [s.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20]]];
    int cur = [QData.shared suraOfPage:QStore.shared.lastPage];
    [self.picker selectRow:cur - 1 inComponent:0 animated:NO];
    [self.picker selectRow:MIN(9, [self count] - 1) inComponent:2 animated:NO];
}
- (int)count { return [QData.shared.surahs[[self.picker selectedRowInComponent:0]][2] intValue]; }
- (NSInteger)numberOfComponentsInPickerView:(UIPickerView *)p { return 3; }
- (NSInteger)pickerView:(UIPickerView *)p numberOfRowsInComponent:(NSInteger)c { return c == 0 ? 114 : [self count]; }
- (CGFloat)pickerView:(UIPickerView *)p widthForComponent:(NSInteger)c { return c == 0 ? p.bounds.size.width * 0.5 : p.bounds.size.width * 0.22; }
- (NSAttributedString *)pickerView:(UIPickerView *)p attributedTitleForRow:(NSInteger)r forComponent:(NSInteger)c {
    NSString *t = c == 0 ? [NSString stringWithFormat:@"%@. %@", QNum(r + 1), [QData.shared suraName:(int)r + 1]] : QNum(r + 1);
    return [[NSAttributedString alloc] initWithString:t attributes:@{NSForegroundColorAttributeName: QTheme.current.ink}];
}
- (void)pickerView:(UIPickerView *)p didSelectRow:(NSInteger)r inComponent:(NSInteger)c {
    if (c == 0) { [p reloadComponent:1]; [p reloadComponent:2]; [p selectRow:0 inComponent:1 animated:YES]; [p selectRow:[self count] - 1 inComponent:2 animated:YES]; }
    else if ([p selectedRowInComponent:2] < [p selectedRowInComponent:1]) [p selectRow:[p selectedRowInComponent:c == 1 ? 1 : 2] inComponent:c == 1 ? 2 : 1 animated:YES];
}
- (void)save {
    int s = (int)[self.picker selectedRowInComponent:0] + 1, f = (int)[self.picker selectedRowInComponent:1] + 1, t = (int)[self.picker selectedRowInComponent:2] + 1;
    if (t < f) { int x = f; f = t; t = x; }
    [QStore.shared addMemoSura:s from:f to:t]; QHaptic(2);
    [self.navigationController popViewControllerAnimated:YES];
}
@end

UIViewController *QMakeIndex(void) { QListVC *v = [QListVC new]; v.mode = 0; return v; }
UIViewController *QMakeSearch(void) { QListVC *v = [QListVC new]; v.mode = 1; return v; }
UIViewController *QMakeBookmarks(void) { QListVC *v = [QListVC new]; v.mode = 2; return v; }
UIViewController *QMakeMemo(void) { QListVC *v = [QListVC new]; v.mode = 3; return v; }
UIViewController *QMakeSettings(void) { QListVC *v = [QListVC new]; v.mode = 4; return v; }

#pragma mark - التطبيق

@interface AppDelegate : UIResponder <UIApplicationDelegate, UNUserNotificationCenterDelegate>
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)o {
    QInstallCrashReporter();
    NSURL *hafs = [NSBundle.mainBundle URLForResource:@"hafs" withExtension:@"ttf" subdirectory:@"fonts"];
    if (hafs) CTFontManagerRegisterFontsForURL((__bridge CFURLRef)hafs, kCTFontManagerScopeProcess, NULL);
    UNUserNotificationCenter.currentNotificationCenter.delegate = self;
    return YES;
}
- (UISceneConfiguration *)application:(UIApplication *)app configurationForConnectingSceneSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
    UISceneConfiguration *c = [[UISceneConfiguration alloc] initWithName:@"Default" sessionRole:s.role];
    c.delegateClass = NSClassFromString(@"SceneDelegate");
    return c;
}
- (void)userNotificationCenter:(UNUserNotificationCenter *)c willPresentNotification:(UNNotification *)n withCompletionHandler:(void (^)(UNNotificationPresentationOptions))h { h(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionSound); }
- (void)userNotificationCenter:(UNUserNotificationCenter *)c didReceiveNotificationResponse:(UNNotificationResponse *)r withCompletionHandler:(void (^)(void))h {
    NSNumber *az = r.notification.request.content.userInfo[@"adhkar"];
    if (az) [QData.shared loadAsync:^{
        if (!gRoot) return;
        UIViewController *top = gRoot; while (top.presentedViewController) top = top.presentedViewController;
        QPresent(top, QMakeAdhkarList(az.integerValue));
    }];
    if ([r.notification.request.identifier isEqualToString:@"kahf"]) [QData.shared loadAsync:^{ if (gRoot) QOpen(293, -1, nil); }];
    h();
}
@end

// نافذة التطبيق: تملأ أي شاشة (الجوال، الآيباد، الجوال القابل للطي)
@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
    if (![scene isKindOfClass:UIWindowScene.class]) return;
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.tintColor = QTheme.current.accent;
    self.window.overrideUserInterfaceStyle = QTheme.current.dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
    QRTL *root = [QRTL wrap:[QHomeVC new]]; gRoot = root;
    self.window.rootViewController = root;
    [self.window makeKeyAndVisible];
}
@end

int main(int argc, char *argv[]) { @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class)); } }
