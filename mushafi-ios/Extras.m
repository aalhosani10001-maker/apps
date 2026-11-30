#import "Q.h"
#import <UserNotifications/UserNotifications.h>

static UILabel *XL(NSString *t, UIFont *f, UIColor *c) { UILabel *l = [UILabel new]; l.text = t; l.font = f; l.textColor = c; l.numberOfLines = 0; return l; }
static void XPin(UIView *v, UIView *in, UIEdgeInsets e) {
    v.translatesAutoresizingMaskIntoConstraints = NO; [in addSubview:v];
    [NSLayoutConstraint activateConstraints:@[[v.topAnchor constraintEqualToAnchor:in.topAnchor constant:e.top], [v.bottomAnchor constraintEqualToAnchor:in.bottomAnchor constant:-e.bottom],
        [v.leadingAnchor constraintEqualToAnchor:in.leadingAnchor constant:e.left], [v.trailingAnchor constraintEqualToAnchor:in.trailingAnchor constant:-e.right]]];
}
static UIButton *XBtn(NSString *t, NSString *icon, BOOL filled, id target, SEL s) {
    QTheme *th = QTheme.current; UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c = filled ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration tintedButtonConfiguration];
    c.title = t; c.image = icon ? [UIImage systemImageNamed:icon] : nil; c.imagePadding = 6; c.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    c.baseBackgroundColor = th.accent; c.baseForegroundColor = filled ? UIColor.whiteColor : th.accent; c.contentInsets = NSDirectionalEdgeInsetsMake(12, 12, 12, 12);
    c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) { NSMutableDictionary *m = [a mutableCopy]; m[NSFontAttributeName] = QFont(15, UIFontWeightBold); return m; };
    b.configuration = c; if (s) [b addTarget:target action:s forControlEvents:UIControlEventTouchUpInside]; return b;
}

#pragma mark - التفسير

@interface QTafsirVC : UIViewController
@property (nonatomic) int ayah;
@property (nonatomic, strong) UISegmentedControl *seg;
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic) CGFloat fontSize;
@end

@implementation QTafsirVC
- (void)viewDidLoad {
    [super viewDidLoad];
    QTheme *t = QTheme.current; self.view.backgroundColor = t.bg; self.view.tintColor = t.accent;
    self.fontSize = [NSUserDefaults.standardUserDefaults doubleForKey:@"q_tfs"] ?: 19;
    self.seg = [[UISegmentedControl alloc] initWithItems:@[@"الميسر", @"السعدي", @"معاني الكلمات"]];
    self.seg.selectedSegmentIndex = MAX(0, MIN(2, QStore.shared.tafsirKind));
    [self.seg addTarget:self action:@selector(segChanged) forControlEvents:UIControlEventValueChanged];
    self.navigationItem.titleView = self.seg;
    self.navigationItem.leftBarButtonItems = @[[[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"textformat.size.larger"] style:UIBarButtonItemStylePlain target:self action:@selector(bigger)],
                                               [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"textformat.size.smaller"] style:UIBarButtonItemStylePlain target:self action:@selector(smaller)]];
    self.scroll = [UIScrollView new]; self.scroll.alwaysBounceVertical = YES;
    self.stack = [UIStackView new]; self.stack.axis = UILayoutConstraintAxisVertical; self.stack.spacing = 14;
    UIStackView *nav = [[UIStackView alloc] initWithArrangedSubviews:@[XBtn(@"الآية السابقة", @"chevron.right", NO, self, @selector(prev)),
        XBtn(@"نسخ", @"doc.on.doc", NO, self, @selector(copyIt)), XBtn(@"الآية التالية", @"chevron.left", NO, self, @selector(next))]];
    nav.spacing = 8; nav.distribution = UIStackViewDistributionFillEqually;
    UIStackView *main = [[UIStackView alloc] initWithArrangedSubviews:@[self.scroll, nav]]; main.axis = UILayoutConstraintAxisVertical; main.spacing = 8;
    main.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:main];
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[main.topAnchor constraintEqualToAnchor:g.topAnchor], [main.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-8],
        [main.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:14], [main.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-14]]];
    self.stack.translatesAutoresizingMaskIntoConstraints = NO; [self.scroll addSubview:self.stack];
    [NSLayoutConstraint activateConstraints:@[[self.stack.topAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.topAnchor constant:12],
        [self.stack.bottomAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.bottomAnchor constant:-20],
        [self.stack.leadingAnchor constraintEqualToAnchor:self.scroll.frameLayoutGuide.leadingAnchor constant:4],
        [self.stack.trailingAnchor constraintEqualToAnchor:self.scroll.frameLayoutGuide.trailingAnchor constant:-4]]];
    [self build];
}
- (void)segChanged { QStore.shared.tafsirKind = self.seg.selectedSegmentIndex; [self build]; }
- (void)bigger { self.fontSize = MIN(34, self.fontSize + 2); [NSUserDefaults.standardUserDefaults setDouble:self.fontSize forKey:@"q_tfs"]; [self build]; }
- (void)smaller { self.fontSize = MAX(14, self.fontSize - 2); [NSUserDefaults.standardUserDefaults setDouble:self.fontSize forKey:@"q_tfs"]; [self build]; }
- (void)prev { if (self.ayah > 0) { self.ayah--; [self build]; QHaptic(0); } }
- (void)next { if (self.ayah < (int)QData.shared.ayat.count - 1) { self.ayah++; [self build]; QHaptic(0); } }
- (NSString *)bodyText {
    QData *q = QData.shared; NSInteger k = self.seg.selectedSegmentIndex;
    NSString *raw = [q tafsir:k ofAyah:self.ayah];
    if (k == 1 && !raw.length) {
        // السعدي يفسّر الآيات مجموعة: نعرض تفسير المجموعة اللي فيها الآية
        int a = self.ayah, s = [q suraOfAyah:a];
        while (a > 0 && [q suraOfAyah:a - 1] == s && ![q tafsir:1 ofAyah:a].length) a--;
        NSString *grp = [q tafsir:1 ofAyah:a];
        if (grp.length) return [NSString stringWithFormat:@"(تفسير هذه الآية ضمن الآيات من %@)\n\n%@", [q ayahLabel:a], grp];
    }
    if (k == 2 && !raw.length) return @"لا توجد كلمات غريبة تحتاج بيان في هذه الآية.";
    return raw.length ? raw : @"لا يوجد تفسير لهذه الآية.";
}
- (void)build {
    QTheme *t = QTheme.current; QData *q = QData.shared;
    for (UIView *v in self.stack.arrangedSubviews) [v removeFromSuperview];
    // الآية
    UIView *card = [UIView new]; card.backgroundColor = t.paper; card.layer.cornerRadius = 18; card.layer.borderWidth = 1; card.layer.borderColor = [t.accent colorWithAlphaComponent:0.35].CGColor;
    UILabel *at = XL([NSString stringWithFormat:@"﴿%@﴾", [q plainTextOfAyah:self.ayah]], QHafs(self.fontSize + 6), t.ink); at.textAlignment = NSTextAlignmentNatural;
    UILabel *lb = XL([q ayahLabel:self.ayah], QFont(14, UIFontWeightSemibold), t.accent);
    UIStackView *cs = [[UIStackView alloc] initWithArrangedSubviews:@[lb, at]]; cs.axis = UILayoutConstraintAxisVertical; cs.spacing = 6;
    XPin(cs, card, UIEdgeInsetsMake(14, 16, 16, 16)); [self.stack addArrangedSubview:card];
    // التفسير
    NSString *body = [self bodyText]; NSString *intro = nil;
    NSRange mk = [body rangeOfString:@"[التفسير]"];
    if (mk.location != NSNotFound) { intro = [[body substringToIndex:mk.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; body = [[body substringFromIndex:NSMaxRange(mk)] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; }
    NSArray *names = @[@"التفسير الميسر", @"تفسير السعدي", @"معاني الكلمات (الميسر في غريب القرآن)"];
    [self.stack addArrangedSubview:XL(names[self.seg.selectedSegmentIndex], QFont(15, UIFontWeightBold), t.accent)];
    [self.stack addArrangedSubview:[self textLabel:body]];
    if (intro.length) {
        UIView *ic = [UIView new]; ic.backgroundColor = t.card; ic.layer.cornerRadius = 16;
        UIStackView *is = [[UIStackView alloc] initWithArrangedSubviews:@[XL([@"عن سورة " stringByAppendingString:[q suraName:[q suraOfAyah:self.ayah]]], QFont(15, UIFontWeightBold), t.accent), [self textLabel:intro]]];
        is.axis = UILayoutConstraintAxisVertical; is.spacing = 8; XPin(is, ic, UIEdgeInsetsMake(14, 14, 14, 14));
        [self.stack addArrangedSubview:ic];
    }
    NSString *src = self.seg.selectedSegmentIndex == 1 ? @"المصدر: تيسير الكريم الرحمن في تفسير كلام المنان، للشيخ عبد الرحمن السعدي." : @"المصدر: مجمع الملك فهد لطباعة المصحف الشريف.";
    UILabel *sl = XL(src, QFont(12, UIFontWeightRegular), t.dim); [self.stack addArrangedSubview:sl];
    [self.scroll setContentOffset:CGPointZero animated:NO];
}
- (UILabel *)textLabel:(NSString *)s {
    QTheme *t = QTheme.current;
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new]; ps.lineSpacing = self.fontSize * 0.45; ps.alignment = NSTextAlignmentNatural; ps.baseWritingDirection = NSWritingDirectionRightToLeft;
    NSMutableAttributedString *a = [[NSMutableAttributedString alloc] initWithString:s attributes:@{NSFontAttributeName: QFont(self.fontSize, UIFontWeightRegular), NSForegroundColorAttributeName: t.ink, NSParagraphStyleAttributeName: ps}];
    // النص القرآني داخل ﴿ ﴾ أو { } بلون مميز
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"[﴿{][^﴾}]{1,400}[﴾}]" options:0 error:nil];
    for (NSTextCheckingResult *m in [re matchesInString:s options:0 range:NSMakeRange(0, s.length)]) [a addAttribute:NSForegroundColorAttributeName value:t.accent range:m.range];
    UILabel *l = [UILabel new]; l.numberOfLines = 0; l.attributedText = a; return l;
}
- (void)copyIt {
    QData *q = QData.shared;
    UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:@"%@\n\n%@:\n%@", [q copyTextOfAyah:self.ayah], @[@"التفسير الميسر", @"تفسير السعدي", @"معاني الكلمات"][self.seg.selectedSegmentIndex], [self bodyText]];
    QHaptic(2);
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"تم النسخ" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:a animated:YES completion:^{ dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [a dismissViewControllerAnimated:YES completion:nil]; }); }];
}
@end

UIViewController *QMakeTafsir(int ayah) { QTafsirVC *v = [QTafsirVC new]; v.ayah = ayah; return v; }

#pragma mark - بيانات الأذكار (من حصن المسلم)

// t نص الصباح، e نص المساء إن اختلف، n العدد، f الفضل والمصدر، q آيات [سورة، من، إلى]، only: 1 صباح فقط، 2 مساء فقط
static NSArray *QAdhkarMorningEvening(void) {
    return @[
        @{@"q": @[@[@2, @255, @255]], @"n": @1, @"f": @"من قالها حين يصبح أُجير من الجن حتى يمسي، ومن قالها حين يمسي أُجير منهم حتى يصبح. (الحاكم، وصححه الألباني)"},
        @{@"q": @[@[@112, @1, @4], @[@113, @1, @5], @[@114, @1, @6]], @"n": @3, @"bs": @1, @"f": @"من قالها حين يصبح وحين يمسي ثلاث مرات كفته من كل شيء. (أبو داود والترمذي)"},
        @{@"t": @"أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، رَبِّ أَسْأَلُكَ خَيْرَ مَا فِي هَذَا الْيَوْمِ وَخَيْرَ مَا بَعْدَهُ، وَأَعُوذُ بِكَ مِنْ شَرِّ مَا فِي هَذَا الْيَوْمِ وَشَرِّ مَا بَعْدَهُ، رَبِّ أَعُوذُ بِكَ مِنَ الْكَسَلِ وَسُوءِ الْكِبَرِ، رَبِّ أَعُوذُ بِكَ مِنْ عَذَابٍ فِي النَّارِ وَعَذَابٍ فِي الْقَبْرِ",
          @"e": @"أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، رَبِّ أَسْأَلُكَ خَيْرَ مَا فِي هَذِهِ اللَّيْلَةِ وَخَيْرَ مَا بَعْدَهَا، وَأَعُوذُ بِكَ مِنْ شَرِّ مَا فِي هَذِهِ اللَّيْلَةِ وَشَرِّ مَا بَعْدَهَا، رَبِّ أَعُوذُ بِكَ مِنَ الْكَسَلِ وَسُوءِ الْكِبَرِ، رَبِّ أَعُوذُ بِكَ مِنْ عَذَابٍ فِي النَّارِ وَعَذَابٍ فِي الْقَبْرِ",
          @"n": @1, @"f": @"(مسلم)"},
        @{@"t": @"اللَّهُمَّ بِكَ أَصْبَحْنَا، وَبِكَ أَمْسَيْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ النُّشُورُ",
          @"e": @"اللَّهُمَّ بِكَ أَمْسَيْنَا، وَبِكَ أَصْبَحْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ الْمَصِيرُ", @"n": @1, @"f": @"(الترمذي)"},
        @{@"t": @"اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ بِذَنْبِي فَاغْفِرْ لِي، فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ",
          @"n": @1, @"f": @"سيد الاستغفار: من قالها موقناً بها حين يمسي فمات من ليلته دخل الجنة، وكذلك إذا أصبح. (البخاري)"},
        @{@"t": @"اللَّهُمَّ إِنِّي أَصْبَحْتُ أُشْهِدُكَ، وَأُشْهِدُ حَمَلَةَ عَرْشِكَ، وَمَلَائِكَتَكَ، وَجَمِيعَ خَلْقِكَ، أَنَّكَ أَنْتَ اللَّهُ لَا إِلَهَ إِلَّا أَنْتَ وَحْدَكَ لَا شَرِيكَ لَكَ، وَأَنَّ مُحَمَّدًا عَبْدُكَ وَرَسُولُكَ",
          @"e": @"اللَّهُمَّ إِنِّي أَمْسَيْتُ أُشْهِدُكَ، وَأُشْهِدُ حَمَلَةَ عَرْشِكَ، وَمَلَائِكَتَكَ، وَجَمِيعَ خَلْقِكَ، أَنَّكَ أَنْتَ اللَّهُ لَا إِلَهَ إِلَّا أَنْتَ وَحْدَكَ لَا شَرِيكَ لَكَ، وَأَنَّ مُحَمَّدًا عَبْدُكَ وَرَسُولُكَ",
          @"n": @4, @"f": @"من قالها حين يصبح أو يمسي أربع مرات أعتقه الله من النار. (أبو داود)"},
        @{@"t": @"اللَّهُمَّ مَا أَصْبَحَ بِي مِنْ نِعْمَةٍ أَوْ بِأَحَدٍ مِنْ خَلْقِكَ فَمِنْكَ وَحْدَكَ لَا شَرِيكَ لَكَ، فَلَكَ الْحَمْدُ وَلَكَ الشُّكْرُ",
          @"e": @"اللَّهُمَّ مَا أَمْسَى بِي مِنْ نِعْمَةٍ أَوْ بِأَحَدٍ مِنْ خَلْقِكَ فَمِنْكَ وَحْدَكَ لَا شَرِيكَ لَكَ، فَلَكَ الْحَمْدُ وَلَكَ الشُّكْرُ",
          @"n": @1, @"f": @"من قالها حين يصبح فقد أدّى شكر يومه، ومن قالها حين يمسي فقد أدّى شكر ليلته. (أبو داود)"},
        @{@"t": @"اللَّهُمَّ عَافِنِي فِي بَدَنِي، اللَّهُمَّ عَافِنِي فِي سَمْعِي، اللَّهُمَّ عَافِنِي فِي بَصَرِي، لَا إِلَهَ إِلَّا أَنْتَ. اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْكُفْرِ وَالْفَقْرِ، وَأَعُوذُ بِكَ مِنْ عَذَابِ الْقَبْرِ، لَا إِلَهَ إِلَّا أَنْتَ", @"n": @3, @"f": @"(أبو داود)"},
        @{@"t": @"حَسْبِيَ اللَّهُ لَا إِلَهَ إِلَّا هُوَ عَلَيْهِ تَوَكَّلْتُ وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ", @"n": @7, @"f": @"من قالها حين يصبح وحين يمسي سبع مرات كفاه الله ما أهمّه من أمر الدنيا والآخرة. (ابن السني، وأبو داود موقوفاً)"},
        @{@"t": @"اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي الدُّنْيَا وَالْآخِرَةِ، اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي دِينِي وَدُنْيَايَ وَأَهْلِي وَمَالِي، اللَّهُمَّ اسْتُرْ عَوْرَاتِي، وَآمِنْ رَوْعَاتِي، اللَّهُمَّ احْفَظْنِي مِنْ بَيْنِ يَدَيَّ، وَمِنْ خَلْفِي، وَعَنْ يَمِينِي، وَعَنْ شِمَالِي، وَمِنْ فَوْقِي، وَأَعُوذُ بِعَظَمَتِكَ أَنْ أُغْتَالَ مِنْ تَحْتِي", @"n": @1, @"f": @"(أبو داود وابن ماجه)"},
        @{@"t": @"اللَّهُمَّ عَالِمَ الْغَيْبِ وَالشَّهَادَةِ، فَاطِرَ السَّمَاوَاتِ وَالْأَرْضِ، رَبَّ كُلِّ شَيْءٍ وَمَلِيكَهُ، أَشْهَدُ أَنْ لَا إِلَهَ إِلَّا أَنْتَ، أَعُوذُ بِكَ مِنْ شَرِّ نَفْسِي، وَمِنْ شَرِّ الشَّيْطَانِ وَشِرْكِهِ، وَأَنْ أَقْتَرِفَ عَلَى نَفْسِي سُوءًا أَوْ أَجُرَّهُ إِلَى مُسْلِمٍ", @"n": @1, @"f": @"(الترمذي وأبو داود)"},
        @{@"t": @"بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ", @"n": @3, @"f": @"من قالها ثلاثاً إذا أصبح وثلاثاً إذا أمسى لم يضره شيء. (أبو داود والترمذي)"},
        @{@"t": @"رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ نَبِيًّا", @"n": @3, @"f": @"من قالها حين يصبح وحين يمسي ثلاثاً كان حقاً على الله أن يرضيه يوم القيامة. (أحمد)"},
        @{@"t": @"يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ، أَصْلِحْ لِي شَأْنِي كُلَّهُ، وَلَا تَكِلْنِي إِلَى نَفْسِي طَرْفَةَ عَيْنٍ", @"n": @1, @"f": @"(الحاكم، وصححه)"},
        @{@"t": @"أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ رَبِّ الْعَالَمِينَ، اللَّهُمَّ إِنِّي أَسْأَلُكَ خَيْرَ هَذَا الْيَوْمِ: فَتْحَهُ، وَنَصْرَهُ، وَنُورَهُ، وَبَرَكَتَهُ، وَهُدَاهُ، وَأَعُوذُ بِكَ مِنْ شَرِّ مَا فِيهِ وَشَرِّ مَا بَعْدَهُ",
          @"e": @"أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ رَبِّ الْعَالَمِينَ، اللَّهُمَّ إِنِّي أَسْأَلُكَ خَيْرَ هَذِهِ اللَّيْلَةِ: فَتْحَهَا، وَنَصْرَهَا، وَنُورَهَا، وَبَرَكَتَهَا، وَهُدَاهَا، وَأَعُوذُ بِكَ مِنْ شَرِّ مَا فِيهَا وَشَرِّ مَا بَعْدَهَا", @"n": @1, @"f": @"(أبو داود)"},
        @{@"t": @"أَصْبَحْنَا عَلَى فِطْرَةِ الْإِسْلَامِ، وَعَلَى كَلِمَةِ الْإِخْلَاصِ، وَعَلَى دِينِ نَبِيِّنَا مُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ، وَعَلَى مِلَّةِ أَبِينَا إِبْرَاهِيمَ حَنِيفًا مُسْلِمًا وَمَا كَانَ مِنَ الْمُشْرِكِينَ",
          @"e": @"أَمْسَيْنَا عَلَى فِطْرَةِ الْإِسْلَامِ، وَعَلَى كَلِمَةِ الْإِخْلَاصِ، وَعَلَى دِينِ نَبِيِّنَا مُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ، وَعَلَى مِلَّةِ أَبِينَا إِبْرَاهِيمَ حَنِيفًا مُسْلِمًا وَمَا كَانَ مِنَ الْمُشْرِكِينَ", @"n": @1, @"f": @"(أحمد)"},
        @{@"t": @"سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", @"n": @100, @"f": @"لم يأتِ أحد يوم القيامة بأفضل مما جاء به إلا أحد قال مثل ما قال أو زاد عليه. (مسلم)"},
        @{@"t": @"لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ", @"n": @10, @"f": @"عشر مرات، أو مرة واحدة عند الكسل. (النسائي وأحمد)"},
        @{@"t": @"لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ", @"n": @100, @"only": @1, @"f": @"مائة مرة إذا أصبح: كانت له عدل عشر رقاب، وكُتبت له مائة حسنة، ومُحيت عنه مائة سيئة، وكانت له حرزاً من الشيطان يومه ذلك حتى يمسي. (البخاري ومسلم)"},
        @{@"t": @"سُبْحَانَ اللَّهِ وَبِحَمْدِهِ: عَدَدَ خَلْقِهِ، وَرِضَا نَفْسِهِ، وَزِنَةَ عَرْشِهِ، وَمِدَادَ كَلِمَاتِهِ", @"n": @3, @"only": @1, @"f": @"ثلاث مرات إذا أصبح. (مسلم)"},
        @{@"t": @"اللَّهُمَّ إِنِّي أَسْأَلُكَ عِلْمًا نَافِعًا، وَرِزْقًا طَيِّبًا، وَعَمَلًا مُتَقَبَّلًا", @"n": @1, @"only": @1, @"f": @"إذا أصبح. (ابن ماجه)"},
        @{@"t": @"أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ", @"n": @3, @"only": @2, @"f": @"من قالها حين يمسي ثلاث مرات لم تضره حُمَةٌ تلك الليلة. (أحمد)"},
        @{@"t": @"أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ", @"n": @100, @"f": @"مائة مرة في اليوم. (البخاري ومسلم)"},
        @{@"t": @"اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ", @"n": @10, @"f": @"من صلى عليّ حين يصبح عشراً وحين يمسي عشراً أدركته شفاعتي يوم القيامة. (الطبراني)"},
    ];
}
static NSArray *QAdhkarAfterPrayer(void) {
    return @[
        @{@"t": @"أَسْتَغْفِرُ اللَّهَ، أَسْتَغْفِرُ اللَّهَ، أَسْتَغْفِرُ اللَّهَ. اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ، تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالْإِكْرَامِ", @"n": @1, @"f": @"(مسلم)"},
        @{@"t": @"لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، اللَّهُمَّ لَا مَانِعَ لِمَا أَعْطَيْتَ، وَلَا مُعْطِيَ لِمَا مَنَعْتَ، وَلَا يَنْفَعُ ذَا الْجَدِّ مِنْكَ الْجَدُّ", @"n": @1, @"f": @"(البخاري ومسلم)"},
        @{@"t": @"لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ، لَا إِلَهَ إِلَّا اللَّهُ، وَلَا نَعْبُدُ إِلَّا إِيَّاهُ، لَهُ النِّعْمَةُ وَلَهُ الْفَضْلُ، وَلَهُ الثَّنَاءُ الْحَسَنُ، لَا إِلَهَ إِلَّا اللَّهُ مُخْلِصِينَ لَهُ الدِّينَ وَلَوْ كَرِهَ الْكَافِرُونَ", @"n": @1, @"f": @"(مسلم)"},
        @{@"t": @"سُبْحَانَ اللَّهِ", @"n": @33, @"f": @"ثم الحمد لله ٣٣، والله أكبر ٣٣، وتمام المائة بالتهليل: غُفرت خطاياه وإن كانت مثل زبد البحر. (مسلم)"},
        @{@"t": @"الْحَمْدُ لِلَّهِ", @"n": @33},
        @{@"t": @"اللَّهُ أَكْبَرُ", @"n": @33},
        @{@"t": @"لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ", @"n": @1, @"f": @"تمام المائة."},
        @{@"q": @[@[@2, @255, @255]], @"n": @1, @"f": @"من قرأها دبر كل صلاة لم يمنعه من دخول الجنة إلا أن يموت. (النسائي)"},
        @{@"q": @[@[@112, @1, @4], @[@113, @1, @5], @[@114, @1, @6]], @"n": @1, @"bs": @1, @"f": @"بعد كل صلاة مرة، وبعد الفجر والمغرب ثلاث مرات. (أبو داود والترمذي)"},
        @{@"t": @"لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، يُحْيِي وَيُمِيتُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ", @"n": @10, @"f": @"عشر مرات بعد صلاة المغرب والفجر. (الترمذي وأحمد)"},
        @{@"t": @"اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ، وَشُكْرِكَ، وَحُسْنِ عِبَادَتِكَ", @"n": @1, @"f": @"وصية النبي ﷺ لمعاذ أن يقولها دبر كل صلاة. (أبو داود والنسائي)"},
    ];
}
static NSArray *QAdhkarSleep(void) {
    return @[
        @{@"q": @[@[@112, @1, @4], @[@113, @1, @5], @[@114, @1, @6]], @"n": @3, @"bs": @1, @"f": @"يجمع كفّيه وينفث فيهما ويقرأ، ثم يمسح بهما ما استطاع من جسده، يبدأ برأسه ووجهه، ثلاث مرات. (البخاري ومسلم)"},
        @{@"q": @[@[@2, @255, @255]], @"n": @1, @"f": @"من قرأها إذا أوى إلى فراشه لم يزل عليه من الله حافظ، ولا يقربه شيطان حتى يصبح. (البخاري)"},
        @{@"q": @[@[@2, @285, @286]], @"n": @1, @"f": @"من قرأ بالآيتين من آخر سورة البقرة في ليلة كفتاه. (البخاري ومسلم)"},
        @{@"t": @"بِاسْمِكَ رَبِّي وَضَعْتُ جَنْبِي، وَبِكَ أَرْفَعُهُ، فَإِنْ أَمْسَكْتَ نَفْسِي فَارْحَمْهَا، وَإِنْ أَرْسَلْتَهَا فَاحْفَظْهَا بِمَا تَحْفَظُ بِهِ عِبَادَكَ الصَّالِحِينَ", @"n": @1, @"f": @"(البخاري ومسلم)"},
        @{@"t": @"اللَّهُمَّ قِنِي عَذَابَكَ يَوْمَ تَبْعَثُ عِبَادَكَ", @"n": @3, @"f": @"كان ﷺ إذا أراد أن يرقد وضع يده اليمنى تحت خده ثم يقولها ثلاث مرات. (أبو داود)"},
        @{@"t": @"بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا", @"n": @1, @"f": @"(البخاري)"},
        @{@"t": @"سُبْحَانَ اللَّهِ", @"n": @33, @"f": @"ثم الحمد لله ٣٣، والله أكبر ٣٤: فهو خير لكما من خادم. (البخاري ومسلم)"},
        @{@"t": @"الْحَمْدُ لِلَّهِ", @"n": @33},
        @{@"t": @"اللَّهُ أَكْبَرُ", @"n": @34},
        @{@"t": @"اللَّهُمَّ أَسْلَمْتُ نَفْسِي إِلَيْكَ، وَفَوَّضْتُ أَمْرِي إِلَيْكَ، وَوَجَّهْتُ وَجْهِي إِلَيْكَ، وَأَلْجَأْتُ ظَهْرِي إِلَيْكَ، رَغْبَةً وَرَهْبَةً إِلَيْكَ، لَا مَلْجَأَ وَلَا مَنْجَا مِنْكَ إِلَّا إِلَيْكَ، آمَنْتُ بِكِتَابِكَ الَّذِي أَنْزَلْتَ، وَبِنَبِيِّكَ الَّذِي أَرْسَلْتَ", @"n": @1, @"f": @"اجعلهن آخر ما تقول: فإن متَّ متَّ على الفطرة. (البخاري ومسلم)"},
    ];
}
static NSArray *QAdhkarWake(void) {
    return @[
        @{@"t": @"الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَ مَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ", @"n": @1, @"f": @"(البخاري ومسلم)"},
        @{@"t": @"الْحَمْدُ لِلَّهِ الَّذِي عَافَانِي فِي جَسَدِي، وَرَدَّ عَلَيَّ رُوحِي، وَأَذِنَ لِي بِذِكْرِهِ", @"n": @1, @"f": @"(الترمذي)"},
        @{@"t": @"لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ، وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ الْعَلِيِّ الْعَظِيمِ، رَبِّ اغْفِرْ لِي", @"n": @1, @"f": @"من تعارّ من الليل فقالها غُفر له، فإن دعا استُجيب له، فإن قام فتوضأ وصلى قُبلت صلاته. (البخاري)"},
    ];
}
static NSArray *QAdhkarCategories(void) { return @[@"أذكار الصباح", @"أذكار المساء", @"أذكار بعد الصلاة", @"أذكار النوم", @"أذكار الاستيقاظ"]; }
static NSArray *QAdhkarFor(NSInteger cat) {
    NSMutableArray *r = [NSMutableArray array];
    NSArray *src = cat <= 1 ? QAdhkarMorningEvening() : (cat == 2 ? QAdhkarAfterPrayer() : (cat == 3 ? QAdhkarSleep() : QAdhkarWake()));
    for (NSDictionary *d in src) {
        int only = [d[@"only"] intValue];
        if (cat <= 1 && only && only != cat + 1) continue;
        NSMutableDictionary *m = [d mutableCopy];
        if (cat == 1 && d[@"e"]) m[@"t"] = d[@"e"];
        [r addObject:m];
    }
    return r;
}
// نص الآيات من بيانات المصحف نفسها (بدون كتابة يدوية)
static NSString *QQuranText(NSArray *refs, BOOL basmala) {
    QData *q = QData.shared; NSMutableArray *parts = [NSMutableArray array];
    for (NSArray *r in refs) {
        int s = [r[0] intValue]; NSMutableString *m = [NSMutableString string];
        if (basmala) [m appendFormat:@"%@\n", [q plainTextOfAyah:0]];
        for (int a = [r[1] intValue]; a <= [r[2] intValue]; a++) {
            int idx = [q ayahIndexSura:s aya:a];
            [m appendFormat:@"%@ ﴿%@﴾ ", [q plainTextOfAyah:idx], QNum(a)];
        }
        [parts addObject:[m stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]];
    }
    return [parts componentsJoinedByString:@"\n\n"];
}

#pragma mark - شاشة الأذكار

@interface QAdhkarVC : UITableViewController
@property (nonatomic) NSInteger cat;
@property (nonatomic, strong) NSArray *items;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *left;
@property (nonatomic) CGFloat fs;
@end

@implementation QAdhkarVC
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    QTheme *t = QTheme.current; self.tableView.backgroundColor = t.bg; self.view.tintColor = t.accent;
    self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 160; self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.title = QAdhkarCategories()[self.cat];
    self.fs = [NSUserDefaults.standardUserDefaults doubleForKey:@"q_afs"] ?: 21;
    self.items = QAdhkarFor(self.cat);
    [self resetCounts];
    self.navigationItem.leftBarButtonItems = @[[[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.counterclockwise"] style:UIBarButtonItemStylePlain target:self action:@selector(resetAsk)],
        [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"textformat.size"] style:UIBarButtonItemStylePlain target:self action:@selector(fontAsk:)]];
    UILabel *h = XL(@"اضغط على الذكر في كل مرة تقوله، والعدّاد ينقص حتى يكتمل.", QFont(14, UIFontWeightMedium), t.dim); h.textAlignment = NSTextAlignmentCenter;
    h.frame = CGRectMake(0, 0, 300, 44); self.tableView.tableHeaderView = h;
}
- (NSString *)stateKey {
    NSDateFormatter *f = [NSDateFormatter new]; f.dateFormat = @"yyyyMMdd"; f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    return [NSString stringWithFormat:@"az_%ld_%@", (long)self.cat, [f stringFromDate:NSDate.date]];
}
- (void)resetCounts {
    NSArray *saved = self.cat <= 1 ? [NSUserDefaults.standardUserDefaults arrayForKey:[self stateKey]] : nil;
    self.left = [NSMutableArray array];
    for (NSInteger i = 0; i < (NSInteger)self.items.count; i++) [self.left addObject:(saved.count == self.items.count) ? saved[i] : self.items[i][@"n"]];
}
- (void)save { if (self.cat <= 1) [NSUserDefaults.standardUserDefaults setObject:self.left forKey:[self stateKey]]; }
- (void)resetAsk {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"البدء من جديد؟" message:@"ترجع كل العدّادات من أولها." preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"ابدأ من جديد" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:[self stateKey]]; [self resetCounts]; [self.tableView reloadData]; }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)fontAsk:(UIBarButtonItem *)b {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"حجم الخط" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    a.popoverPresentationController.barButtonItem = b;
    for (NSNumber *n in @[@17, @19, @21, @24, @28, @32]) [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@%@", QNum(n.integerValue), fabs(n.doubleValue - self.fs) < 0.5 ? @"  ✓" : @""] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        self.fs = n.doubleValue; [NSUserDefaults.standardUserDefaults setDouble:self.fs forKey:@"q_afs"]; [self.tableView reloadData]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return self.items.count; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return 1; }
- (CGFloat)tableView:(UITableView *)tv heightForHeaderInSection:(NSInteger)s { return 6; }
- (CGFloat)tableView:(UITableView *)tv heightForFooterInSection:(NSInteger)s { return 6; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    QTheme *t = QTheme.current; NSDictionary *d = self.items[ip.section];
    NSInteger left = self.left[ip.section].integerValue, total = [d[@"n"] integerValue]; BOOL done = left <= 0;
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    c.backgroundColor = done ? [t.accent colorWithAlphaComponent:t.dark ? 0.18 : 0.10] : t.card; c.selectionStyle = UITableViewCellSelectionStyleNone;
    BOOL quran = d[@"q"] != nil;
    NSString *text = quran ? QQuranText(d[@"q"], [d[@"bs"] boolValue]) : d[@"t"];
    NSMutableParagraphStyle *ps = [NSMutableParagraphStyle new]; ps.lineSpacing = self.fs * 0.5; ps.baseWritingDirection = NSWritingDirectionRightToLeft; ps.alignment = NSTextAlignmentNatural;
    UILabel *tl = [UILabel new]; tl.numberOfLines = 0;
    tl.attributedText = [[NSAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: quran ? QHafs(self.fs + 3) : QFont(self.fs, UIFontWeightMedium), NSForegroundColorAttributeName: done ? t.dim : t.ink, NSParagraphStyleAttributeName: ps}];
    NSMutableArray *rows = [NSMutableArray arrayWithObject:tl];
    if (d[@"f"]) [rows addObject:XL(d[@"f"], QFont(13, UIFontWeightRegular), t.dim)];
    // العدّاد
    UILabel *cnt = XL(done ? @"تم ✓" : (total == 1 ? @"مرة واحدة" : [NSString stringWithFormat:@"باقي %@ من %@", QNum(left), QNum(total)]), QFont(15, UIFontWeightBold), done ? UIColor.systemGreenColor : t.accent);
    UIProgressView *pv = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleBar]; pv.progress = total ? (total - left) / (float)total : 1;
    pv.progressTintColor = done ? UIColor.systemGreenColor : t.accent; pv.trackTintColor = t.line; pv.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;
    UIStackView *cr = [[UIStackView alloc] initWithArrangedSubviews:@[cnt, pv]]; cr.spacing = 12; cr.alignment = UIStackViewAlignmentCenter;
    [rows addObject:cr];
    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:rows]; st.axis = UILayoutConstraintAxisVertical; st.spacing = 10;
    XPin(st, c.contentView, UIEdgeInsetsMake(16, 16, 16, 16));
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    NSInteger left = self.left[ip.section].integerValue;
    if (left <= 0) return;
    left--; self.left[ip.section] = @(left); [self save];
    QHaptic(left == 0 ? 2 : 0);
    [tv reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
    if (left == 0) {
        NSInteger next = ip.section + 1; while (next < (NSInteger)self.items.count && self.left[next].integerValue <= 0) next++;
        if (next < (NSInteger)self.items.count) [tv scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:next] atScrollPosition:UITableViewScrollPositionTop animated:YES];
        else {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"تقبّل الله منك 🤍" message:[NSString stringWithFormat:@"أتممت %@.", QAdhkarCategories()[self.cat]] preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"الحمد لله" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:a animated:YES completion:nil];
        }
    }
}
@end

#pragma mark - المسبحة

@interface QTasbihVC : UIViewController
@property (nonatomic, strong) UILabel *countL, *phraseL, *totalL;
@property (nonatomic, strong) UIButton *bead;
@property (nonatomic) NSInteger phrase, count, target;
@end

@implementation QTasbihVC
- (NSArray *)phrases { return @[@"سُبْحَانَ اللَّهِ", @"الْحَمْدُ لِلَّهِ", @"اللَّهُ أَكْبَرُ", @"لَا إِلَهَ إِلَّا اللَّهُ", @"أَسْتَغْفِرُ اللَّهَ", @"سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", @"لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ", @"اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ"]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    QTheme *t = QTheme.current; self.view.backgroundColor = t.bg; self.view.tintColor = t.accent; self.title = @"المسبحة";
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults;
    self.phrase = [u integerForKey:@"tb_p"]; self.count = [u integerForKey:@"tb_c"]; self.target = [u integerForKey:@"tb_t"] ?: 33;
    self.phraseL = XL(@"", QFont(28, UIFontWeightBold), t.ink); self.phraseL.textAlignment = NSTextAlignmentCenter;
    self.countL = XL(@"", [UIFont monospacedDigitSystemFontOfSize:72 weight:UIFontWeightHeavy], t.accent); self.countL.textAlignment = NSTextAlignmentCenter;
    self.totalL = XL(@"", QFont(15, UIFontWeightMedium), t.dim); self.totalL.textAlignment = NSTextAlignmentCenter;
    self.bead = [UIButton buttonWithType:UIButtonTypeCustom]; self.bead.backgroundColor = t.accent; self.bead.layer.cornerRadius = 90;
    self.bead.layer.shadowColor = t.accent.CGColor; self.bead.layer.shadowOpacity = 0.35; self.bead.layer.shadowRadius = 16; self.bead.layer.shadowOffset = CGSizeMake(0, 6);
    [self.bead setImage:[UIImage systemImageNamed:@"hand.tap.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:44]] forState:UIControlStateNormal]; self.bead.tintColor = UIColor.whiteColor;
    [self.bead addTarget:self action:@selector(tap) forControlEvents:UIControlEventTouchDown];
    UIStackView *btns = [[UIStackView alloc] initWithArrangedSubviews:@[XBtn(@"الذكر", @"text.quote", NO, self, @selector(pickPhrase:)), XBtn(@"العدد", @"number", NO, self, @selector(pickTarget:)), XBtn(@"تصفير", @"arrow.counterclockwise", NO, self, @selector(zero))]];
    btns.spacing = 8; btns.distribution = UIStackViewDistributionFillEqually;
    for (UIView *v in @[self.phraseL, self.countL, self.totalL, self.bead, btns]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:v]; }
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.phraseL.topAnchor constraintEqualToAnchor:g.topAnchor constant:24], [self.phraseL.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20], [self.phraseL.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],
        [self.countL.topAnchor constraintEqualToAnchor:self.phraseL.bottomAnchor constant:16], [self.countL.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        [self.totalL.topAnchor constraintEqualToAnchor:self.countL.bottomAnchor constant:4], [self.totalL.centerXAnchor constraintEqualToAnchor:g.centerXAnchor],
        [self.bead.centerXAnchor constraintEqualToAnchor:g.centerXAnchor], [self.bead.widthAnchor constraintEqualToConstant:180], [self.bead.heightAnchor constraintEqualToConstant:180],
        [self.bead.topAnchor constraintGreaterThanOrEqualToAnchor:self.totalL.bottomAnchor constant:24],
        [self.bead.bottomAnchor constraintEqualToAnchor:btns.topAnchor constant:-36],
        [btns.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16], [btns.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16], [btns.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-16]]];
    [self refresh];
}
- (void)refresh {
    self.phraseL.text = self.phrases[MIN(self.phrase, (NSInteger)self.phrases.count - 1)];
    self.countL.text = QNum(self.count);
    NSInteger total = [NSUserDefaults.standardUserDefaults integerForKey:@"tb_total"];
    self.totalL.text = [NSString stringWithFormat:@"الهدف %@ • المجموع الكلي %@", self.target > 0 ? QNum(self.target) : @"مفتوح", QNum(total)];
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults; [u setInteger:self.phrase forKey:@"tb_p"]; [u setInteger:self.count forKey:@"tb_c"]; [u setInteger:self.target forKey:@"tb_t"];
}
- (void)tap {
    self.count++;
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults; [u setInteger:[u integerForKey:@"tb_total"] + 1 forKey:@"tb_total"];
    BOOL hit = self.target > 0 && self.count % self.target == 0;
    QHaptic(hit ? 2 : 0);
    [UIView animateWithDuration:0.08 animations:^{ self.bead.transform = CGAffineTransformMakeScale(0.93, 0.93); } completion:^(BOOL f) { [UIView animateWithDuration:0.12 animations:^{ self.bead.transform = CGAffineTransformIdentity; }]; }];
    if (hit) { self.countL.textColor = UIColor.systemGreenColor; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ self.countL.textColor = QTheme.current.accent; }); }
    [self refresh];
}
- (void)zero { self.count = 0; QHaptic(1); [self refresh]; }
- (void)pickPhrase:(UIButton *)b {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"اختر الذكر" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    a.popoverPresentationController.sourceView = b; a.popoverPresentationController.sourceRect = b.bounds;
    for (NSInteger i = 0; i < (NSInteger)self.phrases.count; i++) [a addAction:[UIAlertAction actionWithTitle:self.phrases[i] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { self.phrase = i; self.count = 0; [self refresh]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)pickTarget:(UIButton *)b {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"العدد" message:@"يهتز الجوال كل ما وصلت للعدد." preferredStyle:UIAlertControllerStyleActionSheet];
    a.popoverPresentationController.sourceView = b; a.popoverPresentationController.sourceRect = b.bounds;
    for (NSNumber *n in @[@33, @34, @100, @1000, @0]) [a addAction:[UIAlertAction actionWithTitle:n.integerValue ? QNum(n.integerValue) : @"بدون حد" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { self.target = n.integerValue; [self refresh]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - قائمة الأذكار

@interface QAdhkarHomeVC : UITableViewController @end
@implementation QAdhkarHomeVC
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad]; QTheme *t = QTheme.current; self.tableView.backgroundColor = t.bg; self.view.tintColor = t.accent; self.title = @"الأذكار";
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.tableView reloadData]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 3; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return s == 0 ? 5 : 1; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return @[@"من حصن المسلم", @"المسبحة", @"التذكير"][s]; }
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s { return s == 2 ? @"تذكير بأذكار الصباح بعد الفجر بنصف ساعة، وبأذكار المساء بعد العصر بنصف ساعة، حسب مواقيت مدينتك." : nil; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    QTheme *t = QTheme.current; UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    c.backgroundColor = t.card; c.tintColor = t.accent;
    UIListContentConfiguration *cf = [UIListContentConfiguration subtitleCellConfiguration];
    cf.textProperties.font = QFont(18, UIFontWeightSemibold); cf.textProperties.color = t.ink; cf.secondaryTextProperties.color = t.dim; cf.imageProperties.tintColor = t.accent;
    if (ip.section == 0) {
        NSArray *icons = @[@"sunrise.fill", @"sunset.fill", @"building.columns.fill", @"moon.zzz.fill", @"alarm.fill"];
        cf.text = QAdhkarCategories()[ip.row]; cf.image = [UIImage systemImageNamed:icons[ip.row]];
        cf.secondaryText = [NSString stringWithFormat:@"%@ ذكر", QNum(QAdhkarFor(ip.row).count)];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (ip.section == 1) { cf.text = @"المسبحة الإلكترونية"; cf.image = [UIImage systemImageNamed:@"circle.grid.cross.fill"]; c.accessoryType = UITableViewCellAccessoryDisclosureIndicator; }
    else {
        cf.text = @"تذكير بأذكار الصباح والمساء"; cf.image = [UIImage systemImageNamed:@"bell.fill"];
        UISwitch *sw = [UISwitch new]; sw.on = [NSUserDefaults.standardUserDefaults boolForKey:@"az_alerts"]; sw.onTintColor = t.accent;
        [sw addTarget:self action:@selector(sw:) forControlEvents:UIControlEventValueChanged]; c.accessoryView = sw; c.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    c.contentConfiguration = cf; return c;
}
- (void)sw:(UISwitch *)s {
    if (!s.on) { [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"az_alerts"]; QSchedulePrayerAlerts(); return; }
    [UNUserNotificationCenter.currentNotificationCenter requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound completionHandler:^(BOOL ok, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) { s.on = NO; [self presentViewController:QAlert(@"التنبيهات مقفلة", @"فعّل التنبيهات لتطبيق مصحفي من إعدادات الجوال.") animated:YES completion:nil]; return; }
            [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"az_alerts"]; QSchedulePrayerAlerts(); QHaptic(2);
        });
    }];
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 0) [self.navigationController pushViewController:QMakeAdhkarList(ip.row) animated:YES];
    else if (ip.section == 1) [self.navigationController pushViewController:QMakeTasbih() animated:YES];
}
@end

UIViewController *QMakeAdhkar(void) { return [QAdhkarHomeVC new]; }
UIViewController *QMakeAdhkarList(NSInteger cat) { QAdhkarVC *v = [QAdhkarVC new]; v.cat = cat; return v; }
UIViewController *QMakeTasbih(void) { return [QTasbihVC new]; }

// تذكير الأذكار: بعد الفجر والعصر بنصف ساعة
void QScheduleAdhkarAlerts(UNUserNotificationCenter *nc) {
    if (![NSUserDefaults.standardUserDefaults boolForKey:@"az_alerts"]) return;
    NSDate *now = NSDate.date;
    for (int day = 0; day < 7; day++) {
        NSArray *t = QPrayerTimesFor([now dateByAddingTimeInterval:day * 86400]);
        for (int k = 0; k < 2; k++) {
            NSDate *at = [t[k == 0 ? 0 : 3] dateByAddingTimeInterval:30 * 60];
            if ([at compare:now] != NSOrderedDescending) continue;
            UNMutableNotificationContent *ct = [UNMutableNotificationContent new];
            ct.title = k == 0 ? @"أذكار الصباح ☀️" : @"أذكار المساء 🌙";
            ct.body = k == 0 ? @"أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ… اضغط لقراءة أذكار الصباح." : @"أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ… اضغط لقراءة أذكار المساء.";
            ct.sound = UNNotificationSound.defaultSound; ct.userInfo = @{@"adhkar": @(k)};
            NSDateComponents *dc = [NSCalendar.currentCalendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute fromDate:at];
            [nc addNotificationRequest:[UNNotificationRequest requestWithIdentifier:[NSString stringWithFormat:@"pr-az-%d-%d", day, k] content:ct trigger:[UNCalendarNotificationTrigger triggerWithDateMatchingComponents:dc repeats:NO]] withCompletionHandler:nil];
        }
    }
}
