#import "VG.h"
#import <LocalAuthentication/LocalAuthentication.h>

static void sheetAnchor(UIAlertController *a, UIView *v) {
    a.popoverPresentationController.sourceView = v;
    a.popoverPresentationController.sourceRect = CGRectMake(v.bounds.size.width / 2, v.bounds.size.height / 2, 1, 1);
}
static UIImage *letterIcon(NSString *title, NSString *host) {
    NSString *s = host.length ? host : title;
    if ([s hasPrefix:@"www."]) s = [s substringFromIndex:4];
    NSString *ch = s.length ? [s substringToIndex:1].uppercaseString : @"•";
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(34, 34)];
    NSUInteger hash = host.hash;
    UIColor *bg = [UIColor colorWithHue:(hash % 360) / 360.0 saturation:0.45 brightness:0.75 alpha:1];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [bg setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 34, 34) cornerRadius:9] fill];
        NSDictionary *at = @{NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightBold], NSForegroundColorAttributeName: UIColor.whiteColor};
        CGSize sz = [ch sizeWithAttributes:at];
        [ch drawAtPoint:CGPointMake((34 - sz.width) / 2, (34 - sz.height) / 2) withAttributes:at];
    }];
}

#pragma mark - المفضلة

@implementation BookmarksVC
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = L(@"المفضلة");
    self.navigationItem.rightBarButtonItem = self.editButtonItem;
    [NSNotificationCenter.defaultCenter addObserver:self.tableView selector:@selector(reloadData) name:VGBookmarksChanged object:nil];
    [self.tableView addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)]];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return VGStore.shared.bookmarks.count; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    return VGStore.shared.bookmarks.count ? L(@"اضغط مطولاً على أي موقع لخيارات أكثر. المفضلة تظهر أيضاً في صفحة البداية.") : L(@"لا توجد مواقع في المفضلة بعد. افتح أي موقع ثم اضغط زر النجمة في القائمة.");
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"b"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"b"];
    NSDictionary *b = VGStore.shared.bookmarks[ip.row];
    NSURL *u = [NSURL URLWithString:b[@"url"]];
    c.textLabel.text = b[@"title"];
    c.detailTextLabel.text = u.host ?: b[@"url"];
    c.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    c.imageView.image = letterIcon(b[@"title"], u.host);
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    NSString *u = VGStore.shared.bookmarks[ip.row][@"url"];
    VGClosePanel(self);
    [self.browser openURLString:u mode:0];
}
- (BOOL)tableView:(UITableView *)t canMoveRowAtIndexPath:(NSIndexPath *)ip { return YES; }
- (void)tableView:(UITableView *)t moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    NSDictionary *b = VGStore.shared.bookmarks[from.row];
    [VGStore.shared.bookmarks removeObjectAtIndex:from.row];
    [VGStore.shared.bookmarks insertObject:b atIndex:to.row];
    [VGStore.shared saveBookmarks];
}
- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)st forRowAtIndexPath:(NSIndexPath *)ip {
    if (st != UITableViewCellEditingStyleDelete) return;
    [VGStore.shared.bookmarks removeObjectAtIndex:ip.row];
    [NSNotificationCenter.defaultCenter removeObserver:self.tableView name:VGBookmarksChanged object:nil];
    [VGStore.shared saveBookmarks];
    [t deleteRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationAutomatic];
    [NSNotificationCenter.defaultCenter addObserver:self.tableView selector:@selector(reloadData) name:VGBookmarksChanged object:nil];
}
- (NSString *)tableView:(UITableView *)t titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)ip { return L(@"حذف"); }
- (void)held:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *ip = [self.tableView indexPathForRowAtPoint:[g locationInView:self.tableView]];
    if (!ip) return;
    NSDictionary *b = VGStore.shared.bookmarks[ip.row];
    NSString *url = b[@"url"];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:b[@"title"] message:url preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:L(@"فتح في صفحة جديدة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        VGClosePanel(self); [self.browser openURLString:url mode:1]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"فتح في صفحة خفية") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        VGClosePanel(self); [self.browser openURLString:url mode:2]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"تعديل الاسم والرابط") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        UIAlertController *r = [UIAlertController alertControllerWithTitle:L(@"تعديل") message:nil preferredStyle:UIAlertControllerStyleAlert];
        [r addTextFieldWithConfigurationHandler:^(UITextField *f) { f.text = b[@"title"]; f.placeholder = L(@"الاسم"); f.clearButtonMode = UITextFieldViewModeAlways; }];
        [r addTextFieldWithConfigurationHandler:^(UITextField *f) { f.text = url; f.placeholder = L(@"الرابط"); f.keyboardType = UIKeyboardTypeURL; f.autocapitalizationType = UITextAutocapitalizationTypeNone; }];
        [r addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
        [r addAction:[UIAlertAction actionWithTitle:L(@"حفظ") style:UIAlertActionStyleDefault handler:^(UIAlertAction *y) {
            NSString *nt = r.textFields[0].text, *nu = r.textFields[1].text;
            NSInteger i = [VGStore.shared bookmarkIndex:url];
            if (i == NSNotFound) return;
            VGStore.shared.bookmarks[i] = @{@"title": nt.length ? nt : b[@"title"], @"url": nu.length ? nu : url};
            [VGStore.shared saveBookmarks];
        }]];
        [self presentViewController:r animated:YES completion:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"نسخ الرابط") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { UIPasteboard.generalPasteboard.string = url; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حذف") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { [VGStore.shared removeBookmark:url]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    sheetAnchor(a, [self.tableView cellForRowAtIndexPath:ip] ?: self.view);
    [self presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - السجل

@interface HistoryVC () <UISearchResultsUpdating>
@property (nonatomic, strong) NSArray<NSDictionary *> *sections;   // {title, items}
@property (nonatomic, copy) NSString *query;
@end

@implementation HistoryVC
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = L(@"السجل");
    UISearchController *sc = [[UISearchController alloc] initWithSearchResultsController:nil];
    sc.searchResultsUpdater = self;
    sc.obscuresBackgroundDuringPresentation = NO;
    sc.searchBar.placeholder = L(@"ابحث في السجل");
    self.navigationItem.searchController = sc;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:L(@"مسح") style:UIBarButtonItemStylePlain target:self action:@selector(clear)];
    [self rebuild];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)sc { self.query = sc.searchBar.text; [self rebuild]; }
- (void)rebuild {
    NSDateFormatter *df = [NSDateFormatter new];
    df.locale = [NSLocale localeWithLocaleIdentifier:VGIsArabic() ? @"ar@numbers=latn" : @"en"];
    df.dateStyle = NSDateFormatterFullStyle; df.timeStyle = NSDateFormatterNoStyle;
    NSCalendar *cal = NSCalendar.currentCalendar;
    NSMutableArray *secs = [NSMutableArray array];
    NSMutableArray *cur = nil; NSDate *curDay = nil;
    NSString *q = self.query.lowercaseString;
    NSUInteger n = 0;
    for (NSDictionary *h in VGStore.shared.history) {
        if (q.length && ![[h[@"title"] lowercaseString] containsString:q] && ![[h[@"url"] lowercaseString] containsString:q]) continue;
        if (++n > 600) break;
        NSDate *d = [NSDate dateWithTimeIntervalSince1970:[h[@"t"] doubleValue]];
        if (!curDay || ![cal isDate:d inSameDayAsDate:curDay]) {
            curDay = d; cur = [NSMutableArray array];
            NSString *t = [cal isDateInToday:d] ? L(@"اليوم") : ([cal isDateInYesterday:d] ? L(@"أمس") : [df stringFromDate:d]);
            [secs addObject:@{@"title": t, @"items": cur}];
        }
        [cur addObject:h];
    }
    self.sections = secs;
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return MAX(1, self.sections.count); }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return self.sections.count ? [self.sections[s][@"items"] count] : 0; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return self.sections.count ? self.sections[s][@"title"] : nil; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s { return self.sections.count ? nil : L(@"السجل فارغ. الصفحات الخفية لا تُسجَّل أبداً."); }
- (NSDictionary *)item:(NSIndexPath *)ip { return self.sections[ip.section][@"items"][ip.row]; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"h"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"h"];
    NSDictionary *h = [self item:ip];
    NSURL *u = [NSURL URLWithString:h[@"url"]];
    c.textLabel.text = [h[@"title"] length] ? h[@"title"] : (u.host ?: h[@"url"]);
    NSDateFormatter *tf = [NSDateFormatter new];
    tf.locale = [NSLocale localeWithLocaleIdentifier:VGIsArabic() ? @"ar@numbers=latn" : @"en"];
    tf.dateStyle = NSDateFormatterNoStyle; tf.timeStyle = NSDateFormatterShortStyle;
    c.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", [tf stringFromDate:[NSDate dateWithTimeIntervalSince1970:[h[@"t"] doubleValue]]], u.host ?: @""];
    c.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    c.imageView.image = letterIcon(c.textLabel.text, u.host);
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    NSString *u = [self item:ip][@"url"];
    self.navigationItem.searchController.active = NO;
    VGClosePanel(self);
    [self.browser openURLString:u mode:0];
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)t trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *h = [self item:ip];
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:L(@"حذف") handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
        [VGStore.shared.history removeObjectIdenticalTo:h];
        [VGStore.shared saveHistory];
        [self rebuild]; done(YES);
    }];
    UIContextualAction *save = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:L(@"حفظ") handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
        [VGStore.shared addBookmark:h[@"url"] title:h[@"title"]]; done(YES);
    }];
    save.backgroundColor = UIColor.systemOrangeColor;
    return [UISwipeActionsConfiguration configurationWithActions:@[del, save]];
}
- (void)clear {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"مسح السجل") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    double now = NSDate.date.timeIntervalSince1970;
    void (^go)(double) = ^(double since) { [VGStore.shared clearHistorySince:since]; [self rebuild]; };
    [a addAction:[UIAlertAction actionWithTitle:L(@"آخر ساعة") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { go(now - 3600); }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"اليوم") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { go([NSCalendar.currentCalendar startOfDayForDate:NSDate.date].timeIntervalSince1970); }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"كل السجل") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { go(0); }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem;
    [self presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - الاتصال الخاص

@interface ProxyVC ()
@property (nonatomic, copy) NSString *status;
@property (nonatomic) BOOL testing;
@end

@implementation ProxyVC
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = L(@"الاتصال الخاص");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(add)];
    [self test];
}
- (void)test {
    self.testing = YES; self.status = L(@"جاري فحص الاتصال…");
    [self.tableView reloadData];
    VGTestServer(VGProxyOn() ? VGCurrentServer() : nil, ^(NSString *ip, NSString *country, NSString *err) {
        self.testing = NO;
        if (err) self.status = [NSString stringWithFormat:@"❌ %@", err];
        else self.status = [NSString stringWithFormat:L(@"%@\nعنوانك الظاهر للمواقع: %@\nالدولة: %@"), VGProxyOn() ? L(@"🔒 التصفح والتحميل يمران عبر الخادم الخاص") : L(@"🔓 الاتصال الخاص متوقف — اتصالك عادي"), ip, country];
        [self.tableView reloadData];
    });
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 3; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    if (s == 0) return VGProxySupported() ? 2 : 1;
    if (s == 1) return VGServers().count + 1;
    return 1;
}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    return s == 1 ? L(@"الخوادم") : nil;
}
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == 0) return VGProxySupported() ? L(@"عند التشغيل يمر كل التصفح (العادي والخفي) وكل التحميلات عبر الخادم الذي تختاره، فيختفي عنوانك الحقيقي وتظهر دولة الخادم. الاتصال الخاص يعمل داخل هذا التطبيق فقط.") : nil;
    if (s == 1) return L(@"تحتاج خادماً من أي شركة اتصال خاص تشترك فيها: معظمها يعطيك في صفحة حسابك عنواناً ومنفذاً واسم مستخدم وكلمة مرور من نوع «سوكس 5» أو «وسيط ويب». اضغط ＋ والصق الرابط أو اكتب البيانات.");
    return nil;
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    c.textLabel.numberOfLines = 0; c.detailTextLabel.numberOfLines = 0;
    c.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    if (ip.section == 0) {
        if (!VGProxySupported()) {
            c.textLabel.text = L(@"الاتصال الخاص يحتاج نظام الآيفون 17 أو أحدث. حدّث جهازك ثم ارجع هنا.");
            c.selectionStyle = UITableViewCellSelectionStyleNone;
            return c;
        }
        if (ip.row == 0) {
            c.textLabel.text = L(@"تشغيل الاتصال الخاص");
            c.textLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
            NSDictionary *s = VGCurrentServer();
            c.detailTextLabel.text = s ? [NSString stringWithFormat:L(@"الخادم: %@"), s[@"name"]] : L(@"أضف خادماً أولاً من زر ＋");
            UISwitch *sw = [UISwitch new];
            sw.on = VGProxyOn();
            sw.enabled = s != nil;
            [sw addTarget:self action:@selector(toggled:) forControlEvents:UIControlEventValueChanged];
            c.accessoryView = sw;
            c.selectionStyle = UITableViewCellSelectionStyleNone;
            c.imageView.image = [UIImage systemImageNamed:VGProxyOn() ? @"lock.shield.fill" : @"lock.shield"];
            c.imageView.tintColor = VGProxyOn() ? UIColor.systemGreenColor : UIColor.secondaryLabelColor;
        } else {
            c.textLabel.text = self.status ?: @"";
            c.textLabel.font = [UIFont systemFontOfSize:15];
            c.detailTextLabel.text = self.testing ? nil : L(@"اضغط لإعادة الفحص");
        }
        return c;
    }
    if (ip.section == 1) {
        NSArray *srv = VGServers();
        if (ip.row == srv.count) {
            c.textLabel.text = L(@"＋ إضافة خادم");
            c.textLabel.textColor = VGAccent;
            return c;
        }
        NSDictionary *s = srv[ip.row];
        c.textLabel.text = s[@"name"];
        c.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@:%@%@", [s[@"type"] isEqualToString:@"http"] ? L(@"وسيط ويب") : L(@"سوكس 5"), s[@"host"], s[@"port"], [s[@"user"] length] ? L(@" · بكلمة مرور") : @""];
        BOOL sel = [s isEqualToDictionary:VGCurrentServer()];
        c.accessoryType = sel ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        c.imageView.image = [UIImage systemImageNamed:@"server.rack"];
        return c;
    }
    c.textLabel.text = L(@"فحص سرعة وتجربة موقع");
    c.detailTextLabel.text = L(@"يفتح صفحة تعرض عنوانك ودولتك الحالية");
    return c;
}
- (void)toggled:(UISwitch *)sw {
    [NSUserDefaults.standardUserDefaults setBool:sw.on forKey:@"vg_proxy_on"];
    VGApplyProxy();
    [self test];
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 0 && ip.row == 1 && !self.testing) { [self test]; return; }
    if (ip.section == 2) {
        BrowserVC *b = VGBrowser();
        VGClosePanel(self);
        [b openURLString:@"https://ipwho.is/?lang=ar" mode:1];
        return;
    }
    if (ip.section != 1) return;
    NSArray *srv = VGServers();
    if (ip.row == srv.count) { [self add]; return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:srv[ip.row][@"name"] message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:L(@"استخدام هذا الخادم") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [NSUserDefaults.standardUserDefaults setInteger:ip.row forKey:@"vg_server_sel"];
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"vg_proxy_on"];
        VGApplyProxy(); [self test];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"تعديل") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self editServer:ip.row]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حذف") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        NSMutableArray *m = [VGServers() mutableCopy];
        BOOL wasSel = [m[ip.row] isEqualToDictionary:VGCurrentServer()];
        [m removeObjectAtIndex:ip.row]; VGSetServers(m);
        if (wasSel) [NSUserDefaults.standardUserDefaults setInteger:0 forKey:@"vg_server_sel"];
        if (!m.count) [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"vg_proxy_on"];
        VGApplyProxy(); [self test];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    sheetAnchor(a, [t cellForRowAtIndexPath:ip] ?: self.view);
    [self presentViewController:a animated:YES completion:nil];
}
- (void)add {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"إضافة خادم") message:L(@"الصق رابط الخادم كاملاً، أو اكتب البيانات يدوياً.") preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:L(@"لصق رابط الخادم المنسوخ") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSDictionary *s = VGParseServer(UIPasteboard.generalPasteboard.string ?: @"");
        if (!s) {
            UIAlertController *e = [UIAlertController alertControllerWithTitle:L(@"لم أفهم الرابط المنسوخ") message:L(@"انسخ رابط الخادم من حسابك في شركة الاتصال الخاص ثم حاول مرة ثانية، أو اكتب البيانات يدوياً.") preferredStyle:UIAlertControllerStyleAlert];
            [e addAction:[UIAlertAction actionWithTitle:L(@"حسناً") style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:e animated:YES completion:nil];
            return;
        }
        [self saveServer:s at:-1];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"كتابة البيانات يدوياً") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self editServer:-1]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem;
    [self presentViewController:a animated:YES completion:nil];
}
- (void)editServer:(NSInteger)idx {
    NSDictionary *s = idx >= 0 ? VGServers()[idx] : @{};
    UIAlertController *r = [UIAlertController alertControllerWithTitle:idx >= 0 ? L(@"تعديل الخادم") : L(@"خادم جديد") message:L(@"اختر نوع الخادم من الأزرار تحت.") preferredStyle:UIAlertControllerStyleAlert];
    NSArray *ph = @[L(@"الاسم (مثلاً: ألمانيا)"), L(@"عنوان الخادم"), L(@"المنفذ (رقم)"), L(@"اسم المستخدم (اختياري)"), L(@"كلمة المرور (اختياري)")];
    NSArray *keys = @[@"name", @"host", @"port", @"user", @"pass"];
    for (NSUInteger i = 0; i < 5; i++) [r addTextFieldWithConfigurationHandler:^(UITextField *f) {
        f.placeholder = ph[i]; f.text = s[keys[i]] ? [NSString stringWithFormat:@"%@", s[keys[i]]] : @"";
        f.autocapitalizationType = UITextAutocapitalizationTypeNone; f.autocorrectionType = UITextAutocorrectionTypeNo;
        if (i == 1) f.keyboardType = UIKeyboardTypeURL;
        if (i == 2) f.keyboardType = UIKeyboardTypeNumberPad;
        if (i == 4) f.secureTextEntry = YES;
    }];
    void (^save)(NSString *) = ^(NSString *type) {
        NSMutableDictionary *n = [NSMutableDictionary dictionary];
        for (NSUInteger i = 0; i < 5; i++) n[keys[i]] = [r.textFields[i].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] ?: @"";
        n[@"type"] = type;
        if (![n[@"name"] length]) n[@"name"] = n[@"host"];
        if (![n[@"host"] length] || ![n[@"port"] integerValue]) return;
        [self saveServer:n at:idx];
    };
    [r addAction:[UIAlertAction actionWithTitle:L(@"حفظ — نوع سوكس 5") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { save(@"socks"); }]];
    [r addAction:[UIAlertAction actionWithTitle:L(@"حفظ — نوع وسيط ويب") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { save(@"http"); }]];
    [r addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:r animated:YES completion:nil];
}
- (void)saveServer:(NSDictionary *)s at:(NSInteger)idx {
    NSMutableArray *m = [VGServers() mutableCopy];
    if (idx >= 0 && idx < (NSInteger)m.count) m[idx] = s; else { [m addObject:s]; idx = m.count - 1; }
    VGSetServers(m);
    [NSUserDefaults.standardUserDefaults setInteger:idx forKey:@"vg_server_sel"];
    // نفحص الخادم الجديد قبل تشغيله
    self.testing = YES; self.status = L(@"جاري تجربة الخادم…");
    [self.tableView reloadData];
    VGTestServer(s, ^(NSString *ip, NSString *country, NSString *err) {
        self.testing = NO;
        if (err) { self.status = [NSString stringWithFormat:L(@"❌ الخادم لا يستجيب: %@"), err]; [self.tableView reloadData]; return; }
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"vg_proxy_on"];
        VGApplyProxy();
        [self test];
    });
}
@end

#pragma mark - الإعدادات

BOOL VGLockOn(void) { return [NSUserDefaults.standardUserDefaults boolForKey:@"vg_lock"]; }

@implementation SettingsVC
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad { [super viewDidLoad]; self.title = L(@"الإعدادات"); }
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.tableView reloadData]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 5; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return [@[@1, @4, @2, @3, @1][s] integerValue]; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return @[L(@"الاتصال"), L(@"الخصوصية"), L(@"التصفح"), L(@"مسح البيانات"), L(@"عام")][s]; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == 1) return L(@"قفل التطبيق يطلب بصمة الوجه أو رمز الجهاز كلما فتحت التطبيق. إخفاء المحتوى يغطي الصفحات في شاشة التطبيقات المفتوحة. الصفحات العادية تبقى دائماً بعد إغلاق التطبيق، والخفية تبقى إذا فعّلت خيارها (تبقى الصفحات فقط، أما كوكيز وبيانات الدخول فيها فتُمسح).");
    return nil;
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    UISwitch *(^sw)(NSString *, BOOL) = ^UISwitch *(NSString *key, BOOL def) {
        UISwitch *s = [UISwitch new];
        s.on = [d objectForKey:key] ? [d boolForKey:key] : def;
        s.accessibilityIdentifier = key;
        [s addTarget:self action:@selector(switched:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = s; c.selectionStyle = UITableViewCellSelectionStyleNone;
        return s;
    };
    switch (ip.section * 10 + ip.row) {
        case 0: c.textLabel.text = L(@"الاتصال الخاص"); c.detailTextLabel.text = VGProxyOn() ? [NSString stringWithFormat:L(@"يعمل · %@"), VGCurrentServer()[@"name"]] : L(@"متوقف");
            c.imageView.image = [UIImage systemImageNamed:@"lock.shield"]; c.accessoryType = UITableViewCellAccessoryDisclosureIndicator; break;
        case 10: c.textLabel.text = L(@"قفل التطبيق ببصمة الوجه"); c.imageView.image = [UIImage systemImageNamed:@"faceid"]; sw(@"vg_lock", NO); break;
        case 11: c.textLabel.text = L(@"إخفاء المحتوى عند الخروج"); c.imageView.image = [UIImage systemImageNamed:@"eye.slash"]; sw(@"vg_blur", NO); break;
        case 13: c.textLabel.text = L(@"الإبقاء على الصفحات الخفية بعد إغلاق التطبيق"); c.textLabel.numberOfLines = 0; c.imageView.image = [UIImage systemImageNamed:@"square.on.square"]; sw(@"vg_keep_private", YES); break;
        case 12: c.textLabel.text = L(@"فتح التطبيق بصفحة خفية دائماً"); c.imageView.image = [UIImage systemImageNamed:@"theatermasks"]; sw(@"vg_always_private", NO); break;
        case 20: c.textLabel.text = L(@"محرك البحث"); c.detailTextLabel.text = VGEngineName([d integerForKey:@"vg_engine"]);
            c.imageView.image = [UIImage systemImageNamed:@"magnifyingglass"]; c.accessoryType = UITableViewCellAccessoryDisclosureIndicator; break;
        case 21: c.textLabel.text = L(@"منع الإعلانات والنوافذ المزعجة"); c.imageView.image = [UIImage systemImageNamed:@"shield.lefthalf.filled"]; sw(@"vg_adblock", YES); break;
        case 30: c.textLabel.text = L(@"مسح السجل"); c.textLabel.textColor = UIColor.systemRedColor; break;
        case 31: c.textLabel.text = L(@"مسح الكوكيز وبيانات المواقع"); c.textLabel.textColor = UIColor.systemRedColor; break;
        case 32: c.textLabel.text = L(@"مسح كل شيء (سجل، بيانات، صفحات)"); c.textLabel.textColor = UIColor.systemRedColor; break;
        case 40: c.textLabel.text = L(@"اللغة"); c.detailTextLabel.text = VGIsArabic() ? @"العربية" : @"English";
            c.imageView.image = [UIImage systemImageNamed:@"globe"]; c.accessoryType = UITableViewCellAccessoryDisclosureIndicator; break;
    }
    return c;
}
- (void)switched:(UISwitch *)s {
    NSString *k = s.accessibilityIdentifier;
    if ([k isEqualToString:@"vg_lock"] && s.on) {
        LAContext *ctx = [LAContext new];
        NSError *e = nil;
        if (![ctx canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&e]) {
            s.on = NO;
            UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"لا يمكن تفعيل القفل") message:L(@"فعّل رمز الدخول أو بصمة الوجه في إعدادات الآيفون أولاً.") preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:L(@"حسناً") style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:a animated:YES completion:nil];
            return;
        }
        [ctx evaluatePolicy:LAPolicyDeviceOwnerAuthentication localizedReason:L(@"تأكيد تفعيل قفل التطبيق") reply:^(BOOL ok, NSError *err) {
            dispatch_async(dispatch_get_main_queue(), ^{ [NSUserDefaults.standardUserDefaults setBool:ok forKey:@"vg_lock"]; s.on = ok; });
        }];
        return;
    }
    [NSUserDefaults.standardUserDefaults setBool:s.on forKey:k];
    if ([k isEqualToString:@"vg_adblock"]) [NSNotificationCenter.defaultCenter postNotificationName:@"VGAdblockChanged" object:nil];
}
- (void)confirm:(NSString *)title run:(void (^)(void))run at:(NSIndexPath *)ip {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:L(@"لا يمكن التراجع عن هذا.") preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:L(@"مسح") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { run(); }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    sheetAnchor(a, [self.tableView cellForRowAtIndexPath:ip] ?: self.view);
    [self presentViewController:a animated:YES completion:nil];
}
- (void)clearSiteData:(void (^)(void))done {
    [WKWebsiteDataStore.defaultDataStore removeDataOfTypes:WKWebsiteDataStore.allWebsiteDataTypes modifiedSince:[NSDate distantPast] completionHandler:^{
        for (NSHTTPCookie *ck in [NSHTTPCookieStorage.sharedHTTPCookieStorage.cookies copy]) [NSHTTPCookieStorage.sharedHTTPCookieStorage deleteCookie:ck];
        if (done) done();
    }];
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    switch (ip.section * 10 + ip.row) {
        case 0: [self.navigationController pushViewController:[ProxyVC new] animated:YES]; break;
        case 20: {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"محرك البحث") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
            for (NSInteger i = 0; i < 3; i++) [a addAction:[UIAlertAction actionWithTitle:VGEngineName(i) style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
                [NSUserDefaults.standardUserDefaults setInteger:i forKey:@"vg_engine"]; [self.tableView reloadData]; }]];
            [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
            sheetAnchor(a, [t cellForRowAtIndexPath:ip] ?: self.view);
            [self presentViewController:a animated:YES completion:nil];
            break;
        }
        case 30: { [self confirm:L(@"مسح كل السجل؟") run:^{ [VGStore.shared clearHistorySince:0]; } at:ip]; break; }
        case 31: { [self confirm:L(@"مسح الكوكيز وبيانات المواقع؟ ستخرج من حساباتك في المواقع.") run:^{ [self clearSiteData:nil]; } at:ip]; break; }
        case 32: { [self confirm:L(@"مسح كل شيء؟") run:^{
            [VGStore.shared clearHistorySince:0];
            [self clearSiteData:^{ dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:@"VGCloseAllTabs" object:nil]; }); }];
        } at:ip]; break; }
        case 40: {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"لغة التطبيق") message:L(@"سيُغلق التطبيق لتطبيق اللغة، افتحه مرة ثانية.") preferredStyle:UIAlertControllerStyleActionSheet];
            void (^set)(NSString *) = ^(NSString *lang) {
                [NSUserDefaults.standardUserDefaults setObject:lang forKey:@"app_lang"];
                [NSUserDefaults.standardUserDefaults synchronize];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ exit(0); });
            };
            [a addAction:[UIAlertAction actionWithTitle:@"العربية" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { set(@"ar"); }]];
            [a addAction:[UIAlertAction actionWithTitle:@"English" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { set(@"en"); }]];
            [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
            sheetAnchor(a, [t cellForRowAtIndexPath:ip] ?: self.view);
            [self presentViewController:a animated:YES completion:nil];
            break;
        }
    }
}
@end
