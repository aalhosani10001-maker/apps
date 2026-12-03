#import <UIKit/UIKit.h>

#define MNAccent [UIColor colorWithRed:0.98 green:0.36 blue:0.30 alpha:1]
#define MNGold [UIColor colorWithRed:0.96 green:0.77 blue:0.09 alpha:1]
#define MNBg [UIColor colorWithRed:0.05 green:0.055 blue:0.075 alpha:1]
#define MNCard [UIColor colorWithRed:0.11 green:0.115 blue:0.15 alpha:1]
#define MNCard2 [UIColor colorWithRed:0.17 green:0.18 blue:0.22 alpha:1]
#define MNDim [UIColor colorWithWhite:1 alpha:0.6]
#define MNListChanged @"MNListChanged"
#define MNCloudChanged @"MNCloudChanged"
#define MNPlatformsChanged @"MNPlatformsChanged"
#define MNViewChanged @"MNViewChanged"   // تغيّر اختيار النوع أو المنصات من الشريط العلوي

UIFont *MNFont(CGFloat size, UIFontWeight w);
id MNStripNulls(id j);   // يحذف القيم الفارغة من البيانات حتى لا ينهار التطبيق عند قراءتها
void MNImage(UIImageView *iv, NSString *url, CGFloat maxWidth);
UIAlertController *MNAlert(NSString *title, NSString *msg);
NSString *MNGenreName(NSString *code);
NSArray<NSString *> *MNGenreCodes(void);
NSArray<NSArray<NSString *> *> *MNCountries(void);   // [رمز، اسم]
NSString *MNFlag(NSString *code);
NSArray<NSArray *> *MNAgeBands(void);                 // [مفتاح، اسم، شهادات]
NSString *MNAgeLabel(NSString *cert);
NSString *MNCount(NSInteger n, NSString *unit);      // movie, series, season, episode, title
void MNOpenURL(NSString *url);
NSString *MNPlatformName(NSString *name);
NSInteger MNDaysUntil(NSString *date);          // عدد الأيام حتى التاريخ (سالب = مضى)، NSNotFound بدون تاريخ
NSString *MNCountdown(NSInteger days);          // باقي يومين، باقي يوم، تعرض الآن…
NSString *MNEpCode(NSDictionary *ep);           // م٢ ح٣
NSArray<NSDictionary *> *MNFollowSections(void); // أقسام المتابعة: {key, title, items}   // اسم المنصة بالعربي إن وُجد
void MNTranslate(NSString *text, void (^done)(NSString *ar));
void MNTranslateTo(NSString *text, NSString *lang, void (^done)(NSString *out));

// عرض المنصة
@interface MNOffer : NSObject
@property (nonatomic, copy) NSString *pkg, *name, *icon, *type, *quality, *url, *availableTo;   // availableTo: آخر يوم على المنصة
@property (nonatomic) BOOL arabicSubs, arabicAudio;
@end

@interface MNTitle : NSObject
@property (nonatomic, copy) NSString *jwid, *kind, *title, *descEn, *descAr, *age, *poster, *backdrop, *imdbId, *path;
@property (nonatomic) NSInteger year, runtime, seasons;
@property (nonatomic) double imdb; @property (nonatomic) NSInteger votes;
@property (nonatomic, strong) NSArray<NSString *> *genres;
@property (nonatomic, strong) NSArray<MNOffer *> *offers;
@property (nonatomic, readonly) BOOL isShow;
@property (nonatomic, copy) NSString *note, *badge;   // للعرض فقط: سطر تحت الاسم وشارة على الملصق
@property (nonatomic) BOOL badgeSoon;                 // شارة عدّ تنازلي (لون مختلف)
- (NSArray<MNOffer *> *)myOffers;      // اشتراكات المستخدم أولاً
- (NSArray<MNOffer *> *)otherOffers;   // إيجار وشراء ومنصات أخرى
- (NSDictionary *)dict;
+ (instancetype)fromDict:(NSDictionary *)d;
@end

// شروط البحث
@interface MNQuery : NSObject <NSCopying>
@property (nonatomic) NSInteger type;              // 0 الكل، 1 أفلام، 2 مسلسلات
@property (nonatomic, strong) NSArray<NSString *> *packages, *genres, *excludeGenres, *countries, *ages;
@property (nonatomic) NSInteger yearMin, yearMax;  // 0 = بدون
@property (nonatomic) double imdbMin;
@property (nonatomic, copy) NSString *sort, *search;
@property (nonatomic) BOOL allPlatforms, matchAll;   // matchAll: الأعمال التي تجمع كل الأنواع المختارة
- (NSInteger)activeCount;
@end

@interface MNAPI : NSObject
+ (instancetype)shared;
@property (nonatomic, copy) NSString *queueTag;   // يوسم الطلبات الجديدة حتى نقدر نلغيها
@property (nonatomic, strong, readonly) NSArray<NSDictionary *> *allPackages; // منصات الدولة
- (void)loadPackages:(void (^)(NSString *err))done;
- (void)titles:(MNQuery *)q offset:(NSInteger)offset count:(NSInteger)count done:(void (^)(NSArray<MNTitle *> *items, NSString *err))done;
- (void)details:(NSString *)jwid done:(void (^)(MNTitle *t, NSArray<NSDictionary *> *seasons, NSString *err))done;
- (void)episodes:(NSString *)seasonId done:(void (^)(NSArray<NSDictionary *> *eps, NSString *err))done;
- (void)checkUpdates:(void (^)(NSInteger found))done;
- (void)showEpisodes:(NSString *)jwid done:(void (^)(NSArray<NSDictionary *> *eps, NSString *err))done;
- (void)refreshShows:(BOOL)force done:(void (^)(void))done;
@end

@interface MNStore : NSObject
+ (instancetype)shared;
@property (nonatomic, copy) NSString *country;
@property (nonatomic, strong) NSArray<NSString *> *platforms;   // رموز المنصات المختارة
@property (nonatomic) BOOL includeRent, notify;
// اختيار الشريط العلوي: النوع (٠ الكل، ١ أفلام، ٢ مسلسلات) والمنصات المعروضة (فارغ = كل منصاتي)
@property (nonatomic, readonly) NSInteger viewType;
@property (nonatomic, strong, readonly) NSArray<NSString *> *viewPlatforms;
- (void)setViewType:(NSInteger)type platforms:(NSArray<NSString *> *)platforms;
- (NSArray<NSString *> *)effectivePlatforms;   // المنصات المختارة أو كل منصاتي
- (NSDictionary *)packageInfo:(NSString *)code;
- (BOOL)inList:(NSString *)jwid;
- (void)toggleList:(MNTitle *)t;
- (BOOL)watched:(NSString *)jwid;
- (void)setWatched:(BOOL)w title:(MNTitle *)t;
- (NSArray<MNTitle *> *)list:(BOOL)watched;
- (BOOL)episodeSeen:(NSString *)epId;
- (void)setEpisode:(NSString *)epId seen:(BOOL)s;
- (NSMutableDictionary *)track;
// تقدّم المشاهدة للمسلسلات
- (NSArray<NSDictionary *> *)episodesOf:(NSString *)jwid;          // {id, s, n, date, title} مرتبة
- (void)setEpisodes:(NSArray<NSDictionary *> *)eps of:(NSString *)jwid;
- (double)episodesAge:(NSString *)jwid;
- (void)setEpisode:(NSString *)epId seen:(BOOL)s show:(MNTitle *)show;
- (void)markThrough:(NSString *)epId show:(MNTitle *)show;          // شاهدت حتى هذه الحلقة
- (BOOL)started:(NSString *)jwid;
- (NSDictionary *)nextEpisode:(NSString *)jwid;                     // أول حلقة بعد آخر حلقة شاهدتها
- (NSDictionary *)upcomingEpisode:(NSString *)jwid;
- (void)applyWatched:(NSString *)jwid;                 // أقرب حلقة لم تنزل بعد
- (double)activity:(NSString *)jwid;
- (NSDictionary *)leaving:(MNTitle *)t;                             // {days, name} إذا سيغادر منصاتي خلال ٣٠ يوماً
// تقييمي وملاحظاتي
- (NSInteger)myRating:(NSString *)jwid;
- (void)setMyRating:(NSInteger)r title:(MNTitle *)t;
- (NSString *)myNote:(NSString *)jwid;
- (void)setMyNote:(NSString *)n jwid:(NSString *)jwid;
// النسخ الاحتياطي
- (NSData *)backupData;
- (NSString *)restore:(NSData *)data merge:(BOOL)merge;              // nil = نجح، وإلا رسالة الخطأ
- (void)setBackupFolder:(NSURL *)url;
- (NSString *)backupFolderName;
- (NSDate *)lastBackup;
- (BOOL)backupNow;
- (NSDictionary *)stats;
@property (nonatomic, strong, readonly) NSMutableDictionary *state;          // متابعة الحلقات والتوفر
- (BOOL)hasNew:(NSString *)jwid;
- (void)clearNew:(NSString *)jwid;
- (void)save;
@end

@interface MNGridVC : UIViewController
- (instancetype)initWithQuery:(MNQuery *)q title:(NSString *)title;
- (instancetype)initWithItems:(NSArray<MNTitle *> *)items title:(NSString *)title;
- (void)reload:(MNQuery *)q;
- (void)setItems:(NSArray<MNTitle *> *)items;
@property (nonatomic, copy) NSString *emptyText;
@property (nonatomic, copy) void (^onCount)(NSInteger loaded, BOOL more);
@end

// أزرار اختيار تلتف على أكثر من سطر (من اليمين)
@interface MNChips : UIView
@property (nonatomic, strong) NSArray<NSArray *> *options;    // [مفتاح، نص، رابط أيقونة اختياري]
@property (nonatomic) BOOL multi, allowExclude;
@property (nonatomic, strong) NSMutableOrderedSet *selected, *excluded;
@property (nonatomic, copy) void (^onChange)(void);
- (CGFloat)heightForWidth:(CGFloat)w;
@end
@interface MNHomeVC : UIViewController
@end
@interface MNDiscoverVC : UIViewController
@end
@interface MNFilterVC : UIViewController
- (instancetype)initWithQuery:(MNQuery *)q done:(void (^)(MNQuery *q))done;
@end
@interface MNDetailVC : UIViewController
- (instancetype)initWithTitle:(MNTitle *)t;
@end
@interface MNListVC : UIViewController
@end
// الشريط العلوي السريع: الكل/أفلام/مسلسلات + شعارات المنصات
@interface MNQuickBar : UIView
- (void)refresh;
+ (CGFloat)height;
@end

@interface MNPersonVC : UIViewController
- (instancetype)initWithName:(NSString *)name imdbId:(NSString *)nm photo:(NSString *)photo;
@end
@interface MNStatsVC : UIViewController
@end
@interface MNImportVC : UIViewController
- (instancetype)initWithCSV:(NSString *)csv;
@end
// مصادر إضافية: الممثلين وأعمالهم والإعلان
@interface MNExtra : NSObject
+ (void)cast:(NSString *)imdbId done:(void (^)(NSArray<NSDictionary *> *people))done;          // {id, name, photo, role}
+ (void)filmography:(NSString *)nm done:(void (^)(NSArray<NSDictionary *> *titles, NSString *err))done;   // {imdb, title, year, rating, votes, poster, show}
+ (void)trailer:(MNTitle *)t done:(void (^)(NSString *url))done;
+ (void)openIMDbTitle:(NSDictionary *)item from:(UIViewController *)vc;
+ (void)resolve:(MNTitle *)t done:(void (^)(MNTitle *found))done;   // عمل من آي إم دي بي ← نفس العمل في مصدر المنصات
@end

@interface MNSettingsVC : UITableViewController
@end

// خلية الملصق
@interface MNPosterCell : UICollectionViewCell
- (void)show:(MNTitle *)t;
@end
UICollectionViewFlowLayout *MNRowLayout(void);
// حاوية تجعل اتجاه الواجهة من اليمين لليسار عبر خصائص الواجهة (مثل جوال لغته عربي)
// بدل فرضه على كل عنصر، حتى لا تنقلب حروف قوائم النظام
UIViewController *MNRTL(UIViewController *child);
// قائمة الضغط المطوّل على ملصق: ورقة خيارات من الأسفل (لا تنقلب حروفها)
void MNTitleActions(MNTitle *t, UIViewController *from, UIView *source);
void MNAttachLongPress(UICollectionView *cv, NSArray<MNTitle *> *(^items)(void), UIViewController *(^host)(void));

// صف أفقي بعنوان
@interface MNRowCell : UITableViewCell <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, strong) UICollectionView *cv;
@property (nonatomic, strong) UILabel *head, *note;
@property (nonatomic, strong) UIImageView *logo;
@property (nonatomic, strong) UIButton *all;
@property (nonatomic, strong) UIActivityIndicatorView *spin;
@property (nonatomic, strong) NSArray<MNTitle *> *items;
@property (nonatomic, copy) void (^onPick)(MNTitle *t);
@end

// الحساب والمزامنة السحابية
@interface MNAPI (Low)
- (void)cancelTag:(NSString *)tag;
- (void)showEpisodes:(NSString *)jwid low:(BOOL)low done:(void (^)(NSArray<NSDictionary *> *, NSString *))done;
// أدوات داخلية يستخدمها ملف تجميع الطلبات
- (void)gql:(NSString *)q vars:(NSDictionary *)vars low:(BOOL)low maxAge:(double)maxAge done:(void (^)(NSDictionary *data, NSString *err))done;
- (NSDictionary *)peekGQL:(NSString *)q vars:(NSDictionary *)vars age:(double *)age;
- (NSDictionary *)vars;
- (NSString *)titleFragment;
- (NSString *)seasonsSelection;
- (NSString *)sortFor:(MNQuery *)q;
- (NSMutableDictionary *)filterFor:(MNQuery *)q;
- (NSString *)badFieldIn:(NSString *)err filter:(NSDictionary *)f sort:(NSString *)sort;
- (void)markUnsupported:(NSString *)k;
- (NSArray *)parseDetails:(NSDictionary *)n jwid:(NSString *)jwid;   // @[عمل, مواسم] أو لا شيء
- (NSArray *)parseShowSeasons:(NSArray *)seasons;
@end

// تجميع الطلبات (ملف Batch.m)
@interface MNTitle (Node)
+ (instancetype)fromNode:(NSDictionary *)n;
@end

@interface MNAPI (Batch)
- (void)rows:(NSArray<MNQuery *> *)qs count:(NSInteger)count maxAge:(double)maxAge each:(void (^)(NSUInteger idx, NSArray<MNTitle *> *items, NSString *err))each;
- (double)peekRows:(NSArray<MNQuery *> *)qs count:(NSInteger)count each:(void (^)(NSUInteger idx, NSArray<MNTitle *> *items))each;
- (void)detailsBatch:(NSArray<NSString *> *)ids done:(void (^)(NSDictionary *got))done;
- (void)episodesBatch:(NSArray<NSString *> *)ids done:(void (^)(NSDictionary *got))done;
@end

@interface MNCloud : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) BOOL available, signedIn;
@property (nonatomic, readonly) NSString *email, *name;
@property (nonatomic, readonly) NSDate *lastSync;
- (void)signIn:(void (^)(NSString *err))done;
- (void)signOut;
- (void)deleteAccount:(void (^)(NSString *err))done;
- (void)localChanged;
- (void)pullMerge:(BOOL)merge done:(void (^)(NSString *err))done;
- (void)syncNow:(void (^)(NSString *err))done;
@end
