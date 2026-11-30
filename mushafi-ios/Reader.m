#import "Q.h"

#define QGoTo @"QGoTo"

@class QReaderVC;

#pragma mark - ورقة (صفحة أو صفحتين) مع التكبير

@interface QLeafVC : UIViewController <UIScrollViewDelegate>
@property (nonatomic) NSInteger unit;
@property (nonatomic, strong) NSArray<NSNumber *> *pages;   // من اليسار لليمين
@property (nonatomic, strong) UIScrollView *zoom;
@property (nonatomic, strong) UIView *content;
@property (nonatomic, strong) NSMutableArray<QPageView *> *views;
@property (nonatomic, weak) QReaderVC *reader;
@end

@interface QReaderVC : UIViewController <UIPageViewControllerDataSource, UIPageViewControllerDelegate>
@property (nonatomic) int page;
@property (nonatomic) int highlight;
@property (nonatomic) BOOL spread;
@property (nonatomic, strong) UIPageViewController *pvc;
@property (nonatomic, strong) UIView *topBar, *bottomBar, *player, *memoBar;
@property (nonatomic, strong) UILabel *titleL, *subL, *playerL;
@property (nonatomic, strong) UIButton *markBtn, *playBtn;
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic) BOOL barsHidden;
@property (nonatomic) int hideFrom, hideTo; @property (nonatomic) NSInteger reveal;
@property (nonatomic, strong) NSTimer *readTimer;
- (void)toggleBars;
- (void)longPressAyah:(int)a inView:(UIView *)v at:(CGPoint)p;
- (void)tapInMemo;
- (void)leafZoomChanged:(BOOL)zoomed;
- (void)goToPage:(int)p highlight:(int)a animated:(BOOL)anim;
@end

@interface UIPageViewController (QFlip)
@property (nonatomic) BOOL flipR;
@end
#import <objc/runtime.h>
@implementation UIPageViewController (QFlip)
- (BOOL)flipR { return [objc_getAssociatedObject(self, "qflip") boolValue]; }
- (void)setFlipR:(BOOL)b { objc_setAssociatedObject(self, "qflip", @(b), OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
@end

@implementation QLeafVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.zoom = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.zoom.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.zoom.minimumZoomScale = 1; self.zoom.maximumZoomScale = 5; self.zoom.delegate = self;
    self.zoom.showsHorizontalScrollIndicator = self.zoom.showsVerticalScrollIndicator = NO;
    self.zoom.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:self.zoom];
    self.content = [UIView new]; [self.zoom addSubview:self.content];
    self.views = [NSMutableArray array];
    for (NSNumber *p in self.pages) { QPageView *v = [QPageView new]; v.page = p.intValue; [self.content addSubview:v]; [self.views addObject:v]; }
    UITapGestureRecognizer *dbl = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(doubleTap:)]; dbl.numberOfTapsRequired = 2;
    UITapGestureRecognizer *one = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap:)]; [one requireGestureRecognizerToFail:dbl];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hold:)]; lp.minimumPressDuration = 0.4;
    for (UIGestureRecognizer *g in @[dbl, one, lp]) [self.content addGestureRecognizer:g];
    [self applyTheme];
}
- (void)applyTheme { self.view.backgroundColor = QTheme.current.bg; for (QPageView *v in self.views) [v setNeedsDisplay]; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.zoom.zoomScale != 1) return;
    UIEdgeInsets sa = self.view.safeAreaInsets;
    CGRect area = UIEdgeInsetsInsetRect(self.view.bounds, UIEdgeInsetsMake(MAX(sa.top, 8), MAX(sa.left, 6), MAX(sa.bottom, 8), MAX(sa.right, 6)));
    self.content.frame = self.view.bounds; self.zoom.contentSize = self.view.bounds.size;
    CGFloat asp = QPageView.aspect; NSInteger n = self.views.count;
    CGFloat w = MIN(area.size.width / n, area.size.height * asp), h = w / asp;
    CGFloat x0 = CGRectGetMidX(area) - w * n / 2, y0 = CGRectGetMidY(area) - h / 2;
    for (NSInteger i = 0; i < n; i++) self.views[i].frame = CGRectMake(x0 + i * w, y0, w, h);
}
- (UIView *)viewForZoomingInScrollView:(UIScrollView *)s { return self.content; }
- (void)scrollViewDidEndZooming:(UIScrollView *)s withView:(UIView *)v atScale:(CGFloat)scale {
    CGFloat f = MIN(UIScreen.mainScreen.scale * scale, UIScreen.mainScreen.scale * 3);
    for (QPageView *pv in self.views) { pv.contentScaleFactor = f; [pv setNeedsDisplay]; }
    [self.reader leafZoomChanged:scale > 1.01];
}
- (void)doubleTap:(UITapGestureRecognizer *)g {
    if (self.zoom.zoomScale > 1.01) { [self.zoom setZoomScale:1 animated:YES]; return; }
    CGPoint p = [g locationInView:self.content]; CGFloat s = 2.4;
    CGSize sz = self.zoom.bounds.size;
    [self.zoom zoomToRect:CGRectMake(p.x - sz.width / s / 2, p.y - sz.height / s / 2, sz.width / s, sz.height / s) animated:YES];
}
- (void)tap:(UITapGestureRecognizer *)g { if (self.reader.hideFrom >= 0) [self.reader tapInMemo]; else [self.reader toggleBars]; }
- (void)hold:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    for (QPageView *v in self.views) {
        CGPoint p = [g locationInView:v];
        if (!CGRectContainsPoint(v.bounds, p)) continue;
        int a = [v ayahAtPoint:p];
        if (a >= 0) { QHaptic(1); [self.reader longPressAyah:a inView:v at:p]; }
        return;
    }
}
- (void)showHighlight:(int)a hideFrom:(int)hf to:(int)ht reveal:(NSInteger)r {
    for (QPageView *v in self.views) { v.highlight = a; v.hideTo = ht; v.revealWord = r; v.hideFrom = hf; }
}
@end

#pragma mark - شاشة القراءة

@implementation QReaderVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.hideFrom = self.hideTo = -1;
    self.view.backgroundColor = QTheme.current.bg;
    [self buildBars];
    [self rebuildPVC];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(themeChanged) name:QChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(audioChanged) name:QAudioChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(goNote:) name:QGoTo object:nil];
    self.barsHidden = NO;
    [self performSelector:@selector(autoHide) withObject:nil afterDelay:2.5];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.pvc && self.view.bounds.size.width > 0 && [self wantSpread] != self.spread) [self rebuildPVC];
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; UIApplication.sharedApplication.idleTimerDisabled = QStore.shared.keepAwake; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; UIApplication.sharedApplication.idleTimerDisabled = NO; }
- (BOOL)prefersStatusBarHidden { return self.barsHidden; }
- (UIStatusBarStyle)preferredStatusBarStyle { return QTheme.current.dark ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent; }
- (void)autoHide { if (!self.barsHidden && QAudio.shared.current < 0) [self toggleBars]; }

#pragma mark الصفحات

- (BOOL)wantSpread {
    CGSize s = self.view.bounds.size;
    return QStore.shared.spread && s.width > s.height && s.width >= 640;
}
- (NSInteger)unitFor:(int)p { return self.spread ? (p + 1) / 2 : p; }
- (NSInteger)maxUnit { return self.spread ? 302 : 604; }
- (QLeafVC *)leafFor:(NSInteger)u {
    if (u < 1 || u > self.maxUnit) return nil;
    QLeafVC *l = [QLeafVC new]; l.unit = u; l.reader = self;
    l.pages = self.spread ? @[@(u * 2), @(u * 2 - 1)] : @[@(u)];
    [l loadViewIfNeeded];
    [l showHighlight:self.highlight hideFrom:self.hideFrom to:self.hideTo reveal:self.reveal];
    return l;
}
- (void)rebuildPVC {
    self.spread = [self wantSpread];
    if (self.pvc) { [self.pvc willMoveToParentViewController:nil]; [self.pvc.view removeFromSuperview]; [self.pvc removeFromParentViewController]; }
    BOOL curl = QStore.shared.flipStyle == 0;
    NSDictionary *opt = curl ? @{UIPageViewControllerOptionSpineLocationKey: @(UIPageViewControllerSpineLocationMin)} : @{UIPageViewControllerOptionInterPageSpacingKey: @12};
    self.pvc = [[UIPageViewController alloc] initWithTransitionStyle:curl ? UIPageViewControllerTransitionStylePageCurl : UIPageViewControllerTransitionStyleScroll navigationOrientation:UIPageViewControllerNavigationOrientationHorizontal options:opt];
    self.pvc.dataSource = self; self.pvc.delegate = self;
    // اتجاه التقليب: من الطرف الأيمن (الافتراضي) أو من الأيسر حسب الإعدادات
    self.pvc.flipR = QStore.shared.flipFromRight;
    // نثبّت الاتجاه الأساسي، ونعكس ترتيب الصفحات للمصحف العربي: السحب من اليسار إلى اليمين = الصفحة التالية
    self.pvc.view.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    if (curl) self.pvc.doubleSided = NO;
    [self addChildViewController:self.pvc];
    [self setOverrideTraitCollection:[UITraitCollection traitCollectionWithLayoutDirection:UITraitEnvironmentLayoutDirectionLeftToRight] forChildViewController:self.pvc];
    self.pvc.view.frame = self.view.bounds; self.pvc.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view insertSubview:self.pvc.view atIndex:0];
    [self.pvc didMoveToParentViewController:self];
    // لمسة الطرف في وضع الورق تقلب الصفحة بالغلط: نلغيها ونبقي السحب
    for (UIGestureRecognizer *g in self.pvc.gestureRecognizers) if ([g isKindOfClass:UITapGestureRecognizer.class]) g.enabled = NO;
    [self.pvc setViewControllers:@[[self leafFor:[self unitFor:self.page]]] direction:UIPageViewControllerNavigationDirectionForward animated:NO completion:nil];
    [self pageShown];
}
- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)c {
    [super viewWillTransitionToSize:size withTransitionCoordinator:c];
    [c animateAlongsideTransition:nil completion:^(id ctx) { if ([self wantSpread] != self.spread) [self rebuildPVC]; }];
}
- (UIViewController *)pageViewController:(UIPageViewController *)p viewControllerBeforeViewController:(QLeafVC *)vc { return [self leafFor:vc.unit + (p.flipR ? -1 : 1)]; }
- (UIViewController *)pageViewController:(UIPageViewController *)p viewControllerAfterViewController:(QLeafVC *)vc { return [self leafFor:vc.unit + (p.flipR ? 1 : -1)]; }
- (void)pageViewController:(UIPageViewController *)p didFinishAnimating:(BOOL)f previousViewControllers:(NSArray *)prev transitionCompleted:(BOOL)done {
    if (!done) return;
    QLeafVC *l = (QLeafVC *)p.viewControllers.firstObject;
    self.page = self.spread ? (int)(l.unit * 2 - 1) : (int)l.unit;
    [self pageShown];
}
- (QLeafVC *)currentLeaf { return (QLeafVC *)self.pvc.viewControllers.firstObject; }
- (void)pageShown {
    QStore.shared.lastPage = self.page;
    [self updateTitle];
    [self.readTimer invalidate];
    int p = self.page; BOOL sp = self.spread;
    self.readTimer = [NSTimer scheduledTimerWithTimeInterval:3 repeats:NO block:^(NSTimer *t) { [QStore.shared markRead:p]; if (sp && p + 1 <= 604) [QStore.shared markRead:p + 1]; }];
}
- (void)goToPage:(int)p highlight:(int)a animated:(BOOL)anim {
    p = MAX(1, MIN(604, p));
    NSInteger cur = [self unitFor:self.page], nu = [self unitFor:p];
    self.page = p; self.highlight = a;
    if (nu != cur || !self.currentLeaf) {
        UIPageViewControllerNavigationDirection d = (nu > cur) == self.pvc.flipR ? UIPageViewControllerNavigationDirectionForward : UIPageViewControllerNavigationDirectionReverse;
        [self.pvc setViewControllers:@[[self leafFor:nu]] direction:d animated:anim && labs(nu - cur) == 1 completion:nil];
    } else [self.currentLeaf showHighlight:a hideFrom:self.hideFrom to:self.hideTo reveal:self.reveal];
    [self pageShown];
}
- (void)goNote:(NSNotification *)n {
    int p = [n.userInfo[@"page"] intValue], a = n.userInfo[@"ayah"] ? [n.userInfo[@"ayah"] intValue] : -1;
    if (n.userInfo[@"memo"]) { NSArray *m = n.userInfo[@"memo"]; [self startMemoFrom:[m[0] intValue] to:[m[1] intValue]]; return; }
    [self goToPage:p highlight:a animated:NO];
    if (a >= 0) [self performSelector:@selector(clearHighlight) withObject:nil afterDelay:3.5];
}
- (void)clearHighlight { if (QAudio.shared.current < 0) { self.highlight = -1; [self.currentLeaf showHighlight:-1 hideFrom:self.hideFrom to:self.hideTo reveal:self.reveal]; } }
- (void)leafZoomChanged:(BOOL)zoomed { for (UIGestureRecognizer *g in self.pvc.gestureRecognizers) if (![g isKindOfClass:UITapGestureRecognizer.class]) g.enabled = !zoomed; }

#pragma mark الأشرطة

- (UIButton *)barBtn:(NSString *)icon title:(NSString *)t action:(SEL)s {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c = [UIButtonConfiguration plainButtonConfiguration];
    c.image = [UIImage systemImageNamed:icon]; c.imagePlacement = NSDirectionalRectEdgeTop; c.imagePadding = 3;
    c.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightMedium];
    if (t) { c.title = t; c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) { NSMutableDictionary *m = [a mutableCopy]; m[NSFontAttributeName] = QFont(11, UIFontWeightMedium); return m; }; }
    b.configuration = c; b.accessibilityLabel = t;
    [b addTarget:self action:s forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (UIView *)blurBar {
    UIVisualEffectView *v = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial]];
    v.translatesAutoresizingMaskIntoConstraints = NO; return v;
}
- (void)buildBars {
    UIVisualEffectView *top = (UIVisualEffectView *)[self blurBar]; self.topBar = top; [self.view addSubview:top];
    UIButton *home = [self barBtn:@"house.fill" title:nil action:@selector(close)];
    UIButton *search = [self barBtn:@"magnifyingglass" title:nil action:@selector(openSearch)];
    self.markBtn = [self barBtn:@"bookmark" title:nil action:@selector(markPage)];
    self.titleL = [UILabel new]; self.titleL.font = QHafs(21); self.titleL.textAlignment = NSTextAlignmentCenter;
    self.subL = [UILabel new]; self.subL.font = QFont(12, UIFontWeightMedium); self.subL.textAlignment = NSTextAlignmentCenter;
    UIStackView *mid = [[UIStackView alloc] initWithArrangedSubviews:@[self.titleL, self.subL]]; mid.axis = UILayoutConstraintAxisVertical; mid.spacing = 0;
    UIStackView *ts = [[UIStackView alloc] initWithArrangedSubviews:@[home, mid, search, self.markBtn]]; ts.alignment = UIStackViewAlignmentCenter; ts.spacing = 4;
    ts.translatesAutoresizingMaskIntoConstraints = NO; [top.contentView addSubview:ts];
    [home.widthAnchor constraintEqualToConstant:50].active = YES; [search.widthAnchor constraintEqualToConstant:44].active = YES; [self.markBtn.widthAnchor constraintEqualToConstant:44].active = YES;

    UIVisualEffectView *bot = (UIVisualEffectView *)[self blurBar]; self.bottomBar = bot; [self.view addSubview:bot];
    self.slider = [UISlider new]; self.slider.minimumValue = 1; self.slider.maximumValue = 604;
    self.slider.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;
    [self.slider addTarget:self action:@selector(sliderMoved) forControlEvents:UIControlEventValueChanged];
    [self.slider addTarget:self action:@selector(sliderDone) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    UIStackView *btns = [[UIStackView alloc] initWithArrangedSubviews:@[[self barBtn:@"list.bullet" title:@"الفهرس" action:@selector(openIndex)],
        [self barBtn:@"play.circle.fill" title:@"استماع" action:@selector(listenPage)],
        [self barBtn:@"book.closed.fill" title:@"تسميع" action:@selector(memoPage)],
        [self barBtn:@"bookmark.fill" title:@"العلامات" action:@selector(openMarks)],
        [self barBtn:@"textformat.size" title:@"المظهر" action:@selector(openLook)]]];
    btns.distribution = UIStackViewDistributionFillEqually;
    UIStackView *bs = [[UIStackView alloc] initWithArrangedSubviews:@[self.slider, btns]]; bs.axis = UILayoutConstraintAxisVertical; bs.spacing = 6;
    bs.translatesAutoresizingMaskIntoConstraints = NO; [bot.contentView addSubview:bs];

    // شريط الاستماع
    UIVisualEffectView *pl = (UIVisualEffectView *)[self blurBar]; self.player = pl; pl.layer.cornerRadius = 22; pl.clipsToBounds = YES; [self.view addSubview:pl];
    self.playerL = [UILabel new]; self.playerL.font = QFont(14, UIFontWeightSemibold); self.playerL.numberOfLines = 3; self.playerL.adjustsFontSizeToFitWidth = YES; self.playerL.minimumScaleFactor = 0.7;
    self.playBtn = [self barBtn:@"pause.fill" title:nil action:@selector(playToggle)];
    UIStackView *ps = [[UIStackView alloc] initWithArrangedSubviews:@[[self barBtn:@"person.wave.2.fill" title:nil action:@selector(pickReciter)], self.playerL, self.playBtn, [self barBtn:@"stop.fill" title:nil action:@selector(stopAudio)]]];
    ps.alignment = UIStackViewAlignmentCenter; ps.spacing = 6; ps.translatesAutoresizingMaskIntoConstraints = NO; [pl.contentView addSubview:ps];

    // شريط التسميع
    UIVisualEffectView *mb = (UIVisualEffectView *)[self blurBar]; self.memoBar = mb; mb.layer.cornerRadius = 22; mb.clipsToBounds = YES; [self.view addSubview:mb];
    UIStackView *ms = [[UIStackView alloc] initWithArrangedSubviews:@[[self barBtn:@"text.word.spacing" title:@"كلمة" action:@selector(revealWordBtn)],
        [self barBtn:@"text.alignright" title:@"آية" action:@selector(revealAyah)], [self barBtn:@"eye" title:@"إظهار الكل" action:@selector(revealAll)],
        [self barBtn:@"arrow.counterclockwise" title:@"من جديد" action:@selector(hideAgain)], [self barBtn:@"xmark.circle.fill" title:@"إنهاء" action:@selector(endMemo)]]];
    ms.distribution = UIStackViewDistributionFillEqually; ms.translatesAutoresizingMaskIntoConstraints = NO; [mb.contentView addSubview:ms];

    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [top.topAnchor constraintEqualToAnchor:self.view.topAnchor], [top.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor], [top.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [ts.topAnchor constraintEqualToAnchor:g.topAnchor constant:4], [ts.bottomAnchor constraintEqualToAnchor:top.bottomAnchor constant:-8],
        [ts.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:8], [ts.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-8],
        [bot.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor], [bot.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor], [bot.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [bs.topAnchor constraintEqualToAnchor:bot.topAnchor constant:10], [bs.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-2],
        [bs.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16], [bs.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [pl.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:12], [pl.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-12],
        [pl.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-8],
        [ps.topAnchor constraintEqualToAnchor:pl.topAnchor constant:6], [ps.bottomAnchor constraintEqualToAnchor:pl.bottomAnchor constant:-6],
        [ps.leadingAnchor constraintEqualToAnchor:pl.leadingAnchor constant:8], [ps.trailingAnchor constraintEqualToAnchor:pl.trailingAnchor constant:-8],
        [mb.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:12], [mb.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-12],
        [mb.bottomAnchor constraintEqualToAnchor:pl.topAnchor constant:-8],
        [ms.topAnchor constraintEqualToAnchor:mb.topAnchor constant:6], [ms.bottomAnchor constraintEqualToAnchor:mb.bottomAnchor constant:-6],
        [ms.leadingAnchor constraintEqualToAnchor:mb.leadingAnchor constant:6], [ms.trailingAnchor constraintEqualToAnchor:mb.trailingAnchor constant:-6]]];
    [self themeChanged];
    [self audioChanged];
    self.memoBar.hidden = YES;
}
- (void)themeChanged {
    QTheme *t = QTheme.current;
    self.view.backgroundColor = t.bg;
    for (UIView *b in @[self.topBar, self.bottomBar, self.player, self.memoBar]) ((UIVisualEffectView *)b).overrideUserInterfaceStyle = t.dark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
    self.view.tintColor = t.accent; self.titleL.textColor = t.ink; self.subL.textColor = t.dim; self.playerL.textColor = t.ink;
    self.slider.minimumTrackTintColor = t.accent;
    for (QLeafVC *l in self.pvc.viewControllers) [l applyTheme];
    if (self.pvc && ((QStore.shared.flipStyle == 0) != (self.pvc.transitionStyle == UIPageViewControllerTransitionStylePageCurl) || [self wantSpread] != self.spread || self.pvc.flipR != QStore.shared.flipFromRight)) [self rebuildPVC];
    [self setNeedsStatusBarAppearanceUpdate];
    [self updateTitle];
}
- (void)updateTitle {
    QData *q = QData.shared;
    self.titleL.text = [@"سُورَةُ " stringByAppendingString:[q suraNameDecorated:[q suraOfPage:self.page]]];
    int hq = [q hizbQuarterOfPage:self.page], hizb = (hq + 3) / 4, quarter = (hq - 1) % 4;
    NSArray *qn = @[@"", @"ربع ", @"نصف ", @"ثلاثة أرباع "];
    self.subL.text = [NSString stringWithFormat:@"صفحة %@ • %@ • %@الحزب %@", QNum(self.page), [q juzName:[q juzOfPage:self.page]], qn[quarter], QNum(hizb)];
    self.slider.value = self.page;
    BOOL marked = NO; for (int a = [q firstAyahOfPage:self.page]; a <= [q lastAyahOfPage:self.page]; a++) if ([QStore.shared isBookmarked:a]) marked = YES;
    UIButtonConfiguration *c = self.markBtn.configuration; c.image = [UIImage systemImageNamed:marked ? @"bookmark.fill" : @"bookmark"]; self.markBtn.configuration = c;
}
- (void)toggleBars {
    self.barsHidden = !self.barsHidden;
    [UIView animateWithDuration:0.25 animations:^{
        self.topBar.alpha = self.bottomBar.alpha = self.barsHidden ? 0 : 1;
        [self setNeedsStatusBarAppearanceUpdate];
    }];
    self.topBar.userInteractionEnabled = self.bottomBar.userInteractionEnabled = !self.barsHidden;
    [self layoutFloating];
}
- (void)layoutFloating {
    // الشريطان العائمان فوق الشريط السفلي إذا ظاهر
    CGFloat lift = self.barsHidden ? 0 : self.bottomBar.bounds.size.height - self.view.safeAreaInsets.bottom + 4;
    [UIView animateWithDuration:0.25 animations:^{ self.player.transform = CGAffineTransformMakeTranslation(0, -lift); self.memoBar.transform = CGAffineTransformMakeTranslation(0, -lift); }];
}
- (void)sliderMoved { int p = (int)round(self.slider.value); self.subL.text = [NSString stringWithFormat:@"صفحة %@ • %@", QNum(p), [QData.shared suraName:[QData.shared suraOfPage:p]]]; }
- (void)sliderDone { [self goToPage:(int)round(self.slider.value) highlight:-1 animated:NO]; }
- (void)close { [QAudio.shared stop]; [self dismissViewControllerAnimated:YES completion:nil]; }

#pragma mark الأزرار

- (void)openSearch { QPresent(self, QMakeSearch()); }
- (void)openIndex { QPresent(self, QMakeIndex()); }
- (void)openMarks { QPresent(self, QMakeBookmarks()); }
- (void)markPage {
    QData *q = QData.shared; int a = [q firstAyahOfPage:self.page];
    for (int x = a; x <= [q lastAyahOfPage:self.page]; x++) if ([QStore.shared isBookmarked:x]) { [QStore.shared toggleBookmark:x]; [self updateTitle]; QHaptic(0); return; }
    [QStore.shared toggleBookmark:a]; QHaptic(2); [self updateTitle];
}
- (UIAlertController *)sheet:(NSString *)t msg:(NSString *)m {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:t message:m preferredStyle:UIAlertControllerStyleActionSheet];
    a.popoverPresentationController.sourceView = self.view; a.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height - 120, 1, 1);
    return a;
}
- (void)openLook {
    UIAlertController *a = [self sheet:@"المظهر" msg:@"للتكبير: باعد بين إصبعين على الصفحة، أو اضغط مرتين."];
    NSArray *names = QTheme.names;
    for (NSInteger i = 0; i < (NSInteger)names.count; i++)
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@%@", names[i], QStore.shared.theme == i ? @"  ✓" : @""] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QStore.shared.theme = i; }]];
    [a addAction:[UIAlertAction actionWithTitle:QStore.shared.tajweed ? @"🎨 مصحف التجويد الملوّن: مفعّل ← أوقفه" : @"🎨 مصحف التجويد الملوّن ← فعّله" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QStore.shared.tajweed = !QStore.shared.tajweed; }]];
    [a addAction:[UIAlertAction actionWithTitle:QStore.shared.flipStyle == 0 ? @"التقليب: ورق ← غيّره إلى سحب" : @"التقليب: سحب ← غيّره إلى ورق" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QStore.shared.flipStyle = QStore.shared.flipStyle ? 0 : 1; }]];
    [a addAction:[UIAlertAction actionWithTitle:QStore.shared.flipFromRight ? @"التقليب: سحب من اليمين لليسار ← غيّره" : @"التقليب: سحب من اليسار لليمين ← غيّره" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QStore.shared.flipFromRight = !QStore.shared.flipFromRight; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"الإعدادات" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QPresent(self, QMakeSettings()); }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إغلاق" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark الضغط المطوّل على الآية

- (void)longPressAyah:(int)a inView:(UIView *)v at:(CGPoint)p {
    QData *q = QData.shared;
    self.highlight = a; [self.currentLeaf showHighlight:a hideFrom:self.hideFrom to:self.hideTo reveal:self.reveal];
    NSString *t = [NSString stringWithFormat:@"سورة %@ • الآية %@", [q suraName:[q suraOfAyah:a]], QNum([q ayaNoOfAyah:a])];
    UIAlertController *m = [UIAlertController alertControllerWithTitle:t message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    m.popoverPresentationController.sourceView = v; m.popoverPresentationController.sourceRect = CGRectMake(p.x, p.y, 1, 1);
    int sura = [q suraOfAyah:a], suraEnd = [q ayahIndexSura:sura aya:[q.surahs[sura - 1][2] intValue]];
    __weak typeof(self) w = self;
    [m addAction:[UIAlertAction actionWithTitle:@"📖 التفسير" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [w clearHighlight]; QPresent(w, QMakeTafsir(a)); }]];
    [m addAction:[UIAlertAction actionWithTitle:@"▶︎ استماع للآية" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [QAudio.shared playFrom:a to:a repeatEach:1]; }]];
    [m addAction:[UIAlertAction actionWithTitle:@"▶︎ استماع من هنا إلى آخر السورة" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [QAudio.shared playFrom:a to:suraEnd repeatEach:1]; }]];
    NSInteger rc = MAX(3, QStore.shared.repeatCount);
    [m addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"🔁 تكرار الآية %@ مرات للحفظ", QNum(rc)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [QAudio.shared playFrom:a to:a repeatEach:rc]; }]];
    [m addAction:[UIAlertAction actionWithTitle:@"📍 وقفت هنا" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { QStore.shared.stopAyah = a; QHaptic(2); [w toast:@"تم حفظ موضع وقوفك"]; }]];
    BOOL bm = [QStore.shared isBookmarked:a];
    [m addAction:[UIAlertAction actionWithTitle:bm ? @"إزالة العلامة" : @"🔖 إضافة علامة" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [QStore.shared toggleBookmark:a]; [w updateTitle]; [w toast:bm ? @"أزيلت العلامة" : @"أضيفت العلامة"]; }]];
    [m addAction:[UIAlertAction actionWithTitle:@"📋 نسخ الآية" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { UIPasteboard.generalPasteboard.string = [q copyTextOfAyah:a]; QHaptic(2); [w toast:@"تم نسخ الآية"]; }]];
    [m addAction:[UIAlertAction actionWithTitle:@"مشاركة الآية" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        UIActivityViewController *s = [[UIActivityViewController alloc] initWithActivityItems:@[[q copyTextOfAyah:a]] applicationActivities:nil];
        s.popoverPresentationController.sourceView = v; s.popoverPresentationController.sourceRect = CGRectMake(p.x, p.y, 1, 1);
        [w presentViewController:s animated:YES completion:nil];
    }]];
    [m addAction:[UIAlertAction actionWithTitle:@"🧠 تسميع من هذه الآية" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [w startMemoFrom:a to:[q lastAyahOfPage:w.page + (w.spread ? 1 : 0) > 604 ? 604 : w.page + (w.spread ? 1 : 0)]]; }]];
    [m addAction:[UIAlertAction actionWithTitle:@"➕ إضافة إلى خطة الحفظ" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [w addToMemo:a]; }]];
    [m addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) { [w clearHighlight]; }]];
    [self presentViewController:m animated:YES completion:nil];
}
- (void)addToMemo:(int)a {
    QData *q = QData.shared; int s = [q suraOfAyah:a], n = [q ayaNoOfAyah:a], cnt = [q.surahs[s - 1][2] intValue];
    int pageEnd = [q lastAyahOfPage:[q pageOfAyah:a]]; int pe = [q suraOfAyah:pageEnd] == s ? [q ayaNoOfAyah:pageEnd] : cnt;
    UIAlertController *m = [self sheet:@"إضافة إلى خطة الحفظ" msg:@"كم تبي تحفظ؟"];
    [m addAction:[UIAlertAction actionWithTitle:@"هذه الآية فقط" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [QStore.shared addMemoSura:s from:n to:n]; [self toast:@"أضيفت إلى الحفظ"]; }]];
    if (pe > n) [m addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"إلى آخر الصفحة (الآيات %@–%@)", QNum(n), QNum(pe)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [QStore.shared addMemoSura:s from:n to:pe]; [self toast:@"أضيفت إلى الحفظ"]; }]];
    [m addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"سورة %@ كاملة", [q suraName:s]] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [QStore.shared addMemoSura:s from:1 to:cnt]; [self toast:@"أضيفت إلى الحفظ"]; }]];
    [m addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:m animated:YES completion:nil];
}
- (void)toast:(NSString *)t {
    [self clearHighlight];
    UILabel *l = [UILabel new]; l.text = t; l.font = QFont(15, UIFontWeightSemibold); l.textColor = UIColor.whiteColor; l.textAlignment = NSTextAlignmentCenter;
    l.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.85]; l.layer.cornerRadius = 18; l.clipsToBounds = YES;
    CGSize s = [l sizeThatFits:CGSizeMake(300, 40)];
    l.frame = CGRectMake((self.view.bounds.size.width - s.width - 40) / 2, self.view.safeAreaInsets.top + 70, s.width + 40, 40);
    [self.view addSubview:l]; l.alpha = 0;
    [UIView animateWithDuration:0.2 animations:^{ l.alpha = 1; } completion:^(BOOL f) { [UIView animateWithDuration:0.3 delay:1.4 options:0 animations:^{ l.alpha = 0; } completion:^(BOOL f2) { [l removeFromSuperview]; }]; }];
}

#pragma mark الاستماع

- (void)listenPage {
    QData *q = QData.shared;
    int a = [q firstAyahOfPage:self.page], s = [q suraOfAyah:a], end = [q ayahIndexSura:s aya:[q.surahs[s - 1][2] intValue]];
    [QAudio.shared playFrom:a to:end repeatEach:QStore.shared.repeatCount];
}
- (void)audioChanged {
    QAudio *au = QAudio.shared;
    BOOL on = au.current >= 0;
    self.player.hidden = !on;
    if (on) {
        QData *q = QData.shared;
        NSString *second = au.error ? [au.error stringByAppendingString:@" • اضغط ▶︎ للمحاولة"] : (au.loading ? @"جاري تحميل التلاوة…" : QReciters()[QStore.shared.reciter][0]);
        self.playerL.text = [NSString stringWithFormat:@"%@\n%@", [q ayahLabel:au.current], second];
        self.playerL.textColor = au.error ? UIColor.systemRedColor : QTheme.current.ink;
        UIButtonConfiguration *c = self.playBtn.configuration; c.image = [UIImage systemImageNamed:au.playing && !au.error ? @"pause.fill" : @"play.fill"]; self.playBtn.configuration = c;
        int p = [q pageOfAyah:au.current];
        self.highlight = au.current;
        if ([self unitFor:p] != [self unitFor:self.page]) [self goToPage:p highlight:au.current animated:YES];
        else [self.currentLeaf showHighlight:au.current hideFrom:self.hideFrom to:self.hideTo reveal:self.reveal];
    } else if (self.highlight >= 0) { self.highlight = -1; [self.currentLeaf showHighlight:-1 hideFrom:self.hideFrom to:self.hideTo reveal:self.reveal]; }
    [self layoutFloating];
}
- (void)playToggle { [QAudio.shared toggle]; }
- (void)stopAudio { [QAudio.shared stop]; }
- (void)pickReciter {
    UIAlertController *a = [self sheet:@"القارئ" msg:nil];
    NSArray *r = QReciters();
    for (NSInteger i = 0; i < (NSInteger)r.count; i++)
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@%@", r[i][0], QStore.shared.reciter == i ? @"  ✓" : @""] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            QStore.shared.reciter = i; QAudio *au = QAudio.shared;
            if (au.current >= 0) [au playFrom:au.current to:au.rangeEnd repeatEach:QStore.shared.repeatCount];
        }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark التسميع

- (void)memoPage {
    QData *q = QData.shared; int last = self.spread && self.page < 604 ? self.page + 1 : self.page;
    [self startMemoFrom:[q firstAyahOfPage:self.page] to:[q lastAyahOfPage:last]];
}
- (void)startMemoFrom:(int)a to:(int)b {
    QData *q = QData.shared;
    self.hideFrom = a; self.hideTo = b; self.reveal = [q firstWordOfAyah:a] - 1;
    self.highlight = -1;
    int p = [q pageOfAyah:a];
    if ([self unitFor:p] != [self unitFor:self.page]) [self goToPage:p highlight:-1 animated:NO];
    [self.currentLeaf showHighlight:-1 hideFrom:a to:b reveal:self.reveal];
    self.memoBar.hidden = NO;
    if (!self.barsHidden) [self toggleBars];
    [self toast:@"اقرأ من حفظك، واضغط على الصفحة لإظهار الكلمة التالية"];
}
- (void)refreshMemo { [self.currentLeaf showHighlight:self.highlight hideFrom:self.hideFrom to:self.hideTo reveal:self.reveal]; }
- (void)tapInMemo { [self revealWordBtn]; }
- (void)revealWordBtn {
    QData *q = QData.shared; NSInteger end = [q lastWordOfAyah:self.hideTo];
    if (self.reveal >= end) { [self toast:@"انتهى المقطع، أحسنت"]; return; }
    self.reveal++;
    // علامة نهاية الآية ظاهرة دائماً، فنتجاوزها
    if (self.reveal == [q lastWordOfAyah:[q ayahOfWord:self.reveal]] - 1) self.reveal++;
    // إذا الكلمة في الصفحة التالية ننتقل لها
    int pa = [q pageOfAyah:[q ayahOfWord:MIN(self.reveal + 1, end)]];
    if ([self unitFor:pa] != [self unitFor:self.page]) [self goToPage:pa highlight:-1 animated:YES];
    QHaptic(0); [self refreshMemo];
}
- (void)revealAyah {
    QData *q = QData.shared; int a = [q ayahOfWord:self.reveal + 1]; if (a < 0 || a > self.hideTo) { [self toast:@"انتهى المقطع، أحسنت"]; return; }
    self.reveal = [q lastWordOfAyah:a]; QHaptic(0); [self refreshMemo];
}
- (void)revealAll { self.reveal = [QData.shared lastWordOfAyah:self.hideTo]; [self refreshMemo]; }
- (void)hideAgain { self.reveal = [QData.shared firstWordOfAyah:self.hideFrom] - 1; [self goToPage:[QData.shared pageOfAyah:self.hideFrom] highlight:-1 animated:NO]; [self refreshMemo]; }
- (void)endMemo { self.hideFrom = self.hideTo = -1; self.memoBar.hidden = YES; [self refreshMemo]; }
@end

UIViewController *QMakeReader(int page, int highlight) {
    QReaderVC *r = [QReaderVC new]; r.page = page; r.highlight = highlight;
    QRTL *w = [QRTL wrap:r]; w.modalPresentationStyle = UIModalPresentationFullScreen;
    return w;
}
