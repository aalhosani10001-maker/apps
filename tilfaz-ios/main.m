#import "TV.h"
#import <CommonCrypto/CommonDigest.h>

BOOL TVIsArabic(void) {
    NSString *l = [NSUserDefaults.standardUserDefaults stringForKey:@"app_lang"];
    return !l || [l isEqualToString:@"ar"];
}
// النصوص: المفتاح عربي، والإنجليزي من ملف الترجمة، بدون تغيير لغة النظام
NSString *TVLocalized(NSString *s) {
    if (TVIsArabic()) return s;
    static NSBundle *en; static dispatch_once_t o;
    dispatch_once(&o, ^{ en = [NSBundle bundleWithPath:[NSBundle.mainBundle pathForResource:@"en" ofType:@"lproj"]]; });
    return en ? [en localizedStringForKey:s value:s table:nil] : s;
}
NSString *TVNum(double v, int decimals) {
    NSNumberFormatter *f = [NSNumberFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:TVIsArabic() ? @"ar-EG" : @"en-US"];
    f.numberStyle = NSNumberFormatterDecimalStyle;
    f.usesGroupingSeparator = YES;
    f.minimumFractionDigits = decimals; f.maximumFractionDigits = decimals;
    return [f stringFromNumber:@(v)];
}
static NSString *arDigits(NSString *r) {
    if (!TVIsArabic()) return r;
    NSMutableString *o = [NSMutableString string];
    for (NSUInteger i = 0; i < r.length; i++) {
        unichar c = [r characterAtIndex:i];
        if (c >= '0' && c <= '9') c = 0x0660 + (c - '0');
        [o appendFormat:@"%C", c];
    }
    return o;
}
NSString *TVTime(double s) {
    if (isnan(s) || s < 0) s = 0;
    long t = (long)s, h = t / 3600, m = (t % 3600) / 60, x = t % 60;
    return arDigits(h ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", h, m, x] : [NSString stringWithFormat:@"%ld:%02ld", m, x]);
}
NSString *TVCount(NSInteger n, NSString *unit) {
    if (!TVIsArabic()) {
        NSDictionary *en = @{@"channel": @[@"channel", @"channels"], @"movie": @[@"movie", @"movies"], @"series": @[@"series", @"series"],
                             @"season": @[@"season", @"seasons"], @"day": @[@"day", @"days"], @"episode": @[@"episode", @"episodes"]};
        NSArray *f = en[unit] ?: @[unit, unit];
        return [NSString stringWithFormat:@"%@ %@", TVNum(n, 0), n == 1 ? f[0] : f[1]];
    }
    // واحد، اثنان، جمع ٣-١٠، تمييز منصوب ١١-٩٩، مفرد مجرور للمئات
    NSDictionary *ar = @{
        @"channel": @[@"قناة واحدة", @"قناتان", @"قنوات", @"قناة", @"قناة"],
        @"movie":   @[@"فيلم واحد", @"فيلمان", @"أفلام", @"فيلماً", @"فيلم"],
        @"series":  @[@"مسلسل واحد", @"مسلسلان", @"مسلسلات", @"مسلسلاً", @"مسلسل"],
        @"season":  @[@"موسم واحد", @"موسمان", @"مواسم", @"موسماً", @"موسم"],
        @"day":     @[@"يوم واحد", @"يومان", @"أيام", @"يوماً", @"يوم"],
        @"episode": @[@"حلقة واحدة", @"حلقتان", @"حلقات", @"حلقة", @"حلقة"]};
    NSArray *f = ar[unit];
    if (!f) return TVNum(n, 0);
    if (n == 1) return f[0];
    if (n == 2) return f[1];
    NSInteger r = n % 100;
    NSString *w = (r >= 3 && r <= 10) ? f[2] : (r >= 11 && r <= 99) ? f[3] : f[4];
    return [NSString stringWithFormat:@"%@ %@", TVNum(n, 0), w];
}

NSString *TVClock(NSDate *d) {
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:TVIsArabic() ? @"ar-AE" : @"en-US"];
    f.dateFormat = TVIsArabic() ? @"h:mm a" : @"h:mm a";
    return [f stringFromDate:d];
}
NSString *TVMD5(NSString *s) {
    const char *c = s.UTF8String ?: ""; unsigned char r[CC_MD5_DIGEST_LENGTH];
    CC_MD5(c, (CC_LONG)strlen(c), r);
    NSMutableString *o = [NSMutableString string];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) [o appendFormat:@"%02x", r[i]];
    return o;
}
UIAlertController *TVAlert(NSString *title, NSString *msg) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حسناً") style:UIAlertActionStyleCancel handler:nil]];
    return a;
}
void TVSheet(UIViewController *vc, UIAlertController *a, id src) {
    if ([src isKindOfClass:UIBarButtonItem.class]) a.popoverPresentationController.barButtonItem = src;
    else if ([src isKindOfClass:UIView.class]) { a.popoverPresentationController.sourceView = src; a.popoverPresentationController.sourceRect = [src bounds]; }
    else { a.popoverPresentationController.sourceView = vc.view; a.popoverPresentationController.sourceRect = CGRectMake(vc.view.bounds.size.width / 2, vc.view.bounds.size.height / 2, 1, 1); a.popoverPresentationController.permittedArrowDirections = 0; }
    [vc presentViewController:a animated:YES completion:nil];
}

#pragma mark - تحميل الشعارات والصور مع حفظها

static NSCache *logoCache(void) { static NSCache *c; static dispatch_once_t o; dispatch_once(&o, ^{ c = [NSCache new]; c.countLimit = 600; }); return c; }
static NSURLSession *imgSession(void) {
    static NSURLSession *s; static dispatch_once_t o;
    dispatch_once(&o, ^{ NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration; c.timeoutIntervalForRequest = 15; c.HTTPMaximumConnectionsPerHost = 6; s = [NSURLSession sessionWithConfiguration:c]; });
    return s;
}
static UIImage *placeholder(NSString *text) {
    NSString *t = text.length ? [[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] substringToIndex:MIN(2, text.length)] : @"TV";
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(120, 120)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [TVCard2 setFill]; UIRectFill(CGRectMake(0, 0, 120, 120));
        NSDictionary *at = @{NSFontAttributeName: [UIFont systemFontOfSize:40 weight:UIFontWeightBold], NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.55]};
        CGSize s = [t.uppercaseString sizeWithAttributes:at];
        [t.uppercaseString drawAtPoint:CGPointMake((120 - s.width) / 2, (120 - s.height) / 2) withAttributes:at];
    }];
}
void TVLogo(UIImageView *iv, NSString *url, NSString *text) {
    iv.accessibilityIdentifier = url;
    if (!url.length || ![url hasPrefix:@"http"]) { iv.image = placeholder(text); return; }
    UIImage *c = [logoCache() objectForKey:url];
    if (c) { iv.image = c; return; }
    iv.image = placeholder(text);
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"logos"];
    NSString *file = [dir stringByAppendingPathComponent:TVMD5(url)];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        UIImage *img = [UIImage imageWithContentsOfFile:file];
        if (img) {
            img = [img imageByPreparingForDisplay] ?: img;
            [logoCache() setObject:img forKey:url];
            dispatch_async(dispatch_get_main_queue(), ^{ if ([iv.accessibilityIdentifier isEqualToString:url]) iv.image = img; });
            return;
        }
        [[imgSession() dataTaskWithURL:[NSURL URLWithString:url] completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
            UIImage *im = d ? [UIImage imageWithData:d] : nil;
            if (!im) return;
            if (im.size.width > 500) im = [im imageByPreparingThumbnailOfSize:CGSizeMake(500, 500 * im.size.height / im.size.width)] ?: im;
            [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
            [d writeToFile:file atomically:YES];
            [logoCache() setObject:im forKey:url];
            dispatch_async(dispatch_get_main_queue(), ^{ if ([iv.accessibilityIdentifier isEqualToString:url]) iv.image = im; });
        }] resume];
    });
}

#pragma mark - الواجهة الرئيسية

@interface TVNav : UINavigationController
@end
@implementation TVNav
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
@end

@interface TVTabs : UITabBarController
@end
@implementation TVTabs
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation AppDelegate

static TVNav *wrap(UIViewController *vc, NSString *title, NSString *icon) {
    vc.title = title;
    TVNav *n = [[TVNav alloc] initWithRootViewController:vc];
    n.navigationBar.prefersLargeTitles = YES;
    n.tabBarItem = [[UITabBarItem alloc] initWithTitle:title image:[UIImage systemImageNamed:icon] selectedImage:[UIImage systemImageNamed:[icon stringByAppendingString:@".fill"]] ?: [UIImage systemImageNamed:icon]];
    return n;
}

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    if (TVIsArabic()) {
        [[UIView appearanceWhenContainedInInstancesOfClasses:@[TVTabs.class]] setSemanticContentAttribute:UISemanticContentAttributeForceRightToLeft];
    }
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeMoviePlayback options:0 error:nil];
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.tintColor = TVAccent;
    self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    UINavigationBarAppearance *nb = [UINavigationBarAppearance new];
    [nb configureWithOpaqueBackground];
    nb.backgroundColor = TVBg; nb.shadowColor = UIColor.clearColor;
    nb.titleTextAttributes = @{NSForegroundColorAttributeName: UIColor.whiteColor};
    nb.largeTitleTextAttributes = @{NSForegroundColorAttributeName: UIColor.whiteColor};
    UINavigationBar.appearance.standardAppearance = nb;
    UINavigationBar.appearance.scrollEdgeAppearance = nb;
    UINavigationBar.appearance.compactAppearance = nb;
    UITabBarAppearance *tb = [UITabBarAppearance new];
    [tb configureWithOpaqueBackground];
    tb.backgroundColor = [UIColor colorWithRed:0.07 green:0.075 blue:0.10 alpha:1];
    UITabBar.appearance.standardAppearance = tb;
    if (@available(iOS 15.0, *)) UITabBar.appearance.scrollEdgeAppearance = tb;

    TVTabs *tabs = [TVTabs new];
    tabs.viewControllers = @[
        wrap([[TVBrowseVC alloc] initWithKind:TVKindLive favorites:NO], L(@"البث المباشر"), @"tv"),
        wrap([[TVBrowseVC alloc] initWithKind:TVKindMovie favorites:NO], L(@"الأفلام"), @"film"),
        wrap([[TVBrowseVC alloc] initWithKind:TVKindSeries favorites:NO], L(@"المسلسلات"), @"play.rectangle.on.rectangle"),
        wrap([[TVBrowseVC alloc] initWithKind:TVKindLive favorites:YES], L(@"المفضلة"), @"star"),
        wrap([TVPlaylistsVC new], L(@"الإعدادات"), @"gearshape"),
    ];
    self.window.rootViewController = tabs;
    [self.window makeKeyAndVisible];
    [TVStore.shared reload:NO];
    return YES;
}

// فتح ملف قائمة من تطبيق آخر
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary *)options {
    if (url.isFileURL) [TVStore.shared importFile:url name:url.lastPathComponent.stringByDeletingPathExtension];
    return YES;
}

- (UIInterfaceOrientationMask)application:(UIApplication *)app supportedInterfaceOrientationsForWindow:(UIWindow *)w { return UIInterfaceOrientationMaskAll; }
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
        // إصلاح: إزالة فرض اللغة من الإصدارات السابقة حتى تعمل قوائم النظام بلغة الجهاز
        if ([d objectForKey:@"AppleLanguages"]) { [d removeObjectForKey:@"AppleLanguages"]; [d synchronize]; }
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class));
    }
}
