#import "MN.h"
#import <UserNotifications/UserNotifications.h>

static NSString *typeName(NSString *t) {
    NSDictionary *m = @{@"FLATRATE": @"ضمن الاشتراك", @"FREE": @"مجاني", @"ADS": @"مجاني مع إعلانات", @"RENT": @"إيجار", @"BUY": @"شراء", @"CINEMA": @"في السينما"};
    return m[t] ?: t ?: @"";
}
static NSString *qualityName(NSString *q) { return [q isEqualToString:@"_4K"] ? @"4K" : [q isEqualToString:@"HD"] ? @"HD" : [q isEqualToString:@"SD"] ? @"SD" : nil; }
static NSString *votesText(NSInteger v) {
    if (v >= 1000000) return [NSString stringWithFormat:@"%.1f مليون تقييم", v / 1e6];
    if (v >= 1000) return [NSString stringWithFormat:@"%ld ألف تقييم", (long)(v / 1000)];
    if (v > 0) return [NSString stringWithFormat:@"%ld تقييم", (long)v];
    return @"";
}

static NSMapTable *epMap(void) { static NSMapTable *m; static dispatch_once_t o; dispatch_once(&o, ^{ m = [NSMapTable weakToStrongObjectsMapTable]; }); return m; }
static void objc_box(UIView *b, NSDictionary *e) { [epMap() setObject:e forKey:b]; }

@interface MNShade : UIView
@end
@implementation MNShade
+ (Class)layerClass { return CAGradientLayer.class; }
@end

@interface MNDetailVC () <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, strong) MNTitle *t;
@property (nonatomic, strong) NSArray<NSDictionary *> *seasons;
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) UIImageView *backdrop, *poster;
@property (nonatomic, strong) UILabel *story, *storyNote;
@property (nonatomic) BOOL showingOriginal;
@property (nonatomic, copy) NSString *translated;
@property (nonatomic, strong) UIStackView *episodesBox;
@property (nonatomic, strong) NSString *openSeason;
@property (nonatomic, strong) UIActivityIndicatorView *spin;
@property (nonatomic) BOOL userPickedSeason;
@property (nonatomic, strong) NSMutableDictionary *seasonCache;
@property (nonatomic, strong) UIView *progressBox;
@property (nonatomic, strong) NSArray<NSDictionary *> *cast;
@property (nonatomic, strong) NSArray<MNTitle *> *similar;
@property (nonatomic) BOOL castLoading, similarLoading, resolving, notFound;
@end

@implementation MNDetailVC
- (instancetype)initWithTitle:(MNTitle *)t { if ((self = [super init])) { _t = t; self.hidesBottomBarWhenPushed = NO; } return self; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MNBg;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentAutomatic;
    [self.view addSubview:self.scroll];
    self.stack = [UIStackView new];
    self.stack.axis = UILayoutConstraintAxisVertical; self.stack.spacing = 16;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:self.stack];
    [NSLayoutConstraint activateConstraints:@[
        [self.stack.topAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.topAnchor],
        [self.stack.bottomAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.bottomAnchor constant:-40],
        [self.stack.leadingAnchor constraintEqualToAnchor:self.scroll.frameLayoutGuide.leadingAnchor],
        [self.stack.trailingAnchor constraintEqualToAnchor:self.scroll.frameLayoutGuide.trailingAnchor],
    ]];
    self.spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spin.color = MNDim;
    if ([self.t.jwid hasPrefix:@"imdb:"] || !MNKindOf(self.t.jwid)) {
        // عمل من صفحة ممثل: نبحث عنه في مصدر المنصات أولاً
        self.resolving = YES;
        [self render];
        [self.spin startAnimating];
        [MNExtra resolve:self.t done:^(MNTitle *found) {
            self.resolving = NO;
            if (found) { self.t = found; [self start]; }
            else { self.notFound = YES; [self.spin stopAnimating]; [self render]; [self loadCast]; }
        }];
        return;
    }
    [self start];
}

- (void)start {
    [MNStore.shared clearNew:self.t.jwid];
    [self pickSeasonFromProgress];
    [self render];
    if (self.t.isShow) [MNAPI.shared showEpisodes:self.t.jwid done:^(NSArray *eps, NSString *err) {
        if (eps.count && !self.userPickedSeason) { NSString *before = self.openSeason; [self pickSeasonFromProgress]; if (![before isEqualToString:self.openSeason]) [self render]; else [self renderProgressOnly]; }
    }];
    [self.spin startAnimating];
    [MNAPI.shared details:self.t.jwid done:^(MNTitle *t, NSArray *seasons, NSString *err) {
        [self.spin stopAnimating];
        if (t) {
            if (!t.descAr && self.t.descAr) t.descAr = self.t.descAr;
            self.t = t; self.seasons = seasons;
            [self render];
        }
        [self loadCast];
        [self loadSimilar];
        // الرابط المباشر لكل منصة وتاريخ المغادرة والترجمة العربية
        if (t) [MNWatch enrich:self.t done:^(BOOL changed) { if (changed) [self render]; }];
    }];
}

- (void)loadCast {
    if (self.castLoading || self.cast || !MNKindOf(self.t.jwid)) return;
    self.castLoading = YES;
    [MNAPI.shared cast:self.t.jwid done:^(NSArray *people) { self.cast = people ?: @[]; if (people.count) [self render]; }];
}
- (void)loadSimilar {
    // 3.10: مشابه قريب فعلاً — من ترشيحات قاعدة الأفلام لنفس العمل، بنفس النوع (أنمي، كوري…) والتصنيف والتقييم
    if (self.similarLoading) return;
    NSString *kind = MNKindOf(self.t.jwid), *idn = MNTMDBId(self.t.jwid);
    if (!kind || !idn) return;
    self.similarLoading = YES;
    NSString *base = [NSString stringWithFormat:@"/%@/%@", kind, idn];
    __block NSDictionary *seed = nil; __block NSMutableArray *raw = [NSMutableArray array]; __block NSInteger left = 3;
    void (^finish)(void) = ^{
        if (--left > 0) return;
        NSArray *sg = [seed[@"genres"] isKindOfClass:NSArray.class] ? [seed[@"genres"] valueForKey:@"id"] : @[];
        NSString *lang = [seed[@"original_language"] isKindOfClass:NSString.class] ? seed[@"original_language"] : @"";
        NSArray *sc = [seed[@"origin_country"] isKindOfClass:NSArray.class] ? seed[@"origin_country"] : @[];
        BOOL anime = [sg containsObject:@16] && [lang isEqualToString:@"ja"];
        NSMutableArray *scored = [NSMutableArray array]; NSMutableSet *seen = [NSMutableSet setWithObject:self.t.jwid];
        for (NSDictionary *r in raw) {
            MNTitle *x = MNTitleFromTMDB(r, kind);
            if (!x || [seen containsObject:x.jwid]) continue;
            [seen addObject:x.jwid];
            NSArray *g = [r[@"genre_ids"] isKindOfClass:NSArray.class] ? r[@"genre_ids"] : @[];
            NSString *l = [r[@"original_language"] isKindOfClass:NSString.class] ? r[@"original_language"] : @"";
            NSArray *oc = [r[@"origin_country"] isKindOfClass:NSArray.class] ? r[@"origin_country"] : @[];
            NSInteger shared = 0; for (id gid in g) if ([sg containsObject:gid]) shared++;
            BOOL xAnime = [g containsObject:@16] && [l isEqualToString:@"ja"];
            if (anime != xAnime) continue;                                   // أنمي مع أنمي فقط
            if (([lang isEqualToString:@"ko"] || [lang isEqualToString:@"ar"] || [lang isEqualToString:@"tr"]) && ![l isEqualToString:lang]) continue;   // كوري مع كوري…
            if (sg.count && shared == 0) continue;
            double score = shared * 2 + ([l isEqualToString:lang] ? 2 : 0) + (sc.count && oc.count && [sc containsObject:oc.firstObject] ? 1 : 0) + [r[@"vote_average"] doubleValue] / 10.0;
            [scored addObject:@[@(score), x]];
        }
        [scored sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[0] compare:a[0]]; }];
        NSMutableArray *cand = [NSMutableArray array];
        for (NSArray *p in scored) { [cand addObject:p[1]]; if (cand.count >= 20) break; }
        if (!cand.count) return;
        // نعرضها فوراً، ثم نرتبها بالتقييم بعد ما توصل التقييمات
        self.similar = [cand subarrayWithRange:NSMakeRange(0, MIN(12, cand.count))]; [self render];
        [MNAPI.shared enrich:cand low:NO done:^{
            double mine = self.t.imdb;
            NSMutableArray *close = [NSMutableArray array], *rest = [NSMutableArray array];
            for (MNTitle *x in cand) {
                if (mine > 0 && x.imdb > 0 && fabs(x.imdb - mine) > 1.2) { [rest addObject:x]; continue; }   // تقييم قريب
                [close addObject:x];
            }
            if (close.count < 6) [close addObjectsFromArray:[rest subarrayWithRange:NSMakeRange(0, MIN(6 - close.count, rest.count))]];
            self.similar = [close subarrayWithRange:NSMakeRange(0, MIN(12, close.count))];
            if (self.similar.count) [self render];
        }];
    };
    [MNNet.shared getNow:MNTMDBURL(base, @{@"language": @"en-US"}) maxAge:7 * 86400 done:^(id j, NSString *e) { if ([j isKindOfClass:NSDictionary.class]) seed = j; finish(); }];
    for (NSString *p in @[@"recommendations", @"similar"])
        [MNNet.shared getNow:MNTMDBURL([base stringByAppendingFormat:@"/%@", p], @{@"language": @"en-US", @"page": @"1"}) maxAge:3 * 86400 done:^(id j, NSString *e) {
            if ([j isKindOfClass:NSDictionary.class] && [j[@"results"] isKindOfClass:NSArray.class]) [raw addObjectsFromArray:j[@"results"]];
            finish();
        }];
}

- (UILabel *)label:(NSString *)text size:(CGFloat)s weight:(UIFontWeight)w color:(UIColor *)c {
    UILabel *l = [UILabel new]; l.text = text; l.font = MNFont(s, w); l.textColor = c; l.numberOfLines = 0; l.textAlignment = NSTextAlignmentNatural;
    return l;
}
- (UIView *)padded:(UIView *)v { return [self padded:v h:16]; }
- (UIView *)padded:(UIView *)v h:(CGFloat)h {
    UIView *w = [UIView new];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [w addSubview:v];
    [NSLayoutConstraint activateConstraints:@[[v.topAnchor constraintEqualToAnchor:w.topAnchor], [v.bottomAnchor constraintEqualToAnchor:w.bottomAnchor],
                                              [v.leadingAnchor constraintEqualToAnchor:w.leadingAnchor constant:h], [v.trailingAnchor constraintEqualToAnchor:w.trailingAnchor constant:-h]]];
    return w;
}
- (UILabel *)section:(NSString *)t { UILabel *l = [self label:t size:19 weight:UIFontWeightBold color:MNText]; l.accessibilityTraits = UIAccessibilityTraitHeader; return l; }

- (void)render {
    CGPoint keep = self.scroll.contentOffset;
    [self build];
    // نحافظ على مكان التمرير بعد إعادة البناء
    [self.view layoutIfNeeded];
    CGFloat maxY = MAX(-self.scroll.adjustedContentInset.top, self.scroll.contentSize.height - self.scroll.bounds.size.height + self.scroll.adjustedContentInset.bottom);
    self.scroll.contentOffset = CGPointMake(keep.x, MIN(keep.y, maxY));
}
- (void)build {
    for (UIView *v in self.stack.arrangedSubviews) [v removeFromSuperview];
    MNTitle *t = self.t;
    self.title = nil;
    if (self.resolving || self.notFound) { [self buildPlaceholder]; return; }

    // الصورة الكبيرة مع تدرج
    UIView *hero = [UIView new];
    hero.clipsToBounds = YES;
    self.backdrop = [UIImageView new];
    self.backdrop.contentMode = UIViewContentModeScaleAspectFill; self.backdrop.clipsToBounds = YES;
    self.backdrop.translatesAutoresizingMaskIntoConstraints = NO; self.backdrop.backgroundColor = MNCard;
    [hero addSubview:self.backdrop];
    MNShade *shade = [MNShade new]; shade.translatesAutoresizingMaskIntoConstraints = NO; shade.userInteractionEnabled = NO;
    CAGradientLayer *g = (CAGradientLayer *)shade.layer;
    g.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.clearColor.CGColor, (id)MNBg.CGColor];
    g.locations = @[@0, @0.45, @1];
    [hero addSubview:shade];
    CGFloat heroH = MIN(self.view.bounds.size.width * 0.58, 340);
    [NSLayoutConstraint activateConstraints:@[[hero.heightAnchor constraintEqualToConstant:heroH],
        [self.backdrop.topAnchor constraintEqualToAnchor:hero.topAnchor], [self.backdrop.bottomAnchor constraintEqualToAnchor:hero.bottomAnchor],
        [self.backdrop.leadingAnchor constraintEqualToAnchor:hero.leadingAnchor], [self.backdrop.trailingAnchor constraintEqualToAnchor:hero.trailingAnchor],
        [shade.topAnchor constraintEqualToAnchor:hero.topAnchor], [shade.bottomAnchor constraintEqualToAnchor:hero.bottomAnchor],
        [shade.leadingAnchor constraintEqualToAnchor:hero.leadingAnchor], [shade.trailingAnchor constraintEqualToAnchor:hero.trailingAnchor]]];
    MNImage(self.backdrop, t.backdrop ?: t.poster, self.view.bounds.size.width);
    [self.stack addArrangedSubview:hero];

    // الملصق والعنوان
    UIStackView *head = [UIStackView new];
    head.axis = UILayoutConstraintAxisHorizontal; head.spacing = 14; head.alignment = UIStackViewAlignmentTop;
    self.poster = [UIImageView new];
    self.poster.contentMode = UIViewContentModeScaleAspectFill; self.poster.clipsToBounds = YES; self.poster.layer.cornerRadius = 10;
    self.poster.backgroundColor = MNCard2;
    [self.poster.widthAnchor constraintEqualToConstant:112].active = YES;
    [self.poster.heightAnchor constraintEqualToConstant:168].active = YES;
    MNImage(self.poster, t.poster, 112);
    [head addArrangedSubview:self.poster];
    UIStackView *info = [UIStackView new]; info.axis = UILayoutConstraintAxisVertical; info.spacing = 6;
    UILabel *name = [self label:t.title size:24 weight:UIFontWeightHeavy color:MNText];
    name.adjustsFontSizeToFitWidth = YES; name.minimumScaleFactor = 0.7;
    [info addArrangedSubview:name];
    NSMutableArray *meta = [NSMutableArray array];
    [meta addObject:t.isShow ? @"مسلسل" : @"فيلم"];
    if (t.year) [meta addObject:@(t.year).stringValue];
    if (t.isShow && t.seasons) [meta addObject:MNCount(t.seasons, @"season")];
    if (t.runtime) [meta addObject:t.runtime >= 60 && !t.isShow ? [NSString stringWithFormat:@"%ld س %ld د", (long)(t.runtime / 60), (long)(t.runtime % 60)] : [NSString stringWithFormat:@"%ld دقيقة", (long)t.runtime]];
    [info addArrangedSubview:[self label:[meta componentsJoinedByString:@" · "] size:14 weight:UIFontWeightMedium color:MNDim]];
    if (MNAgeLabel(t.age)) {
        UILabel *age = [self label:[@" " stringByAppendingFormat:@"%@ ", MNAgeLabel(t.age)] size:12 weight:UIFontWeightBold color:MNText];
        age.layer.borderColor = MNDim.CGColor; age.layer.borderWidth = 1; age.layer.cornerRadius = 4;
        UIStackView *row = [UIStackView new]; [row addArrangedSubview:age]; [row addArrangedSubview:[UIView new]];
        [info addArrangedSubview:row];
    }
    if (t.imdb > 0) {
        UIButton *imdb = [UIButton buttonWithType:UIButtonTypeCustom];
        NSMutableAttributedString *s = [[NSMutableAttributedString alloc] initWithString:@" IMDb " attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightHeavy], NSForegroundColorAttributeName: UIColor.blackColor, NSBackgroundColorAttributeName: MNGold}];
        [s appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"  %.1f", t.imdb] attributes:@{NSFontAttributeName: [UIFont monospacedDigitSystemFontOfSize:20 weight:UIFontWeightBold], NSForegroundColorAttributeName: MNText}]];
        [s appendAttributedString:[[NSAttributedString alloc] initWithString:@" / 10" attributes:@{NSFontAttributeName: MNFont(13, UIFontWeightRegular), NSForegroundColorAttributeName: MNDim}]];
        [imdb setAttributedTitle:s forState:UIControlStateNormal];
        imdb.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
        [imdb addTarget:self action:@selector(openIMDb) forControlEvents:UIControlEventTouchUpInside];
        [info addArrangedSubview:imdb];
        if (t.votes) [info addArrangedSubview:[self label:votesText(t.votes) size:12 weight:UIFontWeightRegular color:MNDim]];
    }
    [head addArrangedSubview:info];
    [self.stack addArrangedSubview:[self padded:head]];
    [self.stack setCustomSpacing:18 afterView:self.stack.arrangedSubviews.lastObject];
    [self.stack setCustomSpacing:-60 afterView:hero];

    // التصنيفات: الضغط على تصنيف يعرض أعمالاً منه
    if (t.genres.count) {
        UIScrollView *gs = [UIScrollView new]; gs.showsHorizontalScrollIndicator = NO; MNRTLStart(gs);
        UIStackView *gst = [UIStackView new]; gst.spacing = 8; gst.translatesAutoresizingMaskIntoConstraints = NO;
        [gs addSubview:gst];
        [NSLayoutConstraint activateConstraints:@[[gst.topAnchor constraintEqualToAnchor:gs.contentLayoutGuide.topAnchor], [gst.bottomAnchor constraintEqualToAnchor:gs.contentLayoutGuide.bottomAnchor],
            [gst.leadingAnchor constraintEqualToAnchor:gs.contentLayoutGuide.leadingAnchor constant:16], [gst.trailingAnchor constraintEqualToAnchor:gs.contentLayoutGuide.trailingAnchor constant:-16],
            [gst.heightAnchor constraintEqualToAnchor:gs.frameLayoutGuide.heightAnchor], [gs.heightAnchor constraintEqualToConstant:32]]];
        for (NSString *code in t.genres) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            [b setTitle:MNGenreName(code) forState:UIControlStateNormal];
            b.titleLabel.font = MNFont(14, UIFontWeightSemibold); [b setTitleColor:MNText forState:UIControlStateNormal];
            b.backgroundColor = MNCard2; b.layer.cornerRadius = 16; b.contentEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 14);
            b.accessibilityIdentifier = code;
            [b addTarget:self action:@selector(openGenre:) forControlEvents:UIControlEventTouchUpInside];
            [gst addArrangedSubview:b];
        }
        [self.stack addArrangedSubview:gs];
    }

    // أزرار المشاهدة
    [self.stack addArrangedSubview:[self padded:[self section:@"شاهد الآن"]]];
    NSArray *mine = t.myOffers;
    if (!mine.count) {
        UILabel *l = [self label:@"غير متوفر على منصاتك حالياً. أضفه لقائمتي ونبّهك إذا صار متاحاً." size:15 weight:UIFontWeightRegular color:MNDim];
        [self.stack addArrangedSubview:[self padded:l]];
    }
    for (MNOffer *o in mine) [self.stack addArrangedSubview:[self padded:[self offerButton:o big:YES]]];

    // أزرار قائمتي وشاهدته
    UIStackView *acts = [UIStackView new]; acts.spacing = 10; acts.distribution = UIStackViewDistributionFillEqually;
    BOOL in = [MNStore.shared inList:t.jwid], seen = [MNStore.shared watched:t.jwid];
    [acts addArrangedSubview:[self actionButton:in ? @"في قائمتي" : @"أضف لقائمتي" icon:in ? @"bookmark.fill" : @"bookmark" on:in sel:@selector(toggleList)]];
    [acts addArrangedSubview:[self actionButton:seen ? @"شاهدته" : @"علّمه كمشاهَد" icon:seen ? @"checkmark.circle.fill" : @"checkmark.circle" on:seen sel:@selector(toggleWatched)]];
    [acts addArrangedSubview:[self actionButton:@"الإعلان" icon:@"play.rectangle.fill" on:NO sel:@selector(playTrailer)]];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction target:self action:@selector(shareBar:)];
    [self.stack addArrangedSubview:[self padded:acts]];
    if (t.isShow) { UIView *pv = [self progressView]; if (pv) [self.stack addArrangedSubview:[self padded:pv]]; }
    [self.stack addArrangedSubview:[self padded:[self myRatingView]]];

    // القصة بالعربي
    [self.stack addArrangedSubview:[self padded:[self section:@"القصة"]]];
    self.story = [self label:@"" size:16 weight:UIFontWeightRegular color:MNText];
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new]; ps.lineSpacing = 5; ps.alignment = NSTextAlignmentNatural;
    self.story.attributedText = nil;
    [self.stack addArrangedSubview:[self padded:self.story]];
    self.storyNote = [self label:@"" size:12 weight:UIFontWeightRegular color:MNDim];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(toggleOriginal)];
    self.storyNote.userInteractionEnabled = YES; [self.storyNote addGestureRecognizer:tap];
    [self.stack addArrangedSubview:[self padded:self.storyNote]];
    [self fillStory];

    // المواسم والحلقات
    if (t.isShow && self.seasons.count) {
        [self.stack addArrangedSubview:[self padded:[self section:@"المواسم"]]];
        UIScrollView *ss = [UIScrollView new]; ss.showsHorizontalScrollIndicator = NO; MNRTLStart(ss);
        UIStackView *sst = [UIStackView new]; sst.spacing = 8; sst.translatesAutoresizingMaskIntoConstraints = NO;
        [ss addSubview:sst];
        [NSLayoutConstraint activateConstraints:@[[sst.topAnchor constraintEqualToAnchor:ss.contentLayoutGuide.topAnchor], [sst.bottomAnchor constraintEqualToAnchor:ss.contentLayoutGuide.bottomAnchor],
            [sst.leadingAnchor constraintEqualToAnchor:ss.contentLayoutGuide.leadingAnchor constant:16], [sst.trailingAnchor constraintEqualToAnchor:ss.contentLayoutGuide.trailingAnchor constant:-16],
            [sst.heightAnchor constraintEqualToAnchor:ss.frameLayoutGuide.heightAnchor], [ss.heightAnchor constraintEqualToConstant:54]]];
        for (NSDictionary *s in self.seasons) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            b.titleLabel.numberOfLines = 2; b.titleLabel.textAlignment = NSTextAlignmentCenter;
            BOOL cur = [s[@"id"] isEqualToString:self.openSeason];
            NSMutableAttributedString *a = [[NSMutableAttributedString alloc] initWithString:[NSString stringWithFormat:@"الموسم %@", s[@"n"]] attributes:@{NSFontAttributeName: MNFont(15, UIFontWeightBold), NSForegroundColorAttributeName: cur ? MNOnAccent : MNText}];
            if ([s[@"eps"] integerValue]) [a appendAttributedString:[[NSAttributedString alloc] initWithString:[@"\n" stringByAppendingString:MNCount([s[@"eps"] integerValue], @"episode")] attributes:@{NSFontAttributeName: MNFont(11, UIFontWeightRegular), NSForegroundColorAttributeName: cur ? MNOnAccent : MNDim}]];
            [b setAttributedTitle:a forState:UIControlStateNormal];
            b.backgroundColor = [s[@"id"] isEqualToString:self.openSeason] ? MNAccent : MNCard2;
            b.layer.cornerRadius = 12; b.contentEdgeInsets = UIEdgeInsetsMake(4, 16, 4, 16);
            b.accessibilityIdentifier = s[@"id"];
            [b addTarget:self action:@selector(openSeason:) forControlEvents:UIControlEventTouchUpInside];
            [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(ratePart:)]];
            NSInteger sr = MNPartRating(s[@"id"]);
            if (sr) { NSMutableAttributedString *aa = [[b attributedTitleForState:UIControlStateNormal] mutableCopy]; [aa appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"  ★%ld", (long)sr] attributes:@{NSFontAttributeName: MNFont(12, UIFontWeightBold), NSForegroundColorAttributeName: MNGold}]]; [b setAttributedTitle:aa forState:UIControlStateNormal]; }
            [sst addArrangedSubview:b];
        }
        [self.stack addArrangedSubview:ss];
        self.episodesBox = [UIStackView new]; self.episodesBox.axis = UILayoutConstraintAxisVertical; self.episodesBox.spacing = 8;
        [self.stack addArrangedSubview:[self padded:self.episodesBox]];
        if (!self.openSeason) {
            // نفتح الموسم الذي توقف عنده المستخدم، أو الأخير
            NSDictionary *pick = self.seasons.lastObject;
            self.openSeason = pick[@"id"];
            [self build];
            return;
        }
        [self loadEpisodes];
    }

    [self addCast];
    [self addSimilar];

    // منصات أخرى
    NSArray *others = t.otherOffers;
    if (others.count) {
        [self.stack addArrangedSubview:[self padded:[self section:@"متوفر أيضاً على"]]];
        for (MNOffer *o in others) [self.stack addArrangedSubview:[self padded:[self offerButton:o big:NO]]];
    }
    [self.stack addArrangedSubview:[self padded:self.spin]];
}

- (UIButton *)offerButton:(MNOffer *)o big:(BOOL)big {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.backgroundColor = big ? MNCard2 : MNCard; b.layer.cornerRadius = 14;
    [b.heightAnchor constraintEqualToConstant:big ? 64 : 50].active = YES;
    UIImageView *iv = [UIImageView new]; iv.layer.cornerRadius = 8; iv.clipsToBounds = YES; iv.translatesAutoresizingMaskIntoConstraints = NO;
    MNImage(iv, o.icon ?: [MNStore.shared packageInfo:o.pkg][@"icon"], big ? 42 : 32);
    [b addSubview:iv];
    UIStackView *txt = [UIStackView new]; txt.axis = UILayoutConstraintAxisVertical; txt.spacing = 2; txt.translatesAutoresizingMaskIntoConstraints = NO; txt.userInteractionEnabled = NO;
    UILabel *l1 = [self label:big ? [NSString stringWithFormat:@"شاهد على %@", MNPlatformName(o.name)] : MNPlatformName(o.name) size:big ? 17 : 15 weight:UIFontWeightBold color:MNText];
    l1.numberOfLines = 1;
    NSMutableArray *bits = [NSMutableArray arrayWithObject:typeName(o.type)];
    if (qualityName(o.quality)) [bits addObject:qualityName(o.quality)];
    if (o.arabicAudio) [bits addObject:@"دبلجة عربية"];
    else if (o.arabicSubs) [bits addObject:@"ترجمة عربية"];
    NSInteger leave = MNDaysUntil(o.availableTo);
    BOOL leaving = leave != NSNotFound && leave >= 0 && leave <= 30;
    if (leaving) [bits insertObject:leave == 0 ? @"آخر يوم اليوم" : [NSString stringWithFormat:@"يغادر بعد %@", leave == 1 ? @"يوم" : leave == 2 ? @"يومين" : [NSString stringWithFormat:@"%ld أيام", (long)leave]] atIndex:0];
    UILabel *l2 = [self label:[bits componentsJoinedByString:@" · "] size:12 weight:leaving ? UIFontWeightBold : UIFontWeightRegular color:leaving ? [UIColor colorWithRed:1 green:0.55 blue:0.45 alpha:1] : MNDim];
    l2.numberOfLines = 1;
    [txt addArrangedSubview:l1]; [txt addArrangedSubview:l2];
    [b addSubview:txt];
    UIImageView *go = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:big ? @"play.circle.fill" : @"arrow.up.forward.app"]];
    go.tintColor = big ? MNAccent : MNDim; go.translatesAutoresizingMaskIntoConstraints = NO; go.contentMode = UIViewContentModeScaleAspectFit;
    [b addSubview:go];
    CGFloat s = big ? 42 : 32;
    [NSLayoutConstraint activateConstraints:@[
        [iv.leadingAnchor constraintEqualToAnchor:b.leadingAnchor constant:12], [iv.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        [iv.widthAnchor constraintEqualToConstant:s], [iv.heightAnchor constraintEqualToConstant:s],
        [txt.leadingAnchor constraintEqualToAnchor:iv.trailingAnchor constant:12], [txt.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        [txt.trailingAnchor constraintLessThanOrEqualToAnchor:go.leadingAnchor constant:-8],
        [go.trailingAnchor constraintEqualToAnchor:b.trailingAnchor constant:-14], [go.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        [go.widthAnchor constraintEqualToConstant:big ? 30 : 20], [go.heightAnchor constraintEqualToConstant:big ? 30 : 20]]];
    b.accessibilityLabel = [NSString stringWithFormat:@"%@، %@", l1.text, l2.text];
    b.layer.name = [NSString stringWithFormat:@"%@|%@", o.pkg, o.type];
    [b addTarget:self action:@selector(openOffer:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (void)openOffer:(UIButton *)b {
    [[UIImpactFeedbackGenerator new] impactOccurred];
    for (MNOffer *o in self.t.offers) if ([[NSString stringWithFormat:@"%@|%@", o.pkg, o.type] isEqualToString:b.layer.name]) { [MNWatch open:self.t offer:o]; return; }
}

- (UIButton *)actionButton:(NSString *)t icon:(NSString *)icon on:(BOOL)on sel:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIStackView *v = [UIStackView new]; v.axis = UILayoutConstraintAxisVertical; v.alignment = UIStackViewAlignmentCenter; v.spacing = 4; v.userInteractionEnabled = NO;
    v.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold]]];
    iv.tintColor = on ? MNAccent : MNText;
    UILabel *l = [self label:t size:12 weight:UIFontWeightSemibold color:on ? MNAccent : MNText]; l.textAlignment = NSTextAlignmentCenter; l.numberOfLines = 1;
    l.adjustsFontSizeToFitWidth = YES; l.minimumScaleFactor = 0.7;
    [v addArrangedSubview:iv]; [v addArrangedSubview:l];
    [b addSubview:v];
    b.backgroundColor = MNCard; b.layer.cornerRadius = 12;
    [NSLayoutConstraint activateConstraints:@[[v.centerXAnchor constraintEqualToAnchor:b.centerXAnchor], [v.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
        [v.widthAnchor constraintLessThanOrEqualToAnchor:b.widthAnchor constant:-8], [b.heightAnchor constraintEqualToConstant:62]]];
    b.accessibilityLabel = t;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

// عمل من آي إم دي بي لم نجده في المنصات
- (void)buildPlaceholder {
    MNTitle *t = self.t;
    UIStackView *head = [UIStackView new]; head.spacing = 14; head.alignment = UIStackViewAlignmentTop;
    UIImageView *p = [UIImageView new]; p.contentMode = UIViewContentModeScaleAspectFill; p.clipsToBounds = YES; p.layer.cornerRadius = 10; p.backgroundColor = MNCard2;
    [p.widthAnchor constraintEqualToConstant:112].active = YES; [p.heightAnchor constraintEqualToConstant:168].active = YES;
    MNImage(p, t.poster, 112);
    [head addArrangedSubview:p];
    UIStackView *info = [UIStackView new]; info.axis = UILayoutConstraintAxisVertical; info.spacing = 6;
    [info addArrangedSubview:[self label:t.title size:22 weight:UIFontWeightHeavy color:MNText]];
    NSString *meta = [NSString stringWithFormat:@"%@%@", t.isShow ? @"مسلسل" : @"فيلم", t.year ? [NSString stringWithFormat:@" · %ld", (long)t.year] : @""];
    [info addArrangedSubview:[self label:meta size:14 weight:UIFontWeightMedium color:MNDim]];
    if (t.imdb > 0) [info addArrangedSubview:[self label:[NSString stringWithFormat:@"آي إم دي بي %.1f", t.imdb] size:15 weight:UIFontWeightBold color:MNGold]];
    [head addArrangedSubview:info];
    UIView *top = [UIView new]; [top.heightAnchor constraintEqualToConstant:12].active = YES;
    [self.stack addArrangedSubview:top];
    [self.stack addArrangedSubview:[self padded:head]];
    if (self.resolving) { [self.stack addArrangedSubview:[self padded:self.spin]]; return; }
    [self.stack addArrangedSubview:[self padded:[self label:@"هذا العمل غير متوفر حالياً على المنصات في دولتك، أو لم نجده في مصدر البيانات." size:15 weight:UIFontWeightRegular color:MNDim]]];
    UIStackView *acts = [UIStackView new]; acts.spacing = 10; acts.distribution = UIStackViewDistributionFillEqually;
    [acts addArrangedSubview:[self actionButton:@"صفحته في آي إم دي بي" icon:@"safari" on:NO sel:@selector(openIMDb)]];
    [acts addArrangedSubview:[self actionButton:@"الإعلان" icon:@"play.rectangle" on:NO sel:@selector(playTrailer)]];
    [self.stack addArrangedSubview:[self padded:acts]];
    [self addCast];
}

#pragma mark الممثلون والمشابه والتقييم
- (void)addCast {
    if (!self.cast.count) return;
    [self.stack addArrangedSubview:[self padded:[self section:@"الممثلون"]]];
    UIScrollView *cs = [UIScrollView new]; cs.showsHorizontalScrollIndicator = NO; MNRTLStart(cs);
    UIStackView *row = [UIStackView new]; row.spacing = 14; row.alignment = UIStackViewAlignmentTop; row.translatesAutoresizingMaskIntoConstraints = NO;
    [cs addSubview:row];
    [NSLayoutConstraint activateConstraints:@[[row.topAnchor constraintEqualToAnchor:cs.contentLayoutGuide.topAnchor], [row.bottomAnchor constraintEqualToAnchor:cs.contentLayoutGuide.bottomAnchor],
        [row.leadingAnchor constraintEqualToAnchor:cs.contentLayoutGuide.leadingAnchor constant:16], [row.trailingAnchor constraintEqualToAnchor:cs.contentLayoutGuide.trailingAnchor constant:-16],
        [row.heightAnchor constraintEqualToAnchor:cs.frameLayoutGuide.heightAnchor], [cs.heightAnchor constraintEqualToConstant:128]]];
    for (NSUInteger i = 0; i < MIN(20, self.cast.count); i++) {
        NSDictionary *p = self.cast[i];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = i;
        [b.widthAnchor constraintEqualToConstant:78].active = YES; [b.heightAnchor constraintEqualToConstant:128].active = YES;
        UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectMake(5, 0, 68, 68)];
        iv.layer.cornerRadius = 34; iv.clipsToBounds = YES; iv.contentMode = UIViewContentModeScaleAspectFill; iv.backgroundColor = MNCard2;
        if (p[@"photo"]) MNImage(iv, p[@"photo"], 68);
        else { iv.image = [UIImage systemImageNamed:@"person.fill"]; iv.tintColor = MNDim; iv.contentMode = UIViewContentModeCenter; }
        [b addSubview:iv];
        UILabel *n = [[UILabel alloc] initWithFrame:CGRectMake(0, 72, 78, 32)]; n.text = p[@"name"]; n.font = MNFont(12, UIFontWeightSemibold); n.textColor = MNText; n.numberOfLines = 2; n.textAlignment = NSTextAlignmentCenter;
        [b addSubview:n];
        if (p[@"role"]) { UILabel *r = [[UILabel alloc] initWithFrame:CGRectMake(0, 104, 78, 16)]; r.text = p[@"role"]; r.font = MNFont(10, UIFontWeightRegular); r.textColor = MNDim; r.textAlignment = NSTextAlignmentCenter; [b addSubview:r]; }
        b.accessibilityLabel = p[@"role"] ? [NSString stringWithFormat:@"%@ بدور %@", p[@"name"], p[@"role"]] : p[@"name"];
        [b addTarget:self action:@selector(openPerson:) forControlEvents:UIControlEventTouchUpInside];
        [row addArrangedSubview:b];
    }
    [self.stack addArrangedSubview:cs];
}
- (void)openPerson:(UIButton *)b {
    NSDictionary *p = self.cast[b.tag];
    [self.navigationController pushViewController:[[MNPersonVC alloc] initWithName:p[@"name"] imdbId:p[@"id"] photo:p[@"photo"]] animated:YES];
}
- (void)addSimilar {
    if (!self.similar.count) return;
    [self.stack addArrangedSubview:[self padded:[self section:@"أعمال مشابهة"]]];
    UICollectionView *cv = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:MNRowLayout()];
    cv.backgroundColor = MNBg; cv.showsHorizontalScrollIndicator = NO; cv.dataSource = self; cv.delegate = self;
    [cv registerClass:MNPosterCell.class forCellWithReuseIdentifier:@"c"];
    [cv.heightAnchor constraintEqualToConstant:154].active = YES;
    __weak typeof(self) ws = self;
    MNAttachLongPress(cv, ^NSArray *{ return ws.similar; }, ^UIViewController *{ return ws; });
    [self.stack addArrangedSubview:cv]; MNRTLStart(cv);
}
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return self.similar.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    MNPosterCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"c" forIndexPath:ip]; [c show:self.similar[ip.item]]; return c;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    [self.navigationController pushViewController:[[MNDetailVC alloc] initWithTitle:self.similar[ip.item]] animated:YES];
}

// تقييمي من 5 نجوم وملاحظة
- (UIView *)myRatingView {
    UIView *box = [UIView new]; box.backgroundColor = MNCard; box.layer.cornerRadius = 14;
    UIStackView *v = [UIStackView new]; v.axis = UILayoutConstraintAxisVertical; v.spacing = 8; v.translatesAutoresizingMaskIntoConstraints = NO;
    [v addArrangedSubview:[self label:@"تقييمي" size:15 weight:UIFontWeightBold color:MNText]];
    UIStackView *stars = [UIStackView new]; stars.spacing = 6;
    NSInteger r = [MNStore.shared myRating:self.t.jwid];
    for (NSInteger i = 1; i <= 5; i++) {
        UIButton *s = [UIButton buttonWithType:UIButtonTypeSystem];
        [s setImage:[UIImage systemImageNamed:i <= r ? @"star.fill" : @"star" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
        s.tintColor = i <= r ? MNGold : MNDim; s.tag = i;
        s.accessibilityLabel = [NSString stringWithFormat:@"%ld من 5", (long)i];
        [s addTarget:self action:@selector(rate:) forControlEvents:UIControlEventTouchUpInside];
        [stars addArrangedSubview:s];
    }
    [stars addArrangedSubview:[UIView new]];
    [v addArrangedSubview:stars];
    NSString *note = [MNStore.shared myNote:self.t.jwid];
    UIButton *nb = [UIButton buttonWithType:UIButtonTypeSystem];
    [nb setTitle:note.length ? [@"📝 " stringByAppendingString:note] : @"+ أضف ملاحظة" forState:UIControlStateNormal];
    nb.titleLabel.font = MNFont(14, UIFontWeightRegular); nb.titleLabel.numberOfLines = 0;
    [nb setTitleColor:note.length ? [MNText colorWithAlphaComponent:0.85] : MNAccent forState:UIControlStateNormal];
    nb.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    [nb addTarget:self action:@selector(editNote) forControlEvents:UIControlEventTouchUpInside];
    [v addArrangedSubview:nb];
    // 4.0: القوائم الخاصة
    NSMutableArray *inLists = [NSMutableArray array];
    for (NSDictionary *l in MNCustomLists()) if ([[l[@"items"] valueForKey:@"jwid"] containsObject:self.t.jwid]) [inLists addObject:l[@"name"]];
    UIButton *lb = [UIButton buttonWithType:UIButtonTypeSystem];
    [lb setTitle:inLists.count ? [@"📂 في: " stringByAppendingString:[inLists componentsJoinedByString:@"، "]] : @"+ أضف لقائمة خاصة" forState:UIControlStateNormal];
    lb.titleLabel.font = MNFont(14, UIFontWeightRegular); lb.titleLabel.numberOfLines = 0;
    [lb setTitleColor:inLists.count ? [MNText colorWithAlphaComponent:0.85] : MNAccent forState:UIControlStateNormal];
    lb.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    [lb addTarget:self action:@selector(addToCustom:) forControlEvents:UIControlEventTouchUpInside];
    [v addArrangedSubview:lb];
    [box addSubview:v];
    [NSLayoutConstraint activateConstraints:@[[v.topAnchor constraintEqualToAnchor:box.topAnchor constant:12], [v.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-10],
        [v.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14], [v.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14]]];
    return box;
}
- (void)rate:(UIButton *)b {
    NSInteger cur = [MNStore.shared myRating:self.t.jwid];
    [MNStore.shared setMyRating:cur == b.tag ? 0 : b.tag title:self.t];
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self render];
}
- (void)editNote {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"ملاحظتي" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) { f.text = [MNStore.shared myNote:self.t.jwid]; f.placeholder = @"مثلاً: رشّحه لي صديقي"; f.textAlignment = NSTextAlignmentRight; }];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"حفظ" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [MNStore.shared setMyNote:[a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] jwid:self.t.jwid];
        [self render];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)playTrailer {
    [MNAPI.shared trailer:self.t done:^(NSString *url) { MNOpenURL(url); }];
}

#pragma mark القصة
- (void)setStoryText:(NSString *)s {
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new]; ps.lineSpacing = 6;
    BOOL ar = [s rangeOfCharacterFromSet:[NSCharacterSet characterSetWithRange:NSMakeRange(0x0600, 0x100)]].location != NSNotFound;
    ps.alignment = ar ? NSTextAlignmentRight : NSTextAlignmentLeft;
    ps.baseWritingDirection = ar ? NSWritingDirectionRightToLeft : NSWritingDirectionLeftToRight;
    self.story.attributedText = [[NSAttributedString alloc] initWithString:s ?: @"" attributes:@{NSFontAttributeName: MNFont(16, UIFontWeightRegular), NSForegroundColorAttributeName: MNText, NSParagraphStyleAttributeName: ps}];
}
- (void)fillStory {
    MNTitle *t = self.t;
    if (MNEn()) { [self setStoryText:t.descEn ?: t.descAr ?: @"لا يوجد وصف لهذا العمل بعد."]; self.storyNote.text = nil; return; }   // 4.4: بالإنجليزي النص الأصلي
    if (self.showingOriginal && t.descEn) { [self setStoryText:t.descEn]; self.storyNote.text = @"النص الأصلي — اضغط هنا للعربي"; return; }
    if (t.descAr) { [self setStoryText:t.descAr]; self.storyNote.text = t.descEn ? @"اضغط هنا لعرض النص الأصلي" : nil; return; }
    if (!t.descEn) { [self setStoryText:@"لا يوجد وصف لهذا العمل بعد."]; self.storyNote.text = nil; return; }
    if (self.translated) { [self setStoryText:self.translated]; self.storyNote.text = @"ترجمة تلقائية — اضغط هنا لعرض النص الأصلي"; return; }
    [self setStoryText:@"جارٍ الترجمة للعربي…"]; self.storyNote.text = nil;
    NSString *src = t.descEn;
    MNTranslate(src, ^(NSString *ar) {
        if (![self.t.descEn isEqualToString:src]) return;
        if (ar) { self.translated = ar; self.t.descAr = ar; [MNStore.shared updateStored:self.t]; } else { self.showingOriginal = YES; }
        [self fillStory];
        if (!ar) self.storyNote.text = @"تعذّرت الترجمة الآن، هذا النص الأصلي";
    });
}
- (void)toggleOriginal { if (!self.t.descEn) return; self.showingOriginal = !self.showingOriginal; [self fillStory]; }

#pragma mark الحلقات
- (void)openSeason:(UIButton *)b { self.userPickedSeason = YES; self.openSeason = b.accessibilityIdentifier; [self render]; }
// نفتح موسم الحلقة التالية التي لم أشاهدها
- (void)pickSeasonFromProgress {
    NSDictionary *next = [MNStore.shared nextEpisode:self.t.jwid];
    if ([next[@"season"] length]) self.openSeason = next[@"season"];
}
- (void)renderProgressOnly { [self render]; }

// شريط «الحلقة التالية» للمسلسلات
- (UIView *)progressView {
    MNStore *st = MNStore.shared;
    NSArray *eps = [st episodesOf:self.t.jwid];
    if (!eps.count) return nil;
    NSDictionary *next = [st nextEpisode:self.t.jwid];
    NSInteger seen = 0; for (NSDictionary *e in eps) if ([st episodeSeen:e[@"id"]]) seen++;
    UIView *box = [UIView new]; box.backgroundColor = MNCard; box.layer.cornerRadius = 14;
    UIStackView *v = [UIStackView new]; v.axis = UILayoutConstraintAxisVertical; v.spacing = 6; v.translatesAutoresizingMaskIntoConstraints = NO;
    NSString *head; NSString *sub = nil; BOOL canMark = NO;
    NSInteger nd = MNDaysUntil(next[@"date"]);
    if (!next) head = seen ? @"شاهدت كل الحلقات المتوفرة 🎉" : @"لا توجد حلقات";
    else if (nd != NSNotFound && nd > 0) { head = [NSString stringWithFormat:@"التالية: %@", MNEpCode(next)]; sub = [NSString stringWithFormat:@"%@ — %@", MNCountdown(nd), next[@"title"] ?: @""]; }
    else { head = [NSString stringWithFormat:@"%@: %@", seen ? @"التالية" : @"ابدأ من", MNEpCode(next)]; sub = next[@"title"]; canMark = YES; }
    UILabel *h = [self label:head size:16 weight:UIFontWeightBold color:MNText];
    [v addArrangedSubview:h];
    if (sub.length) [v addArrangedSubview:[self label:sub size:13 weight:UIFontWeightRegular color:MNDim]];
    UIProgressView *pv = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    pv.progressTintColor = MNAccent; pv.trackTintColor = MNCard2; pv.progress = eps.count ? (float)seen / eps.count : 0;
    [v addArrangedSubview:pv];
    [v addArrangedSubview:[self label:[NSString stringWithFormat:@"شاهدت %ld من %@", (long)seen, MNCount(eps.count, @"episode")] size:12 weight:UIFontWeightRegular color:MNDim]];
    [box addSubview:v];
    NSMutableArray *cons = [NSMutableArray arrayWithArray:@[[v.topAnchor constraintEqualToAnchor:box.topAnchor constant:14], [v.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-14], [v.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14]]];
    if (canMark) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:@" شاهدتها" forState:UIControlStateNormal];
        [b setImage:[UIImage systemImageNamed:@"checkmark.circle.fill"] forState:UIControlStateNormal];
        b.titleLabel.font = MNFont(14, UIFontWeightBold); b.tintColor = MNOnAccent; [b setTitleColor:MNOnAccent forState:UIControlStateNormal]; b.backgroundColor = MNAccent; b.layer.cornerRadius = 10;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 12); b.translatesAutoresizingMaskIntoConstraints = NO;
        b.accessibilityIdentifier = next[@"id"];
        [b addTarget:self action:@selector(markNext:) forControlEvents:UIControlEventTouchUpInside];
        [box addSubview:b];
        [cons addObjectsFromArray:@[[b.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-12], [b.topAnchor constraintEqualToAnchor:box.topAnchor constant:14], [b.heightAnchor constraintEqualToConstant:36], [v.trailingAnchor constraintEqualToAnchor:b.leadingAnchor constant:-10]]];
    } else [cons addObject:[v.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14]];
    [NSLayoutConstraint activateConstraints:cons];
    return box;
}
- (void)markNext:(UIButton *)b {
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    [MNStore.shared setEpisode:b.accessibilityIdentifier seen:YES show:self.t];
    if (!self.userPickedSeason) [self pickSeasonFromProgress];
    [self render];
}
- (void)loadEpisodes {
    NSString *sid = self.openSeason;
    if (!self.seasonCache) self.seasonCache = [NSMutableDictionary dictionary];
    if (self.seasonCache[sid]) { for (NSDictionary *e in self.seasonCache[sid]) [self.episodesBox addArrangedSubview:[self episodeRow:e]]; return; }
    UIActivityIndicatorView *sp = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium]; sp.color = MNDim; [sp startAnimating];
    [self.episodesBox addArrangedSubview:sp];
    [MNAPI.shared episodes:sid done:^(NSArray<NSDictionary *> *eps, NSString *err) {
        if (![sid isEqualToString:self.openSeason] || !self.episodesBox) return;
        for (UIView *v in self.episodesBox.arrangedSubviews) [v removeFromSuperview];
        if (eps.count) self.seasonCache[sid] = eps;
        if (!eps.count) { [self.episodesBox addArrangedSubview:[self label:err ?: @"لا توجد معلومات عن الحلقات." size:14 weight:UIFontWeightRegular color:MNDim]]; return; }
        for (NSDictionary *e in eps) [self.episodesBox addArrangedSubview:[self episodeRow:e]];
    }];
}
- (UIView *)episodeRow:(NSDictionary *)e {
    UIView *box = [UIView new]; box.backgroundColor = MNCard; box.layer.cornerRadius = 12;
    UIStackView *v = [UIStackView new]; v.axis = UILayoutConstraintAxisVertical; v.spacing = 4; v.translatesAutoresizingMaskIntoConstraints = NO;
    NSInteger er = MNPartRating(e[@"id"]);
    UILabel *n = [self label:[NSString stringWithFormat:@"الحلقة %@%@", e[@"n"], er ? [NSString stringWithFormat:@"  ★%ld", (long)er] : @""] size:13 weight:UIFontWeightBold color:MNAccent];
    UILabel *title = [self label:e[@"title"] size:15 weight:UIFontWeightSemibold color:MNText];
    NSMutableArray *bits = [NSMutableArray array];
    if (e[@"date"]) {
        NSDateFormatter *in = [NSDateFormatter new]; in.dateFormat = @"yyyy-MM-dd"; in.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        NSDate *d = [in dateFromString:e[@"date"]];
        if (d) {
            NSDateFormatter *out = [NSDateFormatter new]; out.locale = MNLocale(); out.dateFormat = @"d MMMM yyyy";
            BOOL future = [d timeIntervalSinceNow] > 0;
            [bits addObject:[(future ? @"تنزل " : @"") stringByAppendingString:[out stringFromDate:d]]];
        }
    }
    if ([e[@"runtime"] integerValue]) [bits addObject:[NSString stringWithFormat:@"%@ دقيقة", e[@"runtime"]]];
    [v addArrangedSubview:n]; [v addArrangedSubview:title];
    if (bits.count) [v addArrangedSubview:[self label:[bits componentsJoinedByString:@" · "] size:12 weight:UIFontWeightRegular color:MNDim]];
    UILabel *desc = [self label:@"" size:14 weight:UIFontWeightRegular color:[MNText colorWithAlphaComponent:0.8]];
    desc.hidden = YES; desc.tag = 5;
    [v addArrangedSubview:desc];
    [box addSubview:v];
    UIButton *seen = [UIButton buttonWithType:UIButtonTypeSystem];
    BOOL s = [MNStore.shared episodeSeen:e[@"id"]];
    NSInteger dd = MNDaysUntil(e[@"date"]);
    BOOL notYet = dd != NSNotFound && dd > 0;   // لم تنزل بعد: ساعة بدل دائرة المشاهدة
    [seen setImage:[UIImage systemImageNamed:notYet ? @"clock" : s ? @"checkmark.circle.fill" : @"circle" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:notYet ? 20 : 24]] forState:UIControlStateNormal];
    seen.tintColor = notYet ? MNDim : s ? MNAccent : MNDim;
    seen.enabled = !notYet;
    seen.accessibilityLabel = notYet ? @"لم تنزل بعد" : s ? @"شاهدتها" : @"لم أشاهدها";
    seen.accessibilityIdentifier = e[@"id"];
    seen.translatesAutoresizingMaskIntoConstraints = NO;
    [seen addTarget:self action:@selector(toggleEpisode:) forControlEvents:UIControlEventTouchUpInside];
    [box addSubview:seen];
    [NSLayoutConstraint activateConstraints:@[[v.topAnchor constraintEqualToAnchor:box.topAnchor constant:12], [v.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-12],
        [v.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14], [v.trailingAnchor constraintEqualToAnchor:seen.leadingAnchor constant:-8],
        [seen.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-10], [seen.topAnchor constraintEqualToAnchor:box.topAnchor constant:10],
        [seen.widthAnchor constraintEqualToConstant:40], [seen.heightAnchor constraintEqualToConstant:40]]];
    // 4.0: ضغط مطوّل على الحلقة = تقييمها
    box.accessibilityIdentifier = e[@"id"];
    [box addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(ratePart:)]];
    if (e[@"desc"] || e[@"descAr"]) {
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(expandEpisode:)];
        [box addGestureRecognizer:tap];
        box.accessibilityHint = @"اضغط لعرض قصة الحلقة";
        objc_box(box, e);
    }
    return box;
}
- (void)expandEpisode:(UITapGestureRecognizer *)g {
    NSDictionary *e = [epMap() objectForKey:g.view];
    UILabel *desc = [g.view viewWithTag:5];
    if (!desc) return;
    if (!desc.hidden) { desc.hidden = YES; return; }
    desc.hidden = NO;
    if (MNEn() && e[@"desc"]) { desc.text = e[@"desc"]; return; }
    if (e[@"descAr"]) { desc.text = e[@"descAr"]; desc.textAlignment = NSTextAlignmentRight; return; }
    desc.text = @"جارٍ الترجمة…";
    MNTranslate(e[@"desc"], ^(NSString *ar) { desc.text = ar ?: e[@"desc"]; desc.textAlignment = ar ? NSTextAlignmentRight : NSTextAlignmentLeft; });
}
- (void)addToCustom:(UIButton *)b {
    [NSNotificationCenter.defaultCenter removeObserver:self name:MNListChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(customListChanged) name:MNListChanged object:nil];
    MNAddToCustomList(self.t, self, b);
}
- (void)customListChanged { [NSNotificationCenter.defaultCenter removeObserver:self name:MNListChanged object:nil]; [self render]; }
// 4.0: تقييم حلقة أو موسم بالضغط المطوّل
- (void)ratePart:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSString *pid = g.view.accessibilityIdentifier;
    NSArray *p = [pid componentsSeparatedByString:@":"];
    NSString *what = p.count >= 4 ? [NSString stringWithFormat:@" الحلقة %@ من الموسم %@", p[3], p[2]] : p.count == 3 ? [@" الموسم " stringByAppendingString:p[2]] : @"ها";
    [[UIImpactFeedbackGenerator new] impactOccurred];
    __weak typeof(self) ws = self;
    MNRatePart(pid, what, self, g.view, ^{ [ws render]; });
}
- (void)toggleEpisode:(UIButton *)b {
    NSString *eid = b.accessibilityIdentifier;
    BOOL s = ![MNStore.shared episodeSeen:eid];
    if (s) {   // 4.0: حركة خفيفة عند «شاهدت»
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        b.transform = CGAffineTransformMakeScale(0.5, 0.5);
        [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.45 initialSpringVelocity:0.9 options:0 animations:^{ b.transform = CGAffineTransformIdentity; } completion:nil];
    }
    [[UISelectionFeedbackGenerator new] selectionChanged];
    // إذا علّم حلقة متأخرة وما قبلها غير مشاهد نسأله
    NSArray *eps = [MNStore.shared episodesOf:self.t.jwid];
    NSInteger idx = NSNotFound, unseenBefore = 0;
    for (NSInteger i = 0; i < (NSInteger)eps.count; i++) if ([eps[i][@"id"] isEqualToString:eid]) { idx = i; break; }
    if (s && idx != NSNotFound) for (NSInteger i = 0; i < idx; i++) if (![MNStore.shared episodeSeen:eps[i][@"id"]]) unseenBefore++;
    if (s && unseenBefore > 0) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:[NSString stringWithFormat:@"قبل هذه الحلقة %@ لم تعلّمها. هل شاهدتها؟", MNCount(unseenBefore, @"episode")] preferredStyle:UIAlertControllerStyleActionSheet];
        [a addAction:[UIAlertAction actionWithTitle:@"نعم، شاهدت كل ما قبلها" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [MNStore.shared markThrough:eid show:self.t]; [self render]; }]];
        [a addAction:[UIAlertAction actionWithTitle:@"هذه الحلقة فقط" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [MNStore.shared setEpisode:eid seen:YES show:self.t]; [self render]; }]];
        [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
        a.popoverPresentationController.sourceView = b; a.popoverPresentationController.sourceRect = b.bounds;
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    [MNStore.shared setEpisode:eid seen:s show:self.t];
    [self render];
}

#pragma mark الإجراءات
- (void)toggleList {
    BOOL adding = ![MNStore.shared inList:self.t.jwid];
    [MNStore.shared toggleList:self.t];
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    if (adding && MNStore.shared.notify) {
        [UNUserNotificationCenter.currentNotificationCenter requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound | UNAuthorizationOptionBadge completionHandler:^(BOOL g, NSError *e) {}];
    }
    [self render];
}
- (void)toggleWatched { [MNStore.shared setWatched:![MNStore.shared watched:self.t.jwid] title:self.t]; [self render]; }
- (void)shareBar:(UIBarButtonItem *)bi {
    NSMutableArray *items = [NSMutableArray arrayWithObject:[NSString stringWithFormat:@"%@ (%ld)", self.t.title, (long)self.t.year]];
    MNOffer *o = self.t.myOffers.firstObject ?: self.t.offers.firstObject;
    if (o.url) [items addObject:[NSURL URLWithString:o.url]];
    UIActivityViewController *a = [[UIActivityViewController alloc] initWithActivityItems:items applicationActivities:nil];
    a.popoverPresentationController.barButtonItem = bi;
    [self presentViewController:a animated:YES completion:nil];
}
- (void)share:(UIButton *)b {
    NSMutableArray *items = [NSMutableArray arrayWithObject:[NSString stringWithFormat:@"%@ (%ld)", self.t.title, (long)self.t.year]];
    MNOffer *o = self.t.myOffers.firstObject ?: self.t.offers.firstObject;
    if (o.url) [items addObject:[NSURL URLWithString:o.url]];
    UIActivityViewController *a = [[UIActivityViewController alloc] initWithActivityItems:items applicationActivities:nil];
    a.popoverPresentationController.sourceView = b; a.popoverPresentationController.sourceRect = b.bounds;
    [self presentViewController:a animated:YES completion:nil];
}
- (void)openIMDb {
    if (!self.t.imdbId) return;
    MNOpenURL([NSString stringWithFormat:@"https://www.imdb.com/title/%@/", self.t.imdbId]);
}
- (void)openGenre:(UIButton *)b {
    MNQuery *q = [MNQuery new]; q.genres = @[b.accessibilityIdentifier]; q.type = self.t.isShow ? 2 : 1;
    [self.navigationController pushViewController:[[MNGridVC alloc] initWithQuery:q title:[NSString stringWithFormat:@"%@ — %@", self.t.isShow ? @"مسلسلات" : @"أفلام", MNGenreName(b.accessibilityIdentifier)]] animated:YES];
}
@end
