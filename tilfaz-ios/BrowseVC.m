#import "TV.h"

#pragma mark - الخلايا

@interface TVChip : UICollectionViewCell
@property (nonatomic, strong) UILabel *label;
@end
@implementation TVChip
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.contentView.layer.cornerRadius = 17;
        self.label = [UILabel new];
        self.label.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        self.label.textAlignment = NSTextAlignmentCenter;
        self.label.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:self.label];
        [NSLayoutConstraint activateConstraints:@[
            [self.label.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:14],
            [self.label.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-14],
            [self.label.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        ]];
    }
    return self;
}
- (void)setOn:(BOOL)on {
    self.contentView.backgroundColor = on ? TVAccent : TVCard;
    self.label.textColor = on ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.8];
}
@end

// قناة مباشرة: شعار، رقم، اسم، البرنامج الحالي
@interface TVChannelCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *logo, *star;
@property (nonatomic, strong) UILabel *name, *now, *num;
@property (nonatomic, strong) UIProgressView *bar;
@property (nonatomic, weak) TVItem *item;
@end
@implementation TVChannelCell
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.contentView.backgroundColor = TVCard;
        self.contentView.layer.cornerRadius = 14;
        UIView *box = [UIView new];
        box.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
        box.layer.cornerRadius = 10; box.clipsToBounds = YES;
        self.logo = [UIImageView new];
        self.logo.contentMode = UIViewContentModeScaleAspectFit;
        self.num = [UILabel new];
        self.num.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
        self.num.textColor = [UIColor colorWithWhite:1 alpha:0.4];
        self.name = [UILabel new];
        self.name.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        self.name.textColor = UIColor.whiteColor;
        self.now = [UILabel new];
        self.now.font = [UIFont systemFontOfSize:13];
        self.now.textColor = [UIColor colorWithWhite:1 alpha:0.55];
        self.bar = [UIProgressView new];
        self.bar.progressTintColor = TVAccent; self.bar.trackTintColor = [UIColor colorWithWhite:1 alpha:0.1];
        self.star = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"star.fill"]];
        self.star.tintColor = [UIColor colorWithRed:1 green:0.8 blue:0.25 alpha:1];
        for (UIView *v in @[box, self.num, self.name, self.now, self.bar, self.star]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.contentView addSubview:v]; }
        self.logo.translatesAutoresizingMaskIntoConstraints = NO;
        [box addSubview:self.logo];
        [NSLayoutConstraint activateConstraints:@[
            [box.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:10],
            [box.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [box.widthAnchor constraintEqualToConstant:64], [box.heightAnchor constraintEqualToConstant:52],
            [self.logo.topAnchor constraintEqualToAnchor:box.topAnchor constant:5], [self.logo.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-5],
            [self.logo.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:6], [self.logo.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-6],
            [self.num.leadingAnchor constraintEqualToAnchor:box.trailingAnchor constant:12],
            [self.num.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:11],
            [self.name.leadingAnchor constraintEqualToAnchor:self.num.trailingAnchor constant:6],
            [self.name.centerYAnchor constraintEqualToAnchor:self.num.centerYAnchor],
            [self.name.trailingAnchor constraintLessThanOrEqualToAnchor:self.star.leadingAnchor constant:-6],
            [self.now.leadingAnchor constraintEqualToAnchor:box.trailingAnchor constant:12],
            [self.now.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12],
            [self.now.topAnchor constraintEqualToAnchor:self.name.bottomAnchor constant:4],
            [self.bar.leadingAnchor constraintEqualToAnchor:box.trailingAnchor constant:12],
            [self.bar.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12],
            [self.bar.topAnchor constraintEqualToAnchor:self.now.bottomAnchor constant:6],
            [self.star.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12],
            [self.star.centerYAnchor constraintEqualToAnchor:self.name.centerYAnchor],
            [self.star.widthAnchor constraintEqualToConstant:14], [self.star.heightAnchor constraintEqualToConstant:14],
        ]];
        [self.name setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    }
    return self;
}
- (void)setItem:(TVItem *)i {
    _item = i;
    self.name.text = i.name;
    self.num.text = i.number ? TVNum(i.number, 0) : @"";
    self.star.hidden = ![TVStore.shared isFav:i];
    self.now.text = i.group;
    self.bar.hidden = YES;
    TVLogo(self.logo, i.logo, i.name);
    __weak TVChannelCell *w = self;
    [TVEPG.shared nowNext:i completion:^(NSArray<TVProgram *> *progs) {
        if (w.item != i) return;
        TVProgram *p = progs.firstObject;
        if (!p) return;
        w.now.text = [NSString stringWithFormat:@"%@ · %@", TVClock(p.start), p.title];
        double total = [p.stop timeIntervalSinceDate:p.start], gone = -[p.start timeIntervalSinceNow];
        w.bar.hidden = total <= 0;
        w.bar.progress = total > 0 ? MAX(0, MIN(1, gone / total)) : 0;
    }];
}
@end

// غلاف فيلم أو مسلسل
@interface TVPosterCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *img, *star;
@property (nonatomic, strong) UILabel *title, *badge;
@property (nonatomic, strong) UIProgressView *bar;
@end
@implementation TVPosterCell
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.img = [UIImageView new];
        self.img.contentMode = UIViewContentModeScaleAspectFill;
        self.img.clipsToBounds = YES; self.img.layer.cornerRadius = 10;
        self.img.backgroundColor = TVCard;
        self.title = [UILabel new];
        self.title.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        self.title.textColor = UIColor.whiteColor; self.title.numberOfLines = 2;
        self.badge = [UILabel new];
        self.badge.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
        self.badge.textColor = UIColor.blackColor; self.badge.textAlignment = NSTextAlignmentCenter;
        self.badge.backgroundColor = [UIColor colorWithRed:1 green:0.8 blue:0.25 alpha:1];
        self.badge.layer.cornerRadius = 6; self.badge.clipsToBounds = YES;
        self.star = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"star.fill"]];
        self.star.tintColor = [UIColor colorWithRed:1 green:0.8 blue:0.25 alpha:1];
        self.bar = [UIProgressView new];
        self.bar.progressTintColor = TVAccent; self.bar.trackTintColor = [UIColor colorWithWhite:0 alpha:0.6];
        for (UIView *v in @[self.img, self.title, self.badge, self.star, self.bar]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.contentView addSubview:v]; }
        [NSLayoutConstraint activateConstraints:@[
            [self.img.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
            [self.img.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [self.img.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
            [self.img.heightAnchor constraintEqualToAnchor:self.img.widthAnchor multiplier:1.5],
            [self.title.topAnchor constraintEqualToAnchor:self.img.bottomAnchor constant:6],
            [self.title.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [self.title.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
            [self.badge.topAnchor constraintEqualToAnchor:self.img.topAnchor constant:6],
            [self.badge.leadingAnchor constraintEqualToAnchor:self.img.leadingAnchor constant:6],
            [self.badge.heightAnchor constraintEqualToConstant:18],
            [self.badge.widthAnchor constraintGreaterThanOrEqualToConstant:34],
            [self.star.topAnchor constraintEqualToAnchor:self.img.topAnchor constant:7],
            [self.star.trailingAnchor constraintEqualToAnchor:self.img.trailingAnchor constant:-7],
            [self.star.widthAnchor constraintEqualToConstant:16], [self.star.heightAnchor constraintEqualToConstant:16],
            [self.bar.leadingAnchor constraintEqualToAnchor:self.img.leadingAnchor constant:6],
            [self.bar.trailingAnchor constraintEqualToAnchor:self.img.trailingAnchor constant:-6],
            [self.bar.bottomAnchor constraintEqualToAnchor:self.img.bottomAnchor constant:-6],
        ]];
    }
    return self;
}
- (void)setItem:(TVItem *)i {
    self.title.text = i.name;
    double r = i.rating.doubleValue;
    self.badge.hidden = r <= 0;
    self.badge.text = r > 0 ? [NSString stringWithFormat:@" ★ %@ ", TVNum(r > 10 ? r / 10 : r, 1)] : @"";
    self.star.hidden = ![TVStore.shared isFav:i];
    double pos = [TVStore.shared resumeFor:i.uid];
    self.bar.hidden = pos < 30;
    self.bar.progress = [TVStore.shared progressFor:i.uid];
    self.img.contentMode = UIViewContentModeScaleAspectFill;
    TVLogo(self.img, i.logo, i.name);
}
@end

#pragma mark - شاشة التصفح

@interface TVBrowseVC () <UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDelegateFlowLayout, UISearchResultsUpdating>
@property (nonatomic) TVKind kind;
@property (nonatomic) BOOL favs;
@property (nonatomic, strong) UICollectionView *chips, *grid;
@property (nonatomic, strong) NSArray<NSString *> *chipTitles;  // العرض
@property (nonatomic, strong) NSArray *chipKeys;                 // @"all", @"recent", اسم التصنيف
@property (nonatomic) NSInteger chipIndex;
@property (nonatomic, strong) NSArray<TVItem *> *shown;
@property (nonatomic, strong) UISearchController *search;
@property (nonatomic, strong) UIView *stateView;
@property (nonatomic, strong) UISegmentedControl *seg;
@property (nonatomic, strong) UILabel *countLabel;
@end

@implementation TVBrowseVC

- (instancetype)initWithKind:(TVKind)kind favorites:(BOOL)favs { if ((self = [super init])) { self.kind = kind; self.favs = favs; } return self; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = TVBg;

    UICollectionViewFlowLayout *cl = [UICollectionViewFlowLayout new];
    cl.scrollDirection = UICollectionViewScrollDirectionHorizontal;
    cl.minimumInteritemSpacing = 8;
    cl.estimatedItemSize = CGSizeMake(90, 34);
    cl.sectionInset = UIEdgeInsetsMake(0, 16, 0, 16);
    self.chips = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:cl];
    self.chips.backgroundColor = TVBg; self.chips.showsHorizontalScrollIndicator = NO;
    self.chips.dataSource = self; self.chips.delegate = self;
    [self.chips registerClass:TVChip.class forCellWithReuseIdentifier:@"chip"];

    self.seg = [[UISegmentedControl alloc] initWithItems:@[L(@"القنوات"), L(@"الأفلام"), L(@"المسلسلات")]];
    self.seg.selectedSegmentIndex = 0;
    [self.seg addTarget:self action:@selector(segChanged) forControlEvents:UIControlEventValueChanged];

    UICollectionViewFlowLayout *gl = [UICollectionViewFlowLayout new];
    gl.minimumLineSpacing = 12; gl.minimumInteritemSpacing = 12;
    self.grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:gl];
    self.grid.backgroundColor = TVBg; self.grid.alwaysBounceVertical = YES;
    self.grid.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.grid.dataSource = self; self.grid.delegate = self;
    [self.grid registerClass:TVChannelCell.class forCellWithReuseIdentifier:@"ch"];
    [self.grid registerClass:TVPosterCell.class forCellWithReuseIdentifier:@"po"];
    UIRefreshControl *rc = [UIRefreshControl new];
    [rc addTarget:self action:@selector(pull:) forControlEvents:UIControlEventValueChanged];
    self.grid.refreshControl = rc;

    self.countLabel = [UILabel new];
    self.countLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.countLabel.textColor = [UIColor colorWithWhite:1 alpha:0.4];

    UIView *top = self.favs ? self.seg : self.chips;
    for (UIView *v in @[top, self.countLabel, self.grid]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:v]; }
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [top.topAnchor constraintEqualToAnchor:g.topAnchor constant:6],
        [top.leadingAnchor constraintEqualToAnchor:self.favs ? g.leadingAnchor : self.view.leadingAnchor constant:self.favs ? 16 : 0],
        [top.trailingAnchor constraintEqualToAnchor:self.favs ? g.trailingAnchor : self.view.trailingAnchor constant:self.favs ? -16 : 0],
        [top.heightAnchor constraintEqualToConstant:self.favs ? 32 : 40],
        [self.countLabel.topAnchor constraintEqualToAnchor:top.bottomAnchor constant:6],
        [self.countLabel.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:18],
        [self.grid.topAnchor constraintEqualToAnchor:self.countLabel.bottomAnchor constant:4],
        [self.grid.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [self.grid.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [self.grid.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    self.search = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.search.searchResultsUpdater = self;
    self.search.obscuresBackgroundDuringPresentation = NO;
    self.search.searchBar.placeholder = self.favs ? L(@"ابحث في المفضلة") : self.kind == TVKindLive ? L(@"ابحث عن قناة") : self.kind == TVKindMovie ? L(@"ابحث عن فيلم") : L(@"ابحث عن مسلسل");
    self.navigationItem.searchController = self.search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reloadAll) name:TVChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(favsChanged) name:TVFavsChanged object:nil];
    NSString *saved = [TVStore.shared pref:[NSString stringWithFormat:@"chip%ld", (long)self.kind]];
    self.chipIndex = -1;
    [self reloadAll];
    if (saved) { NSUInteger i = [self.chipKeys indexOfObject:saved]; if (i != NSNotFound) { self.chipIndex = i; [self refilter]; } }
}

- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    [self updatePlaylistButton];
    if (self.favs || self.chipIndex >= 0) [self refilter];
}

- (TVKind)effectiveKind { return self.favs ? (TVKind)self.seg.selectedSegmentIndex : self.kind; }
- (void)segChanged { [self refilter]; }

- (void)updatePlaylistButton {
    NSArray *pls = TVStore.shared.playlists;
    if (pls.count < 2) { self.navigationItem.rightBarButtonItem = nil; return; }
    NSMutableArray *acts = [NSMutableArray array];
    for (NSDictionary *p in pls) {
        UIAction *a = [UIAction actionWithTitle:p[@"name"] ?: @"" image:nil identifier:nil handler:^(UIAction *_) { [TVStore.shared activate:p[@"id"]]; }];
        if ([p[@"id"] isEqualToString:TVStore.shared.active[@"id"]]) a.state = UIMenuElementStateOn;
        [acts addObject:a];
    }
    UIMenu *m = [UIMenu menuWithTitle:L(@"اختر القائمة") children:acts];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"list.bullet.rectangle"] menu:m];
}

- (void)reloadAll {
    [self updatePlaylistButton];
    TVKind k = self.kind;
    NSMutableArray *titles = [NSMutableArray arrayWithObject:L(@"الكل")], *keys = [NSMutableArray arrayWithObject:@"all"];
    if (!self.favs) {
        [titles addObject:k == TVKindLive ? L(@"آخر ما شاهدته") : L(@"متابعة المشاهدة")]; [keys addObject:@"recent"];
        for (NSString *g in [TVStore.shared groups:k]) { [titles addObject:g]; [keys addObject:g]; }
    }
    self.chipTitles = titles; self.chipKeys = keys;
    if (self.chipIndex < 0 || self.chipIndex >= (NSInteger)keys.count) self.chipIndex = 0;
    [self.chips reloadData];
    [self refilter];
}

- (void)favsChanged { if (self.favs) [self refilter]; else [self.grid reloadData]; }

- (void)refilter {
    TVKind k = self.effectiveKind;
    NSArray<TVItem *> *base;
    NSString *key = self.chipIndex >= 0 && self.chipIndex < (NSInteger)self.chipKeys.count ? self.chipKeys[self.chipIndex] : @"all";
    if (self.favs) base = [TVStore.shared favorites:k];
    else if ([key isEqualToString:@"recent"]) base = [TVStore.shared recents:k];
    else if ([key isEqualToString:@"all"]) base = [TVStore.shared items:k];
    else {
        NSMutableArray *a = [NSMutableArray array];
        for (TVItem *i in [TVStore.shared items:k]) if ([i.group isEqualToString:key]) [a addObject:i];
        base = a;
    }
    NSString *q = [self.search.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (q.length) {
        NSMutableArray *a = [NSMutableArray array];
        for (TVItem *i in base) if ([i.name rangeOfString:q options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound) [a addObject:i];
        base = a;
    }
    self.shown = base;
    self.countLabel.text = base.count ? TVCount(base.count, k == TVKindLive ? @"channel" : k == TVKindMovie ? @"movie" : @"series") : @"";
    [self.grid reloadData];
    [self.grid setContentOffset:CGPointMake(0, -self.grid.adjustedContentInset.top) animated:NO];
    [self updateState];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)s {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(refilter) object:nil];
    [self performSelector:@selector(refilter) withObject:nil afterDelay:0.2];
}

#pragma mark - حالات الشاشة: تحميل، خطأ، فارغ، أول مرة

- (void)updateState {
    [self.stateView removeFromSuperview]; self.stateView = nil;
    TVStore *st = TVStore.shared;
    UIView *v = nil;
    if (!st.playlists.count) v = [self onboarding];
    else if (self.shown.count == 0) {
        if (st.loading) v = [self message:L(@"جاري تحميل القائمة…") detail:L(@"القوائم الكبيرة قد تأخذ دقيقة في أول مرة فقط.") icon:nil button:nil action:nil];
        else if (st.loadError && ![st items:self.effectiveKind].count) v = [self message:L(@"تعذّر تحميل القائمة") detail:st.loadError icon:@"wifi.exclamationmark" button:L(@"إعادة المحاولة") action:@selector(retry)];
        else if (self.favs) v = [self message:L(@"لا توجد مفضلة بعد") detail:L(@"اضغط مطولاً على أي قناة أو فيلم أو مسلسل واختر «إضافة إلى المفضلة».") icon:@"star" button:nil action:nil];
        else if (self.search.searchBar.text.length) v = [self message:L(@"لا توجد نتائج") detail:nil icon:@"magnifyingglass" button:nil action:nil];
        else if ([self.chipKeys[MAX(0, self.chipIndex)] isEqualToString:@"recent"]) v = [self message:L(@"لم تشاهد شيئاً بعد") detail:nil icon:@"clock" button:nil action:nil];
        else v = [self message:L(@"لا يوجد محتوى في هذا القسم") detail:L(@"هذه القائمة لا تحتوي على هذا النوع من المحتوى.") icon:@"tray" button:nil action:nil];
    }
    if (!v) return;
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [v.centerYAnchor constraintEqualToAnchor:self.grid.centerYAnchor constant:-30],
        [v.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:30],
        [v.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-30],
    ]];
    self.stateView = v;
}

- (UIView *)message:(NSString *)t detail:(NSString *)d icon:(NSString *)icon button:(NSString *)b action:(SEL)sel {
    UIStackView *s = [UIStackView new];
    s.axis = UILayoutConstraintAxisVertical; s.alignment = UIStackViewAlignmentCenter; s.spacing = 10;
    if (icon) {
        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:40 weight:UIImageSymbolWeightLight]]];
        iv.tintColor = [UIColor colorWithWhite:1 alpha:0.35];
        [s addArrangedSubview:iv];
    } else {
        UIActivityIndicatorView *sp = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
        sp.color = UIColor.whiteColor; [sp startAnimating];
        [s addArrangedSubview:sp];
    }
    UILabel *l = [UILabel new];
    l.text = t; l.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold]; l.textColor = UIColor.whiteColor;
    l.numberOfLines = 0; l.textAlignment = NSTextAlignmentCenter;
    [s addArrangedSubview:l];
    if (d.length) {
        UILabel *dl = [UILabel new];
        dl.text = d; dl.font = [UIFont systemFontOfSize:14]; dl.textColor = [UIColor colorWithWhite:1 alpha:0.55];
        dl.numberOfLines = 0; dl.textAlignment = NSTextAlignmentCenter;
        [s addArrangedSubview:dl];
    }
    if (b) {
        UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
        c.title = b; c.cornerStyle = UIButtonConfigurationCornerStyleLarge; c.baseBackgroundColor = TVAccent;
        c.contentInsets = NSDirectionalEdgeInsetsMake(12, 24, 12, 24);
        UIButton *btn = [UIButton buttonWithConfiguration:c primaryAction:nil];
        [btn addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
        [s setCustomSpacing:18 afterView:s.arrangedSubviews.lastObject];
        [s addArrangedSubview:btn];
    }
    return s;
}

- (UIView *)onboarding {
    UIStackView *s = [UIStackView new];
    s.axis = UILayoutConstraintAxisVertical; s.alignment = UIStackViewAlignmentFill; s.spacing = 12;
    UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.tv" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:54 weight:UIImageSymbolWeightLight]]];
    iv.tintColor = TVAccent; iv.contentMode = UIViewContentModeCenter;
    [s addArrangedSubview:iv];
    UILabel *t = [UILabel new];
    t.text = L(@"أهلاً بك في تلفاز"); t.font = [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
    t.textColor = UIColor.whiteColor; t.textAlignment = NSTextAlignmentCenter;
    [s addArrangedSubview:t];
    UILabel *d = [UILabel new];
    d.text = L(@"أضف اشتراكك لتظهر القنوات والأفلام والمسلسلات."); d.font = [UIFont systemFontOfSize:15];
    d.textColor = [UIColor colorWithWhite:1 alpha:0.6]; d.textAlignment = NSTextAlignmentCenter; d.numberOfLines = 0;
    [s addArrangedSubview:d];
    [s setCustomSpacing:24 afterView:d];
    NSArray *opts = @[@[L(@"اشتراك سيرفر (اسم مستخدم وكلمة سر)"), @"person.badge.key", @"xtream"],
                      @[L(@"رابط قائمة قنوات"), @"link", @"m3u"],
                      @[L(@"ملف قائمة من جهازك"), @"doc", @"file"]];
    for (NSArray *o in opts) {
        UIButtonConfiguration *c = [o[2] isEqualToString:@"xtream"] ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration grayButtonConfiguration];
        c.title = o[0]; c.image = [UIImage systemImageNamed:o[1]]; c.imagePadding = 10;
        c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
        c.contentInsets = NSDirectionalEdgeInsetsMake(15, 16, 15, 16);
        if ([o[2] isEqualToString:@"xtream"]) c.baseBackgroundColor = TVAccent;
        UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *_) { TVShowAddPlaylist(self, o[2], nil); }]];
        [s addArrangedSubview:b];
    }
    [s.widthAnchor constraintLessThanOrEqualToConstant:420].active = YES;
    return s;
}

- (void)retry { [TVStore.shared reload:YES]; [self updateState]; }
- (void)pull:(UIRefreshControl *)rc { [TVStore.shared reload:YES]; [TVEPG.shared reset]; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [rc endRefreshing]; }); }

#pragma mark - المجموعات

- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return cv == self.chips ? self.chipTitles.count : self.shown.count; }

- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    if (cv == self.chips) {
        TVChip *c = [cv dequeueReusableCellWithReuseIdentifier:@"chip" forIndexPath:ip];
        c.label.text = self.chipTitles[ip.item];
        [c setOn:ip.item == self.chipIndex];
        return c;
    }
    TVItem *i = self.shown[ip.item];
    if (self.effectiveKind == TVKindLive) {
        TVChannelCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"ch" forIndexPath:ip];
        [c setItem:i];
        return c;
    }
    TVPosterCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"po" forIndexPath:ip];
    [c setItem:i];
    return c;
}

- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l sizeForItemAtIndexPath:(NSIndexPath *)ip {
    if (cv == self.chips) return ((UICollectionViewFlowLayout *)l).estimatedItemSize;
    CGFloat w = cv.bounds.size.width;
    if (self.effectiveKind == TVKindLive) {
        NSInteger cols = MAX(1, (NSInteger)floor((w + 12) / 380));
        return CGSizeMake(floor((w - (cols - 1) * 12) / cols), 76);
    }
    NSInteger cols = MAX(3, (NSInteger)floor((w + 12) / 130));
    CGFloat iw = floor((w - (cols - 1) * 12) / cols);
    return CGSizeMake(iw, iw * 1.5 + 40);
}
- (UIEdgeInsets)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l insetForSectionAtIndex:(NSInteger)s {
    return cv == self.chips ? UIEdgeInsetsMake(0, 16, 0, 16) : UIEdgeInsetsMake(6, 0, 30, 0);
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id)c {
    [super viewWillTransitionToSize:size withTransitionCoordinator:c];
    [c animateAlongsideTransition:^(id _) { [self.grid.collectionViewLayout invalidateLayout]; } completion:nil];
}

- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    if (cv == self.chips) {
        self.chipIndex = ip.item;
        [TVStore.shared setPref:self.chipKeys[ip.item] key:[NSString stringWithFormat:@"chip%ld", (long)self.kind]];
        [self.chips reloadData];
        [self.chips scrollToItemAtIndexPath:ip atScrollPosition:UICollectionViewScrollPositionCenteredHorizontally animated:YES];
        [self refilter];
        return;
    }
    TVItem *i = self.shown[ip.item];
    if (i.kind == TVKindSeries && (i.seriesId || i.episodes.count)) {
        [self.navigationController pushViewController:[[TVSeriesVC alloc] initWithSeries:i] animated:YES];
        return;
    }
    TVPlayItem(self, i, i.kind == TVKindLive ? self.shown : nil);
}

- (UIContextMenuConfiguration *)collectionView:(UICollectionView *)cv contextMenuConfigurationForItemAtIndexPath:(NSIndexPath *)ip point:(CGPoint)p {
    if (cv == self.chips) return nil;
    TVItem *i = self.shown[ip.item];
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray *s) {
        BOOL fav = [TVStore.shared isFav:i];
        UIAction *f = [UIAction actionWithTitle:fav ? L(@"إزالة من المفضلة") : L(@"إضافة إلى المفضلة") image:[UIImage systemImageNamed:fav ? @"star.slash" : @"star"] identifier:nil handler:^(UIAction *_) { [TVStore.shared toggleFav:i]; }];
        UIAction *c = [UIAction actionWithTitle:L(@"نسخ رابط البث") image:[UIImage systemImageNamed:@"doc.on.doc"] identifier:nil handler:^(UIAction *_) { if (i.url) UIPasteboard.generalPasteboard.string = i.url; }];
        return [UIMenu menuWithTitle:i.name children:i.url ? @[f, c] : @[f]];
    }];
}

@end

#pragma mark - التشغيل مع سؤال المتابعة

void TVPlayItem(UIViewController *from, TVItem *item, NSArray<TVItem *> *list) {
    if (!item.url.length) return;
    double pos = item.kind == TVKindLive ? 0 : [TVStore.shared resumeFor:item.uid];
    void (^go)(BOOL) = ^(BOOL resume) {
        if (!resume) [TVStore.shared setResume:0 duration:0 forUid:item.uid];
        TVPlayerVC *p = [[TVPlayerVC alloc] initWithItem:item list:list];
        p.modalPresentationStyle = UIModalPresentationFullScreen;
        [from presentViewController:p animated:YES completion:nil];
    };
    if (pos < 30) { go(NO); return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:item.name message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"متابعة من %@"), TVTime(pos)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { go(YES); }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"من البداية") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { go(NO); }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    TVSheet(from, a, nil);
}
