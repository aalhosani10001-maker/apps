#import <UserNotifications/UserNotifications.h>
#import "VG.h"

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
    f.locale = [NSLocale localeWithLocaleIdentifier:VGIsArabic() ? @"ar-EG" : @"en-US"];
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
NSString *VGDocs(void) {
    return NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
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

@interface AppDelegate : UIResponder <UIApplicationDelegate, UNUserNotificationCenterDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation AppDelegate
- (BOOL)application:(UIApplication *)app willFinishLaunchingWithOptions:(NSDictionary *)opts { return YES; }
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    UNUserNotificationCenter.currentNotificationCenter.delegate = self;
    // اللغة: العربية افتراضياً حتى لو كان نظام الجهاز بالإنجليزي، ويمكن تغييرها من داخل التطبيق
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback error:nil];
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.tintColor = VGAccent;
    UINavigationController *nav = [[VGNav alloc] initWithRootViewController:[BrowserVC new]];
    self.window.rootViewController = [[VGRTL alloc] initWithChild:nav];
    [self.window makeKeyAndVisible];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [Downloader.shared resumeInterrupted]; });
    return YES;
}
- (void)applicationDidEnterBackground:(UIApplication *)app { [Downloader.shared appDidEnterBackground]; }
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
