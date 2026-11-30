#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <AVFoundation/AVFoundation.h>

#define VGAccent [UIColor colorWithRed:0.898 green:0.282 blue:0.176 alpha:1]
#define VGJobsChanged @"VGJobsChanged"
#define VGUserAgent @"Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"

#define L(s) VGLocalized(s)
NSString *VGLocalized(NSString *s);
BOOL VGIsArabic(void);
NSString *VGArNum(double v, int decimals);
NSString *VGSize(double bytes);
NSString *VGDocs(void);

// حالة التحميل: ٠ جارٍ، ١ اكتمل، ٢ فشل/أوقف، ٣ متوقف مؤقتاً، ٤ في الانتظار
@interface DLJob : NSObject
@property (nonatomic, copy) NSString *jid, *title, *status, *filePath, *url, *referer, *quality, *vURL, *aURL;
@property (nonatomic) int height;
@property (nonatomic) float progress;
@property (nonatomic) NSInteger state;
@property (nonatomic) BOOL cancelled, pauseRequested;
@property (nonatomic) double bytes, total, speed, created;
- (NSDictionary *)dict;
+ (instancetype)fromDict:(NSDictionary *)d;
@end

@interface HLSVariant : NSObject
@property (nonatomic, copy) NSString *url;
@property (nonatomic) double bandwidth;
@property (nonatomic) int width, height;
@property (nonatomic, copy) NSString *audioURL;
@end

@interface QOption : NSObject
@property (nonatomic, copy) NSString *url, *page, *title, *kind;
@property (nonatomic, strong) HLSVariant *variant;
@property (nonatomic) int height;
@property (nonatomic) double size, duration;
@end

@interface Downloader : NSObject
@property (nonatomic, strong) NSMutableArray<DLJob *> *jobs;
+ (instancetype)shared;
// يفحص الرابط: يعيد قائمة جودات للبث أو حجم الملف المباشر
- (void)inspect:(NSString *)url referer:(NSString *)referer completion:(void (^)(NSArray<HLSVariant *> *variants, double duration, double directSize, NSString *error))done;
// يفحص كل الروابط المكتشفة ويعيد قائمة موحدة بكل الجودات وأحجامها
- (void)probe:(NSArray<NSDictionary *> *)found completion:(void (^)(NSArray<QOption *> *opts, NSString *error))done;
- (void)download:(NSString *)url variant:(HLSVariant *)variant referer:(NSString *)referer title:(NSString *)title;
- (void)pause:(DLJob *)j;
- (void)resume:(DLJob *)j;
- (void)stop:(DLJob *)j;        // إيقاف نهائي وحذف الأجزاء
- (void)remove:(DLJob *)j;
- (void)resumeInterrupted;      // بعد فتح التطبيق: يكمل ما انقطع
- (void)appDidEnterBackground;
- (NSInteger)runningCount;
- (NSDictionary *)metaFor:(NSString *)fileName;   // معلومات الملف: الجودة والصفحة والتاريخ
- (void)renameFile:(NSString *)path to:(NSString *)name;
- (void)saveToPhotos:(NSString *)path completion:(void (^)(BOOL ok, NSString *msg))done;
@end

@interface TSRemuxer : NSObject
+ (BOOL)remux:(NSString *)inPath to:(NSString *)outPath error:(NSString **)err;
@end

#define VGBookmarksChanged @"VGBookmarksChanged"
#define VGProxyChanged @"VGProxyChanged"

@interface VGStore : NSObject
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *bookmarks, *history;
+ (instancetype)shared;
- (void)saveBookmarks;
- (void)saveHistory;
- (NSInteger)bookmarkIndex:(NSString *)url;
- (void)addBookmark:(NSString *)url title:(NSString *)title;
- (void)removeBookmark:(NSString *)url;
- (void)addHistory:(NSString *)url title:(NSString *)title;
- (void)clearHistorySince:(double)t;   // ٠ = الكل
@end

id VGCleanJSON(id o);
NSString *VGSearchURL(NSString *q);
NSString *VGEngineName(NSInteger i);
WKWebsiteDataStore *VGPrivateStore(void);
void VGForgetPrivateStore(void);
BOOL VGProxySupported(void);
BOOL VGProxyOn(void);
NSArray<NSDictionary *> *VGServers(void);
void VGSetServers(NSArray *a);
NSDictionary *VGCurrentServer(void);
NSArray *VGProxyConfigs(void);
void VGApplyProxy(void);
void VGApplyProxyToSession(NSURLSessionConfiguration *c);
void VGTestServer(NSDictionary *srv, void (^done)(NSString *ip, NSString *country, NSString *err));
NSDictionary *VGParseServer(NSString *text);
BOOL VGLockOn(void);

@interface BrowserVC : UIViewController <WKNavigationDelegate, UITextFieldDelegate, WKUIDelegate>
- (void)openURLString:(NSString *)u mode:(NSInteger)mode;
- (BOOL)currentIsPrivate;   // ٠ هنا، ١ صفحة جديدة، ٢ صفحة خفية
@end

@interface BookmarksVC : UITableViewController
@property (nonatomic, weak) BrowserVC *browser;
@end
@interface HistoryVC : UITableViewController
@property (nonatomic, weak) BrowserVC *browser;
@end
@interface ProxyVC : UITableViewController
@end
@interface SettingsVC : UITableViewController
@property (nonatomic, weak) BrowserVC *browser;
@end

@interface LibraryVC : UITableViewController
@end
