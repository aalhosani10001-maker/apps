#import <UIKit/UIKit.h>

#define RMAccent [UIColor colorWithRed:0.33 green:0.55 blue:1.0 alpha:1]
#define RMBg [UIColor colorWithRed:0.05 green:0.055 blue:0.07 alpha:1]
#define RMCard [UIColor colorWithRed:0.11 green:0.12 blue:0.15 alpha:1]
#define RMCard2 [UIColor colorWithRed:0.16 green:0.17 blue:0.21 alpha:1]
#define RMDim [UIColor colorWithWhite:1 alpha:0.55]
#define RMStateChanged @"RMStateChanged"

UIFont *RMFont(CGFloat s, UIFontWeight w);
NSString *RMNum(NSInteger n);
void RMHaptic(int kind);   // 0 خفيف، 1 متوسط، 2 نجاح
UIAlertController *RMAlert(NSString *title, NSString *msg);

void RMTrace(NSString *msg);
void RMInstallCrashReporter(void);
NSString *RMTakeCrash(void);
NSString *RMLastTrail(void);
id RMClean(id o);

// تلفزيون محفوظ
@interface RMDevice : NSObject
@property (nonatomic, copy) NSString *uid, *name, *ip, *model, *key, *mac, *kind;
- (NSDictionary *)dict;
+ (instancetype)fromDict:(NSDictionary *)d;
@end

@interface RMStore : NSObject
+ (instancetype)shared;
@property (nonatomic, strong, readonly) NSArray<RMDevice *> *devices;
@property (nonatomic, strong) RMDevice *current;
- (void)saveDevice:(RMDevice *)d;
- (void)removeDevice:(RMDevice *)d;
// اختصارات مخصصة لكل تلفزيون
- (NSArray<NSDictionary *> *)presetsFor:(RMDevice *)d;
- (void)setPresets:(NSArray *)p for:(RMDevice *)d;
@end

typedef NS_ENUM(NSInteger, RMConn) { RMConnOff = 0, RMConnConnecting, RMConnPairing, RMConnReady, RMConnFailed };

// اتصال ويب سوكت يدوي (يقبل شهادات التلفزيون)
@interface RMSocket : NSObject
@property (nonatomic, strong, readonly) NSURL *url;
@property (nonatomic, copy) void (^onOpen)(void);
@property (nonatomic, copy) void (^onMessage)(NSString *text);
@property (nonatomic, copy) void (^onClose)(NSString *why);
@property (nonatomic, readonly) BOOL isOpen;
- (instancetype)initWithURL:(NSURL *)url;
- (void)start;
- (void)send:(NSString *)text;
- (void)ping;
- (void)close;
@end

// اتصال تلفزيون إل جي (نظام ويب أو إس)
@interface RMLG : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) RMConn state;
@property (nonatomic, copy, readonly) NSString *error;
@property (nonatomic, strong, readonly) RMDevice *device;
@property (nonatomic, readonly) NSInteger volume;
@property (nonatomic, readonly) BOOL muted;
@property (nonatomic, copy, readonly) NSString *foregroundApp;
@property (nonatomic, strong, readonly) NSArray<NSDictionary *> *apps, *inputs;
@property (nonatomic, strong, readonly) NSDictionary *picture;   // pictureMode, backlight, brightness, contrast, color
@property (nonatomic, copy, readonly) NSString *soundMode;
- (void)connect:(RMDevice *)d;
- (void)disconnect;
- (void)request:(NSString *)uri payload:(NSDictionary *)p done:(void (^)(NSDictionary *res, NSString *err))done;
- (void)button:(NSString *)name;
- (void)move:(CGFloat)dx dy:(CGFloat)dy;
- (void)click;
- (void)scroll:(CGFloat)dy;
- (void)luna:(NSString *)uri params:(NSDictionary *)params;
- (void)changePicture:(NSDictionary *)settings;
- (void)changeSound:(NSDictionary *)settings;
- (void)refreshPicture;
- (void)powerOff;
- (void)wake:(RMDevice *)d;
- (void)launch:(NSString *)appId;
- (void)switchInput:(NSString *)inputId;
- (void)typeText:(NSString *)t;
- (void)toast:(NSString *)msg;
// رمز مطلوب من المستخدم: @"sony" رمز سوني المشترك، @"android" الرمز الظاهر على شاشة أندرويد
@property (nonatomic, copy, readonly) NSString *needCode;
- (void)submitCode:(NSString *)code;
// نوع الجهاز الحالي: lg / samsung / sony / android / roku
- (NSString *)kind;
@end

NSString *RMKindName(NSString *kind);

// البحث عن التلفزيونات في الشبكة
void RMScan(void (^found)(NSString *ip, NSString *kind), void (^done)(void));
NSString *RMLocalIP(void);
