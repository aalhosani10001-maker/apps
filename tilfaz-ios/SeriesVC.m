#import "TV.h"

@interface TVEpisodeCell : UITableViewCell
@property (nonatomic, strong) UIImageView *thumb;
@property (nonatomic, strong) UILabel *t, *d;
@property (nonatomic, strong) UIProgressView *bar;
@end
@implementation TVEpisodeCell
- (instancetype)initWithStyle:(UITableViewCellStyle)s reuseIdentifier:(NSString *)r {
    if ((self = [super initWithStyle:s reuseIdentifier:r])) {
        self.backgroundColor = UIColor.clearColor;
        UIView *sel = [UIView new]; sel.backgroundColor = TVCard; self.selectedBackgroundView = sel;
        self.thumb = [UIImageView new];
        self.thumb.contentMode = UIViewContentModeScaleAspectFill; self.thumb.clipsToBounds = YES;
        self.thumb.layer.cornerRadius = 8; self.thumb.backgroundColor = TVCard;
        self.t = [UILabel new]; self.t.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]; self.t.textColor = UIColor.whiteColor;
        self.d = [UILabel new]; self.d.font = [UIFont systemFontOfSize:13]; self.d.textColor = [UIColor colorWithWhite:1 alpha:0.55]; self.d.numberOfLines = 2;
        self.bar = [UIProgressView new]; self.bar.progressTintColor = TVAccent; self.bar.trackTintColor = [UIColor colorWithWhite:0 alpha:0.6];
        for (UIView *v in @[self.thumb, self.t, self.d, self.bar]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.contentView addSubview:v]; }
        [NSLayoutConstraint activateConstraints:@[
            [self.thumb.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16],
            [self.thumb.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:8],
            [self.thumb.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-8],
            [self.thumb.widthAnchor constraintEqualToConstant:128],
            [self.thumb.heightAnchor constraintEqualToConstant:72],
            [self.bar.leadingAnchor constraintEqualToAnchor:self.thumb.leadingAnchor constant:6],
            [self.bar.trailingAnchor constraintEqualToAnchor:self.thumb.trailingAnchor constant:-6],
            [self.bar.bottomAnchor constraintEqualToAnchor:self.thumb.bottomAnchor constant:-6],
            [self.t.leadingAnchor constraintEqualToAnchor:self.thumb.trailingAnchor constant:12],
            [self.t.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-16],
            [self.t.topAnchor constraintEqualToAnchor:self.thumb.topAnchor constant:2],
            [self.d.leadingAnchor constraintEqualToAnchor:self.t.leadingAnchor],
            [self.d.trailingAnchor constraintEqualToAnchor:self.t.trailingAnchor],
            [self.d.topAnchor constraintEqualToAnchor:self.t.bottomAnchor constant:4],
        ]];
    }
    return self;
}
@end

@interface TVSeriesVC () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) TVItem *series;
@property (nonatomic, strong) NSArray<TVItem *> *episodes;
@property (nonatomic, strong) NSArray<NSNumber *> *seasons;
@property (nonatomic) int season;
@property (nonatomic, strong) NSDictionary *info;
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation TVSeriesVC

- (instancetype)initWithSeries:(TVItem *)s { if ((self = [super init])) { self.series = s; } return self; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = TVBg;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.table.backgroundColor = TVBg;
    self.table.dataSource = self; self.table.delegate = self;
    self.table.separatorColor = [UIColor colorWithWhite:1 alpha:0.06];
    [self.table registerClass:TVEpisodeCell.class forCellReuseIdentifier:@"e"];
    self.table.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.table];
    [NSLayoutConstraint activateConstraints:@[
        [self.table.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.table.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.table.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.table.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];
    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.spinner.color = UIColor.whiteColor;
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.spinner];
    [self.spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor].active = YES;
    [self.spinner.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:80].active = YES;
    [self.spinner startAnimating];
    [self updateFav];
    [self buildHeader];
    [TVStore.shared seriesInfo:self.series completion:^(NSDictionary *info, NSArray<TVItem *> *eps, NSString *err) {
        [self.spinner stopAnimating];
        self.info = info; self.episodes = eps;
        NSMutableOrderedSet *s = [NSMutableOrderedSet orderedSet];
        for (TVItem *e in eps) [s addObject:@(e.season)];
        self.seasons = s.array;
        // يبدأ من الموسم الذي توقفت عنده
        TVItem *last = [TVStore.shared recents:TVKindSeries].firstObject;
        self.season = self.seasons.firstObject.intValue;
        for (TVItem *e in eps) if ([e.uid isEqualToString:last.uid]) self.season = e.season;
        [self buildHeader];
        [self.table reloadData];
        if (err) [self presentViewController:TVAlert(nil, err) animated:YES completion:nil];
    }];
}

- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.table reloadData]; }

- (void)updateFav {
    BOOL f = [TVStore.shared isFav:self.series];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:f ? @"star.fill" : @"star"] style:UIBarButtonItemStylePlain target:self action:@selector(fav)];
}
- (void)fav { [TVStore.shared toggleFav:self.series]; [self updateFav]; }

- (UILabel *)lab:(NSString *)t size:(CGFloat)s weight:(UIFontWeight)w alpha:(CGFloat)a {
    UILabel *l = [UILabel new]; l.text = t; l.numberOfLines = 0;
    l.font = [UIFont systemFontOfSize:s weight:w]; l.textColor = [UIColor colorWithWhite:1 alpha:a];
    return l;
}

- (void)buildHeader {
    CGFloat W = self.view.bounds.size.width ?: UIScreen.mainScreen.bounds.size.width;
    UIView *h = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 10)];
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal; row.spacing = 16; row.alignment = UIStackViewAlignmentTop;
    UIImageView *cover = [UIImageView new];
    cover.contentMode = UIViewContentModeScaleAspectFill; cover.clipsToBounds = YES; cover.layer.cornerRadius = 10;
    cover.backgroundColor = TVCard;
    [cover.widthAnchor constraintEqualToConstant:110].active = YES;
    [cover.heightAnchor constraintEqualToConstant:165].active = YES;
    TVLogo(cover, self.info[@"cover"] ?: self.series.logo, self.series.name);
    UIStackView *col = [UIStackView new];
    col.axis = UILayoutConstraintAxisVertical; col.spacing = 6;
    [col addArrangedSubview:[self lab:self.series.name size:22 weight:UIFontWeightBold alpha:1]];
    NSMutableArray *bits = [NSMutableArray array];
    NSString *yr = self.series.year ?: ([self.info[@"releaseDate"] length] >= 4 ? [self.info[@"releaseDate"] substringToIndex:4] : nil);
    if (yr.intValue > 0) [bits addObject:TVNum(yr.intValue, 0)];
    double r = [(self.info[@"rating"] ?: self.series.rating) doubleValue];
    if (r > 0) [bits addObject:[NSString stringWithFormat:@"★ %@", TVNum(r > 10 ? r / 10 : r, 1)]];
    if (self.seasons.count) [bits addObject:TVCount(self.seasons.count, @"season")];
    if (self.episodes.count) [bits addObject:TVCount(self.episodes.count, @"episode")];
    if (bits.count) [col addArrangedSubview:[self lab:[bits componentsJoinedByString:@" · "] size:14 weight:UIFontWeightMedium alpha:0.8]];
    if ([self.info[@"genre"] length]) [col addArrangedSubview:[self lab:self.info[@"genre"] size:13 weight:UIFontWeightRegular alpha:0.55]];
    [row addArrangedSubview:cover]; [row addArrangedSubview:col];
    UIStackView *main = [UIStackView new];
    main.axis = UILayoutConstraintAxisVertical; main.spacing = 14;
    [main addArrangedSubview:row];
    NSString *plot = self.info[@"plot"] ?: self.series.plot;
    if (plot.length) [main addArrangedSubview:[self lab:plot size:15 weight:UIFontWeightRegular alpha:0.8]];
    if ([self.info[@"cast"] length]) [main addArrangedSubview:[self lab:[NSString stringWithFormat:L(@"البطولة: %@"), self.info[@"cast"]] size:13 weight:UIFontWeightRegular alpha:0.55]];
    if (self.seasons.count > 1) {
        NSMutableArray *acts = [NSMutableArray array];
        for (NSNumber *s in self.seasons) {
            UIAction *a = [UIAction actionWithTitle:[NSString stringWithFormat:L(@"الموسم %@"), TVNum(s.intValue, 0)] image:nil identifier:nil handler:^(UIAction *_) { self.season = s.intValue; [self buildHeader]; [self.table reloadData]; }];
            if (s.intValue == self.season) a.state = UIMenuElementStateOn;
            [acts addObject:a];
        }
        UIButtonConfiguration *c = [UIButtonConfiguration grayButtonConfiguration];
        c.title = [NSString stringWithFormat:L(@"الموسم %@"), TVNum(self.season, 0)];
        c.image = [UIImage systemImageNamed:@"chevron.down"]; c.imagePlacement = NSDirectionalRectEdgeTrailing; c.imagePadding = 8;
        c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
        UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:nil];
        b.menu = [UIMenu menuWithChildren:acts]; b.showsMenuAsPrimaryAction = YES;
        b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
        UIStackView *bw = [UIStackView new]; bw.alignment = UIStackViewAlignmentLeading; bw.axis = UILayoutConstraintAxisVertical;
        [bw addArrangedSubview:b];
        [main addArrangedSubview:bw];
    } else if (self.seasons.count == 1) {
        [main addArrangedSubview:[self lab:L(@"الحلقات") size:18 weight:UIFontWeightBold alpha:1]];
    }
    main.translatesAutoresizingMaskIntoConstraints = NO;
    [h addSubview:main];
    [NSLayoutConstraint activateConstraints:@[
        [main.topAnchor constraintEqualToAnchor:h.topAnchor constant:12],
        [main.leadingAnchor constraintEqualToAnchor:h.leadingAnchor constant:16],
        [main.trailingAnchor constraintEqualToAnchor:h.trailingAnchor constant:-16],
    ]];
    CGSize fit = [main systemLayoutSizeFittingSize:CGSizeMake(W - 32, 0) withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    h.frame = CGRectMake(0, 0, W, fit.height + 24);
    self.table.tableHeaderView = h;
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id)c {
    [super viewWillTransitionToSize:size withTransitionCoordinator:c];
    [c animateAlongsideTransition:nil completion:^(id _) { [self buildHeader]; }];
}

- (NSArray<TVItem *> *)current {
    NSMutableArray *a = [NSMutableArray array];
    for (TVItem *e in self.episodes) if (e.season == self.season) [a addObject:e];
    return a;
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return self.current.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    TVEpisodeCell *c = [t dequeueReusableCellWithIdentifier:@"e" forIndexPath:ip];
    TVItem *e = self.current[ip.row];
    NSString *num = e.episode ? [NSString stringWithFormat:L(@"الحلقة %@"), TVNum(e.episode, 0)] : @"";
    BOOL generic = [e.name hasPrefix:num] || !e.name.length;
    c.t.text = generic || !num.length ? (e.name.length ? e.name : num) : [NSString stringWithFormat:@"%@ · %@", num, e.name];
    c.d.text = e.plot.length ? e.plot : (e.rating.length ? e.rating : @"");
    TVLogo(c.thumb, e.logo ?: self.series.logo, @"▶");
    double pos = [TVStore.shared resumeFor:e.uid];
    c.bar.hidden = pos < 30;
    c.bar.progress = [TVStore.shared progressFor:e.uid];
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    TVItem *e = self.current[ip.row];
    if (!e.uid) e.uid = TVMD5(e.url ?: e.name);
    TVPlayItem(self, e, self.current);
}

@end
