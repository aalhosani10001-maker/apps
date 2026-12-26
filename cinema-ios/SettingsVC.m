#import "CN.h"

@interface CNSettingsVC () <UITextFieldDelegate>
@property (nonatomic, strong) NSArray<NSDictionary *> *sections;
@end

@implementation CNSettingsVC

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = L(@"الإعدادات");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.sections = @[
        @{@"title": L(@"التشغيل"), @"rows": @[@{@"k": @"sublang", @"t": L(@"لغة الترجمة المفضلة"), @"choice": @[@[@"ar", L(@"العربية")], @[@"en", @"English"]]},
                                             @{@"k": @"hwdec", @"t": L(@"تسريع العرض بالمعالج الرسومي"), @"switch": @YES},
                                             @{@"k": @"autosub", @"t": L(@"البحث عن الترجمة وتحميلها تلقائياً"), @"switch": @YES},
                                             @{@"k": @"autonext", @"t": L(@"تشغيل الحلقة التالية تلقائياً"), @"switch": @YES},
                                             @{@"k": @"skipintro", @"t": L(@"زر تخطي المقدمة"), @"switch": @YES}],
          @"footer": L(@"لا تحتاج أي إعداد: معلومات الأفلام من آي إم دي بي والترجمات من أوبن سبتايتلز تعمل تلقائياً. إذا لم يكن في الفيلم ترجمة باللغة المفضلة، يبحث التطبيق عن أنسب ترجمة ويشغّلها عند بدء الفيلم.")},
        @{@"title": L(@"اللغة"), @"rows": @[@{@"k": @"applang", @"t": L(@"لغة التطبيق"), @"lang": @YES}]},
        @{@"title": L(@"خيارات متقدمة (اختيارية)"), @"footer": L(@"اتركها فارغة إذا لم تكن متأكداً، التطبيق يعمل بدونها.\n• مفتاح قاعدة بيانات الأفلام: يجعل قصة الفيلم بالعربي.\n• مفاتيح مواقع الترجمة: تضيف مصادر ترجمة أكثر."),
          @"rows": @[@{@"k": @"tmdb", @"t": L(@"مفتاح القصة بالعربي")}, @{@"k": @"oskey", @"t": L(@"مفتاح أوبن سبتايتلز")}, @{@"k": @"osuser", @"t": L(@"اسم المستخدم")}, @{@"k": @"ospass", @"t": L(@"كلمة السر"), @"secure": @YES}, @{@"k": @"subdlkey", @"t": L(@"مفتاح سب دي إل")}]},
    ];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.sections.count + 1; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s < self.sections.count ? [self.sections[s][@"rows"] count] : 2; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return s < self.sections.count ? self.sections[s][@"title"] : nil; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == self.sections.count) {
        NSString *v = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        return [NSString stringWithFormat:L(@"سينما · الإصدار %@\nلإضافة أفلام: انسخها إلى مجلد «سينما» في تطبيق الملفات، أو شاركها من أي تطبيق."), v];
    }
    return self.sections[s][@"footer"];
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    if (ip.section == self.sections.count && ip.row == 1) {
        c.textLabel.text = L(@"سجل التشخيص");
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return c;
    }
    if (ip.section == self.sections.count) {
        c.textLabel.text = L(@"إعادة التعرف على كل الأفلام");
        c.textLabel.textColor = CNAccent;
        return c;
    }
    NSDictionary *r = self.sections[ip.section][@"rows"][ip.row];
    c.textLabel.text = r[@"t"];
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    if (r[@"switch"]) {
        UISwitch *sw = [UISwitch new];
        sw.on = ![[CNStore.shared setting:r[@"k"]] isEqualToString:@"no"];
        sw.onTintColor = CNAccent;
        sw.accessibilityIdentifier = r[@"k"];
        [sw addTarget:self action:@selector(sw:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
    } else if (r[@"choice"]) {
        NSString *cur = [CNStore.shared setting:r[@"k"]] ?: [r[@"choice"][0][0] description];
        for (NSArray *o in r[@"choice"]) if ([o[0] isEqualToString:cur]) c.detailTextLabel.text = o[1];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        c.selectionStyle = UITableViewCellSelectionStyleDefault;
    } else if (r[@"lang"]) {
        c.detailTextLabel.text = CNIsArabic() ? @"العربية" : @"English";
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        c.selectionStyle = UITableViewCellSelectionStyleDefault;
    } else {
        UITextField *f = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 180, 34)];
        f.text = [CNStore.shared setting:r[@"k"]];
        f.placeholder = L(@"الصق هنا");
        f.secureTextEntry = [r[@"secure"] boolValue];
        f.autocapitalizationType = UITextAutocapitalizationTypeNone;
        f.autocorrectionType = UITextAutocorrectionTypeNo;
        f.clearButtonMode = UITextFieldViewModeWhileEditing;
        f.textAlignment = NSTextAlignmentNatural;
        f.accessibilityIdentifier = r[@"k"];
        f.delegate = self;
        [f addTarget:self action:@selector(edited:) forControlEvents:UIControlEventEditingChanged];
        c.accessoryView = f;
    }
    return c;
}

- (BOOL)textFieldShouldReturn:(UITextField *)t { [t resignFirstResponder]; return YES; }
- (void)edited:(UITextField *)f {
    NSString *v = [f.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    [CNStore.shared setSetting:v key:f.accessibilityIdentifier];
}
- (void)textFieldDidEndEditing:(UITextField *)f {
    if ([f.accessibilityIdentifier isEqualToString:@"tmdb"] && f.text.length) for (CNItem *i in CNStore.shared.items) [CNMeta.shared identify:i force:YES completion:nil];
}

- (void)sw:(UISwitch *)s { [CNStore.shared setSetting:s.on ? @"" : @"no" key:s.accessibilityIdentifier ?: @"hwdec"]; }

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == self.sections.count && ip.row == 1) { [self.navigationController pushViewController:CNDiagController() animated:YES]; return; }
    if (ip.section == self.sections.count) {
        for (CNItem *i in CNStore.shared.items) [CNMeta.shared identify:i force:YES completion:nil];
        [self presentViewController:CNAlert(nil, L(@"بدأ التعرف على الأفلام، ستظهر الأغلفة خلال لحظات.")) animated:YES completion:nil];
        return;
    }
    NSDictionary *r = self.sections[ip.section][@"rows"][ip.row];
    UITableViewCell *cell = [t cellForRowAtIndexPath:ip];
    if (r[@"choice"]) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:r[@"t"] message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        for (NSArray *o in r[@"choice"]) [a addAction:[UIAlertAction actionWithTitle:o[1] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [CNStore.shared setSetting:o[0] key:r[@"k"]]; [t reloadData]; }]];
        [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
        a.popoverPresentationController.sourceView = cell; a.popoverPresentationController.sourceRect = cell.bounds;
        [self presentViewController:a animated:YES completion:nil];
    } else if (r[@"lang"]) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"لغة التطبيق") message:L(@"سيُغلق التطبيق لتطبيق اللغة، افتحه مرة ثانية.") preferredStyle:UIAlertControllerStyleActionSheet];
        void (^set)(NSString *) = ^(NSString *l) {
            [NSUserDefaults.standardUserDefaults setObject:l forKey:@"app_lang"];
            [NSUserDefaults.standardUserDefaults synchronize];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ exit(0); });
        };
        [a addAction:[UIAlertAction actionWithTitle:@"العربية" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { set(@"ar"); }]];
        [a addAction:[UIAlertAction actionWithTitle:@"English" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { set(@"en"); }]];
        [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
        a.popoverPresentationController.sourceView = cell; a.popoverPresentationController.sourceRect = cell.bounds;
        [self presentViewController:a animated:YES completion:nil];
    }
}

@end
