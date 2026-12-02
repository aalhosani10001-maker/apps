#import "CN.h"
#import <QuartzCore/QuartzCore.h>
#import <AVKit/AVKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <mpv/client.h>

// طبقة العرض: تمنع محرك الرسم من تصغير مساحة الرسم إلى نقطة واحدة
@interface CNMetalLayer : CAMetalLayer
@end
@implementation CNMetalLayer
- (void)setDrawableSize:(CGSize)s { if (s.width > 1 && s.height > 1) [super setDrawableSize:s]; }
@end

@interface CNVideoView : UIView
@property (nonatomic, strong) CNMetalLayer *metal;
@property (nonatomic, copy) void (^onResize)(CGSize px);
@property (nonatomic) CGSize lastPx;
@end
@implementation CNVideoView
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.backgroundColor = UIColor.blackColor;
        self.metal = [CNMetalLayer layer];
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

@interface CNPlayerVC () <UIGestureRecognizerDelegate, CNAirPlayHost, AVRoutePickerViewDelegate>
@property (nonatomic, strong) CNItem *item;
@property (nonatomic) BOOL fromStart;
@property (nonatomic) mpv_handle *mpv;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, strong) CNVideoView *video;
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
@property (nonatomic, strong) CNAirPlay *air;
@property (nonatomic) BOOL airGaveUp;
@property (nonatomic, copy) NSString *lastRoute;
@property (nonatomic) CFTimeInterval lastRouteCheck;
@end

static void wakeup(void *ctx);

@implementation CNPlayerVC

- (instancetype)initWithItem:(CNItem *)item fromStart:(BOOL)fromStart {
    if ((self = [super init])) { self.item = item; self.fromStart = fromStart; self.speed = 1; self.volume = 100; }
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

    self.video = [CNVideoView new];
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
    self.titleL.text = self.item.displayTitle;
    self.titleL.textColor = UIColor.whiteColor;
    self.titleL.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    self.titleL.textAlignment = NSTextAlignmentNatural;
    self.titleL.translatesAutoresizingMaskIntoConstraints = NO;
    AVRoutePickerView *route = [AVRoutePickerView new];
    route.prioritizesVideoDevices = YES;
    route.delegate = self;
    route.tintColor = UIColor.whiteColor; route.activeTintColor = CNAccent;
    route.translatesAutoresizingMaskIntoConstraints = NO;
    UIButton *screen = [self iconButton:@"tv" size:18 action:@selector(screenHelp)];
    self.lockBtn = [self iconButton:@"lock.open" size:18 action:@selector(toggleLock)];
    for (UIView *v in @[self.closeBtn, self.titleL, route, screen, self.lockBtn]) [self.top addSubview:v];

    self.playBtn = [self iconButton:@"pause.fill" size:40 action:@selector(togglePause)];
    UIButton *back = [self iconButton:@"gobackward.10" size:30 action:@selector(back10)];
    UIButton *fwd = [self iconButton:@"goforward.10" size:30 action:@selector(fwd10)];
    UIStackView *mid = [[UIStackView alloc] initWithArrangedSubviews:@[back, self.playBtn, fwd]];
    mid.spacing = 50; mid.alignment = UIStackViewAlignmentCenter;
    mid.translatesAutoresizingMaskIntoConstraints = NO;
    [self.controls addSubview:mid];

    self.timeL = [self small]; self.remainL = [self small];
    self.slider = [UISlider new];
    self.slider.minimumTrackTintColor = CNAccent;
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
    UIStackView *tools = [[UIStackView alloc] initWithArrangedSubviews:@[subs, audio, spd, zoom]];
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

    [self setupMpv];
    [self setupRemote];
    [self showControls:YES];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(screensChanged) name:UIScreenDidConnectNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(screensChanged) name:UIScreenDidDisconnectNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(bg) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(fg) name:UIApplicationWillEnterForegroundNotification object:nil];
    self.air = [CNAirPlay new];
    self.air.host = self;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(routeChanged:) name:AVAudioSessionRouteChangeNotification object:nil];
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
    if ([t.view isKindOfClass:UIControl.class] || [t.view isDescendantOfView:self.bottom] || [t.view isDescendantOfView:self.top]) return NO;
    return YES;
}

#pragma mark - المحرك

- (void)setOpt:(const char *)k :(NSString *)v { mpv_set_option_string(self.mpv, k, v.UTF8String); }

- (void)setupMpv {
    self.mpv = mpv_create();
    if (!self.mpv) { [self fail:L(@"تعذّر تشغيل محرك العرض.")]; return; }
    int64_t wid = (int64_t)(intptr_t)(__bridge void *)self.video.metal;
    mpv_set_option(self.mpv, "wid", MPV_FORMAT_INT64, &wid);
    BOOL hw = ![[CNStore.shared setting:@"hwdec"] isEqualToString:@"no"];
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
    [self setOpt:"demuxer-max-bytes" :@"150MiB"];
    [self setOpt:"user-agent" :@"Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"];
    NSString *sl = [CNStore.shared setting:@"sublang"] ?: @"ar";
    [self setOpt:"slang" :[sl isEqualToString:@"en"] ? @"en,eng,ar,ara" : @"ar,ara,en,eng"];
    [self setOpt:"subs-fallback" :@"yes"];
    // خط الترجمة: المراعي المرفق مع التطبيق، يدعم العربي والإنجليزي
    NSString *fonts = [NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"fonts"];
    [self setOpt:"sub-fonts-dir" :fonts];
    [self setOpt:"osd-fonts-dir" :fonts];
    [self setOpt:"sub-font" :@"Almarai"];
    [self setOpt:"sub-bold" :@"yes"];
    [self setOpt:"sub-font-size" :[CNStore.shared setting:@"subsize"] ?: @"46"];
    [self setOpt:"sub-border-size" :@"3"];
    [self setOpt:"sub-shadow-offset" :@"1.5"];
    [self setOpt:"sub-margin-y" :@"34"];
    [self setOpt:"sub-ass-shaper" :@"complex"];
    [self setOpt:"sub-codepage" :@"auto"];
    [self setOpt:"embeddedfonts" :@"yes"];
    NSError *aerr = nil;
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeMoviePlayback options:0 error:nil];
    if (![AVAudioSession.sharedInstance setActive:YES error:&aerr]) CNLog(@"audio session activate failed: %@", aerr.localizedDescription);
    if (mpv_initialize(self.mpv) < 0) { [self fail:L(@"تعذّر تشغيل محرك العرض.")]; return; }
    mpv_observe_property(self.mpv, 1, "time-pos", MPV_FORMAT_DOUBLE);
    mpv_observe_property(self.mpv, 2, "duration", MPV_FORMAT_DOUBLE);
    mpv_observe_property(self.mpv, 3, "pause", MPV_FORMAT_FLAG);
    mpv_observe_property(self.mpv, 4, "paused-for-cache", MPV_FORMAT_FLAG);
    mpv_observe_property(self.mpv, 5, "eof-reached", MPV_FORMAT_FLAG);
    mpv_set_wakeup_callback(self.mpv, wakeup, (__bridge void *)self);

    NSURL *u = [self.item openURL];
    if (!u) { [self fail:L(@"تعذّر الوصول إلى ملف الفيلم. ربما نُقل أو حُذف.")]; return; }
    NSString *target = u.isFileURL ? u.path : u.absoluteString;
    double start = self.fromStart ? 0 : self.item.resume;
    if (self.item.duration > 0 && start > self.item.duration - 30) start = 0;
    if (start > 5) [self setProp:"start" string:[NSString stringWithFormat:@"%.1f", start]];
    self.loadTarget = target;
    __weak CNPlayerVC *weakSelf = self;
    self.video.onResize = ^(CGSize px) { [weakSelf videoResized]; };
    [self.view setNeedsLayout];
    [CNStore.shared setState:NSDate.date key:@"last" item:self.item];
}

static void wakeup(void *ctx) {
    CNPlayerVC *vc = (__bridge CNPlayerVC *)ctx;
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
                dispatch_async(dispatch_get_main_queue(), ^{ self.fileLoaded = YES; [self.spinner stopAnimating]; [self loadExternalSubs];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self routeChanged:nil]; }); });
                break;
            }
            case MPV_EVENT_END_FILE: {
                mpv_event_end_file *ef = e->data;
                if (ef->reason == MPV_END_FILE_REASON_ERROR) {
                    int code = ef->error;
                    dispatch_async(dispatch_get_main_queue(), ^{ [self fail:[NSString stringWithFormat:L(@"تعذّر تشغيل الفيلم: %@"), @(mpv_error_string(code))]]; });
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

- (void)loadExternalSubs {
    for (NSString *p in [CNStore.shared subtitlesFor:self.item]) [self command:@[@"sub-add", p, @"auto"]];
}

#pragma mark - التحكم

- (void)tick {
    if (!self.scrubbing && self.dur > 0) self.slider.value = self.pos / self.dur;
    self.timeL.text = CNTime(self.pos);
    self.remainL.text = self.dur > 0 ? [@"-" stringByAppendingString:CNTime(self.dur - self.pos)] : @"";
    if (fabs(self.pos - self.lastSaved) > 5) { self.lastSaved = self.pos; [self saveProgress]; }
    [self updateNowPlaying];
    // فحص دوري للمخرج: لا نعتمد على إشعار النظام وحده
    if (!self.air.active && CACurrentMediaTime() - self.lastRouteCheck > 1) { self.lastRouteCheck = CACurrentMediaTime(); [self checkRoute]; }
}

- (void)saveProgress {
    if (self.pos > 0) [CNStore.shared setState:@(self.pos) key:@"pos" item:self.item];
    if (self.dur > 0) [CNStore.shared setState:@(self.dur) key:@"dur" item:self.item];
}

- (void)updatePlay {
    [self.playBtn setImage:[UIImage systemImageNamed:self.paused ? @"play.fill" : @"pause.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:40 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    [self updateNowPlaying];
}

- (void)togglePause { if (self.air.active) [self.air togglePause]; else [self command:@[@"cycle", @"pause"]]; [self bump]; }
- (void)seekAbs:(double)t {
    if (self.air.active) [self.air seekTo:t];
    else [self command:@[@"seek", [NSString stringWithFormat:@"%.2f", t], @"absolute"]];
}
- (void)seekBy:(double)s {
    if (self.air.active) [self.air seekTo:self.air.position + s];
    else [self command:@[@"seek", [NSString stringWithFormat:@"%.1f", s], @"relative+keyframes"]];
    [self flash:s > 0 ? [NSString stringWithFormat:@"+%@ ⏩", CNNum(s, 0)] : [NSString stringWithFormat:@"⏪ %@", CNNum(s, 0)]];
}
- (void)back10 { [self seekBy:-10]; [self bump]; }
- (void)fwd10 { [self seekBy:10]; [self bump]; }

- (void)scrubBegin { self.scrubbing = YES; [self.hideTimer invalidate]; }
- (void)scrubMove { self.timeL.text = CNTime(self.slider.value * self.dur); }
- (void)scrubEnd {
    self.scrubbing = NO;
    if (self.air.active) [self seekAbs:self.slider.value * self.dur];
    else [self command:@[@"seek", [NSString stringWithFormat:@"%.2f", self.slider.value * 100], @"absolute-percent"]];
    [self bump];
}

- (void)ended {
    [CNStore.shared setState:@0 key:@"pos" item:self.item];
    [CNStore.shared setState:@YES key:@"watched" item:self.item];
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
    if (self.locked) { self.lockBtn.superview.alpha = 1; [self showControls:!self.controlsShown]; return; }
    [self showControls:!self.controlsShown];
}
- (void)doubleTap:(UITapGestureRecognizer *)g {
    if (self.locked) return;
    CGFloat x = [g locationInView:self.view].x, w = self.view.bounds.size.width;
    if (x < w * 0.35) [self seekBy:-10];
    else if (x > w * 0.65) [self seekBy:10];
    else [self togglePause];
}

- (void)pan:(UIPanGestureRecognizer *)g {
    if (self.locked) return;
    CGPoint t = [g translationInView:self.view], loc = [g locationInView:self.view];
    if (g.state == UIGestureRecognizerStateBegan) {
        CGPoint v = [g velocityInView:self.view];
        if (fabs(v.x) > fabs(v.y)) { self.panMode = 1; self.panStart = self.pos; }
        else { self.panMode = loc.x > self.view.bounds.size.width / 2 ? 2 : 3; self.panStart = self.panMode == 2 ? self.volume : UIScreen.mainScreen.brightness; }
    } else if (g.state == UIGestureRecognizerStateChanged) {
        if (self.panMode == 1 && self.dur > 0) {
            double target = MAX(0, MIN(self.dur, self.panStart + t.x / self.view.bounds.size.width * MIN(self.dur, 600)));
            [self flash:[NSString stringWithFormat:@"%@ / %@", CNTime(target), CNTime(self.dur)]];
            self.slider.value = target / self.dur;
        } else if (self.panMode == 2) {
            self.volume = MAX(0, MIN(150, self.panStart - t.y / self.view.bounds.size.height * 150));
            [self setProp:"volume" string:[NSString stringWithFormat:@"%.0f", self.volume]];
            [self flash:[NSString stringWithFormat:L(@"الصوت %@٪"), CNNum(self.volume, 0)]];
        } else if (self.panMode == 3) {
            CGFloat b = MAX(0, MIN(1, self.panStart - t.y / self.view.bounds.size.height));
            UIScreen.mainScreen.brightness = b;
            [self flash:[NSString stringWithFormat:L(@"الإضاءة %@٪"), CNNum(b * 100, 0)]];
        }
    } else if (g.state == UIGestureRecognizerStateEnded && self.panMode == 1 && self.dur > 0) {
        [self seekAbs:self.slider.value * self.dur];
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
    NSString *n = [[NSLocale localeWithLocaleIdentifier:CNIsArabic() ? @"ar" : @"en"] localizedStringForLanguageCode:c];
    return n ?: code;
}

- (NSString *)trackLabel:(NSDictionary *)t index:(NSUInteger)i {
    NSMutableArray *a = [NSMutableArray array];
    NSString *ln = [self langName:t[@"lang"]];
    if (ln.length) [a addObject:ln];
    if ([t[@"title"] length]) [a addObject:t[@"title"]];
    if (!a.count) [a addObject:[NSString stringWithFormat:L(@"مسار %@"), CNNum(i + 1, 0)]];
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
    [a addAction:[UIAlertAction actionWithTitle:L(@"🔍 بحث وتحميل ترجمة من الإنترنت") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        if (!self.paused) [self togglePause];
        CNSubsVC *s = [[CNSubsVC alloc] initWithItem:self.item onLoaded:^(NSString *path) {
            [self command:@[@"sub-add", path, @"select"]];
            [self flash:L(@"تم تحميل الترجمة")];
        }];
        UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:s];
        [self presentViewController:n animated:YES completion:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"تأخير أو تقديم الترجمة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self delayMenu:@"sub-delay" from:b]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حجم خط الترجمة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self sizeMenu:b]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self sheet:a from:b];
}

- (void)delayMenu:(NSString *)prop from:(UIView *)v {
    double cur = [[self getProp:prop] doubleValue];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[prop isEqualToString:@"sub-delay"] ? L(@"توقيت الترجمة") : L(@"توقيت الصوت") message:[NSString stringWithFormat:L(@"الحالي: %@ ثانية"), CNNum(cur, 1)] preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *d in @[@-2, @-1, @-0.5, @-0.1, @0.1, @0.5, @1, @2]) {
        NSString *t = [NSString stringWithFormat:@"%@%@ %@", d.doubleValue > 0 ? @"+" : @"", CNNum(d.doubleValue, d.doubleValue == (int)d.doubleValue ? 0 : 1), L(@"ثانية")];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            [self command:@[@"add", prop, d.stringValue]];
            [self flash:[NSString stringWithFormat:L(@"التأخير %@ ثانية"), CNNum([[self getProp:prop] doubleValue], 1)]];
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
            [CNStore.shared setSetting:s[1] key:@"subsize"];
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
        NSString *t = [NSString stringWithFormat:@"%@%@×", fabs(s.doubleValue - self.speed) < 0.01 ? @"✓ " : @"", CNNum(s.doubleValue, s.doubleValue == 1 ? 0 : 2)];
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
    UIAlertController *a = CNAlert(L(@"العرض على التلفزيون"), ext ? L(@"الفيلم يُعرض الآن على الشاشة الخارجية، وجوالك صار جهاز التحكم.") : L(@"الأفضل: اضغط زر البث (المثلث) واختر أبل تي في، فتنتقل الصورة والصوت ويبقى الجوال جهاز تحكم.\n\nأو افتح مركز التحكم واختر «انعكاس الشاشة»."));
    if (!ext && !self.air.active) [a addAction:[UIAlertAction actionWithTitle:L(@"بث الفيلم الآن إلى جهاز البث المختار") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        CNLog(@"manual airplay, outputs: %@", [self routeDescription]);
        if (![CNAirPlay routeIsAirPlay]) { [self presentViewController:CNAlert(nil, L(@"اختر أبل تي في أولاً من زر البث (المثلث)، ثم اضغط هنا.")) animated:YES completion:nil]; return; }
        self.airGaveUp = NO;
        [self beginAirPlay];
    }]];
    [self presentViewController:a animated:YES completion:nil];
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

#pragma mark - البث إلى أبل تي في

// عند اختيار جهاز بث: نسلّم الفيلم لمشغّل أبل حتى تنتقل الصورة مع الصوت
- (void)routeChanged:(NSNotification *)n {
    if (n) CNLog(@"route change notification, reason %@", n.userInfo[AVAudioSessionRouteChangeReasonKey]);
    dispatch_async(dispatch_get_main_queue(), ^{ [self checkRoute]; });
}

- (NSString *)routeDescription {
    NSMutableArray *a = [NSMutableArray array];
    for (AVAudioSessionPortDescription *o in AVAudioSession.sharedInstance.currentRoute.outputs) [a addObject:[NSString stringWithFormat:@"%@(%@)", o.portType, o.portName]];
    return [a componentsJoinedByString:@", "];
}

- (void)checkRoute {
    if (self.closing) return;
    NSString *d = [self routeDescription];
    if (![d isEqualToString:self.lastRoute]) { self.lastRoute = d; CNLog(@"outputs: %@ | loaded %d ext %d air %d gaveUp %d", d, self.fileLoaded, self.extWindow != nil, self.air.active, self.airGaveUp); }
    if (!self.fileLoaded || self.extWindow) return;
    BOOL air = [CNAirPlay routeIsAirPlay];
    if (!air) self.airGaveUp = NO;
    if (air && !self.air.active && !self.airGaveUp) [self beginAirPlay];
    else if (!air && self.air.active) [self.air stop];
}

- (void)routePickerViewDidEndPresentingRoutes:(AVRoutePickerView *)v {
    CNLog(@"route picker closed");
    for (NSNumber *t in @[@0.5, @1.5, @3]) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self checkRoute]; });
}

- (void)beginAirPlay {
    if (!self.loadTarget) return;
    CNLog(@"begin airplay at %.1f to %@", self.pos, [CNAirPlay routeName]);
    NSString *ff = [self getProp:@"current-tracks/audio/ff-index"];
    NSString *sub = [self getProp:@"current-tracks/sub/external-filename"];
    if ([[self getProp:@"sub-visibility"] isEqualToString:@"no"]) sub = nil;
    [self setProp:"pause" string:@"yes"];
    self.video.hidden = YES;
    [self.air startWithSource:self.loadTarget at:self.pos duration:self.dur audioIndex:ff.length ? ff.intValue : -1 subtitle:sub];
}

- (void)airplayPos:(double)pos dur:(double)dur paused:(BOOL)paused {
    self.pos = pos;
    if (dur > 0) self.dur = dur;
    if (self.paused != paused) { self.paused = paused; [self updatePlay]; }
    [self tick];
}

- (void)airplayStatus:(NSString *)text busy:(BOOL)busy {
    self.extLabel.text = text;
    self.extLabel.hidden = NO;
    busy ? [self.spinner startAnimating] : [self.spinner stopAnimating];
}

- (void)backFromAir:(double)pos {
    self.video.hidden = NO;
    self.extLabel.hidden = YES;
    self.extLabel.text = L(@"يُعرض الآن على الشاشة الخارجية");
    [self.spinner stopAnimating];
    if (self.closing) return;
    self.pos = pos;
    [self command:@[@"seek", [NSString stringWithFormat:@"%.1f", pos], @"absolute"]];
    [self setProp:"pause" string:@"no"];
}

- (void)airplayEnded:(double)pos note:(NSString *)note {
    if (note) self.airGaveUp = YES;
    [self backFromAir:pos];
    if (note) [self flash:note];
}

- (void)airplayFailed:(NSString *)msg pos:(double)pos {
    self.airGaveUp = YES;
    [self backFromAir:pos];
    [self presentViewController:CNAlert(L(@"تعذّر البث إلى التلفزيون"), msg) animated:YES completion:nil];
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
- (MPRemoteCommandHandlerStatus)remotePlay { if (self.air.active) [self.air setPaused:NO]; else [self setProp:"pause" string:@"no"]; return MPRemoteCommandHandlerStatusSuccess; }
- (MPRemoteCommandHandlerStatus)remotePause { if (self.air.active) [self.air setPaused:YES]; else [self setProp:"pause" string:@"yes"]; return MPRemoteCommandHandlerStatusSuccess; }
- (MPRemoteCommandHandlerStatus)remoteFwd { [self seekBy:10]; return MPRemoteCommandHandlerStatusSuccess; }
- (MPRemoteCommandHandlerStatus)remoteBack { [self seekBy:-10]; return MPRemoteCommandHandlerStatusSuccess; }
- (MPRemoteCommandHandlerStatus)remoteSeek:(MPChangePlaybackPositionCommandEvent *)e { [self seekAbs:e.positionTime]; return MPRemoteCommandHandlerStatusSuccess; }

- (void)updateNowPlaying {
    if (self.closing) return;
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = @{
        MPMediaItemPropertyTitle: self.item.displayTitle ?: @"",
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
    if (self.air.active) { self.pos = self.air.position; }
    [self.air cancel];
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
    [self.item closeURL];
    [NSNotificationCenter.defaultCenter postNotificationName:CNLibraryChanged object:self.item];
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
