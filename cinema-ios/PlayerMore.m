// مزايا المشغّل الإضافية: تخطي المقدمة، الحلقة التالية تلقائياً، الفصول، مؤقت النوم، تقوية الصوت، الوضع الليلي، معلومات التشغيل
#import "PlayerPriv.h"

@implementation CNPlayerVC (Extras)

static BOOL CNOn(NSString *k) { return ![[CNStore.shared setting:k] isEqualToString:@"no"]; }

- (void)extrasSetup {
    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
    c.baseBackgroundColor = [UIColor colorWithWhite:1 alpha:0.92]; c.baseForegroundColor = UIColor.blackColor;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.image = [UIImage systemImageNamed:@"forward.end.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold]];
    c.imagePadding = 8;
    c.attributedTitle = [[NSAttributedString alloc] initWithString:L(@"تخطي المقدمة") attributes:@{NSFontAttributeName: CNFont(15, UIFontWeightBold)}];
    c.contentInsets = NSDirectionalEdgeInsetsMake(11, 18, 11, 18);
    self.skipBtn = [UIButton buttonWithConfiguration:c primaryAction:nil];
    [self.skipBtn addTarget:self action:@selector(skipIntro) forControlEvents:UIControlEventTouchUpInside];
    self.skipBtn.hidden = YES; self.skipBtn.alpha = 0;
    self.skipBtn.semanticContentAttribute = CNIsArabic() ? UISemanticContentAttributeForceRightToLeft : UISemanticContentAttributeForceLeftToRight;
    self.skipBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.skipBtn];
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.skipBtn.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-24],
        [self.skipBtn.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-110],
    ]];
}

#pragma mark - عند فتح الملف

- (void)extrasFileLoaded {
    NSInteger n = [[self getProp:@"chapter-list/count"] integerValue];
    NSMutableArray *ch = [NSMutableArray array];
    for (NSInteger i = 0; i < n && i < 300; i++) {
        NSString *t = [self getProp:[NSString stringWithFormat:@"chapter-list/%ld/title", (long)i]] ?: @"";
        double tm = [[self getProp:[NSString stringWithFormat:@"chapter-list/%ld/time", (long)i]] doubleValue];
        [ch addObject:@{@"title": t, @"time": @(tm)}];
    }
    self.chapters = ch;
    self.introStart = self.introEnd = self.creditsStart = 0;
    NSRegularExpression *intro = [NSRegularExpression regularExpressionWithPattern:@"\\b(intro|opening|op|title sequence|recap)\\b|مقدمة|المقدمة|بداية|شارة|تتر" options:NSRegularExpressionCaseInsensitive error:nil];
    NSRegularExpression *credits = [NSRegularExpression regularExpressionWithPattern:@"\\b(credits|ending|end credits|outro|ed|preview|next episode)\\b|النهاية|نهاية|الختام|الخاتمة" options:NSRegularExpressionCaseInsensitive error:nil];
    for (NSUInteger i = 0; i < ch.count; i++) {
        NSString *t = ch[i][@"title"];
        double tm = [ch[i][@"time"] doubleValue];
        double end = i + 1 < ch.count ? [ch[i + 1][@"time"] doubleValue] : 0;
        if (!self.introEnd && end > tm && end - tm < 300 && tm < 900 && [intro firstMatchInString:t options:0 range:NSMakeRange(0, t.length)]) { self.introStart = tm; self.introEnd = end; }
        if (!self.creditsStart && i > 0 && [credits firstMatchInString:t options:0 range:NSMakeRange(0, t.length)]) self.creditsStart = tm;
    }
    self.nextItem = CNNextEpisode(self.item);
    // الترجمة التلقائية: بعد لحظة حتى تُضاف الترجمات المحفوظة وتظهر ترجمات الملف
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self autoSubtitle]; });
    CNLog(@"chapters %lu intro %.0f-%.0f credits %.0f next %@", (unsigned long)ch.count, self.introStart, self.introEnd, self.creditsStart, self.nextItem.name);
}

#pragma mark - الترجمة التلقائية

// هل في الملف (أو المحفوظة) ترجمة بهذه اللغة؟
- (BOOL)hasSubLang:(NSString *)pl {
    NSArray *codes = [pl isEqualToString:@"en"] ? @[@"en", @"eng", @"english"] : @[@"ar", @"ara", @"arabic", @"عربي", @"العربية"];
    for (NSDictionary *t in [self tracks:@"sub"]) {
        NSString *l = [t[@"lang"] lowercaseString], *ti = [t[@"title"] lowercaseString];
        for (NSString *c in codes) if ([l isEqualToString:c] || [ti containsString:c]) return YES;
    }
    return NO;
}

- (void)autoSubtitle {
    if (self.closing || !self.mpv || !CNOn(@"autosub")) return;
    if ([CNStore.shared folderOf:self.item]) return;   // الفيديوهات الخاصة لا يُرسل عنها شيء للإنترنت
    NSString *pl = [CNStore.shared setting:@"sublang"] ?: @"ar";
    if ([CNStore.shared subtitlesFor:self.item].count) return;   // عنده ترجمة محفوظة من قبل
    if ([self hasSubLang:pl]) { CNLog(@"autosub: file already has %@", pl); return; }
    NSDate *tried = [CNStore.shared stateFor:self.item][@"autosubTried"];
    if (tried && -tried.timeIntervalSinceNow < 86400) return;   // لم يجد شيئاً اليوم، لا يكرر كل مرة
    [CNStore.shared setState:NSDate.date key:@"autosubTried" item:self.item];
    CNLog(@"autosub: searching %@ for %@", pl, self.item.name);
    __weak CNPlayerVC *ws = self;
    [CNSubs.shared searchFor:self.item langs:@[pl] completion:^(NSArray *res, NSString *err) {
        NSDictionary *best = res.firstObject;   // مرتبة: المطابقة لبصمة الملف أولاً، ثم الأكثر تحميلاً
        if (!best || ws.closing || !ws.mpv) { CNLog(@"autosub: none (%@)", err); return; }
        [CNSubs.shared download:best forItem:ws.item completion:^(NSString *path, NSString *e2) {
            if (!path || ws.closing || !ws.mpv) { CNLog(@"autosub: download failed %@", e2); return; }
            [ws command:@[@"sub-add", path, @"select"]];
            CNLog(@"autosub: loaded %@ match=%@", best[@"name"], best[@"match"]);
            [ws flash:[pl isEqualToString:@"en"] ? L(@"أُضيفت ترجمة إنجليزية تلقائياً") : L(@"أُضيفت ترجمة عربية تلقائياً")];
        }];
    }];
}

#pragma mark - كل تحديث للوقت

- (void)extrasTick {
    double p = self.pos, d = self.dur;
    BOOL showSkip = CNOn(@"skipintro") && self.introEnd > 0 && p >= self.introStart - 0.5 && p < self.introEnd - 1.5;
    if (showSkip == self.skipBtn.hidden) {
        if (showSkip) self.skipBtn.hidden = NO;
        [UIView animateWithDuration:0.25 animations:^{ self.skipBtn.alpha = showSkip ? 1 : 0; } completion:^(BOOL f) { if (!showSkip) self.skipBtn.hidden = YES; }];
    }
    if (d > 60 && !self.markedWatched && p > d * 0.92) {
        self.markedWatched = YES;
        [CNStore.shared setState:@YES key:@"watched" item:self.item];
    }
    if (self.nextItem && !self.upNextShown && !self.upNextDismissed && d > 120) {
        double trigger = self.creditsStart > d * 0.6 ? self.creditsStart : d - 25;
        if (p >= trigger) [self showUpNext:CNOn(@"autonext") && !self.sleepAtEnd ? 10 : 0];
    }
}

- (void)skipIntro {
    if (self.introEnd <= 0) return;
    [self seekAbs:self.introEnd];
    [self flash:L(@"تم تخطي المقدمة")];
}

#pragma mark - الحلقة التالية

- (void)showUpNext:(NSInteger)seconds {
    if (self.upNextShown || !self.nextItem) return;
    self.upNextShown = YES;
    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.92];
    card.layer.cornerRadius = 16; card.layer.cornerCurve = kCACornerCurveContinuous;
    card.semanticContentAttribute = CNIsArabic() ? UISemanticContentAttributeForceRightToLeft : UISemanticContentAttributeForceLeftToRight;
    UILabel *head = [UILabel new]; head.text = L(@"الحلقة التالية"); head.font = CNFont(12, UIFontWeightRegular); head.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    UILabel *name = [UILabel new]; name.text = self.nextItem.displayTitle; name.font = CNFont(15, UIFontWeightBold); name.textColor = UIColor.whiteColor; name.numberOfLines = 2;
    NSString *ept = self.nextItem.meta[@"epTitle"];
    UILabel *sub = [UILabel new]; sub.text = ept ?: @""; sub.font = CNFont(12, UIFontWeightRegular); sub.textColor = [UIColor colorWithWhite:1 alpha:0.7]; sub.hidden = !ept.length;
    UIButtonConfiguration *pc = [UIButtonConfiguration filledButtonConfiguration];
    pc.baseBackgroundColor = UIColor.whiteColor; pc.baseForegroundColor = UIColor.blackColor;
    pc.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    pc.image = [UIImage systemImageNamed:@"play.fill"]; pc.imagePadding = 6;
    pc.attributedTitle = [[NSAttributedString alloc] initWithString:L(@"تشغيل الآن") attributes:@{NSFontAttributeName: CNFont(14, UIFontWeightBold)}];
    UIButton *go = [UIButton buttonWithConfiguration:pc primaryAction:[UIAction actionWithHandler:^(UIAction *_) { [self playNext]; }]];
    UIButtonConfiguration *xc = [UIButtonConfiguration plainButtonConfiguration];
    xc.baseForegroundColor = [UIColor colorWithWhite:1 alpha:0.8];
    xc.attributedTitle = [[NSAttributedString alloc] initWithString:L(@"إخفاء") attributes:@{NSFontAttributeName: CNFont(13, UIFontWeightRegular)}];
    UIButton *x = [UIButton buttonWithConfiguration:xc primaryAction:[UIAction actionWithHandler:^(UIAction *_) { [self hideUpNext]; }]];
    self.upNextCount = [UILabel new];
    self.upNextCount.font = CNFont(12, UIFontWeightRegular); self.upNextCount.textColor = [UIColor colorWithWhite:1 alpha:0.7];
    UIStackView *btns = [[UIStackView alloc] initWithArrangedSubviews:@[go, x]]; btns.spacing = 8;
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[head, name, sub, self.upNextCount, btns]];
    s.axis = UILayoutConstraintAxisVertical; s.spacing = 4; s.alignment = UIStackViewAlignmentLeading;
    [s setCustomSpacing:10 afterView:self.upNextCount];
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:s];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:card];
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [s.topAnchor constraintEqualToAnchor:card.topAnchor constant:14], [s.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14],
        [s.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16], [s.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [card.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],
        [card.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-104],
        [card.widthAnchor constraintEqualToConstant:280],
    ]];
    card.alpha = 0;
    [UIView animateWithDuration:0.3 animations:^{ card.alpha = 1; }];
    self.upNext = card;
    self.upNextLeft = seconds;
    [self updateUpNextCount];
    if (seconds > 0) {
        __weak CNPlayerVC *ws = self;
        self.upNextTimer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) {
            if (ws.paused && !ws.air.active) return;   // يتوقف العد إذا أوقف المشاهد التشغيل
            ws.upNextLeft--;
            [ws updateUpNextCount];
            if (ws.upNextLeft <= 0) { [t invalidate]; [ws playNext]; }
        }];
    }
}
- (void)updateUpNextCount {
    self.upNextCount.hidden = self.upNextLeft <= 0;
    self.upNextCount.text = [NSString stringWithFormat:L(@"تبدأ خلال %ld ثوانٍ"), (long)MAX(0, self.upNextLeft)];
}
- (void)hideUpNext {
    [self.upNextTimer invalidate];
    self.upNextDismissed = YES;
    UIView *c = self.upNext;
    [UIView animateWithDuration:0.25 animations:^{ c.alpha = 0; } completion:^(BOOL f) { [c removeFromSuperview]; }];
}
- (void)playNext {
    if (!self.nextItem || self.closing) return;
    [self.upNextTimer invalidate];
    [CNStore.shared setState:@YES key:@"watched" item:self.item];
    [CNStore.shared setState:@0 key:@"pos" item:self.item];
    self.pos = 0;   // حتى لا يُحفظ موضع قديم عند الإغلاق
    self.pendingNext = self.nextItem;
    [self close];
}

- (BOOL)extrasEnded {
    if (self.sleepAtEnd) { self.sleepAtEnd = NO; [self flash:L(@"مؤقت النوم: انتهى التشغيل")]; return NO; }
    if (self.nextItem && CNOn(@"autonext") && !self.upNextDismissed) {
        if (!self.upNextShown) [self showUpNext:5];
        return YES;
    }
    return NO;
}

- (void)extrasCleanup {
    [self.upNextTimer invalidate];
    [self.sleepTimer invalidate];
}

#pragma mark - القائمة الإضافية

- (void)moreMenu:(UIButton *)b {
    [self bump];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    if (self.chapters.count > 1) [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"الفصول (%lu)"), (unsigned long)self.chapters.count] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self chapterMenu:b]; }]];
    if (self.nextItem) [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"الحلقة التالية: %@"), self.nextItem.displayTitle] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self playNext]; }]];
    NSString *sleepT = L(@"مؤقت النوم");
    if (self.sleepAtEnd) sleepT = L(@"مؤقت النوم: عند النهاية");
    else if (self.sleepAt) sleepT = [NSString stringWithFormat:L(@"مؤقت النوم: باقي %@"), CNTime(MAX(0, self.sleepAt.timeIntervalSinceNow))];
    [a addAction:[UIAlertAction actionWithTitle:sleepT style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self sleepMenu:b]; }]];
    [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"تقوية الصوت (%@٪)"), CNNum(self.volume, 0)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self boostMenu:b]; }]];
    [a addAction:[UIAlertAction actionWithTitle:self.nightMode ? L(@"✓ الوضع الليلي (يوضّح الحوار ويخفف الأصوات العالية)") : L(@"الوضع الليلي (يوضّح الحوار ويخفف الأصوات العالية)") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self toggleNight]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"معلومات التشغيل") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self techInfo]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self sheet:a from:b];
}

- (void)chapterMenu:(UIView *)v {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"الفصول") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSInteger i = 0;
    for (NSDictionary *c in self.chapters) {
        i++;
        double t = [c[@"time"] doubleValue];
        double next = i < (NSInteger)self.chapters.count ? [self.chapters[i][@"time"] doubleValue] : self.dur + 1;
        BOOL cur = self.pos >= t && self.pos < next;
        NSString *name = [c[@"title"] length] ? c[@"title"] : [NSString stringWithFormat:L(@"الفصل %ld"), (long)i];
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@%@ · %@", cur ? @"✓ " : @"", name, CNTime(t)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self seekAbs:t]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self sheet:a from:v];
}

- (void)sleepMenu:(UIView *)v {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"مؤقت النوم") message:L(@"يوقف التشغيل تلقائياً") preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *m in @[@15, @30, @45, @60, @90]) {
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"بعد %@ دقيقة"), CNNum(m.intValue, 0)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self startSleep:m.intValue * 60]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:CNIsEpisode(self.item) ? L(@"عند نهاية هذه الحلقة") : L(@"عند نهاية الفيلم") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [self.sleepTimer invalidate]; self.sleepAt = nil; self.sleepAtEnd = YES;
        [self.upNextTimer invalidate]; self.upNextLeft = 0; [self updateUpNextCount];
        [self flash:L(@"سيتوقف عند النهاية")];
    }]];
    if (self.sleepAt || self.sleepAtEnd) [a addAction:[UIAlertAction actionWithTitle:L(@"إيقاف المؤقت") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) {
        [self.sleepTimer invalidate]; self.sleepAt = nil; self.sleepAtEnd = NO; [self flash:L(@"أُلغي مؤقت النوم")];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self sheet:a from:v];
}
- (void)startSleep:(NSTimeInterval)secs {
    [self.sleepTimer invalidate];
    self.sleepAtEnd = NO;
    self.sleepAt = [NSDate dateWithTimeIntervalSinceNow:secs];
    __weak CNPlayerVC *ws = self;
    self.sleepTimer = [NSTimer scheduledTimerWithTimeInterval:secs repeats:NO block:^(NSTimer *t) {
        ws.sleepAt = nil;
        if (ws.air.active) [ws.air setPaused:YES]; else [ws setProp:"pause" string:@"yes"];
        [ws flash:L(@"مؤقت النوم: توقف التشغيل")];
        [ws showControls:YES];
    }];
    [self flash:[NSString stringWithFormat:L(@"سيتوقف بعد %@ دقيقة"), CNNum(secs / 60, 0)]];
}

- (void)boostMenu:(UIView *)v {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"تقوية الصوت") message:L(@"ترفع الصوت فوق أقصى حد للجوال، مفيدة للأفلام ذات الصوت المنخفض") preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *x in @[@100, @125, @150, @175, @200]) {
        BOOL cur = fabs(self.volume - x.doubleValue) < 1;
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@%@٪", cur ? @"✓ " : @"", CNNum(x.intValue, 0)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            self.volume = x.doubleValue;
            [self setProp:"volume" string:x.stringValue];
            [self flash:[NSString stringWithFormat:L(@"الصوت %@٪"), CNNum(x.intValue, 0)]];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self sheet:a from:v];
}

- (void)toggleNight {
    // محرك العرض لا يحوي ضاغط صوت، فالوضع الليلي: يرفع ترددات الكلام ويخفف الصوت العميق (الانفجارات)،
    // ويدمج القنوات المحيطية بتوازن يُبرز القناة الوسطى (الحوار)
    int rc = [self commandRC:@[@"af", @"toggle", @"@night:lavfi=[equalizer=f=120:t=q:w=0.9:g=-7,equalizer=f=2600:t=q:w=1.3:g=6,volume=0.85]"]];
    if (rc < 0) { CNLog(@"night mode failed %d", rc); [self flash:L(@"الوضع الليلي غير متاح لهذا الملف")]; return; }
    self.nightMode = !self.nightMode;
    [self setProp:"audio-normalize-downmix" string:self.nightMode ? @"yes" : @"no"];
    [self flash:self.nightMode ? L(@"الوضع الليلي: يعمل") : L(@"الوضع الليلي: متوقف")];
}

- (void)techInfo {
    NSMutableArray *l = [NSMutableArray array];
    NSString *w = [self getProp:@"video-params/w"], *h = [self getProp:@"video-params/h"];
    NSString *vc = [self getProp:@"video-format"] ?: [self getProp:@"video-codec"];
    if (w.intValue) [l addObject:[NSString stringWithFormat:L(@"الصورة: %@×%@ %@"), w, h, vc ?: @""]];
    NSString *fps = [self getProp:@"container-fps"];
    if (fps.doubleValue > 0) [l addObject:[NSString stringWithFormat:L(@"الإطارات: %@ في الثانية"), CNNum(fps.doubleValue, fps.doubleValue == round(fps.doubleValue) ? 0 : 3)]];
    NSString *prim = [self getProp:@"video-params/primaries"], *gamma = [self getProp:@"video-params/gamma"];
    if (gamma.length) [l addObject:[NSString stringWithFormat:L(@"الألوان: %@ / %@"), prim ?: @"", gamma]];
    NSString *hw = [self getProp:@"hwdec-current"];
    [l addObject:[NSString stringWithFormat:L(@"فك الترميز: %@"), hw.length && ![hw isEqualToString:@"no"] ? L(@"بالمعالج الرسومي") : L(@"بالمعالج العادي")]];
    NSString *ac = [self getProp:@"audio-codec-name"], *chn = [self getProp:@"audio-params/channel-count"], *sr = [self getProp:@"audio-params/samplerate"];
    if (ac.length) [l addObject:[NSString stringWithFormat:L(@"الصوت: %@ · %@ قناة · %@ هرتز"), ac, chn ?: @"", sr ?: @""]];
    NSString *fmt = [self getProp:@"file-format"];
    if (fmt.length) [l addObject:[NSString stringWithFormat:L(@"الحاوية: %@"), fmt]];
    NSString *vb = [self getProp:@"video-bitrate"];
    if (vb.doubleValue > 0) [l addObject:[NSString stringWithFormat:L(@"معدل البيانات: %@ ميغابت/ث"), CNNum(vb.doubleValue / 1e6, 1)]];
    if (self.chapters.count) [l addObject:[NSString stringWithFormat:L(@"الفصول: %lu"), (unsigned long)self.chapters.count]];
    UIAlertController *a = CNAlert(L(@"معلومات التشغيل"), [l componentsJoinedByString:@"\n"]);
    [self presentViewController:a animated:YES completion:nil];
}

@end
