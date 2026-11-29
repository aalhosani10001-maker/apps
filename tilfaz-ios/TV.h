#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

#define L(s) TVLocalized(s)
NSString *TVLocalized(NSString *s);
#define TVAccent [UIColor colorWithRed:0.20 green:0.56 blue:1.00 alpha:1]
#define TVBg [UIColor colorWithRed:0.055 green:0.06 blue:0.08 alpha:1]
#define TVCard [UIColor colorWithRed:0.11 green:0.12 blue:0.15 alpha:1]
#define TVCard2 [UIColor colorWithRed:0.16 green:0.17 blue:0.21 alpha:1]
#define TVChanged @"TVChanged"          // تغيّر المحتوى أو القائمة
#define TVFavsChanged @"TVFavsChanged"  // تغيّرت المفضلة

typedef NS_ENUM(NSInteger, TVKind) { TVKindLive = 0, TVKindMovie = 1, TVKindSeries = 2 };

BOOL TVIsArabic(void);
NSString *TVCleanURL(NSString *s);
NSString *TVNum(double v, int decimals);
NSString *TVTime(double seconds);
// عدد مع اسم معدود صحيح نحوياً: قناة واحدة، قناتان، ٣ قنوات، ١١ قناة…
// unit: channel, movie, series, season, day, episode
NSString *TVCount(NSInteger n, NSString *unit);
NSString *TVClock(NSDate *d);
NSString *TVMD5(NSString *s);
UIAlertController *TVAlert(NSString *title, NSString *msg);
void TVSheet(UIViewController *vc, UIAlertController *a, id source);
void TVLogo(UIImageView *iv, NSString *url, NSString *placeholderText);

// قناة أو فيلم أو مسلسل
@interface TVItem : NSObject
@property (nonatomic) TVKind kind;
@property (nonatomic, copy) NSString *uid;       // مفتاح ثابت للمفضلة والسجل
@property (nonatomic, copy) NSString *name, *logo, *group, *url, *epgId;
@property (nonatomic, copy) NSString *streamId, *seriesId, *ext, *plot, *rating, *year;
@property (nonatomic, strong) NSArray<TVItem *> *episodes; // للمسلسلات من قوائم إم ثري يو
@property (nonatomic) int season, episode;
@property (nonatomic) NSInteger number;
- (NSDictionary *)dict;
+ (instancetype)fromDict:(NSDictionary *)d;
@end

@interface TVStore : NSObject
+ (instancetype)shared;
@property (nonatomic, strong, readonly) NSArray<NSDictionary *> *playlists;
@property (nonatomic, strong, readonly) NSDictionary *active;
@property (nonatomic, readonly) BOOL loading;
@property (nonatomic, copy, readonly) NSString *loadError;
@property (nonatomic, strong, readonly) NSDictionary *account;   // معلومات حساب إكستريم
@property (nonatomic, copy, readonly) NSString *epgURL;
- (NSArray<TVItem *> *)items:(TVKind)kind;
- (NSArray<NSString *> *)groups:(TVKind)kind;
- (TVItem *)itemWithUid:(NSString *)uid;
- (void)addPlaylist:(NSDictionary *)p;
- (void)updatePlaylist:(NSDictionary *)p;
- (void)removePlaylist:(NSString *)pid;
- (void)activate:(NSString *)pid;
- (void)reload:(BOOL)force;
- (void)importFile:(NSURL *)url name:(NSString *)name;
// المفضلة والسجل وموضع التشغيل
- (BOOL)isFav:(TVItem *)i;
- (void)toggleFav:(TVItem *)i;
- (NSArray<TVItem *> *)favorites:(TVKind)kind;
- (void)addRecent:(TVItem *)i;
- (NSArray<TVItem *> *)recents:(TVKind)kind;
- (double)resumeFor:(NSString *)uid;
- (float)progressFor:(NSString *)uid;
- (void)setResume:(double)pos duration:(double)dur forUid:(NSString *)uid;
- (NSString *)pref:(NSString *)k;
- (void)setPref:(NSString *)v key:(NSString *)k;
- (NSString *)userAgent;
// إكستريم: حلقات المسلسل
- (void)seriesInfo:(TVItem *)s completion:(void (^)(NSDictionary *info, NSArray<TVItem *> *episodes, NSString *err))done;
- (NSString *)xtreamAPI:(NSString *)action extra:(NSString *)extra;
@end

@interface TVProgram : NSObject
@property (nonatomic, copy) NSString *title, *desc;
@property (nonatomic, strong) NSDate *start, *stop;
@end

@interface TVEPG : NSObject
+ (instancetype)shared;
- (void)nowNext:(TVItem *)ch completion:(void (^)(NSArray<TVProgram *> *progs))done;
- (void)reset;
@end

@interface TVBrowseVC : UIViewController
- (instancetype)initWithKind:(TVKind)kind favorites:(BOOL)favs;
@end

@interface TVSeriesVC : UIViewController
- (instancetype)initWithSeries:(TVItem *)s;
@end

@interface TVPlaylistsVC : UITableViewController
@end

@interface TVPlayerVC : UIViewController
- (instancetype)initWithItem:(TVItem *)item list:(NSArray<TVItem *> *)list;
@end

// نموذج إضافة أو تعديل قائمة: type = xtream / m3u / file
void TVShowAddPlaylist(UIViewController *from, NSString *type, NSDictionary *edit);
void TVPlayItem(UIViewController *from, TVItem *item, NSArray<TVItem *> *list);
