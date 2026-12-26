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
@property (nonatomic, copy) NSString *vault;    // ملف خاص مخفي عن تطبيق الملفات (داخل الخزنة)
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
// المجلدات الخاصة: [{id, name, locked}]
@property (nonatomic, strong, readonly) NSArray<NSDictionary *> *folders;
- (NSString *)addFolder:(NSString *)name;
- (void)updateFolder:(NSString *)fid name:(NSString *)name locked:(NSNumber *)locked;
- (void)removeFolder:(NSString *)fid;
- (NSDictionary *)folderWithID:(NSString *)fid;
- (NSString *)folderOf:(CNItem *)item;
- (NSArray<CNItem *> *)itemsInFolder:(NSString *)fid;
- (void)moveItem:(CNItem *)item toFolder:(NSString *)fid;   // nil = يرجع للمكتبة
- (void)importURLs:(NSArray<NSURL *> *)urls copy:(BOOL)copy folder:(NSString *)fid;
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
- (void)refresh:(CNItem *)item;     // يكمل المعلومات القديمة (الشعار، الإعلانات…)
- (void)refreshAll;
- (void)person:(NSString *)name completion:(void (^)(NSString *imageURL, NSString *imdbID))done;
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

// خانة الملصق في الشبكات (مكتبة، مجلدات)
@interface CNPosterCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *img, *check;
@property (nonatomic, strong) UILabel *badge;
@property (nonatomic, strong) UILabel *title, *sub, *fallback;
@property (nonatomic, strong) UIProgressView *bar;
@property (nonatomic, copy) NSString *posterPath;
- (void)setItem:(CNItem *)it;
- (void)setPrivateItem:(CNItem *)it;
- (void)setTitle:(NSString *)t sub:(NSString *)sub symbol:(NSString *)symbol;
@end

@interface CNFolderVC : UIViewController
- (instancetype)initWithFolder:(NSString *)fid;
@end

@interface CNShowVC : UITableViewController
- (instancetype)initWithTitle:(NSString *)title items:(NSArray<CNItem *> *)items;
@end

void CNUnlock(NSString *reason, void (^done)(BOOL ok, NSString *err));
void CNThumb(CNItem *item, void (^done)(UIImage *img));
NSString *CNVault(void);

// الواجهة (UI.m)
void CNRegisterFonts(void);
UIFont *CNFont(CGFloat size, UIFontWeight w);
NSString *CNGenre(NSString *g);
NSString *CNRuntime(double minutes);
NSInteger CNResolution(CNItem *it);
NSArray<NSString *> *CNBadges(CNItem *it);
NSString *CNBackdropURL(NSDictionary *meta);
NSString *CNLogoURL(NSDictionary *meta);
BOOL CNWatched(CNItem *it);
BOOL CNInProgress(CNItem *it);
void CNSetWatched(CNItem *it, BOOL w);
BOOL CNIsEpisode(CNItem *it);
NSString *CNShowKey(CNItem *it);
NSArray<CNItem *> *CNEpisodesSorted(NSArray<CNItem *> *eps);
CNItem *CNNextEpisode(CNItem *it);
CNItem *CNUpNext(NSArray<CNItem *> *eps, BOOL *started);
NSDate *CNLastActivity(NSArray<CNItem *> *items);
void CNPlay(UIViewController *from, CNItem *it, BOOL fromStart);
void CNShowTrailer(UIViewController *from, NSString *youtubeID);
void CNItemActions(UIViewController *from, CNItem *it, UIView *src, void (^moveToFolder)(void));
UILabel *CNBadgeLabel(NSString *t);
UIView *CNBadgeRow(NSArray<NSString *> *badges, NSString *rating);
void CNKenBurns(UIView *v);

@interface CNGradientView : UIView
- (void)setColors:(NSArray<UIColor *> *)c locations:(NSArray<NSNumber *> *)l;
@end

@interface CNWideCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *img;
@property (nonatomic, strong) UILabel *title, *sub;
@property (nonatomic, strong) UIProgressView *bar;
@property (nonatomic, copy) NSString *path;
- (void)setItem:(CNItem *)it;
@end

@interface CNHeroCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *img, *logo;
@property (nonatomic, strong) UILabel *title, *info;
@property (nonatomic, strong) UIButton *playBtn;
@property (nonatomic, strong) UIProgressView *bar;
@property (nonatomic, copy) NSString *path;
@property (nonatomic, copy) void (^onPlay)(void);
@property (nonatomic, copy) void (^onInfo)(void);
- (void)setItem:(CNItem *)it title:(NSString *)showTitle;
@end

@interface CNHeaderView : UICollectionReusableView
@property (nonatomic, strong) UILabel *title, *detail;
@property (nonatomic, strong) UIButton *sortBtn, *filterBtn;
@property (nonatomic, strong) UIStackView *buttons;
@property (nonatomic, copy) void (^onSort)(UIView *src);
@property (nonatomic, copy) void (^onFilter)(UIView *src);
- (void)setPill:(UIButton *)b text:(NSString *)t active:(BOOL)on;
@end

// الفرز والتصفية (Filter.m)
// الإعداد: sort (added|title|year|rating|runtime|size|last), asc, status (all|unwatched|progress|watched), genre, decade, quality, rating
NSDictionary *CNFilterLoad(NSInteger tab);
void CNFilterSave(NSInteger tab, NSDictionary *f);
BOOL CNFilterActive(NSDictionary *f);
NSString *CNSortName(NSString *k);
NSArray *CNFilterApply(NSArray *entries, NSDictionary *f);   // عناصر CNItem أو مسلسلات {title, items}
NSArray<NSString *> *CNGenresIn(NSArray *entries);

@interface CNFilterVC : UITableViewController
- (instancetype)initWithTab:(NSInteger)tab entries:(NSArray *)entries onChange:(void (^)(void))onChange;
@end

@interface CNSearchVC : UIViewController
- (instancetype)initWithQuery:(NSString *)q;
@end
