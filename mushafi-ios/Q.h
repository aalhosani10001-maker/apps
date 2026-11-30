#import <UIKit/UIKit.h>
#import <CoreText/CoreText.h>

// ========= عام =========
UIFont *QFont(CGFloat s, UIFontWeight w);
UIFont *QHafs(CGFloat s);                 // خط الرسم العثماني من مجمع الملك فهد
NSString *QNum(NSInteger n);               // أرقام عربية
void QHaptic(int k);
UIAlertController *QAlert(NSString *t, NSString *m);
void QTrace(NSString *s);
void QInstallCrashReporter(void);
NSString *QTakeCrash(void);

#define QChanged @"QChanged"               // تغيّر الإعدادات أو الحالة
#define QAudioChanged @"QAudioChanged"

// ========= الألوان =========
@interface QTheme : NSObject
@property (nonatomic, strong) UIColor *bg, *paper, *ink, *accent, *dim, *card, *hl, *line;
@property (nonatomic) BOOL dark;
+ (QTheme *)current;
+ (NSArray<NSString *> *)names;
@end

// ========= بيانات المصحف =========
@interface QData : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) BOOL ready;
- (void)loadAsync:(void (^)(void))done;
@property (nonatomic, readonly) NSArray<NSArray *> *pages;          // لكل صفحة: أسطر [رقم، نوع، توسيط، أول كلمة، آخر كلمة، سورة]
@property (nonatomic, readonly) NSArray<NSString *> *glyphs;        // رمز كل كلمة في خط صفحتها
@property (nonatomic, readonly) NSArray<NSArray *> *ayat;           // [سورة، آية، صفحة، جزء، نص، نص إملائي]
@property (nonatomic, readonly) NSArray<NSArray *> *surahs;         // [اسم، مكية، عدد الآيات، صفحة البداية]
@property (nonatomic, readonly) NSArray<NSNumber *> *quarters, *juzStarts;
- (int)ayahOfWord:(NSInteger)wordId;
- (NSInteger)firstWordOfAyah:(int)a;
- (NSInteger)lastWordOfAyah:(int)a;
- (int)ayahIndexSura:(int)s aya:(int)a;
- (int)pageOfAyah:(int)a;
- (int)suraOfAyah:(int)a;
- (int)ayaNoOfAyah:(int)a;
- (int)firstAyahOfPage:(int)p;
- (int)lastAyahOfPage:(int)p;
- (int)suraOfPage:(int)p;
- (int)juzOfPage:(int)p;
- (int)hizbQuarterOfPage:(int)p;                  // ١..٢٤٠
- (NSString *)suraName:(int)s;                     // «البقرة» بدون تشكيل للواجهة
- (NSString *)suraNameDecorated:(int)s;            // بالتشكيل الرسمي
- (NSString *)ayahLabel:(int)a;                    // «البقرة • ٢٥٥»
- (NSString *)copyTextOfAyah:(int)a;               // ﴿...﴾ [البقرة: ٢٥٥]
- (NSString *)plainTextOfAyah:(int)a;              // النص الرسمي بدون رقم الآية
- (NSString *)juzName:(int)j;
- (NSArray<NSNumber *> *)search:(NSString *)q limit:(NSInteger)n;
- (CGFontRef)pageFont:(int)p;
- (CGFontRef)tajweedFont:(int)p;                  // خط التجويد الملوّن للصفحة
- (NSString *)tafsir:(NSInteger)kind ofAyah:(int)a; // 0 الميسر، 1 السعدي، 2 معاني الكلمات
@end

// ========= الإعدادات والحفظ =========
@interface QStore : NSObject
+ (instancetype)shared;
@property (nonatomic) NSInteger theme;          // 0 أبيض، 1 كريمي، 2 ليلي، 3 أسود
@property (nonatomic) NSInteger reciter;
@property (nonatomic) NSInteger flipStyle;      // 0 ورق، 1 سحب
@property (nonatomic) BOOL keepAwake, fridayReminder, spread;
@property (nonatomic) BOOL flipFromRight;     // التقليب يبدأ من طرف الصفحة الأيمن
@property (nonatomic) NSInteger launchMode;
@property (nonatomic) BOOL tajweed;             // مصحف التجويد الملوّن
@property (nonatomic) NSInteger tafsirKind;     // 0 المصحف من آخر صفحة، 1 المصحف من البداية، 2 الصفحة الرئيسية
@property (nonatomic) NSInteger repeatCount;    // تكرار الآية في الاستماع
@property (nonatomic) int lastPage;
@property (nonatomic) int stopAyah;             // «وقفت هنا» (-1 لا شيء)
@property (nonatomic, readonly) NSArray<NSDictionary *> *bookmarks;
- (BOOL)isBookmarked:(int)a;
- (void)toggleBookmark:(int)a;
- (void)removeBookmarkAt:(NSInteger)i;
// الختمة
@property (nonatomic, readonly) NSIndexSet *readPages;
@property (nonatomic, readonly) NSDate *khatmaStart;
@property (nonatomic, readonly) NSInteger todayPages;
- (void)markRead:(int)p;
- (void)newKhatma;
@property (nonatomic, readonly) NSInteger khatmaCount;
// الحفظ والمراجعة: [sura, from, to, level, next(timestamp), added]
@property (nonatomic, readonly) NSArray<NSDictionary *> *memo;
- (void)addMemoSura:(int)s from:(int)f to:(int)t;
- (void)reviewMemo:(NSInteger)i good:(BOOL)g;
- (void)removeMemoAt:(NSInteger)i;
- (NSInteger)dueCount;
@end

// القرّاء: [الاسم، المجلد]
NSArray<NSArray<NSString *> *> *QReciters(void);

// ========= الاستماع =========
@interface QAudio : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) int current;    // الآية الجاري تشغيلها (-1)
@property (nonatomic, readonly) BOOL playing;
@property (nonatomic, readonly) int rangeEnd;
@property (nonatomic, readonly) BOOL loading;
@property (nonatomic, copy, readonly) NSString *error;
- (void)playFrom:(int)a to:(int)b repeatEach:(NSInteger)r;
- (void)toggle;
- (void)stop;
@end

// ========= صفحة المصحف =========
@interface QPageView : UIView
@property (nonatomic) int page;
@property (nonatomic) int highlight;                 // آية مظللة (-1)
@property (nonatomic) int hideFrom, hideTo;          // وضع التسميع: آيات مخفية (-1)
@property (nonatomic) NSInteger revealWord;          // آخر كلمة ظاهرة في وضع التسميع
@property (nonatomic) BOOL showFrame;
- (int)ayahAtPoint:(CGPoint)p;
- (CGRect)rectOfAyah:(int)a;
+ (CGSize)idealSizeForWidth:(CGFloat)w;
+ (CGFloat)aspect;                                    // العرض ÷ الارتفاع
@end

@interface QRTL : UIViewController
@property (nonatomic, strong) UIViewController *child;
+ (instancetype)wrap:(UIViewController *)vc;
@end

UIViewController *QMakeReader(int page, int highlight);
UIViewController *QMakeIndex(void);
UIViewController *QMakeSearch(void);
UIViewController *QMakeBookmarks(void);
UIViewController *QMakeMemo(void);
UIViewController *QMakeSettings(void);
void QPresent(UIViewController *from, UIViewController *vc);
// المواقيت والقبلة
UIViewController *QMakePrayer(void);
UIViewController *QMakeTafsir(int ayah);
UIViewController *QMakeAdhkar(void);
UIViewController *QMakeAdhkarList(NSInteger cat);
UIViewController *QMakeTasbih(void);
NSArray *QPrayerTimesFor(NSDate *day);
UIViewController *QMakeQibla(void);
NSString *QNextPrayerLine(void);
void QSchedulePrayerAlerts(void);
