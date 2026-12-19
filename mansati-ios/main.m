#import "MN.h"
#import <UserNotifications/UserNotifications.h>
#import <BackgroundTasks/BackgroundTasks.h>

static void crashHandler(NSException *e) {
    NSString *s = [NSString stringWithFormat:@"%@\n%@\n%@", e.name, e.reason, [[e.callStackSymbols subarrayWithRange:NSMakeRange(0, MIN(12, e.callStackSymbols.count))] componentsJoinedByString:@"\n"]];
    [NSUserDefaults.standardUserDefaults setObject:s forKey:@"mn_crash"];
    [NSUserDefaults.standardUserDefaults synchronize];
}

static NSString *const kRefreshTask = @"com.abdelaziz.mansati.refresh";

@interface MNNav : UINavigationController
@end
@implementation MNNav
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleDefault; }   // يتبع النهار والليل
@end

@interface MNTabs : UITabBarController
@end
@implementation MNTabs
- (void)traitCollectionDidChange:(UITraitCollection *)prev {
    [super traitCollectionDidChange:prev];
    // وضع «حسب الجوال»: الجوال تحوّل بين النهار والليل
    if (MNThemeMode() == 0 && prev && prev.userInterfaceStyle != self.traitCollection.userInterfaceStyle)
        dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:MNThemeChanged object:@"system"]; });
}
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad ? UIInterfaceOrientationMaskAll : UIInterfaceOrientationMaskAllButUpsideDown; }
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate, UNUserNotificationCenterDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation AppDelegate

static MNNav *wrap(UIViewController *vc, NSString *title, NSString *icon, NSString *iconOn) {
    vc.title = title;
    MNNav *n = [[MNNav alloc] initWithRootViewController:vc];
    n.navigationBar.prefersLargeTitles = YES;
    // أيقونات بخط أرفع
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightRegular];
    n.tabBarItem = [[UITabBarItem alloc] initWithTitle:title image:[UIImage systemImageNamed:icon withConfiguration:cfg] selectedImage:[UIImage systemImageNamed:iconOn withConfiguration:cfg]];
    return n;
}

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    [self buildRoot:0];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(themeChanged) name:MNThemeChanged object:nil];
    [self.window makeKeyAndVisible];

    UNUserNotificationCenter.currentNotificationCenter.delegate = self;
    [BGTaskScheduler.sharedScheduler registerForTaskWithIdentifier:kRefreshTask usingQueue:nil launchHandler:^(BGTask *task) {
        [self schedule];
        __block BOOL finished = NO;
        __weak BGTask *weakTask = task;
        task.expirationHandler = ^{ if (!finished) { finished = YES; [weakTask setTaskCompletedWithSuccess:NO]; } };
        dispatch_async(dispatch_get_main_queue(), ^{
            [MNAPI.shared loadPackages:^(NSString *e) {
                [MNAPI.shared checkUpdates:^(NSInteger found) { if (!finished) { finished = YES; [task setTaskCompletedWithSuccess:YES]; } }];
            }];
        });
    }];
    [self schedule];
    [MNRatings refreshIfNeeded];   // تقييمات آي إم دي بي الرسمية
    [MNStore.shared repairFutureSeen];
    NSSetUncaughtExceptionHandler(&crashHandler);
    MNWidgetStart();
    NSString *crash = [NSUserDefaults.standardUserDefaults stringForKey:@"mn_crash"];
    if (crash) {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"mn_crash"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"توقف التطبيق في المرة السابقة" message:@"انسخ تفاصيل الخطأ وأرسلها لمن بنى التطبيق ليصلحه." preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"نسخ التفاصيل" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { UIPasteboard.generalPasteboard.string = crash; }]];
            [a addAction:[UIAlertAction actionWithTitle:@"تجاهل" style:UIAlertActionStyleCancel handler:nil]];
            [self.window.rootViewController presentViewController:a animated:YES completion:nil];
        });
    }
    return YES;
}

// 4.0: ثيم نهار/ليل — نعيد بناء الواجهة كاملة حتى تأخذ كل الألوان الوضع الجديد
- (void)buildRoot:(NSInteger)tab {
    NSInteger m = MNThemeMode();
    self.window.overrideUserInterfaceStyle = m == 1 ? UIUserInterfaceStyleDark : m == 2 ? UIUserInterfaceStyleLight : UIUserInterfaceStyleUnspecified;
    UIUserInterfaceStyle st = m == 1 ? UIUserInterfaceStyleDark : m == 2 ? UIUserInterfaceStyleLight : UIScreen.mainScreen.traitCollection.userInterfaceStyle;
    UITraitCollection.currentTraitCollection = [UITraitCollection traitCollectionWithUserInterfaceStyle:st];   // ألوان الطبقات تُحسب بالوضع الصحيح
    self.window.tintColor = MNAccent;
    UINavigationBarAppearance *nb = [UINavigationBarAppearance new];
    [nb configureWithOpaqueBackground];
    nb.backgroundColor = MNBg; nb.shadowColor = UIColor.clearColor;
    nb.titleTextAttributes = @{NSForegroundColorAttributeName: MNText, NSFontAttributeName: MNFont(17, UIFontWeightBold)};
    nb.largeTitleTextAttributes = @{NSForegroundColorAttributeName: MNText, NSFontAttributeName: MNFont(32, UIFontWeightHeavy)};
    UINavigationBar.appearance.standardAppearance = nb;
    UINavigationBar.appearance.scrollEdgeAppearance = nb;
    UINavigationBar.appearance.compactAppearance = nb;
    UITabBarAppearance *tb = [UITabBarAppearance new];
    [tb configureWithOpaqueBackground];
    tb.backgroundColor = MNTabBg;
    tb.shadowColor = [MNDim colorWithAlphaComponent:0.15];
    for (UITabBarItemAppearance *ia in @[tb.stackedLayoutAppearance, tb.inlineLayoutAppearance, tb.compactInlineLayoutAppearance]) {
        ia.normal.iconColor = MNDim; ia.normal.titleTextAttributes = @{NSForegroundColorAttributeName: MNDim, NSFontAttributeName: MNFont(10, UIFontWeightMedium)};
        ia.selected.iconColor = MNAccent; ia.selected.titleTextAttributes = @{NSForegroundColorAttributeName: MNAccent, NSFontAttributeName: MNFont(10, UIFontWeightSemibold)};
    }
    UITabBar.appearance.standardAppearance = tb;
    if (@available(iOS 15.0, *)) UITabBar.appearance.scrollEdgeAppearance = tb;

    MNTabs *tabs = [MNTabs new];
    tabs.viewControllers = @[
        wrap([MNHomeVC new], @"الرئيسية", @"house", @"house.fill"),
        wrap([MNDiscoverVC new], @"اكتشف", @"magnifyingglass", @"magnifyingglass"),
        wrap([MNListVC new], @"قائمتي", @"bookmark", @"bookmark.fill"),
        wrap([MNSettingsVC new], @"الإعدادات", @"gearshape", @"gearshape.fill"),
    ];
    tabs.selectedIndex = tab;
    self.window.rootViewController = MNRTL(tabs);
}
- (void)themeChanged {
    MNTabs *old = (MNTabs *)[(id)self.window.rootViewController childViewControllers].firstObject;
    NSInteger tab = [old isKindOfClass:MNTabs.class] ? old.selectedIndex : 3;
    [UIView transitionWithView:self.window duration:0.3 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{ [self buildRoot:tab]; } completion:nil];
}

- (void)schedule {
    BGAppRefreshTaskRequest *r = [[BGAppRefreshTaskRequest alloc] initWithIdentifier:kRefreshTask];
    r.earliestBeginDate = [NSDate dateWithTimeIntervalSinceNow:3 * 3600];
    [BGTaskScheduler.sharedScheduler submitTaskRequest:r error:nil];
}

// عند فتح التطبيق: نفحص الجديد إذا مرّت 6 ساعات على آخر فحص
- (void)applicationDidBecomeActive:(UIApplication *)app {
    [MNCloud.shared pullMerge:NO done:nil];
    [MNRatings refreshIfNeeded];
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    double last = [d doubleForKey:@"mn_lastcheck"];
    // 3.3: فحص فوري مرة واحدة حتى تصل تواريخ صدور الأفلام لقسم «قريباً»
    if (![d boolForKey:@"mn_v33check"]) { [d setBool:YES forKey:@"mn_v33check"]; last = 0; }
    if (NSDate.date.timeIntervalSince1970 - last > 6 * 3600) {
        [d setDouble:NSDate.date.timeIntervalSince1970 forKey:@"mn_lastcheck"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ if (![MNMigrate needed]) [MNAPI.shared checkUpdates:nil]; });
    }
    app.applicationIconBadgeNumber = 0;
    MNWidgetApplyPending(); MNWidgetSave();
}
- (void)applicationDidEnterBackground:(UIApplication *)app { [self schedule]; [MNStore.shared backupNow]; MNWidgetSave(); }

- (void)userNotificationCenter:(UNUserNotificationCenter *)c willPresentNotification:(UNNotification *)n withCompletionHandler:(void (^)(UNNotificationPresentationOptions))done {
    if (@available(iOS 14.0, *)) done(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionSound);
    else done(UNNotificationPresentationOptionAlert | UNNotificationPresentationOptionSound);
}
// 3.9: الضغط على مسلسل في الودجت يفتح صفحته
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary *)o {
    if (![url.scheme isEqualToString:@"mansati"]) return NO;
    NSString *jwid = nil;
    for (NSURLQueryItem *q in [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO].queryItems) if ([q.name isEqualToString:@"id"]) jwid = q.value;
    MNWidgetApplyPending();
    MNTabs *tabs = (MNTabs *)[(id)self.window.rootViewController childViewControllers].firstObject;
    if (![tabs isKindOfClass:MNTabs.class]) return YES;
    tabs.selectedIndex = 2;
    UINavigationController *n = tabs.viewControllers[2];
    [n popToRootViewControllerAnimated:NO];
    if (jwid.length) {
        MNTitle *t = nil;
        for (MNTitle *x in [[MNStore.shared list:NO] arrayByAddingObjectsFromArray:[MNStore.shared list:YES]]) if ([x.jwid isEqualToString:jwid]) { t = x; break; }
        if (!t) { t = [MNTitle new]; t.jwid = jwid; t.kind = [jwid hasPrefix:@"s:"] ? @"SHOW" : @"MOVIE"; }
        [n pushViewController:[[MNDetailVC alloc] initWithTitle:t] animated:NO];
    }
    return YES;
}

// الضغط على التنبيه يفتح صفحة العمل
- (void)userNotificationCenter:(UNUserNotificationCenter *)c didReceiveNotificationResponse:(UNNotificationResponse *)r withCompletionHandler:(void (^)(void))done {
    NSString *jwid = r.notification.request.content.userInfo[@"jwid"];
    MNTabs *tabs = (MNTabs *)[(id)self.window.rootViewController childViewControllers].firstObject;
    if (jwid && [tabs isKindOfClass:MNTabs.class]) {
        MNTitle *t = nil;
        for (MNTitle *x in [MNStore.shared list:NO]) if ([x.jwid isEqualToString:jwid]) t = x;
        if (t) {
            tabs.selectedIndex = 2;
            UINavigationController *n = tabs.viewControllers[2];
            [n popToRootViewControllerAnimated:NO];
            [n pushViewController:[[MNDetailVC alloc] initWithTitle:t] animated:YES];
        }
    }
    done();
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class));
    }
}
