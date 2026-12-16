// سوّاق — غلاف أصلي: يعرض اللعبة من داخل الحزمة، يحفظ التقدّم، الاهتزاز، وإمالة الجهاز
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMotion/CoreMotion.h>

static NSString *StatePath(void) {
  return [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"state.json"];
}

@interface Scheme : NSObject <WKURLSchemeHandler>
@end
@implementation Scheme
- (void)webView:(WKWebView *)w startURLSchemeTask:(id<WKURLSchemeTask>)task {
  NSString *path = task.request.URL.path; if (path.length <= 1) path = @"/index.html";
  NSString *root = [[NSBundle mainBundle].resourcePath stringByAppendingPathComponent:@"web"];
  NSData *data = [NSData dataWithContentsOfFile:[root stringByAppendingPathComponent:[path stringByReplacingOccurrencesOfString:@".." withString:@""]]];
  if (!data) { [task didFailWithError:[NSError errorWithDomain:@"sawwaq" code:404 userInfo:nil]]; return; }
  NSHTTPURLResponse *r = [[NSHTTPURLResponse alloc] initWithURL:task.request.URL statusCode:200 HTTPVersion:@"HTTP/1.1"
    headerFields:@{ @"Content-Type": [path hasSuffix:@".mp3"] ? @"audio/mpeg" : @"text/html; charset=utf-8", @"Content-Length": [@(data.length) stringValue], @"Cache-Control": @"no-cache" }];
  [task didReceiveResponse:r]; [task didReceiveData:data]; [task didFinish];
}
- (void)webView:(WKWebView *)w stopURLSchemeTask:(id<WKURLSchemeTask>)task {}
@end

@interface GameVC : UIViewController <WKScriptMessageHandler, WKNavigationDelegate>
@property (nonatomic, strong) WKWebView *web;
@property (nonatomic, strong) CMMotionManager *motion;
@property (nonatomic, strong) NSArray<UIImpactFeedbackGenerator *> *taps;
@end

@implementation GameVC
- (void)viewDidLoad {
  [super viewDidLoad];
  UIColor *bg = [UIColor colorWithRed:0.102 green:0.141 blue:0.188 alpha:1];
  self.view.backgroundColor = bg;
  [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:nil]; // يسمع الصوت حتى مع زر الصامت
  self.taps = @[ [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight], [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium], [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy] ];
  WKWebViewConfiguration *c = [WKWebViewConfiguration new];
  [c setURLSchemeHandler:[Scheme new] forURLScheme:@"sawwaq"];
  c.allowsInlineMediaPlayback = YES; c.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
  [c.userContentController addUserScript:[self stateScript]];
  [c.userContentController addScriptMessageHandler:self name:@"native"];
  self.web = [[WKWebView alloc] initWithFrame:self.view.bounds configuration:c];
  self.web.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  self.web.opaque = NO; self.web.backgroundColor = bg; self.web.navigationDelegate = self;
  self.web.scrollView.scrollEnabled = NO; self.web.scrollView.bounces = NO;
  self.web.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
  [self.view addSubview:self.web];
  [self open];
}
- (WKUserScript *)stateScript {
  NSString *state = [NSString stringWithContentsOfFile:StatePath() encoding:NSUTF8StringEncoding error:nil] ?: @"";
  NSString *j = [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:@[state] options:0 error:nil] encoding:NSUTF8StringEncoding];
  return [[WKUserScript alloc] initWithSource:[NSString stringWithFormat:@"window.__STATE=%@[0]||null;", j] injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES];
}
- (void)open { [self.web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"sawwaq://app/index.html"]]]; }
// لو أغلق النظام الصفحة بسبب الذاكرة تُفتح من جديد بآخر حفظ بدل شاشة فارغة
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)w {
  [w.configuration.userContentController removeAllUserScripts]; [w.configuration.userContentController addUserScript:[self stateScript]]; [self open];
}
- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures { return UIRectEdgeAll; } // حتى لا يخرج من اللعبة وهو يسوق
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }
- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation { return UIInterfaceOrientationLandscapeRight; }

- (void)startTilt {
  if (!self.motion) self.motion = [CMMotionManager new];
  if (!self.motion.deviceMotionAvailable || self.motion.deviceMotionActive) return;
  self.motion.deviceMotionUpdateInterval = 1.0 / 30;
  __weak GameVC *me = self;
  [self.motion startDeviceMotionUpdatesToQueue:NSOperationQueue.mainQueue withHandler:^(CMDeviceMotion *m, NSError *e) {
    GameVC *s = me; if (!s || !m) return;
    UIInterfaceOrientation o = s.view.window.windowScene.interfaceOrientation;
    double y = m.gravity.y, x = m.gravity.x, z = m.gravity.z, sign = (o == UIInterfaceOrientationLandscapeLeft) ? 1 : -1;
    double deg = atan2(y * sign, MAX(0.05, sqrt(x * x + z * z))) * 180 / M_PI;
    [s.web evaluateJavaScript:[NSString stringWithFormat:@"window.__tilt&&__tilt(%.1f)", deg] completionHandler:nil];
  }];
}
- (void)userContentController:(WKUserContentController *)u didReceiveScriptMessage:(WKScriptMessage *)m {
  NSDictionary *b = m.body; if (![b isKindOfClass:NSDictionary.class]) return;
  NSString *cmd = b[@"cmd"];
  if ([cmd isEqual:@"save"] && [b[@"data"] isKindOfClass:NSString.class]) [b[@"data"] writeToFile:StatePath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
  else if ([cmd isEqual:@"haptic"]) { NSInteger p = [b[@"p"] respondsToSelector:@selector(integerValue)] ? [b[@"p"] integerValue] : 0; [self.taps[MAX(0, MIN(2, p))] impactOccurred]; }
  else if ([cmd isEqual:@"tilt"]) { if ([b[@"on"] boolValue]) [self startTilt]; else [self.motion stopDeviceMotionUpdates]; }
}
@end

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
  self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
  self.window.rootViewController = [GameVC new]; [self.window makeKeyAndVisible];
}
- (void)sceneDidBecomeActive:(UIScene *)s { UIApplication.sharedApplication.idleTimerDisabled = YES; } // لا تنطفئ الشاشة أثناء اللعب
- (void)sceneWillResignActive:(UIScene *)s { UIApplication.sharedApplication.idleTimerDisabled = NO; }
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)a didFinishLaunchingWithOptions:(NSDictionary *)o { return YES; }
- (UISceneConfiguration *)application:(UIApplication *)a configurationForConnectingSceneSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
  UISceneConfiguration *c = [[UISceneConfiguration alloc] initWithName:@"Main" sessionRole:s.role]; c.delegateClass = SceneDelegate.class; return c;
}
@end
int main(int argc, char *argv[]) { @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class)); } }
