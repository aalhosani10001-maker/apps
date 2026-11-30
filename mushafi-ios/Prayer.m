#import "Q.h"
#import <CoreLocation/CoreLocation.h>
#import <UserNotifications/UserNotifications.h>

// ============================================================
// مواقيت الصلاة: تُحسب على الجهاز نفسه بالمعادلات الفلكية (بدون إنترنت)
// الطريقة الافتراضية: الهيئة العامة للشؤون الإسلامية والأوقاف بالإمارات
// (زاوية الفجر ١٨٫٢° والعشاء ١٨٫٢° مع دقائق الاحتياط المعتمدة في التقويم)
// ============================================================

static NSUserDefaults *U(void) { return NSUserDefaults.standardUserDefaults; }
static double D2R(double d) { return d * M_PI / 180.0; }
static double R2D(double r) { return r * 180.0 / M_PI; }

NSArray<NSString *> *QPrayerNames(void) { return @[@"الفجر", @"الشروق", @"الظهر", @"العصر", @"المغرب", @"العشاء"]; }
NSArray<NSString *> *QPrayerMethods(void) {
    return @[@"الإمارات (الهيئة العامة للشؤون الإسلامية والأوقاف)", @"أم القرى (مكة المكرمة)", @"رابطة العالم الإسلامي", @"الهيئة المصرية العامة للمساحة", @"قطر (وزارة الأوقاف)"];
}

static void sunPos(double jd, double *decl, double *eqt) {
    double D = jd - 2451545.0;
    double g = fmod(357.529 + 0.98560028 * D, 360), q = fmod(280.459 + 0.98564736 * D, 360);
    double L = fmod(q + 1.915 * sin(D2R(g)) + 0.020 * sin(D2R(2 * g)), 360);
    double e = 23.439 - 0.00000036 * D;
    double RA = fmod(R2D(atan2(cos(D2R(e)) * sin(D2R(L)), cos(D2R(L)))) / 15 + 24, 24);
    *decl = R2D(asin(sin(D2R(e)) * sin(D2R(L))));
    double E = q / 15 - RA; E = fmod(E + 12 + 48, 24) - 12; *eqt = E;
}
static double julian(int y, int m, int d) {
    if (m <= 2) { y -= 1; m += 12; }
    int A = y / 100, B = 2 - A + A / 4;
    return floor(365.25 * (y + 4716)) + floor(30.6001 * (m + 1)) + d + B - 1524.5;
}

// يرجع ستة أوقات (بالساعات المحلية) لليوم
static void computeHours(int y, int mo, int d, double lat, double lng, double tz, NSInteger method, double out[6]) {
    double fa = 18.2, ia = 18.2, ishaMin = 0;
    if (method == 1) { fa = 18.5; ishaMin = 90; }
    else if (method == 2) { fa = 18; ia = 17; }
    else if (method == 3) { fa = 19.5; ia = 17.5; }
    else if (method == 4) { fa = 18; ishaMin = 90; }
    double jd = julian(y, mo, d) - lng / (15 * 24);
    double est[6] = {5, 6, 12, 13, 18, 18};
    for (int it = 0; it < 2; it++) {
        double r[6];
        for (int k = 0; k < 6; k++) {
            double t = est[k] / 24, decl, eqt; sunPos(jd + t, &decl, &eqt);
            double noon = fmod(12 - eqt + 24, 24);
            double (^hourAngle)(double) = ^double(double angle) {
                double x = (-sin(D2R(angle)) - sin(D2R(decl)) * sin(D2R(lat))) / (cos(D2R(decl)) * cos(D2R(lat)));
                return R2D(acos(MAX(-1, MIN(1, x)))) / 15;
            };
            if (k == 0) r[k] = noon - hourAngle(fa);
            else if (k == 1) r[k] = noon - hourAngle(0.833);
            else if (k == 2) r[k] = noon;
            else if (k == 3) { double a = -R2D(atan(1 / (1 + tan(D2R(fabs(lat - decl)))))); r[k] = noon + hourAngle(a); }
            else if (k == 4) r[k] = noon + hourAngle(0.833);
            else r[k] = noon + hourAngle(ia);
        }
        for (int k = 0; k < 6; k++) est[k] = r[k];
    }
    double adj = tz - lng / 15;
    for (int k = 0; k < 6; k++) out[k] = est[k] + adj;
    if (ishaMin > 0) out[5] = out[4] + ishaMin / 60.0;
    // دقائق الاحتياط المعتمدة في تقويم الإمارات
    if (method == 0) { double m[6] = {-1, -4, 3, 2, 4, 1}; for (int k = 0; k < 6; k++) out[k] += m[k] / 60.0; }
    else if (method == 1) { out[2] += 1 / 60.0; }
    // تعديل يدوي من المستخدم
    NSArray *man = [U() arrayForKey:@"pr_adj"];
    for (int k = 0; k < 6 && k < (int)man.count; k++) out[k] += [man[k] doubleValue] / 60.0;
}

#pragma mark - الموقع

@interface QPlace : NSObject <CLLocationManagerDelegate>
+ (instancetype)shared;
@property (nonatomic, strong) CLLocationManager *lm;
@property (nonatomic, copy) void (^onChange)(void);
@property (nonatomic, copy) void (^onHeading)(CLHeading *h);
- (BOOL)has;
- (double)lat; - (double)lng; - (NSString *)name; - (NSTimeZone *)zone;
- (void)useGPS;
- (void)setCity:(NSArray *)c;
@end

// [الاسم، خط العرض، خط الطول، المنطقة الزمنية]
static NSArray *QCities(void) {
    return @[@[@"الشارقة", @25.3463, @55.4209, @"Asia/Dubai"], @[@"دبي", @25.2048, @55.2708, @"Asia/Dubai"], @[@"أبوظبي", @24.4539, @54.3773, @"Asia/Dubai"],
             @[@"عجمان", @25.4052, @55.5136, @"Asia/Dubai"], @[@"أم القيوين", @25.5647, @55.5552, @"Asia/Dubai"], @[@"رأس الخيمة", @25.8007, @55.9762, @"Asia/Dubai"],
             @[@"الفجيرة", @25.1288, @56.3265, @"Asia/Dubai"], @[@"العين", @24.2075, @55.7447, @"Asia/Dubai"], @[@"خورفكان", @25.3390, @56.3420, @"Asia/Dubai"],
             @[@"كلباء", @25.0745, @56.3550, @"Asia/Dubai"], @[@"دبا الحصن", @25.6190, @56.2730, @"Asia/Dubai"], @[@"الذيد", @25.2880, @55.8810, @"Asia/Dubai"],
             @[@"مكة المكرمة", @21.4225, @39.8262, @"Asia/Riyadh"], @[@"المدينة المنورة", @24.4672, @39.6111, @"Asia/Riyadh"], @[@"الرياض", @24.7136, @46.6753, @"Asia/Riyadh"],
             @[@"الدوحة", @25.2854, @51.5310, @"Asia/Qatar"], @[@"مسقط", @23.5880, @58.3829, @"Asia/Muscat"], @[@"الكويت", @29.3759, @47.9774, @"Asia/Kuwait"],
             @[@"المنامة", @26.2285, @50.5860, @"Asia/Bahrain"], @[@"القاهرة", @30.0444, @31.2357, @"Africa/Cairo"]];
}

@implementation QPlace
+ (instancetype)shared { static QPlace *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [QPlace new]; s.lm = [CLLocationManager new]; s.lm.delegate = s; s.lm.desiredAccuracy = kCLLocationAccuracyKilometer; s.lm.headingFilter = 1; }); return s; }
- (BOOL)has { return [U() objectForKey:@"pl_lat"] != nil; }
- (double)lat { return self.has ? [U() doubleForKey:@"pl_lat"] : 25.3463; }
- (double)lng { return self.has ? [U() doubleForKey:@"pl_lng"] : 55.4209; }
- (NSString *)name { return [U() stringForKey:@"pl_name"] ?: @"الشارقة"; }
- (NSTimeZone *)zone { NSString *z = [U() stringForKey:@"pl_tz"]; return (z ? [NSTimeZone timeZoneWithName:z] : nil) ?: NSTimeZone.localTimeZone; }
- (void)setCity:(NSArray *)c {
    [U() setDouble:[c[1] doubleValue] forKey:@"pl_lat"]; [U() setDouble:[c[2] doubleValue] forKey:@"pl_lng"];
    [U() setObject:c[0] forKey:@"pl_name"]; [U() setObject:c[3] forKey:@"pl_tz"]; [U() setBool:NO forKey:@"pl_gps"];
    [self changed];
}
- (void)changed { if (self.onChange) self.onChange(); [NSNotificationCenter.defaultCenter postNotificationName:QChanged object:nil]; }
- (void)useGPS {
    [U() setBool:YES forKey:@"pl_gps"];
    CLAuthorizationStatus st = self.lm.authorizationStatus;
    if (st == kCLAuthorizationStatusNotDetermined) [self.lm requestWhenInUseAuthorization];
    else [self.lm requestLocation];
}
- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)m {
    CLAuthorizationStatus st = m.authorizationStatus;
    if ((st == kCLAuthorizationStatusAuthorizedWhenInUse || st == kCLAuthorizationStatusAuthorizedAlways) && ([U() boolForKey:@"pl_gps"] || !self.has)) [m requestLocation];
}
- (void)locationManager:(CLLocationManager *)m didUpdateLocations:(NSArray<CLLocation *> *)locs {
    CLLocation *l = locs.lastObject; if (!l) return;
    [U() setDouble:l.coordinate.latitude forKey:@"pl_lat"]; [U() setDouble:l.coordinate.longitude forKey:@"pl_lng"];
    [U() removeObjectForKey:@"pl_tz"];
    if (![U() stringForKey:@"pl_name"] || [U() boolForKey:@"pl_gps"]) [U() setObject:@"موقعك الحالي" forKey:@"pl_name"];
    [self changed];
    CLGeocoder *g = [CLGeocoder new];
    [g reverseGeocodeLocation:l preferredLocale:[NSLocale localeWithLocaleIdentifier:@"ar"] completionHandler:^(NSArray<CLPlacemark *> *ps, NSError *e) {
        CLPlacemark *p = ps.firstObject; NSString *n = p.locality ?: p.administrativeArea;
        if (n.length) { [U() setObject:n forKey:@"pl_name"]; [self changed]; }
    }];
}
- (void)locationManager:(CLLocationManager *)m didFailWithError:(NSError *)e { [self changed]; }
- (void)locationManager:(CLLocationManager *)m didUpdateHeading:(CLHeading *)h { if (self.onHeading) self.onHeading(h); }
- (BOOL)locationManagerShouldDisplayHeadingCalibration:(CLLocationManager *)m { return YES; }
@end

// أوقات يوم معيّن كتواريخ كاملة
NSArray<NSDate *> *QPrayerTimesFor(NSDate *day) {
    QPlace *pl = QPlace.shared; NSTimeZone *tz = pl.zone;
    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian]; cal.timeZone = tz;
    NSDateComponents *c = [cal components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:day];
    double tzh = [tz secondsFromGMTForDate:day] / 3600.0, h[6];
    computeHours((int)c.year, (int)c.month, (int)c.day, pl.lat, pl.lng, tzh, [U() integerForKey:@"pr_method"], h);
    NSDate *mid = [cal dateFromComponents:c]; NSMutableArray *r = [NSMutableArray array];
    for (int k = 0; k < 6; k++) { double s = round(h[k] * 60) * 60; [r addObject:[mid dateByAddingTimeInterval:s]]; }
    return r;
}
static NSString *QTime(NSDate *d) {
    NSDateFormatter *f = [NSDateFormatter new]; f.locale = [NSLocale localeWithLocaleIdentifier:@"ar"]; f.timeZone = QPlace.shared.zone; f.dateFormat = @"h:mm a";
    return [f stringFromDate:d];
}
// الصلاة القادمة (بدون الشروق): [الرقم، الوقت]
NSArray *QNextPrayer(void) {
    NSDate *now = NSDate.date;
    for (int day = 0; day < 2; day++) {
        NSArray *t = QPrayerTimesFor([now dateByAddingTimeInterval:day * 86400]);
        for (int k = 0; k < 6; k++) { if (k == 1) continue; if ([t[k] compare:now] == NSOrderedDescending) return @[@(k), t[k]]; }
    }
    return nil;
}
NSString *QNextPrayerLine(void) {
    NSArray *n = QNextPrayer(); if (!n) return @"";
    NSInteger secs = (NSInteger)[n[1] timeIntervalSinceNow], hh = secs / 3600, mm = (secs % 3600) / 60;
    NSString *left = hh > 0 ? [NSString stringWithFormat:@"بعد %@ ساعة و%@ دقيقة", QNum(hh), QNum(mm)] : [NSString stringWithFormat:@"بعد %@ دقيقة", QNum(MAX(1, mm))];
    return [NSString stringWithFormat:@"%@ %@ • %@", QPrayerNames()[[n[0] intValue]], QTime(n[1]), left];
}

// تنبيهات الأذان لأسبوع قادم
void QScheduleAdhkarAlerts(UNUserNotificationCenter *nc);
void QSchedulePrayerAlerts(void) {
    UNUserNotificationCenter *nc = UNUserNotificationCenter.currentNotificationCenter;
    [nc getPendingNotificationRequestsWithCompletionHandler:^(NSArray<UNNotificationRequest *> *rs) {
        NSMutableArray *ids = [NSMutableArray array]; for (UNNotificationRequest *r in rs) if ([r.identifier hasPrefix:@"pr-"]) [ids addObject:r.identifier];
        [nc removePendingNotificationRequestsWithIdentifiers:ids];
        dispatch_async(dispatch_get_main_queue(), ^{
            QScheduleAdhkarAlerts(nc);
            if (![U() boolForKey:@"pr_alerts"]) return;
            NSDate *now = NSDate.date; int n = 0;
            for (int day = 0; day < 8 && n < 50; day++) {
                NSArray *t = QPrayerTimesFor([now dateByAddingTimeInterval:day * 86400]);
                for (int k = 0; k < 6; k++) {
                    if (k == 1 || [t[k] compare:now] != NSOrderedDescending) continue;
                    UNMutableNotificationContent *ct = [UNMutableNotificationContent new];
                    ct.title = [NSString stringWithFormat:@"حان وقت صلاة %@", QPrayerNames()[k]];
                    ct.body = [NSString stringWithFormat:@"%@ • %@", QPlace.shared.name, QTime(t[k])]; ct.sound = UNNotificationSound.defaultSound;
                    NSCalendar *cal = NSCalendar.currentCalendar;
                    NSDateComponents *dc = [cal components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute fromDate:t[k]];
                    [nc addNotificationRequest:[UNNotificationRequest requestWithIdentifier:[NSString stringWithFormat:@"pr-%d-%d", day, k] content:ct trigger:[UNCalendarNotificationTrigger triggerWithDateMatchingComponents:dc repeats:NO]] withCompletionHandler:nil];
                    n++;
                }
            }
        });
    }];
}

static UILabel *L(NSString *t, UIFont *f, UIColor *c) { UILabel *l = [UILabel new]; l.text = t; l.font = f; l.textColor = c; l.numberOfLines = 0; return l; }
static UIButton *Btn(NSString *t, NSString *icon, BOOL filled, id target, SEL s) {
    QTheme *th = QTheme.current; UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c = filled ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration tintedButtonConfiguration];
    c.title = t; c.image = [UIImage systemImageNamed:icon]; c.imagePadding = 8; c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    c.baseBackgroundColor = th.accent; c.baseForegroundColor = filled ? UIColor.whiteColor : th.accent; c.contentInsets = NSDirectionalEdgeInsetsMake(13, 14, 13, 14);
    c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) { NSMutableDictionary *m = [a mutableCopy]; m[NSFontAttributeName] = QFont(16, UIFontWeightBold); return m; };
    b.configuration = c; [b addTarget:target action:s forControlEvents:UIControlEventTouchUpInside]; return b;
}
static void pickPlace(UIViewController *vc, UIView *src) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"الموقع" message:@"اختر مدينتك، أو استخدم موقعك الحالي بدقة." preferredStyle:UIAlertControllerStyleActionSheet];
    a.popoverPresentationController.sourceView = src ?: vc.view; a.popoverPresentationController.sourceRect = (src ?: vc.view).bounds;
    [a addAction:[UIAlertAction actionWithTitle:@"📍 استخدم موقعي الحالي" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [QPlace.shared useGPS]; }]];
    for (NSArray *c in QCities()) [a addAction:[UIAlertAction actionWithTitle:c[0] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [QPlace.shared setCity:c]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}

#pragma mark - شاشة المواقيت

@interface QPrayerVC : UIViewController
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic) NSInteger dayOffset;
@end

@implementation QPrayerVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"مواقيت الصلاة";
    UIScrollView *sc = [UIScrollView new]; sc.alwaysBounceVertical = YES; sc.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:sc];
    self.stack = [UIStackView new]; self.stack.axis = UILayoutConstraintAxisVertical; self.stack.spacing = 12; self.stack.translatesAutoresizingMaskIntoConstraints = NO; [sc addSubview:self.stack];
    [NSLayoutConstraint activateConstraints:@[[sc.topAnchor constraintEqualToAnchor:self.view.topAnchor], [sc.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [sc.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor], [sc.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.stack.topAnchor constraintEqualToAnchor:sc.contentLayoutGuide.topAnchor constant:12], [self.stack.bottomAnchor constraintEqualToAnchor:sc.contentLayoutGuide.bottomAnchor constant:-30],
        [self.stack.leadingAnchor constraintEqualToAnchor:sc.frameLayoutGuide.leadingAnchor constant:18], [self.stack.trailingAnchor constraintEqualToAnchor:sc.frameLayoutGuide.trailingAnchor constant:-18]]];
    if (!QPlace.shared.has) [QPlace.shared useGPS];
    else if ([U() boolForKey:@"pl_gps"]) [QPlace.shared.lm requestLocation];
    [self build];
}
- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    __weak typeof(self) w = self; QPlace.shared.onChange = ^{ [w build]; QSchedulePrayerAlerts(); }; [self build];
    self.timer = [NSTimer scheduledTimerWithTimeInterval:30 target:self selector:@selector(build) userInfo:nil repeats:YES]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; [self.timer invalidate]; }
- (void)build {
    QTheme *t = QTheme.current; self.view.backgroundColor = t.bg; self.view.tintColor = t.accent;
    for (UIView *v in self.stack.arrangedSubviews) [v removeFromSuperview];
    QPlace *pl = QPlace.shared;
    NSDate *day = [NSDate.date dateByAddingTimeInterval:self.dayOffset * 86400];
    NSDateFormatter *hf = [NSDateFormatter new]; hf.calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierIslamicUmmAlQura]; hf.locale = [NSLocale localeWithLocaleIdentifier:@"ar"]; hf.dateFormat = @"EEEE d MMMM y";
    NSDateFormatter *gf = [NSDateFormatter new]; gf.locale = [NSLocale localeWithLocaleIdentifier:@"ar"]; gf.dateFormat = @"d MMMM y";

    // بطاقة الصلاة القادمة
    UIView *card = [UIView new]; card.backgroundColor = [t.accent colorWithAlphaComponent:t.dark ? 0.25 : 0.14]; card.layer.cornerRadius = 22;
    NSArray *nx = QNextPrayer();
    UILabel *cap = L(@"الصلاة القادمة", QFont(14, UIFontWeightSemibold), t.accent);
    UILabel *big = L(nx ? [NSString stringWithFormat:@"%@  %@", QPrayerNames()[[nx[0] intValue]], QTime(nx[1])] : @"", QFont(30, UIFontWeightHeavy), t.ink);
    UILabel *left = L(QNextPrayerLine().length ? [[QNextPrayerLine() componentsSeparatedByString:@" • "] lastObject] : @"", QFont(16, UIFontWeightMedium), t.dim);
    UIButton *place = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *pc = [UIButtonConfiguration plainButtonConfiguration]; pc.title = [pl.name stringByAppendingString:@" • تغيير"]; pc.image = [UIImage systemImageNamed:@"location.fill"]; pc.imagePadding = 6; pc.contentInsets = NSDirectionalEdgeInsetsZero; pc.baseForegroundColor = t.accent;
    pc.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) { NSMutableDictionary *m = [a mutableCopy]; m[NSFontAttributeName] = QFont(15, UIFontWeightSemibold); return m; };
    place.configuration = pc; place.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading; [place addTarget:self action:@selector(changePlace:) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *cs = [[UIStackView alloc] initWithArrangedSubviews:@[cap, big, left, place]]; cs.axis = UILayoutConstraintAxisVertical; cs.spacing = 6; cs.alignment = UIStackViewAlignmentLeading;
    cs.translatesAutoresizingMaskIntoConstraints = NO; [card addSubview:cs];
    [NSLayoutConstraint activateConstraints:@[[cs.topAnchor constraintEqualToAnchor:card.topAnchor constant:18], [cs.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-18], [cs.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18], [cs.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18]]];
    [self.stack addArrangedSubview:card];

    // اختيار اليوم
    UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"اليوم", @"بكرة"]]; seg.selectedSegmentIndex = self.dayOffset;
    [seg addTarget:self action:@selector(dayChanged:) forControlEvents:UIControlEventValueChanged];
    [self.stack addArrangedSubview:seg];
    UILabel *dl = L([NSString stringWithFormat:@"%@ • %@", [hf stringFromDate:day], [gf stringFromDate:day]], QFont(14, UIFontWeightMedium), t.dim); dl.textAlignment = NSTextAlignmentCenter;
    [self.stack addArrangedSubview:dl];

    // الأوقات
    NSArray *times = QPrayerTimesFor(day); NSArray *icons = @[@"sun.haze.fill", @"sunrise.fill", @"sun.max.fill", @"sun.min.fill", @"sunset.fill", @"moon.stars.fill"];
    UIView *list = [UIView new]; list.backgroundColor = t.card; list.layer.cornerRadius = 22;
    UIStackView *ls = [UIStackView new]; ls.axis = UILayoutConstraintAxisVertical; ls.translatesAutoresizingMaskIntoConstraints = NO; [list addSubview:ls];
    [NSLayoutConstraint activateConstraints:@[[ls.topAnchor constraintEqualToAnchor:list.topAnchor constant:6], [ls.bottomAnchor constraintEqualToAnchor:list.bottomAnchor constant:-6], [ls.leadingAnchor constraintEqualToAnchor:list.leadingAnchor constant:16], [ls.trailingAnchor constraintEqualToAnchor:list.trailingAnchor constant:-16]]];
    for (int k = 0; k < 6; k++) {
        BOOL isNext = nx && self.dayOffset == 0 && [nx[0] intValue] == k && [[NSCalendar currentCalendar] isDate:nx[1] inSameDayAsDate:day];
        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:icons[k]]]; iv.tintColor = k == 1 ? t.dim : t.accent; iv.contentMode = UIViewContentModeScaleAspectFit;
        [iv.widthAnchor constraintEqualToConstant:28].active = YES;
        UILabel *n = L(QPrayerNames()[k], QFont(19, isNext ? UIFontWeightHeavy : UIFontWeightSemibold), k == 1 ? t.dim : t.ink);
        UILabel *tm = L(QTime(times[k]), QFont(19, isNext ? UIFontWeightHeavy : UIFontWeightMedium), isNext ? t.accent : t.ink);
        UIStackView *r = [[UIStackView alloc] initWithArrangedSubviews:@[iv, n, [UIView new], tm]]; r.spacing = 12; r.alignment = UIStackViewAlignmentCenter;
        r.layoutMargins = UIEdgeInsetsMake(14, 0, 14, 0); r.layoutMarginsRelativeArrangement = YES;
        [ls addArrangedSubview:r];
        if (k < 5) { UIView *ln = [UIView new]; ln.backgroundColor = t.line; [ln.heightAnchor constraintEqualToConstant:0.5].active = YES; [ls addArrangedSubview:ln]; }
    }
    [self.stack addArrangedSubview:list];

    // الأزرار
    UIButton *alerts = Btn([U() boolForKey:@"pr_alerts"] ? @"تنبيه الأذان: مفعّل ✓" : @"فعّل تنبيه وقت الصلاة", @"bell.fill", ![U() boolForKey:@"pr_alerts"], self, @selector(toggleAlerts));
    UIButton *qibla = Btn(@"اتجاه القبلة", @"location.north.line.fill", NO, self, @selector(openQibla));
    UIButton *method = Btn(@"طريقة الحساب والتعديل", @"slider.horizontal.3", NO, self, @selector(pickMethod:));
    for (UIButton *b in @[alerts, qibla, method]) [self.stack addArrangedSubview:b];
    NSInteger mi = [U() integerForKey:@"pr_method"];
    UILabel *src = L([NSString stringWithFormat:@"الحساب: %@. تُحسب الأوقات على جهازك بدون إنترنت حسب موقعك، وقد تختلف دقيقة أو دقيقتين عن تقويم المساجد، ويمكنك تعديل أي صلاة يدوياً.", QPrayerMethods()[mi]], QFont(12, UIFontWeightRegular), t.dim);
    src.textAlignment = NSTextAlignmentCenter; [self.stack addArrangedSubview:src];
}
- (void)dayChanged:(UISegmentedControl *)s { self.dayOffset = s.selectedSegmentIndex; [self build]; }
- (void)changePlace:(UIButton *)b { pickPlace(self, b); }
- (void)openQibla { [self.navigationController pushViewController:[NSClassFromString(@"QQiblaVC") new] animated:YES]; }
- (void)toggleAlerts {
    BOOL on = ![U() boolForKey:@"pr_alerts"];
    if (!on) { [U() setBool:NO forKey:@"pr_alerts"]; QSchedulePrayerAlerts(); [self build]; return; }
    [UNUserNotificationCenter.currentNotificationCenter requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound completionHandler:^(BOOL ok, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) { UIAlertController *a = QAlert(@"التنبيهات مقفلة", @"فعّل التنبيهات لتطبيق مصحفي من إعدادات الجوال."); [self presentViewController:a animated:YES completion:nil]; return; }
            [U() setBool:YES forKey:@"pr_alerts"]; QSchedulePrayerAlerts(); QHaptic(2); [self build];
        });
    }];
}
- (void)pickMethod:(UIButton *)b {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"طريقة الحساب" message:@"الافتراضي في الإمارات: الهيئة العامة للشؤون الإسلامية والأوقاف." preferredStyle:UIAlertControllerStyleActionSheet];
    a.popoverPresentationController.sourceView = b; a.popoverPresentationController.sourceRect = b.bounds;
    NSArray *m = QPrayerMethods(); NSInteger cur = [U() integerForKey:@"pr_method"];
    for (NSInteger i = 0; i < (NSInteger)m.count; i++) [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@%@", m[i], cur == i ? @"  ✓" : @""] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [U() setInteger:i forKey:@"pr_method"]; QSchedulePrayerAlerts(); [self build]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"تعديل وقت صلاة بالدقائق…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self pickAdjust:b]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)pickAdjust:(UIButton *)b {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"تعديل يدوي" message:@"اختر الصلاة اللي تبي تقدّمها أو تأخّرها لتطابق مسجدك." preferredStyle:UIAlertControllerStyleActionSheet];
    a.popoverPresentationController.sourceView = b; a.popoverPresentationController.sourceRect = b.bounds;
    NSArray *adj = [U() arrayForKey:@"pr_adj"] ?: @[@0, @0, @0, @0, @0, @0];
    for (int k = 0; k < 6; k++) {
        int v = [adj[k] intValue];
        NSString *t = v == 0 ? QPrayerNames()[k] : [NSString stringWithFormat:@"%@ (%@%@ د)", QPrayerNames()[k], v > 0 ? @"+" : @"−", QNum(abs(v))];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self adjustPrayer:k from:b]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"إرجاع الكل إلى صفر" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { [U() removeObjectForKey:@"pr_adj"]; QSchedulePrayerAlerts(); [self build]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)adjustPrayer:(int)k from:(UIButton *)b {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:QPrayerNames()[k] message:@"كم دقيقة؟" preferredStyle:UIAlertControllerStyleActionSheet];
    a.popoverPresentationController.sourceView = b; a.popoverPresentationController.sourceRect = b.bounds;
    for (int v = -5; v <= 5; v++) {
        NSString *t = v == 0 ? @"بدون تعديل" : [NSString stringWithFormat:@"%@ %@ %@", v > 0 ? @"تأخير" : @"تقديم", QNum(abs(v)), abs(v) == 1 ? @"دقيقة" : @"دقائق"];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            NSMutableArray *adj = [([U() arrayForKey:@"pr_adj"] ?: @[@0, @0, @0, @0, @0, @0]) mutableCopy]; adj[k] = @(v);
            [U() setObject:adj forKey:@"pr_adj"]; QSchedulePrayerAlerts(); [self build];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - البوصلة

@interface QDial : UIView
@property (nonatomic) double qibla;    // اتجاه القبلة من الشمال
@property (nonatomic) BOOL aligned;
@end
@implementation QDial
- (void)drawRect:(CGRect)r {
    QTheme *t = QTheme.current; CGContextRef c = UIGraphicsGetCurrentContext();
    CGFloat R = MIN(r.size.width, r.size.height) / 2 - 4; CGPoint o = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
    [t.card setFill]; CGContextFillEllipseInRect(c, CGRectMake(o.x - R, o.y - R, 2 * R, 2 * R));
    [(self.aligned ? UIColor.systemGreenColor : t.line) setStroke]; CGContextSetLineWidth(c, self.aligned ? 4 : 2); CGContextStrokeEllipseInRect(c, CGRectMake(o.x - R, o.y - R, 2 * R, 2 * R));
    for (int d = 0; d < 360; d += 10) {
        double a = D2R(d - 90); CGFloat l = d % 90 == 0 ? 16 : (d % 30 == 0 ? 11 : 6);
        CGContextMoveToPoint(c, o.x + cos(a) * (R - 6), o.y + sin(a) * (R - 6)); CGContextAddLineToPoint(c, o.x + cos(a) * (R - 6 - l), o.y + sin(a) * (R - 6 - l));
        [(d == 0 ? UIColor.systemRedColor : t.dim) setStroke]; CGContextSetLineWidth(c, d % 90 == 0 ? 2.5 : 1); CGContextStrokePath(c);
    }
    NSArray *dirs = @[@"ش", @"ق", @"ج", @"غ"];
    for (int i = 0; i < 4; i++) {
        double a = D2R(i * 90 - 90); NSDictionary *at = @{NSFontAttributeName: QFont(18, UIFontWeightBold), NSForegroundColorAttributeName: i == 0 ? UIColor.systemRedColor : t.ink};
        CGSize s = [dirs[i] sizeWithAttributes:at]; CGPoint p = CGPointMake(o.x + cos(a) * (R - 38), o.y + sin(a) * (R - 38));
        [dirs[i] drawAtPoint:CGPointMake(p.x - s.width / 2, p.y - s.height / 2) withAttributes:at];
    }
    // خط القبلة والكعبة
    double qa = D2R(self.qibla - 90);
    UIColor *qc = self.aligned ? UIColor.systemGreenColor : t.accent;
    CGContextMoveToPoint(c, o.x, o.y); CGContextAddLineToPoint(c, o.x + cos(qa) * (R - 46), o.y + sin(qa) * (R - 46));
    [qc setStroke]; CGContextSetLineWidth(c, 5); CGContextSetLineCap(c, kCGLineCapRound); CGContextStrokePath(c);
    CGFloat k = 34; CGPoint kp = CGPointMake(o.x + cos(qa) * (R - 46), o.y + sin(qa) * (R - 46));
    CGContextSaveGState(c); CGContextTranslateCTM(c, kp.x, kp.y); CGContextRotateCTM(c, qa + M_PI_2);
    [[UIColor colorWithWhite:0.12 alpha:1] setFill]; CGContextFillRect(c, CGRectMake(-k / 2, -k / 2, k, k));
    [[UIColor colorWithRed:0.85 green:0.68 blue:0.25 alpha:1] setFill]; CGContextFillRect(c, CGRectMake(-k / 2, -k / 2 + 7, k, 4));
    CGContextRestoreGState(c);
    [qc setFill]; CGContextFillEllipseInRect(c, CGRectMake(o.x - 7, o.y - 7, 14, 14));
}
@end

@interface QQiblaVC : UIViewController
@property (nonatomic, strong) QDial *dial;
@property (nonatomic, strong) UIImageView *arrow;
@property (nonatomic, strong) UILabel *info, *hint, *placeL;
@property (nonatomic) BOOL wasAligned;
@property (nonatomic) double heading;
@end

@implementation QQiblaVC
- (double)bearing {
    QPlace *p = QPlace.shared; double f1 = D2R(p.lat), f2 = D2R(21.4225), dl = D2R(39.8262 - p.lng);
    return fmod(R2D(atan2(sin(dl), cos(f1) * tan(f2) - sin(f1) * cos(dl))) + 360, 360);
}
- (double)distanceKm {
    QPlace *p = QPlace.shared; double f1 = D2R(p.lat), f2 = D2R(21.4225), df = f2 - f1, dl = D2R(39.8262 - p.lng);
    double a = sin(df / 2) * sin(df / 2) + cos(f1) * cos(f2) * sin(dl / 2) * sin(dl / 2);
    return 6371 * 2 * atan2(sqrt(a), sqrt(1 - a));
}
- (void)viewDidLoad {
    [super viewDidLoad];
    QTheme *t = QTheme.current; self.view.backgroundColor = t.bg; self.view.tintColor = t.accent; self.title = @"اتجاه القبلة";
    self.dial = [QDial new]; self.dial.backgroundColor = UIColor.clearColor; self.dial.translatesAutoresizingMaskIntoConstraints = NO; self.dial.contentMode = UIViewContentModeRedraw;
    self.arrow = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"arrowtriangle.up.fill"]]; self.arrow.tintColor = t.ink; self.arrow.translatesAutoresizingMaskIntoConstraints = NO;
    self.info = L(@"", QFont(18, UIFontWeightBold), t.ink); self.info.textAlignment = NSTextAlignmentCenter;
    self.hint = L(@"", QFont(14, UIFontWeightRegular), t.dim); self.hint.textAlignment = NSTextAlignmentCenter;
    self.placeL = L(@"", QFont(14, UIFontWeightSemibold), t.accent); self.placeL.textAlignment = NSTextAlignmentCenter;
    UIButton *chg = Btn(@"تغيير الموقع", @"location.fill", NO, self, @selector(changePlace:));
    for (UIView *v in @[self.arrow, self.dial, self.info, self.hint, self.placeL, chg]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:v]; }
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    NSLayoutConstraint *sz = [self.dial.widthAnchor constraintEqualToAnchor:g.widthAnchor multiplier:0.86]; sz.priority = 750;
    [NSLayoutConstraint activateConstraints:@[
        [self.arrow.topAnchor constraintEqualToAnchor:g.topAnchor constant:16], [self.arrow.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        [self.arrow.widthAnchor constraintEqualToConstant:30], [self.arrow.heightAnchor constraintEqualToConstant:26],
        [self.dial.topAnchor constraintEqualToAnchor:self.arrow.bottomAnchor constant:6], [self.dial.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        sz, [self.dial.widthAnchor constraintLessThanOrEqualToConstant:420], [self.dial.heightAnchor constraintEqualToAnchor:self.dial.widthAnchor],
        [self.dial.heightAnchor constraintLessThanOrEqualToAnchor:g.heightAnchor multiplier:0.55],
        [self.info.topAnchor constraintEqualToAnchor:self.dial.bottomAnchor constant:18], [self.info.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20], [self.info.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],
        [self.hint.topAnchor constraintEqualToAnchor:self.info.bottomAnchor constant:8], [self.hint.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:24], [self.hint.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-24],
        [self.placeL.topAnchor constraintEqualToAnchor:self.hint.bottomAnchor constant:10], [self.placeL.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20], [self.placeL.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],
        [chg.topAnchor constraintEqualToAnchor:self.placeL.bottomAnchor constant:12], [chg.centerXAnchor constraintEqualToAnchor:g.centerXAnchor]]];
    __weak typeof(self) w = self;
    QPlace.shared.onHeading = ^(CLHeading *h) { double v = h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading; [w setHeadingValue:v]; };
    if (!QPlace.shared.has || [U() boolForKey:@"pl_gps"]) [QPlace.shared useGPS];
    [self refresh];
}
- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    UIApplication.sharedApplication.idleTimerDisabled = YES;
    __weak typeof(self) w = self; QPlace.shared.onChange = ^{ [w refresh]; };
    if (CLLocationManager.headingAvailable) [QPlace.shared.lm startUpdatingHeading];
}
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; UIApplication.sharedApplication.idleTimerDisabled = NO; [QPlace.shared.lm stopUpdatingHeading]; QPlace.shared.onHeading = nil; }
- (void)changePlace:(UIButton *)b { pickPlace(self, b); }
- (void)setHeadingValue:(double)h { self.heading = h; [self refresh]; }
- (void)refresh {
    double b = [self bearing];
    BOOL compass = CLLocationManager.headingAvailable;
    // نلف القرص عكس اتجاه الجوال، فيظل الشمال في مكانه الحقيقي
    self.dial.transform = CGAffineTransformMakeRotation(compass ? -D2R(self.heading) : 0);
    self.dial.qibla = b;
    double diff = fmod(b - self.heading + 540, 360) - 180;
    BOOL aligned = compass && fabs(diff) < 4;
    if (aligned != self.dial.aligned) { self.dial.aligned = aligned; [self.dial setNeedsDisplay]; }
    if (aligned && !self.wasAligned) QHaptic(2);
    self.wasAligned = aligned;
    [self.dial setNeedsDisplay];
    NSNumberFormatter *nf = [NSNumberFormatter new]; nf.locale = [NSLocale localeWithLocaleIdentifier:@"ar"]; nf.numberStyle = NSNumberFormatterDecimalStyle; nf.maximumFractionDigits = 0;
    self.info.text = aligned ? @"أنت متّجه إلى القبلة ✓" : [NSString stringWithFormat:@"القبلة %@° من الشمال", QNum((NSInteger)round(b))];
    self.info.textColor = aligned ? UIColor.systemGreenColor : QTheme.current.ink;
    if (!compass) self.hint.text = @"جهازك ما فيه بوصلة. وجّه أعلى الجوال إلى الشمال، ثم اتبع خط الكعبة.";
    else if (aligned) self.hint.text = @"الكعبة أمامك مباشرة في أعلى الجوال.";
    else self.hint.text = [NSString stringWithFormat:@"أمسك الجوال بشكل مسطّح ولفّ %@ حتى يصير خط الكعبة تحت السهم. ابتعد عن المعادن والمغناطيس.", diff > 0 ? @"يمين" : @"يسار"];
    self.placeL.text = [NSString stringWithFormat:@"📍 %@ • المسافة إلى مكة المكرمة %@ كم", QPlace.shared.name, [nf stringFromNumber:@((NSInteger)[self distanceKm])]];
}
@end

UIViewController *QMakePrayer(void) { return [QPrayerVC new]; }
UIViewController *QMakeQibla(void) { return [QQiblaVC new]; }
