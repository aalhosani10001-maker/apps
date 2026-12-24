#import "MN.h"
#import <objc/runtime.h>

// 3.7: الأشرطة الأفقية تبدأ من اليمين (العربي): أول عنصر عند الحافة اليمنى والسحب لليمين يكشف الباقي
static char kMNRTL, kMNRTLW;
void MNRTLStart(UIScrollView *s) {
    if (!s || MNEn()) return;   // الإنجليزي: يبدأ من اليسار طبيعياً
    objc_setAssociatedObject(s, &kMNRTL, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(s, &kMNRTLW, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [s setNeedsLayout];
}
@implementation UIScrollView (MNRTLStart)
+ (void)load {
    Method a = class_getInstanceMethod(self, @selector(layoutSubviews)), b = class_getInstanceMethod(self, @selector(mn_layoutSubviews));
    method_exchangeImplementations(a, b);
}
- (void)mn_layoutSubviews {
    [self mn_layoutSubviews];
    if (!objc_getAssociatedObject(self, &kMNRTL) || self.bounds.size.width < 1) return;
    CGFloat maxX = MAX(0, self.contentSize.width + self.contentInset.left + self.contentInset.right - self.bounds.size.width) - self.contentInset.left;
    NSNumber *last = objc_getAssociatedObject(self, &kMNRTLW);
    if (last && fabs(last.doubleValue - self.contentSize.width) < 0.5) return;
    // أول مرة، أو المستخدم ما زال عند البداية والمحتوى تغيّر: نثبّت على البداية (اليمين)
    BOOL atStart = !last || fabs(self.contentOffset.x - [objc_getAssociatedObject(self, @selector(mn_layoutSubviews)) doubleValue]) < 2;
    objc_setAssociatedObject(self, &kMNRTLW, @(self.contentSize.width), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (atStart && !self.isDragging && !self.isDecelerating) {
        self.contentOffset = CGPointMake(maxX, self.contentOffset.y);
        objc_setAssociatedObject(self, @selector(mn_layoutSubviews), @(maxX), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
@end

#pragma mark - خلية الملصق

@interface MNPosterCell ()
@property (nonatomic, strong) UIImageView *poster;
@property (nonatomic, strong) UILabel *name, *sub, *score, *placeholder, *badgeNew, *badgeDay;
@property (nonatomic, strong) UIView *badgeBox;
@property (nonatomic, strong) UIStackView *icons;
@property (nonatomic, strong) UIImageView *favMark, *seenMark;
@property (nonatomic, strong) UIView *progTrack, *progFill;
@property (nonatomic, strong) UILabel *remain;
@property (nonatomic) CGFloat progress;
@end

@implementation MNPosterCell
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _poster = [UIImageView new];
        _poster.contentMode = UIViewContentModeScaleAspectFill; _poster.clipsToBounds = YES;
        _poster.layer.cornerRadius = 12; _poster.backgroundColor = MNCard2;
        _poster.layer.borderWidth = 0.5; _poster.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.06].CGColor;
        [self.contentView addSubview:_poster];
        _placeholder = [UILabel new];
        _placeholder.font = MNFont(13, UIFontWeightSemibold); _placeholder.textColor = MNDim;
        _placeholder.numberOfLines = 4; _placeholder.textAlignment = NSTextAlignmentCenter;
        [_poster addSubview:_placeholder];
        _score = [UILabel new];
        _score.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightSemibold];
        _score.textColor = MNGold; _score.backgroundColor = [UIColor colorWithRed:0.059 green:0.071 blue:0.090 alpha:0.88];
        _score.textAlignment = NSTextAlignmentCenter; _score.layer.cornerRadius = 6; _score.clipsToBounds = YES;
        [self.contentView addSubview:_score];
        _badgeNew = [UILabel new];
        _badgeNew.text = @"جديد"; _badgeNew.font = MNFont(10, UIFontWeightBold); _badgeNew.textColor = MNOnAccent;
        _badgeNew.backgroundColor = MNAccent; _badgeNew.textAlignment = NSTextAlignmentCenter; _badgeNew.layer.cornerRadius = 5; _badgeNew.clipsToBounds = YES;
        // 4.7: شارة من جزئين — «نزلت اليوم/أمس» (أصفر) + «باقي N»
        _badgeBox = [UIView new]; _badgeBox.layer.cornerRadius = 8; _badgeBox.clipsToBounds = YES; _badgeBox.userInteractionEnabled = NO;
        _badgeDay = [UILabel new]; _badgeDay.font = MNFont(10, UIFontWeightBold); _badgeDay.textAlignment = NSTextAlignmentCenter;
        _badgeNew.layer.cornerRadius = 0;
        [_badgeBox addSubview:_badgeDay]; [_badgeBox addSubview:_badgeNew];
        [self.contentView addSubview:_badgeBox];
        _icons = [UIStackView new]; _icons.spacing = 3; _icons.axis = UILayoutConstraintAxisHorizontal;
        [self.contentView addSubview:_icons];
        // علامات: في مفضّلتي، وشاهدته، وشريط تقدّم المسلسل
        _favMark = [self markWithIcon:@"bookmark.fill" color:MNAccent];
        _seenMark = [self markWithIcon:@"checkmark" color:[UIColor colorWithRed:0.30 green:0.72 blue:0.48 alpha:1]];
        _progTrack = [UIView new]; _progTrack.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55]; _progTrack.layer.cornerRadius = 2; _progTrack.clipsToBounds = YES;
        _progFill = [UIView new]; _progFill.backgroundColor = MNAccent;
        [_progTrack addSubview:_progFill];
        [self.contentView addSubview:_progTrack];
        // عدد الحلقات المتبقية للمسلسلات التي بدأتها
        _remain = [UILabel new];
        _remain.font = MNFont(11, UIFontWeightHeavy); _remain.textColor = MNText;
 _remain.textAlignment = NSTextAlignmentCenter;
        _remain.layer.cornerRadius = 8; _remain.clipsToBounds = YES;
        [self.contentView addSubview:_remain];
        _name = [UILabel new];
        _name.font = MNFont(12, UIFontWeightSemibold); _name.textColor = MNText; _name.numberOfLines = 1;
        _name.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:_name];
        _sub = [UILabel new];
        _sub.font = MNFont(11, UIFontWeightRegular); _sub.textColor = MNDim; _sub.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:_sub];
        // 4.3: تدرّج أسفل الملصق للشكل المدمج (الاسم والتقييم داخل الملصق)
        CAGradientLayer *g = [CAGradientLayer layer]; g.name = @"shade";
        g.colors = @[(id)UIColor.clearColor.CGColor, (id)[UIColor colorWithWhite:0 alpha:0.82].CGColor];
        [_poster.layer addSublayer:g];
    }
    return self;
}
- (BOOL)compact { return self.contentView.bounds.size.height < round(self.contentView.bounds.size.width * 1.5) + 20; }
- (UIImageView *)markWithIcon:(NSString *)icon color:(UIColor *)c {
    UIImageView *m = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:9 weight:UIImageSymbolWeightBold]]];
    m.contentMode = UIViewContentModeCenter; m.tintColor = MNOnAccent; m.backgroundColor = c;
    m.layer.cornerRadius = 9; m.clipsToBounds = YES; m.layer.borderWidth = 1; m.layer.borderColor = [UIColor colorWithWhite:0 alpha:0.3].CGColor;
    [self.contentView addSubview:m];
    return m;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, ph = round(w * 1.5);
    // العلامات أسفل يسار الملصق (شعارات المنصات أسفل اليمين)
    // العلامات صغيرة أعلى يمين الملصق، والتقييم أسفل يساره، وشعارات المنصات أسفل يمينه
    CGFloat mx = w - 6 - 18;
    for (UIView *m in @[self.seenMark, self.favMark]) { if (m.hidden) continue; m.frame = CGRectMake(mx, 6, 18, 18); mx -= 22; }
    self.progTrack.frame = CGRectMake(6, ph - 4 - 2, w - 12, 4);
    if (!self.remain.hidden) {
        [self.remain sizeToFit];
        CGFloat rw = MIN(w - 12, MAX(40, self.remain.bounds.size.width + 14));
        self.remain.frame = CGRectMake(6, ph - (self.score.hidden ? 28 : 28 + 22), rw, 18);
    }
    self.progFill.frame = CGRectMake(0, 0, (w - 12) * self.progress, 4);
    self.poster.frame = CGRectMake(0, 0, w, ph);
    self.placeholder.frame = CGRectInset(self.poster.bounds, 8, 8);
    [self.score sizeToFit];
    CGFloat sw = self.score.bounds.size.width + 10;
    self.score.frame = CGRectMake(6, ph - 26, sw, 18);
    [self.badgeNew sizeToFit]; [self.badgeDay sizeToFit];
    CGFloat wn = self.badgeNew.bounds.size.width + 12, wd = self.badgeDay.hidden ? 0 : self.badgeDay.bounds.size.width + 12;
    self.badgeBox.frame = CGRectMake(6, 6, wn + wd, 18);
    self.badgeNew.frame = CGRectMake(0, 0, wn, 18);
    self.badgeDay.frame = CGRectMake(wn, 0, wd, 18);   // العربي: «نزلت اليوم» يمين، والعدد يسار
    // 4.8: إذا الشارة وصلت لعلامة الحفظ/المشاهدة، ننزل العلامات تحت الشارة بدل ما تغطي الكلام
    if (!self.badgeBox.hidden) {
        CGFloat minX = self.contentView.bounds.size.width;
        for (UIView *m in @[self.seenMark, self.favMark]) if (!m.hidden) minX = MIN(minX, m.frame.origin.x);
        if (CGRectGetMaxX(self.badgeBox.frame) > minX - 4)
            for (UIView *m in @[self.seenMark, self.favMark]) if (!m.hidden) { CGRect f = m.frame; f.origin.y = CGRectGetMaxY(self.badgeBox.frame) + 4; m.frame = f; }
    }
    CGSize is = [self.icons systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
    self.icons.frame = CGRectMake(w - is.width - 6, ph - 24, is.width, 18);
    self.name.frame = CGRectMake(0, ph + 3, w, 20);
    self.sub.frame = CGRectMake(0, ph + 22, w, 18);
    BOOL c = self.compact;
    for (CALayer *l in self.poster.layer.sublayers) if ([l.name isEqualToString:@"shade"]) { l.hidden = !c; l.frame = CGRectMake(0, ph * 0.45, w, ph * 0.55); }
    self.sub.hidden = c;
    if (c) {
        // مثل صورة التصميم: الاسم فوق، والتقييم يمين، وشعار المنصة يسار
        self.name.textColor = UIColor.whiteColor; self.name.textAlignment = NSTextAlignmentRight;
        self.name.font = MNFont(13, UIFontWeightBold);
        self.name.frame = CGRectMake(7, ph - 42, w - 14, 20);
        self.score.backgroundColor = UIColor.clearColor; self.score.textAlignment = NSTextAlignmentRight;
        self.score.frame = CGRectMake(w - 60 - 7, ph - 22, 60, 16);
        self.icons.frame = CGRectMake(6, ph - 23, is.width, 18);
        self.progTrack.frame = CGRectMake(6, ph - 5, w - 12, 3);
        if (!self.remain.hidden) self.remain.frame = CGRectMake(6, ph - 66, self.remain.bounds.size.width, 18);
    } else {
        self.name.textColor = MNText; self.name.textAlignment = NSTextAlignmentCenter; self.name.font = MNFont(12, UIFontWeightSemibold);
        self.score.backgroundColor = [UIColor colorWithRed:0.059 green:0.071 blue:0.090 alpha:0.88]; self.score.textAlignment = NSTextAlignmentCenter;
    }
}
- (void)show:(MNTitle *)t {
    MNImage(self.poster, t.poster, self.bounds.size.width ?: 120);
    self.placeholder.text = t.poster ? nil : t.title;
    self.name.text = t.title;
    NSMutableArray *bits = [NSMutableArray array];
    if (t.year) [bits addObject:@(t.year).stringValue];
    [bits addObject:t.isShow ? @"مسلسل" : @"فيلم"];
    // 3.2.3: أي عمل اكتملت بياناته وليس على أي من منصاتي يقول ذلك بوضوح تحت اسمه (في البحث والتصفح)
    BOOL offMine = NO;
    if (!t.note && t.full && MNStore.shared.platforms.count) {
        offMine = YES;
        for (MNOffer *o in t.offers) if ([MNStore.shared.platforms containsObject:o.pkg] && (MNStore.shared.includeRent || ![@[@"RENT", @"BUY"] containsObject:o.type])) { offMine = NO; break; }
    }
    if (offMine) [bits replaceObjectAtIndex:bits.count - 1 withObject:@"ليس على منصاتك"];
    self.sub.text = t.note ?: [bits componentsJoinedByString:@" · "];
    self.sub.textColor = t.note ? [MNText colorWithAlphaComponent:0.85] : offMine ? MNGold : MNDim;
    self.score.hidden = t.imdb <= 0;
    self.score.text = [NSString stringWithFormat:@"★ %.1f", t.imdb];
    self.badgeNew.text = t.badge ?: @"جديد";
    self.badgeNew.backgroundColor = t.badgeSoon ? [UIColor colorWithRed:0.20 green:0.56 blue:1.0 alpha:1] : MNAccent;
    self.badgeNew.textColor = MNOnAccent;
    BOOL show = t.badge || [MNStore.shared hasNew:t.jwid];
    self.badgeBox.hidden = !show; self.badgeNew.hidden = NO;
    self.badgeDay.hidden = !show || !t.badgeDay;
    if (t.badgeDay) {
        self.badgeDay.text = t.badgeDay == 1 ? @"نزلت اليوم" : @"نزلت أمس";
        self.badgeDay.backgroundColor = t.badgeDay == 1 ? [UIColor colorWithRed:0.96 green:0.72 blue:0 alpha:1] : [UIColor colorWithRed:0.95 green:0.87 blue:0.64 alpha:1];
        self.badgeDay.textColor = t.badgeDay == 1 ? [UIColor colorWithRed:0.16 green:0.11 blue:0 alpha:1] : [UIColor colorWithRed:0.35 green:0.26 blue:0 alpha:1];
        self.badgeNew.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.85]; self.badgeNew.textColor = UIColor.whiteColor;
    }
    [self setNeedsLayout];
    MNStore *st = MNStore.shared;
    NSString *jw = [t.jwid hasPrefix:@"imdb:"] ? nil : t.jwid;
    BOOL seen = jw && [st watched:jw], fav = jw && [st inList:jw];
    self.progress = 0;
    // عدد الحلقات على كل مسلسل في كل الأقسام
    NSString *pill = nil; UIColor *pillColor = [UIColor colorWithRed:0.16 green:0.50 blue:1.0 alpha:0.95];
    NSInteger left = 0;
    if (jw && t.isShow) {
        NSArray *eps = [st episodesOf:jw];
        NSInteger n = 0; for (NSDictionary *e in eps) if ([st episodeSeen:e[@"id"]]) n++;
        BOOL markedWatched = [st watched:jw];
        if (eps.count && n) {
            // فقط الحلقات التي عُرضت ولم أشاهدها (القادمة لا تُحسب)
            NSInteger aired = 0;
            for (NSDictionary *e in eps) {
                NSInteger d = MNDaysUntil(e[@"date"]);
                BOOL out = d == NSNotFound || d <= 0;
                if (out) aired++;
                if (out && ![st episodeSeen:e[@"id"]]) left++;
            }
            self.progress = aired ? MIN(1, (CGFloat)n / aired) : 0;
            if (!left) seen = YES;
        } else if (eps.count && markedWatched) {
            // علّمه كمشاهَد بدون تعليم الحلقات: نعدّ فقط الحلقات التي نزلت بعد ذلك
            double at = [st.state[@"watched"][jw][@"added"] doubleValue];
            for (NSDictionary *e in eps) { NSInteger d = MNDaysUntil(e[@"date"]); if (d != NSNotFound && d <= 0 && NSDate.date.timeIntervalSince1970 + d * 86400.0 > at) left++; }
        }
        if (left) seen = NO;   // نزلت حلقات لم أشاهدها
        if (left == 1) pill = @"باقي حلقة";
        else if (left == 2) pill = @"باقي حلقتان";
        else if (left > 2) pill = [@"باقي " stringByAppendingString:MNCount(left, @"episode")];
        else if (seen && eps.count) { pill = @"شاهدت الكل"; pillColor = [UIColor colorWithRed:0.16 green:0.68 blue:0.38 alpha:0.95]; }
        else if (eps.count) {
            NSInteger aired = 0; for (NSDictionary *e in eps) { NSInteger d = MNDaysUntil(e[@"date"]); if (d == NSNotFound || d <= 0) aired++; }
            if (aired) pill = MNCount(aired, @"episode");
        }
        else if (t.seasons) pill = MNCount(t.seasons, @"season");
    }
    if (seen) self.progress = 0;
    self.seenMark.hidden = !seen; self.favMark.hidden = !fav;
    self.progTrack.hidden = self.progress <= 0 || seen;
    self.poster.alpha = 1;
    for (UIView *v in self.icons.arrangedSubviews) [v removeFromSuperview];
    NSArray *mine = t.myOffers;
    for (MNOffer *o in [mine subarrayWithRange:NSMakeRange(0, MIN(3, mine.count))]) {
        UIImageView *iv = [UIImageView new];
        iv.layer.cornerRadius = 4; iv.clipsToBounds = YES; iv.layer.borderWidth = 0.5; iv.layer.borderColor = [UIColor colorWithWhite:0 alpha:0.4].CGColor;
        [iv.widthAnchor constraintEqualToConstant:17].active = YES; [iv.heightAnchor constraintEqualToConstant:17].active = YES;
        MNImage(iv, o.icon ?: [MNStore.shared packageInfo:o.pkg][@"icon"], 17);
        [self.icons addArrangedSubview:iv];
    }
    [self setNeedsLayout];
    self.isAccessibilityElement = YES;
    NSMutableString *ax = [NSMutableString stringWithFormat:@"%@، %@", t.title, self.sub.text];
    if (fav) [ax appendString:@"، في مفضّلتي"];
    if (seen) [ax appendString:@"، شاهدته"];
    else if (self.progress > 0) [ax appendFormat:@"، شاهدت %.0f٪", self.progress * 100];
    if (pill) [ax appendFormat:@"، %@", pill];
    self.accessibilityLabel = ax;
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:0.15 animations:^{ self.transform = h ? CGAffineTransformMakeScale(0.96, 0.96) : CGAffineTransformIdentity; }];
}
@end

UICollectionViewFlowLayout *MNRowLayout(void) {
    UICollectionViewFlowLayout *l = [UICollectionViewFlowLayout new];
    l.scrollDirection = UICollectionViewScrollDirectionHorizontal;
    l.itemSize = CGSizeMake(100, 150);   // 4.3: شكل مدمج مثل صورة التصميم (الاسم داخل الملصق)
    l.minimumLineSpacing = 10;
    l.sectionInset = UIEdgeInsetsMake(0, 16, 0, 16);
    return l;
}

#pragma mark - قائمة الخيارات بالضغط المطوّل

void MNTitleActions(MNTitle *t, UIViewController *from, UIView *source) {
    if (!t || !from) return;
    [[UIImpactFeedbackGenerator new] impactOccurred];
    MNStore *st = MNStore.shared;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:t.title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSDictionary *next = t.isShow ? [st nextEpisode:t.jwid] : nil;
    NSInteger nd = MNDaysUntil(next[@"date"]);
    if (next && (nd == NSNotFound || nd <= 0))
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"✓ شاهدت الحلقة %@ من الموسم %@", next[@"n"], next[@"s"]] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [st setEpisode:next[@"id"] seen:YES show:t]; }]];
    for (MNOffer *o in t.myOffers)
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"▶︎ شاهد على %@", MNPlatformName(o.name)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [MNWatch open:t offer:o]; }]];
    if (![t.jwid hasPrefix:@"imdb:"]) {
        BOOL in = [st inList:t.jwid];
        [a addAction:[UIAlertAction actionWithTitle:in ? @"إزالة من قائمتي" : @"أضف لقائمتي" style:in ? UIAlertActionStyleDestructive : UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [st toggleList:t]; }]];
        [a addAction:[UIAlertAction actionWithTitle:@"أضف لقائمة خاصة…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { MNAddToCustomList(t, from, source); }]];
        BOOL w = [st watched:t.jwid];
        [a addAction:[UIAlertAction actionWithTitle:w ? @"إلغاء «شاهدته»" : @"علّمه كمشاهَد بالكامل" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [st setWatched:!w title:t]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = source; a.popoverPresentationController.sourceRect = source.bounds;
    [from presentViewController:a animated:YES completion:nil];
}

@interface MNLongPress : UILongPressGestureRecognizer
@property (nonatomic, copy) NSArray *(^items)(void);
@property (nonatomic, copy) UIViewController *(^host)(void);
@end
@implementation MNLongPress
- (void)fire:(MNLongPress *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UICollectionView *cv = (UICollectionView *)g.view;
    NSIndexPath *ip = [cv indexPathForItemAtPoint:[g locationInView:cv]];
    NSArray *items = g.items ? g.items() : nil;
    if (!ip || ip.item >= (NSInteger)items.count) return;
    MNTitleActions(items[ip.item], g.host ? g.host() : nil, [cv cellForItemAtIndexPath:ip]);
}
@end
void MNAttachLongPress(UICollectionView *cv, NSArray<MNTitle *> *(^items)(void), UIViewController *(^host)(void)) {
    MNLongPress *g = [[MNLongPress alloc] init];
    [g addTarget:g action:@selector(fire:)];
    g.minimumPressDuration = 0.45;
    g.items = items; g.host = host;
    [cv addGestureRecognizer:g];
}

#pragma mark - حاوية الاتجاه العربي

@interface MNRTLContainer : UIViewController
@property (nonatomic, strong) UIViewController *child;
@end
@implementation MNRTLContainer
- (void)viewDidLoad {
    [super viewDidLoad];
    [self addChildViewController:self.child];
    self.child.view.frame = self.view.bounds;
    self.child.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.child.view];
    [self.child didMoveToParentViewController:self];
    [self setOverrideTraitCollection:[UITraitCollection traitCollectionWithLayoutDirection:MNEn() ? UITraitEnvironmentLayoutDirectionLeftToRight : UITraitEnvironmentLayoutDirectionRightToLeft] forChildViewController:self.child];
}
- (UIViewController *)childViewControllerForStatusBarStyle { return self.child; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return self.child.supportedInterfaceOrientations; }
- (BOOL)isModalInPresentation { return self.child.isModalInPresentation; }
@end

UIViewController *MNRTL(UIViewController *child) {
    MNRTLContainer *c = [MNRTLContainer new];
    c.child = child;
    return c;
}

#pragma mark - أزرار الاختيار

@interface MNChips ()
@property (nonatomic, strong) NSMutableArray<UIButton *> *buttons;
@end

@implementation MNChips
- (instancetype)init {
    if ((self = [super init])) { _selected = [NSMutableOrderedSet orderedSet]; _excluded = [NSMutableOrderedSet orderedSet]; _buttons = [NSMutableArray array]; _multi = YES; }
    return self;
}
- (void)setOptions:(NSArray<NSArray *> *)options {
    _options = options;
    for (UIButton *b in self.buttons) [b removeFromSuperview];
    [self.buttons removeAllObjects];
    for (NSUInteger i = 0; i < options.count; i++) {
        NSArray *o = options[i];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = i;
        b.titleLabel.font = MNFont(14, UIFontWeightSemibold);
        b.layer.cornerRadius = 17; b.clipsToBounds = YES;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 14);
        [b setTitle:o[1] forState:UIControlStateNormal];
        if (o.count > 2 && [o[2] length]) {
            b.contentEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 42);
            UIImageView *iv = [UIImageView new];
            MNImage(iv, o[2], 22);
            iv.tag = 77;
            iv.layer.cornerRadius = 5; iv.clipsToBounds = YES;
            [b addSubview:iv];
        }
        [b addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
        if (self.allowExclude) [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hold:)]];
        [self addSubview:b];
        [self.buttons addObject:b];
    }
    [self refresh];
    [self setNeedsLayout];
}
- (void)refresh {
    for (UIButton *b in self.buttons) {
        id key = self.options[b.tag][0];
        BOOL on = [self.selected containsObject:key], ex = [self.excluded containsObject:key];
        b.backgroundColor = on ? MNAccent : ex ? [UIColor colorWithRed:0.35 green:0.1 blue:0.12 alpha:1] : MNCard2;
        NSString *t = self.options[b.tag][1];
        NSMutableAttributedString *as = [[NSMutableAttributedString alloc] initWithString:ex ? [@"بدون " stringByAppendingString:t] : t attributes:@{NSFontAttributeName: MNFont(14, UIFontWeightSemibold), NSForegroundColorAttributeName: on ? MNOnAccent : ex ? UIColor.whiteColor : MNText}];
        [b setAttributedTitle:as forState:UIControlStateNormal];
        b.accessibilityTraits = on ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
    }
    [self setNeedsLayout];
}
- (void)tap:(UIButton *)b {
    id key = self.options[b.tag][0];
    [self.excluded removeObject:key];
    if ([self.selected containsObject:key]) { if (self.multi) [self.selected removeObject:key]; }
    else { if (!self.multi) [self.selected removeAllObjects]; [self.selected addObject:key]; }
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self refresh];
    if (self.onChange) self.onChange();
}
- (void)hold:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    id key = self.options[g.view.tag][0];
    [self.selected removeObject:key];
    if ([self.excluded containsObject:key]) [self.excluded removeObject:key]; else [self.excluded addObject:key];
    [[UIImpactFeedbackGenerator new] impactOccurred];
    [self refresh];
    if (self.onChange) self.onChange();
}
- (CGFloat)layoutWidth:(CGFloat)w apply:(BOOL)apply {
    CGFloat x = 0, y = 0, h = 34, gap = 8;
    for (UIButton *b in self.buttons) {
        CGSize s = [b sizeThatFits:CGSizeMake(w, h)];
        CGFloat bw = MIN(w, ceil(s.width));
        if (x > 0 && x + bw > w) { x = 0; y += h + gap; }
        if (apply) {
            b.frame = CGRectMake(w - x - bw, y, bw, h);   // من اليمين لليسار
            UIView *iv = [b viewWithTag:77];
            iv.frame = CGRectMake(bw - 34, (h - 22) / 2, 22, 22);
        }
        x += bw + gap;
    }
    return self.buttons.count ? y + h : 0;
}
- (CGFloat)heightForWidth:(CGFloat)w { return [self layoutWidth:w apply:NO]; }
- (void)layoutSubviews { [super layoutSubviews]; [self layoutWidth:self.bounds.size.width apply:YES]; }
@end

#pragma mark - شبكة الملصقات

@interface MNGridVC () <UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDelegateFlowLayout>
@property (nonatomic, strong) UICollectionView *cv;
@property (nonatomic, strong) NSMutableArray<MNTitle *> *list;
@property (nonatomic, strong) MNQuery *query;
@property (nonatomic) BOOL loading, more, staticItems;
@property (nonatomic) NSInteger offset, generation;
@property (nonatomic, strong) UIActivityIndicatorView *spin;
@property (nonatomic, strong) UILabel *empty;
@property (nonatomic, strong) UIButton *retry;
@property (nonatomic, strong) NSMutableSet *seen;
@end

@implementation MNGridVC
- (instancetype)initWithQuery:(MNQuery *)q title:(NSString *)title {
    if ((self = [super init])) { _query = [q copy]; self.title = title; _list = [NSMutableArray array]; _seen = [NSMutableSet set]; }
    return self;
}
- (instancetype)initWithItems:(NSArray<MNTitle *> *)items title:(NSString *)title {
    if ((self = [super init])) { _staticItems = YES; _list = [items mutableCopy] ?: [NSMutableArray array]; self.title = title; _seen = [NSMutableSet set]; }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MNBg;
    UICollectionViewFlowLayout *l = [UICollectionViewFlowLayout new];
    l.minimumLineSpacing = 20; l.minimumInteritemSpacing = 12;
    l.sectionInset = UIEdgeInsetsMake(12, 16, 30, 16);
    self.cv = [[UICollectionView alloc] initWithFrame:self.view.bounds collectionViewLayout:l];
    self.cv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.cv.backgroundColor = MNBg; self.cv.dataSource = self; self.cv.delegate = self;
    self.cv.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.cv registerClass:MNPosterCell.class forCellWithReuseIdentifier:@"c"];
    [self.cv registerClass:UICollectionReusableView.class forSupplementaryViewOfKind:UICollectionElementKindSectionFooter withReuseIdentifier:@"f"];
    [self.view addSubview:self.cv];
    self.spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.spin.color = MNDim; self.spin.hidesWhenStopped = YES;
    [self.view addSubview:self.spin];
    self.empty = [UILabel new];
    self.empty.textColor = MNDim; self.empty.font = MNFont(16, UIFontWeightMedium);
    self.empty.numberOfLines = 0; self.empty.textAlignment = NSTextAlignmentCenter; self.empty.hidden = YES;
    [self.view addSubview:self.empty];
    self.retry = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.retry setTitle:@"إعادة المحاولة" forState:UIControlStateNormal];
    self.retry.titleLabel.font = MNFont(16, UIFontWeightBold);
    self.retry.backgroundColor = MNAccent; [self.retry setTitleColor:MNOnAccent forState:UIControlStateNormal];
    self.retry.layer.cornerRadius = 12; self.retry.hidden = YES;
    [self.retry addTarget:self action:@selector(again) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.retry];
    if (!self.staticItems) [self reload:self.query]; else [self showEmptyIfNeeded:nil];
    [NSNotificationCenter.defaultCenter addObserver:self.cv selector:@selector(reloadData) name:MNListChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self.cv selector:@selector(reloadData) name:MNRatingsReady object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self.cv selector:@selector(reloadData) name:MNTitlesEnriched object:nil];
    __weak typeof(self) ws = self;
    MNAttachLongPress(self.cv, ^NSArray *{ return ws.list; }, ^UIViewController *{ return ws; });
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    self.spin.center = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b) - 40);
    self.empty.frame = CGRectMake(30, CGRectGetMidY(b) - 110, b.size.width - 60, 120);
    self.retry.frame = CGRectMake(CGRectGetMidX(b) - 90, CGRectGetMidY(b) + 20, 180, 46);
    [self.cv.collectionViewLayout invalidateLayout];
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.cv reloadData]; }

- (void)again { [self reload:self.query]; }
- (void)reload:(MNQuery *)q {
    self.query = [q copy];
    self.generation++;
    [self.list removeAllObjects]; [self.seen removeAllObjects];
    self.offset = 0; self.more = YES; self.loading = NO;
    [self.cv reloadData];
    [self.cv setContentOffset:CGPointMake(0, -self.cv.adjustedContentInset.top) animated:NO];
    [self loadMore];
}
- (void)setItems:(NSArray<MNTitle *> *)items {
    _list = [items mutableCopy] ?: [NSMutableArray array];
    [self.cv reloadData];
    [self showEmptyIfNeeded:nil];
}
- (void)showEmptyIfNeeded:(NSString *)err {
    BOOL none = self.list.count == 0 && !self.loading;
    self.empty.hidden = !none;
    self.retry.hidden = !(none && err);
    self.empty.text = err ?: (self.emptyText ?: @"لا توجد نتائج بهذه الشروط.\nجرّب تخفيف الفلاتر.");
}
- (void)loadMore {
    if (self.staticItems || self.loading || !self.more) return;
    self.loading = YES;
    if (!self.list.count) [self.spin startAnimating];
    self.empty.hidden = YES; self.retry.hidden = YES;
    NSInteger gen = self.generation, page = 36;
    [MNAPI.shared titles:self.query offset:self.offset count:page done:^(NSArray<MNTitle *> *items, NSString *err) {
        if (gen != self.generation) return;
        self.loading = NO;
        [self.spin stopAnimating];
        if (!items) { self.more = NO; [self showEmptyIfNeeded:err]; if (self.onCount) self.onCount(self.list.count, NO); return; }
        self.offset += page;
        self.more = (items.count >= page || [MNAPI.shared hasMore:self.query]) && self.offset < 1960 && items.count > 0;
        NSMutableArray *add = [NSMutableArray array];
        for (MNTitle *t in items) {
            if ([self.seen containsObject:t.jwid]) continue;
            // تطابق كل الأنواع المختارة عند طلب ذلك
            if (self.query.matchAll && self.query.genres.count > 1) {
                BOOL all = YES; for (NSString *g in self.query.genres) if (![t.genres containsObject:g]) { all = NO; break; }
                if (!all) continue;
            }
            [self.seen addObject:t.jwid]; [add addObject:t];
        }
        NSInteger start = self.list.count;
        [self.list addObjectsFromArray:add];
        if (start == 0) [self.cv reloadData];
        else if (add.count) {
            NSMutableArray *ips = [NSMutableArray array];
            for (NSInteger i = 0; i < (NSInteger)add.count; i++) [ips addObject:[NSIndexPath indexPathForItem:start + i inSection:0]];
            [self.cv insertItemsAtIndexPaths:ips];
        }
        if (self.onCount) self.onCount(self.list.count, self.more);
        // إذا كانت الصفحة قليلة بعد التصفية نكمل التحميل تلقائياً
        if (self.more && add.count < 12) [self loadMore];
        else [self showEmptyIfNeeded:nil];
    }];
}

- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return self.list.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    MNPosterCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"c" forIndexPath:ip];
    [c show:self.list[ip.item]];
    if (ip.item >= (NSInteger)self.list.count - 12) [self loadMore];
    return c;
}
- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l sizeForItemAtIndexPath:(NSIndexPath *)ip {
    CGFloat w = cv.bounds.size.width - 32;
    NSInteger cols = MAX(3, (NSInteger)floor((w + 10) / 150));
    CGFloat iw = floor((w - (cols - 1) * 12) / cols);
    return CGSizeMake(iw, round(iw * 1.5) + 40);
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    [self.navigationController pushViewController:[[MNDetailVC alloc] initWithTitle:self.list[ip.item]] animated:YES];
}
@end

#pragma mark - الشريط العلوي السريع

@interface MNQuickBar ()
@property (nonatomic, strong) NSArray<UIButton *> *typeButtons;
@property (nonatomic, strong) UIView *typeBox, *typePill;
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) NSMutableArray<UIButton *> *platButtons;
@property (nonatomic, strong) UIButton *allBtn;
@property (nonatomic, copy) NSString *lastPlatKey;
@end

@implementation MNQuickBar
+ (CGFloat)height { return 36 + 8 + 36; }
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = MNBg;
        _typeBox = [UIView new]; _typeBox.backgroundColor = MNCard; _typeBox.layer.cornerRadius = 12;
        [self addSubview:_typeBox];
        _typePill = [UIView new]; _typePill.backgroundColor = MNAccent; _typePill.layer.cornerRadius = 9;
        [_typeBox addSubview:_typePill];
        NSMutableArray *tb = [NSMutableArray array];
        NSArray *titles = @[@"الكل", @"أفلام", @"مسلسلات"], *icons = @[@"square.grid.2x2.fill", @"film.fill", @"tv.fill"];
        for (NSInteger i = 0; i < 3; i++) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.tag = i;
            [b setTitle:[@" " stringByAppendingString:titles[i]] forState:UIControlStateNormal];
            [b setImage:[UIImage systemImageNamed:icons[i] withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
            b.titleLabel.font = MNFont(14, UIFontWeightBold);
            [b addTarget:self action:@selector(typeTap:) forControlEvents:UIControlEventTouchUpInside];
            [_typeBox addSubview:b];
            [tb addObject:b];
        }
        _typeButtons = tb;
        _scroll = [UIScrollView new]; _scroll.showsHorizontalScrollIndicator = NO; _scroll.alwaysBounceHorizontal = YES;
        [self addSubview:_scroll];
        _platButtons = [NSMutableArray array];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:MNViewChanged object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:MNPlatformsChanged object:nil];
        [self refresh];
    }
    return self;
}

// 4.0: زر منصة صغير — شعار صغير داخل كبسولة (بدون اسم)، و«الكل» كتابة
- (UIButton *)platButton:(NSString *)code name:(NSString *)name icon:(NSString *)icon {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.accessibilityIdentifier = code;
    b.accessibilityLabel = name;
    b.layer.cornerRadius = 20; b.layer.borderWidth = 1.5;
    UIImageView *iv = [UIImageView new]; iv.tag = 1; iv.userInteractionEnabled = NO;
    iv.layer.cornerRadius = 7; iv.clipsToBounds = YES; iv.contentMode = UIViewContentModeScaleAspectFill;
    iv.backgroundColor = MNCard2;
    if (icon) { MNImage(iv, icon, 28); [b addSubview:iv]; }
    UILabel *l = [UILabel new]; l.tag = 2; l.text = icon ? @"" : name; l.font = MNFont(14, UIFontWeightBold);
    l.textAlignment = NSTextAlignmentCenter; l.userInteractionEnabled = NO;
    [b addSubview:l];
    [b addTarget:self action:@selector(platTap:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)refresh {
    NSArray *mine = MNStore.shared.platforms;
    NSString *key = [mine componentsJoinedByString:@","];
    if (![key isEqualToString:self.lastPlatKey]) {
        self.lastPlatKey = key;
        for (UIButton *b in self.platButtons) [b removeFromSuperview];
        [self.platButtons removeAllObjects];
        [self.allBtn removeFromSuperview];
        self.allBtn = [self platButton:@"" name:@"الكل" icon:nil];
        [self.scroll addSubview:self.allBtn];
        for (NSString *code in mine) {
            NSDictionary *p = [MNStore.shared packageInfo:code];
            UIButton *b = [self platButton:code name:MNPlatformName(p[@"name"] ?: code) icon:p[@"icon"]];
            [self.scroll addSubview:b];
            [self.platButtons addObject:b];
        }
        [self setNeedsLayout];
    }
    NSInteger type = MNStore.shared.viewType;
    NSArray *sel = MNStore.shared.viewPlatforms;
    for (UIButton *b in self.typeButtons) {
        BOOL on = b.tag == type;
        [b setTitleColor:on ? MNOnAccent : MNDim forState:UIControlStateNormal];
        b.tintColor = on ? MNOnAccent : MNDim;
        b.accessibilityTraits = on ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
    }
    [self styleButton:self.allBtn on:sel.count == 0 dim:NO];
    for (UIButton *b in self.platButtons) [self styleButton:b on:[sel containsObject:b.accessibilityIdentifier] dim:sel.count > 0];
    [UIView animateWithDuration:0.22 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0 animations:^{ [self layoutTypePill]; } completion:nil];
}
- (void)styleButton:(UIButton *)b on:(BOOL)on dim:(BOOL)dim {
    UIImageView *iv = [b viewWithTag:1]; UILabel *l = [b viewWithTag:2];
    b.backgroundColor = on ? (b == self.allBtn ? MNAccent : [MNAccent colorWithAlphaComponent:0.18]) : MNCard;
    b.layer.borderColor = on ? MNAccent.CGColor : UIColor.clearColor.CGColor;
    iv.alpha = !on && dim ? 0.45 : 1;
    l.textColor = on && b == self.allBtn ? MNOnAccent : MNText;
    b.accessibilityTraits = on ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
}

- (void)layoutTypePill {
    CGFloat w = self.typeBox.bounds.size.width, bw = (w - 8) / 3;
    NSInteger type = MNStore.shared.viewType;
    // من اليمين: الكل ثم أفلام ثم مسلسلات
    for (UIButton *b in self.typeButtons) b.frame = CGRectMake(w - 4 - bw * (b.tag + 1), 3, bw, 30);
    self.typePill.frame = CGRectMake(w - 4 - bw * (type + 1), 3, bw, 30);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    self.typeBox.frame = CGRectMake(16, 0, w - 32, 36);
    [self layoutTypePill];
    self.scroll.frame = CGRectMake(0, 44, w, 36);
    NSMutableArray *all = [NSMutableArray arrayWithObject:self.allBtn];
    [all addObjectsFromArray:self.platButtons];
    CGFloat gap = 8, x = 16;
    NSMutableArray *widths = [NSMutableArray array];
    for (UIButton *b in all) { CGFloat bw = b == self.allBtn ? 56 : 50; [widths addObject:@(bw)]; x += bw + gap; }
    CGFloat cw = MAX(x - gap + 16, w), right = cw - 16;
    for (NSUInteger i = 0; i < all.count; i++) {   // «الكل» أقصى اليمين
        UIButton *b = all[i]; CGFloat bw = [widths[i] doubleValue];
        b.frame = CGRectMake(right - bw, 1, bw, 34); right -= bw + gap;
        b.layer.cornerRadius = 17;
        [b viewWithTag:1].frame = CGRectMake((bw - 22) / 2, 6, 22, 22);
        [b viewWithTag:2].frame = b.bounds;
    }
    BOOL first = self.scroll.contentSize.width == 0;
    self.scroll.contentSize = CGSizeMake(cw, 36);
    if (first || cw <= w) self.scroll.contentOffset = CGPointMake(cw - w, 0);
}

- (void)typeTap:(UIButton *)b {
    if (b.tag == MNStore.shared.viewType) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [MNStore.shared setViewType:b.tag platforms:MNStore.shared.viewPlatforms];
}
- (void)platTap:(UIButton *)b {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    NSString *code = b.accessibilityIdentifier;
    NSMutableArray *sel = [MNStore.shared.viewPlatforms mutableCopy];
    if (!code.length) [sel removeAllObjects];                 // الكل
    else if ([sel containsObject:code]) [sel removeObject:code];
    else [sel addObject:code];
    [UIView animateWithDuration:0.1 animations:^{ b.transform = CGAffineTransformMakeScale(0.9, 0.9); } completion:^(BOOL f) { [UIView animateWithDuration:0.15 animations:^{ b.transform = CGAffineTransformIdentity; }]; }];
    [MNStore.shared setViewType:MNStore.shared.viewType platforms:sel];
}
@end
