#import "VG.h"
#import <objc/runtime.h>

#pragma mark - أدوات مشتركة

BrowserVC *VGBrowser(void) {
    UIViewController *root = UIApplication.sharedApplication.windows.firstObject.rootViewController;
    for (UIViewController *c in root.childViewControllers)
        if ([c isKindOfClass:UINavigationController.class]) {
            id b = [(UINavigationController *)c viewControllers].firstObject;
            if ([b isKindOfClass:BrowserVC.class]) return b;
        }
    return nil;
}

void VGClosePanel(UIViewController *vc) {
    UINavigationController *nav = vc.navigationController;
    if (nav.presentingViewController || nav.parentViewController.presentingViewController) [vc dismissViewControllerAnimated:YES completion:nil];
    else [nav popToRootViewControllerAnimated:YES];
}

// أيقونة حرف ملوّن للموقع (تظهر فوراً حتى تصل أيقونته الحقيقية)
UIImage *VGSiteIcon(NSString *host, CGFloat size) {
    NSString *s = host ?: @"";
    if ([s hasPrefix:@"www."]) s = [s substringFromIndex:4];
    if ([s hasPrefix:@"m."]) s = [s substringFromIndex:2];
    NSString *ch = s.length ? [s substringToIndex:1].uppercaseString : @"•";
    UIColor *bg = [UIColor colorWithHue:(s.hash % 360) / 360.0 saturation:0.35 brightness:0.62 alpha:1];
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(size, size)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [bg setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size, size) cornerRadius:size * 0.24] fill];
        NSDictionary *at = @{NSFontAttributeName: [UIFont systemFontOfSize:size * 0.5 weight:UIFontWeightSemibold], NSForegroundColorAttributeName: UIColor.whiteColor};
        CGSize sz = [ch sizeWithAttributes:at];
        [ch drawAtPoint:CGPointMake((size - sz.width) / 2, (size - sz.height) / 2) withAttributes:at];
    }];
}

// أيقونة الموقع الحقيقية — تُحفظ في الذاكرة وعلى الجهاز
void VGFavicon(NSString *host, void (^done)(UIImage *img)) {
    if (!host.length) return;
    static NSCache *cache; static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    UIImage *hit = [cache objectForKey:host];
    if (hit) { done(hit); return; }
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"icons"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *path = [dir stringByAppendingPathComponent:[host stringByAppendingString:@".png"]];
    UIImage *disk = [UIImage imageWithContentsOfFile:path];
    if (disk) { [cache setObject:disk forKey:host]; done(disk); return; }
    NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"https://www.google.com/s2/favicons?sz=128&domain=%@", host]];
    [[NSURLSession.sharedSession dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        UIImage *img = d ? [UIImage imageWithData:d scale:2] : nil;
        // الخدمة ترجع كرة أرضية صغيرة إذا لم تجد أيقونة — نتجاهلها
        if (!img || img.size.width < 20 || [(NSHTTPURLResponse *)r statusCode] != 200) return;
        [d writeToFile:path atomically:YES];
        [cache setObject:img forKey:host];
        dispatch_async(dispatch_get_main_queue(), ^{ done(img); });
    }] resume];
}

#pragma mark - صفحة البداية

static NSString *esc(NSString *s) {
    s = s ?: @"";
    for (NSArray *p in @[@[@"&", @"&amp;"], @[@"<", @"&lt;"], @[@">", @"&gt;"], @[@"\"", @"&quot;"], @[@"'", @"&#39;"]]) s = [s stringByReplacingOccurrencesOfString:p[0] withString:p[1]];
    return s;
}
static NSString *tile(NSString *url, NSString *title) {
    NSString *host = [NSURL URLWithString:url].host ?: @"";
    NSString *h = [host hasPrefix:@"www."] ? [host substringFromIndex:4] : host;
    NSString *letter = h.length ? [h substringToIndex:1].uppercaseString : @"•";
    return [NSString stringWithFormat:@"<a class='t' href='%@'><span class='i' style='--h:%lu'><b>%@</b><img src='https://www.google.com/s2/favicons?sz=128&domain=%@' onload='if(this.naturalWidth<20)this.remove()' onerror='this.remove()'></span><span class='n'>%@</span></a>",
            esc(url), (unsigned long)(h.hash % 360), esc(letter), esc(host), esc(title.length ? title : h)];
}
// الأكثر زيارة: أكثر المواقع تكراراً في السجل (غير الموجودة في المفضلة)
static NSArray<NSDictionary *> *frequent(NSUInteger max) {
    NSMutableDictionary<NSString *, NSNumber *> *count = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSDictionary *> *first = [NSMutableDictionary dictionary];
    NSMutableSet *fav = [NSMutableSet set];
    for (NSDictionary *b in VGStore.shared.bookmarks) { NSString *h = [NSURL URLWithString:b[@"url"]].host; if (h) [fav addObject:h]; }
    NSUInteger n = 0;
    for (NSDictionary *h in VGStore.shared.history) {
        if (++n > 1500) break;
        NSURL *u = [NSURL URLWithString:h[@"url"]];
        if (!u.host || [fav containsObject:u.host]) continue;
        count[u.host] = @(count[u.host].integerValue + 1);
        if (!first[u.host]) first[u.host] = @{@"url": [NSString stringWithFormat:@"%@://%@/", u.scheme, u.host], @"title": u.host};
    }
    NSArray *hosts = [count keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) { return [b compare:a]; }];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *h in hosts) { if (count[h].integerValue < 2) break; [out addObject:first[h]]; if (out.count >= max) break; }
    return out;
}

NSString *VGHomeHTML(BOOL priv) {
    BOOL ar = VGIsArabic();
    NSMutableString *fav = [NSMutableString string], *freq = [NSMutableString string];
    for (NSDictionary *b in VGStore.shared.bookmarks) [fav appendString:tile(b[@"url"], b[@"title"])];
    if (!priv) for (NSDictionary *f in frequent(8)) [freq appendString:tile(f[@"url"], f[@"title"])];
    NSString *css = @"<style>"
    ":root{--bg:#f5f5f7;--card:#fff;--ink:#1c2029;--sub:#6e7380;--line:#e4e4e9}"
    "@media(prefers-color-scheme:dark){:root{--bg:#000;--card:#1c1c1e;--ink:#f2f2f4;--sub:#9a9ca3;--line:#2c2c2e}}"
    "body.p{--bg:#1d1630;--card:#2a2142;--ink:#f1edfb;--sub:#b3a9cc;--line:#3a2f57}"
    "*{-webkit-tap-highlight-color:transparent;box-sizing:border-box}"
    "body{font-family:-apple-system,system-ui;background:var(--bg);color:var(--ink);margin:0;padding:28px 18px 40px;-webkit-text-size-adjust:100%}"
    ".hero{display:flex;align-items:center;gap:12px;margin:4px 4px 26px}.logo{width:44px;height:44px;border-radius:12px;background:var(--ink);color:var(--bg);display:flex;align-items:center;justify-content:center;font-size:22px}"
    ".hero h1{font-size:22px;margin:0;font-weight:700;letter-spacing:-.2px}.hero p{margin:2px 0 0;color:var(--sub);font-size:13px}"
    "h2{font-size:15px;font-weight:600;margin:24px 4px 12px;color:var(--ink)}"
    ".g{display:grid;grid-template-columns:repeat(4,1fr);gap:16px 6px}"
    ".t{text-decoration:none;color:inherit;text-align:center;display:block;min-width:0}"
    ".i{position:relative;display:flex;align-items:center;justify-content:center;width:62px;height:62px;margin:0 auto 6px;border-radius:16px;background:var(--card);box-shadow:0 1px 2px rgba(0,0,0,.06),0 0 0 .5px var(--line);overflow:hidden}"
    ".i b{width:62px;height:62px;display:flex;align-items:center;justify-content:center;color:#fff;font-size:24px;font-weight:600;background:hsl(var(--h),30%,52%)}"
    ".i img{position:absolute;width:34px;height:34px;left:14px;top:14px;border-radius:7px;background:var(--card);box-shadow:0 0 0 14px var(--card)}"
    ".n{font-size:11.5px;color:var(--sub);display:block;overflow:hidden;white-space:nowrap;text-overflow:ellipsis;padding:0 2px}"
    ".card{background:var(--card);border-radius:14px;padding:14px 16px;margin-top:10px;font-size:14px;line-height:1.65;color:var(--sub);box-shadow:0 0 0 .5px var(--line)}"
    ".card strong{color:var(--ink);font-weight:600}.empty{color:var(--sub);font-size:13.5px;margin:0 4px}"
    "</style>";
    NSMutableString *h = [NSMutableString stringWithFormat:@"<html dir='%@' lang='%@'><head><meta name='viewport' content='width=device-width,initial-scale=1,maximum-scale=1'>%@</head><body class='%@'>",
                          ar ? @"rtl" : @"ltr", ar ? @"ar" : @"en", css, priv ? @"p" : @""];
    if (priv) [h appendFormat:@"<div class='hero'><div class='logo'>🕶</div><div><h1>%@</h1><p>%@</p></div></div>",
               ar ? @"تصفح خفي" : @"Private browsing", ar ? @"لا سجل، ولا كوكيز، ولا بيانات دخول — تُمسح عند إغلاق الصفحات الخفية" : @"No history, cookies or logins — wiped when private pages close"];
    else [h appendFormat:@"<div class='hero'><div class='logo'>⬇︎</div><div><h1>%@</h1><p>%@</p></div></div>",
          ar ? @"محمّل الفيديو" : @"Video Downloader", ar ? @"تصفّح أي موقع، وحمّل أي فيديو بالجودة التي تختارها" : @"Browse any site and download any video in the quality you pick"];
    [h appendFormat:@"<h2>%@</h2>", ar ? @"المفضلة" : @"Favorites"];
    if (fav.length) [h appendFormat:@"<div class='g'>%@</div>", fav];
    else [h appendFormat:@"<p class='empty'>%@</p>", ar ? @"أضف أي موقع للمفضلة من زر القائمة ⋯ ← النجمة، وسيظهر هنا." : @"Add any site from the ⋯ menu → star, and it shows up here."];
    if (freq.length) [h appendFormat:@"<h2>%@</h2><div class='g'>%@</div>", ar ? @"الأكثر زيارة" : @"Frequently visited", freq];
    if (!priv) {
        if (ar) [h appendString:@"<h2>طريقة التحميل</h2><div class='card'><strong>1.</strong> افتح صفحة الفيديو وشغّله.<br><strong>2.</strong> يظهر زر «تحميل الفيديو» في الأسفل مع كل الجودات وأحجامها.<br><strong>3.</strong> إذا لم يظهر، اختر «فحص الصفحة عن فيديو» من القائمة ⋯.</div>"];
        else [h appendString:@"<h2>How to download</h2><div class='card'><strong>1.</strong> Open the video page and play it.<br><strong>2.</strong> A “Download video” button appears with every quality and size.<br><strong>3.</strong> If not, choose “Scan page for video” from the ⋯ menu.</div>"];
    }
    [h appendString:@"</body></html>"];
    return h;
}

#pragma mark - عارض الصفحات

@interface TabCell : UICollectionViewCell <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIView *box;
@property (nonatomic, strong) UIImageView *shot, *icon;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UIButton *close;
@property (nonatomic, copy) void (^onClose)(void);
@end
@implementation TabCell
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    self.layer.shadowColor = UIColor.blackColor.CGColor;
    self.layer.shadowOpacity = 0.12; self.layer.shadowRadius = 10; self.layer.shadowOffset = CGSizeMake(0, 4);
    _box = [UIView new];
    _box.backgroundColor = UIColor.secondarySystemBackgroundColor;
    _box.layer.cornerRadius = 16; _box.layer.cornerCurve = kCACornerCurveContinuous;
    _box.clipsToBounds = YES;
    _box.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_box];
    UIView *head = [UIView new];
    head.backgroundColor = UIColor.systemBackgroundColor;
    head.translatesAutoresizingMaskIntoConstraints = NO;
    [_box addSubview:head];
    _icon = [UIImageView new]; _icon.layer.cornerRadius = 4; _icon.clipsToBounds = YES;
    _icon.translatesAutoresizingMaskIntoConstraints = NO;
    _title = [UILabel new]; _title.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    _title.translatesAutoresizingMaskIntoConstraints = NO;
    _close = [UIButton buttonWithType:UIButtonTypeSystem];
    [_close setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold]] forState:UIControlStateNormal];
    _close.tintColor = UIColor.secondaryLabelColor;
    _close.translatesAutoresizingMaskIntoConstraints = NO;
    [_close addTarget:self action:@selector(tapClose) forControlEvents:UIControlEventTouchUpInside];
    [head addSubview:_icon]; [head addSubview:_title]; [head addSubview:_close];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
    pan.delegate = self;
    [self addGestureRecognizer:pan];
    _shot = [UIImageView new];
    _shot.contentMode = UIViewContentModeScaleAspectFill;
    _shot.clipsToBounds = YES;
    _shot.backgroundColor = UIColor.systemBackgroundColor;
    _shot.translatesAutoresizingMaskIntoConstraints = NO;
    [_box addSubview:_shot];
    [NSLayoutConstraint activateConstraints:@[
        [_box.topAnchor constraintEqualToAnchor:self.contentView.topAnchor], [_box.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],
        [_box.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor], [_box.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
        [head.topAnchor constraintEqualToAnchor:_box.topAnchor], [head.leadingAnchor constraintEqualToAnchor:_box.leadingAnchor],
        [head.trailingAnchor constraintEqualToAnchor:_box.trailingAnchor], [head.heightAnchor constraintEqualToConstant:34],
        [_icon.leadingAnchor constraintEqualToAnchor:head.leadingAnchor constant:10], [_icon.centerYAnchor constraintEqualToAnchor:head.centerYAnchor],
        [_icon.widthAnchor constraintEqualToConstant:16], [_icon.heightAnchor constraintEqualToConstant:16],
        [_title.leadingAnchor constraintEqualToAnchor:_icon.trailingAnchor constant:7], [_title.centerYAnchor constraintEqualToAnchor:head.centerYAnchor],
        [_title.trailingAnchor constraintEqualToAnchor:_close.leadingAnchor constant:-4],
        [_close.trailingAnchor constraintEqualToAnchor:head.trailingAnchor constant:-4], [_close.centerYAnchor constraintEqualToAnchor:head.centerYAnchor],
        [_close.widthAnchor constraintEqualToConstant:30], [_close.heightAnchor constraintEqualToConstant:30],
        [_shot.topAnchor constraintEqualToAnchor:head.bottomAnchor], [_shot.bottomAnchor constraintEqualToAnchor:_box.bottomAnchor],
        [_shot.leadingAnchor constraintEqualToAnchor:_box.leadingAnchor], [_shot.trailingAnchor constraintEqualToAnchor:_box.trailingAnchor],
    ]];
    return self;
}
- (void)tapClose { if (self.onClose) self.onClose(); }
// سحب البطاقة يميناً أو يساراً يغلقها، مثل سفاري
- (BOOL)gestureRecognizerShouldBegin:(UIPanGestureRecognizer *)g {
    if (![g isKindOfClass:UIPanGestureRecognizer.class]) return YES;
    CGPoint v = [g velocityInView:self];
    return fabs(v.x) > fabs(v.y) * 1.3;
}
- (void)panned:(UIPanGestureRecognizer *)g {
    CGFloat dx = [g translationInView:self].x, w = self.bounds.size.width;
    if (g.state == UIGestureRecognizerStateChanged) {
        self.transform = CGAffineTransformMakeTranslation(dx, 0);
        self.alpha = 1 - MIN(0.7, fabs(dx) / (w * 1.4));
    } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        CGFloat vx = [g velocityInView:self].x;
        if (g.state == UIGestureRecognizerStateEnded && (fabs(dx) > w * 0.4 || fabs(vx) > 900)) {
            CGFloat dir = (dx + vx * 0.1) >= 0 ? 1 : -1;
            [UIView animateWithDuration:0.2 animations:^{ self.transform = CGAffineTransformMakeTranslation(dir * w * 1.6, 0); self.alpha = 0; }
                             completion:^(BOOL f) { self.transform = CGAffineTransformIdentity; self.alpha = 1; if (self.onClose) self.onClose(); }];
        } else [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:0 animations:^{ self.transform = CGAffineTransformIdentity; self.alpha = 1; } completion:nil];
    }
}
- (void)prepareForReuse { [super prepareForReuse]; self.transform = CGAffineTransformIdentity; self.alpha = 1; }
@end

@interface TabsVC () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property (nonatomic, strong) UICollectionView *grid;
@property (nonatomic, strong) UISegmentedControl *seg;
@property (nonatomic, strong) UILabel *empty;
@property (nonatomic, strong) UIButton *closeAllBtn, *doneBtn, *addBtn;
@end

@implementation TabsVC
- (NSArray<VGTab *> *)list {
    NSMutableArray *a = [NSMutableArray array];
    for (VGTab *t in self.browser.tabs) if (t.priv == self.showPrivate) [a addObject:t];
    return a;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    UICollectionViewFlowLayout *lay = [UICollectionViewFlowLayout new];
    lay.minimumInteritemSpacing = 14; lay.minimumLineSpacing = 18;
    lay.sectionInset = UIEdgeInsetsMake(14, 16, 24, 16);
    self.grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:lay];
    self.grid.backgroundColor = UIColor.clearColor;
    self.grid.dataSource = self; self.grid.delegate = self;
    self.grid.alwaysBounceVertical = YES;
    [self.grid registerClass:TabCell.class forCellWithReuseIdentifier:@"c"];
    self.grid.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.grid];
    [self.grid addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)]];

    self.seg = [[UISegmentedControl alloc] initWithItems:@[@"", @""]];
    [self.seg addTarget:self action:@selector(segChanged) forControlEvents:UIControlEventValueChanged];
    self.seg.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.seg];

    self.empty = [UILabel new];
    self.empty.numberOfLines = 0; self.empty.textAlignment = NSTextAlignmentCenter;
    self.empty.font = [UIFont systemFontOfSize:15];
    self.empty.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.empty];

    UIView *bar = [UIView new];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:bar];
    self.closeAllBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.closeAllBtn setTitle:L(@"إغلاق الكل") forState:UIControlStateNormal];
    self.closeAllBtn.titleLabel.font = [UIFont systemFontOfSize:16];
    [self.closeAllBtn addTarget:self action:@selector(closeAll) forControlEvents:UIControlEventTouchUpInside];
    self.doneBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.doneBtn setTitle:L(@"تم") forState:UIControlStateNormal];
    self.doneBtn.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [self.doneBtn addTarget:self action:@selector(done) forControlEvents:UIControlEventTouchUpInside];
    self.addBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.addBtn setImage:[UIImage systemImageNamed:@"plus" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightMedium]] forState:UIControlStateNormal];
    self.addBtn.layer.cornerRadius = 22;
    [self.addBtn addTarget:self action:@selector(add) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *v in @[self.closeAllBtn, self.doneBtn, self.addBtn]) { v.translatesAutoresizingMaskIntoConstraints = NO; [bar addSubview:v]; }

    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.seg.topAnchor constraintEqualToAnchor:g.topAnchor constant:10],
        [self.seg.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.seg.widthAnchor constraintEqualToConstant:260],
        [self.grid.topAnchor constraintEqualToAnchor:self.seg.bottomAnchor constant:6],
        [self.grid.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.grid.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.grid.bottomAnchor constraintEqualToAnchor:bar.topAnchor],
        [self.empty.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.empty.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [self.empty.widthAnchor constraintEqualToConstant:280],
        [bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [bar.bottomAnchor constraintEqualToAnchor:g.bottomAnchor],
        [bar.heightAnchor constraintEqualToConstant:58],
        [self.closeAllBtn.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:20],
        [self.closeAllBtn.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [self.doneBtn.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-20],
        [self.doneBtn.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [self.addBtn.centerXAnchor constraintEqualToAnchor:bar.centerXAnchor],
        [self.addBtn.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
        [self.addBtn.widthAnchor constraintEqualToConstant:44], [self.addBtn.heightAnchor constraintEqualToConstant:44],
    ]];
    [self refresh];
}
- (void)viewDidAppear:(BOOL)a {
    [super viewDidAppear:a];
    NSUInteger i = [self.list indexOfObject:self.browser.current];
    if (i != NSNotFound) [self.grid scrollToItemAtIndexPath:[NSIndexPath indexPathForItem:i inSection:0] atScrollPosition:UICollectionViewScrollPositionCenteredVertically animated:NO];
}
- (void)refresh {
    NSUInteger n = 0, p = 0;
    for (VGTab *t in self.browser.tabs) { if (t.priv) p++; else n++; }
    [self.seg setTitle:[NSString stringWithFormat:L(@"الصفحات (%@)"), VGArNum(n, 0)] forSegmentAtIndex:0];
    [self.seg setTitle:[NSString stringWithFormat:L(@"الخفية (%@)"), VGArNum(p, 0)] forSegmentAtIndex:1];
    self.seg.selectedSegmentIndex = self.showPrivate ? 1 : 0;
    BOOL priv = self.showPrivate;
    self.view.backgroundColor = priv ? VGPrivColor : UIColor.systemGroupedBackgroundColor;
    self.overrideUserInterfaceStyle = priv ? UIUserInterfaceStyleDark : UIUserInterfaceStyleUnspecified;
    UIColor *tint = priv ? UIColor.whiteColor : VGInk;
    for (UIButton *b in @[self.closeAllBtn, self.doneBtn]) b.tintColor = tint;
    self.addBtn.backgroundColor = priv ? [UIColor colorWithWhite:1 alpha:0.16] : UIColor.secondarySystemGroupedBackgroundColor;
    self.addBtn.tintColor = tint;
    NSUInteger count = self.list.count;
    self.closeAllBtn.hidden = count == 0;
    self.empty.hidden = count > 0;
    self.empty.textColor = priv ? [UIColor colorWithWhite:1 alpha:0.7] : UIColor.secondaryLabelColor;
    self.empty.text = priv ? L(@"لا توجد صفحات خفية.\nاضغط ＋ لفتح صفحة خفية: لا يُحفظ منها سجل ولا كوكيز.") : L(@"لا توجد صفحات مفتوحة.\nاضغط ＋ لفتح صفحة جديدة.");
    [self.grid reloadData];
}
- (void)segChanged { self.showPrivate = self.seg.selectedSegmentIndex == 1; [self refresh]; }
- (NSInteger)collectionView:(UICollectionView *)c numberOfItemsInSection:(NSInteger)s { return self.list.count; }
- (CGSize)collectionView:(UICollectionView *)c layout:(UICollectionViewLayout *)l sizeForItemAtIndexPath:(NSIndexPath *)ip {
    CGFloat w = c.bounds.size.width;
    NSInteger cols = w > 700 ? 4 : (w > 500 ? 3 : 2);
    CGFloat iw = floor((w - 32 - 14 * (cols - 1)) / cols);
    return CGSizeMake(iw, round(iw * 1.42));
}
- (UICollectionViewCell *)collectionView:(UICollectionView *)c cellForItemAtIndexPath:(NSIndexPath *)ip {
    TabCell *cell = [c dequeueReusableCellWithReuseIdentifier:@"c" forIndexPath:ip];
    VGTab *t = self.list[ip.item];
    cell.title.text = t.displayTitle;
    NSString *host = t.host;
    cell.icon.image = host.length ? VGSiteIcon(host, 32) : [UIImage systemImageNamed:t.priv ? @"eyeglasses" : @"house"];
    cell.icon.tintColor = UIColor.secondaryLabelColor;
    if (host.length) VGFavicon(host, ^(UIImage *img) { if ([cell.title.text isEqualToString:t.displayTitle]) cell.icon.image = img; });
    cell.shot.image = t.thumb;
    cell.shot.contentMode = t.thumb ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
    if (!t.thumb) cell.shot.image = host.length ? VGSiteIcon(host, 56) : [UIImage systemImageNamed:@"globe" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:34 weight:UIImageSymbolWeightLight]];
    cell.shot.tintColor = UIColor.tertiaryLabelColor;
    BOOL cur = t == self.browser.current;
    cell.box.layer.borderWidth = cur ? 2.5 : 0;
    cell.box.layer.borderColor = (self.showPrivate ? UIColor.whiteColor : VGAccent).CGColor;
    __weak typeof(self) ws = self;
    cell.onClose = ^{ [ws closeTab:t]; };
    return cell;
}
- (void)collectionView:(UICollectionView *)c didSelectItemAtIndexPath:(NSIndexPath *)ip {
    [self.browser switchTo:self.list[ip.item]];
    [self dismissViewControllerAnimated:YES completion:nil];
}
- (void)closeTab:(VGTab *)t {
    NSUInteger i = [self.list indexOfObject:t];
    if (i == NSNotFound) return;
    NSUInteger before = self.list.count;
    [self.browser closeTab:t];
    // إذا أُغلقت آخر صفحة يفتح المتصفح صفحة بداية جديدة، فنعيد الرسم بدل الحذف المتحرك
    if (self.list.count != before - 1) { [self refresh]; return; }
    [self.grid performBatchUpdates:^{ [self.grid deleteItemsAtIndexPaths:@[[NSIndexPath indexPathForItem:i inSection:0]]]; } completion:^(BOOL f) { [self refresh]; }];
}
- (void)held:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *ip = [self.grid indexPathForItemAtPoint:[g locationInView:self.grid]];
    if (!ip) return;
    VGTab *t = self.list[ip.item];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:t.displayTitle message:t.web.URL.host preferredStyle:UIAlertControllerStyleActionSheet];
    NSString *url = t.web.URL.absoluteString ?: t.pending.URL.absoluteString;
    if (url.length && ![url isEqualToString:@"about:blank"]) {
        [a addAction:[UIAlertAction actionWithTitle:L(@"نسخ الرابط") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { UIPasteboard.generalPasteboard.string = url; }]];
        [a addAction:[UIAlertAction actionWithTitle:L(@"إضافة إلى المفضلة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [VGStore.shared addBookmark:url title:t.web.title]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إغلاق الصفحة") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { [self closeTab:t]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إغلاق الصفحات الأخرى") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        for (VGTab *o in self.list) if (o != t) [self.browser closeTab:o];
        [self refresh]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    UICollectionViewCell *cell = [self.grid cellForItemAtIndexPath:ip];
    a.popoverPresentationController.sourceView = cell ?: self.view;
    a.popoverPresentationController.sourceRect = (cell ?: self.view).bounds;
    [self presentViewController:a animated:YES completion:nil];
}
- (void)closeAll {
    NSUInteger n = self.list.count;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSString *t = self.showPrivate ? [NSString stringWithFormat:L(@"إغلاق ومسح الصفحات الخفية (%@)"), VGArNum(n, 0)] : [NSString stringWithFormat:L(@"إغلاق كل الصفحات (%@)"), VGArNum(n, 0)];
    [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        BOOL wasPriv = self.showPrivate;
        for (VGTab *o in self.list) [self.browser closeTab:o];
        if (!wasPriv) [self dismissViewControllerAnimated:YES completion:nil];
        else [self refresh];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.closeAllBtn;
    a.popoverPresentationController.sourceRect = self.closeAllBtn.bounds;
    [self presentViewController:a animated:YES completion:nil];
}
- (void)add {
    BOOL priv = self.showPrivate;
    BrowserVC *b = self.browser;
    [self dismissViewControllerAnimated:YES completion:^{ [b newTab:nil lazy:nil priv:priv]; [b focusAddress]; }];
}
- (void)done {
    if (![self.list containsObject:self.browser.current] && self.list.count) [self.browser switchTo:self.list.lastObject];
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end

#pragma mark - قائمة «المزيد»

@implementation MenuItem
+ (instancetype)title:(NSString *)t icon:(NSString *)i run:(void (^)(void))r { MenuItem *m = [MenuItem new]; m.title = t; m.icon = i; m.run = r; return m; }
@end

@implementation MenuVC
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.sectionHeaderHeight = 8; self.tableView.sectionFooterHeight = 8;
    self.tableView.rowHeight = 50;
    UIView *head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, self.quick.count ? 150 : 70)];
    UILabel *t = [UILabel new]; t.text = self.heading; t.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    UILabel *s = [UILabel new]; s.text = self.subheading; s.font = [UIFont systemFontOfSize:13]; s.textColor = UIColor.secondaryLabelColor;
    UIStackView *ts = [[UIStackView alloc] initWithArrangedSubviews:@[t, s]];
    ts.axis = UILayoutConstraintAxisVertical; ts.spacing = 2;
    ts.translatesAutoresizingMaskIntoConstraints = NO;
    [head addSubview:ts];
    UIStackView *row = [UIStackView new];
    row.distribution = UIStackViewDistributionFillEqually; row.spacing = 8;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [head addSubview:row];
    for (NSUInteger i = 0; i < self.quick.count; i++) {
        MenuItem *m = self.quick[i];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = i;
        b.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        b.layer.cornerRadius = 14; b.layer.cornerCurve = kCACornerCurveContinuous;
        b.tintColor = VGInk;
        [b addTarget:self action:@selector(quickTap:) forControlEvents:UIControlEventTouchUpInside];
        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:m.icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightRegular]]];
        iv.tintColor = m.on ? VGAccent : VGInk; iv.contentMode = UIViewContentModeCenter;
        UILabel *l = [UILabel new]; l.text = m.title; l.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
        l.textAlignment = NSTextAlignmentCenter; l.adjustsFontSizeToFitWidth = YES; l.minimumScaleFactor = 0.8;
        UIStackView *v = [[UIStackView alloc] initWithArrangedSubviews:@[iv, l]];
        v.axis = UILayoutConstraintAxisVertical; v.spacing = 6; v.userInteractionEnabled = NO;
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [b addSubview:v];
        [NSLayoutConstraint activateConstraints:@[[v.centerXAnchor constraintEqualToAnchor:b.centerXAnchor], [v.centerYAnchor constraintEqualToAnchor:b.centerYAnchor],
                                                  [v.widthAnchor constraintLessThanOrEqualToAnchor:b.widthAnchor constant:-6]]];
        [row addArrangedSubview:b];
    }
    [NSLayoutConstraint activateConstraints:@[
        [ts.topAnchor constraintEqualToAnchor:head.topAnchor constant:18],
        [ts.leadingAnchor constraintEqualToAnchor:head.leadingAnchor constant:20],
        [ts.trailingAnchor constraintEqualToAnchor:head.trailingAnchor constant:-20],
        [row.topAnchor constraintEqualToAnchor:ts.bottomAnchor constant:14],
        [row.leadingAnchor constraintEqualToAnchor:head.leadingAnchor constant:16],
        [row.trailingAnchor constraintEqualToAnchor:head.trailingAnchor constant:-16],
        [row.heightAnchor constraintEqualToConstant:self.quick.count ? 74 : 0],
    ]];
    self.tableView.tableHeaderView = head;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIView *h = self.tableView.tableHeaderView;
    if (h && fabs(h.frame.size.width - self.tableView.bounds.size.width) > 1) {
        CGRect f = h.frame; f.size.width = self.tableView.bounds.size.width; h.frame = f;
        self.tableView.tableHeaderView = h;
    }
}
- (void)runItem:(MenuItem *)m {
    void (^r)(void) = m.run;
    [self dismissViewControllerAnimated:YES completion:^{ if (r) r(); }];
}
- (void)quickTap:(UIButton *)b { [self runItem:self.quick[b.tag]]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return self.sections[s].count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    MenuItem *m = self.sections[ip.section][ip.row];
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    c.textLabel.text = m.title;
    c.textLabel.font = [UIFont systemFontOfSize:16];
    c.textLabel.textColor = m.destructive ? UIColor.systemRedColor : UIColor.labelColor;
    c.detailTextLabel.text = m.detail;
    c.imageView.image = [UIImage systemImageNamed:m.icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightRegular]];
    c.imageView.tintColor = m.destructive ? UIColor.systemRedColor : (m.on && !m.isSwitch ? VGAccent : VGInk);
    if (m.isSwitch) {
        UISwitch *sw = [UISwitch new]; sw.on = m.on; sw.tag = ip.section * 100 + ip.row;
        [sw addTarget:self action:@selector(switched:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw; c.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    return c;
}
- (void)switched:(UISwitch *)sw {
    MenuItem *m = self.sections[sw.tag / 100][sw.tag % 100];
    m.on = sw.on;
    if (m.run) m.run();
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    MenuItem *m = self.sections[ip.section][ip.row];
    if (!m.isSwitch) [self runItem:m];
}
@end

#pragma mark - المفضلة والسجل

@interface SitesSeg : NSObject
@property (nonatomic, weak) UINavigationController *nav;
@property (nonatomic, weak) BrowserVC *browser;
@end
@implementation SitesSeg
- (void)changed:(UISegmentedControl *)s { [self showTab:s.selectedSegmentIndex seg:s]; }
- (void)showTab:(NSInteger)i seg:(UISegmentedControl *)seg {
    UITableViewController *vc;
    if (i == 0) { BookmarksVC *b = [BookmarksVC new]; b.browser = self.browser; vc = b; }
    else { HistoryVC *h = [HistoryVC new]; h.browser = self.browser; vc = h; }
    vc.navigationItem.titleView = seg;
    vc.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:L(@"تم") style:UIBarButtonItemStyleDone target:self action:@selector(done)];
    [self.nav setViewControllers:@[vc] animated:NO];
}
- (void)done { [self.nav dismissViewControllerAnimated:YES completion:nil]; }
@end

@implementation SitesVC
+ (UIViewController *)panelFor:(BrowserVC *)b tab:(NSInteger)i {
    UINavigationController *nav = [UINavigationController new];
    nav.navigationBar.prefersLargeTitles = NO;
    SitesSeg *ctl = [SitesSeg new];
    ctl.nav = nav; ctl.browser = b;
    objc_setAssociatedObject(nav, "ctl", ctl, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[L(@"المفضلة"), L(@"السجل")]];
    seg.selectedSegmentIndex = i;
    [seg addTarget:ctl action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
    [seg.widthAnchor constraintEqualToConstant:220].active = YES;
    [ctl showTab:i seg:seg];
    return nav;
}
@end
