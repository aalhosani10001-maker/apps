#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

#define L(s) CNLocalized(s)
NSString *CNLocalized(NSString *s);
#define CNAccent [UIColor colorWithRed:0.898 green:0.282 blue:0.176 alpha:1]
#define CNBg [UIColor colorWithRed:0.06 green:0.06 blue:0.07 alpha:1]
#define CNCard [UIColor colorWithRed:0.12 green:0.12 blue:0.14 alpha:1]
#define CNLibraryChanged @"CNLibraryChanged"

BOOL CNIsArabic(void);
NSString *CNNum(double v, int decimals);
NSString *CNSize(double bytes);
NSString *CNTime(double seconds);
NSString *CNDocs(void);
NSString *CNSupport(void);
NSString *CNMD5(NSString *s);
UIAlertController *CNAlert(NSString *title, NSString *msg);
void CNLog(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);
UIViewController *CNDiagController(void);

// ملف فيلم في المكتبة
@interface CNItem : NSObject
@property (nonatomic, copy) NSString *key;      // مفتاح ثابت
@property (nonatomic, copy) NSString *name;     // اسم الملف
@property (nonatomic, copy) NSString *path;     // مسار داخل مجلد التطبيق، أو فارغ للروابط والإشارات
@property (nonatomic, copy) NSString *remoteURL; // رابط بث
@property (nonatomic, strong) NSData *bookmark; // ملف خارج التطبيق
@property (nonatomic) double size;
@property (nonatomic, strong) NSDate *added;
- (NSURL *)openURL;          // يفتح الوصول للملف (للملفات الخارجية)
- (void)closeURL;
- (NSDictionary *)meta;
- (NSString *)displayTitle;
- (NSString *)subtitleLine;
- (double)resume;
- (double)duration;
@end

@interface CNStore : NSObject
+ (instancetype)shared;
@property (nonatomic, strong, readonly) NSArray<CNItem *> *items;
- (void)reload;
- (void)importURLs:(NSArray<NSURL *> *)urls copy:(BOOL)copy;
- (void)addRemote:(NSString *)url;
- (void)removeItem:(CNItem *)item deleteFile:(BOOL)del;
- (NSMutableDictionary *)stateFor:(CNItem *)item;
- (void)setState:(id)value key:(NSString *)k item:(CNItem *)item;
- (void)save;
- (NSString *)subsDirFor:(CNItem *)item;
- (NSArray<NSString *> *)subtitlesFor:(CNItem *)item;
- (NSString *)setting:(NSString *)k;
- (void)setSetting:(NSString *)v key:(NSString *)k;
@end

@interface CNMeta : NSObject
+ (instancetype)shared;
+ (NSDictionary *)parseName:(NSString *)file; // title, year, season, episode
- (void)identify:(CNItem *)item force:(BOOL)force completion:(void (^)(BOOL ok, NSString *err))done;
- (void)identifyAll;
- (void)search:(NSString *)q tv:(BOOL)tv completion:(void (^)(NSArray<NSDictionary *> *results, NSString *err))done;
- (void)apply:(NSDictionary *)result toItem:(CNItem *)item completion:(void (^)(BOOL ok, NSString *err))done;
- (void)image:(NSString *)path size:(NSString *)size completion:(void (^)(UIImage *img))done;
@end

@interface CNSubs : NSObject
+ (instancetype)shared;
// كل نتيجة: source, name, lang, downloads, id/url
- (void)searchFor:(CNItem *)item langs:(NSArray<NSString *> *)langs completion:(void (^)(NSArray<NSDictionary *> *results, NSString *err))done;
- (void)download:(NSDictionary *)result forItem:(CNItem *)item completion:(void (^)(NSString *path, NSString *err))done;
@end

@interface CNLibraryVC : UIViewController
@end

@interface CNDetailVC : UIViewController
- (instancetype)initWithItem:(CNItem *)item;
@end

@interface CNPlayerVC : UIViewController
- (instancetype)initWithItem:(CNItem *)item fromStart:(BOOL)fromStart;
@end

@interface CNSubsVC : UITableViewController
- (instancetype)initWithItem:(CNItem *)item onLoaded:(void (^)(NSString *path))onLoaded;
@end

@interface CNSettingsVC : UITableViewController
@end

// البث الحقيقي إلى أبل تي في (الصورة والصوت) عبر مشغّل أبل
@protocol CNAirPlayHost <NSObject>
- (void)airplayPos:(double)pos dur:(double)dur paused:(BOOL)paused;
- (void)airplayStatus:(NSString *)text busy:(BOOL)busy;
- (void)airplayEnded:(double)pos note:(NSString *)note;
- (void)airplayFailed:(NSString *)msg pos:(double)pos;
@end

@interface CNAirPlay : NSObject
@property (nonatomic, weak) id<CNAirPlayHost> host;
@property (nonatomic) BOOL active;
+ (BOOL)routeIsAirPlay;
+ (NSString *)routeName;
- (void)startWithSource:(NSString *)source at:(double)pos duration:(double)dur audioIndex:(int)audio subtitle:(NSString *)sub;
- (void)togglePause;
- (void)setPaused:(BOOL)p;
- (void)seekTo:(double)abs;
- (double)position;
- (void)stop;    // يرجع للجوال من نفس النقطة
- (void)cancel;  // يوقف بدون رجوع (عند إغلاق المشغّل)
@end
