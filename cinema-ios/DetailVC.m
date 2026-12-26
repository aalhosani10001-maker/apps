// صفحة الفيلم أو الحلقة: خلفية كبيرة متحركة، الشعار، الشارات، أزرار، القصة، الحلقات، الممثلون بصورهم، التفاصيل، الملف
#import "CN.h"

@interface CNDetailVC () <UIScrollViewDelegate>
@property (nonatomic, strong) CNItem *item;
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) UIImageView *backdrop;
@property (nonatomic, strong) NSLayoutConstraint *backTop;
@property (nonatomic) BOOL needsBuild;
@end

@implementation CNDetailVC

- (instancetype)initWithItem:(CNItem *)item { if ((self = [super init])) { self.item = item; } return self; }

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
    blur.titleTextAttributes = @{NSForegroundColorAttributeName: UIColor.whiteColor, NSFontAttributeName: CNFont(16, UIFontWeightBold)};
    self.navigationItem.standardAppearance = blur;
    self.navigationItem.scrollEdgeAppearance = clear;
    self.navigationItem.compactAppearance = blur;
    self.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeMinimal;
    self.scroll = [UIScrollView new];
    self.scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.scroll.delegate = self;
    self.scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.scroll];
    [NSLayoutConstraint activateConstraints:@[
        [self.scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    ]];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:CNLibraryChanged object:nil];
    [self build];
    if (!self.item.meta[@"imdb"]) [CNMeta.shared identify:self.item force:YES completion:nil];
    else [CNMeta.shared refresh:self.item];
}

- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (self.needsBuild) [self build]; }
- (void)viewDidDisappear:(BOOL)a { [super viewDidDisappear:a]; self.needsBuild = YES; }

- (void)changed:(NSNotification *)n {
    if (n.object && !([n.object isKindOfClass:CNItem.class] && [((CNItem *)n.object).key isEqualToString:self.item.key])) return;
    if (self.view.window) [self build]; else self.needsBuild = YES;
}

// تكبير الخلفية عند السحب للأسفل، وظهور العنوان في الشريط بعد تجاوزها
- (void)scrollViewDidScroll:(UIScrollView *)s {
    CGFloat y = s.contentOffset.y;
    self.backTop.constant = MIN(0, y);
    self.title = y > 260 ? self.item.displayTitle : nil;
}

- (UILabel *)label:(NSString *)t size:(CGFloat)s weight:(UIFontWeight)w alpha:(CGFloat)a {
    UILabel *l = [UILabel new];
    l.text = t; l.numberOfLines = 0;
    l.font = CNFont(s, w);
    l.textColor = [UIColor colorWithWhite:1 alpha:a];
    return l;
}

- (UIView *)roundButton:(NSString *)icon title:(NSString *)t on:(BOOL)on action:(void (^)(void))act {
    UIButtonConfiguration *c = [UIButtonConfiguration plainButtonConfiguration];
    c.image = [UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold]];
    c.imagePlacement = NSDirectionalRectEdgeTop; c.imagePadding = 7;
    c.baseForegroundColor = on ? CNAccent : UIColor.whiteColor;
    c.attributedTitle = [[NSAttributedString alloc] initWithString:t attributes:@{NSFontAttributeName: CNFont(11, UIFontWeightRegular), NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.75]}];
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *_) { act(); }]];
    return b;
}

- (UIView *)sectionTitle:(NSString *)t { UILabel *l = [self label:t size:18 weight:UIFontWeightBold alpha:1]; return l; }

- (void)build {
    self.needsBuild = NO;
    for (UIView *v in self.scroll.subviews) [v removeFromSuperview];
    CNItem *it = self.item;
    NSDictionary *m = it.meta;
    BOOL ep = CNIsEpisode(it);
    UILayoutGuide *cg = self.scroll.contentLayoutGuide, *fg = self.scroll.frameLayoutGuide;
    CGFloat W = self.view.bounds.size.width ?: UIScreen.mainScreen.bounds.size.width;
    CGFloat H = W >= 600 ? MIN(W * 0.5, 560) : MIN(MAX(W * 0.95, 360), 520);

    // الخلفية
    UIView *holder = [UIView new]; holder.clipsToBounds = YES; holder.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:holder];
    self.backdrop = [UIImageView new];
    self.backdrop.contentMode = UIViewContentModeScaleAspectFill; self.backdrop.clipsToBounds = YES;
    self.backdrop.backgroundColor = CNCard;
    self.backdrop.translatesAutoresizingMaskIntoConstraints = NO;
    [holder addSubview:self.backdrop];
    CNGradientView *top = [CNGradientView new], *bot = [CNGradientView new];
    [top setColors:@[[UIColor colorWithWhite:0 alpha:0.55], [UIColor colorWithWhite:0 alpha:0]] locations:@[@0, @1]];
    [bot setColors:@[[CNBg colorWithAlphaComponent:0], [CNBg colorWithAlphaComponent:0.8], CNBg] locations:@[@0.35, @0.78, @1]];
    for (UIView *v in @[top, bot]) { v.translatesAutoresizingMaskIntoConstraints = NO; [holder addSubview:v]; }
    self.backTop = [holder.topAnchor constraintEqualToAnchor:cg.topAnchor];
    [NSLayoutConstraint activateConstraints:@[
        self.backTop,
        [holder.leadingAnchor constraintEqualToAnchor:fg.leadingAnchor],
        [holder.trailingAnchor constraintEqualToAnchor:fg.trailingAnchor],
        [holder.bottomAnchor constraintEqualToAnchor:cg.topAnchor constant:H],
        [self.backdrop.topAnchor constraintEqualToAnchor:holder.topAnchor], [self.backdrop.bottomAnchor constraintEqualToAnchor:holder.bottomAnchor],
        [self.backdrop.leadingAnchor constraintEqualToAnchor:holder.leadingAnchor], [self.backdrop.trailingAnchor constraintEqualToAnchor:holder.trailingAnchor],
        [top.topAnchor constraintEqualToAnchor:holder.topAnchor], [top.leadingAnchor constraintEqualToAnchor:holder.leadingAnchor],
        [top.trailingAnchor constraintEqualToAnchor:holder.trailingAnchor], [top.heightAnchor constraintEqualToConstant:130],
        [bot.bottomAnchor constraintEqualToAnchor:holder.bottomAnchor], [bot.leadingAnchor constraintEqualToAnchor:holder.leadingAnchor],
        [bot.trailingAnchor constraintEqualToAnchor:holder.trailingAnchor], [bot.heightAnchor constraintEqualToAnchor:holder.heightAnchor multiplier:0.75],
    ]];
    NSString *bd = (ep ? m[@"still"] : nil) ?: CNBackdropURL(m);
    if (bd) [CNMeta.shared image:bd size:@"w1280" completion:^(UIImage *img) { self.backdrop.image = img; if (img) CNKenBurns(self.backdrop); }];
    else CNThumb(it, ^(UIImage *img) { self.backdrop.image = img; });

    self.stack = [UIStackView new];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 14;
    self.stack.alignment = UIStackViewAlignmentFill;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:self.stack];
    [NSLayoutConstraint activateConstraints:@[
        [self.stack.topAnchor constraintEqualToAnchor:cg.topAnchor constant:H - 120],
        [self.stack.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:20],
        [self.stack.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-20],
        [self.stack.bottomAnchor constraintEqualToAnchor:cg.bottomAnchor constant:-40],
        [cg.widthAnchor constraintEqualToAnchor:fg.widthAnchor],
    ]];

    // الشعار أو العنوان
    UILabel *titleL = [self label:ep ? (m[@"title"] ?: it.displayTitle) : it.displayTitle size:30 weight:UIFontWeightBold alpha:1];
    titleL.textAlignment = NSTextAlignmentCenter;
    UIImageView *logo = [UIImageView new];
    logo.contentMode = UIViewContentModeScaleAspectFit;
    logo.layer.shadowOpacity = 0.4; logo.layer.shadowRadius = 8; logo.layer.shadowOffset = CGSizeZero;
    [logo.heightAnchor constraintEqualToConstant:84].active = YES;
    logo.hidden = YES;
    [self.stack addArrangedSubview:logo];
    [self.stack addArrangedSubview:titleL];
    NSString *lg = CNLogoURL(m);
    if (lg) [CNMeta.shared image:lg size:@"logo" completion:^(UIImage *img) { if (img) { logo.image = img; logo.hidden = NO; titleL.hidden = YES; } }];
    if ([m[@"titleAr"] length] && ![m[@"titleAr"] isEqualToString:titleL.text]) {
        UILabel *ar = [self label:m[@"titleAr"] size:15 weight:UIFontWeightRegular alpha:0.7]; ar.textAlignment = NSTextAlignmentCenter;
        [self.stack addArrangedSubview:ar];
    }
    if (ep) {
        NSString *se = m[@"season"] ? [NSString stringWithFormat:L(@"الموسم %@ · الحلقة %@"), CNNum([m[@"season"] intValue], 0), CNNum([m[@"episode"] intValue], 0)] : @"";
        UILabel *e = [self label:[m[@"epTitle"] length] ? [NSString stringWithFormat:@"%@\n%@", se, m[@"epTitle"]] : se size:16 weight:UIFontWeightBold alpha:0.95];
        e.textAlignment = NSTextAlignmentCenter;
        [self.stack addArrangedSubview:e];
    }

    // سطر المعلومات + الشارات
    NSMutableArray *bits = [NSMutableArray array];
    if (m[@"year"]) [bits addObject:[NSString stringWithFormat:@"%d", [m[@"year"] intValue]]];
    double runMin = [m[@"runtime"] intValue] > 0 ? [m[@"runtime"] intValue] : it.duration / 60.0;
    if (runMin > 0) [bits addObject:CNRuntime(runMin)];
    NSMutableArray *gs = [NSMutableArray array];
    for (NSString *g in m[@"genres"]) { if (gs.count == 3) break; [gs addObject:CNGenre(g)]; }
    if (gs.count) [bits addObject:[gs componentsJoinedByString:@"، "]];
    if (bits.count) {
        UILabel *info = [self label:[bits componentsJoinedByString:@"  ·  "] size:13 weight:UIFontWeightRegular alpha:0.8];
        info.textAlignment = NSTextAlignmentCenter;
        [self.stack addArrangedSubview:info];
    }
    NSArray *badges = CNBadges(it);
    NSString *rating = [m[@"vote"] doubleValue] > 0 ? CNNum([m[@"vote"] doubleValue], 1) : nil;
    if (badges.count || rating) {
        UIView *row = CNBadgeRow(badges, rating);
        UIView *wrap = [UIView new];
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [wrap addSubview:row];
        [NSLayoutConstraint activateConstraints:@[[row.centerXAnchor constraintEqualToAnchor:wrap.centerXAnchor], [row.topAnchor constraintEqualToAnchor:wrap.topAnchor], [row.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor], [row.leadingAnchor constraintGreaterThanOrEqualToAnchor:wrap.leadingAnchor]]];
        [self.stack addArrangedSubview:wrap];
    }
    [self.stack setCustomSpacing:20 afterView:self.stack.arrangedSubviews.lastObject];

    // زر التشغيل الكبير مع التقدم
    double pos = it.resume, dur = it.duration;
    BOOL prog = CNInProgress(it);
    UIButtonConfiguration *pc = [UIButtonConfiguration filledButtonConfiguration];
    pc.baseBackgroundColor = UIColor.whiteColor; pc.baseForegroundColor = UIColor.blackColor;
    pc.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    pc.image = [UIImage systemImageNamed:@"play.fill"]; pc.imagePadding = 10;
    NSString *pt = prog ? [NSString stringWithFormat:L(@"متابعة · باقي %@"), CNRuntime((dur - pos) / 60.0).length ? CNRuntime((dur - pos) / 60.0) : CNTime(dur - pos)] : L(@"تشغيل");
    pc.attributedTitle = [[NSAttributedString alloc] initWithString:pt attributes:@{NSFontAttributeName: CNFont(17, UIFontWeightBold)}];
    pc.contentInsets = NSDirectionalEdgeInsetsMake(15, 20, 15, 20);
    UIButton *play = [UIButton buttonWithConfiguration:pc primaryAction:[UIAction actionWithHandler:^(UIAction *_) { CNPlay(self, self.item, NO); }]];
    [self.stack addArrangedSubview:play];
    if (prog && dur > 0) {
        UIProgressView *bar = [UIProgressView new];
        bar.progressTintColor = CNAccent; bar.trackTintColor = [UIColor colorWithWhite:1 alpha:0.2];
        bar.progress = pos / dur;
        [self.stack setCustomSpacing:8 afterView:play];
        [self.stack addArrangedSubview:bar];
    }

    // صف الأزرار الدائرية
    UIStackView *acts = [UIStackView new];
    acts.axis = UILayoutConstraintAxisHorizontal; acts.distribution = UIStackViewDistributionFillEqually;
    __weak CNDetailVC *ws = self;
    if (prog) [acts addArrangedSubview:[self roundButton:@"backward.end.fill" title:L(@"من البداية") on:NO action:^{ CNPlay(ws, ws.item, YES); }]];
    NSArray *tr = m[@"trailers"];
    if ([tr isKindOfClass:NSArray.class] && tr.count) [acts addArrangedSubview:[self roundButton:@"film" title:L(@"الإعلان") on:NO action:^{ CNShowTrailer(ws, tr.firstObject); }]];
    [acts addArrangedSubview:[self roundButton:@"captions.bubble" title:L(@"الترجمة") on:NO action:^{ [ws subs]; }]];
    BOOL w = CNWatched(it);
    [acts addArrangedSubview:[self roundButton:w ? @"checkmark.circle.fill" : @"checkmark.circle" title:w ? L(@"شوهد") : L(@"لم يُشاهد") on:w action:^{ CNSetWatched(ws.item, !CNWatched(ws.item)); }]];
    [acts addArrangedSubview:[self roundButton:@"ellipsis.circle" title:L(@"المزيد") on:NO action:^{ [ws more]; }]];
    [self.stack setCustomSpacing:18 afterView:self.stack.arrangedSubviews.lastObject];
    [self.stack addArrangedSubview:acts];

    if (!m) [self.stack addArrangedSubview:[self label:L(@"جاري جلب معلومات الفيلم… إذا لم تظهر خلال لحظات، اضغط «المزيد» ثم «تصحيح المعلومات» وابحث باسمه.") size:14 weight:UIFontWeightRegular alpha:0.6]];

    // القصة (تتوسع عند الضغط)
    NSString *ov = [m[@"epOverview"] length] ? m[@"epOverview"] : m[@"overview"];
    if (ov.length) {
        UILabel *o = [self label:ov size:15 weight:UIFontWeightRegular alpha:0.85];
        o.numberOfLines = 4;
        o.userInteractionEnabled = YES;
        [o addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(expand:)]];
        [self.stack setCustomSpacing:22 afterView:acts];
        [self.stack addArrangedSubview:o];
    }

    if (ep) [self addEpisodesRow];
    [self addCast:m[@"cast"]];

    // التفاصيل
    NSMutableArray *facts = [NSMutableArray array];
    if ([m[@"director"] length]) [facts addObject:@[L(@"الإخراج"), m[@"director"]]];
    if ([m[@"writer"] length]) [facts addObject:@[L(@"الكتابة"), m[@"writer"]]];
    if ([m[@"released"] length]) [facts addObject:@[L(@"تاريخ العرض"), m[@"released"]]];
    if ([m[@"country"] length]) [facts addObject:@[L(@"البلد"), m[@"country"]]];
    if ([m[@"awards"] length]) [facts addObject:@[L(@"الجوائز"), m[@"awards"]]];
    if (facts.count) {
        [self.stack setCustomSpacing:26 afterView:self.stack.arrangedSubviews.lastObject];
        [self.stack addArrangedSubview:[self sectionTitle:L(@"التفاصيل")]];
        for (NSArray *f in facts) {
            NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithString:[f[0] stringByAppendingString:@"\n"] attributes:@{NSFontAttributeName: CNFont(12, UIFontWeightRegular), NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.5]}];
            [s appendAttributedString:[[NSAttributedString alloc] initWithString:f[1] attributes:@{NSFontAttributeName: CNFont(14, UIFontWeightRegular), NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.9]}]];
            UILabel *l = [UILabel new]; l.numberOfLines = 0; l.attributedText = s;
            [self.stack addArrangedSubview:l];
        }
    }

    // بطاقة الملف
    NSArray *subs = [CNStore.shared subtitlesFor:it];
    UIView *card = [UIView new];
    card.backgroundColor = CNCard; card.layer.cornerRadius = 14; card.layer.cornerCurve = kCACornerCurveContinuous;
    NSMutableArray *lines = [NSMutableArray arrayWithObject:it.name ?: @""];
    if (CNSize(it.size).length) [lines addObject:[NSString stringWithFormat:L(@"الحجم: %@"), CNSize(it.size)]];
    if (dur > 0) [lines addObject:[NSString stringWithFormat:L(@"المدة: %@"), CNTime(dur)]];
    [lines addObject:[NSString stringWithFormat:L(@"الترجمات المحفوظة: %@"), CNNum(subs.count, 0)]];
    UILabel *fl = [self label:[lines componentsJoinedByString:@"\n"] size:12 weight:UIFontWeightRegular alpha:0.6];
    fl.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:fl];
    [NSLayoutConstraint activateConstraints:@[[fl.topAnchor constraintEqualToAnchor:card.topAnchor constant:14], [fl.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14], [fl.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14], [fl.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14]]];
    [self.stack setCustomSpacing:26 afterView:self.stack.arrangedSubviews.lastObject];
    [self.stack addArrangedSubview:[self sectionTitle:L(@"الملف")]];
    [self.stack addArrangedSubview:card];
}

- (void)expand:(UITapGestureRecognizer *)g {
    UILabel *l = (UILabel *)g.view;
    [UIView animateWithDuration:0.25 animations:^{ l.numberOfLines = l.numberOfLines ? 0 : 4; [self.stack layoutIfNeeded]; }];
}

- (UIScrollView *)hRow:(UIStackView **)out height:(CGFloat)h {
    UIScrollView *sv = [UIScrollView new];
    sv.showsHorizontalScrollIndicator = NO; sv.clipsToBounds = NO;
    [sv.heightAnchor constraintEqualToConstant:h].active = YES;
    UIStackView *row = [UIStackView new];
    row.spacing = 14; row.alignment = UIStackViewAlignmentTop;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [sv addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.leadingAnchor constraintEqualToAnchor:sv.contentLayoutGuide.leadingAnchor],
        [row.trailingAnchor constraintEqualToAnchor:sv.contentLayoutGuide.trailingAnchor],
        [row.topAnchor constraintEqualToAnchor:sv.contentLayoutGuide.topAnchor],
        [row.bottomAnchor constraintEqualToAnchor:sv.contentLayoutGuide.bottomAnchor],
        [row.heightAnchor constraintEqualToAnchor:sv.frameLayoutGuide.heightAnchor],
    ]];
    *out = row;
    return sv;
}

// الممثلون: دوائر بصورهم من آي إم دي بي، والضغط يبحث عن أفلامهم في مكتبتك
- (void)addCast:(NSArray *)cast {
    if (![cast isKindOfClass:NSArray.class] || !cast.count) return;
    [self.stack setCustomSpacing:26 afterView:self.stack.arrangedSubviews.lastObject];
    [self.stack addArrangedSubview:[self sectionTitle:L(@"البطولة")]];
    UIStackView *row;
    UIScrollView *sv = [self hRow:&row height:122];
    NSInteger n = 0;
    for (NSDictionary *c in cast) {
        if (![c isKindOfClass:NSDictionary.class] || ![c[@"name"] length] || ++n > 15) continue;
        NSString *name = c[@"name"];
        UIView *v = [UIView new];
        [v.widthAnchor constraintEqualToConstant:78].active = YES;
        UIImageView *img = [UIImageView new];
        img.contentMode = UIViewContentModeScaleAspectFill; img.clipsToBounds = YES;
        img.layer.cornerRadius = 37; img.backgroundColor = CNCard;
        img.image = [UIImage systemImageNamed:@"person.fill"]; img.tintColor = [UIColor colorWithWhite:1 alpha:0.25];
        img.contentMode = UIViewContentModeCenter;
        UILabel *l = [self label:name size:11 weight:UIFontWeightRegular alpha:0.85];
        l.numberOfLines = 2; l.textAlignment = NSTextAlignmentCenter;
        for (UIView *x in @[img, l]) { x.translatesAutoresizingMaskIntoConstraints = NO; [v addSubview:x]; }
        [NSLayoutConstraint activateConstraints:@[
            [img.topAnchor constraintEqualToAnchor:v.topAnchor], [img.centerXAnchor constraintEqualToAnchor:v.centerXAnchor],
            [img.widthAnchor constraintEqualToConstant:74], [img.heightAnchor constraintEqualToConstant:74],
            [l.topAnchor constraintEqualToAnchor:img.bottomAnchor constant:6], [l.leadingAnchor constraintEqualToAnchor:v.leadingAnchor], [l.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
        ]];
        [CNMeta.shared person:name completion:^(NSString *url, NSString *pid) {
            if (!url) return;
            [CNMeta.shared image:url size:@"w185" completion:^(UIImage *im) { if (im) { img.contentMode = UIViewContentModeScaleAspectFill; img.image = im; } }];
        }];
        v.userInteractionEnabled = YES;
        UITapGestureRecognizer *t = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(castTap:)];
        v.accessibilityLabel = name;
        [v addGestureRecognizer:t];
        [row addArrangedSubview:v];
    }
    [self.stack addArrangedSubview:sv];
}
- (void)castTap:(UITapGestureRecognizer *)g { [self.navigationController pushViewController:[[CNSearchVC alloc] initWithQuery:g.view.accessibilityLabel] animated:YES]; }

// حلقات نفس الموسم الموجودة في المكتبة
- (void)addEpisodesRow {
    NSString *k = CNShowKey(self.item);
    int season = [self.item.meta[@"season"] intValue];
    NSMutableArray *eps = [NSMutableArray array];
    for (CNItem *i in CNStore.shared.items) if (CNIsEpisode(i) && [CNShowKey(i) isEqualToString:k] && [i.meta[@"season"] intValue] == season && ![CNStore.shared folderOf:i]) [eps addObject:i];
    if (eps.count < 2) return;
    [self.stack setCustomSpacing:26 afterView:self.stack.arrangedSubviews.lastObject];
    [self.stack addArrangedSubview:[self sectionTitle:season ? [NSString stringWithFormat:L(@"حلقات الموسم %@"), CNNum(season, 0)] : L(@"الحلقات")]];
    UIStackView *row;
    UIScrollView *sv = [self hRow:&row height:150];
    for (CNItem *e in CNEpisodesSorted(eps)) {
        BOOL cur = [e.key isEqualToString:self.item.key];
        UIView *v = [UIView new];
        [v.widthAnchor constraintEqualToConstant:190].active = YES;
        UIImageView *img = [UIImageView new];
        img.contentMode = UIViewContentModeScaleAspectFill; img.clipsToBounds = YES;
        img.layer.cornerRadius = 10; img.backgroundColor = CNCard;
        if (cur) { img.layer.borderColor = CNAccent.CGColor; img.layer.borderWidth = 2; }
        UILabel *l = [self label:[NSString stringWithFormat:@"%@. %@", CNNum([e.meta[@"episode"] intValue], 0), e.meta[@"epTitle"] ?: e.name.stringByDeletingPathExtension] size:12 weight:cur ? UIFontWeightBold : UIFontWeightRegular alpha:0.9];
        l.numberOfLines = 2;
        UIProgressView *bar = [UIProgressView new];
        bar.progressTintColor = CNAccent; bar.trackTintColor = [UIColor colorWithWhite:0 alpha:0.5];
        bar.hidden = !CNInProgress(e); bar.progress = e.duration > 0 ? e.resume / e.duration : 0;
        UIImageView *chk = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill"]];
        chk.tintColor = UIColor.whiteColor; chk.hidden = !CNWatched(e);
        for (UIView *x in @[img, bar, chk, l]) { x.translatesAutoresizingMaskIntoConstraints = NO; [v addSubview:x]; }
        [NSLayoutConstraint activateConstraints:@[
            [img.topAnchor constraintEqualToAnchor:v.topAnchor], [img.leadingAnchor constraintEqualToAnchor:v.leadingAnchor], [img.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
            [img.heightAnchor constraintEqualToConstant:107],
            [bar.leadingAnchor constraintEqualToAnchor:img.leadingAnchor constant:8], [bar.trailingAnchor constraintEqualToAnchor:img.trailingAnchor constant:-8], [bar.bottomAnchor constraintEqualToAnchor:img.bottomAnchor constant:-8],
            [chk.topAnchor constraintEqualToAnchor:img.topAnchor constant:6], [chk.trailingAnchor constraintEqualToAnchor:img.trailingAnchor constant:-6],
            [l.topAnchor constraintEqualToAnchor:img.bottomAnchor constant:6], [l.leadingAnchor constraintEqualToAnchor:v.leadingAnchor], [l.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
        ]];
        NSString *st = e.meta[@"still"];
        if (st) [CNMeta.shared image:st size:@"w780" completion:^(UIImage *im) { img.image = im; }];
        else CNThumb(e, ^(UIImage *im) { img.image = im; });
        if (!cur) {
            UIButton *tap = [UIButton new];
            tap.translatesAutoresizingMaskIntoConstraints = NO;
            [v addSubview:tap];
            [NSLayoutConstraint activateConstraints:@[[tap.topAnchor constraintEqualToAnchor:v.topAnchor], [tap.bottomAnchor constraintEqualToAnchor:v.bottomAnchor], [tap.leadingAnchor constraintEqualToAnchor:v.leadingAnchor], [tap.trailingAnchor constraintEqualToAnchor:v.trailingAnchor]]];
            [tap addAction:[UIAction actionWithHandler:^(UIAction *_) { [self.navigationController pushViewController:[[CNDetailVC alloc] initWithItem:e] animated:YES]; }] forControlEvents:UIControlEventTouchUpInside];
        }
        [row addArrangedSubview:v];
    }
    [self.stack addArrangedSubview:sv];
}

- (void)subs {
    CNSubsVC *s = [[CNSubsVC alloc] initWithItem:self.item onLoaded:^(NSString *path) { [self build]; }];
    [self presentViewController:[[UINavigationController alloc] initWithRootViewController:s] animated:YES completion:nil];
}

- (void)more {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:self.item.displayTitle message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:L(@"تصحيح المعلومات") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self fix]; }]];
    NSString *imdb = self.item.meta[@"epImdb"] ?: self.item.meta[@"imdb"];
    if (imdb) [a addAction:[UIAlertAction actionWithTitle:L(@"فتح الصفحة في آي إم دي بي") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [UIApplication.sharedApplication openURL:[NSURL URLWithString:[@"https://www.imdb.com/title/" stringByAppendingString:imdb]] options:@{} completionHandler:nil];
    }]];
    NSArray *tr = self.item.meta[@"trailers"];
    if ([tr isKindOfClass:NSArray.class] && tr.count > 1) [a addAction:[UIAlertAction actionWithTitle:L(@"إعلان آخر") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { CNShowTrailer(self, tr[1]); }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حذف من المكتبة") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) {
        UIAlertController *c = [UIAlertController alertControllerWithTitle:L(@"حذف من المكتبة؟") message:self.item.path || self.item.vault ? L(@"سيُحذف ملف الفيلم من الجهاز.") : nil preferredStyle:UIAlertControllerStyleAlert];
        [c addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
        [c addAction:[UIAlertAction actionWithTitle:L(@"حذف") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) {
            [CNStore.shared removeItem:self.item deleteFile:self.item.path != nil || self.item.vault != nil];
            [self.navigationController popViewControllerAnimated:YES];
        }]];
        [self presentViewController:c animated:YES completion:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view;
    a.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

- (void)fix {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"تصحيح المعلومات") message:L(@"اكتب اسم الفيلم أو المسلسل") preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *t) { t.text = [CNMeta parseName:self.item.name][@"title"]; t.clearButtonMode = UITextFieldViewModeAlways; }];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"بحث") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSString *q = a.textFields.firstObject.text;
        if (!q.length) return;
        [CNMeta.shared search:q tv:NO completion:^(NSArray *res, NSString *err) {
            if (!res.count) { [self presentViewController:CNAlert(nil, err ?: L(@"لا توجد نتائج.")) animated:YES completion:nil]; return; }
            UIAlertController *s = [UIAlertController alertControllerWithTitle:L(@"اختر العمل الصحيح") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
            NSInteger n = 0;
            for (NSDictionary *r in res) {
                if (++n > 12) break;
                BOOL tv = [r[@"_tv"] boolValue];
                NSString *yr = r[@"year"] ? [NSString stringWithFormat:@"%d", [r[@"year"] intValue]] : @"";
                NSString *t = [NSString stringWithFormat:@"%@ %@ · %@", r[@"title"] ?: @"", yr.length ? [NSString stringWithFormat:@"(%@)", yr] : @"", tv ? L(@"مسلسل") : L(@"فيلم")];
                [s addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
                    [CNMeta.shared apply:r toItem:self.item completion:^(BOOL ok, NSString *e2) {
                        if (!ok) [self presentViewController:CNAlert(nil, e2 ?: L(@"تعذّر جلب المعلومات.")) animated:YES completion:nil];
                    }];
                }]];
            }
            [s addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
            s.popoverPresentationController.sourceView = self.view;
            s.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
            [self presentViewController:s animated:YES completion:nil];
        }];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
