#import <UIKit/UIKit.h>

// 4.0: ثيم نهار/ليل — ألوان تتغير حسب الوضع المختار في الإعدادات
UIColor *MNColor(int i);
#define MNAccent MNColor(0)
#define MNOnAccent MNColor(1)
#define MNText MNColor(2)
#define MNGold MNColor(3)
#define MNBg MNColor(4)
#define MNCard MNColor(5)
#define MNCard2 MNColor(6)
#define MNDim MNColor(7)
#define MNTabBg MNColor(8)
#define MNThemeChanged @"MNThemeChanged"
NSInteger MNThemeMode(void);            // 0 حسب الجوال، 1 ليل، 2 نهار
void MNSetThemeMode(NSInteger m);
#define MNListChanged @"MNListChanged"
#define MNCloudChanged @"MNCloudChanged"
#define MNAwardsReady @"MNAwardsReady"
#define MNPlatformsChanged @"MNPlatformsChanged"
#define MNViewChanged @"MNViewChanged"   // تغيّر اختيار النوع أو المنصات من الشريط العلوي
#define MNTitlesEnriched @"MNTitlesEnriched"   // اكتملت منصات وتقييمات أعمال معروضة
#define MNRatingsReady @"MNRatingsReady"   // وصل ملف تقييمات آي إم دي بي أو تحدّث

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
NSString *MNEpCode(NSDictionary *ep);           // م2 ح3
NSArray<NSDictionary *> *MNFollowSections(void);
void MNWidgetStart(void); NSString *MNWidgetChannels(void); void MNWidgetSave(void); void MNWidgetApplyPending(void);
NSArray<NSDictionary *> *MNMovieSections(void);   // أفلام قائمتي: لم أشاهده / قريباً / شاهدته // أقسام المتابعة: {key, title, items}   // اسم المنصة بالعربي إن وُجد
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
@property (nonatomic) BOOL badgeSoon;
@property (nonatomic) NSInteger badgeDay;               // 4.7: 1 = نزلت اليوم، 2 = نزلت أمس (للعرض فقط)                 // شارة عدّ تنازلي (لون مختلف)
@property (nonatomic) double pop, vote;               // شعبية العمل وتقييمه في القاعدة (احتياط قبل وصول ملف آي إم دي بي)
@property (nonatomic) BOOL full;                      // اكتملت بياناته (المنصات ورقم آي إم دي بي)
@property (nonatomic, strong) NSArray<NSString *> *origin;   // بلد الإنتاج
@property (nonatomic, copy) NSString *released;                // تاريخ صدور الفيلم yyyy-MM-dd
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
@property (nonatomic) BOOL allPlatforms, matchAll, notMine;   // notMine: فقط ما ليس على منصاتي   // matchAll: الأعمال التي تجمع كل الأنواع المختارة
- (NSInteger)activeCount;
@end

@interface MNAPI : NSObject
+ (instancetype)shared;
@property (nonatomic, strong, readonly) NSArray<NSDictionary *> *allPackages; // منصات الدولة
- (void)loadPackages:(void (^)(NSString *err))done;
- (NSArray *)defaultPlatforms;
- (void)titles:(MNQuery *)q offset:(NSInteger)offset count:(NSInteger)count done:(void (^)(NSArray<MNTitle *> *items, NSString *err))done;
- (BOOL)hasMore:(MNQuery *)q;
- (void)forceFresh;                                  // السحب للتحديث: تجاوز المحفوظ مؤقتاً
- (void)enrich:(NSArray<MNTitle *> *)items low:(BOOL)low done:(void (^)(void))done;
- (void)details:(NSString *)jwid done:(void (^)(MNTitle *t, NSArray<NSDictionary *> *seasons, NSString *err))done;
- (void)episodes:(NSString *)seasonId done:(void (^)(NSArray<NSDictionary *> *eps, NSString *err))done;
- (void)checkUpdates:(void (^)(NSInteger found))done;
- (void)showEpisodes:(NSString *)jwid done:(void (^)(NSArray<NSDictionary *> *eps, NSString *err))done;
- (void)showEpisodes:(NSString *)jwid low:(BOOL)low done:(void (^)(NSArray<NSDictionary *> *eps, NSString *err))done;
- (void)refreshShows:(BOOL)force done:(void (^)(void))done;
- (void)cast:(NSString *)jwid done:(void (^)(NSArray<NSDictionary *> *people))done;          // {id, name, photo, role}
- (void)trailer:(MNTitle *)t done:(void (^)(NSString *url))done;
- (void)findIMDb:(NSString *)tt kind:(NSString *)kind done:(void (^)(MNTitle *t))done;
- (void)person:(NSString *)pid done:(void (^)(NSArray<MNTitle *> *titles, NSString *err))done;
- (void)findPerson:(NSString *)name done:(void (^)(NSString *pid, NSString *photo))done;
@end

@interface MNStore : NSObject
+ (instancetype)shared;
@property (nonatomic, copy) NSString *country;
@property (nonatomic, strong) NSArray<NSString *> *platforms;   // رموز المنصات المختارة
@property (nonatomic) BOOL includeRent, notify;
// اختيار الشريط العلوي: النوع (0 الكل، 1 أفلام، 2 مسلسلات) والمنصات المعروضة (فارغ = كل منصاتي)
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
- (NSDictionary *)leaving:(MNTitle *)t;                             // {days, name} إذا سيغادر منصاتي خلال 30 يوماً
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
- (void)markNew:(NSString *)jwid text:(NSString *)txt;
- (NSMutableDictionary *)epsCache;
- (void)cachePackages:(NSArray *)pk;
- (void)remember:(MNTitle *)t;
- (void)updateStored:(MNTitle *)t;
- (void)repairFutureSeen;   // يزيل علامات المشاهدة عن حلقات لم تنزل بعد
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
+ (void)findPerson:(NSString *)name done:(void (^)(NSString *nm, NSString *photo))done;
+ (void)cast:(NSString *)jwid done:(void (^)(NSArray<NSDictionary *> *people))done;          // {id, name, photo, role}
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
void MNRTLStart(UIScrollView *s);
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


// طبقة الاتصال الموحّدة (Net.m)
@interface MNNet : NSObject
+ (instancetype)shared;
- (void)getNow:(NSString *)url maxAge:(double)maxAge done:(void (^)(id json, NSString *err))done;
- (void)get:(NSString *)url maxAge:(double)maxAge low:(BOOL)low done:(void (^)(id json, NSString *err))done;
- (void)request:(NSString *)url body:(NSData *)body headers:(NSDictionary *)headers maxAge:(double)maxAge low:(BOOL)low done:(void (^)(id json, NSString *err))done;
- (id)peek:(NSString *)url age:(double *)age;
@end
// القاعدة الرسمية (TMDB.m)
NSString *MNTMDBURL(NSString *path, NSDictionary *params);
NSString *MNKindOf(NSString *jwid);     // movie أو tv أو لا شيء للأرقام القديمة
NSString *MNTMDBId(NSString *jwid);
MNTitle *MNTitleFromTMDB(NSDictionary *j, NSString *kind);
@interface MNTitle (Fill)
- (void)absorb:(MNTitle *)x;
@end
// تقييمات آي إم دي بي الرسمية (Ratings.m)
@interface MNRatings : NSObject
+ (BOOL)ready;
+ (NSDate *)updated;
+ (double)rating:(NSString *)tt votes:(NSInteger *)votes;
+ (void)refreshIfNeeded;
@end
// فتح العمل في تطبيق المنصة (Watch.m)
@interface MNWatch : NSObject
+ (void)enrich:(MNTitle *)t done:(void (^)(BOOL changed))done;
+ (void)open:(MNTitle *)t offer:(MNOffer *)o;
@end
// نقل القائمة للمصدر الجديد (Migrate.m)
@interface MNMigrate : NSObject
+ (BOOL)needed;
+ (void)runIfNeeded:(void (^)(BOOL changed))done;
@end

// 3.6: الفائزون بالجوائز
@interface MNAwards : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) BOOL ready;
- (void)load;
- (NSString *)groupName:(NSInteger)g;
- (NSArray<NSNumber *> *)years:(NSInteger)type group:(NSInteger)g;
- (NSArray<NSNumber *> *)groupsFor:(NSInteger)type;
- (NSArray<MNTitle *> *)titles:(NSInteger)type group:(NSInteger)g year:(NSInteger)year;
@end
@interface MNAwardsVC : MNGridVC
- (instancetype)initWithType:(NSInteger)type;
@end

// 4.0: مقترحة لك، التقويم، القوائم الخاصة، تقييم الحلقات والمواسم (Plus.m)
#define MNPicksReady @"MNPicksReady"
@interface MNPicks : NSObject
+ (instancetype)shared;
- (void)refresh;
- (NSArray<MNTitle *> *)itemsForType:(NSInteger)type;
@end
@interface MNCalendarVC : UIViewController
@end
@interface MNCustomListsVC : UIViewController
@end
NSArray<NSDictionary *> *MNCustomLists(void);
void MNAddToCustomList(MNTitle *t, UIViewController *from, UIView *source);
NSInteger MNPartRating(NSString *pid);
void MNRatePart(NSString *pid, NSString *what, UIViewController *from, UIView *source, void (^done)(void));

// 4.4: لغة التطبيق (Lang.m)
BOOL MNEn(void);
NSInteger MNLang(void);
void MNSetLang(NSInteger l);
NSLocale *MNLocale(void);
NSString *MNT(NSString *s);
