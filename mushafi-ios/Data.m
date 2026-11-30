#import "Q.h"
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <signal.h>
#import <execinfo.h>
#import <fcntl.h>
#import <unistd.h>

#pragma mark - عام

UIFont *QFont(CGFloat s, UIFontWeight w) { return [UIFont systemFontOfSize:s weight:w]; }
UIFont *QHafs(CGFloat s) { return [UIFont fontWithName:@"KFGQPCHAFSUthmanicScript-Regula" size:s] ?: [UIFont systemFontOfSize:s]; }
NSString *QNum(NSInteger n) {
    NSString *d = [NSString stringWithFormat:@"%ld", (long)n]; NSMutableString *o = [NSMutableString string];
    for (NSUInteger i = 0; i < d.length; i++) { unichar c = [d characterAtIndex:i]; [o appendFormat:@"%C", (unichar)(c >= '0' && c <= '9' ? 0x0660 + c - '0' : c)]; }
    return o;
}
void QHaptic(int k) {
    if (k == 2) { [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess]; return; }
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:k ? UIImpactFeedbackStyleMedium : UIImpactFeedbackStyleLight] impactOccurred];
}
UIAlertController *QAlert(NSString *t, NSString *m) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:t message:m preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"حسناً" style:UIAlertActionStyleCancel handler:nil]];
    return a;
}

// تقرير الأعطال
static char gTrail[1500], gCrashPath[1024];
void QTrace(NSString *s) {
    NSString *cur = [NSString stringWithUTF8String:gTrail] ?: @"";
    NSString *n = [cur stringByAppendingFormat:@"%@\n", s]; if (n.length > 1200) n = [n substringFromIndex:n.length - 1200];
    strlcpy(gTrail, n.UTF8String ?: "", sizeof gTrail);
}
static NSString *crashFile(void) { return [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"crash.txt"]; }
static void onExc(NSException *e) {
    NSString *r = [NSString stringWithFormat:@"%@: %@\n\n%s\n%@", e.name, e.reason, gTrail, [[e.callStackSymbols subarrayWithRange:NSMakeRange(0, MIN(20, e.callStackSymbols.count))] componentsJoinedByString:@"\n"]];
    [r writeToFile:crashFile() atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
static void onSig(int sig) {
    int fd = open(gCrashPath, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd >= 0) { char h[48]; int n = snprintf(h, sizeof h, "signal %d\n\n", sig); write(fd, h, n); write(fd, gTrail, strlen(gTrail)); void *bt[25]; int c = backtrace(bt, 25); backtrace_symbols_fd(bt, c, fd); close(fd); }
    signal(sig, SIG_DFL); raise(sig);
}
void QInstallCrashReporter(void) {
    strlcpy(gCrashPath, crashFile().UTF8String, sizeof gCrashPath);
    NSSetUncaughtExceptionHandler(onExc);
    for (int s = 0; s < 6; s++) { int sg[] = {SIGSEGV, SIGBUS, SIGABRT, SIGILL, SIGFPE, SIGTRAP}; signal(sg[s], onSig); }
    signal(SIGPIPE, SIG_IGN);
}
NSString *QTakeCrash(void) {
    NSString *r = [NSString stringWithContentsOfFile:crashFile() encoding:NSUTF8StringEncoding error:nil];
    if (!r) r = [[NSString alloc] initWithData:[NSData dataWithContentsOfFile:crashFile()] encoding:NSASCIIStringEncoding];
    [NSFileManager.defaultManager removeItemAtPath:crashFile() error:nil];
    return r;
}

#pragma mark - الألوان

static UIColor *hex(unsigned v) { return [UIColor colorWithRed:((v >> 16) & 255) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1]; }
@implementation QTheme
+ (NSArray *)names { return @[@"أبيض", @"كريمي", @"ليلي", @"أسود"]; }
+ (QTheme *)current {
    static QTheme *t[4]; static dispatch_once_t o;
    dispatch_once(&o, ^{
        unsigned v[4][8] = {
            {0xF4F2EE, 0xFFFFFF, 0x161616, 0xA27B3B, 0x7A766F, 0xFFFFFF, 0xF2DFA7, 0xD9CDB4},
            {0xEFE6D2, 0xFCF6E6, 0x231C12, 0x9E7633, 0x7D7060, 0xFFFBF0, 0xEFD48B, 0xD8C49A},
            {0x0E1013, 0x16191E, 0xE7E1D3, 0xC9A45E, 0x8E8A82, 0x1E2228, 0x5A4A22, 0x3A3428},
            {0x000000, 0x000000, 0xD6CFC0, 0xB8924D, 0x7F7B73, 0x141414, 0x4A3C1C, 0x2C2720}};
        for (int i = 0; i < 4; i++) {
            QTheme *x = [QTheme new]; x.bg = hex(v[i][0]); x.paper = hex(v[i][1]); x.ink = hex(v[i][2]); x.accent = hex(v[i][3]);
            x.dim = hex(v[i][4]); x.card = hex(v[i][5]); x.hl = [hex(v[i][6]) colorWithAlphaComponent:i >= 2 ? 0.85 : 0.75]; x.line = hex(v[i][7]); x.dark = i >= 2;
            t[i] = x;
        }
    });
    NSInteger i = QStore.shared.theme; if (i < 0 || i > 3) i = 1;
    return t[i];
}
@end

#pragma mark - بيانات المصحف

@implementation QData {
    int *_wa; NSInteger _wc; NSInteger *_aw; NSArray<NSString *> *_norm; NSArray<NSString *> *_plainNames;
    NSCache *_fonts;
}
+ (instancetype)shared { static QData *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [QData new]; }); return s; }

- (void)loadAsync:(void (^)(void))done {
    if (_ready) { done(); return; }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *d = [NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"quran" ofType:@"json"]];
        NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if ([j isKindOfClass:NSDictionary.class]) {
            self->_pages = j[@"pages"]; self->_glyphs = j[@"glyphs"]; self->_ayat = j[@"ayat"]; self->_surahs = j[@"surahs"];
            self->_quarters = j[@"quarters"]; self->_juzStarts = j[@"juz"];
            NSArray *wa = j[@"wa"]; self->_wc = wa.count;
            self->_wa = malloc(sizeof(int) * (wa.count + 1));
            self->_aw = malloc(sizeof(NSInteger) * (self->_ayat.count + 1));
            for (NSInteger i = 0; i <= (NSInteger)self->_ayat.count; i++) self->_aw[i] = -1;
            for (NSInteger i = 0; i < (NSInteger)wa.count; i++) { int a = [wa[i] intValue]; self->_wa[i] = a; if (self->_aw[a] < 0) self->_aw[a] = i + 1; }
            self->_aw[self->_ayat.count] = wa.count + 1;
            NSMutableArray *pn = [NSMutableArray array];
            for (NSArray *s in self->_surahs) [pn addObject:[self strip:s[0]]];
            self->_plainNames = pn;
            self->_fonts = [NSCache new]; self->_fonts.countLimit = 12;
            self->_ready = YES;
        }
        dispatch_async(dispatch_get_main_queue(), done);
    });
}
- (NSString *)strip:(NSString *)s {
    NSMutableString *o = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if ((c >= 0x064B && c <= 0x065F) || c == 0x0670 || (c >= 0x06D6 && c <= 0x06ED) || c == 0x0640) continue;
        [o appendFormat:@"%C", c];
    }
    return o;
}
- (NSString *)normalize:(NSString *)s {
    NSMutableString *o = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if ((c >= 0x064B && c <= 0x065F) || c == 0x0670 || (c >= 0x06D6 && c <= 0x06ED) || c == 0x0640 || c == 0x00A0) { if (c == 0x00A0) [o appendString:@" "]; continue; }
        if (c == 0x0623 || c == 0x0625 || c == 0x0622 || c == 0x0671) c = 0x0627;
        else if (c == 0x0649) c = 0x064A; else if (c == 0x0629) c = 0x0647; else if (c == 0x0624) c = 0x0648; else if (c == 0x0626) c = 0x064A;
        [o appendFormat:@"%C", c];
    }
    while ([o rangeOfString:@"  "].location != NSNotFound) [o replaceOccurrencesOfString:@"  " withString:@" " options:0 range:NSMakeRange(0, o.length)];
    return [o stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
}
- (int)ayahOfWord:(NSInteger)w { return (w >= 1 && w <= _wc) ? _wa[w - 1] : -1; }
- (NSInteger)firstWordOfAyah:(int)a { return _aw[a]; }
- (NSInteger)lastWordOfAyah:(int)a { return _aw[a + 1] - 1; }
- (int)ayahIndexSura:(int)s aya:(int)a {
    if (s < 1 || s > 114) return -1;
    int start = 0; for (int i = 1; i < s; i++) start += [_surahs[i - 1][2] intValue];
    if (a < 1 || a > [_surahs[s - 1][2] intValue]) return -1;
    return start + a - 1;
}
- (int)pageOfAyah:(int)a { return [_ayat[a][2] intValue]; }
- (int)suraOfAyah:(int)a { return [_ayat[a][0] intValue]; }
- (int)ayaNoOfAyah:(int)a { return [_ayat[a][1] intValue]; }
- (int)firstAyahOfPage:(int)p {
    for (NSArray *l in _pages[p - 1]) if ([l[1] intValue] == 0) return [self ayahOfWord:[l[3] integerValue]];
    return 0;
}
- (int)lastAyahOfPage:(int)p {
    NSArray *ls = _pages[p - 1];
    for (NSInteger i = ls.count - 1; i >= 0; i--) if ([ls[i][1] intValue] == 0) return [self ayahOfWord:[ls[i][4] integerValue]];
    return 0;
}
- (int)suraOfPage:(int)p { return [self suraOfAyah:[self firstAyahOfPage:p]]; }
- (int)juzOfPage:(int)p { return [_ayat[[self firstAyahOfPage:p]][3] intValue]; }
- (int)hizbQuarterOfPage:(int)p {
    int a = [self lastAyahOfPage:p], q = 0;
    for (NSInteger i = 0; i < (NSInteger)_quarters.count; i++) if ([_quarters[i] intValue] <= a) q = (int)i + 1; else break;
    return q;
}
- (NSString *)suraName:(int)s { return (s >= 1 && s <= 114) ? _plainNames[s - 1] : @""; }
- (NSString *)suraNameDecorated:(int)s { return (s >= 1 && s <= 114) ? _surahs[s - 1][0] : @""; }
- (NSString *)ayahLabel:(int)a { return [NSString stringWithFormat:@"%@ • %@", [self suraName:[self suraOfAyah:a]], QNum([self ayaNoOfAyah:a])]; }
- (NSString *)plainTextOfAyah:(int)a {
    NSString *t = [_ayat[a][4] stringByReplacingOccurrencesOfString:@" " withString:@" "];
    t = [t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    // رقم الآية في آخر النص
    NSInteger e = t.length; while (e > 0) { unichar c = [t characterAtIndex:e - 1]; if ((c >= 0x0660 && c <= 0x0669) || c == ' ') e--; else break; }
    t = [t substringToIndex:e];
    // علامة الربع ليست من نص الآية
    if ([t hasPrefix:@"۞"]) t = [[t substringFromIndex:1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    return t;
}
- (NSString *)copyTextOfAyah:(int)a {
    return [NSString stringWithFormat:@"﴿%@﴾ [%@: %@]", [self plainTextOfAyah:a], [self suraName:[self suraOfAyah:a]], QNum([self ayaNoOfAyah:a])];
}
- (NSString *)juzName:(int)j {
    NSArray *n = @[@"الأول", @"الثاني", @"الثالث", @"الرابع", @"الخامس", @"السادس", @"السابع", @"الثامن", @"التاسع", @"العاشر",
                   @"الحادي عشر", @"الثاني عشر", @"الثالث عشر", @"الرابع عشر", @"الخامس عشر", @"السادس عشر", @"السابع عشر", @"الثامن عشر", @"التاسع عشر", @"العشرون",
                   @"الحادي والعشرون", @"الثاني والعشرون", @"الثالث والعشرون", @"الرابع والعشرون", @"الخامس والعشرون", @"السادس والعشرون", @"السابع والعشرون", @"الثامن والعشرون", @"التاسع والعشرون", @"الثلاثون"];
    return (j >= 1 && j <= 30) ? [@"الجزء " stringByAppendingString:n[j - 1]] : @"";
}
- (NSArray<NSNumber *> *)search:(NSString *)q limit:(NSInteger)n {
    if (!_norm) {
        NSMutableArray *m = [NSMutableArray arrayWithCapacity:_ayat.count];
        for (NSArray *a in _ayat) [m addObject:[NSString stringWithFormat:@" %@ ", [self normalize:a[5]]]];
        _norm = m;
    }
    NSString *k = [self normalize:q]; if (k.length < 2) return @[];
    NSMutableArray *r = [NSMutableArray array];
    // «البقرة ٢٥٥» أو «2:255» مباشرة
    NSMutableString *digits = [NSMutableString string];
    for (NSUInteger i = 0; i < k.length; i++) { unichar c = [k characterAtIndex:i]; if (c >= 0x0660 && c <= 0x0669) c = '0' + c - 0x0660; [digits appendFormat:@"%C", c]; }
    NSArray *parts = [digits componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" :"]];
    if (parts.count >= 2 && [parts.lastObject intValue] > 0) {
        NSString *name = [[parts subarrayWithRange:NSMakeRange(0, parts.count - 1)] componentsJoinedByString:@" "];
        int s = name.intValue;
        if (!s) for (int i = 0; i < 114; i++) { NSString *pn = [self normalize:_plainNames[i]]; if ([pn isEqualToString:name] || [[pn stringByReplacingOccurrencesOfString:@"ال" withString:@""] isEqualToString:[name stringByReplacingOccurrencesOfString:@"ال" withString:@""]]) { s = i + 1; break; } }
        int a = [self ayahIndexSura:s aya:[parts.lastObject intValue]];
        if (a >= 0) [r addObject:@(a)];
    }
    for (NSInteger i = 0; i < (NSInteger)_norm.count && (NSInteger)r.count < n; i++)
        if ([_norm[i] rangeOfString:k].location != NSNotFound && ![r containsObject:@(i)]) [r addObject:@(i)];
    return r;
}
- (CGFontRef)tajweedFont:(int)p {
    static NSCache *cache; static dispatch_once_t o; dispatch_once(&o, ^{ cache = [NSCache new]; cache.countLimit = 8; });
    id f = [cache objectForKey:@(p)]; if (f) return (__bridge CGFontRef)f;
    NSString *path = [NSBundle.mainBundle pathForResource:[NSString stringWithFormat:@"p%d", p] ofType:@"ttf" inDirectory:@"tajweed"];
    CGDataProviderRef dp = path ? CGDataProviderCreateWithFilename(path.fileSystemRepresentation) : NULL;
    if (!dp) return NULL;
    CGFontRef cg = CGFontCreateWithDataProvider(dp); CGDataProviderRelease(dp);
    if (!cg) return NULL;
    [cache setObject:(__bridge id)cg forKey:@(p)]; CGFontRelease(cg);
    return (__bridge CGFontRef)[cache objectForKey:@(p)];
}
- (NSString *)tafsir:(NSInteger)kind ofAyah:(int)a {
    static NSMutableDictionary *loaded; static dispatch_once_t o; dispatch_once(&o, ^{ loaded = [NSMutableDictionary dictionary]; });
    NSString *name = @[@"muyassar", @"saadi", @"gharib"][MAX(0, MIN(2, kind))];
    NSArray *arr = loaded[name];
    if (!arr) {
        NSData *d = [NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:name ofType:@"json" inDirectory:@"tafsir"]];
        arr = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if (![arr isKindOfClass:NSArray.class]) return @"";
        loaded[name] = arr;
    }
    if (a < 0 || a >= (int)arr.count) return @"";
    id t = arr[a]; return [t isKindOfClass:NSString.class] ? t : @"";
}
- (CGFontRef)pageFont:(int)p {
    id f = [_fonts objectForKey:@(p)];
    if (f) return (__bridge CGFontRef)f;
    NSString *path = [NSBundle.mainBundle pathForResource:[NSString stringWithFormat:@"p%d", p] ofType:@"ttf" inDirectory:@"fonts"];
    CGDataProviderRef dp = path ? CGDataProviderCreateWithFilename(path.fileSystemRepresentation) : NULL;
    if (!dp) return NULL;
    CGFontRef cg = CGFontCreateWithDataProvider(dp); CGDataProviderRelease(dp);
    if (!cg) return NULL;
    [_fonts setObject:(__bridge id)cg forKey:@(p)];
    CGFontRelease(cg);
    return (__bridge CGFontRef)[_fonts objectForKey:@(p)];
}
@end

#pragma mark - الإعدادات

NSArray<NSArray<NSString *> *> *QReciters(void) {
    return @[@[@"مشاري راشد العفاسي", @"Alafasy_128kbps"], @[@"محمود خليل الحصري", @"Husary_128kbps"], @[@"الحصري (المصحف المعلم)", @"Husary_Muallim_128kbps"],
             @[@"محمد صديق المنشاوي", @"Minshawy_Murattal_128kbps"], @[@"عبد الباسط عبد الصمد", @"Abdul_Basit_Murattal_192kbps"],
             @[@"عبد الرحمن السديس", @"Abdurrahmaan_As-Sudais_192kbps"], @[@"سعود الشريم", @"Saood_ash-Shuraym_128kbps"], @[@"ماهر المعيقلي", @"MaherAlMuaiqly128kbps"],
             @[@"سعد الغامدي", @"Ghamadi_40kbps"], @[@"أحمد بن علي العجمي", @"ahmed_ibn_ali_al_ajamy_128kbps"], @[@"ياسر الدوسري", @"Yasser_Ad-Dussary_128kbps"],
             @[@"علي الحذيفي", @"Hudhaify_128kbps"], @[@"محمد أيوب", @"Muhammad_Ayyoub_128kbps"], @[@"أبو بكر الشاطري", @"Abu_Bakr_Ash-Shaatree_128kbps"],
             @[@"ناصر القطامي", @"Nasser_Alqatami_128kbps"], @[@"هاني الرفاعي", @"Hani_Rifai_192kbps"], @[@"محمد جبريل", @"Muhammad_Jibreel_128kbps"],
             @[@"عبد الله بصفر", @"Abdullah_Basfar_192kbps"], @[@"فارس عباد", @"Fares_Abbad_64kbps"]];
}

@implementation QStore
+ (instancetype)shared { static QStore *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [QStore new]; }); return s; }
- (NSUserDefaults *)u { return NSUserDefaults.standardUserDefaults; }
- (void)post { [NSNotificationCenter.defaultCenter postNotificationName:QChanged object:nil]; }
- (NSInteger)theme { id v = [self.u objectForKey:@"q_theme"]; return v ? [v integerValue] : 1; }
- (void)setTheme:(NSInteger)t { [self.u setInteger:t forKey:@"q_theme"]; [self post]; }
- (NSInteger)reciter { NSInteger r = [self.u integerForKey:@"q_reciter"]; return r < (NSInteger)QReciters().count ? r : 0; }
- (void)setReciter:(NSInteger)r { [self.u setInteger:r forKey:@"q_reciter"]; [self post]; }
- (NSInteger)flipStyle { return [self.u integerForKey:@"q_flip"]; }
- (void)setFlipStyle:(NSInteger)f { [self.u setInteger:f forKey:@"q_flip"]; [self post]; }
- (BOOL)keepAwake { id v = [self.u objectForKey:@"q_awake"]; return v ? [v boolValue] : YES; }
- (void)setKeepAwake:(BOOL)b { [self.u setBool:b forKey:@"q_awake"]; [self post]; }
- (BOOL)fridayReminder { return [self.u boolForKey:@"q_friday"]; }
- (void)setFridayReminder:(BOOL)b { [self.u setBool:b forKey:@"q_friday"]; [self post]; }
- (BOOL)flipFromRight { return [self.u boolForKey:@"q_flipR2"]; }
- (void)setFlipFromRight:(BOOL)b { [self.u setBool:b forKey:@"q_flipR2"]; [self post]; }
- (NSInteger)launchMode { id v = [self.u objectForKey:@"q_launch2"]; return v ? [v integerValue] : 2; }
- (void)setLaunchMode:(NSInteger)m { [self.u setInteger:m forKey:@"q_launch2"]; [self post]; }
- (BOOL)tajweed { return [self.u boolForKey:@"q_tajweed"]; }
- (void)setTajweed:(BOOL)b { [self.u setBool:b forKey:@"q_tajweed"]; [self post]; }
- (NSInteger)tafsirKind { return [self.u integerForKey:@"q_tafsir"]; }
- (void)setTafsirKind:(NSInteger)k { [self.u setInteger:k forKey:@"q_tafsir"]; }
- (BOOL)spread { id v = [self.u objectForKey:@"q_spread"]; return v ? [v boolValue] : YES; }
- (void)setSpread:(BOOL)b { [self.u setBool:b forKey:@"q_spread"]; [self post]; }
- (NSInteger)repeatCount { NSInteger r = [self.u integerForKey:@"q_repeat"]; return r < 1 ? 1 : r; }
- (void)setRepeatCount:(NSInteger)r { [self.u setInteger:r forKey:@"q_repeat"]; }
- (int)lastPage { int p = (int)[self.u integerForKey:@"q_page"]; return p >= 1 && p <= 604 ? p : 1; }
- (void)setLastPage:(int)p { [self.u setInteger:p forKey:@"q_page"]; }
- (int)stopAyah { id v = [self.u objectForKey:@"q_stop"]; return v ? [v intValue] : -1; }
- (void)setStopAyah:(int)a { [self.u setInteger:a forKey:@"q_stop"]; [self.u setDouble:NSDate.date.timeIntervalSince1970 forKey:@"q_stop_t"]; [self post]; }

- (NSArray *)bookmarks { return [self.u arrayForKey:@"q_marks"] ?: @[]; }
- (BOOL)isBookmarked:(int)a { for (NSDictionary *b in self.bookmarks) if ([b[@"a"] intValue] == a) return YES; return NO; }
- (void)toggleBookmark:(int)a {
    NSMutableArray *m = [self.bookmarks mutableCopy];
    NSInteger i = [m indexOfObjectPassingTest:^BOOL(NSDictionary *b, NSUInteger idx, BOOL *s) { return [b[@"a"] intValue] == a; }];
    if (i != NSNotFound) [m removeObjectAtIndex:i]; else [m insertObject:@{@"a": @(a), @"t": @(NSDate.date.timeIntervalSince1970)} atIndex:0];
    [self.u setObject:m forKey:@"q_marks"]; [self post];
}
- (void)removeBookmarkAt:(NSInteger)i { NSMutableArray *m = [self.bookmarks mutableCopy]; if (i < (NSInteger)m.count) [m removeObjectAtIndex:i]; [self.u setObject:m forKey:@"q_marks"]; [self post]; }

- (NSString *)today { NSDateFormatter *f = [NSDateFormatter new]; f.dateFormat = @"yyyy-MM-dd"; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]; return [f stringFromDate:NSDate.date]; }
- (NSIndexSet *)readPages { NSMutableIndexSet *s = [NSMutableIndexSet indexSet]; for (NSNumber *n in [self.u arrayForKey:@"q_read"] ?: @[]) [s addIndex:n.unsignedIntegerValue]; return s; }
- (NSDate *)khatmaStart { double t = [self.u doubleForKey:@"q_kstart"]; return t ? [NSDate dateWithTimeIntervalSince1970:t] : nil; }
- (NSInteger)khatmaCount { return [self.u integerForKey:@"q_kcount"]; }
- (NSInteger)todayPages { NSDictionary *d = [self.u dictionaryForKey:@"q_todayd"]; return [d[@"d"] isEqual:self.today] ? [d[@"p"] count] : 0; }
- (void)markRead:(int)p {
    NSMutableArray *r = [[self.u arrayForKey:@"q_read"] ?: @[] mutableCopy];
    if (![r containsObject:@(p)]) {
        [r addObject:@(p)]; [self.u setObject:r forKey:@"q_read"];
        if (!self.khatmaStart) [self.u setDouble:NSDate.date.timeIntervalSince1970 forKey:@"q_kstart"];
        if (r.count >= 604) { [self.u setInteger:self.khatmaCount + 1 forKey:@"q_kcount"]; }
    }
    NSDictionary *d = [self.u dictionaryForKey:@"q_todayd"];
    NSMutableArray *tp = [d[@"d"] isEqual:self.today] ? [d[@"p"] mutableCopy] : [NSMutableArray array];
    if (![tp containsObject:@(p)]) { [tp addObject:@(p)]; [self.u setObject:@{@"d": self.today, @"p": tp} forKey:@"q_todayd"]; }
}
- (void)newKhatma { [self.u removeObjectForKey:@"q_read"]; [self.u setDouble:NSDate.date.timeIntervalSince1970 forKey:@"q_kstart"]; [self post]; }

static double startOfDay(double days) { NSCalendar *c = NSCalendar.currentCalendar; NSDate *d = [c startOfDayForDate:[NSDate dateWithTimeIntervalSinceNow:days * 86400]]; return d.timeIntervalSince1970; }
- (NSArray *)memo { return [self.u arrayForKey:@"q_memo"] ?: @[]; }
- (void)addMemoSura:(int)s from:(int)f to:(int)t {
    NSMutableArray *m = [self.memo mutableCopy];
    [m insertObject:@{@"s": @(s), @"f": @(f), @"t": @(t), @"l": @0, @"n": @(startOfDay(1)), @"a": @(NSDate.date.timeIntervalSince1970)} atIndex:0];
    [self.u setObject:m forKey:@"q_memo"]; [self post];
}
- (void)reviewMemo:(NSInteger)i good:(BOOL)g {
    NSMutableArray *m = [self.memo mutableCopy]; if (i >= (NSInteger)m.count) return;
    NSMutableDictionary *x = [m[i] mutableCopy];
    int lv = [x[@"l"] intValue]; int days[] = {1, 2, 4, 7, 15, 30, 60, 120};
    lv = g ? MIN(lv + 1, 7) : 0;
    x[@"l"] = @(lv); x[@"n"] = @(startOfDay(g ? days[lv] : 1)); x[@"r"] = @(NSDate.date.timeIntervalSince1970);
    m[i] = x; [self.u setObject:m forKey:@"q_memo"]; [self post];
}
- (void)removeMemoAt:(NSInteger)i { NSMutableArray *m = [self.memo mutableCopy]; if (i < (NSInteger)m.count) [m removeObjectAtIndex:i]; [self.u setObject:m forKey:@"q_memo"]; [self post]; }
- (NSInteger)dueCount { double e = startOfDay(1); NSInteger n = 0; for (NSDictionary *x in self.memo) if ([x[@"n"] doubleValue] < e) n++; return n; }
@end

#pragma mark - الاستماع

@implementation QAudio {
    AVPlayer *_player; int _repeatsLeft, _repeatEach, _token; BOOL _basmala; id _endObs, _failObs;
}
+ (instancetype)shared { static QAudio *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [QAudio new]; }); return s; }
- (instancetype)init {
    if ((self = [super init])) {
        _current = -1;
        MPRemoteCommandCenter *c = MPRemoteCommandCenter.sharedCommandCenter;
        __weak typeof(self) w = self;
        [c.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) { [w toggle]; return MPRemoteCommandHandlerStatusSuccess; }];
        [c.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) { [w toggle]; return MPRemoteCommandHandlerStatusSuccess; }];
        [c.togglePlayPauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) { [w toggle]; return MPRemoteCommandHandlerStatusSuccess; }];
    }
    return self;
}
- (NSString *)folder { return QReciters()[QStore.shared.reciter][1]; }
- (NSString *)fileName:(int)sura aya:(int)aya { return [NSString stringWithFormat:@"%03d%03d.mp3", sura, aya]; }
- (NSString *)cachePath:(int)sura aya:(int)aya {
    NSString *dir = [[NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"audio"] stringByAppendingPathComponent:self.folder];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:[self fileName:sura aya:aya]];
}
// مصادر التلاوة: «كل آية» أولاً، وإذا تعذّر نجرب خوادم «الشبكة الإسلامية»
- (NSArray<NSURL *> *)sources:(int)sura aya:(int)aya {
    NSMutableArray *u = [NSMutableArray arrayWithObject:[NSURL URLWithString:[NSString stringWithFormat:@"https://everyayah.com/data/%@/%@", self.folder, [self fileName:sura aya:aya]]]];
    NSDictionary *alt = @{@"Alafasy_128kbps": @"ar.alafasy", @"Husary_128kbps": @"ar.husary", @"Minshawy_Murattal_128kbps": @"ar.minshawi",
                          @"Abdul_Basit_Murattal_192kbps": @"ar.abdulbasitmurattal", @"Abdurrahmaan_As-Sudais_192kbps": @"ar.abdurrahmaansudais",
                          @"Saood_ash-Shuraym_128kbps": @"ar.saoodshuraym", @"MaherAlMuaiqly128kbps": @"ar.mahermuaiqly", @"ahmed_ibn_ali_al_ajamy_128kbps": @"ar.ahmedajamy",
                          @"Hudhaify_128kbps": @"ar.hudhaify", @"Muhammad_Ayyoub_128kbps": @"ar.muhammadayyoub", @"Abu_Bakr_Ash-Shaatree_128kbps": @"ar.shaatree",
                          @"Hani_Rifai_192kbps": @"ar.hanirifai", @"Muhammad_Jibreel_128kbps": @"ar.muhammadjibreel", @"Abdullah_Basfar_192kbps": @"ar.abdullahbasfar"};
    NSString *id_ = alt[self.folder];
    int g = [QData.shared ayahIndexSura:sura aya:aya] + 1;
    if (id_ && g > 0) for (NSString *br in @[@"128", @"192", @"64"]) [u addObject:[NSURL URLWithString:[NSString stringWithFormat:@"https://cdn.islamic.network/quran/audio/%@/%@/%d.mp3", br, id_, g]]];
    [u addObject:[NSURL URLWithString:[NSString stringWithFormat:@"http://everyayah.com/data/%@/%@", self.folder, [self fileName:sura aya:aya]]]];
    return u;
}
- (void)fetch:(int)sura aya:(int)aya done:(void (^)(BOOL ok, NSString *why))done {
    NSString *p = [self cachePath:sura aya:aya];
    if ([NSFileManager.defaultManager fileExistsAtPath:p]) { if (done) done(YES, nil); return; }
    [self tryURLs:[self sources:sura aya:aya] index:0 to:p why:nil done:done];
}
- (void)tryURLs:(NSArray<NSURL *> *)urls index:(NSUInteger)i to:(NSString *)p why:(NSString *)why done:(void (^)(BOOL, NSString *))done {
    if (i >= urls.count) { dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(NO, why ?: @"تعذّر تحميل التلاوة"); }); return; }
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:urls[i] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    [r setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148" forHTTPHeaderField:@"User-Agent"];
    [[NSURLSession.sharedSession downloadTaskWithRequest:r completionHandler:^(NSURL *loc, NSURLResponse *resp, NSError *e) {
        NSInteger st = [resp isKindOfClass:NSHTTPURLResponse.class] ? [(NSHTTPURLResponse *)resp statusCode] : 0;
        unsigned long long size = loc ? [[NSFileManager.defaultManager attributesOfItemAtPath:loc.path error:nil] fileSize] : 0;
        if (loc && st == 200 && size > 800) {
            [NSFileManager.defaultManager removeItemAtPath:p error:nil];
            if ([NSFileManager.defaultManager moveItemAtURL:loc toURL:[NSURL fileURLWithPath:p] error:nil]) { dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(YES, nil); }); return; }
        }
        NSString *w = e ? [NSString stringWithFormat:@"تعذّر تحميل التلاوة، تأكد من الإنترنت (%ld)", (long)e.code] : [NSString stringWithFormat:@"تعذّر تحميل التلاوة (%ld)", (long)st];
        [self tryURLs:urls index:i + 1 to:p why:why ?: w done:done];
    }] resume];
}
- (void)prefetch:(int)sura aya:(int)aya { [self fetch:sura aya:aya done:nil]; }
- (void)playFrom:(int)a to:(int)b repeatEach:(NSInteger)r {
    QData *q = QData.shared;
    if (a < 0 || a >= (int)q.ayat.count) return;
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback error:nil];
    [AVAudioSession.sharedInstance setActive:YES error:nil];
    _rangeEnd = MIN(MAX(a, b), (int)q.ayat.count - 1); _repeatEach = (int)MAX(1, r);
    _current = a; _repeatsLeft = _repeatEach; _error = nil;
    _basmala = [q ayaNoOfAyah:a] == 1 && [q suraOfAyah:a] != 1 && [q suraOfAyah:a] != 9;
    [self playCurrent];
}
- (void)playCurrent {
    QData *q = QData.shared;
    int s = _basmala ? 1 : [q suraOfAyah:_current], y = _basmala ? 1 : [q ayaNoOfAyah:_current];
    int token = ++_token;
    _loading = YES; _playing = YES; _error = nil;
    [NSNotificationCenter.defaultCenter postNotificationName:QAudioChanged object:nil];
    __weak typeof(self) w = self;
    [self fetch:s aya:y done:^(BOOL ok, NSString *why) {
        typeof(self) me = w; if (!me || token != me->_token || me->_current < 0) return;
        me->_loading = NO;
        if (!ok) { me->_error = why; me->_playing = NO; [NSNotificationCenter.defaultCenter postNotificationName:QAudioChanged object:nil]; return; }
        [me startFile:[me cachePath:s aya:y]];
    }];
    for (int k = 1; k <= 2 && _current + k <= _rangeEnd; k++) [self prefetch:[q suraOfAyah:_current + k] aya:[q ayaNoOfAyah:_current + k]];
}
- (void)startFile:(NSString *)path {
    QData *q = QData.shared;
    AVPlayerItem *it = [AVPlayerItem playerItemWithURL:[NSURL fileURLWithPath:path]];
    if (_endObs) [NSNotificationCenter.defaultCenter removeObserver:_endObs];
    if (_failObs) [NSNotificationCenter.defaultCenter removeObserver:_failObs];
    __weak typeof(self) w = self;
    _endObs = [NSNotificationCenter.defaultCenter addObserverForName:AVPlayerItemDidPlayToEndTimeNotification object:it queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { [w finished]; }];
    _failObs = [NSNotificationCenter.defaultCenter addObserverForName:AVPlayerItemFailedToPlayToEndTimeNotification object:it queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        typeof(self) me = w; if (!me) return;
        [NSFileManager.defaultManager removeItemAtPath:path error:nil];   // ملف تالف: نحذفه ونعيد التحميل
        [me playCurrent];
    }];
    if (!_player) _player = [AVPlayer new];
    _player.automaticallyWaitsToMinimizeStalling = NO;
    [_player replaceCurrentItemWithPlayerItem:it];
    [_player play];
    _playing = YES;
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = @{MPMediaItemPropertyTitle: [q ayahLabel:_current], MPMediaItemPropertyArtist: QReciters()[QStore.shared.reciter][0]};
    [NSNotificationCenter.defaultCenter postNotificationName:QAudioChanged object:nil];
}
- (void)finished {
    if (_basmala) { _basmala = NO; [self playCurrent]; return; }
    if (--_repeatsLeft > 0) { [self playCurrent]; return; }
    if (_current < _rangeEnd) {
        _current++; _repeatsLeft = _repeatEach;
        QData *q = QData.shared;
        _basmala = [q ayaNoOfAyah:_current] == 1 && [q suraOfAyah:_current] != 1 && [q suraOfAyah:_current] != 9;
        [self playCurrent]; return;
    }
    [self stop];
}
- (void)toggle {
    if (_current < 0) return;
    if (_error) { _error = nil; [self playCurrent]; return; }
    if (_playing) [_player pause]; else [_player play];
    _playing = !_playing;
    [NSNotificationCenter.defaultCenter postNotificationName:QAudioChanged object:nil];
}
- (void)stop {
    [_player pause]; [_player replaceCurrentItemWithPlayerItem:nil];
    _playing = NO; _current = -1; _loading = NO; _error = nil; _token++;
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = nil;
    [NSNotificationCenter.defaultCenter postNotificationName:QAudioChanged object:nil];
}
@end
