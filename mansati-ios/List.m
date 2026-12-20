#import "MN.h"
static NSString *MNLatnDate(NSDate *d) {
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = MNLocale(); f.dateStyle = NSDateFormatterMediumStyle; f.timeStyle = NSDateFormatterShortStyle;
    return [f stringFromDate:d];
}
#import <UserNotifications/UserNotifications.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#pragma mark - قائمتي

@interface MNListVC () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tv;
@property (nonatomic, strong) NSArray<NSDictionary *> *sections;
@property (nonatomic, strong) NSDictionary *mine;          // «مسلسلاتي» فوق
@property (nonatomic, strong) NSArray<NSDictionary *> *groups;   // الباقي في خانة واحدة تحت
@property (nonatomic, copy) NSString *group;
@property (nonatomic) NSInteger mode;                       // 0 مسلسلات، 1 أفلام
@property (nonatomic, strong) NSArray<NSDictionary *> *movies;
@property (nonatomic, strong) UISegmentedControl *modeSC;
@property (nonatomic, strong) UILabel *empty;
@end

@implementation MNListVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = MNBg;
    self.tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    self.tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tv.backgroundColor = MNBg; self.tv.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tv.dataSource = self; self.tv.delegate = self;
    [self.tv registerClass:MNRowCell.class forCellReuseIdentifier:@"r"];
    UIRefreshControl *rc = [UIRefreshControl new]; rc.tintColor = MNDim;
    [rc addTarget:self action:@selector(pull:) forControlEvents:UIControlEventValueChanged];
    self.tv.refreshControl = rc;
    [self.view addSubview:self.tv];
    // مسلسلات | أفلام أعلى القائمة
    self.mode = [NSUserDefaults.standardUserDefaults integerForKey:@"mn_listMode"];
    UIView *hdr = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 52)];
    self.modeSC = [[UISegmentedControl alloc] initWithItems:@[@"مسلسلات", @"أفلام"]];
    self.modeSC.selectedSegmentIndex = self.mode;
    self.modeSC.backgroundColor = MNCard; self.modeSC.selectedSegmentTintColor = MNAccent;
    [self.modeSC setTitleTextAttributes:@{NSForegroundColorAttributeName: MNDim, NSFontAttributeName: MNFont(14, UIFontWeightMedium)} forState:UIControlStateNormal];
    [self.modeSC setTitleTextAttributes:@{NSForegroundColorAttributeName: MNOnAccent, NSFontAttributeName: MNFont(14, UIFontWeightBold)} forState:UIControlStateSelected];
    [self.modeSC addTarget:self action:@selector(pickMode:) forControlEvents:UIControlEventValueChanged];
    self.modeSC.frame = CGRectMake(16, 8, hdr.bounds.size.width - 32, 36);
    self.modeSC.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [hdr addSubview:self.modeSC];
    self.tv.tableHeaderView = hdr;
    self.empty = [UILabel new];
    self.empty.text = @"مفضّلتك فارغة.\nأضف الأفلام والمسلسلات من صفحة العمل بزر «أضف لقائمتي».\nوعلّم الحلقات التي شاهدتها، فيظهر لك هنا ما تكمله وما ينزل قريباً.\n\nعندك نسخة احتياطية؟ استرجعها من الإعدادات ← بياناتي ومشاهداتي.";
    self.empty.textColor = MNDim; self.empty.font = MNFont(16, UIFontWeightMedium); self.empty.numberOfLines = 0; self.empty.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:self.empty];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"chart.bar"] style:UIBarButtonItemStylePlain target:self action:@selector(stats)];
    self.navigationItem.leftBarButtonItem.accessibilityLabel = @"إحصائياتي";
    // 4.0: التقويم والقوائم الخاصة
    UIBarButtonItem *cal = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"calendar"] style:UIBarButtonItemStylePlain target:self action:@selector(openCalendar)];
    cal.accessibilityLabel = @"تقويم الحلقات";
    UIBarButtonItem *lists = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"list.star"] style:UIBarButtonItemStylePlain target:self action:@selector(openLists)];
    lists.accessibilityLabel = @"قوائمي الخاصة";
    self.navigationItem.leftBarButtonItems = @[self.navigationItem.leftBarButtonItem, cal, lists];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.clockwise"] style:UIBarButtonItemStylePlain target:self action:@selector(check)];
    self.navigationItem.rightBarButtonItem.accessibilityLabel = @"البحث عن الجديد";
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:MNListChanged object:nil];
    [self refresh];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    self.empty.frame = CGRectMake(30, CGRectGetMidY(b) - 100, b.size.width - 60, 200);
}
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; [MNAPI.shared refreshShows:NO done:nil]; }
- (void)openCalendar { [self.navigationController pushViewController:[MNCalendarVC new] animated:YES]; }
- (void)openLists { [self.navigationController pushViewController:[MNCustomListsVC new] animated:YES]; }
- (void)stats { [self.navigationController pushViewController:[MNStatsVC new] animated:YES]; }
- (void)pickMode:(UISegmentedControl *)sc {
    self.mode = sc.selectedSegmentIndex;
    [NSUserDefaults.standardUserDefaults setInteger:self.mode forKey:@"mn_listMode"];
    [self refresh];
}
- (void)refresh {
    self.movies = MNMovieSections();
    self.sections = MNFollowSections();
    self.mine = nil;
    NSMutableArray *g = [NSMutableArray array];
    for (NSDictionary *s in self.sections) { if ([s[@"key"] isEqualToString:@"mine"]) self.mine = s; else [g addObject:s]; }
    self.groups = g;
    if (!self.group) self.group = [NSUserDefaults.standardUserDefaults stringForKey:@"mn_listGroup"] ?: @"soon";
    // إذا كانت الخانة المختارة فارغة نفتح أول خانة فيها أعمال
    NSDictionary *cur = [self currentGroup];
    if (![cur[@"items"] count]) for (NSDictionary *s in g) if ([s[@"items"] count]) { self.group = s[@"key"]; break; }
    NSInteger total = [self.mine[@"items"] count]; for (NSDictionary *s in g) total += [s[@"items"] count];
    for (NSDictionary *s in self.movies) total += [s[@"items"] count];
    self.empty.hidden = total > 0;
    self.tv.hidden = total == 0;
    [self.tv reloadData];
}
- (NSDictionary *)currentGroup { for (NSDictionary *s in self.groups) if ([s[@"key"] isEqualToString:self.group]) return s; return self.groups.firstObject; }
- (void)pickGroup:(UISegmentedControl *)sc {
    self.group = self.groups[sc.selectedSegmentIndex][@"key"];
    [NSUserDefaults.standardUserDefaults setObject:self.group forKey:@"mn_listGroup"];
    [UIView performWithoutAnimation:^{ [self.tv reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:(self.mine ? 2 : 1) inSection:0]] withRowAnimation:UITableViewRowAnimationNone]; }];
}
- (void)pull:(UIRefreshControl *)rc {
    [MNAPI.shared refreshShows:YES done:^{ [rc endRefreshing]; [self refresh]; }];
}
- (void)check {
    UIBarButtonItem *b = self.navigationItem.rightBarButtonItem;
    b.enabled = NO;
    [MNAPI.shared checkUpdates:^(NSInteger found) {
        b.enabled = YES;
        [self presentViewController:MNAlert(nil, found ? [NSString stringWithFormat:@"وجدنا جديداً في %@ من قائمتك.", MNCount(found, @"title")] : @"لا يوجد جديد في قائمتك حالياً.") animated:YES completion:nil];
    }];
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return self.mode == 1 ? self.movies.count : (self.mine ? 1 : 0) + 2; }
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    BOOL isSwitch = self.mode == 0 && ip.row == (self.mine ? 1 : 0);
    return isSwitch ? 58 : 40 + 150 + 14;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSInteger r = self.mode == 1 ? 1 : ip.row - (self.mine ? 1 : 0);
    if (r == 0) {   // مفتاح التنقل بين الخانات
        UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"sw"];
        UISegmentedControl *sc;
        if (!c) {
            c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"sw"];
            c.backgroundColor = MNBg; c.selectionStyle = UITableViewCellSelectionStyleNone;
            sc = [UISegmentedControl new]; sc.tag = 9;
            sc.backgroundColor = MNCard; sc.selectedSegmentTintColor = MNAccent;
            [sc setTitleTextAttributes:@{NSForegroundColorAttributeName: MNDim, NSFontAttributeName: MNFont(13, UIFontWeightMedium)} forState:UIControlStateNormal];
            [sc setTitleTextAttributes:@{NSForegroundColorAttributeName: MNOnAccent, NSFontAttributeName: MNFont(13, UIFontWeightBold)} forState:UIControlStateSelected];
            [sc addTarget:self action:@selector(pickGroup:) forControlEvents:UIControlEventValueChanged];
            sc.translatesAutoresizingMaskIntoConstraints = NO;
            [c.contentView addSubview:sc];
            [NSLayoutConstraint activateConstraints:@[[sc.leadingAnchor constraintEqualToAnchor:c.contentView.leadingAnchor constant:16], [sc.trailingAnchor constraintEqualToAnchor:c.contentView.trailingAnchor constant:-16],
                                                      [sc.centerYAnchor constraintEqualToAnchor:c.contentView.centerYAnchor], [sc.heightAnchor constraintEqualToConstant:36]]];
        }
        sc = [c.contentView viewWithTag:9];
        [sc removeAllSegments];
        NSDictionary *names = @{@"soon": @"قريباً", @"waiting": @"بلا موعد", @"notstarted": @"لم أبدأها", @"watched": @"شاهدته"};
        for (NSUInteger i = 0; i < self.groups.count; i++) {
            NSDictionary *s = self.groups[i];
            NSUInteger n = [s[@"items"] count];
            [sc insertSegmentWithTitle:n ? [NSString stringWithFormat:@"%@ %lu", names[s[@"key"]] ?: s[@"title"], (unsigned long)n] : names[s[@"key"]] atIndex:i animated:NO];
            if ([s[@"key"] isEqualToString:self.group]) sc.selectedSegmentIndex = i;
        }
        return c;
    }
    MNRowCell *c = [tv dequeueReusableCellWithIdentifier:@"r" forIndexPath:ip];
    NSDictionary *s = self.mode == 1 ? self.movies[ip.row] : r < 0 ? self.mine : [self currentGroup];
    c.head.text = [NSString stringWithFormat:@"%@ (%lu)", s[@"title"], (unsigned long)[s[@"items"] count]];
    c.logo.image = nil; c.logo.accessibilityIdentifier = nil;
    c.items = s[@"items"];
    [c.spin stopAnimating];
    c.note.text = [s[@"items"] count] ? nil : ([s[@"key"] hasSuffix:@"soon"] ? @"لا يوجد شيء قادم في قائمتك حالياً." : @"لا يوجد شيء هنا حالياً.");
    c.all.hidden = [s[@"items"] count] <= 3;
    c.all.accessibilityIdentifier = s[@"key"];
    [c.all removeTarget:nil action:NULL forControlEvents:UIControlEventAllEvents];
    [c.all addTarget:self action:@selector(showAll:) forControlEvents:UIControlEventTouchUpInside];
    __weak typeof(self) w = self;
    c.onPick = ^(MNTitle *t) { [w.navigationController pushViewController:[[MNDetailVC alloc] initWithTitle:t] animated:YES]; };
    [c setNeedsLayout];
    return c;
}
- (void)showAll:(UIButton *)b {
    NSDictionary *s = nil; for (NSDictionary *x in [self.sections arrayByAddingObjectsFromArray:self.movies]) if ([x[@"key"] isEqualToString:b.accessibilityIdentifier]) s = x;
    if (!s) return;
    [self.navigationController pushViewController:[[MNGridVC alloc] initWithItems:s[@"items"] title:s[@"title"]] animated:YES];
}
@end

#pragma mark - الإعدادات

@interface MNSettingsVC () <UIDocumentPickerDelegate>
@property (nonatomic) NSInteger pickMode;   // 1 مجلد، 2 استرجاع، 3 سجل نتفليكس
@property (nonatomic, strong) NSArray<NSDictionary *> *packages;
@property (nonatomic, copy) NSString *filter;
@property (nonatomic) BOOL showAll;
@end

@implementation MNSettingsVC
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MNBg;
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"c"];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reloadPk) name:MNPlatformsChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self.tableView selector:@selector(reloadData) name:MNCloudChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self.tableView selector:@selector(reloadData) name:MNRatingsReady object:nil];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"ترتيب" style:UIBarButtonItemStylePlain target:self action:@selector(toggleEdit)];
    [self reloadPk];
    if (!MNAPI.shared.allPackages.count) [MNAPI.shared loadPackages:^(NSString *e) { [self reloadPk]; }];
}
- (void)reloadPk {
    NSArray *mine = MNStore.shared.platforms;
    NSMutableArray *sel = [NSMutableArray array], *rest = [NSMutableArray array];
    for (NSString *c in mine) { NSDictionary *p = [MNStore.shared packageInfo:c]; if (p) [sel addObject:p]; }
    for (NSDictionary *p in MNAPI.shared.allPackages) if (![mine containsObject:p[@"shortName"]]) [rest addObject:p];   // 3.6.1: كانت القائمة فاضية مع المصدر الجديد
    self.packages = [sel arrayByAddingObjectsFromArray:rest];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 6; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    if (s == 3) return @"حسابي والمزامنة";
    if (s > 3) s--;
    return @[@"منصاتي (اشتراكاتي)", @"العرض", @"التنبيهات", @"بياناتي ومشاهداتي", @"عن التطبيق"][s];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s == 3) {
        MNCloud *cl = MNCloud.shared;
        if (!cl.available) return @"تسجيل الدخول غير مفعّل في هذه النسخة بعد.";
        if (!cl.signedIn) return @"سجّل الدخول بحسابك في قوقل، فتنحفظ مفضّلتك ومشاهداتك وحلقاتك وتقييماتك في السحابة، وترجع لك لو غيّرت الجوال أو حذفت التطبيق، وتتزامن بين أجهزتك. التطبيق يشتغل عادي بدون تسجيل دخول.";
        NSDate *d = cl.lastSync;
        return d ? [NSString stringWithFormat:@"تتزامن بياناتك تلقائياً بعد كل تغيير. آخر مزامنة: %@.", MNLatnDate(d)] : @"تتزامن بياناتك تلقائياً بعد كل تغيير.";
    }
    if (s > 3) s--;
    if (s == 0) return @"المنصات المختارة تظهر في الرئيسية، ويقتصر البحث عليها. رتّبها بالسحب حسب أهميتها عندك.";
    if (s == 1) return @"الدولة تحدد المنصات والأعمال المتوفرة لك.";
    if (s == 2) return @"يفحص التطبيق قائمتك من وقت لآخر، وينبهك عند نزول حلقة أو موسم جديد، أو إذا صار عمل متاحاً على منصاتك، أو قبل أن يغادرها.";
    if (s == 3) {
        NSDate *d = MNStore.shared.lastBackup;
        NSString *last = d ? [NSString stringWithFormat:@"آخر نسخة: %@.", MNLatnDate(d)] : @"";
        return [NSString stringWithFormat:@"اختر مجلداً في آي كلاود درايف أو «ملفاتي»، فيحفظ التطبيق نسخة من مفضّلتك وكل ما شاهدته تلقائياً بعد كل تغيير. وإذا حذفت التطبيق أو ثبّت نسخة جديدة، استرجعها من «استرجاع من نسخة». %@", last];
    }
    if (s == 4) {
        NSDateFormatter *f = [NSDateFormatter new];
        f.locale = MNLocale(); f.dateStyle = NSDateFormatterMediumStyle; f.timeStyle = NSDateFormatterShortStyle;
        NSDate *r = MNRatings.ready ? MNRatings.updated : nil;
        return [NSString stringWithFormat:@"البيانات من قاعدة بيانات الأفلام الرسمية، والتقييمات من ملف آي إم دي بي الرسمي الذي يتحدّث يومياً. %@\nربط الودجت: %@.", r ? [NSString stringWithFormat:@"آخر تحديث للتقييمات: %@.", [f stringFromDate:r]] : @"جاري تحميل التقييمات لأول مرة…", MNWidgetChannels()];
    }
    return nil;
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if (s == 3) return !MNCloud.shared.available ? 1 : MNCloud.shared.signedIn ? 4 : 1;
    if (s > 3) s--;
    if (s == 0) { NSInteger mine = MNStore.shared.platforms.count; return (self.showAll ? self.packages.count : MIN(self.packages.count, MAX(mine, 4) + 4)) + 1; }
    if (s == 1) return 4;
    if (s == 2) return 2;
    if (s == 3) return 5;
    return 2;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    c.backgroundColor = MNCard; c.textLabel.textColor = MNText; c.textLabel.font = MNFont(16, UIFontWeightMedium);
    c.detailTextLabel.textColor = MNDim;
    c.tintColor = MNAccent;
    if (ip.section == 3) {
        MNCloud *cl = MNCloud.shared;
        c.imageView.tintColor = MNAccent;
        if (!cl.signedIn) {
            c.textLabel.text = @"تسجيل الدخول بقوقل";
            c.imageView.image = [UIImage systemImageNamed:@"person.crop.circle.badge.plus"];
            c.textLabel.textColor = cl.available ? MNAccent : MNDim;
            if (!cl.available) c.selectionStyle = UITableViewCellSelectionStyleNone;
            return c;
        }
        if (ip.row == 0) {
            c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
            c.backgroundColor = MNCard; c.textLabel.textColor = MNText; c.textLabel.font = MNFont(16, UIFontWeightSemibold);
            c.detailTextLabel.textColor = MNDim;
            c.textLabel.text = cl.name.length ? cl.name : @"حسابي";
            c.detailTextLabel.text = cl.email;
            c.imageView.image = [UIImage systemImageNamed:@"person.crop.circle.fill.badge.checkmark"]; c.imageView.tintColor = UIColor.systemGreenColor;
            c.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (ip.row == 1) {
            c.textLabel.text = @"مزامنة الآن"; c.imageView.image = [UIImage systemImageNamed:@"arrow.triangle.2.circlepath"];
        } else if (ip.row == 2) {
            c.textLabel.text = @"تسجيل الخروج"; c.imageView.image = [UIImage systemImageNamed:@"rectangle.portrait.and.arrow.right"];
        } else {
            c.textLabel.text = @"حذف حسابي وبياناتي من السحابة"; c.textLabel.textColor = UIColor.systemRedColor;
            c.imageView.image = [UIImage systemImageNamed:@"trash"]; c.imageView.tintColor = UIColor.systemRedColor;
        }
        return c;
    }
    if (ip.section > 3) ip = [NSIndexPath indexPathForRow:ip.row inSection:ip.section - 1];
    if (ip.section == 0) {
        NSInteger rows = [self tableView:tv numberOfRowsInSection:0];
        if (ip.row == rows - 1) {
            c.textLabel.text = self.showAll ? @"عرض أقل" : [NSString stringWithFormat:@"كل المنصات (%lu)", (unsigned long)self.packages.count];
            c.textLabel.textColor = MNAccent;
            if (!self.packages.count) c.textLabel.text = @"جارٍ تحميل المنصات…";
            return c;
        }
        NSDictionary *p = self.packages[ip.row];
        c.textLabel.text = MNPlatformName(p[@"name"]);
        if (![c.textLabel.text isEqualToString:p[@"name"]]) c.detailTextLabel.text = p[@"name"];
        c.imageView.layer.cornerRadius = 8; c.imageView.clipsToBounds = YES;
        c.imageView.image = [self blank];
        MNImage(c.imageView, p[@"icon"], 32);
        c.accessoryType = [MNStore.shared.platforms containsObject:p[@"shortName"]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        return c;
    }
    if (ip.section == 1) {
        if (ip.row == 0) {
            c.textLabel.text = @"الدولة";
            NSString *cc = MNStore.shared.country;
            NSString *n = cc; for (NSArray *x in [self countryChoices]) if ([x[0] isEqualToString:cc]) n = x[1];
            c.detailTextLabel.text = [NSString stringWithFormat:@"%@ %@", MNFlag(cc), n];
            c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (ip.row == 3) {
            // 4.4: لغة التطبيق
            c.textLabel.text = @"اللغة";
            UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"العربية", @"English"]];
            seg.selectedSegmentIndex = MNLang(); seg.selectedSegmentTintColor = MNAccent;
            [seg setTitleTextAttributes:@{NSForegroundColorAttributeName: MNOnAccent, NSFontAttributeName: MNFont(13, UIFontWeightBold)} forState:UIControlStateSelected];
            [seg setTitleTextAttributes:@{NSForegroundColorAttributeName: MNText, NSFontAttributeName: MNFont(13, UIFontWeightMedium)} forState:UIControlStateNormal];
            [seg sizeToFit];
            [seg addTarget:self action:@selector(langPicked:) forControlEvents:UIControlEventValueChanged];
            c.accessoryView = seg; c.selectionStyle = UITableViewCellSelectionStyleNone;
        } else if (ip.row == 2) {
            // 4.0: المظهر نهار/ليل
            c.textLabel.text = @"المظهر";
            UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"حسب الجوال", @"ليل", @"نهار"]];
            seg.selectedSegmentIndex = MNThemeMode(); seg.selectedSegmentTintColor = MNAccent;
            [seg setTitleTextAttributes:@{NSForegroundColorAttributeName: MNOnAccent, NSFontAttributeName: MNFont(13, UIFontWeightBold)} forState:UIControlStateSelected];
            [seg setTitleTextAttributes:@{NSForegroundColorAttributeName: MNText, NSFontAttributeName: MNFont(13, UIFontWeightMedium)} forState:UIControlStateNormal];
            [seg sizeToFit];
            [seg addTarget:self action:@selector(themePicked:) forControlEvents:UIControlEventValueChanged];
            c.accessoryView = seg; c.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            c.textLabel.text = @"إظهار الإيجار والشراء";
            UISwitch *s = [UISwitch new]; s.on = MNStore.shared.includeRent; s.onTintColor = MNAccent;
            [s addTarget:self action:@selector(rentChanged:) forControlEvents:UIControlEventValueChanged];
            c.accessoryView = s; c.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        return c;
    }
    if (ip.section == 2) {
        if (ip.row == 0) {
            c.textLabel.text = @"تنبيه عند نزول الجديد";
            UISwitch *s = [UISwitch new]; s.on = MNStore.shared.notify; s.onTintColor = MNAccent;
            [s addTarget:self action:@selector(notifyChanged:) forControlEvents:UIControlEventValueChanged];
            c.accessoryView = s; c.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            c.textLabel.text = @"افحص قائمتي الآن";
            c.textLabel.textColor = MNAccent;
        }
        return c;
    }
    if (ip.section == 3) {
        NSArray *t = @[@"إحصائياتي", @"النسخ الاحتياطي التلقائي", @"حفظ نسخة الآن", @"استرجاع من نسخة", @"استيراد سجل نتفليكس"];
        NSArray *ic = @[@"chart.bar.fill", @"icloud.and.arrow.up", @"square.and.arrow.down", @"arrow.counterclockwise.icloud", @"square.and.arrow.down.on.square"];
        c.textLabel.text = t[ip.row];
        c.imageView.image = [UIImage systemImageNamed:ic[ip.row]];
        c.imageView.tintColor = MNAccent;
        if (ip.row == 1) c.detailTextLabel.text = MNStore.shared.backupFolderName ?: @"غير مفعّل";
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return c;
    }
    if (ip.row == 0) {
        c.textLabel.text = @"الإصدار";
        c.detailTextLabel.text = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        c.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        c.textLabel.text = @"مسح الصور المحفوظة";
        c.textLabel.textColor = MNAccent;
    }
    return c;
}
- (UIImage *)blank {
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(32, 32)] imageWithActions:^(UIGraphicsImageRendererContext *x) { [MNCard2 setFill]; UIRectFill(CGRectMake(0, 0, 32, 32)); }];
}
- (NSArray *)countryChoices {
    return @[@[@"AE", @"الإمارات"], @[@"SA", @"السعودية"], @[@"KW", @"الكويت"], @[@"QA", @"قطر"], @[@"BH", @"البحرين"], @[@"OM", @"عُمان"], @[@"EG", @"مصر"], @[@"JO", @"الأردن"], @[@"LB", @"لبنان"], @[@"US", @"أمريكا"], @[@"GB", @"بريطانيا"]];
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 3) { [self accountRow:ip.row from:[tv cellForRowAtIndexPath:ip]]; return; }
    if (ip.section > 3) ip = [NSIndexPath indexPathForRow:ip.row inSection:ip.section - 1];
    if (ip.section == 0) {
        NSInteger rows = [self tableView:tv numberOfRowsInSection:0];
        if (ip.row == rows - 1) { self.showAll = !self.showAll; [tv reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationAutomatic]; return; }
        NSString *code = self.packages[ip.row][@"shortName"];
        NSMutableArray *m = [MNStore.shared.platforms mutableCopy];
        if ([m containsObject:code]) {
            if (m.count == 1) { [self presentViewController:MNAlert(nil, @"اختر منصة واحدة على الأقل.") animated:YES completion:nil]; return; }
            [m removeObject:code];
        } else [m addObject:code];
        MNStore.shared.platforms = m;
        [[UISelectionFeedbackGenerator new] selectionChanged];
        return;
    }
    if (ip.section == 1 && ip.row == 0) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"الدولة" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        for (NSArray *x in [self countryChoices]) {
            [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@ %@", MNFlag(x[0]), x[1]] style:UIAlertActionStyleDefault handler:^(UIAlertAction *y) {
                if ([x[0] isEqualToString:MNStore.shared.country]) return;
                MNStore.shared.country = x[0];
                [MNAPI.shared loadPackages:^(NSString *e) { [self reloadPk]; [NSNotificationCenter.defaultCenter postNotificationName:MNPlatformsChanged object:nil]; }];
                [self.tableView reloadData];
            }]];
        }
        [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
        a.popoverPresentationController.sourceView = [tv cellForRowAtIndexPath:ip];
        a.popoverPresentationController.sourceRect = [tv cellForRowAtIndexPath:ip].bounds;
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    if (ip.section == 2 && ip.row == 1) {
        [MNAPI.shared checkUpdates:^(NSInteger found) {
            [self presentViewController:MNAlert(nil, found ? [NSString stringWithFormat:@"وجدنا جديداً في %@ من قائمتك.", MNCount(found, @"title")] : @"لا يوجد جديد في قائمتك حالياً.") animated:YES completion:nil];
        }];
        return;
    }
    if (ip.section == 3) { [self dataRow:ip.row from:[tv cellForRowAtIndexPath:ip]]; return; }
    if (ip.section == 4 && ip.row == 1) {
        NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"img"];
        [NSFileManager.defaultManager removeItemAtPath:dir error:nil];
        [self presentViewController:MNAlert(nil, @"تم مسح الصور المحفوظة.") animated:YES completion:nil];
    }
}

#pragma mark حسابي
- (void)accountRow:(NSInteger)row from:(UIView *)src {
    MNCloud *cl = MNCloud.shared;
    if (!cl.available) return;
    void (^show)(NSString *, NSString *) = ^(NSString *err, NSString *ok) {
        if (err) [self presentViewController:MNAlert(nil, err) animated:YES completion:nil];
        else if (ok) [self presentViewController:MNAlert(nil, ok) animated:YES completion:nil];
        [self.tableView reloadData];
    };
    if (!cl.signedIn) { [cl signIn:^(NSString *err) { show(err, cl.signedIn && !err ? @"تم تسجيل الدخول ✓\nبياناتك الحين محفوظة في حسابك وتتزامن تلقائياً." : nil); }]; return; }
    if (row == 1) { [cl syncNow:^(NSString *err) { show(err, @"تمت المزامنة ✓"); }]; return; }
    if (row == 2) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"تسجيل الخروج؟" message:@"بياناتك تبقى على هذا الجهاز وفي حسابك، وترجع تتزامن لما تسجّل الدخول مرة ثانية." preferredStyle:UIAlertControllerStyleActionSheet];
        [a addAction:[UIAlertAction actionWithTitle:@"تسجيل الخروج" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { [cl signOut]; }]];
        [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
        a.popoverPresentationController.sourceView = src; a.popoverPresentationController.sourceRect = src.bounds;
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    if (row == 3) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"حذف حسابي؟" message:@"بيتم حذف حسابك وكل بياناتك من السحابة نهائياً. البيانات اللي على هذا الجهاز تبقى." preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
        [a addAction:[UIAlertAction actionWithTitle:@"حذف نهائياً" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { [cl deleteAccount:^(NSString *err) { show(err, @"تم حذف حسابك وبياناته من السحابة."); }]; }]];
        [self presentViewController:a animated:YES completion:nil];
    }
}

#pragma mark بياناتي
- (void)dataRow:(NSInteger)row from:(UIView *)src {
    if (row == 0) { [self.navigationController pushViewController:[MNStatsVC new] animated:YES]; return; }
    if (row == 1) {
        if (MNStore.shared.backupFolderName) {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"النسخ الاحتياطي التلقائي" message:[NSString stringWithFormat:@"يحفظ الآن في مجلد «%@».", MNStore.shared.backupFolderName] preferredStyle:UIAlertControllerStyleActionSheet];
            [a addAction:[UIAlertAction actionWithTitle:@"تغيير المجلد" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self pick:1]; }]];
            [a addAction:[UIAlertAction actionWithTitle:@"إيقاف النسخ التلقائي" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { [MNStore.shared setBackupFolder:nil]; [self.tableView reloadData]; }]];
            [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
            a.popoverPresentationController.sourceView = src; a.popoverPresentationController.sourceRect = src.bounds;
            [self presentViewController:a animated:YES completion:nil];
        } else [self pick:1];
        return;
    }
    if (row == 2) {
        // يحفظ ملفاً حيث تريد (ملفاتي، آي كلاود، أو ترسله لنفسك)
        NSDateFormatter *f = [NSDateFormatter new]; f.dateFormat = @"yyyy-MM-dd"; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        NSURL *u = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"منصاتي-نسخة-%@.json", [f stringFromDate:NSDate.date]]]];
        [MNStore.shared.backupData writeToURL:u atomically:YES];
        UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForExportingURLs:@[u] asCopy:YES];
        p.delegate = self; self.pickMode = 0;
        [self presentViewController:p animated:YES completion:nil];
        if (MNStore.shared.backupFolderName) [MNStore.shared backupNow];
        return;
    }
    if (row == 3) { [self pick:2]; return; }
    if (row == 4) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"استيراد سجل نتفليكس" message:@"1. افتح موقع نتفليكس من المتصفح، ثم الحساب ← الملف الشخصي ← نشاط المشاهدة.\n2. في أسفل الصفحة اضغط «تنزيل الكل» فيُحفظ ملف السجل.\n3. ارجع هنا واختر الملف، فيعلّم التطبيق كل ما شاهدته تلقائياً." preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
        [a addAction:[UIAlertAction actionWithTitle:@"افتح صفحة نشاط المشاهدة" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://www.netflix.com/viewingactivity"] options:@{} completionHandler:nil]; }]];
        [a addAction:[UIAlertAction actionWithTitle:@"اختر الملف" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self pick:3]; }]];
        [self presentViewController:a animated:YES completion:nil];
    }
}
- (void)pick:(NSInteger)mode {
    self.pickMode = mode;
    NSArray *types = mode == 1 ? @[UTTypeFolder] : mode == 2 ? @[UTTypeJSON, UTTypeData] : @[UTTypeCommaSeparatedText, UTTypePlainText, UTTypeData];
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:mode != 1];
    p.delegate = self;
    [self presentViewController:p animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *u = urls.firstObject;
    if (!u || self.pickMode == 0) { if (self.pickMode == 0 && u) [self presentViewController:MNAlert(nil, @"تم حفظ النسخة الاحتياطية.") animated:YES completion:nil]; return; }
    if (self.pickMode == 1) {
        [MNStore.shared setBackupFolder:u];
        [self.tableView reloadData];
        [self presentViewController:MNAlert(@"تم التفعيل", [NSString stringWithFormat:@"يحفظ التطبيق نسخة تلقائياً في «%@» بعد كل تغيير.", u.lastPathComponent]) animated:YES completion:nil];
        return;
    }
    BOOL acc = [u startAccessingSecurityScopedResource];
    NSData *d = [NSData dataWithContentsOfURL:u];
    if (acc) [u stopAccessingSecurityScopedResource];
    if (self.pickMode == 2) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"استرجاع النسخة" message:@"تدمجها مع بياناتك الحالية، أو تستبدلها بالكامل؟" preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"دمج (أنصح به)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self restore:d merge:YES]; }]];
        [a addAction:[UIAlertAction actionWithTitle:@"استبدال" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { [self restore:d merge:NO]; }]];
        [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    NSString *csv = d ? ([[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] ?: [[NSString alloc] initWithData:d encoding:NSUTF16StringEncoding]) : nil;
    if (!csv.length) { [self presentViewController:MNAlert(nil, @"تعذّرت قراءة الملف.") animated:YES completion:nil]; return; }
    UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:[[MNImportVC alloc] initWithCSV:csv]];
    n.modalInPresentation = YES;
    UIViewController *wrap = MNRTL(n); wrap.modalInPresentation = YES;
    [self presentViewController:wrap animated:YES completion:nil];
}
- (void)restore:(NSData *)d merge:(BOOL)merge {
    NSString *err = [MNStore.shared restore:d merge:merge];
    [self reloadPk];
    if (!err) [MNAPI.shared refreshShows:YES done:nil];
    [self presentViewController:MNAlert(nil, err ?: @"تم استرجاع مشاهداتك ومفضّلتك ✓") animated:YES completion:nil];
}

// ترتيب المنصات المختارة بالسحب
- (BOOL)tableView:(UITableView *)tv canMoveRowAtIndexPath:(NSIndexPath *)ip { return ip.section == 0 && ip.row < (NSInteger)MNStore.shared.platforms.count; }
- (NSIndexPath *)tableView:(UITableView *)tv targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)from toProposedIndexPath:(NSIndexPath *)to {
    NSInteger maxRow = MNStore.shared.platforms.count - 1;
    if (to.section != 0) return [NSIndexPath indexPathForRow:maxRow inSection:0];
    return [NSIndexPath indexPathForRow:MIN(to.row, maxRow) inSection:0];
}
- (void)tableView:(UITableView *)tv moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    NSMutableArray *m = [MNStore.shared.platforms mutableCopy];
    NSString *x = m[from.row]; [m removeObjectAtIndex:from.row]; [m insertObject:x atIndex:to.row];
    MNStore.shared.platforms = m;
}
- (BOOL)tableView:(UITableView *)tv shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)ip { return NO; }
- (UITableViewCellEditingStyle)tableView:(UITableView *)tv editingStyleForRowAtIndexPath:(NSIndexPath *)ip { return UITableViewCellEditingStyleNone; }
- (void)toggleEdit {
    [self setEditing:!self.editing animated:YES];
    self.navigationItem.rightBarButtonItem.title = self.editing ? @"تم" : @"ترتيب";
    self.navigationItem.rightBarButtonItem.style = self.editing ? UIBarButtonItemStyleDone : UIBarButtonItemStylePlain;
}

- (void)rentChanged:(UISwitch *)s { MNStore.shared.includeRent = s.on; [NSNotificationCenter.defaultCenter postNotificationName:MNPlatformsChanged object:nil]; }
- (void)langPicked:(UISegmentedControl *)s { [[UISelectionFeedbackGenerator new] selectionChanged]; MNSetLang(s.selectedSegmentIndex); }
- (void)themePicked:(UISegmentedControl *)s { [[UISelectionFeedbackGenerator new] selectionChanged]; MNSetThemeMode(s.selectedSegmentIndex); }
- (void)notifyChanged:(UISwitch *)s {
    MNStore.shared.notify = s.on;
    if (s.on) [UNUserNotificationCenter.currentNotificationCenter requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound | UNAuthorizationOptionBadge completionHandler:^(BOOL g, NSError *e) {}];
}
@end

#pragma mark - أقسام المتابعة

static NSString *shortCode(NSDictionary *e) { return e ? [NSString stringWithFormat:@"م%@ · ح%@", e[@"s"], e[@"n"]] : @""; }
static MNTitle *copyOf(MNTitle *t) { return [MNTitle fromDict:t.dict]; }

// موعد آخر حلقة في الموسم (حتى تعرف متى ينتهي)
static NSString *finaleNote(MNStore *st, NSString *jwid, NSDictionary *up) {
    NSDictionary *last = nil;
    for (NSDictionary *e in [st episodesOf:jwid]) if ([e[@"s"] isEqual:up[@"s"]]) last = e;
    if (!last || [last[@"id"] isEqual:up[@"id"]]) return @" · الأخيرة";
    NSInteger d = MNDaysUntil(last[@"date"]);
    if (d == NSNotFound || d < 0) return @"";
    return [NSString stringWithFormat:@" · تنتهي بعد %ld %@", (long)(d < 7 ? d : d / 7), d < 7 ? (d == 1 ? @"يوم" : @"أيام") : (d / 7 == 1 ? @"أسبوع" : @"أسابيع")];
}

// أقسام المتابعة:
// «مسلسلاتي» = كل ما أتابعه (3.2.2، اختيار المستخدم): الحلقات الجديدة أولاً، ثم الأقرب موعداً
//   (أي موعد معروف مهما بعُد)، ثم ما ينتظر موسماً جديداً بلا موعد في آخر القسم
// «قريباً» = مسلسلات لم أبدأها ويبدأ عرضها قريباً
// «تابع المشاهدة» = مسلسلات بدأتها ولم أكملها بدون جديد
// «لم أبدأها بعد» و«شاهدته»
static NSString *newCount(NSInteger n) {   // 4.7: «باقي» بدل «جديدة» — العدد هو اللي ما شفته
    if (n == 1) return @"باقي حلقة";
    if (n == 2) return @"باقي حلقتان";
    if (n <= 10) return [NSString stringWithFormat:@"باقي %ld حلقات", (long)n];
    return [NSString stringWithFormat:@"باقي %ld حلقة", (long)n];
}
// أفلام قائمتي: بسيطة — لم أشاهده (المتاح على منصاتي أولاً)، قريباً (لم يصدر بعد، بالعد التنازلي)، شاهدته
NSArray<NSDictionary *> *MNMovieSections(void) {
    MNStore *st = MNStore.shared;
    NSMutableArray *ready = [NSMutableArray array], *soon = [NSMutableArray array];
    NSInteger thisYear = [NSCalendar.currentCalendar component:NSCalendarUnitYear fromDate:NSDate.date];
    NSDateFormatter *out = [NSDateFormatter new]; out.locale = MNLocale(); out.dateFormat = @"d MMMM yyyy";
    NSDateFormatter *in = [NSDateFormatter new]; in.dateFormat = @"yyyy-MM-dd"; in.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    NSInteger i = 0;
    for (MNTitle *t in [st list:NO]) {
        if (t.isShow || [st watched:t.jwid]) continue;
        MNTitle *c = copyOf(t);
        NSInteger d = MNDaysUntil(t.released);
        if ((d != NSNotFound && d > 0) || (!t.released && t.year > thisYear)) {
            if (d != NSNotFound && d > 0) { c.badge = MNCountdown(d); c.badgeSoon = YES; NSDate *rd = [in dateFromString:t.released]; c.note = rd ? [@"يصدر " stringByAppendingString:[out stringFromDate:rd]] : nil; }
            else c.note = [NSString stringWithFormat:@"يصدر %ld", (long)t.year];
            [soon addObject:@[@(d != NSNotFound ? d : 100000), c]];
            continue;
        }
        [ready addObject:@[@(t.myOffers.count ? 0 : 1), @(i++), c]];
    }
    [ready sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { NSComparisonResult r = [a[0] compare:b[0]]; return r != NSOrderedSame ? r : [a[1] compare:b[1]]; }];
    [soon sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [a[0] compare:b[0]]; }];
    NSMutableArray *r = [NSMutableArray array], *s = [NSMutableArray array];
    for (NSArray *x in ready) [r addObject:x.lastObject];
    for (NSArray *x in soon) [s addObject:x.lastObject];
    NSArray *w = [[st list:YES] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(MNTitle *t, id b) { return !t.isShow; }]];
    return @[@{@"key": @"m_ready", @"title": @"لم أشاهده", @"items": r},
             @{@"key": @"m_soon", @"title": @"قريباً", @"items": s},
             @{@"key": @"m_watched", @"title": @"شاهدته", @"items": w}];
}
NSArray<NSDictionary *> *MNFollowSections(void) {
    MNStore *st = MNStore.shared;
    const NSInteger kSoon = 10, kFresh = 30;
    NSArray *fav = [st list:NO];
    NSMutableSet *favIds = [NSMutableSet set]; for (MNTitle *t in fav) [favIds addObject:t.jwid];
    NSMutableArray *watchedShows = [NSMutableArray array];
    for (MNTitle *t in [st list:YES]) if (t.isShow && ![favIds containsObject:t.jwid]) [watchedShows addObject:t];
    for (MNTitle *t in fav) if (t.isShow && [st watched:t.jwid]) [watchedShows addObject:t];
    NSMutableArray *mine = [NSMutableArray array], *soon = [NSMutableArray array], *cont = [NSMutableArray array], *notStarted = [NSMutableArray array];

    // «مسلسلاتي» (فوق): ما أتابعه فعلاً — جديد لم أشاهده، ثم ما بدأته وتوقفت فيه ولو قديماً، ثم حلقة قادمة خلال أسبوعين
    // «قريباً»: موعد رسمي أبعد من أسبوعين (موسم جديد أو حلقة بعد 20 أو 30 أو 100 يوم)
    // «بلا موعد»: شاهدت كل المتوفر ولا يوجد تاريخ رسمي بعد
    const NSInteger kNear = 14;
    void (^follow)(MNTitle *, BOOL) = ^(MNTitle *t, BOOL finished) {
        NSInteger unseen = 0, freshest = NSNotFound; NSString *freshId = nil;
        for (NSDictionary *e in [st episodesOf:t.jwid]) {
            NSInteger d = MNDaysUntil(e[@"date"]);
            if (d == NSNotFound || d > 0 || [st episodeSeen:e[@"id"]]) continue;
            unseen++;
            if (freshest == NSNotFound || -d < freshest) { freshest = -d; freshId = e[@"id"]; }
        }
        NSDictionary *next = [st nextEpisode:t.jwid], *up = [st upcomingEpisode:t.jwid];
        NSInteger ud = MNDaysUntil(up[@"date"]);
        BOOL hasUp = up && ud != NSNotFound && ud >= 1;
        MNTitle *c = copyOf(t);
        if (unseen > 0) {
            BOOL fresh = freshest <= kFresh || [st hasNew:t.jwid] || finished;
            c.badge = fresh ? (finished && [next[@"n"] integerValue] == 1 ? @"موسم جديد" : newCount(unseen)) : nil;
            if (freshest <= 1) {   // 4.7: حلقة نزلت اليوم أو أمس — شارة صفراء + «باقي N»
                c.badgeDay = freshest == 0 ? 1 : 2;
                c.badge = [NSString stringWithFormat:@"باقي %ld", (long)unseen];
            }
            c.note = [@"التالية: " stringByAppendingString:shortCode(next)];
            // 3.8: آخر ما شاهدته أولاً (يمين الشريط) — أي حلقة تعلّم عليها تنقل المسلسل للبداية
            // 3.10: الترتيب بآخر حدث: آخر حلقة علّمت عليها، أو نزول حلقة جديدة لم تشاهدها — الأحدث يمين
            // 4.5: وقت نزول الحلقة = بداية يوم نزولها (مو «الآن»)، عشان أي حلقة تعلّم عليها اليوم تتقدّم على حلقة نزلت اليوم
            double today0 = [NSCalendar.currentCalendar startOfDayForDate:NSDate.date].timeIntervalSince1970;
            double newEp = freshest == NSNotFound ? 0 : today0 - freshest * 86400.0;
            // 4.6: المصدر يعطي يوم النزول بدون ساعة، فنحفظ اللحظة اللي اكتشف فيها التطبيق الحلقة الجديدة
            // (حلقة نزلت اليوم بعد ما علّمت على مسلسل ثاني تنقل مسلسلها لليمين، والعكس)
            if (freshId && freshest == 0) {
                NSMutableDictionary *fs = [st.state[@"epFirst"] isKindOfClass:NSMutableDictionary.class] ? st.state[@"epFirst"] : nil;
                if (!fs) { fs = [NSMutableDictionary dictionaryWithDictionary:[st.state[@"epFirst"] isKindOfClass:NSDictionary.class] ? st.state[@"epFirst"] : @{}]; st.state[@"epFirst"] = fs; }
                if (!fs[freshId]) fs[freshId] = @([NSUserDefaults.standardUserDefaults boolForKey:@"mn_epFirstInit"] ? NSDate.date.timeIntervalSince1970 : today0);
                newEp = MAX(newEp, [fs[freshId] doubleValue]);
            }
            [mine addObject:@[@0, @(-MAX([st activity:t.jwid], newEp)), c]];
            return;
        }
        if (hasUp) {
            c.badge = MNCountdown(ud); c.badgeSoon = YES;
            c.note = [up[@"n"] integerValue] == 1 ? [@"موسم جديد · " stringByAppendingString:shortCode(up)] : [shortCode(up) stringByAppendingString:finaleNote(st, t.jwid, up)];
            if (ud <= kNear) [mine addObject:@[@1, @(ud), c]];   // بعدها: الحلقات القادمة، الأقرب أولاً
            else if (ud <= 730) [soon addObject:@[@(ud), c]];
            return;
        }
        // شاهدت كل المتوفر ولا يوجد موعد رسمي
        NSString *status = [st.track[t.jwid] isKindOfClass:NSDictionary.class] ? st.track[t.jwid][@"status"] : nil;
        if ([status isEqualToString:@"In Production"] || [status isEqualToString:@"Returning Series"]) {
            c.note = [status isEqualToString:@"In Production"] ? @"موسم جديد قيد التصوير" : @"بانتظار موعد الموسم الجديد";
            [cont addObject:c];
        } else if (!finished && [st started:t.jwid]) { c.note = @"شاهدت كل الحلقات المتوفرة"; [cont addObject:c]; }
    };

    for (MNTitle *t in fav) {
        if ([st watched:t.jwid]) continue;
        if (!t.isShow) continue;   // الأفلام لها قسم مستقل
        if ([st started:t.jwid]) { follow(t, NO); continue; }
        // لم أبدأه: إذا لم تنزل أي حلقة بعد وموعد العرض معروف ← «قريباً»
        NSArray *eps = [st episodesOf:t.jwid];
        BOOL anyAired = NO; NSDictionary *best = nil; NSInteger bestD = NSNotFound;
        for (NSDictionary *e in eps) {
            NSInteger d = MNDaysUntil(e[@"date"]);
            if (d != NSNotFound && d <= 0) anyAired = YES;
            if (d == NSNotFound || d < -7 || d > 7) continue;
            if (!best || labs(d) < labs(bestD) || (labs(d) == labs(bestD) && d < bestD)) { best = e; bestD = d; }
        }
        NSDictionary *up = [st upcomingEpisode:t.jwid];
        NSInteger ud = MNDaysUntil(up[@"date"]);
        MNTitle *c = copyOf(t);
        if (!anyAired && up && ud != NSNotFound && ud >= 1) {
            c.badge = MNCountdown(ud); c.badgeSoon = YES; c.note = @"يبدأ عرضه";
            [soon addObject:@[@(ud), c]];
            continue;
        }
        if (best) { c.note = shortCode(best); if (bestD <= 0) c.badge = bestD == 0 ? @"تعرض الآن" : @"نزلت حلقة"; else { c.badge = MNCountdown(bestD); c.badgeSoon = YES; } }
        [notStarted addObject:c];
    }
    for (MNTitle *t in watchedShows) if ([st episodesOf:t.jwid].count) follow(t, YES);

    // الجديد أولاً (الأحدث نزولاً)، ثم الأقرب موعداً
    [mine sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { NSComparisonResult r = [a[0] compare:b[0]]; return r != NSOrderedSame ? r : [a[1] compare:b[1]]; }];
    [soon sortUsingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [a[0] compare:b[0]]; }];
    // «بلا موعد»: ما قيد التصوير أولاً، ثم آخر ما شاهدته
    [cont sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(MNTitle *a, MNTitle *b) {
        BOOL pa = [a.note containsString:@"التصوير"], pb = [b.note containsString:@"التصوير"];
        if (pa != pb) return pa ? NSOrderedAscending : NSOrderedDescending;
        double x = [st activity:a.jwid], y = [st activity:b.jwid];
        return x > y ? NSOrderedAscending : x < y ? NSOrderedDescending : NSOrderedSame;
    }];
    NSArray *(^last)(NSArray *) = ^NSArray *(NSArray *rows) { NSMutableArray *o = [NSMutableArray array]; for (NSArray *r in rows) [o addObject:r.lastObject]; return o; };
    NSMutableArray *out = [NSMutableArray array];
    if (mine.count) [out addObject:@{@"key": @"mine", @"title": @"مسلسلاتي", @"items": last(mine)}];
    [out addObject:@{@"key": @"soon", @"title": @"قريباً", @"items": last(soon)}];
    [out addObject:@{@"key": @"waiting", @"title": @"بلا موعد بعد", @"items": cont}];
    [out addObject:@{@"key": @"notstarted", @"title": @"لم أبدأها بعد", @"items": notStarted}];
    [out addObject:@{@"key": @"watched", @"title": @"شاهدته", @"items": [[st list:YES] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(MNTitle *t, id b) { return t.isShow; }]]}];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"mn_epFirstInit"];   // 4.6: من الحين نسجّل لحظة اكتشاف الحلقات الجديدة
    return out;
}
