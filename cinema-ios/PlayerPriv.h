// الواجهة الداخلية للمشغّل، مشتركة بين PlayerVC.m و PlayerMore.m
#import "CN.h"
#import <AVKit/AVKit.h>
#import <mpv/client.h>

@class CNVideoView;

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
// المزايا الإضافية (PlayerMore.m)
@property (nonatomic, strong) NSArray<NSDictionary *> *chapters;   // {title, time}
@property (nonatomic) double introStart, introEnd, creditsStart;
@property (nonatomic, strong) UIButton *skipBtn;
@property (nonatomic, strong) UIView *upNext;
@property (nonatomic, strong) UILabel *upNextCount;
@property (nonatomic, strong) CNItem *nextItem, *pendingNext;
@property (nonatomic) BOOL upNextShown, upNextDismissed, markedWatched, sleepAtEnd, nightMode;
@property (nonatomic) NSInteger upNextLeft;
@property (nonatomic, strong) NSTimer *upNextTimer, *sleepTimer;
@property (nonatomic, strong) NSDate *sleepAt;
@end

@interface CNPlayerVC (Internal)
- (void)command:(NSArray<NSString *> *)args;
- (int)commandRC:(NSArray<NSString *> *)args;
- (void)setProp:(const char *)k string:(NSString *)v;
- (NSString *)getProp:(NSString *)k;
- (void)seekAbs:(double)t;
- (void)flash:(NSString *)t;
- (void)togglePause;
- (void)showControls:(BOOL)show;
- (void)bump;
- (void)close;
- (void)sheet:(UIAlertController *)a from:(UIView *)v;
- (NSArray<NSDictionary *> *)tracks:(NSString *)type;
@end

@interface CNPlayerVC (Extras)
- (void)extrasSetup;          // بعد بناء الواجهة
- (void)extrasFileLoaded;     // الفصول، الحلقة التالية
- (void)extrasTick;           // كل تحديث للوقت
- (BOOL)extrasEnded;          // نهاية الملف: يرجع نعم إذا تولّى تشغيل التالي
- (void)extrasCleanup;
- (void)moreMenu:(UIButton *)b;
@end
