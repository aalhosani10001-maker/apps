#import "TV.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#pragma mark - إضافة قائمة

@interface TVFilePicker : NSObject <UIDocumentPickerDelegate>
@end
@implementation TVFilePicker
+ (instancetype)shared { static TVFilePicker *p; static dispatch_once_t o; dispatch_once(&o, ^{ p = [TVFilePicker new]; }); return p; }
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *u = urls.firstObject;
    if (u) [TVStore.shared importFile:u name:u.lastPathComponent.stringByDeletingPathExtension];
}
@end

void TVShowAddPlaylist(UIViewController *from, NSString *type, NSDictionary *edit) {
    if ([type isEqualToString:@"file"] && !edit) {
        NSArray *types = @[[UTType typeWithFilenameExtension:@"m3u"] ?: UTTypeData, [UTType typeWithFilenameExtension:@"m3u8"] ?: UTTypeData, UTTypePlainText, UTTypeData];
        UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
        p.delegate = TVFilePicker.shared;
        [from presentViewController:p animated:YES completion:nil];
        return;
    }
    BOOL x = [type isEqualToString:@"xtream"];
    NSString *title = edit ? L(@"تعديل القائمة") : x ? L(@"اشتراك سيرفر") : L(@"رابط قائمة قنوات");
    NSString *msg = x ? L(@"اكتب بيانات الاشتراك كما وصلتك من مزوّد الخدمة.") : L(@"الصق رابط القائمة الذي وصلك من مزوّد الخدمة.");
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    void (^field)(NSString *, NSString *, BOOL, UIKeyboardType) = ^(NSString *ph, NSString *val, BOOL secure, UIKeyboardType kb) {
        [a addTextFieldWithConfigurationHandler:^(UITextField *t) {
            t.placeholder = ph; t.text = val; t.secureTextEntry = secure; t.keyboardType = kb;
            t.autocapitalizationType = UITextAutocapitalizationTypeNone; t.autocorrectionType = UITextAutocorrectionTypeNo;
            t.clearButtonMode = UITextFieldViewModeWhileEditing;
        }];
    };
    field(L(@"اسم القائمة (مثلاً: اشتراكي)"), edit[@"name"], NO, UIKeyboardTypeDefault);
    if (x) {
        field(L(@"رابط السيرفر مع المنفذ"), edit[@"server"], NO, UIKeyboardTypeURL);
        field(L(@"اسم المستخدم"), edit[@"user"], NO, UIKeyboardTypeASCIICapable);
        field(L(@"كلمة السر"), edit[@"pass"], YES, UIKeyboardTypeASCIICapable);
    } else if (![type isEqualToString:@"file"]) {
        NSString *val = edit[@"url"];
        if (!val && UIPasteboard.generalPasteboard.hasURLs) val = UIPasteboard.generalPasteboard.URL.absoluteString;
        field(L(@"رابط القائمة"), val, NO, UIKeyboardTypeURL);
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:edit ? L(@"حفظ") : L(@"إضافة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSArray<UITextField *> *f = a.textFields;
        NSString *(^v)(NSInteger) = ^NSString *(NSInteger i) { return i < (NSInteger)f.count ? [f[i].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @""; };
        NSMutableDictionary *p = edit ? [edit mutableCopy] : [@{@"type": type} mutableCopy];
        p[@"name"] = v(0).length ? v(0) : (x ? L(@"اشتراكي") : L(@"قائمتي"));
        if (x) {
            NSString *srv = TVCleanURL(v(1)), *u = v(2), *pw = v(3);
            // إذا لصق المستخدم رابط قائمة كامل فيه اسم المستخدم وكلمة السر نستخرجها تلقائياً
            NSURLComponents *c = [NSURLComponents componentsWithString:srv];
            for (NSURLQueryItem *q in c.queryItems) {
                if ([q.name isEqualToString:@"username"] && !u.length) u = q.value;
                if ([q.name isEqualToString:@"password"] && !pw.length) pw = q.value;
            }
            if (c.queryItems.count) { c.query = nil; c.path = @""; srv = c.string ?: srv; }
            if (!srv.length || !u.length || !pw.length) { [from presentViewController:TVAlert(nil, L(@"اكتب رابط السيرفر واسم المستخدم وكلمة السر.")) animated:YES completion:nil]; return; }
            p[@"server"] = srv; p[@"user"] = u; p[@"pass"] = pw;
        } else if (![type isEqualToString:@"file"]) {
            NSString *u = TVCleanURL(v(1));
            if (![u.lowercaseString hasPrefix:@"http"]) { [from presentViewController:TVAlert(nil, L(@"الرابط يجب أن يبدأ بـ http")) animated:YES completion:nil]; return; }
            // رابط إكستريم يحتوي على اسم المستخدم وكلمة السر: نحوله لاشتراك سيرفر كامل حتى تظهر الأفلام والمسلسلات
            NSURLComponents *c = [NSURLComponents componentsWithString:u];
            NSString *user = nil, *pass = nil;
            for (NSURLQueryItem *q in c.queryItems) { if ([q.name isEqualToString:@"username"]) user = q.value; if ([q.name isEqualToString:@"password"]) pass = q.value; }
            if (user.length && pass.length && ([c.path containsString:@"get.php"] || [c.path containsString:@"player_api"])) {
                p[@"type"] = @"xtream"; p[@"user"] = user; p[@"pass"] = pass;
                c.query = nil; c.path = @""; p[@"server"] = c.string;
            } else p[@"url"] = u;
        }
        if (edit) [TVStore.shared updatePlaylist:p]; else [TVStore.shared addPlaylist:p];
        UITabBarController *tabs = (UITabBarController *)from.view.window.rootViewController;
        if (!edit && [tabs isKindOfClass:UITabBarController.class]) tabs.selectedIndex = 0;
    }]];
    [from presentViewController:a animated:YES completion:nil];
}

#pragma mark - الإعدادات

@interface TVPlaylistsVC ()
@end

@implementation TVPlaylistsVC

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = TVBg;
    [NSNotificationCenter.defaultCenter addObserver:self.tableView selector:@selector(reloadData) name:TVChanged object:nil];
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.tableView reloadData]; }

typedef NS_ENUM(NSInteger, Sec) { SecLists, SecAccount, SecPlay, SecLang, SecTools };
- (NSArray *)secs {
    NSMutableArray *s = [NSMutableArray arrayWithObject:@(SecLists)];
    if (TVStore.shared.account.count) [s addObject:@(SecAccount)];
    [s addObjectsFromArray:@[@(SecPlay), @(SecLang), @(SecTools)]];
    return s;
}
- (Sec)sec:(NSInteger)i { return (Sec)[self.secs[i] integerValue]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.secs.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    switch ([self sec:s]) {
        case SecLists: return TVStore.shared.playlists.count + 1;
        case SecAccount: return 3;
        case SecPlay: return 3;
        case SecLang: return 1;
        case SecTools: return 2;
    }
    return 0;
}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    switch ([self sec:s]) {
        case SecLists: return L(@"قوائمي");
        case SecAccount: return L(@"الاشتراك");
        case SecPlay: return L(@"التشغيل");
        case SecLang: return L(@"اللغة");
        case SecTools: return nil;
    }
    return nil;
}
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if ([self sec:s] == SecLists) return TVStore.shared.playlists.count ? L(@"اضغط على القائمة لتفعيلها، واسحبها لليسار لتعديلها أو حذفها.") : nil;
    if ([self sec:s] == SecPlay) return L(@"إذا تقطّعت بعض القنوات جرّب تغيير صيغة البث المباشر، أو اجعل التخزين المؤقت كبيراً.");
    if ([self sec:s] == SecTools) return [NSString stringWithFormat:L(@"تلفاز · الإصدار %@"), [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]];
    return nil;
}

- (UITableViewCell *)cell:(NSString *)t detail:(NSString *)d style:(UITableViewCellStyle)st {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:st reuseIdentifier:nil];
    c.backgroundColor = TVCard;
    c.textLabel.text = t; c.detailTextLabel.text = d;
    c.detailTextLabel.textColor = [UIColor colorWithWhite:1 alpha:0.5];
    return c;
}

- (NSString *)typeName:(NSDictionary *)p {
    NSString *t = p[@"type"];
    return [t isEqualToString:@"xtream"] ? L(@"اشتراك سيرفر") : [t isEqualToString:@"file"] ? L(@"ملف") : L(@"رابط قائمة");
}

- (NSString *)expiry {
    NSString *e = TVStore.shared.account[@"exp"];
    if (!e.length || e.doubleValue <= 0) return L(@"غير محدود");
    NSDate *d = [NSDate dateWithTimeIntervalSince1970:e.doubleValue];
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:TVIsArabic() ? @"ar-AE" : @"en-US"];
    f.dateStyle = NSDateFormatterMediumStyle;
    NSInteger days = (NSInteger)ceil([d timeIntervalSinceNow] / 86400);
    NSString *left = days > 0 ? [NSString stringWithFormat:L(@" (باقي %@)"), TVCount(days, @"day")] : L(@" (منتهي)");
    return [[f stringFromDate:d] stringByAppendingString:left];
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    TVStore *st = TVStore.shared;
    switch ([self sec:ip.section]) {
        case SecLists: {
            if (ip.row == (NSInteger)st.playlists.count) {
                UITableViewCell *c = [self cell:L(@"＋ إضافة قائمة") detail:nil style:UITableViewCellStyleDefault];
                c.textLabel.textColor = TVAccent;
                return c;
            }
            NSDictionary *p = st.playlists[ip.row];
            BOOL on = [p[@"id"] isEqualToString:st.active[@"id"]];
            NSString *d = [self typeName:p];
            if (on && st.loading) d = [d stringByAppendingString:L(@" · جاري التحديث…")];
            else if (on && st.loadError) d = [d stringByAppendingFormat:@" · %@", st.loadError];
            else if (on) d = [NSString stringWithFormat:@"%@ · %@ · %@ · %@", d, TVCount([st items:TVKindLive].count, @"channel"), TVCount([st items:TVKindMovie].count, @"movie"), TVCount([st items:TVKindSeries].count, @"series")];
            UITableViewCell *c = [self cell:p[@"name"] detail:d style:UITableViewCellStyleSubtitle];
            c.detailTextLabel.numberOfLines = 2;
            c.accessoryType = on ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
            c.imageView.image = [UIImage systemImageNamed:[p[@"type"] isEqualToString:@"xtream"] ? @"person.badge.key" : [p[@"type"] isEqualToString:@"file"] ? @"doc" : @"link"];
            return c;
        }
        case SecAccount: {
            NSDictionary *a = st.account;
            if (ip.row == 0) {
                NSString *s = [[a[@"status"] lowercaseString] isEqualToString:@"active"] ? L(@"فعّال") : (a[@"status"] ?: @"—");
                return [self cell:L(@"الحالة") detail:s style:UITableViewCellStyleValue1];
            }
            if (ip.row == 1) return [self cell:L(@"ينتهي في") detail:self.expiry style:UITableViewCellStyleValue1];
            NSString *cons = a[@"max"] ? [NSString stringWithFormat:L(@"%@ من %@"), TVNum([a[@"active"] intValue], 0), TVNum([a[@"max"] intValue], 0)] : @"—";
            return [self cell:L(@"الأجهزة المتصلة الآن") detail:cons style:UITableViewCellStyleValue1];
        }
        case SecPlay: {
            if (ip.row == 0) {
                NSString *f = [st pref:@"livefmt"] ?: @"ts";
                UITableViewCell *c = [self cell:L(@"صيغة البث المباشر") detail:[f isEqualToString:@"m3u8"] ? L(@"بث مجزّأ (أكثر ثباتاً على الإنترنت الضعيف)") : L(@"بث متصل (أسرع في فتح القنوات)") style:UITableViewCellStyleSubtitle];
                c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                return c;
            }
            if (ip.row == 1) {
                NSString *b = [st pref:@"buffer"] ?: @"normal";
                UITableViewCell *c = [self cell:L(@"التخزين المؤقت") detail:[b isEqualToString:@"big"] ? L(@"كبير — أقل تقطيعاً") : L(@"عادي — أسرع") style:UITableViewCellStyleValue1];
                c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
                return c;
            }
            UITableViewCell *c = [self cell:L(@"تسريع العرض بالمعالج الرسومي") detail:nil style:UITableViewCellStyleDefault];
            UISwitch *sw = [UISwitch new];
            sw.on = ![[st pref:@"hwdec"] isEqualToString:@"no"];
            [sw addTarget:self action:@selector(hw:) forControlEvents:UIControlEventValueChanged];
            c.accessoryView = sw; c.selectionStyle = UITableViewCellSelectionStyleNone;
            return c;
        }
        case SecLang: {
            UITableViewCell *c = [self cell:L(@"لغة التطبيق") detail:TVIsArabic() ? @"العربية" : @"English" style:UITableViewCellStyleValue1];
            c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return c;
        }
        case SecTools: {
            UITableViewCell *c = [self cell:ip.row == 0 ? L(@"تحديث القائمة الآن") : L(@"مسح الصور المحفوظة") detail:nil style:UITableViewCellStyleDefault];
            c.textLabel.textColor = ip.row == 0 ? TVAccent : UIColor.systemRedColor;
            return c;
        }
    }
    return [UITableViewCell new];
}

- (void)hw:(UISwitch *)s { [TVStore.shared setPref:s.on ? @"" : @"no" key:@"hwdec"]; }

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    TVStore *st = TVStore.shared;
    UITableViewCell *cell = [t cellForRowAtIndexPath:ip];
    switch ([self sec:ip.section]) {
        case SecLists: {
            if (ip.row == (NSInteger)st.playlists.count) {
                UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"إضافة قائمة") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
                [a addAction:[UIAlertAction actionWithTitle:L(@"اشتراك سيرفر (اسم مستخدم وكلمة سر)") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { TVShowAddPlaylist(self, @"xtream", nil); }]];
                [a addAction:[UIAlertAction actionWithTitle:L(@"رابط قائمة قنوات") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { TVShowAddPlaylist(self, @"m3u", nil); }]];
                [a addAction:[UIAlertAction actionWithTitle:L(@"ملف قائمة من جهازك") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { TVShowAddPlaylist(self, @"file", nil); }]];
                [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
                TVSheet(self, a, cell);
                return;
            }
            NSDictionary *p = st.playlists[ip.row];
            if (![p[@"id"] isEqualToString:st.active[@"id"]]) [st activate:p[@"id"]];
            [t reloadData];
            return;
        }
        case SecPlay: {
            if (ip.row == 2) return;
            UIAlertController *a = [UIAlertController alertControllerWithTitle:cell.textLabel.text message:nil preferredStyle:UIAlertControllerStyleActionSheet];
            NSArray *opts = ip.row == 0 ? @[@[@"ts", L(@"بث متصل (أسرع في فتح القنوات)")], @[@"m3u8", L(@"بث مجزّأ (أكثر ثباتاً على الإنترنت الضعيف)")]]
                                         : @[@[@"normal", L(@"عادي — أسرع")], @[@"big", L(@"كبير — أقل تقطيعاً")]];
            NSString *key = ip.row == 0 ? @"livefmt" : @"buffer";
            for (NSArray *o in opts) [a addAction:[UIAlertAction actionWithTitle:o[1] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
                [st setPref:o[0] key:key];
                if ([key isEqualToString:@"livefmt"] && [st.active[@"type"] isEqualToString:@"xtream"]) [st reload:YES];
                [t reloadData];
            }]];
            [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
            TVSheet(self, a, cell);
            return;
        }
        case SecLang: {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"لغة التطبيق") message:L(@"سيُغلق التطبيق لتطبيق اللغة، افتحه مرة ثانية.") preferredStyle:UIAlertControllerStyleActionSheet];
            void (^set)(NSString *) = ^(NSString *l) {
                [NSUserDefaults.standardUserDefaults setObject:l forKey:@"app_lang"];
                [NSUserDefaults.standardUserDefaults synchronize];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ exit(0); });
            };
            [a addAction:[UIAlertAction actionWithTitle:@"العربية" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { set(@"ar"); }]];
            [a addAction:[UIAlertAction actionWithTitle:@"English" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { set(@"en"); }]];
            [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
            TVSheet(self, a, cell);
            return;
        }
        case SecTools: {
            if (ip.row == 0) { [st reload:YES]; [TVEPG.shared reset]; [t reloadData]; return; }
            NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"logos"];
            [NSFileManager.defaultManager removeItemAtPath:dir error:nil];
            [self presentViewController:TVAlert(nil, L(@"تم مسح الصور المحفوظة.")) animated:YES completion:nil];
            return;
        }
        default: return;
    }
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)t trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if ([self sec:ip.section] != SecLists || ip.row >= (NSInteger)TVStore.shared.playlists.count) return nil;
    NSDictionary *p = TVStore.shared.playlists[ip.row];
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:L(@"حذف") handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
        UIAlertController *c = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:L(@"حذف «%@»؟"), p[@"name"]] message:L(@"ستُحذف المفضلة وسجل المشاهدة لهذه القائمة.") preferredStyle:UIAlertControllerStyleAlert];
        [c addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:^(UIAlertAction *_) { done(NO); }]];
        [c addAction:[UIAlertAction actionWithTitle:L(@"حذف") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { [TVStore.shared removePlaylist:p[@"id"]]; done(YES); [t reloadData]; }]];
        [self presentViewController:c animated:YES completion:nil];
    }];
    UIContextualAction *edit = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:L(@"تعديل") handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
        TVShowAddPlaylist(self, p[@"type"], p); done(YES);
    }];
    edit.backgroundColor = TVAccent;
    return [UISwipeActionsConfiguration configurationWithActions:[p[@"type"] isEqualToString:@"file"] ? @[del] : @[del, edit]];
}

@end
