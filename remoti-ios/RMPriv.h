#import "RM.h"

@interface RMLG ()
@property (nonatomic) RMConn state;
@property (nonatomic, copy) NSString *error;
@property (nonatomic, strong) RMDevice *device;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) RMSocket *ws, *pointer;
@property (nonatomic, copy) NSString *firstError;
@property (nonatomic, strong) NSMutableDictionary *handlers, *subs;
@property (nonatomic) NSInteger seq, volume, attempt;
@property (nonatomic) BOOL muted, alt;
@property (nonatomic, copy) NSString *foregroundApp, *soundMode;
@property (nonatomic, strong) NSArray *apps, *inputs;
@property (nonatomic, strong) NSDictionary *picture;
@property (nonatomic, strong) NSMutableDictionary *sgApps;
@property (nonatomic, strong) NSMutableDictionary *ext;      // حالة إضافية لكل نوع جهاز
@property (nonatomic, copy) NSString *needCode;
@property (nonatomic, strong) id stream;                    // اتصال أندرويد
@property (nonatomic) NSInteger gen;                        // رقم الاتصال الحالي (لتجاهل الردود القديمة)
- (void)changed;
- (void)failed:(NSString *)why;
- (void)schedulePing:(RMSocket *)t;
@end

// الموزّع: كل أمر يروح لنوع الجهاز الصحيح
@interface RMLG (Brands)
- (BOOL)notLG;
- (void)xOpen;
- (void)xClose;
- (void)xButton:(NSString *)name;
- (void)xMove:(CGFloat)dx dy:(CGFloat)dy;
- (void)xClick;
- (void)xLaunch:(NSString *)appId;
- (void)xType:(NSString *)t;
- (void)xInput:(NSString *)i;
- (void)xPowerOff;
- (void)xWake:(RMDevice *)d;
- (void)xChangePicture:(NSDictionary *)s;
- (void)xRefreshPicture;
- (void)xSubmitCode:(NSString *)c;
@end

@interface RMLG (Samsung)
- (BOOL)sg;
- (void)sgOpen;
- (void)sgButton:(NSString *)name;
- (void)sgMove:(CGFloat)dx dy:(CGFloat)dy;
- (void)sgClick;
- (void)sgLaunch:(NSString *)appId;
- (void)sgType:(NSString *)t;
@end

@interface RMLG (Sony)
- (void)snOpen;
- (void)snClose;
- (void)snButton:(NSString *)name;
- (void)snLaunch:(NSString *)appId;
- (void)snType:(NSString *)t;
- (void)snInput:(NSString *)i;
- (void)snPowerOff;
- (void)snWake;
- (void)snChangePicture:(NSDictionary *)s;
- (void)snRefreshPicture;
@end

@interface RMLG (Roku)
- (void)rkOpen;
- (void)rkClose;
- (void)rkButton:(NSString *)name;
- (void)rkLaunch:(NSString *)appId;
- (void)rkType:(NSString *)t;
- (void)rkWake;
@end

@interface RMLG (Android)
- (void)atOpen;
- (void)atClose;
- (void)atButton:(NSString *)name;
- (void)atLaunch:(NSString *)link;
- (void)atSubmitCode:(NSString *)c;
@end

NSDictionary *RMSamsungInfo(NSString *ip, double timeout);
// كشف نوع الجهاز من عنوانه: يرجع kind و model و mac و name إذا عرفها
NSDictionary *RMDetect(NSString *ip);
// طلب شبكة بسيط (الرد يرجع على الواجهة)
void RMHTTP(NSString *method, NSString *url, NSDictionary *headers, NSData *body, double timeout, void (^done)(NSInteger status, NSData *data));
NSData *RMHTTPSync(NSString *method, NSString *url, NSDictionary *headers, NSData *body, double timeout, NSInteger *status);
void RMWakeOnLan(NSString *mac, NSString *ip);
NSArray<NSString *> *RMProbe(NSArray<NSString *> *ips, int port, int ms);
