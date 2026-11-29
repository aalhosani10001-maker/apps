#import "RM.h"

// «ريموتي» — تحكم بالتلفزيون مع اختصارات سريعة للصورة والصوت

static UIButton *roundBtn(NSString *icon, NSString *title, CGFloat size) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.backgroundColor = RMCard2; b.tintColor = UIColor.whiteColor;
    b.layer.cornerRadius = size / 2;
    [b.widthAnchor constraintEqualToConstant:size].active = YES; [b.heightAnchor constraintEqualToConstant:size].active = YES;
    if (icon) [b setImage:[UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size * 0.33 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    else { [b setTitle:title forState:UIControlStateNormal]; b.titleLabel.font = RMFont(size * 0.32, UIFontWeightSemibold); [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal]; }
    b.accessibilityLabel = title;
    return b;
}
static UILabel *caption(NSString *t) {
    UILabel *l = [UILabel new]; l.text = t; l.font = RMFont(12, UIFontWeightMedium); l.textColor = RMDim; l.textAlignment = NSTextAlignmentCenter;
    return l;
}
static UIStackView *withCaption(UIView *v, NSString *t) {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[v, caption(t)]];
    s.axis = UILayoutConstraintAxisVertical; s.spacing = 6; s.alignment = UIStackViewAlignmentCenter;
    return s;
}
static UILabel *sectionTitle(NSString *t) {
    UILabel *l = [UILabel new]; l.text = t; l.font = RMFont(19, UIFontWeightBold); l.textColor = UIColor.whiteColor;
    return l;
}
static UIView *card(void) { UIView *v = [UIView new]; v.backgroundColor = RMCard; v.layer.cornerRadius = 20; return v; }

#pragma mark - لوحة اللمس

@interface RMTouchpad : UIView
@property (nonatomic) BOOL mouse;
@property (nonatomic) CGPoint acc;
@property (nonatomic, strong) UILabel *hint;
@end
@implementation RMTouchpad
- (instancetype)init {
    if ((self = [super init])) {
        self.backgroundColor = RMCard; self.layer.cornerRadius = 28;
        self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.06].CGColor; self.layer.borderWidth = 1;
        self.hint = [UILabel new]; self.hint.textColor = [UIColor colorWithWhite:1 alpha:0.25]; self.hint.font = RMFont(14, UIFontWeightMedium);
        self.hint.textAlignment = NSTextAlignmentCenter; self.hint.numberOfLines = 2;
        self.hint.translatesAutoresizingMaskIntoConstraints = NO; [self addSubview:self.hint];
        [NSLayoutConstraint activateConstraints:@[[self.hint.centerXAnchor constraintEqualToAnchor:self.centerXAnchor], [self.hint.centerYAnchor constraintEqualToAnchor:self.centerYAnchor], [self.hint.widthAnchor constraintEqualToAnchor:self.widthAnchor constant:-40]]];
        [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)]];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap)]];
        UITapGestureRecognizer *two = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(back)]; two.numberOfTouchesRequired = 2;
        [self addGestureRecognizer:two];
        [self updateHint];
    }
    return self;
}
- (void)updateHint { self.hint.text = self.mouse ? @"حرّك إصبعك لتحريك المؤشر · اضغط للاختيار" : @"اسحب للتنقل · اضغط للاختيار\nبإصبعين للرجوع"; }
- (void)setMouse:(BOOL)m { _mouse = m; [self updateHint]; }
- (void)flash {
    [UIView animateWithDuration:0.08 animations:^{ self.backgroundColor = RMCard2; } completion:^(BOOL f) { [UIView animateWithDuration:0.25 animations:^{ self.backgroundColor = RMCard; }]; }];
}
- (void)tap { RMHaptic(0); [self flash]; if (self.mouse) [RMLG.shared click]; else [RMLG.shared button:@"ENTER"]; }
- (void)back { RMHaptic(0); [RMLG.shared button:@"BACK"]; }
- (void)pan:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self]; [g setTranslation:CGPointZero inView:self];
    if (self.mouse) { [RMLG.shared move:t.x * 1.6 dy:t.y * 1.6]; return; }
    // كل ٤٥ نقطة سحب = خطوة واحدة (مثل ريموت أبل)
    if (g.state == UIGestureRecognizerStateBegan) self.acc = CGPointZero;
    CGPoint a = CGPointMake(self.acc.x + t.x, self.acc.y + t.y);
    CGFloat step = 45;
    while (fabs(a.x) >= step || fabs(a.y) >= step) {
        if (fabs(a.x) >= fabs(a.y)) { [RMLG.shared button:a.x > 0 ? @"RIGHT" : @"LEFT"]; a.x += a.x > 0 ? -step : step; }
        else { [RMLG.shared button:a.y > 0 ? @"DOWN" : @"UP"]; a.y += a.y > 0 ? -step : step; }
        RMHaptic(0);
    }
    self.acc = a;
}
@end

#pragma mark - شريط قيمة (إضاءة، سطوع…)

@interface RMValueRow : UIView
@property (nonatomic, copy) NSString *key;
@property (nonatomic) NSInteger maxValue, value;
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, strong) UILabel *title, *num;
@end
@implementation RMValueRow
- (instancetype)initWithTitle:(NSString *)t key:(NSString *)k max:(NSInteger)mx icon:(NSString *)icon {
    if ((self = [super init])) {
        _key = k; _maxValue = mx; _value = -1;
        UIImageView *ic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:icon]]; ic.tintColor = RMAccent; ic.contentMode = UIViewContentModeScaleAspectFit;
        [ic.widthAnchor constraintEqualToConstant:22].active = YES;
        _title = [UILabel new]; _title.text = t; _title.font = RMFont(15, UIFontWeightSemibold); _title.textColor = UIColor.whiteColor;
        _num = [UILabel new]; _num.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightBold]; _num.textColor = RMAccent; _num.text = @"—";
        UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[ic, _title, [UIView new], _num]]; top.spacing = 8;
        UIButton *minus = roundBtn(@"minus", @"أقل", 38), *plus = roundBtn(@"plus", @"أكثر", 38);
        [minus addTarget:self action:@selector(dec) forControlEvents:UIControlEventTouchUpInside];
        [plus addTarget:self action:@selector(inc) forControlEvents:UIControlEventTouchUpInside];
        _slider = [UISlider new]; _slider.minimumValue = 0; _slider.maximumValue = mx; _slider.minimumTrackTintColor = RMAccent;
        [_slider addTarget:self action:@selector(slid) forControlEvents:UIControlEventValueChanged];
        [_slider addTarget:self action:@selector(slideEnd) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
        UIStackView *bottom = [[UIStackView alloc] initWithArrangedSubviews:@[minus, _slider, plus]]; bottom.spacing = 12; bottom.alignment = UIStackViewAlignmentCenter;
        UIStackView *v = [[UIStackView alloc] initWithArrangedSubviews:@[top, bottom]]; v.axis = UILayoutConstraintAxisVertical; v.spacing = 10;
        v.translatesAutoresizingMaskIntoConstraints = NO; [self addSubview:v];
        [NSLayoutConstraint activateConstraints:@[[v.topAnchor constraintEqualToAnchor:self.topAnchor], [v.bottomAnchor constraintEqualToAnchor:self.bottomAnchor], [v.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [v.trailingAnchor constraintEqualToAnchor:self.trailingAnchor]]];
    }
    return self;
}
- (void)show:(id)v {
    if (![v respondsToSelector:@selector(integerValue)] || self.slider.isTracking) return;
    self.value = [v integerValue]; self.slider.value = self.value; self.num.text = RMNum(self.value);
}
- (void)send:(NSInteger)v {
    v = MAX(0, MIN(self.maxValue, v)); self.value = v;
    self.slider.value = v; self.num.text = RMNum(v);
    [RMLG.shared changePicture:@{self.key: @(v)}];
}
- (void)dec { RMHaptic(0); [self send:(self.value < 0 ? self.slider.value : self.value) - 5]; }
- (void)inc { RMHaptic(0); [self send:(self.value < 0 ? self.slider.value : self.value) + 5]; }
- (void)slid { self.num.text = RMNum((NSInteger)round(self.slider.value)); [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(slideEnd) object:nil]; [self performSelector:@selector(slideEnd) withObject:nil afterDelay:0.35]; }
- (void)slideEnd { NSInteger v = (NSInteger)round(self.slider.value); if (v != self.value) [self send:v]; }
@end

#pragma mark - شبكة اختيارات (نظام الصورة/الصوت)

@interface RMChips : UIView
@property (nonatomic, strong) NSArray<NSArray *> *items;   // [قيمة, عنوان, أيقونة]
@property (nonatomic, strong) NSMutableArray<UIButton *> *buttons;
@property (nonatomic, copy) void (^picked)(NSString *value);
@end
@implementation RMChips
- (instancetype)initWithItems:(NSArray *)items columns:(NSInteger)cols {
    if ((self = [super init])) {
        _items = items; _buttons = [NSMutableArray array];
        UIStackView *rows = [UIStackView new]; rows.axis = UILayoutConstraintAxisVertical; rows.spacing = 10;
        UIStackView *row = nil;
        for (NSUInteger i = 0; i < items.count; i++) {
            if (i % cols == 0) { row = [UIStackView new]; row.spacing = 10; row.distribution = UIStackViewDistributionFillEqually; [rows addArrangedSubview:row]; }
            NSArray *it = items[i];
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
            c.title = it[1]; c.image = [UIImage systemImageNamed:it[2]]; c.imagePlacement = NSDirectionalRectEdgeTop; c.imagePadding = 6;
            c.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold];
            c.baseBackgroundColor = RMCard2; c.baseForegroundColor = UIColor.whiteColor; c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
            c.contentInsets = NSDirectionalEdgeInsetsMake(12, 4, 12, 4);
            c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) { NSMutableDictionary *m = [a mutableCopy]; m[NSFontAttributeName] = RMFont(13, UIFontWeightSemibold); return m; };
            b.configuration = c; b.tag = i;
            [b addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
            [row addArrangedSubview:b]; [self.buttons addObject:b];
        }
        while (row.arrangedSubviews.count < (NSUInteger)cols) [row addArrangedSubview:[UIView new]];
        rows.translatesAutoresizingMaskIntoConstraints = NO; [self addSubview:rows];
        [NSLayoutConstraint activateConstraints:@[[rows.topAnchor constraintEqualToAnchor:self.topAnchor], [rows.bottomAnchor constraintEqualToAnchor:self.bottomAnchor], [rows.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [rows.trailingAnchor constraintEqualToAnchor:self.trailingAnchor]]];
    }
    return self;
}
- (void)tap:(UIButton *)b { RMHaptic(1); [self select:self.items[b.tag][0]]; if (self.picked) self.picked(self.items[b.tag][0]); }
- (void)select:(NSString *)v {
    for (UIButton *b in self.buttons) {
        BOOL on = [self.items[b.tag][0] isEqualToString:v];
        UIButtonConfiguration *c = b.configuration; c.baseBackgroundColor = on ? RMAccent : RMCard2; b.configuration = c;
    }
}
@end

static NSString *RMDevName(RMDevice *d) {
    if (d.name.length) return d.name;
    return RMKindName(d.kind);
}

#pragma mark - الشاشة الرئيسية

@interface RMMainVC : UIViewController <UITextFieldDelegate>
@property (nonatomic, strong) UISegmentedControl *seg;
@property (nonatomic, strong) UIScrollView *remotePage, *picturePage, *appsPage;
@property (nonatomic, strong) UIButton *deviceBtn, *powerBtn;
@property (nonatomic, strong) UILabel *status, *volLabel;
@property (nonatomic, strong) UIView *banner;
@property (nonatomic, strong) UILabel *bannerText;
@property (nonatomic, strong) UIButton *bannerBtn;
@property (nonatomic, strong) RMTouchpad *pad;
@property (nonatomic, strong) NSArray<RMValueRow *> *rows;
@property (nonatomic, strong) RMChips *picModes, *soundModes, *sgPicChips, *sgMenuChips;
@property (nonatomic, strong) UIStackView *picStack;
@property (nonatomic, copy) NSString *panelKind;
@property (nonatomic) BOOL codeAsked;
@property (nonatomic, strong) UIStackView *presetStack, *appsStack, *inputsStack;
@property (nonatomic, strong) UITextField *keyboardField;
@property (nonatomic) BOOL playing;
@property (nonatomic, copy) NSString *appsSig;
@property (nonatomic, strong) NSArray<UIView *> *lgPicViews, *sgPicViews;
@end

@implementation RMMainVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = RMBg;
    // الرأس: اسم التلفزيون + الحالة + زر التشغيل
    self.deviceBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *dc = [UIButtonConfiguration plainButtonConfiguration];
    dc.image = [UIImage systemImageNamed:@"chevron.down"]; dc.imagePlacement = NSDirectionalRectEdgeTrailing; dc.imagePadding = 6;
    dc.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold];
    dc.baseForegroundColor = UIColor.whiteColor; dc.contentInsets = NSDirectionalEdgeInsetsZero;
    dc.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) { NSMutableDictionary *m = [a mutableCopy]; m[NSFontAttributeName] = RMFont(24, UIFontWeightBold); return m; };
    self.deviceBtn.configuration = dc;
    self.deviceBtn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    [self.deviceBtn addTarget:self action:@selector(showDevices) forControlEvents:UIControlEventTouchUpInside];
    self.status = [UILabel new]; self.status.font = RMFont(13, UIFontWeightMedium); self.status.textColor = RMDim;
    UIStackView *names = [[UIStackView alloc] initWithArrangedSubviews:@[self.deviceBtn, self.status]]; names.axis = UILayoutConstraintAxisVertical; names.alignment = UIStackViewAlignmentLeading; names.spacing = 2;
    self.powerBtn = roundBtn(@"power", @"تشغيل أو إطفاء", 50);
    self.powerBtn.backgroundColor = [UIColor colorWithRed:0.85 green:0.22 blue:0.25 alpha:1];
    [self.powerBtn addTarget:self action:@selector(power) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *head = [[UIStackView alloc] initWithArrangedSubviews:@[names, self.powerBtn]]; head.alignment = UIStackViewAlignmentCenter;
    self.seg = [[UISegmentedControl alloc] initWithItems:@[@"الريموت", @"الصورة والصوت", @"التطبيقات"]];
    self.seg.selectedSegmentIndex = 0; self.seg.selectedSegmentTintColor = RMAccent;
    [self.seg setTitleTextAttributes:@{NSForegroundColorAttributeName: UIColor.whiteColor, NSFontAttributeName: RMFont(14, UIFontWeightSemibold)} forState:UIControlStateNormal];
    [self.seg addTarget:self action:@selector(page) forControlEvents:UIControlEventValueChanged];
    // شريط الحالة (اقتران / خطأ)
    self.banner = [UIView new]; self.banner.backgroundColor = [UIColor colorWithRed:0.18 green:0.2 blue:0.3 alpha:1]; self.banner.layer.cornerRadius = 16;
    self.bannerText = [UILabel new]; self.bannerText.numberOfLines = 0; self.bannerText.font = RMFont(14, UIFontWeightMedium); self.bannerText.textColor = UIColor.whiteColor;
    self.bannerBtn = [UIButton buttonWithType:UIButtonTypeSystem]; self.bannerBtn.titleLabel.font = RMFont(14, UIFontWeightBold); [self.bannerBtn setTitleColor:RMAccent forState:UIControlStateNormal];
    [self.bannerBtn addTarget:self action:@selector(bannerAction) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *bs = [[UIStackView alloc] initWithArrangedSubviews:@[self.bannerText, self.bannerBtn]]; bs.spacing = 10; bs.alignment = UIStackViewAlignmentCenter;
    bs.translatesAutoresizingMaskIntoConstraints = NO; [self.banner addSubview:bs];
    [NSLayoutConstraint activateConstraints:@[[bs.topAnchor constraintEqualToAnchor:self.banner.topAnchor constant:12], [bs.bottomAnchor constraintEqualToAnchor:self.banner.bottomAnchor constant:-12], [bs.leadingAnchor constraintEqualToAnchor:self.banner.leadingAnchor constant:14], [bs.trailingAnchor constraintEqualToAnchor:self.banner.trailingAnchor constant:-14]]];
    [self.bannerBtn setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[head, self.banner, self.seg]]; top.axis = UILayoutConstraintAxisVertical; top.spacing = 14;
    top.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:top];
    self.remotePage = [UIScrollView new]; self.picturePage = [UIScrollView new]; self.appsPage = [UIScrollView new];
    for (UIScrollView *s in @[self.remotePage, self.picturePage, self.appsPage]) {
        s.translatesAutoresizingMaskIntoConstraints = NO; s.alwaysBounceVertical = YES; s.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
        [self.view addSubview:s];
        [NSLayoutConstraint activateConstraints:@[[s.topAnchor constraintEqualToAnchor:top.bottomAnchor constant:12], [s.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor], [s.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor], [s.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor]]];
    }
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[top.topAnchor constraintEqualToAnchor:g.topAnchor constant:8], [top.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:18], [top.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-18]]];
    [self buildRemote]; [self buildPicture]; [self buildApps];
    self.keyboardField = [UITextField new]; self.keyboardField.delegate = self; self.keyboardField.hidden = YES;
    self.keyboardField.autocorrectionType = UITextAutocorrectionTypeNo; self.keyboardField.returnKeyType = UIReturnKeySend;
    [self.view addSubview:self.keyboardField];
    [self page];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:RMStateChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(foreground) name:UIApplicationWillEnterForegroundNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(background) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [self refresh];
    // إذا التطبيق طاح المرة اللي قبل: نعرض التفاصيل وما نتصل تلقائياً
    NSString *crash = RMTakeCrash();
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    if (!crash.length && [ud boolForKey:@"rm_running"]) crash = [@"توقف بدون تقرير\n\n" stringByAppendingString:RMLastTrail() ?: @""];
    [ud setBool:YES forKey:@"rm_running"];
    if (crash.length) {
        dispatch_async(dispatch_get_main_queue(), ^{
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"التطبيق توقف المرة اللي قبل" message:@"انسخ التفاصيل وأرسلها لي عشان أصلّح السبب. ما راح أتصل بالتلفزيون تلقائياً هالمرة." preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"نسخ التفاصيل" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { UIPasteboard.generalPasteboard.string = crash; RMHaptic(2); }]];
            [a addAction:[UIAlertAction actionWithTitle:@"اتصل بالتلفزيون" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { RMDevice *d = RMStore.shared.current; if (d) [RMLG.shared connect:d]; }]];
            [a addAction:[UIAlertAction actionWithTitle:@"إغلاق" style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:a animated:YES completion:nil];
        });
        return;
    }
    RMDevice *d = RMStore.shared.current;
    if (d) [RMLG.shared connect:d];
}
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; if (!RMStore.shared.devices.count && !self.presentedViewController) [self showDevices]; }
- (void)background { [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"rm_running"]; }
- (void)foreground {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"rm_running"]; RMDevice *d = RMStore.shared.current; if (d && RMLG.shared.state != RMConnReady) [RMLG.shared connect:d]; }
- (void)page {
    NSInteger i = self.seg.selectedSegmentIndex;
    self.remotePage.hidden = i != 0; self.picturePage.hidden = i != 1; self.appsPage.hidden = i != 2;
    if (i == 1) [RMLG.shared refreshPicture];
}
static UIStackView *pageStack(UIScrollView *s) {
    UIStackView *v = [UIStackView new]; v.axis = UILayoutConstraintAxisVertical; v.spacing = 22;
    v.translatesAutoresizingMaskIntoConstraints = NO; [s addSubview:v];
    [NSLayoutConstraint activateConstraints:@[[v.topAnchor constraintEqualToAnchor:s.contentLayoutGuide.topAnchor constant:6], [v.bottomAnchor constraintEqualToAnchor:s.contentLayoutGuide.bottomAnchor constant:-40],
        [v.leadingAnchor constraintEqualToAnchor:s.frameLayoutGuide.leadingAnchor constant:18], [v.trailingAnchor constraintEqualToAnchor:s.frameLayoutGuide.trailingAnchor constant:-18]]];
    return v;
}

#pragma mark صفحة الريموت

- (UIButton *)key:(NSString *)icon title:(NSString *)t button:(NSString *)name size:(CGFloat)s {
    UIButton *b = roundBtn(icon, t, s);
    b.accessibilityIdentifier = name;
    [b addTarget:self action:@selector(keyTap:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (void)keyTap:(UIButton *)b { RMHaptic(0); [RMLG.shared button:b.accessibilityIdentifier]; }

- (UIView *)rocker:(NSString *)title up:(NSString *)up down:(NSString *)down mid:(UIView *)mid {
    UIView *c = card(); c.layer.cornerRadius = 32;
    UIButton *u = [self key:@"plus" title:[title stringByAppendingString:@" أعلى"] button:up size:56], *d = [self key:@"minus" title:[title stringByAppendingString:@" أقل"] button:down size:56];
    u.backgroundColor = d.backgroundColor = UIColor.clearColor;
    // الضغط المطوّل يكرّر
    for (UIButton *b in @[u, d]) [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(repeatHold:)]];
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[u, mid ?: caption(title), d]]; s.axis = UILayoutConstraintAxisVertical; s.alignment = UIStackViewAlignmentCenter; s.spacing = 4;
    s.translatesAutoresizingMaskIntoConstraints = NO; [c addSubview:s];
    [NSLayoutConstraint activateConstraints:@[[s.topAnchor constraintEqualToAnchor:c.topAnchor constant:4], [s.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-4], [s.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:4], [s.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-4]]];
    return c;
}
- (void)repeatHold:(UILongPressGestureRecognizer *)g {
    UIButton *b = (UIButton *)g.view;
    if (g.state == UIGestureRecognizerStateBegan) [self repeatFire:b];
    else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(repeatFire:) object:b];
}
- (void)repeatFire:(UIButton *)b { RMHaptic(0); [RMLG.shared button:b.accessibilityIdentifier]; [self performSelector:@selector(repeatFire:) withObject:b afterDelay:0.18]; }

- (void)buildRemote {
    UIStackView *v = pageStack(self.remotePage);
    // صف علوي: المصدر، الإعدادات السريعة، لوحة المفاتيح، الأرقام
    UIButton *inp = roundBtn(@"rectangle.connected.to.line.below", @"المصدر", 54); [inp addTarget:self action:@selector(showInputs) forControlEvents:UIControlEventTouchUpInside];
    UIButton *qs = [self key:@"slider.horizontal.3" title:@"إعدادات سريعة" button:@"QMENU" size:54];
    UIButton *kb = roundBtn(@"keyboard", @"كتابة", 54); [kb addTarget:self action:@selector(keyboard) forControlEvents:UIControlEventTouchUpInside];
    UIButton *nums = roundBtn(@"number", @"الأرقام", 54); [nums addTarget:self action:@selector(numbers) forControlEvents:UIControlEventTouchUpInside];
    UIButton *mouse = roundBtn(@"cursorarrow.rays", @"الماوس", 54); [mouse addTarget:self action:@selector(toggleMouse:) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *r1 = [[UIStackView alloc] initWithArrangedSubviews:@[withCaption(inp, @"المصدر"), withCaption(qs, @"إعدادات سريعة"), withCaption(kb, @"كتابة"), withCaption(nums, @"أرقام"), withCaption(mouse, @"الماوس")]];
    r1.distribution = UIStackViewDistributionEqualSpacing;
    [v addArrangedSubview:r1];
    // لوحة اللمس
    self.pad = [RMTouchpad new];
    [self.pad.heightAnchor constraintEqualToConstant:250].active = YES;
    [v addArrangedSubview:self.pad];
    // رجوع / الرئيسية / الإعدادات
    UIStackView *r2 = [[UIStackView alloc] initWithArrangedSubviews:@[
        withCaption([self key:@"arrow.uturn.backward" title:@"رجوع" button:@"BACK" size:60], @"رجوع"),
        withCaption([self key:@"house.fill" title:@"الرئيسية" button:@"HOME" size:60], @"الرئيسية"),
        withCaption([self key:@"gearshape.fill" title:@"الإعدادات" button:@"MENU" size:60], @"الإعدادات"),
        withCaption([self key:@"xmark" title:@"خروج" button:@"EXIT" size:60], @"خروج")]];
    r2.distribution = UIStackViewDistributionEqualSpacing;
    [v addArrangedSubview:r2];
    // الصوت والقنوات والتشغيل
    self.volLabel = [UILabel new]; self.volLabel.font = [UIFont monospacedDigitSystemFontOfSize:17 weight:UIFontWeightBold]; self.volLabel.textColor = UIColor.whiteColor; self.volLabel.textAlignment = NSTextAlignmentCenter;
    UIButton *mute = [self key:@"speaker.slash.fill" title:@"كتم الصوت" button:@"MUTE" size:40]; mute.backgroundColor = UIColor.clearColor;
    UIStackView *volMid = [[UIStackView alloc] initWithArrangedSubviews:@[self.volLabel, mute]]; volMid.axis = UILayoutConstraintAxisVertical; volMid.alignment = UIStackViewAlignmentCenter;
    UIView *vol = [self rocker:@"الصوت" up:@"VOLUMEUP" down:@"VOLUMEDOWN" mid:volMid];
    UIView *ch = [self rocker:@"القناة" up:@"CHANNELUP" down:@"CHANNELDOWN" mid:nil];
    UIButton *play = roundBtn(@"playpause.fill", @"تشغيل أو إيقاف", 62); [play addTarget:self action:@selector(playPause) forControlEvents:UIControlEventTouchUpInside];
    UIButton *rew = [self key:@"backward.fill" title:@"ترجيع" button:@"REWIND" size:50], *ff = [self key:@"forward.fill" title:@"تقديم" button:@"FASTFORWARD" size:50];
    UIStackView *media = [[UIStackView alloc] initWithArrangedSubviews:@[ff, play, rew]]; media.axis = UILayoutConstraintAxisVertical; media.spacing = 12; media.alignment = UIStackViewAlignmentCenter;
    UIStackView *r3 = [[UIStackView alloc] initWithArrangedSubviews:@[vol, media, ch]]; r3.distribution = UIStackViewDistributionEqualCentering; r3.alignment = UIStackViewAlignmentCenter;
    [vol.widthAnchor constraintEqualToConstant:72].active = YES; [ch.widthAnchor constraintEqualToConstant:72].active = YES;
    [v addArrangedSubview:r3];
    // أزرار ملونة
    NSArray *cols = @[@[@"RED", UIColor.systemRedColor], @[@"GREEN", UIColor.systemGreenColor], @[@"YELLOW", UIColor.systemYellowColor], @[@"BLUE", UIColor.systemBlueColor]];
    UIStackView *r4 = [UIStackView new]; r4.distribution = UIStackViewDistributionFillEqually; r4.spacing = 12;
    for (NSArray *c in cols) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem]; b.backgroundColor = [c[1] colorWithAlphaComponent:0.85]; b.layer.cornerRadius = 8;
        [b.heightAnchor constraintEqualToConstant:16].active = YES; b.accessibilityIdentifier = c[0]; b.accessibilityLabel = c[0];
        [b addTarget:self action:@selector(keyTap:) forControlEvents:UIControlEventTouchUpInside];
        [r4 addArrangedSubview:b];
    }
    [v addArrangedSubview:r4];
}
- (void)toggleMouse:(UIButton *)b {
    RMHaptic(1); self.pad.mouse = !self.pad.mouse;
    b.backgroundColor = self.pad.mouse ? RMAccent : RMCard2;
}
- (void)playPause { RMHaptic(1); self.playing = !self.playing; [RMLG.shared button:self.playing ? @"PLAY" : @"PAUSE"]; }
- (void)keyboard {
    if ([RMLG.shared.kind isEqualToString:@"android"]) { [self presentViewController:RMAlert(@"الكتابة", @"الكتابة من الجوال ما تشتغل مع أجهزة الأندرويد حالياً. استخدم البحث الصوتي في ريموت التلفزيون أو لوحة المفاتيح على الشاشة.") animated:YES completion:nil]; return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"اكتب على التلفزيون" message:@"افتح خانة البحث في التلفزيون أولاً، بعدها اكتب هنا." preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *t) { t.placeholder = @"النص"; t.autocorrectionType = UITextAutocorrectionTypeNo; }];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"إرسال" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSString *t = a.textFields.firstObject.text; if (!t.length) return;
        [RMLG.shared typeText:t];
        [RMLG.shared request:@"com.webos.service.ime/sendEnterKey" payload:nil done:nil];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)numbers {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"رقم القناة" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *t) { t.keyboardType = UIKeyboardTypeNumberPad; t.placeholder = @"مثلاً ١٢"; }];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"انتقال" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSString *t = a.textFields.firstObject.text;
        NSMutableString *en = [NSMutableString string];
        for (NSUInteger i = 0; i < t.length; i++) { unichar c = [t characterAtIndex:i]; if (c >= 0x0660 && c <= 0x0669) c = '0' + (c - 0x0660); if (c >= '0' && c <= '9') [en appendFormat:@"%C", c]; }
        for (NSUInteger i = 0; i < en.length; i++) {
            NSString *d = [en substringWithRange:NSMakeRange(i, 1)];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(i * 0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [RMLG.shared button:d]; });
        }
        if (en.length) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((en.length * 0.25 + 0.4) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [RMLG.shared button:@"ENTER"]; });
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)showInputs {
    NSArray *ins = RMLG.shared.inputs;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"المصدر" message:ins.count ? nil : @"ما وصلت قائمة المداخل من التلفزيون بعد." preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary *i in ins) {
        NSString *t = [i[@"label"] isKindOfClass:NSString.class] ? i[@"label"] : i[@"id"];
        if ([i[@"connected"] respondsToSelector:@selector(boolValue)] && [i[@"connected"] boolValue]) t = [t stringByAppendingString:@" ●"];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { RMHaptic(1); [RMLG.shared switchInput:i[@"id"]]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"قائمة المداخل في التلفزيون" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [RMLG.shared button:@"INPUT_HUB"]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view; a.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, 200, 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark صفحة الصورة والصوت (الاختصارات)

static NSArray *picModeItems(void) {
    return @[@[@"normal", @"قياسي", @"tv"], @[@"vivid", @"حيوي", @"sun.max.fill"], @[@"cinema", @"سينما", @"film"],
             @[@"filmMaker", @"صانع الأفلام", @"film.stack"], @[@"sports", @"رياضة", @"sportscourt"], @[@"game", @"ألعاب", @"gamecontroller.fill"],
             @[@"expert1", @"خبير ساطع", @"lightbulb.fill"], @[@"expert2", @"خبير مظلم", @"moon.fill"], @[@"eco", @"توفير", @"leaf.fill"]];
}
static NSArray *soundModeItems(void) {
    return @[@[@"aiSoundPlus", @"ذكي", @"sparkles"], @[@"standard", @"قياسي", @"speaker.wave.2.fill"], @[@"movie", @"سينما", @"film"],
             @[@"clearVoice", @"وضوح الكلام", @"person.wave.2.fill"], @[@"music", @"موسيقى", @"music.note"], @[@"sports", @"رياضة", @"sportscourt"],
             @[@"game", @"ألعاب", @"gamecontroller.fill"]];
}
// أسماء الأنظمة تختلف إذا المحتوى «إتش دي آر» أو «دولبي فيجن»
static NSString *hdrVariant(NSString *mode, NSString *current) {
    BOOL dolby = [current hasPrefix:@"dolbyHdr"], hdr = !dolby && [current hasPrefix:@"hdr"];
    if (!dolby && !hdr) return mode;
    NSDictionary *m = @{@"normal": @"Standard", @"vivid": @"Vivid", @"cinema": @"Cinema", @"filmMaker": @"FilmMaker", @"game": @"Game", @"sports": @"Standard", @"expert1": @"CinemaBright", @"expert2": @"Cinema", @"eco": @"Standard"};
    NSString *suffix = m[mode] ?: @"Standard";
    if (dolby && [suffix isEqualToString:@"FilmMaker"]) suffix = @"Cinema";
    return [(dolby ? @"dolbyHdr" : @"hdr") stringByAppendingString:suffix];
}
static NSString *baseMode(NSString *cur) {
    if (!cur) return nil;
    NSDictionary *m = @{@"Standard": @"normal", @"Vivid": @"vivid", @"Cinema": @"cinema", @"FilmMaker": @"filmMaker", @"Game": @"game", @"CinemaBright": @"expert1"};
    for (NSString *p in @[@"dolbyHdr", @"hdr"]) if ([cur hasPrefix:p]) return m[[cur substringFromIndex:p.length]] ?: cur;
    return cur;
}

- (void)buildPicture {
    UIStackView *v = pageStack(self.picturePage);
    // اختصاراتي
    UIStackView *ph = [[UIStackView alloc] initWithArrangedSubviews:@[sectionTitle(@"اختصاراتي"), [UIView new]]];
    UIButton *add = [UIButton buttonWithType:UIButtonTypeSystem]; [add setTitle:@"＋ حفظ الإعدادات الحالية" forState:UIControlStateNormal]; add.titleLabel.font = RMFont(14, UIFontWeightSemibold);
    [add addTarget:self action:@selector(savePreset) forControlEvents:UIControlEventTouchUpInside];
    [ph addArrangedSubview:add];
    [v addArrangedSubview:ph];
    UIScrollView *ps = [UIScrollView new]; ps.showsHorizontalScrollIndicator = NO; [ps.heightAnchor constraintEqualToConstant:64].active = YES;
    self.presetStack = [UIStackView new]; self.presetStack.spacing = 10; self.presetStack.translatesAutoresizingMaskIntoConstraints = NO; [ps addSubview:self.presetStack];
    [NSLayoutConstraint activateConstraints:@[[self.presetStack.topAnchor constraintEqualToAnchor:ps.contentLayoutGuide.topAnchor], [self.presetStack.bottomAnchor constraintEqualToAnchor:ps.contentLayoutGuide.bottomAnchor], [self.presetStack.leadingAnchor constraintEqualToAnchor:ps.contentLayoutGuide.leadingAnchor], [self.presetStack.trailingAnchor constraintEqualToAnchor:ps.contentLayoutGuide.trailingAnchor], [self.presetStack.heightAnchor constraintEqualToAnchor:ps.frameLayoutGuide.heightAnchor]]];
    [v addArrangedSubview:ps];
    // نظام الصورة
    [v addArrangedSubview:sectionTitle(@"نظام الصورة")];
    self.picModes = [[RMChips alloc] initWithItems:picModeItems() columns:3];
    __weak typeof(self) w = self;
    self.picModes.picked = ^(NSString *val) { [RMLG.shared changePicture:@{@"pictureMode": hdrVariant(val, RMLG.shared.picture[@"pictureMode"])}]; [w toastOnTV]; };
    [v addArrangedSubview:self.picModes];
    // الإضاءة والقيم
    [v addArrangedSubview:sectionTitle(@"ضبط الصورة")];
    UIView *c = card();
    self.rows = @[[[RMValueRow alloc] initWithTitle:@"إضاءة الشاشة" key:@"backlight" max:100 icon:@"sun.max.fill"],
                  [[RMValueRow alloc] initWithTitle:@"السطوع" key:@"brightness" max:100 icon:@"circle.lefthalf.filled"],
                  [[RMValueRow alloc] initWithTitle:@"التباين" key:@"contrast" max:100 icon:@"circle.righthalf.filled"],
                  [[RMValueRow alloc] initWithTitle:@"الألوان" key:@"color" max:100 icon:@"paintpalette.fill"],
                  [[RMValueRow alloc] initWithTitle:@"الحدّة" key:@"sharpness" max:50 icon:@"triangle"]];
    UIStackView *rs = [[UIStackView alloc] initWithArrangedSubviews:self.rows]; rs.axis = UILayoutConstraintAxisVertical; rs.spacing = 22;
    rs.translatesAutoresizingMaskIntoConstraints = NO; [c addSubview:rs];
    [NSLayoutConstraint activateConstraints:@[[rs.topAnchor constraintEqualToAnchor:c.topAnchor constant:18], [rs.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-18], [rs.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:16], [rs.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-16]]];
    [v addArrangedSubview:c];
    // نظام الصوت
    [v addArrangedSubview:sectionTitle(@"نظام الصوت")];
    self.soundModes = [[RMChips alloc] initWithItems:soundModeItems() columns:4];
    self.soundModes.picked = ^(NSString *val) { [RMLG.shared changeSound:@{@"soundMode": val}]; };
    [v addArrangedSubview:self.soundModes];
    // أزرار سريعة
    [v addArrangedSubview:sectionTitle(@"سريع")];
    RMChips *quick = [[RMChips alloc] initWithItems:@[@[@"screenOff", @"إطفاء الشاشة\nوالصوت شغّال", @"display"], @[@"screenOn", @"تشغيل الشاشة", @"display.and.arrow.down"],
                                                       @[@"eyeOn", @"راحة العين", @"eye.fill"], @[@"eyeOff", @"إلغاء راحة العين", @"eye.slash"]] columns:2];
    quick.picked = ^(NSString *val) {
        RMLG *lg = RMLG.shared;
        if ([val isEqualToString:@"screenOff"]) [lg request:@"com.webos.service.tvpower/power/turnOffScreen" payload:@{@"standbyMode": @"active"} done:^(NSDictionary *r, NSString *e) { if (e) [lg luna:@"com.webos.service.tvpower/power/turnOffScreen" params:@{}]; }];
        else if ([val isEqualToString:@"screenOn"]) [lg request:@"com.webos.service.tvpower/power/turnOnScreen" payload:@{@"standbyMode": @"active"} done:^(NSDictionary *r, NSString *e) { if (e) [lg luna:@"com.webos.service.tvpower/power/turnOnScreen" params:@{}]; }];
        else [lg changePicture:@{@"eyeComfortMode": [val isEqualToString:@"eyeOn"] ? @"on" : @"off"}];
        [w.picModes select:@""];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [w refresh]; });
    };
    [v addArrangedSubview:quick];
    UILabel *note = [UILabel new]; note.numberOfLines = 0; note.font = RMFont(12, UIFontWeightRegular); note.textColor = RMDim;
    note.text = @"بعض الأنظمة ما تظهر إلا حسب نوع المحتوى (مثل محتوى «إتش دي آر»)، والتلفزيون يتجاهل النظام إذا مو متوفر فيه. وممكن تطلع نافذة صغيرة لحظة على الشاشة أثناء تغيير الإعدادات، هذا طبيعي.";
    [v addArrangedSubview:note];
    self.lgPicViews = [v.arrangedSubviews copy];
    self.picStack = v;
}
// أزرار الصورة للأجهزة اللي ما تسمح بتغيير الإعدادات مباشرة (سامسونج، أندرويد، روكو)
- (void)buildKeyPanel:(NSString *)kind {
    for (UIView *x in self.sgPicViews) [x removeFromSuperview];
    self.sgPicViews = @[]; self.panelKind = kind;
    NSArray *pic = nil, *menus = nil; NSString *note = nil;
    if ([kind isEqualToString:@"samsung"]) {
        pic = @[@[@"KEY_PMODE", @"تبديل نظام الصورة\nكل ضغطة نظام", @"film"], @[@"KEY_ESAVING", @"توفير الطاقة\nيخفّف الإضاءة", @"leaf.fill"],
                @[@"KEY_PICTURE_SIZE", @"حجم الصورة", @"aspectratio"], @[@"KEY_TOOLS", @"الإعدادات السريعة", @"slider.horizontal.3"]];
        menus = @[@[@"KEY_MENU", @"إعدادات التلفزيون", @"gearshape.fill"], @[@"KEY_INFO", @"معلومات", @"info.circle"],
                  @[@"KEY_GUIDE", @"دليل القنوات", @"list.bullet.rectangle"], @[@"KEY_SOURCE", @"المصادر", @"rectangle.on.rectangle"]];
        note = @"سامسونج ما تسمح لأي تطبيق يغيّر الإضاءة أو نظام الصورة مباشرة عبر شبكة البيت، فهذي الأزرار تفتح نفس القوائم أو تبدّل النظام بضغطة. زر «تبديل نظام الصورة» ما يشتغل في بعض الموديلات الجديدة، وقتها استخدم «الإعدادات السريعة».";
    } else if ([kind isEqualToString:@"android"]) {
        pic = @[@[@"SETTINGS", @"الإعدادات السريعة\nفيها الصورة والإضاءة", @"slider.horizontal.3"], @[@"QMENU", @"قائمة الخيارات", @"ellipsis.circle"]];
        menus = @[@[@"INFO", @"معلومات", @"info.circle"], @[@"GUIDE", @"دليل القنوات", @"list.bullet.rectangle"],
                  @[@"INPUT_HUB", @"المصادر", @"rectangle.on.rectangle"], @[@"CAPTIONS", @"الترجمة", @"captions.bubble"]];
        note = @"أجهزة أندرويد وقوقل تي في (شاومي، تي سي إل، هايسنس، فيليبس وغيرها) ما تسمح لأي تطبيق يغيّر الإضاءة أو نظام الصورة مباشرة. زر «الإعدادات السريعة» يفتح لك لوحة الإعدادات وفيها الصورة.";
    } else if ([kind isEqualToString:@"roku"]) {
        pic = @[@[@"INFO", @"خيارات الصورة\nزر النجمة", @"asterisk"], @[@"HOME", @"الرئيسية", @"house.fill"]];
        menus = @[@[@"SEARCH", @"بحث", @"magnifyingglass"], @[@"REPLAY", @"إعادة آخر ثوانٍ", @"gobackward"]];
        note = @"في تلفزيونات روكو اضغط «خيارات الصورة» وأنت تشاهد، تطلع لك قائمة فيها نظام الصورة والإضاءة. روكو ما تسمح بتغييرها مباشرة من التطبيق.";
    }
    if (!pic) return;
    __weak typeof(self) w = self;
    NSMutableArray *sg = [NSMutableArray array];
    [sg addObject:sectionTitle(@"الصورة")];
    RMChips *sp = [[RMChips alloc] initWithItems:pic columns:2];
    void (^pick)(NSString *) = ^(NSString *val) { RMHaptic(1); [RMLG.shared button:val]; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [w.sgPicChips select:@""]; [w.sgMenuChips select:@""]; }); };
    sp.picked = pick; self.sgPicChips = sp;
    [sg addObject:sp];
    [sg addObject:sectionTitle(@"القوائم")];
    RMChips *sm = [[RMChips alloc] initWithItems:menus columns:2];
    sm.picked = pick; self.sgMenuChips = sm;
    [sg addObject:sm];
    UILabel *sn = [UILabel new]; sn.numberOfLines = 0; sn.font = RMFont(12, UIFontWeightRegular); sn.textColor = RMDim; sn.text = note;
    [sg addObject:sn];
    for (UIView *x in sg) [self.picStack addArrangedSubview:x];
    self.sgPicViews = sg;
}
- (void)toastOnTV {}
- (void)renderPresets {
    for (UIView *x in self.presetStack.arrangedSubviews) [x removeFromSuperview];
    NSArray *ps = RMStore.shared.current ? [RMStore.shared presetsFor:RMStore.shared.current] : @[];
    if (!ps.count) {
        UILabel *l = caption(@"رتّب الصورة والصوت على ذوقك، واضغط «حفظ الإعدادات الحالية» ليصير لك زر بضغطة وحدة.");
        l.numberOfLines = 2; l.textAlignment = NSTextAlignmentNatural; [self.presetStack addArrangedSubview:l];
        [l.widthAnchor constraintEqualToConstant:self.view.bounds.size.width - 40].active = YES;
        return;
    }
    for (NSUInteger i = 0; i < ps.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
        c.title = ps[i][@"name"]; c.image = [UIImage systemImageNamed:@"bolt.fill"]; c.imagePadding = 6;
        c.baseBackgroundColor = [RMAccent colorWithAlphaComponent:0.25]; c.baseForegroundColor = UIColor.whiteColor; c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        c.contentInsets = NSDirectionalEdgeInsetsMake(10, 18, 10, 18);
        b.configuration = c; b.tag = i;
        [b addTarget:self action:@selector(applyPreset:) forControlEvents:UIControlEventTouchUpInside];
        [b addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(presetHold:)]];
        [self.presetStack addArrangedSubview:b];
    }
}
- (void)savePreset {
    RMLG *lg = RMLG.shared;
    if (lg.state != RMConnReady || !lg.picture.count) { [self presentViewController:RMAlert(nil, @"اتصل بالتلفزيون أولاً عشان أقرأ إعداداته الحالية.") animated:YES completion:nil]; return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"اسم الاختصار" message:@"بيحفظ نظام الصورة والإضاءة والسطوع والتباين والألوان ونظام الصوت الحالية." preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *t) { t.placeholder = @"مثلاً: سهرة أفلام"; }];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"حفظ" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSString *n = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        NSMutableDictionary *p = [NSMutableDictionary dictionaryWithObject:n.length ? n : @"اختصاري" forKey:@"name"];
        NSMutableDictionary *pic = [NSMutableDictionary dictionary];
        for (NSString *k in @[@"pictureMode", @"backlight", @"brightness", @"contrast", @"color", @"sharpness"]) if (lg.picture[k]) pic[k] = lg.picture[k];
        p[@"picture"] = pic; if (lg.soundMode) p[@"sound"] = lg.soundMode;
        NSMutableArray *all = [[RMStore.shared presetsFor:RMStore.shared.current] mutableCopy]; [all addObject:p];
        [RMStore.shared setPresets:all for:RMStore.shared.current];
        RMHaptic(2); [self renderPresets];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)applyPreset:(UIButton *)b {
    NSDictionary *p = [RMStore.shared presetsFor:RMStore.shared.current][b.tag];
    RMLG *lg = RMLG.shared; RMHaptic(2);
    NSMutableDictionary *pic = [p[@"picture"] mutableCopy];
    NSString *mode = pic[@"pictureMode"]; [pic removeObjectForKey:@"pictureMode"];
    // النظام أولاً، وبعده القيم (لأن تغيير النظام يرجّع قيمه الخاصة)
    if (mode) [lg changePicture:@{@"pictureMode": hdrVariant(baseMode(mode), lg.picture[@"pictureMode"])}];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((mode ? 1.6 : 0) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (pic.count) [lg changePicture:pic]; });
    if (p[@"sound"]) [lg changeSound:@{@"soundMode": p[@"sound"]}];
}
- (void)presetHold:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSInteger i = g.view.tag; RMHaptic(1);
    NSMutableArray *all = [[RMStore.shared presetsFor:RMStore.shared.current] mutableCopy];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:all[i][@"name"] message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"تحديثه بالإعدادات الحالية" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        RMLG *lg = RMLG.shared; NSMutableDictionary *p = [all[i] mutableCopy]; NSMutableDictionary *pic = [NSMutableDictionary dictionary];
        for (NSString *k in @[@"pictureMode", @"backlight", @"brightness", @"contrast", @"color", @"sharpness"]) if (lg.picture[k]) pic[k] = lg.picture[k];
        p[@"picture"] = pic; if (lg.soundMode) p[@"sound"] = lg.soundMode;
        all[i] = p; [RMStore.shared setPresets:all for:RMStore.shared.current]; RMHaptic(2);
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"حذف" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) {
        [all removeObjectAtIndex:i]; [RMStore.shared setPresets:all for:RMStore.shared.current]; [self renderPresets];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = g.view; a.popoverPresentationController.sourceRect = g.view.bounds;
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark صفحة التطبيقات

- (void)buildApps {
    UIStackView *v = pageStack(self.appsPage);
    [v addArrangedSubview:sectionTitle(@"المداخل")];
    self.inputsStack = [UIStackView new]; self.inputsStack.axis = UILayoutConstraintAxisVertical; self.inputsStack.spacing = 10;
    [v addArrangedSubview:self.inputsStack];
    [v addArrangedSubview:sectionTitle(@"التطبيقات")];
    self.appsStack = [UIStackView new]; self.appsStack.axis = UILayoutConstraintAxisVertical; self.appsStack.spacing = 14;
    [v addArrangedSubview:self.appsStack];
}
- (void)renderApps {
    RMLG *lg = RMLG.shared;
    NSString *sig = [NSString stringWithFormat:@"%lu-%lu-%@", (unsigned long)lg.apps.count, (unsigned long)lg.inputs.count, lg.foregroundApp];
    if ([sig isEqualToString:self.appsSig]) return;
    self.appsSig = sig;
    for (UIView *x in self.inputsStack.arrangedSubviews) [x removeFromSuperview];
    for (UIView *x in self.appsStack.arrangedSubviews) [x removeFromSuperview];
    UIStackView *row = nil; NSInteger n = 0;
    for (NSDictionary *i in lg.inputs) {
        if (n % 3 == 0) { row = [UIStackView new]; row.spacing = 10; row.distribution = UIStackViewDistributionFillEqually; [self.inputsStack addArrangedSubview:row]; }
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
        c.title = [i[@"label"] isKindOfClass:NSString.class] ? i[@"label"] : i[@"id"];
        c.subtitle = [i[@"connected"] respondsToSelector:@selector(boolValue)] && [i[@"connected"] boolValue] ? @"متصل" : nil;
        BOOL on = [i[@"appId"] isKindOfClass:NSString.class] && [lg.foregroundApp isEqualToString:i[@"appId"]];
        c.baseBackgroundColor = on ? RMAccent : RMCard2; c.baseForegroundColor = UIColor.whiteColor; c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
        b.configuration = c; b.accessibilityIdentifier = i[@"id"];
        [b addTarget:self action:@selector(inputTap:) forControlEvents:UIControlEventTouchUpInside];
        [row addArrangedSubview:b]; n++;
    }
    while (row && row.arrangedSubviews.count < 3) [row addArrangedSubview:[UIView new]];
    if (!lg.inputs.count) [self.inputsStack addArrangedSubview:caption(lg.state == RMConnReady ? @"ما فيه مداخل" : @"اتصل بالتلفزيون أولاً")];
    row = nil; n = 0;
    for (NSDictionary *a in lg.apps) {
        if (n % 4 == 0) { row = [UIStackView new]; row.spacing = 12; row.distribution = UIStackViewDistributionFillEqually; row.alignment = UIStackViewAlignmentTop; [self.appsStack addArrangedSubview:row]; }
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.accessibilityIdentifier = a[@"id"]; b.accessibilityLabel = a[@"title"];
        [b addTarget:self action:@selector(appTap:) forControlEvents:UIControlEventTouchUpInside];
        UIImageView *iv = [UIImageView new]; iv.contentMode = UIViewContentModeScaleAspectFit; iv.layer.cornerRadius = 14; iv.clipsToBounds = YES;
        iv.backgroundColor = [a[@"bgColor"] isKindOfClass:NSString.class] ? [self color:a[@"bgColor"]] : RMCard2; iv.userInteractionEnabled = NO;
        if ([lg.foregroundApp isEqualToString:a[@"id"]]) { iv.layer.borderColor = RMAccent.CGColor; iv.layer.borderWidth = 2.5; }
        [iv.heightAnchor constraintEqualToAnchor:iv.widthAnchor].active = YES;
        UILabel *t = [UILabel new]; t.text = a[@"title"]; t.font = RMFont(11, UIFontWeightMedium); t.textColor = UIColor.whiteColor; t.textAlignment = NSTextAlignmentCenter; t.numberOfLines = 2;
        UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[iv, t]]; s.axis = UILayoutConstraintAxisVertical; s.spacing = 6; s.userInteractionEnabled = NO;
        s.translatesAutoresizingMaskIntoConstraints = NO; [b addSubview:s];
        [NSLayoutConstraint activateConstraints:@[[s.topAnchor constraintEqualToAnchor:b.topAnchor], [s.bottomAnchor constraintEqualToAnchor:b.bottomAnchor], [s.leadingAnchor constraintEqualToAnchor:b.leadingAnchor], [s.trailingAnchor constraintEqualToAnchor:b.trailingAnchor]]];
        NSString *icon = a[@"largeIcon"] ?: a[@"icon"];
        if ([icon isKindOfClass:NSString.class] && [icon hasPrefix:@"http"]) {
            [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:icon] completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
                UIImage *im = d ? [UIImage imageWithData:d] : nil; if (im) dispatch_async(dispatch_get_main_queue(), ^{ iv.image = im; });
            }] resume];
        }
        [row addArrangedSubview:b]; n++;
    }
    while (row && row.arrangedSubviews.count < 4) [row addArrangedSubview:[UIView new]];
}
- (UIColor *)color:(NSString *)hex {
    unsigned v = 0; [[NSScanner scannerWithString:[hex stringByReplacingOccurrencesOfString:@"#" withString:@""]] scanHexInt:&v];
    return [UIColor colorWithRed:((v >> 16) & 255) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1];
}
- (void)inputTap:(UIButton *)b { RMHaptic(1); [RMLG.shared switchInput:b.accessibilityIdentifier]; }
- (void)appTap:(UIButton *)b { RMHaptic(1); [RMLG.shared launch:b.accessibilityIdentifier]; }

#pragma mark الحالة والتشغيل

- (void)refresh {
    RMTrace([NSString stringWithFormat:@"ui refresh state=%ld", (long)RMLG.shared.state]);
    RMLG *lg = RMLG.shared; RMDevice *d = RMStore.shared.current;
    UIButtonConfiguration *dc = self.deviceBtn.configuration;
    dc.title = d ? RMDevName(d) : @"أضف تلفزيون";
    self.deviceBtn.configuration = dc;
    NSString *st = @"غير متصل"; UIColor *col = RMDim;
    switch (lg.state) {
        case RMConnConnecting: st = @"جاري الاتصال…"; break;
        case RMConnPairing: st = @"بانتظار الموافقة على التلفزيون"; col = UIColor.systemOrangeColor; break;
        case RMConnReady: st = [NSString stringWithFormat:@"● متصل%@", d.model.length ? [@" · " stringByAppendingString:d.model] : @""]; col = UIColor.systemGreenColor; break;
        case RMConnFailed: st = @"غير متصل"; col = UIColor.systemRedColor; break;
        default: break;
    }
    self.status.text = st; self.status.textColor = col;
    NSString *kind = d ? lg.kind : @"lg";
    if (!d) kind = @"lg";
    BOOL sg = [kind isEqualToString:@"samsung"], sony = [kind isEqualToString:@"sony"], isLG = [kind isEqualToString:@"lg"];
    if (![kind isEqualToString:self.panelKind ?: @""]) [self buildKeyPanel:kind];
    // إل جي: كل شيء. سوني: الاختصارات ونظام الصورة والقيم. الباقي: أزرار القوائم
    [self.lgPicViews enumerateObjectsUsingBlock:^(UIView *x, NSUInteger i, BOOL *stop) { x.hidden = !(isLG || (sony && i < 6)); }];
    for (RMValueRow *r in self.rows) r.hidden = sony && [r.key isEqualToString:@"brightness"];
    if (lg.needCode && !self.codeAsked && !self.presentedViewController) { self.codeAsked = YES; dispatch_async(dispatch_get_main_queue(), ^{ [self askCode]; }); }
    if (!lg.needCode) self.codeAsked = NO;
    // الشريط
    if (!d) { self.banner.hidden = NO; self.bannerText.text = @"ما فيه تلفزيون مضاف بعد. خلّ الجوال والتلفزيون على نفس الواي فاي."; [self.bannerBtn setTitle:@"بحث" forState:UIControlStateNormal]; self.bannerBtn.tag = 1; }
    else if (lg.needCode) { self.banner.hidden = NO; self.bannerText.text = [lg.needCode isEqualToString:@"sony"] ? (lg.error.length ? [lg.error stringByAppendingString:@" اكتب الرمز المشترك اللي حطيته في إعدادات التلفزيون."] : @"اكتب الرمز المشترك اللي حطيته في إعدادات تلفزيون سوني.") : (lg.error.length ? lg.error : @"ظهر رمز على شاشة التلفزيون: اكتبه هنا."); [self.bannerBtn setTitle:@"إدخال الرمز" forState:UIControlStateNormal]; self.bannerBtn.tag = 3; }
    else if (lg.state == RMConnPairing) { self.banner.hidden = NO; self.bannerText.text = sg ? @"طلع طلب على شاشة التلفزيون: اختر «سماح» بالريموت الأصلي. هذا مرة وحدة بس." : @"طلع طلب على شاشة التلفزيون: اختر «قبول» بالريموت الأصلي. هذا مرة وحدة بس."; [self.bannerBtn setTitle:@"" forState:UIControlStateNormal]; self.bannerBtn.tag = 0; }
    else if (lg.state == RMConnFailed) { self.banner.hidden = NO; self.bannerText.text = lg.error ?: @"تعذّر الاتصال."; [self.bannerBtn setTitle:@"إعادة" forState:UIControlStateNormal]; self.bannerBtn.tag = 2; }
    else self.banner.hidden = YES;
    self.volLabel.text = lg.volume >= 0 ? (lg.muted ? @"🔇" : RMNum(lg.volume)) : @"—";
    for (RMValueRow *r in self.rows) [r show:lg.picture[r.key]];
    [self.picModes select:baseMode(lg.picture[@"pictureMode"])];
    [self.soundModes select:lg.soundMode];
    [self renderPresets];
    [self renderApps];
}
- (void)askCode {
    RMLG *lg = RMLG.shared; if (!lg.needCode) return;
    BOOL sony = [lg.needCode isEqualToString:@"sony"];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:sony ? @"الرمز المشترك لسوني" : @"رمز الربط"
        message:sony ? @"مرة وحدة بس: في التلفزيون روح إلى الإعدادات ← الشبكة والإنترنت ← الشبكة المنزلية ← التحكم عبر الشبكة، وفعّل «التحكم عن بعد». بعدها «المصادقة» واختر «عادي ومفتاح مشترك مسبقاً»، ثم «المفتاح المشترك مسبقاً» واكتب رقم مثل ١٢٣٤. اكتب نفس الرقم هنا."
                     : @"اكتب الرمز الظاهر على شاشة التلفزيون (٦ خانات، أرقام وحروف)."
        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *t) {
        t.autocorrectionType = UITextAutocorrectionTypeNo; t.textAlignment = NSTextAlignmentCenter; t.font = RMFont(20, UIFontWeightBold);
        if (sony) { t.keyboardType = UIKeyboardTypeASCIICapableNumberPad; t.placeholder = @"١٢٣٤"; }
        else { t.keyboardType = UIKeyboardTypeASCIICapable; t.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters; }
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"تم" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSString *raw = a.textFields.firstObject.text ?: @""; NSMutableString *c = [NSMutableString string];
        for (NSUInteger i = 0; i < raw.length; i++) { unichar ch = [raw characterAtIndex:i]; if (ch >= 0x0660 && ch <= 0x0669) ch = '0' + (ch - 0x0660); if (ch != ' ') [c appendFormat:@"%C", ch]; }
        if (c.length) { RMHaptic(1); [RMLG.shared submitCode:c]; }
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)bannerAction {
    if (self.bannerBtn.tag == 3) { [self askCode]; return; }
    if (self.bannerBtn.tag == 1) [self showDevices];
    else if (self.bannerBtn.tag == 2) { RMDevice *d = RMStore.shared.current; if (d) { [RMLG.shared wake:d]; [RMLG.shared connect:d]; } }
}
- (void)power {
    RMHaptic(1);
    RMLG *lg = RMLG.shared; RMDevice *d = RMStore.shared.current;
    if (!d) { [self showDevices]; return; }
    if (lg.state == RMConnReady) { [lg powerOff]; return; }
    // التلفزيون مطفي: نرسل رسالة إيقاظ ونحاول نتصل
    [lg wake:d];
    if (!d.mac.length) { [self presentViewController:RMAlert(@"تشغيل التلفزيون", @"لازم يكون التطبيق اتصل بالتلفزيون مرة وهو شغّال حتى يعرف عنوانه ويقدر يشغّله بعدين.") animated:YES completion:nil]; return; }
    self.status.text = @"جاري التشغيل…";
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [lg connect:d]; });
}

#pragma mark الأجهزة

- (void)showDevices;
{
    UIViewController *vc = [NSClassFromString(@"RMDevicesVC") new];
    UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:vc];
    n.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.largeDetent];
    [self presentViewController:n animated:YES completion:nil];
}
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
@end

#pragma mark - شاشة الأجهزة والبحث

@interface RMDevicesVC : UITableViewController
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *found;
@property (nonatomic) BOOL scanning;
@end
@implementation RMDevicesVC
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"أجهزتي";
    self.found = [NSMutableArray array];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"c"];
    [self scan];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)scan {
    if (self.scanning) return;
    self.scanning = YES; [self.found removeAllObjects]; [self.tableView reloadData];
    RMScan(^(NSString *ip, NSString *kind) {
        for (RMDevice *d in RMStore.shared.devices) if ([d.ip isEqualToString:ip]) return;
        [self.found addObject:@{@"ip": ip, @"kind": kind}]; [self.tableView reloadData];
    }, ^{ self.scanning = NO; [self.tableView reloadData]; });
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 3; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return @[@"المحفوظة", @"في شبكتك", @"إضافة"][s]; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == 1) return self.scanning ? @"جاري البحث عن التلفزيونات والأجهزة في نفس الواي فاي…" : (self.found.count ? @"اضغط على التلفزيون لإضافته، وبيطلع طلب على شاشته توافق عليه." : @"ما لقيت تلفزيونات جديدة. تأكد إن التلفزيون شغّال وعلى نفس الواي فاي، وإن التطبيق مسموح له يوصل للشبكة المحلية من إعدادات الآيفون.");
    if (s == 0 && RMStore.shared.devices.count) return @"اضغط مطوّلاً على جهاز لتغيير اسمه أو حذفه.";
    if (s == 2) return @"يدعم: إل جي، سامسونج، سوني، وكل أجهزة أندرويد وقوقل تي في (شاومي، تي سي إل، هايسنس، فيليبس، شارب، توشيبا وغيرها)، وأجهزة روكو. أبل تي في في الإصدار الجاي.";
    return nil;
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s == 0 ? RMStore.shared.devices.count : s == 1 ? self.found.count : 2; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"c" forIndexPath:ip];
    UIListContentConfiguration *cfg = [UIListContentConfiguration subtitleCellConfiguration];
    cfg.imageProperties.tintColor = RMAccent;
    c.accessoryType = UITableViewCellAccessoryNone;
    if (ip.section == 0) {
        RMDevice *d = RMStore.shared.devices[ip.row];
        cfg.text = RMDevName(d); cfg.secondaryText = [NSString stringWithFormat:@"%@%@", d.model.length ? [d.model stringByAppendingString:@" · "] : @"", d.ip];
        cfg.image = [UIImage systemImageNamed:@"tv"];
        if ([d.uid isEqualToString:RMStore.shared.current.uid]) c.accessoryType = UITableViewCellAccessoryCheckmark;
        if (!c.gestureRecognizers.count) [c addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hold:)]];
    } else if (ip.section == 1) {
        NSDictionary *f = self.found[ip.row];
        cfg.text = RMKindName(f[@"kind"]); cfg.secondaryText = f[@"ip"]; cfg.image = [UIImage systemImageNamed:@"plus.circle.fill"];
    } else {
        cfg.text = ip.row == 0 ? (self.scanning ? @"جاري البحث…" : @"بحث من جديد") : @"إضافة بعنوان الشبكة يدوياً";
        cfg.image = [UIImage systemImageNamed:ip.row == 0 ? @"magnifyingglass" : @"keyboard"];
    }
    c.contentConfiguration = cfg;
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 0) { RMDevice *d = RMStore.shared.devices[ip.row]; RMStore.shared.current = d; [RMLG.shared connect:d]; [self close]; return; }
    if (ip.section == 1) { [self add:self.found[ip.row][@"ip"] kind:self.found[ip.row][@"kind"]]; return; }
    if (ip.row == 0) { [self scan]; return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"عنوان التلفزيون" message:@"تلقاه في التلفزيون: الإعدادات ← عام ← الشبكة ← واي فاي ← إعدادات متقدمة." preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"مثلاً 192.168.1.20"; tf.keyboardType = UIKeyboardTypeDecimalPad; }];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"إضافة" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSMutableString *ipS = [NSMutableString string]; NSString *raw = a.textFields.firstObject.text;
        for (NSUInteger i = 0; i < raw.length; i++) { unichar ch = [raw characterAtIndex:i]; if (ch >= 0x0660 && ch <= 0x0669) ch = '0' + (ch - 0x0660); if ((ch >= '0' && ch <= '9') || ch == '.') [ipS appendFormat:@"%C", ch]; else if (ch == 0x066B || ch == ',') [ipS appendString:@"."]; }
        if ([ipS componentsSeparatedByString:@"."].count == 4) [self add:ipS kind:nil];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)add:(NSString *)ip kind:(NSString *)kind {
    RMTrace([@"add " stringByAppendingString:ip]);
    RMDevice *d = [RMDevice new]; d.uid = NSUUID.UUID.UUIDString; d.ip = ip; d.kind = kind ?: @"lg"; d.name = RMKindName(d.kind);
    [RMStore.shared saveDevice:d];
    for (RMDevice *x in RMStore.shared.devices) if ([x.ip isEqualToString:ip]) d = x;
    RMStore.shared.current = d;
    RMTrace(@"saved");
    [RMLG.shared connect:d];
    RMTrace(@"connect called");
    RMHaptic(2);
    [self close];
}
- (void)hold:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *ip = [self.tableView indexPathForCell:(UITableViewCell *)g.view]; if (!ip) return;
    RMDevice *d = RMStore.shared.devices[ip.row];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:d.name message:d.ip preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"تغيير الاسم" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        UIAlertController *r = [UIAlertController alertControllerWithTitle:@"اسم التلفزيون" message:nil preferredStyle:UIAlertControllerStyleAlert];
        [r addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = d.name; }];
        [r addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
        [r addAction:[UIAlertAction actionWithTitle:@"حفظ" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { d.name = r.textFields.firstObject.text; [RMStore.shared saveDevice:d]; [self.tableView reloadData]; [NSNotificationCenter.defaultCenter postNotificationName:RMStateChanged object:nil]; }]];
        [self presentViewController:r animated:YES completion:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"حذف" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) {
        BOOL cur = [d.uid isEqualToString:RMStore.shared.current.uid];
        [RMStore.shared removeDevice:d];
        if (cur) { [RMLG.shared disconnect]; RMDevice *n = RMStore.shared.devices.firstObject; if (n) { RMStore.shared.current = n; [RMLG.shared connect:n]; } }
        [self.tableView reloadData]; [NSNotificationCenter.defaultCenter postNotificationName:RMStateChanged object:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = g.view; a.popoverPresentationController.sourceRect = g.view.bounds;
    [self presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - التطبيق

@interface RMRTL : UIViewController
@property (nonatomic, strong) UIViewController *child;
@end
@implementation RMRTL
- (void)viewDidLoad {
    [super viewDidLoad];
    [self addChildViewController:self.child];
    self.child.view.frame = self.view.bounds; self.child.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.child.view]; [self.child didMoveToParentViewController:self];
    [self setOverrideTraitCollection:[UITraitCollection traitCollectionWithLayoutDirection:UITraitEnvironmentLayoutDirectionRightToLeft] forChildViewController:self.child];
}
- (UIViewController *)childViewControllerForStatusBarStyle { return self.child; }
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)o {
    RMInstallCrashReporter();
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.tintColor = RMAccent; self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    RMRTL *root = [RMRTL new]; root.child = [RMMainVC new];
    self.window.rootViewController = root;
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char *argv[]) { @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class)); } }
