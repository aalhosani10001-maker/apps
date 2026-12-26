#import "CN.h"
#import <CommonCrypto/CommonDigest.h>
#import <QuartzCore/QuartzCore.h>

BOOL CNIsArabic(void) {
    NSString *l = [NSUserDefaults.standardUserDefaults stringForKey:@"app_lang"];
    return !l || [l isEqualToString:@"ar"];
}
// النصوص: المفتاح عربي، والإنجليزي من ملف الترجمة، بدون تغيير لغة النظام
NSString *CNLocalized(NSString *s) {
    if (CNIsArabic()) return s;
    static NSBundle *en; static dispatch_once_t o;
    dispatch_once(&o, ^{ en = [NSBundle bundleWithPath:[NSBundle.mainBundle pathForResource:@"en" ofType:@"lproj"]]; });
    return en ? [en localizedStringForKey:s value:s table:nil] : s;
}
NSString *CNNum(double v, int decimals) {
    NSNumberFormatter *f = [NSNumberFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en-US"];   // أرقام إنجليزية 0-9 دائماً
    f.numberStyle = NSNumberFormatterDecimalStyle;
    f.usesGroupingSeparator = NO;
    f.minimumFractionDigits = decimals; f.maximumFractionDigits = decimals;
    return [f stringFromNumber:@(v)];
}
NSString *CNSize(double b) {
    if (b <= 0) return @"";
    if (b < 1073741824) return [NSString stringWithFormat:L(@"%@ م.ب"), CNNum(b / 1048576, b < 104857600 ? 1 : 0)];
    return [NSString stringWithFormat:L(@"%@ ج.ب"), CNNum(b / 1073741824, 2)];
}
NSString *CNTime(double s) {
    if (isnan(s) || s < 0) s = 0;
    long t = (long)s, h = t / 3600, m = (t % 3600) / 60, x = t % 60;
    NSString *r = h ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", h, m, x] : [NSString stringWithFormat:@"%ld:%02ld", m, x];
    return r;   // أرقام إنجليزية 0-9 دائماً
}
NSString *CNVault(void) {
    NSString *p = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"vault"];
    [NSFileManager.defaultManager createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil];
    return p;
}
NSString *CNDocs(void) { return NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject; }
NSString *CNSupport(void) {
    NSString *p = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"Cinema"];
    [NSFileManager.defaultManager createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil];
    return p;
}
NSString *CNMD5(NSString *s) {
    const char *c = s.UTF8String; unsigned char r[CC_MD5_DIGEST_LENGTH];
    CC_MD5(c, (CC_LONG)strlen(c), r);
    NSMutableString *o = [NSMutableString string];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) [o appendFormat:@"%02x", r[i]];
    return o;
}
UIAlertController *CNAlert(NSString *title, NSString *msg) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حسناً") style:UIAlertActionStyleCancel handler:nil]];
    return a;
}

@interface CNNav : UINavigationController
@end
@implementation CNNav
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
- (UIViewController *)childViewControllerForStatusBarHidden { return self.topViewController; }
- (UIViewController *)childViewControllerForHomeIndicatorAutoHidden { return self.topViewController; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return self.topViewController.supportedInterfaceOrientations; }
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) dispatch_source_t watchdog;
@end

@implementation AppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    if (CNIsArabic()) {
        [[UIView appearanceWhenContainedInInstancesOfClasses:@[CNNav.class]] setSemanticContentAttribute:UISemanticContentAttributeForceRightToLeft];
        [[UIView appearanceWhenContainedInInstancesOfClasses:@[CNSubsVC.class]] setSemanticContentAttribute:UISemanticContentAttributeForceRightToLeft];
    }
    CNRegisterFonts();
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeMoviePlayback options:0 error:nil];
    [AVAudioSession.sharedInstance setActive:YES error:nil];
    CNLog(@"launch %@", [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]);
    // مراقب: يسجّل إذا تعطّل الخيط الرئيسي (التطبيق لا يستجيب) أكثر من ثانية ونصف
    static CFTimeInterval lastBeat = 0;
    lastBeat = CACurrentMediaTime();
    dispatch_source_t wd = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
    dispatch_source_set_timer(wd, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), NSEC_PER_SEC / 2, NSEC_PER_SEC / 10);
    dispatch_source_set_event_handler(wd, ^{
        CFTimeInterval lag = CACurrentMediaTime() - lastBeat;
        if (lag > 1.5) CNLog(@"main thread stalled %.1fs", lag);
        dispatch_async(dispatch_get_main_queue(), ^{ lastBeat = CACurrentMediaTime(); });
    });
    dispatch_resume(wd);
    self.watchdog = wd;
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.tintColor = CNAccent;
    self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    UINavigationBarAppearance *nb = [UINavigationBarAppearance new];
    [nb configureWithOpaqueBackground];
    nb.backgroundColor = CNBg;
    nb.titleTextAttributes = @{NSForegroundColorAttributeName: UIColor.whiteColor, NSFontAttributeName: CNFont(17, UIFontWeightBold)};
    nb.largeTitleTextAttributes = @{NSForegroundColorAttributeName: UIColor.whiteColor, NSFontAttributeName: CNFont(32, UIFontWeightBold)};
    nb.shadowColor = UIColor.clearColor;
    UINavigationBar.appearance.standardAppearance = nb;
    UINavigationBar.appearance.scrollEdgeAppearance = nb;
    CNNav *nav = [[CNNav alloc] initWithRootViewController:[CNLibraryVC new]];
    nav.navigationBar.prefersLargeTitles = YES;
    self.window.rootViewController = nav;
    [self.window makeKeyAndVisible];
    [CNStore.shared reload];
    // إكمال معلومات الأفلام القديمة (الشعار والإعلانات والتفاصيل) بهدوء بعد الفتح
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [CNMeta.shared refreshAll]; });
    return YES;
}

// فتح ملف من تطبيق آخر (مشاركة ← محمّل)
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary *)options {
    if (url.isFileURL) {
        BOOL inPlace = [options[UIApplicationOpenURLOptionsOpenInPlaceKey] boolValue];
        [CNStore.shared importURLs:@[url] copy:!inPlace];
    } else {
        [CNStore.shared addRemote:url.absoluteString];
    }
    return YES;
}

- (UIInterfaceOrientationMask)application:(UIApplication *)app supportedInterfaceOrientationsForWindow:(UIWindow *)w {
    return UIInterfaceOrientationMaskAll;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
        // إصلاح: إزالة فرض اللغة من الإصدارات السابقة حتى تعمل قوائم النظام بلغة الجهاز
        if ([d objectForKey:@"AppleLanguages"]) { [d removeObjectForKey:@"AppleLanguages"]; [d synchronize]; }
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class));
    }
}
