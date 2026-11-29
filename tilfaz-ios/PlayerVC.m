#import "TV.h"
#import <QuartzCore/QuartzCore.h>
#import <AVKit/AVKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <mpv/client.h>

// طبقة العرض: تمنع محرك الرسم من تصغير مساحة الرسم إلى نقطة واحدة
@interface TVMetalLayer : CAMetalLayer
@end
@implementation TVMetalLayer
- (void)setDrawableSize:(CGSize)s { if (s.width > 1 && s.height > 1) [super setDrawableSize:s]; }
@end

@interface TVVideoView : UIView
@property (nonatomic, strong) TVMetalLayer *metal;
@property (nonatomic, copy) void (^onResize)(CGSize px);
@property (nonatomic) CGSize lastPx;
@end
@implementation TVVideoView
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.backgroundColor = UIColor.blackColor;
        self.metal = [TVMetalLayer layer];
        self.metal.backgroundColor = UIColor.blackColor.CGColor;
        self.metal.framebufferOnly = YES;
        self.metal.contentsScale = UIScreen.mainScreen.nativeScale;
        [self.layer addSublayer:self.metal];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    UIScreen *sc = self.window.screen ?: UIScreen.mainScreen;
    self.metal.contentsScale = sc.nativeScale;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    self.metal.frame = self.bounds;
    // مساحة الرسم يجب أن تطابق حجم الشاشة الفعلي بالبكسل في كل اتجاه
    CGSize px = CGSizeMake(round(self.bounds.size.width * sc.nativeScale), round(self.bounds.size.height * sc.nativeScale));
    if (px.width > 1 && px.height > 1) self.metal.drawableSize = px;
    [CATransaction commit];
    if (px.width > 1 && px.height > 1 && !CGSizeEqualToSize(px, self.lastPx)) {
        self.lastPx = px;
        if (self.onResize) self.onResize(px);
    }
}
@end

@interface TVPlayerVC () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) TVItem *item;
@property (nonatomic) BOOL fromStart;
@property (nonatomic) mpv_handle *mpv;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, strong) TVVideoView *video;
@property (nonatomic, strong) UIView *controls, *top, *bottom;
@property (nonatomic, strong) UIButton *playBtn, *closeBtn;
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, strong) UILabel *timeL, *remainL, *titleL, *hud, *extLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic) double pos, dur, lastSaved, panStart, speed;
@property (nonatomic) BOOL paused, scrubbing, controlsShown, locked, closing;
@property (nonatomic, strong) NSTimer *hideTimer;
@property (nonatomic, strong) UIWindow *extWindow;
@property (nonatomic) NSInteger panMode; // 1 seek, 2 volume, 3 brightness
@property (nonatomic) int zoomMode;      // 0 fit, 1 fill, 2 stretch
@property (nonatomic, strong) UIButton *lockBtn;
@property (nonatomic) double volume;
@property (nonatomic) BOOL started, fileLoaded;
@property (nonatomic, copy) NSString *loadTarget;
// البث المباشر وقائمة القنوات
@property (nonatomic, strong) NSArray<TVItem *> *list;
@property (nonatomic) BOOL isLive;
@property (nonatomic) NSInteger retries;
@property (nonatomic, strong) UIView *liveBox, *panel;
@property (nonatomic, strong) UILabel *liveBadge, *epgNow, *epgNext;
@property (nonatomic, strong) UIProgressView *epgBar;
@property (nonatomic, strong) UIButton *back10Btn, *fwd10Btn;
@property (nonatomic, strong) UITableView *chTable;
@property (nonatomic, strong) NSTimer *epgTimer;
@property (nonatomic, strong) NSLayoutConstraint *panelOut;
@end

@interface TVPlayerVC () <UITableViewDataSource, UITableViewDelegate>
@end

static void wakeup(void *ctx);

@implementation TVPlayerVC

- (instancetype)initWithItem:(TVItem *)item list:(NSArray<TVItem *> *)list {
    if ((self = [super init])) {
        self.item = item; self.list = list; self.speed = 1; self.volume = 100;
        self.isLive = item.kind == TVKindLive;
    }
    return self;
}

- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return self.locked ? (1 << self.view.window.windowScene.interfaceOrientation) : UIInterfaceOrientationMaskAll; }
- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures { return UIRectEdgeAll; }

#pragma mark - الواجهة

- (UIButton *)iconButton:(NSString *)name size:(CGFloat)s action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setImage:[UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:s weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    b.tintColor = UIColor.whiteColor;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b.widthAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    return b;
}

- (UILabel *)small {
    UILabel *l = [UILabel new];
    l.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    l.textColor = UIColor.whiteColor;
    l.translatesAutoresizingMaskIntoConstraints = NO;
    return l;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    self.view.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight; // شريط الوقت يسير من اليسار لليمين مثل كل المشغلات
    self.queue = dispatch_queue_create("mpv", DISPATCH_QUEUE_SERIAL);

    self.video = [TVVideoView new];
    self.video.frame = self.view.bounds;
    self.video.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.video];

    self.extLabel = [UILabel new];
    self.extLabel.text = L(@"يُعرض الآن على الشاشة الخارجية");
    self.extLabel.textColor = [UIColor colorWithWhite:1 alpha:0.7];
    self.extLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    self.extLabel.hidden = YES;
    self.extLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.extLabel];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.spinner.color = UIColor.whiteColor;
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [self.spinner startAnimating];
    [self.view addSubview:self.spinner];

    self.hud = [UILabel new];
    self.hud.textColor = UIColor.whiteColor; self.hud.textAlignment = NSTextAlignmentCenter;
    self.hud.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    self.hud.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
    self.hud.layer.cornerRadius = 14; self.hud.clipsToBounds = YES;
    self.hud.alpha = 0;
    self.hud.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.hud];

    // طبقة التحكم
    self.controls = [UIView new];
    self.controls.translatesAutoresizingMaskIntoConstraints = NO;
    self.controls.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    [self.view addSubview:self.controls];

    self.top = [UIView new]; self.top.translatesAutoresizingMaskIntoConstraints = NO;
    self.bottom = [UIView new]; self.bottom.translatesAutoresizingMaskIntoConstraints = NO;
    [self.controls addSubview:self.top]; [self.controls addSubview:self.bottom];

    self.closeBtn = [self iconButton:@"xmark" size:20 action:@selector(close)];
    self.titleL = [UILabel new];
    self.titleL.text = self.item.name;
    self.titleL.textColor = UIColor.whiteColor;
    self.titleL.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    self.titleL.textAlignment = NSTextAlignmentNatural;
    self.titleL.translatesAutoresizingMaskIntoConstraints = NO;
    AVRoutePickerView *route = [AVRoutePickerView new];
    route.prioritizesVideoDevices = YES;
    route.tintColor = UIColor.whiteColor; route.activeTintColor = TVAccent;
    route.translatesAutoresizingMaskIntoConstraints = NO;
    UIButton *screen = [self iconButton:@"tv" size:18 action:@selector(screenHelp)];
    self.lockBtn = [self iconButton:@"lock.open" size:18 action:@selector(toggleLock)];
    for (UIView *v in @[self.closeBtn, self.titleL, route, screen, self.lockBtn]) [self.top addSubview:v];

    self.playBtn = [self iconButton:@"pause.fill" size:40 action:@selector(togglePause)];
    UIButton *back = self.isLive ? [self iconButton:@"backward.end.fill" size:28 action:@selector(prevChannel)] : [self iconButton:@"gobackward.10" size:30 action:@selector(back10)];
    UIButton *fwd = self.isLive ? [self iconButton:@"forward.end.fill" size:28 action:@selector(nextChannel)] : [self iconButton:@"goforward.10" size:30 action:@selector(fwd10)];
    self.back10Btn = back; self.fwd10Btn = fwd;
    BOOL hasList = self.list.count > 1;
    back.hidden = self.isLive && !hasList; fwd.hidden = self.isLive && !hasList;
    UIStackView *mid = [[UIStackView alloc] initWithArrangedSubviews:@[back, self.playBtn, fwd]];
    mid.spacing = 50; mid.alignment = UIStackViewAlignmentCenter;
    mid.translatesAutoresizingMaskIntoConstraints = NO;
    [self.controls addSubview:mid];

    self.timeL = [self small]; self.remainL = [self small];
    self.slider = [UISlider new];
    self.slider.minimumTrackTintColor = TVAccent;
    self.slider.maximumTrackTintColor = [UIColor colorWithWhite:1 alpha:0.3];
    [self.slider setThumbImage:[self thumb] forState:UIControlStateNormal];
    self.slider.translatesAutoresizingMaskIntoConstraints = NO;
    [self.slider addTarget:self action:@selector(scrubBegin) forControlEvents:UIControlEventTouchDown];
    [self.slider addTarget:self action:@selector(scrubMove) forControlEvents:UIControlEventValueChanged];
    [self.slider addTarget:self action:@selector(scrubEnd) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    UIButton *subs = [self iconButton:@"captions.bubble" size:20 action:@selector(subMenu:)];
    UIButton *audio = [self iconButton:@"speaker.wave.2" size:20 action:@selector(audioMenu:)];
    UIButton *spd = [self iconButton:@"speedometer" size:20 action:@selector(speedMenu:)];
    UIButton *zoom = [self iconButton:@"arrow.up.left.and.arrow.down.right" size:18 action:@selector(cycleZoom)];
    UIButton *listB = [self iconButton:@"list.bullet" size:20 action:@selector(togglePanel)];
    NSMutableArray *toolViews = [NSMutableArray array];
    if (self.list.count > 1) [toolViews addObject:listB];
    [toolViews addObjectsFromArray:@[subs, audio]];
    if (!self.isLive) [toolViews addObject:spd];
    [toolViews addObject:zoom];
    UIStackView *tools = [[UIStackView alloc] initWithArrangedSubviews:toolViews];
    tools.spacing = 18; tools.translatesAutoresizingMaskIntoConstraints = NO;
    for (UIView *v in @[self.timeL, self.slider, self.remainL, tools]) [self.bottom addSubview:v];

    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.controls.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.controls.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.controls.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.controls.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.top.topAnchor constraintEqualToAnchor:g.topAnchor constant:6],
        [self.top.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:12],
        [self.top.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-12],
        [self.top.heightAnchor constraintEqualToConstant:44],
        [self.closeBtn.leadingAnchor constraintEqualToAnchor:self.top.leadingAnchor],
        [self.closeBtn.centerYAnchor constraintEqualToAnchor:self.top.centerYAnchor],
        [self.titleL.leadingAnchor constraintEqualToAnchor:self.closeBtn.trailingAnchor constant:8],
        [self.titleL.centerYAnchor constraintEqualToAnchor:self.top.centerYAnchor],
        [self.titleL.trailingAnchor constraintLessThanOrEqualToAnchor:self.lockBtn.leadingAnchor constant:-8],
        [route.trailingAnchor constraintEqualToAnchor:self.top.trailingAnchor],
        [route.centerYAnchor constraintEqualToAnchor:self.top.centerYAnchor],
        [route.widthAnchor constraintEqualToConstant:40], [route.heightAnchor constraintEqualToConstant:40],
        [screen.trailingAnchor constraintEqualToAnchor:route.leadingAnchor constant:-4],
        [screen.centerYAnchor constraintEqualToAnchor:self.top.centerYAnchor],
        [self.lockBtn.trailingAnchor constraintEqualToAnchor:screen.leadingAnchor constant:-4],
        [self.lockBtn.centerYAnchor constraintEqualToAnchor:self.top.centerYAnchor],
        [mid.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [mid.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [self.bottom.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [self.bottom.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [self.bottom.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-6],
        [self.bottom.heightAnchor constraintEqualToConstant:92],
        [self.timeL.leadingAnchor constraintEqualToAnchor:self.bottom.leadingAnchor],
        [self.timeL.topAnchor constraintEqualToAnchor:self.bottom.topAnchor constant:8],
        [self.remainL.trailingAnchor constraintEqualToAnchor:self.bottom.trailingAnchor],
        [self.remainL.centerYAnchor constraintEqualToAnchor:self.timeL.centerYAnchor],
        [self.slider.leadingAnchor constraintEqualToAnchor:self.timeL.trailingAnchor constant:10],
        [self.slider.trailingAnchor constraintEqualToAnchor:self.remainL.leadingAnchor constant:-10],
        [self.slider.centerYAnchor constraintEqualToAnchor:self.timeL.centerYAnchor],
        [tools.centerXAnchor constraintEqualToAnchor:self.bottom.centerXAnchor],
        [tools.bottomAnchor constraintEqualToAnchor:self.bottom.bottomAnchor],
        [self.spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:70],
        [self.hud.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.hud.topAnchor constraintEqualToAnchor:g.topAnchor constant:70],
        [self.hud.heightAnchor constraintEqualToConstant:46],
        [self.hud.widthAnchor constraintGreaterThanOrEqualToConstant:130],
        [self.extLabel.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.extLabel.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:-80],
    ]];

    // اللمسات: ضغطة تظهر وتخفي، ضغطتان للتقديم والترجيع، سحب للوقت والصوت والإضاءة، تكبير بإصبعين
    UITapGestureRecognizer *t1 = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap:)];
    UITapGestureRecognizer *t2 = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(doubleTap:)];
    t2.numberOfTapsRequired = 2;
    [t1 requireGestureRecognizerToFail:t2];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)];
    pan.delegate = self;
    UIPinchGestureRecognizer *pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinch:)];
    for (UIGestureRecognizer *r in @[t1, t2, pan, pinch]) { r.delegate = self; [self.view addGestureRecognizer:r]; }

    [self buildLiveUI];
    [self setupMpv];
    [self setupRemote];
    [self updateLiveInfo];
    self.epgTimer = [NSTimer scheduledTimerWithTimeInterval:60 repeats:YES block:^(NSTimer *t) { [self updateLiveInfo]; }];
    [self showControls:YES];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(screensChanged) name:UIScreenDidConnectNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(screensChanged) name:UIScreenDidDisconnectNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(bg) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(fg) name:UIApplicationWillEnterForegroundNotification object:nil];
}

- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; [self screensChanged]; [self videoResized]; }

// يبدأ الفيلم بعد أن تأخذ الشاشة حجمها الحقيقي، وعند تدوير الجوال يعيد ضبط الصورة على الحجم الجديد
- (void)videoResized {
    if (!self.mpv || !self.loadTarget) return;
    if (self.video.lastPx.width < 2) return;
    if (!self.started) {
        self.started = YES;
        const char *cmd[] = {"loadfile", self.loadTarget.UTF8String, NULL};
        mpv_command(self.mpv, cmd);
        return;
    }
    if (!self.fileLoaded) return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(refreshVideoOutput) object:nil];
    [self performSelector:@selector(refreshVideoOutput) withObject:nil afterDelay:0.25];
}

- (void)refreshVideoOutput {
    NSString *vid = [self getProp:@"vid"];
    if (!vid.length || [vid isEqualToString:@"no"]) return;
    [self setProp:"vid" string:@"no"];
    [self setProp:"vid" string:vid];
}

- (UIImage *)thumb {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(16, 16)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *c) { [UIColor.whiteColor setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 16, 16)] fill]; }];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)t {
    if ([t.view isKindOfClass:UIControl.class] || [t.view isDescendantOfView:self.bottom] || [t.view isDescendantOfView:self.top] || (self.panel && [t.view isDescendantOfView:self.panel])) return NO;
    return YES;
}

#pragma mark - واجهة البث المباشر

- (void)buildLiveUI {
    // شارة مباشر ودليل البرامج مكان شريط الوقت
    self.liveBox = [UIView new];
    self.liveBox.translatesAutoresizingMaskIntoConstraints = NO;
    self.liveBadge = [UILabel new];
    self.liveBadge.text = [NSString stringWithFormat:@"  ● %@  ", L(@"مباشر")];
    self.liveBadge.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
    self.liveBadge.textColor = UIColor.whiteColor;
    self.liveBadge.backgroundColor = [UIColor colorWithRed:0.9 green:0.2 blue:0.2 alpha:1];
    self.liveBadge.layer.cornerRadius = 6; self.liveBadge.clipsToBounds = YES;
    self.epgNow = [UILabel new];
    self.epgNow.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    self.epgNow.textColor = UIColor.whiteColor;
    self.epgNext = [UILabel new];
    self.epgNext.font = [UIFont systemFontOfSize:12];
    self.epgNext.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    self.epgBar = [UIProgressView new];
    self.epgBar.progressTintColor = TVAccent; self.epgBar.trackTintColor = [UIColor colorWithWhite:1 alpha:0.2];
    for (UIView *v in @[self.liveBadge, self.epgNow, self.epgNext, self.epgBar]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.liveBox addSubview:v]; }
    // نصوص الدليل تتبع اتجاه اللغة
    UISemanticContentAttribute dir = TVIsArabic() ? UISemanticContentAttributeForceRightToLeft : UISemanticContentAttributeForceLeftToRight;
    self.liveBox.semanticContentAttribute = dir;
    self.epgNow.textAlignment = self.epgNext.textAlignment = TVIsArabic() ? NSTextAlignmentRight : NSTextAlignmentLeft;
    [self.bottom addSubview:self.liveBox];
    [NSLayoutConstraint activateConstraints:@[
        [self.liveBox.topAnchor constraintEqualToAnchor:self.bottom.topAnchor],
        [self.liveBox.leadingAnchor constraintEqualToAnchor:self.bottom.leadingAnchor],
        [self.liveBox.trailingAnchor constraintEqualToAnchor:self.bottom.trailingAnchor],
        [self.liveBadge.leadingAnchor constraintEqualToAnchor:self.liveBox.leadingAnchor],
        [self.liveBadge.topAnchor constraintEqualToAnchor:self.liveBox.topAnchor],
        [self.liveBadge.heightAnchor constraintEqualToConstant:20],
        [self.epgNow.leadingAnchor constraintEqualToAnchor:self.liveBadge.trailingAnchor constant:10],
        [self.epgNow.trailingAnchor constraintEqualToAnchor:self.liveBox.trailingAnchor],
        [self.epgNow.centerYAnchor constraintEqualToAnchor:self.liveBadge.centerYAnchor],
        [self.epgBar.leadingAnchor constraintEqualToAnchor:self.liveBox.leadingAnchor],
        [self.epgBar.trailingAnchor constraintEqualToAnchor:self.liveBox.trailingAnchor],
        [self.epgBar.topAnchor constraintEqualToAnchor:self.liveBadge.bottomAnchor constant:8],
        [self.epgNext.leadingAnchor constraintEqualToAnchor:self.liveBox.leadingAnchor],
        [self.epgNext.trailingAnchor constraintEqualToAnchor:self.liveBox.trailingAnchor],
        [self.epgNext.topAnchor constraintEqualToAnchor:self.epgBar.bottomAnchor constant:5],
    ]];

    // قائمة القنوات الجانبية
    if (self.list.count < 2) return;
    self.panel = [UIVisualEffectView new];
    ((UIVisualEffectView *)self.panel).effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
    self.panel.translatesAutoresizingMaskIntoConstraints = NO;
    self.panel.layer.cornerRadius = 18; self.panel.clipsToBounds = YES;
    self.panel.semanticContentAttribute = dir;
    self.chTable = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.chTable.backgroundColor = UIColor.clearColor;
    self.chTable.dataSource = self; self.chTable.delegate = self;
    self.chTable.rowHeight = 60;
    self.chTable.separatorColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.chTable.semanticContentAttribute = dir;
    self.chTable.translatesAutoresizingMaskIntoConstraints = NO;
    [((UIVisualEffectView *)self.panel).contentView addSubview:self.chTable];
    [self.view addSubview:self.panel];
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    self.panelOut = [self.panel.leadingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:20];
    [NSLayoutConstraint activateConstraints:@[
        self.panelOut,
        [self.panel.topAnchor constraintEqualToAnchor:g.topAnchor constant:8],
        [self.panel.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-8],
        [self.panel.widthAnchor constraintEqualToConstant:MIN(340, UIScreen.mainScreen.bounds.size.width * 0.86)],
        [self.chTable.topAnchor constraintEqualToAnchor:self.panel.topAnchor],
        [self.chTable.bottomAnchor constraintEqualToAnchor:self.panel.bottomAnchor],
        [self.chTable.leadingAnchor constraintEqualToAnchor:self.panel.leadingAnchor],
        [self.chTable.trailingAnchor constraintEqualToAnchor:self.panel.trailingAnchor],
    ]];
    self.panel.hidden = YES;
}

- (void)togglePanel {
    if (!self.panel) return;
    BOOL show = self.panel.hidden;
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    self.panelOut.active = NO;
    self.panelOut = show ? [self.panel.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-8] : [self.panel.leadingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:20];
    self.panelOut.active = YES;
    if (show) {
        self.panel.hidden = NO;
        [self.chTable reloadData];
        NSInteger i = self.currentIndex;
        if (i != NSNotFound) [self.chTable scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:i inSection:0] atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
        [self showControls:NO];
    }
    [UIView animateWithDuration:0.25 animations:^{ [self.view layoutIfNeeded]; } completion:^(BOOL f) { if (!show) self.panel.hidden = YES; }];
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return self.list.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"c"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"c"];
    TVItem *it = self.list[ip.row];
    BOOL cur = [it.uid isEqualToString:self.item.uid];
    c.backgroundColor = cur ? [TVAccent colorWithAlphaComponent:0.35] : UIColor.clearColor;
    c.textLabel.text = it.kind == TVKindLive && it.number ? [NSString stringWithFormat:@"%@  %@", TVNum(it.number, 0), it.name] : it.name;
    c.textLabel.textColor = UIColor.whiteColor;
    c.textLabel.font = [UIFont systemFontOfSize:15 weight:cur ? UIFontWeightBold : UIFontWeightMedium];
    c.detailTextLabel.text = it.kind == TVKindLive ? nil : (it.episode ? [NSString stringWithFormat:L(@"الحلقة %@"), TVNum(it.episode, 0)] : nil);
    c.detailTextLabel.textColor = [UIColor colorWithWhite:1 alpha:0.5];
    c.imageView.contentMode = UIViewContentModeScaleAspectFit;
    TVLogo(c.imageView, it.logo, it.name);
    return c;
}
- (void)tableView:(UITableView *)t willDisplayCell:(UITableViewCell *)c forRowAtIndexPath:(NSIndexPath *)ip {
    c.imageView.frame = CGRectMake(c.imageView.frame.origin.x, 8, 56, 44);
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    [self switchToItem:self.list[ip.row]];
    [self togglePanel];
}

#pragma mark - المحرك

- (void)setOpt:(const char *)k :(NSString *)v { mpv_set_option_string(self.mpv, k, v.UTF8String); }

- (void)setupMpv {
    self.mpv = mpv_create();
    if (!self.mpv) { [self fail:L(@"تعذّر تشغيل محرك العرض.")]; return; }
    int64_t wid = (int64_t)(intptr_t)(__bridge void *)self.video.metal;
    mpv_set_option(self.mpv, "wid", MPV_FORMAT_INT64, &wid);
    BOOL hw = ![[TVStore.shared pref:@"hwdec"] isEqualToString:@"no"];
    BOOL big = [[TVStore.shared pref:@"buffer"] isEqualToString:@"big"];
    [self setOpt:"vo" :@"gpu-next"];
    [self setOpt:"gpu-api" :@"vulkan"];
    [self setOpt:"gpu-context" :@"moltenvk"];
    [self setOpt:"hwdec" :hw ? @"videotoolbox" : @"no"];
    [self setOpt:"video-rotate" :@"no"];
    [self setOpt:"keep-open" :@"yes"];
    [self setOpt:"input-default-bindings" :@"no"];
    [self setOpt:"input-vo-keyboard" :@"no"];
    [self setOpt:"osd-level" :@"0"];
    [self setOpt:"cache" :@"yes"];
    [self setOpt:"demuxer-max-bytes" :big ? @"300MiB" : @"150MiB"];
    [self setOpt:"cache-secs" :big ? @"60" : @"20"];
    [self setOpt:"demuxer-readahead-secs" :big ? @"30" : @"10"];
    [self setOpt:"user-agent" :TVStore.shared.userAgent];
    [self setOpt:"network-timeout" :@"20"];
    [self setOpt:"hls-bitrate" :@"max"];   // أعلى جودة متاحة في البث
    [self setOpt:"stream-lavf-o" :@"reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,reconnect_delay_max=5"];
    [self setOpt:"slang" :TVIsArabic() ? @"ar,ara,en,eng" : @"en,eng,ar,ara"];
    [self setOpt:"subs-fallback" :@"yes"];
    // خط الترجمة: المراعي المرفق مع التطبيق، يدعم العربي والإنجليزي
    NSString *fonts = [NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"fonts"];
    [self setOpt:"sub-fonts-dir" :fonts];
    [self setOpt:"osd-fonts-dir" :fonts];
    [self setOpt:"sub-font" :@"Almarai"];
    [self setOpt:"sub-bold" :@"yes"];
    [self setOpt:"sub-font-size" :[TVStore.shared pref:@"subsize"] ?: @"46"];
    [self setOpt:"sub-border-size" :@"3"];
    [self setOpt:"sub-shadow-offset" :@"1.5"];
    [self setOpt:"sub-margin-y" :@"34"];
    [self setOpt:"sub-ass-shaper" :@"complex"];
    [self setOpt:"sub-codepage" :@"auto"];
    [self setOpt:"embeddedfonts" :@"yes"];
    if (mpv_initialize(self.mpv) < 0) { [self fail:L(@"تعذّر تشغيل محرك العرض.")]; return; }
    mpv_observe_property(self.mpv, 1, "time-pos", MPV_FORMAT_DOUBLE);
    mpv_observe_property(self.mpv, 2, "duration", MPV_FORMAT_DOUBLE);
    mpv_observe_property(self.mpv, 3, "pause", MPV_FORMAT_FLAG);
    mpv_observe_property(self.mpv, 4, "paused-for-cache", MPV_FORMAT_FLAG);
    mpv_observe_property(self.mpv, 5, "eof-reached", MPV_FORMAT_FLAG);
    mpv_set_wakeup_callback(self.mpv, wakeup, (__bridge void *)self);

    NSString *target = self.item.url;
    if (!target.length) { [self fail:L(@"رابط البث غير موجود.")]; return; }
    double start = self.isLive ? 0 : [TVStore.shared resumeFor:self.item.uid];
    if (start > 5) [self setProp:"start" string:[NSString stringWithFormat:@"%.1f", start]];
    self.loadTarget = target;
    [TVStore.shared addRecent:self.item];
    __weak TVPlayerVC *weakSelf = self;
    self.video.onResize = ^(CGSize px) { [weakSelf videoResized]; };
    [self.view setNeedsLayout];
}

static void wakeup(void *ctx) {
    TVPlayerVC *vc = (__bridge TVPlayerVC *)ctx;
    dispatch_async(vc.queue, ^{ [vc readEvents]; });
}

- (void)readEvents {
    while (self.mpv) {
        mpv_event *e = mpv_wait_event(self.mpv, 0);
        if (!e || e->event_id == MPV_EVENT_NONE) break;
        switch (e->event_id) {
            case MPV_EVENT_PROPERTY_CHANGE: {
                mpv_event_property *p = e->data;
                if (!p->data) break;
                NSString *name = @(p->name);
                if ([name isEqualToString:@"time-pos"]) { double v = *(double *)p->data; dispatch_async(dispatch_get_main_queue(), ^{ self.pos = v; [self tick]; }); }
                else if ([name isEqualToString:@"duration"]) { double v = *(double *)p->data; dispatch_async(dispatch_get_main_queue(), ^{ self.dur = v; [self tick]; }); }
                else if ([name isEqualToString:@"pause"]) { int v = *(int *)p->data; dispatch_async(dispatch_get_main_queue(), ^{ self.paused = v; [self updatePlay]; }); }
                else if ([name isEqualToString:@"paused-for-cache"]) { int v = *(int *)p->data; dispatch_async(dispatch_get_main_queue(), ^{ v ? [self.spinner startAnimating] : [self.spinner stopAnimating]; }); }
                else if ([name isEqualToString:@"eof-reached"]) { int v = *(int *)p->data; if (v) dispatch_async(dispatch_get_main_queue(), ^{ [self ended]; }); }
                break;
            }
            case MPV_EVENT_FILE_LOADED: {
                dispatch_async(dispatch_get_main_queue(), ^{ self.fileLoaded = YES; self.retries = 0; [self.spinner stopAnimating]; });
                break;
            }
            case MPV_EVENT_END_FILE: {
                mpv_event_end_file *ef = e->data;
                if (ef->reason == MPV_END_FILE_REASON_ERROR) {
                    int code = ef->error;
                    dispatch_async(dispatch_get_main_queue(), ^{ [self streamFailed:@(mpv_error_string(code))]; });
                }
                break;
            }
            case MPV_EVENT_SHUTDOWN: return;
            default: break;
        }
    }
}

- (void)command:(NSArray<NSString *> *)args {
    if (!self.mpv) return;
    const char **a = calloc(args.count + 1, sizeof(char *));
    for (NSUInteger i = 0; i < args.count; i++) a[i] = args[i].UTF8String;
    mpv_command(self.mpv, a);
    free(a);
}
- (void)setProp:(const char *)k string:(NSString *)v { if (self.mpv) mpv_set_property_string(self.mpv, k, v.UTF8String); }
- (NSString *)getProp:(NSString *)k {
    if (!self.mpv) return nil;
    char *c = mpv_get_property_string(self.mpv, k.UTF8String);
    if (!c) return nil;
    NSString *s = @(c); mpv_free(c); return s;
}

// إعادة الاتصال تلقائياً عند انقطاع البث
- (void)streamFailed:(NSString *)why {
    if (self.closing) return;
    if (self.retries < (self.isLive ? 6 : 2)) {
        self.retries++;
        [self.spinner startAnimating];
        [self flash:L(@"جاري إعادة الاتصال…")];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * self.retries * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (self.closing) return;
            if (!self.isLive && self.pos > 5) [self setProp:"start" string:[NSString stringWithFormat:@"%.1f", self.pos]];
            [self command:@[@"loadfile", self.item.url, @"replace"]];
        });
        return;
    }
    [self fail:self.isLive ? L(@"القناة لا تعمل حالياً أو انقطع الاتصال بالسيرفر. جرّب قناة أخرى أو غيّر صيغة البث من الإعدادات.") : [NSString stringWithFormat:L(@"تعذّر تشغيل الفيديو: %@"), why]];
}

#pragma mark - تبديل القنوات والحلقات

- (void)switchToItem:(TVItem *)it {
    if (!it.url.length || self.closing) return;
    [self saveProgress];
    self.item = it;
    self.isLive = it.kind == TVKindLive;
    self.retries = 0; self.pos = 0; self.dur = 0; self.lastSaved = 0;
    self.titleL.text = it.name;
    double start = self.isLive ? 0 : [TVStore.shared resumeFor:it.uid];
    [self setProp:"start" string:start > 5 ? [NSString stringWithFormat:@"%.1f", start] : @"none"];
    [self.spinner startAnimating];
    [self command:@[@"loadfile", it.url, @"replace"]];
    [TVStore.shared addRecent:it];
    [self.chTable reloadData];
    [self updateLiveInfo];
    [self flash:it.name];
}
- (NSInteger)currentIndex {
    for (NSUInteger i = 0; i < self.list.count; i++) if ([self.list[i].uid isEqualToString:self.item.uid] || [self.list[i].url isEqualToString:self.item.url]) return i;
    return NSNotFound;
}
- (void)stepChannel:(NSInteger)d {
    NSInteger i = self.currentIndex;
    if (i == NSNotFound || self.list.count < 2) return;
    [self switchToItem:self.list[(i + d + self.list.count) % self.list.count]];
    [self bump];
}
- (void)prevChannel { [self stepChannel:-1]; }
- (void)nextChannel { [self stepChannel:1]; }

// دليل البرامج: الآن والتالي
- (void)updateLiveInfo {
    self.liveBox.hidden = !self.isLive;
    self.slider.hidden = self.timeL.hidden = self.remainL.hidden = self.isLive;
    if (!self.isLive) return;
    TVItem *it = self.item;
    self.epgNow.text = L(@"لا يوجد دليل برامج لهذه القناة");
    self.epgNext.text = @""; self.epgBar.hidden = YES;
    [TVEPG.shared nowNext:it completion:^(NSArray<TVProgram *> *progs) {
        if (self.item != it) return;
        TVProgram *n = progs.firstObject, *x = progs.count > 1 ? progs[1] : nil;
        if (!n) return;
        self.epgNow.text = [NSString stringWithFormat:@"%@ – %@  %@", TVClock(n.start), TVClock(n.stop), n.title];
        self.epgNext.text = x ? [NSString stringWithFormat:L(@"التالي %@: %@"), TVClock(x.start), x.title] : @"";
        double total = [n.stop timeIntervalSinceDate:n.start], gone = -[n.start timeIntervalSinceNow];
        self.epgBar.hidden = total <= 0;
        self.epgBar.progress = total > 0 ? MAX(0, MIN(1, gone / total)) : 0;
    }];
}

#pragma mark - التحكم

- (void)tick {
    if (!self.scrubbing && self.dur > 0) self.slider.value = self.pos / self.dur;
    self.timeL.text = TVTime(self.pos);
    self.remainL.text = self.dur > 0 ? [@"-" stringByAppendingString:TVTime(self.dur - self.pos)] : @"";
    if (fabs(self.pos - self.lastSaved) > 5) { self.lastSaved = self.pos; [self saveProgress]; }
    [self updateNowPlaying];
}

- (void)saveProgress {
    if (self.isLive || self.pos < 10) return;
    [TVStore.shared setResume:self.pos duration:self.dur forUid:self.item.uid];
}

- (void)updatePlay {
    [self.playBtn setImage:[UIImage systemImageNamed:self.paused ? @"play.fill" : @"pause.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:40 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    [self updateNowPlaying];
}

- (void)togglePause { [self command:@[@"cycle", @"pause"]]; [self bump]; }
- (void)seekBy:(double)s {
    if (self.isLive) return;
    [self command:@[@"seek", [NSString stringWithFormat:@"%.1f", s], @"relative+keyframes"]];
    [self flash:s > 0 ? [NSString stringWithFormat:@"+%@ ⏩", TVNum(s, 0)] : [NSString stringWithFormat:@"⏪ %@", TVNum(s, 0)]];
}
- (void)back10 { [self seekBy:-10]; [self bump]; }
- (void)fwd10 { [self seekBy:10]; [self bump]; }

- (void)scrubBegin { self.scrubbing = YES; [self.hideTimer invalidate]; }
- (void)scrubMove { self.timeL.text = TVTime(self.slider.value * self.dur); }
- (void)scrubEnd {
    self.scrubbing = NO;
    [self command:@[@"seek", [NSString stringWithFormat:@"%.2f", self.slider.value * 100], @"absolute-percent"]];
    [self bump];
}

- (void)ended {
    if (self.isLive) { [self streamFailed:@"eof"]; return; }
    [TVStore.shared setResume:0 duration:0 forUid:self.item.uid];
    // الحلقة التالية تلقائياً
    NSInteger i = self.currentIndex;
    if (i != NSNotFound && i + 1 < (NSInteger)self.list.count) {
        TVItem *next = self.list[i + 1];
        [self flash:L(@"الحلقة التالية")];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self switchToItem:next]; });
        return;
    }
    [self showControls:YES];
}

- (void)flash:(NSString *)t {
    self.hud.text = [NSString stringWithFormat:@"  %@  ", t];
    self.hud.alpha = 1;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideHud) object:nil];
    [self performSelector:@selector(hideHud) withObject:nil afterDelay:0.9];
}
- (void)hideHud { [UIView animateWithDuration:0.25 animations:^{ self.hud.alpha = 0; }]; }

- (void)showControls:(BOOL)show {
    self.controlsShown = show;
    [UIView animateWithDuration:0.2 animations:^{ self.controls.alpha = show ? 1 : 0; }];
    [self.hideTimer invalidate];
    if (show) self.hideTimer = [NSTimer scheduledTimerWithTimeInterval:4 repeats:NO block:^(NSTimer *t) { if (!self.paused && !self.scrubbing) [self showControls:NO]; }];
}
- (void)bump { [self showControls:YES]; }

- (void)tap:(UITapGestureRecognizer *)g {
    if (self.panel && !self.panel.hidden) { [self togglePanel]; return; }
    if (self.locked) { self.lockBtn.superview.alpha = 1; [self showControls:!self.controlsShown]; return; }
    [self showControls:!self.controlsShown];
}
- (void)doubleTap:(UITapGestureRecognizer *)g {
    if (self.locked) return;
    CGFloat x = [g locationInView:self.view].x, w = self.view.bounds.size.width;
    if (self.isLive) { [self togglePause]; return; }
    if (x < w * 0.35) [self seekBy:-10];
    else if (x > w * 0.65) [self seekBy:10];
    else [self togglePause];
}

- (void)pan:(UIPanGestureRecognizer *)g {
    if (self.locked) return;
    CGPoint t = [g translationInView:self.view], loc = [g locationInView:self.view];
    if (g.state == UIGestureRecognizerStateBegan) {
        CGPoint v = [g velocityInView:self.view];
        if (fabs(v.x) > fabs(v.y)) { self.panMode = self.isLive ? 0 : 1; self.panStart = self.pos; }
        else { self.panMode = loc.x > self.view.bounds.size.width / 2 ? 2 : 3; self.panStart = self.panMode == 2 ? self.volume : UIScreen.mainScreen.brightness; }
    } else if (g.state == UIGestureRecognizerStateChanged) {
        if (self.panMode == 1 && self.dur > 0) {
            double target = MAX(0, MIN(self.dur, self.panStart + t.x / self.view.bounds.size.width * MIN(self.dur, 600)));
            [self flash:[NSString stringWithFormat:@"%@ / %@", TVTime(target), TVTime(self.dur)]];
            self.slider.value = target / self.dur;
        } else if (self.panMode == 2) {
            self.volume = MAX(0, MIN(150, self.panStart - t.y / self.view.bounds.size.height * 150));
            [self setProp:"volume" string:[NSString stringWithFormat:@"%.0f", self.volume]];
            [self flash:[NSString stringWithFormat:L(@"الصوت %@٪"), TVNum(self.volume, 0)]];
        } else if (self.panMode == 3) {
            CGFloat b = MAX(0, MIN(1, self.panStart - t.y / self.view.bounds.size.height));
            UIScreen.mainScreen.brightness = b;
            [self flash:[NSString stringWithFormat:L(@"الإضاءة %@٪"), TVNum(b * 100, 0)]];
        }
    } else if (g.state == UIGestureRecognizerStateEnded && self.panMode == 1 && self.dur > 0) {
        [self command:@[@"seek", [NSString stringWithFormat:@"%.2f", self.slider.value * self.dur], @"absolute"]];
    }
}

- (void)pinch:(UIPinchGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded || self.locked) return;
    self.zoomMode = g.scale > 1 ? 1 : 0;
    [self applyZoom];
}
- (void)cycleZoom { self.zoomMode = (self.zoomMode + 1) % 3; [self applyZoom]; [self bump]; }
- (void)applyZoom {
    if (self.zoomMode == 0) { [self setProp:"panscan" string:@"0"]; [self setProp:"keepaspect" string:@"yes"]; [self flash:L(@"ملاءمة الشاشة")]; }
    else if (self.zoomMode == 1) { [self setProp:"keepaspect" string:@"yes"]; [self setProp:"panscan" string:@"1.0"]; [self flash:L(@"تعبئة الشاشة")]; }
    else { [self setProp:"panscan" string:@"0"]; [self setProp:"keepaspect" string:@"no"]; [self flash:L(@"تمديد")]; }
}

- (void)toggleLock {
    self.locked = !self.locked;
    [self.lockBtn setImage:[UIImage systemImageNamed:self.locked ? @"lock.fill" : @"lock.open" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    for (UIView *v in self.controls.subviews) if (v != self.top) v.hidden = self.locked;
    for (UIView *v in self.top.subviews) if (v != self.lockBtn) v.hidden = self.locked;
    if (@available(iOS 16.0, *)) [self setNeedsUpdateOfSupportedInterfaceOrientations];
    [self flash:self.locked ? L(@"تم قفل الشاشة") : L(@"تم فتح القفل")];
    [self bump];
}

#pragma mark - القوائم

- (NSArray<NSDictionary *> *)tracks:(NSString *)type {
    NSMutableArray *out = [NSMutableArray array];
    int n = [[self getProp:@"track-list/count"] intValue];
    for (int i = 0; i < n; i++) {
        NSString *b = [NSString stringWithFormat:@"track-list/%d/", i];
        if (![[self getProp:[b stringByAppendingString:@"type"]] isEqualToString:type]) continue;
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        d[@"id"] = [self getProp:[b stringByAppendingString:@"id"]] ?: @"";
        d[@"title"] = [self getProp:[b stringByAppendingString:@"title"]] ?: @"";
        d[@"lang"] = [self getProp:[b stringByAppendingString:@"lang"]] ?: @"";
        d[@"codec"] = [self getProp:[b stringByAppendingString:@"codec"]] ?: @"";
        d[@"selected"] = @([[self getProp:[b stringByAppendingString:@"selected"]] isEqualToString:@"yes"]);
        d[@"external"] = @([[self getProp:[b stringByAppendingString:@"external"]] isEqualToString:@"yes"]);
        [out addObject:d];
    }
    return out;
}

- (NSString *)langName:(NSString *)code {
    NSDictionary *map = @{@"ar": @"ara", @"en": @"eng", @"fr": @"fre", @"es": @"spa", @"de": @"ger", @"tr": @"tur", @"hi": @"hin", @"ur": @"urd", @"fa": @"per"};
    if (!code.length) return @"";
    NSString *c = code.lowercaseString;
    for (NSString *k in map) if ([c isEqualToString:map[k]]) { c = k; break; }
    NSString *n = [[NSLocale localeWithLocaleIdentifier:TVIsArabic() ? @"ar" : @"en"] localizedStringForLanguageCode:c];
    return n ?: code;
}

- (NSString *)trackLabel:(NSDictionary *)t index:(NSUInteger)i {
    NSMutableArray *a = [NSMutableArray array];
    NSString *ln = [self langName:t[@"lang"]];
    if (ln.length) [a addObject:ln];
    if ([t[@"title"] length]) [a addObject:t[@"title"]];
    if (!a.count) [a addObject:[NSString stringWithFormat:L(@"مسار %@"), TVNum(i + 1, 0)]];
    if ([t[@"external"] boolValue]) [a addObject:L(@"خارجية")];
    return [NSString stringWithFormat:@"%@%@", [t[@"selected"] boolValue] ? @"✓ " : @"", [a componentsJoinedByString:@" · "]];
}

- (void)sheet:(UIAlertController *)a from:(UIView *)v {
    a.popoverPresentationController.sourceView = v;
    a.popoverPresentationController.sourceRect = v.bounds;
    [self.hideTimer invalidate];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)subMenu:(UIButton *)b {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"الترجمة") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *ts = [self tracks:@"sub"];
    for (NSUInteger i = 0; i < ts.count; i++) {
        NSDictionary *t = ts[i];
        [a addAction:[UIAlertAction actionWithTitle:[self trackLabel:t index:i] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self setProp:"sid" string:t[@"id"]]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إيقاف الترجمة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self setProp:"sid" string:@"no"]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"تأخير أو تقديم الترجمة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self delayMenu:@"sub-delay" from:b]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حجم خط الترجمة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self sizeMenu:b]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self sheet:a from:b];
}

- (void)delayMenu:(NSString *)prop from:(UIView *)v {
    double cur = [[self getProp:prop] doubleValue];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[prop isEqualToString:@"sub-delay"] ? L(@"توقيت الترجمة") : L(@"توقيت الصوت") message:[NSString stringWithFormat:L(@"الحالي: %@ ثانية"), TVNum(cur, 1)] preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *d in @[@-2, @-1, @-0.5, @-0.1, @0.1, @0.5, @1, @2]) {
        NSString *t = [NSString stringWithFormat:@"%@%@ %@", d.doubleValue > 0 ? @"+" : @"", TVNum(d.doubleValue, d.doubleValue == (int)d.doubleValue ? 0 : 1), L(@"ثانية")];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            [self command:@[@"add", prop, d.stringValue]];
            [self flash:[NSString stringWithFormat:L(@"التأخير %@ ثانية"), TVNum([[self getProp:prop] doubleValue], 1)]];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إرجاع إلى صفر") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { [self setProp:prop.UTF8String string:@"0"]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self sheet:a from:v];
}

- (void)sizeMenu:(UIView *)v {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"حجم خط الترجمة") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *sizes = @[@[L(@"صغير"), @"36"], @[L(@"متوسط"), @"46"], @[L(@"كبير"), @"56"], @[L(@"كبير جداً"), @"68"]];
    for (NSArray *s in sizes) {
        [a addAction:[UIAlertAction actionWithTitle:s[0] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            [self setProp:"sub-font-size" string:s[1]];
            [TVStore.shared setPref:s[1] key:@"subsize"];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self sheet:a from:v];
}

- (void)audioMenu:(UIButton *)b {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"الصوت") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *ts = [self tracks:@"audio"];
    for (NSUInteger i = 0; i < ts.count; i++) {
        NSDictionary *t = ts[i];
        [a addAction:[UIAlertAction actionWithTitle:[self trackLabel:t index:i] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self setProp:"aid" string:t[@"id"]]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"توقيت الصوت") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self delayMenu:@"audio-delay" from:b]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self sheet:a from:b];
}

- (void)speedMenu:(UIButton *)b {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"سرعة التشغيل") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *s in @[@0.5, @0.75, @1, @1.25, @1.5, @1.75, @2]) {
        NSString *t = [NSString stringWithFormat:@"%@%@×", fabs(s.doubleValue - self.speed) < 0.01 ? @"✓ " : @"", TVNum(s.doubleValue, s.doubleValue == 1 ? 0 : 2)];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            self.speed = s.doubleValue;
            [self setProp:"speed" string:s.stringValue];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self sheet:a from:b];
}

#pragma mark - الشاشة الخارجية

- (void)screenHelp {
    BOOL ext = self.extWindow != nil;
    [self presentViewController:TVAlert(L(@"العرض على التلفزيون"), ext ? L(@"البث يُعرض الآن على الشاشة الخارجية، وجوالك صار جهاز التحكم.") : L(@"افتح مركز التحكم في الآيفون واختر «انعكاس الشاشة»، ثم اختر التلفزيون أو جهاز أبل تي في. سيظهر البث على الشاشة كاملة، ويصبح الجوال جهاز تحكم.\n\nيمكنك أيضاً توصيل الآيفون بالتلفزيون بسلك.")) animated:YES completion:nil];
}

- (void)screensChanged {
    UIScreen *ext = nil;
    for (UIScreen *s in UIScreen.screens) if (s != UIScreen.mainScreen) { ext = s; break; }
    if (ext && !self.extWindow) {
        UIWindow *w = [[UIWindow alloc] initWithFrame:ext.bounds];
        w.screen = ext;
        UIViewController *root = [UIViewController new];
        root.view.backgroundColor = UIColor.blackColor;
        w.rootViewController = root;
        w.hidden = NO;
        self.extWindow = w;
        [self.video removeFromSuperview];
        self.video.frame = root.view.bounds;
        [root.view addSubview:self.video];
        self.extLabel.hidden = NO;
        [self flash:L(@"العرض على الشاشة الخارجية")];
    } else if (!ext && self.extWindow) {
        [self.video removeFromSuperview];
        self.video.frame = self.view.bounds;
        [self.view insertSubview:self.video atIndex:0];
        self.extWindow.hidden = YES;
        self.extWindow = nil;
        self.extLabel.hidden = YES;
    }
}

#pragma mark - الخلفية والتحكم من شاشة القفل

- (void)bg { if (!self.extWindow) [self setProp:"vid" string:@"no"]; }
- (void)fg { [self setProp:"vid" string:@"auto"]; }

- (void)setupRemote {
    MPRemoteCommandCenter *c = MPRemoteCommandCenter.sharedCommandCenter;
    [c.togglePlayPauseCommand addTarget:self action:@selector(remoteToggle)];
    [c.playCommand addTarget:self action:@selector(remotePlay)];
    [c.pauseCommand addTarget:self action:@selector(remotePause)];
    c.skipForwardCommand.preferredIntervals = @[@10]; c.skipBackwardCommand.preferredIntervals = @[@10];
    [c.skipForwardCommand addTarget:self action:@selector(remoteFwd)];
    [c.skipBackwardCommand addTarget:self action:@selector(remoteBack)];
    [c.changePlaybackPositionCommand addTarget:self action:@selector(remoteSeek:)];
}
- (MPRemoteCommandHandlerStatus)remoteToggle { [self togglePause]; return MPRemoteCommandHandlerStatusSuccess; }
- (MPRemoteCommandHandlerStatus)remotePlay { [self setProp:"pause" string:@"no"]; return MPRemoteCommandHandlerStatusSuccess; }
- (MPRemoteCommandHandlerStatus)remotePause { [self setProp:"pause" string:@"yes"]; return MPRemoteCommandHandlerStatusSuccess; }
- (MPRemoteCommandHandlerStatus)remoteFwd { [self seekBy:10]; return MPRemoteCommandHandlerStatusSuccess; }
- (MPRemoteCommandHandlerStatus)remoteBack { [self seekBy:-10]; return MPRemoteCommandHandlerStatusSuccess; }
- (MPRemoteCommandHandlerStatus)remoteSeek:(MPChangePlaybackPositionCommandEvent *)e { [self command:@[@"seek", [NSString stringWithFormat:@"%.1f", e.positionTime], @"absolute"]]; return MPRemoteCommandHandlerStatusSuccess; }

- (void)updateNowPlaying {
    if (self.closing) return;
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = @{
        MPMediaItemPropertyTitle: self.item.name ?: @"",
        MPMediaItemPropertyPlaybackDuration: @(self.dur),
        MPNowPlayingInfoPropertyElapsedPlaybackTime: @(self.pos),
        MPNowPlayingInfoPropertyPlaybackRate: @(self.paused ? 0 : self.speed),
    };
}

#pragma mark - الإغلاق

- (void)fail:(NSString *)msg {
    [self.spinner stopAnimating];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"تعذّر التشغيل") message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حسناً") style:UIAlertActionStyleCancel handler:^(UIAlertAction *_) { [self close]; }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)close {
    if (self.closing) return;
    self.closing = YES;
    [self saveProgress];
    [self.hideTimer invalidate];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    MPRemoteCommandCenter *c = MPRemoteCommandCenter.sharedCommandCenter;
    for (MPRemoteCommand *cmd in @[c.togglePlayPauseCommand, c.playCommand, c.pauseCommand, c.skipForwardCommand, c.skipBackwardCommand, c.changePlaybackPositionCommand]) [cmd removeTarget:self];
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = nil;
    mpv_handle *h = self.mpv;
    if (h) {
        mpv_set_wakeup_callback(h, NULL, NULL);
        self.mpv = NULL;
        dispatch_async(self.queue, ^{ mpv_terminate_destroy(h); });
    }
    self.extWindow.hidden = YES; self.extWindow = nil;
    [self.epgTimer invalidate];
    [NSNotificationCenter.defaultCenter postNotificationName:TVChanged object:nil];
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
