#import "CN.h"

@interface CNDetailVC ()
@property (nonatomic, strong) CNItem *item;
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) UIImageView *backdrop, *poster;
@end

@implementation CNDetailVC

- (instancetype)initWithItem:(CNItem *)item { if ((self = [super init])) { self.item = item; } return self; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = CNBg;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.scroll = [UIScrollView new];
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
}

- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self build]; }

- (void)changed:(NSNotification *)n { if (!n.object || n.object == self.item || ([n.object isKindOfClass:CNItem.class] && [((CNItem *)n.object).key isEqualToString:self.item.key])) [self build]; }

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIView *shade = [self.scroll viewWithTag:77];
    shade.layer.sublayers.firstObject.frame = shade.bounds;
}

- (UILabel *)label:(NSString *)t size:(CGFloat)s weight:(UIFontWeight)w alpha:(CGFloat)a {
    UILabel *l = [UILabel new];
    l.text = t; l.numberOfLines = 0;
    l.font = [UIFont systemFontOfSize:s weight:w];
    l.textColor = [UIColor colorWithWhite:1 alpha:a];
    return l;
}

- (UIButton *)button:(NSString *)t icon:(NSString *)icon primary:(BOOL)p action:(SEL)sel {
    UIButtonConfiguration *c = p ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration grayButtonConfiguration];
    c.title = t; c.image = [UIImage systemImageNamed:icon]; c.imagePadding = 8;
    c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    c.contentInsets = NSDirectionalEdgeInsetsMake(12, 16, 12, 16);
    if (p) c.baseBackgroundColor = CNAccent;
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:nil];
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)build {
    for (UIView *v in self.scroll.subviews) [v removeFromSuperview];
    NSDictionary *m = self.item.meta;
    self.title = nil;

    self.backdrop = [UIImageView new];
    self.backdrop.contentMode = UIViewContentModeScaleAspectFill;
    self.backdrop.clipsToBounds = YES;
    self.backdrop.backgroundColor = CNCard;
    self.backdrop.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:self.backdrop];
    CAGradientLayer *g = [CAGradientLayer layer];
    g.colors = @[(id)[UIColor colorWithWhite:0 alpha:0].CGColor, (id)CNBg.CGColor];
    g.locations = @[@0.45, @1];
    UIView *shade = [UIView new]; shade.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:shade];

    self.stack = [UIStackView new];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 12;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scroll addSubview:self.stack];
    UILayoutGuide *cg = self.scroll.contentLayoutGuide, *fg = self.scroll.frameLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.backdrop.topAnchor constraintEqualToAnchor:cg.topAnchor],
        [self.backdrop.leadingAnchor constraintEqualToAnchor:fg.leadingAnchor],
        [self.backdrop.trailingAnchor constraintEqualToAnchor:fg.trailingAnchor],
        [self.backdrop.heightAnchor constraintEqualToAnchor:fg.widthAnchor multiplier:0.5625],
        [self.backdrop.heightAnchor constraintLessThanOrEqualToConstant:440],
        [shade.topAnchor constraintEqualToAnchor:self.backdrop.topAnchor],
        [shade.bottomAnchor constraintEqualToAnchor:self.backdrop.bottomAnchor],
        [shade.leadingAnchor constraintEqualToAnchor:self.backdrop.leadingAnchor],
        [shade.trailingAnchor constraintEqualToAnchor:self.backdrop.trailingAnchor],
        [self.stack.topAnchor constraintEqualToAnchor:self.backdrop.bottomAnchor constant:-50],
        [self.stack.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:20],
        [self.stack.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-20],
        [self.stack.bottomAnchor constraintEqualToAnchor:cg.bottomAnchor constant:-40],
        [self.stack.widthAnchor constraintLessThanOrEqualToConstant:900],
    ]];
    [shade.layer addSublayer:g];
    shade.tag = 77;
    NSString *bd = m[@"still"] ?: m[@"backdrop"];
    if (bd) [CNMeta.shared image:bd size:@"w1280" completion:^(UIImage *img) { self.backdrop.image = img; }];

    // الغلاف والعنوان
    UIStackView *head = [UIStackView new];
    head.axis = UILayoutConstraintAxisHorizontal; head.spacing = 16; head.alignment = UIStackViewAlignmentBottom;
    self.poster = [UIImageView new];
    self.poster.contentMode = UIViewContentModeScaleAspectFill; self.poster.clipsToBounds = YES;
    self.poster.layer.cornerRadius = 10; self.poster.backgroundColor = CNCard;
    [self.poster.widthAnchor constraintEqualToConstant:110].active = YES;
    [self.poster.heightAnchor constraintEqualToConstant:165].active = YES;
    if (m[@"poster"]) [CNMeta.shared image:m[@"poster"] size:@"w342" completion:^(UIImage *img) { self.poster.image = img; }];
    UIStackView *titles = [UIStackView new];
    titles.axis = UILayoutConstraintAxisVertical; titles.spacing = 4;
    [titles addArrangedSubview:[self label:self.item.displayTitle size:24 weight:UIFontWeightBold alpha:1]];
    if ([m[@"original"] length] && ![m[@"original"] isEqualToString:m[@"title"]]) [titles addArrangedSubview:[self label:m[@"original"] size:14 weight:UIFontWeightRegular alpha:0.6]];
    NSMutableArray *bits = [NSMutableArray array];
    if (m[@"year"]) [bits addObject:CNNum([m[@"year"] intValue], 0)];
    if ([m[@"runtime"] intValue] > 0) [bits addObject:[NSString stringWithFormat:L(@"%@ دقيقة"), CNNum([m[@"runtime"] intValue], 0)]];
    if ([m[@"vote"] doubleValue] > 0) [bits addObject:[NSString stringWithFormat:@"★ %@", CNNum([m[@"vote"] doubleValue], 1)]];
    if (bits.count) [titles addArrangedSubview:[self label:[bits componentsJoinedByString:@" · "] size:14 weight:UIFontWeightMedium alpha:0.85]];
    if ([m[@"genres"] count]) [titles addArrangedSubview:[self label:[m[@"genres"] componentsJoinedByString:@"، "] size:13 weight:UIFontWeightRegular alpha:0.6]];
    [head addArrangedSubview:self.poster];
    [head addArrangedSubview:titles];
    [self.stack addArrangedSubview:head];

    // الأزرار
    double pos = self.item.resume, dur = self.item.duration;
    BOOL canResume = pos > 10 && (dur <= 0 || pos < dur - 30);
    UIStackView *btns = [UIStackView new];
    btns.axis = UILayoutConstraintAxisHorizontal; btns.spacing = 10; btns.distribution = UIStackViewDistributionFillProportionally;
    [btns addArrangedSubview:[self button:canResume ? [NSString stringWithFormat:L(@"متابعة من %@"), CNTime(pos)] : L(@"تشغيل") icon:@"play.fill" primary:YES action:@selector(play)]];
    if (canResume) [btns addArrangedSubview:[self button:L(@"من البداية") icon:@"backward.end.fill" primary:NO action:@selector(playStart)]];
    [self.stack setCustomSpacing:20 afterView:head];
    [self.stack addArrangedSubview:btns];
    UIStackView *btns2 = [UIStackView new];
    btns2.axis = UILayoutConstraintAxisHorizontal; btns2.spacing = 10; btns2.distribution = UIStackViewDistributionFillEqually;
    [btns2 addArrangedSubview:[self button:L(@"الترجمة") icon:@"captions.bubble" primary:NO action:@selector(subs)]];
    [btns2 addArrangedSubview:[self button:L(@"تصحيح المعلومات") icon:@"magnifyingglass" primary:NO action:@selector(fix)]];
    [self.stack addArrangedSubview:btns2];

    if (!m) {
        NSString *why = L(@"جاري جلب معلومات الفيلم… إذا لم تظهر خلال لحظات، اضغط «تصحيح المعلومات» وابحث باسمه.");
        [self.stack addArrangedSubview:[self label:why size:14 weight:UIFontWeightRegular alpha:0.6]];
    }
    if ([m[@"epTitle"] length]) [self.stack addArrangedSubview:[self label:m[@"epTitle"] size:18 weight:UIFontWeightSemibold alpha:1]];
    NSString *ov = [m[@"epOverview"] length] ? m[@"epOverview"] : m[@"overview"];
    if (ov.length) [self.stack addArrangedSubview:[self label:ov size:16 weight:UIFontWeightRegular alpha:0.85]];
    if ([m[@"director"] length]) [self.stack addArrangedSubview:[self label:[NSString stringWithFormat:L(@"الإخراج: %@"), m[@"director"]] size:14 weight:UIFontWeightMedium alpha:0.7]];
    if ([m[@"cast"] count]) {
        NSMutableArray *names = [NSMutableArray array];
        for (NSDictionary *c in m[@"cast"]) [names addObject:[c[@"role"] length] ? [NSString stringWithFormat:@"%@ (%@)", c[@"name"], c[@"role"]] : c[@"name"]];
        [self.stack addArrangedSubview:[self label:L(@"البطولة") size:17 weight:UIFontWeightBold alpha:1]];
        [self.stack addArrangedSubview:[self label:[names componentsJoinedByString:@"\n"] size:14 weight:UIFontWeightRegular alpha:0.75]];
    }
    NSString *imdb = m[@"epImdb"] ?: m[@"imdb"];
    if (imdb) [self.stack addArrangedSubview:[self button:L(@"فتح الصفحة في آي إم دي بي") icon:@"safari" primary:NO action:@selector(openImdb)]];
    NSArray *subs = [CNStore.shared subtitlesFor:self.item];
    NSString *fileInfo = [NSString stringWithFormat:L(@"الملف: %@\nالحجم: %@\nالترجمات المحفوظة: %@"), self.item.name, CNSize(self.item.size).length ? CNSize(self.item.size) : @"—", CNNum(subs.count, 0)];
    [self.stack addArrangedSubview:[self label:fileInfo size:12 weight:UIFontWeightRegular alpha:0.45]];
}

- (void)presentPlayer:(BOOL)fromStart {
    CNPlayerVC *p = [[CNPlayerVC alloc] initWithItem:self.item fromStart:fromStart];
    p.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:p animated:YES completion:nil];
}
- (void)play { [self presentPlayer:NO]; }
- (void)playStart { [self presentPlayer:YES]; }

- (void)subs {
    CNSubsVC *s = [[CNSubsVC alloc] initWithItem:self.item onLoaded:^(NSString *path) { [self build]; }];
    [self presentViewController:[[UINavigationController alloc] initWithRootViewController:s] animated:YES completion:nil];
}

- (void)openImdb {
    NSString *imdb = self.item.meta[@"epImdb"] ?: self.item.meta[@"imdb"];
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:[@"https://www.imdb.com/title/" stringByAppendingString:imdb]] options:@{} completionHandler:nil];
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
                NSString *yr = r[@"year"] ? CNNum([r[@"year"] intValue], 0) : @"";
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
