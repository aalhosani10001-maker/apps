#import <UserNotifications/UserNotifications.h>
#import "VG.h"
#import <objc/message.h>
#import <LocalAuthentication/LocalAuthentication.h>

BOOL VGIsArabic(void) {
    NSString *l = [NSUserDefaults.standardUserDefaults stringForKey:@"app_lang"];
    return !l || [l isEqualToString:@"ar"];
}
// النصوص: المفتاح عربي، والإنجليزي من ملف الترجمة، بدون تغيير لغة النظام
NSString *VGLocalized(NSString *s) {
    if (VGIsArabic()) return s;
    static NSBundle *en; static dispatch_once_t o;
    dispatch_once(&o, ^{ en = [NSBundle bundleWithPath:[NSBundle.mainBundle pathForResource:@"en" ofType:@"lproj"]]; });
    return en ? [en localizedStringForKey:s value:s table:nil] : s;
}
NSString *VGArNum(double v, int decimals) {
    NSNumberFormatter *f = [NSNumberFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en-US"];   // أرقام إنجليزية دائماً
    f.numberStyle = NSNumberFormatterDecimalStyle;
    f.minimumFractionDigits = decimals; f.maximumFractionDigits = decimals;
    return [f stringFromNumber:@(v)];
}
NSString *VGSize(double b) {
    if (b <= 0) return @"";
    if (b < 1048576) return [NSString stringWithFormat:L(@"%@ ك.ب"), VGArNum(b / 1024, 0)];
    if (b < 1073741824) return [NSString stringWithFormat:L(@"%@ م.ب"), VGArNum(b / 1048576, b < 104857600 ? 1 : 0)];
    return [NSString stringWithFormat:L(@"%@ ج.ب"), VGArNum(b / 1073741824, 2)];
}
// على الماك: التحميلات في مجلد «تحميلات الفيديو» داخل مجلد التنزيلات، وعلى الآيفون في ملفات التطبيق
NSString *VGDocs(void) {
#if TARGET_OS_MACCATALYST
    static NSString *d; static dispatch_once_t o;
    dispatch_once(&o, ^{
        NSString *dl = NSSearchPathForDirectoriesInDomains(NSDownloadsDirectory, NSUserDomainMask, YES).firstObject;
        if ([dl containsString:@"/Library/Containers/"]) dl = [NSHomeDirectory() stringByAppendingPathComponent:@"Downloads"];
        d = [dl stringByAppendingPathComponent:@"تحميلات الفيديو"];
        [NSFileManager.defaultManager createDirectoryAtPath:d withIntermediateDirectories:YES attributes:nil error:nil];
    });
    return d;
#else
    return NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
#endif
}
BOOL VGIsMac(void) {
#if TARGET_OS_MACCATALYST
    return YES;
#else
    return NSProcessInfo.processInfo.isiOSAppOnMac;
#endif
}
// يفتح الفايندر على الملف (للماك فقط)
void VGRevealInFinder(NSString *path) {
    Class ws = NSClassFromString(@"NSWorkspace");
    SEL sw = NSSelectorFromString(@"sharedWorkspace");
    if (![ws respondsToSelector:sw]) return;
    id shared = ((id (*)(id, SEL))objc_msgSend)(ws, sw);
    SEL sel = NSSelectorFromString(@"activateFileViewerSelectingURLs:");
    if ([shared respondsToSelector:sel]) ((void (*)(id, SEL, NSArray *))objc_msgSend)(shared, sel, @[[NSURL fileURLWithPath:path]]);
}

@interface VGNav : UINavigationController
@end
@implementation VGNav
@end

// حاوية تفرض اتجاه اليمين لليسار عبر خصائص العرض (بدون قلب قوائم النظام)
@interface VGRTL : UIViewController
@property (nonatomic, strong) UIViewController *child;
@end
@implementation VGRTL
- (instancetype)initWithChild:(UIViewController *)c { if ((self = [super init])) _child = c; return self; }
- (void)viewDidLoad {
    [super viewDidLoad];
    [self addChildViewController:self.child];
    self.child.view.frame = self.view.bounds;
    self.child.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.child.view];
    [self.child didMoveToParentViewController:self];
    if (VGIsArabic()) [self setOverrideTraitCollection:[UITraitCollection traitCollectionWithLayoutDirection:UITraitEnvironmentLayoutDirectionRightToLeft] forChildViewController:self.child];
}
- (UIViewController *)childViewControllerForStatusBarStyle { return self.child; }
@end

UIViewController *VGWrapRTL(UIViewController *vc) { return [[VGRTL alloc] initWithChild:vc]; }

@interface AppDelegate : UIResponder <UIApplicationDelegate, UNUserNotificationCenterDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) UIView *cover;
@property (nonatomic, strong) UINavigationController *nav;
@property (nonatomic) BOOL needsAuth, authing;
@end

// تقرير الانهيار: يُحفظ السبب ويظهر عند الفتح التالي
static NSString *crashPath(void) { return [NSTemporaryDirectory() stringByAppendingPathComponent:@"../Library/vg_crash.txt"]; }
static void onCrash(NSException *e) {
    NSString *t = [NSString stringWithFormat:@"%@\n%@\n%@", e.name, e.reason, [e.callStackSymbols componentsJoinedByString:@"\n"]];
    [t writeToFile:crashPath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

@implementation AppDelegate
- (BOOL)application:(UIApplication *)app willFinishLaunchingWithOptions:(NSDictionary *)opts { return YES; }
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    UNUserNotificationCenter.currentNotificationCenter.delegate = self;
    // اللغة: العربية افتراضياً حتى لو كان نظام الجهاز بالإنجليزي، ويمكن تغييرها من داخل التطبيق
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback error:nil];
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.tintColor = VGInk;
    NSSetUncaughtExceptionHandler(onCrash);
    UINavigationController *nav = [[VGNav alloc] initWithRootViewController:[BrowserVC new]];
    self.nav = nav;
    self.window.rootViewController = [[VGRTL alloc] initWithChild:nav];
    [self.window makeKeyAndVisible];
#if TARGET_OS_MACCATALYST
    // الماك: بدون عنوان النافذة وشريطها حتى يبدأ شريط الصفحات من الأعلى مثل كروم
    UIWindowScene *sc = self.window.windowScene;
    sc.titlebar.titleVisibility = UITitlebarTitleVisibilityHidden;
    sc.titlebar.toolbar = nil;
    sc.sizeRestrictions.minimumSize = CGSizeMake(820, 560);
#endif
    if (VGLockOn()) { self.needsAuth = YES; [self showCover]; }
    NSString *crash = [NSString stringWithContentsOfFile:crashPath() encoding:NSUTF8StringEncoding error:nil];
    if (crash.length) {
        [NSFileManager.defaultManager removeItemAtPath:crashPath() error:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"التطبيق انغلق فجأة آخر مرة") message:[L(@"انسخ هذا وأرسله لي حتى أصلحه:\n\n") stringByAppendingString:[crash substringToIndex:MIN(crash.length, 900)]] preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:L(@"نسخ") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { UIPasteboard.generalPasteboard.string = crash; }]];
            [a addAction:[UIAlertAction actionWithTitle:L(@"إغلاق") style:UIAlertActionStyleCancel handler:nil]];
            UIViewController *top = self.window.rootViewController; while (top.presentedViewController) top = top.presentedViewController;
            [top presentViewController:a animated:YES completion:nil];
        });
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [Downloader.shared resumeInterrupted]; });
    return YES;
}
- (void)applicationDidEnterBackground:(UIApplication *)app {
    [Downloader.shared appDidEnterBackground];
    if (VGLockOn()) self.needsAuth = YES;
}
// غطاء يخفي المحتوى في شاشة التطبيقات المفتوحة، ويقفل التطبيق إذا كان القفل مفعّلاً
- (BOOL)shouldHide {
    BrowserVC *b = (BrowserVC *)self.nav.viewControllers.firstObject;
    return VGLockOn() || [NSUserDefaults.standardUserDefaults boolForKey:@"vg_blur"] || ([b isKindOfClass:BrowserVC.class] && [b currentIsPrivate]);
}
- (void)showCover {
    if (self.cover) return;
    UIVisualEffectView *v = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    v.frame = self.window.bounds;
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:VGLockOn() ? @"lock.fill" : @"eye.slash.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:44]]];
    icon.tintColor = UIColor.secondaryLabelColor;
    icon.center = CGPointMake(v.bounds.size.width / 2, v.bounds.size.height / 2 - 30);
    icon.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [v.contentView addSubview:icon];
    if (VGLockOn()) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:L(@"فتح القفل") forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
        b.frame = CGRectMake(0, 0, 200, 50);
        b.center = CGPointMake(v.bounds.size.width / 2, v.bounds.size.height / 2 + 40);
        b.autoresizingMask = icon.autoresizingMask;
        [b addTarget:self action:@selector(authenticate) forControlEvents:UIControlEventTouchUpInside];
        [v.contentView addSubview:b];
    }
    [self.window addSubview:v];
    self.cover = v;
}
- (void)hideCover { [self.cover removeFromSuperview]; self.cover = nil; }
- (void)applicationWillResignActive:(UIApplication *)app { if ([self shouldHide] && !self.authing) [self showCover]; }
- (void)applicationDidBecomeActive:(UIApplication *)app {
    if (self.needsAuth && VGLockOn()) { [self showCover]; [self authenticate]; }
    else if (!self.authing) [self hideCover];
}
- (void)authenticate {
    if (self.authing) return;
    LAContext *ctx = [LAContext new];
    if (![ctx canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:nil]) { self.needsAuth = NO; [self hideCover]; return; }
    self.authing = YES;
    [ctx evaluatePolicy:LAPolicyDeviceOwnerAuthentication localizedReason:L(@"افتح محمّل الفيديو") reply:^(BOOL ok, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.authing = NO;
            if (ok) { self.needsAuth = NO; [self hideCover]; }
        });
    }];
}
- (void)applicationWillTerminate:(UIApplication *)app { [Downloader.shared appDidEnterBackground]; }
- (void)userNotificationCenter:(UNUserNotificationCenter *)c willPresentNotification:(UNNotification *)n withCompletionHandler:(void (^)(UNNotificationPresentationOptions))done {
    done(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionSound);
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        // أول تشغيل: العربية هي لغة التطبيق
        NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
        // إصلاح: إزالة فرض اللغة من الإصدارات السابقة حتى تعمل قوائم النظام بلغة الجهاز
        if ([d objectForKey:@"AppleLanguages"]) { [d removeObjectForKey:@"AppleLanguages"]; [d synchronize]; }
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class));
    }
}
