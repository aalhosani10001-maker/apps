// عناصر الواجهة المشتركة: الخطوط، أنواع الأفلام بالعربي، شارات الجودة، الخانات (ملصق، عريضة، الواجهة الكبيرة)، الإجراءات
#import "CN.h"
#import <CoreText/CoreText.h>
#import <SafariServices/SafariServices.h>

#pragma mark - الخط

void CNRegisterFonts(void) {
    NSString *dir = [NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"fonts"];
    for (NSString *f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil]) {
        if (![f.pathExtension.lowercaseString isEqualToString:@"ttf"]) continue;
        CTFontManagerRegisterFontsForURL((__bridge CFURLRef)[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:f]], kCTFontManagerScopeProcess, NULL);
    }
}

UIFont *CNFont(CGFloat size, UIFontWeight w) {
    UIFont *f = [UIFont fontWithName:w >= UIFontWeightSemibold ? @"Almarai-Bold" : @"Almarai-Regular" size:size];
    return f ?: [UIFont systemFontOfSize:size weight:w];
}

#pragma mark - أنواع الأفلام

NSString *CNGenre(NSString *g) {
    if (!CNIsArabic() || !g.length) return g;
    static NSDictionary *d; static dispatch_once_t o;
    dispatch_once(&o, ^{ d = @{
        @"action": @"أكشن", @"adventure": @"مغامرة", @"animation": @"رسوم متحركة", @"biography": @"سيرة ذاتية",
        @"comedy": @"كوميديا", @"crime": @"جريمة", @"documentary": @"وثائقي", @"drama": @"دراما",
        @"family": @"عائلي", @"fantasy": @"فانتازيا", @"film-noir": @"نوار", @"history": @"تاريخي",
        @"horror": @"رعب", @"music": @"موسيقى", @"musical": @"موسيقي", @"mystery": @"غموض",
        @"romance": @"رومانسي", @"sci-fi": @"خيال علمي", @"science fiction": @"خيال علمي", @"sport": @"رياضة",
        @"thriller": @"إثارة", @"war": @"حرب", @"western": @"غربي", @"reality-tv": @"واقعي",
        @"talk-show": @"حواري", @"game-show": @"مسابقات", @"news": @"أخبار", @"short": @"قصير", @"kids": @"أطفال",
        @"anime": @"أنمي", @"tv movie": @"فيلم تلفزيوني"}; });
    return d[g.lowercaseString] ?: g;
}

NSString *CNRuntime(double minutes) {
    int m = (int)round(minutes);
    if (m <= 0) return @"";
    if (m < 60) return [NSString stringWithFormat:L(@"%d د"), m];
    return m % 60 ? [NSString stringWithFormat:L(@"%d س %d د"), m / 60, m % 60] : [NSString stringWithFormat:L(@"%d س"), m / 60];
}

#pragma mark - الجودة من اسم الملف

NSInteger CNResolution(CNItem *it) {
    NSString *n = it.name.lowercaseString;
    if ([n rangeOfString:@"2160p|\\b4k\\b|\\buhd\\b" options:NSRegularExpressionSearch].location != NSNotFound) return 2160;
    if ([n containsString:@"1080"]) return 1080;
    if ([n containsString:@"720p"]) return 720;
    if ([n rangeOfString:@"480p|576p|dvdrip|\\bsd\\b" options:NSRegularExpressionSearch].location != NSNotFound) return 480;
    return 0;
}

NSArray<NSString *> *CNBadges(CNItem *it) {
    NSString *n = it.name.lowercaseString;
    NSMutableArray *a = [NSMutableArray array];
    NSInteger r = CNResolution(it);
    if (r == 2160) [a addObject:@"4K"]; else if (r == 1080) [a addObject:@"1080p"]; else if (r == 720) [a addObject:@"720p"]; else if (r) [a addObject:@"SD"];
    BOOL dv = [n rangeOfString:@"\\bdv\\b|dovi|dolby.?vision" options:NSRegularExpressionSearch].location != NSNotFound;
    if (dv) [a addObject:@"DV"];
    if ([n rangeOfString:@"hdr10\\+|hdr10plus" options:NSRegularExpressionSearch].location != NSNotFound) [a addObject:@"HDR10+"];
    else if ([n containsString:@"hdr"]) [a addObject:@"HDR"];
    if ([n containsString:@"atmos"]) [a addObject:@"ATMOS"];
    else if ([n rangeOfString:@"7\\.1|ddp?5\\.1|5\\.1" options:NSRegularExpressionSearch].location != NSNotFound) [a addObject:[n containsString:@"7.1"] ? @"7.1" : @"5.1"];
    if ([n containsString:@"remux"]) [a addObject:@"REMUX"];
    return a;
}

#pragma mark - الصور من رقم آي إم دي بي

NSString *CNBackdropURL(NSDictionary *m) {
    if ([m[@"backdrop"] length]) return m[@"backdrop"];
    if ([m[@"imdb"] length]) return [NSString stringWithFormat:@"https://images.metahub.space/background/medium/%@/img", m[@"imdb"]];
    return nil;
}
NSString *CNLogoURL(NSDictionary *m) {
    if ([m[@"logo"] length]) return m[@"logo"];
    if ([m[@"imdb"] length]) return [NSString stringWithFormat:@"https://images.metahub.space/logo/medium/%@/img", m[@"imdb"]];
    return nil;
}

#pragma mark - حالة المشاهدة

BOOL CNWatched(CNItem *it) { return [[CNStore.shared stateFor:it][@"watched"] boolValue]; }
BOOL CNInProgress(CNItem *it) {
    double p = it.resume, d = it.duration;
    return p > 30 && (d <= 0 || p < d * 0.95);
}
void CNSetWatched(CNItem *it, BOOL w) {
    [CNStore.shared setState:@(w) key:@"watched" item:it];
    [CNStore.shared setState:@0 key:@"pos" item:it];
    if (w) [CNStore.shared setState:NSDate.date key:@"last" item:it];
    [NSNotificationCenter.defaultCenter postNotificationName:CNLibraryChanged object:it];
}
BOOL CNIsEpisode(CNItem *i) { NSDictionary *m = i.meta; return m[@"season"] != nil || [m[@"type"] isEqualToString:@"tv"]; }
NSString *CNShowKey(CNItem *i) { return i.meta[@"imdb"] ?: i.meta[@"title"] ?: [CNMeta parseName:i.name][@"title"] ?: i.name; }

NSArray<CNItem *> *CNEpisodesSorted(NSArray<CNItem *> *eps) {
    return [eps sortedArrayUsingComparator:^NSComparisonResult(CNItem *a, CNItem *b) {
        int sa = [a.meta[@"season"] intValue], sb = [b.meta[@"season"] intValue];
        if (sa != sb) return sa < sb ? NSOrderedAscending : NSOrderedDescending;
        int ea = [a.meta[@"episode"] intValue], eb = [b.meta[@"episode"] intValue];
        return ea == eb ? [a.name compare:b.name] : (ea < eb ? NSOrderedAscending : NSOrderedDescending);
    }];
}

CNItem *CNNextEpisode(CNItem *it) {
    if (!CNIsEpisode(it)) return nil;
    NSString *k = CNShowKey(it);
    NSMutableArray *eps = [NSMutableArray array];
    for (CNItem *i in CNStore.shared.items) if (CNIsEpisode(i) && [CNShowKey(i) isEqualToString:k] && [[CNStore.shared folderOf:i] ?: @"" isEqualToString:[CNStore.shared folderOf:it] ?: @""]) [eps addObject:i];
    NSArray *s = CNEpisodesSorted(eps);
    NSUInteger idx = NSNotFound;
    for (NSUInteger x = 0; x < s.count; x++) if ([((CNItem *)s[x]).key isEqualToString:it.key]) idx = x;
    return idx != NSNotFound && idx + 1 < s.count ? s[idx + 1] : nil;
}

// الحلقة التي يكمل منها المشاهد في مسلسل: الجارية، أو التي بعد آخر حلقة شوهدت
CNItem *CNUpNext(NSArray<CNItem *> *eps, BOOL *started) {
    NSArray *s = CNEpisodesSorted(eps);
    CNItem *prog = nil; NSDate *pl = nil; NSInteger lastW = -1;
    for (NSUInteger x = 0; x < s.count; x++) {
        CNItem *i = s[x];
        if (CNInProgress(i)) { NSDate *l = [CNStore.shared stateFor:i][@"last"] ?: NSDate.distantPast; if (!pl || [l compare:pl] == NSOrderedDescending) { pl = l; prog = i; } }
        if (CNWatched(i)) lastW = x;
    }
    if (started) *started = prog || lastW >= 0;
    if (prog) return prog;
    for (NSInteger x = lastW + 1; x < (NSInteger)s.count; x++) if (!CNWatched(s[x])) return s[x];
    return lastW >= 0 ? nil : s.firstObject;   // شاهد كل الحلقات المتوفرة
}

NSDate *CNLastActivity(NSArray<CNItem *> *items) {
    NSDate *best = NSDate.distantPast;
    for (CNItem *i in items) { NSDate *l = [CNStore.shared stateFor:i][@"last"]; if (l && [l compare:best] == NSOrderedDescending) best = l; }
    return best;
}

#pragma mark - تشغيل وإعلانات وإجراءات

void CNPlay(UIViewController *from, CNItem *it, BOOL fromStart) {
    if (!it || !from) return;
    CNPlayerVC *p = [[CNPlayerVC alloc] initWithItem:it fromStart:fromStart];
    p.modalPresentationStyle = UIModalPresentationFullScreen;
    UIViewController *top = from;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    [top presentViewController:p animated:YES completion:nil];
}

void CNShowTrailer(UIViewController *from, NSString *yt) {
    if (!yt.length) return;
    NSURL *u = [NSURL URLWithString:[@"https://m.youtube.com/watch?v=" stringByAppendingString:yt]];
    SFSafariViewController *s = [[SFSafariViewController alloc] initWithURL:u];
    s.preferredControlTintColor = CNAccent;
    s.preferredBarTintColor = CNBg;
    s.modalPresentationStyle = UIModalPresentationPageSheet;
    [from presentViewController:s animated:YES completion:nil];
}

static void CNSheetPresent(UIViewController *from, UIAlertController *a, UIView *src) {
    a.popoverPresentationController.sourceView = src ?: from.view;
    a.popoverPresentationController.sourceRect = src ? src.bounds : CGRectMake(CGRectGetMidX(from.view.bounds), CGRectGetMidY(from.view.bounds), 1, 1);
    [from presentViewController:a animated:YES completion:nil];
}

// قائمة الضغط المطوّل على أي فيلم أو حلقة (ورقة إجراءات تظهر العربي صحيحاً)
void CNItemActions(UIViewController *from, CNItem *it, UIView *src, void (^moveToFolder)(void)) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:it.displayTitle message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    BOOL prog = CNInProgress(it);
    [a addAction:[UIAlertAction actionWithTitle:prog ? [NSString stringWithFormat:L(@"متابعة من %@"), CNTime(it.resume)] : L(@"تشغيل") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { CNPlay(from, it, NO); }]];
    if (prog) [a addAction:[UIAlertAction actionWithTitle:L(@"تشغيل من البداية") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { CNPlay(from, it, YES); }]];
    BOOL w = CNWatched(it);
    [a addAction:[UIAlertAction actionWithTitle:w || prog ? L(@"تحديد كغير مُشاهَد") : L(@"تحديد كمُشاهَد") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { CNSetWatched(it, !(w || prog)); }]];
    if (moveToFolder) [a addAction:[UIAlertAction actionWithTitle:L(@"نقل إلى مجلد خاص") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { moveToFolder(); }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حذف من المكتبة") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) {
        UIAlertController *c = [UIAlertController alertControllerWithTitle:L(@"حذف من المكتبة؟") message:it.path || it.vault ? L(@"سيُحذف ملف الفيلم من الجهاز.") : nil preferredStyle:UIAlertControllerStyleAlert];
        [c addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
        [c addAction:[UIAlertAction actionWithTitle:L(@"حذف") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { [CNStore.shared removeItem:it deleteFile:it.path != nil || it.vault != nil]; }]];
        [from presentViewController:c animated:YES completion:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    CNSheetPresent(from, a, src);
}

#pragma mark - عناصر صغيرة

UILabel *CNBadgeLabel(NSString *t) {
    UILabel *l = [UILabel new];
    l.text = [NSString stringWithFormat:@" %@ ", t];
    l.font = [UIFont systemFontOfSize:11 weight:UIFontWeightHeavy];
    l.textColor = [UIColor colorWithWhite:1 alpha:0.9];
    l.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.55].CGColor;
    l.layer.borderWidth = 1; l.layer.cornerRadius = 4;
    l.textAlignment = NSTextAlignmentCenter;
    [l.heightAnchor constraintEqualToConstant:20].active = YES;
    return l;
}

UIView *CNBadgeRow(NSArray<NSString *> *badges, NSString *rating) {
    UIStackView *s = [UIStackView new];
    s.axis = UILayoutConstraintAxisHorizontal; s.spacing = 6; s.alignment = UIStackViewAlignmentCenter;
    if (rating.length) {
        UILabel *r = [UILabel new];
        r.attributedText = ({
            NSMutableAttributedString *a = [[NSMutableAttributedString alloc] initWithString:@" IMDb " attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:11 weight:UIFontWeightHeavy], NSForegroundColorAttributeName: UIColor.blackColor, NSBackgroundColorAttributeName: [UIColor colorWithRed:0.96 green:0.77 blue:0.09 alpha:1]}];
            [a appendAttributedString:[[NSAttributedString alloc] initWithString:[@" " stringByAppendingString:rating] attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightBold], NSForegroundColorAttributeName: UIColor.whiteColor}]];
            a;
        });
        r.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
        [s addArrangedSubview:r];
    }
    for (NSString *b in badges) [s addArrangedSubview:CNBadgeLabel(b)];
    return s;
}

void CNKenBurns(UIView *v) {
    [v.layer removeAnimationForKey:@"kb"];
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    a.fromValue = @1.0; a.toValue = @1.12; a.duration = 16; a.autoreverses = YES; a.repeatCount = HUGE_VALF;
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    a.removedOnCompletion = NO;
    [v.layer addAnimation:a forKey:@"kb"];
}

@implementation CNGradientView
+ (Class)layerClass { return CAGradientLayer.class; }
- (void)setColors:(NSArray<UIColor *> *)c locations:(NSArray<NSNumber *> *)l {
    CAGradientLayer *g = (CAGradientLayer *)self.layer;
    NSMutableArray *cg = [NSMutableArray array];
    for (UIColor *x in c) [cg addObject:(id)x.CGColor];
    g.colors = cg; g.locations = l;
    self.userInteractionEnabled = NO;
}
@end

#pragma mark - خانة الملصق

@implementation CNPosterCell
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.img = [UIImageView new];
        self.img.contentMode = UIViewContentModeScaleAspectFill;
        self.img.clipsToBounds = YES;
        self.img.layer.cornerRadius = 10;
        self.img.layer.cornerCurve = kCACornerCurveContinuous;
        self.img.backgroundColor = CNCard;
        self.fallback = [UILabel new];
        self.fallback.numberOfLines = 4; self.fallback.textAlignment = NSTextAlignmentCenter;
        self.fallback.font = CNFont(15, UIFontWeightBold);
        self.fallback.textColor = [UIColor colorWithWhite:1 alpha:0.75];
        self.title = [UILabel new];
        self.title.font = CNFont(13, UIFontWeightBold);
        self.title.textColor = UIColor.whiteColor; self.title.numberOfLines = 1;
        self.sub = [UILabel new];
        self.sub.font = CNFont(11, UIFontWeightRegular); self.sub.textColor = [UIColor colorWithWhite:1 alpha:0.55];
        self.bar = [UIProgressView new];
        self.bar.progressTintColor = CNAccent; self.bar.trackTintColor = [UIColor colorWithWhite:0 alpha:0.55];
        self.check = [UIImageView new];
        self.check.image = [UIImage systemImageNamed:@"checkmark.circle.fill"];
        self.check.tintColor = UIColor.whiteColor;
        self.check.layer.shadowOpacity = 0.6; self.check.layer.shadowRadius = 3; self.check.layer.shadowOffset = CGSizeZero;
        self.badge = [UILabel new];
        self.badge.font = [UIFont systemFontOfSize:9 weight:UIFontWeightHeavy];
        self.badge.textColor = UIColor.whiteColor;
        self.badge.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
        self.badge.layer.cornerRadius = 4; self.badge.clipsToBounds = YES;
        self.badge.textAlignment = NSTextAlignmentCenter;
        for (UIView *v in @[self.img, self.fallback, self.title, self.sub, self.bar, self.check, self.badge]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.contentView addSubview:v]; }
        [NSLayoutConstraint activateConstraints:@[
            [self.img.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
            [self.img.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [self.img.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
            [self.img.heightAnchor constraintEqualToAnchor:self.img.widthAnchor multiplier:1.5],
            [self.fallback.leadingAnchor constraintEqualToAnchor:self.img.leadingAnchor constant:8],
            [self.fallback.trailingAnchor constraintEqualToAnchor:self.img.trailingAnchor constant:-8],
            [self.fallback.centerYAnchor constraintEqualToAnchor:self.img.centerYAnchor],
            [self.bar.leadingAnchor constraintEqualToAnchor:self.img.leadingAnchor constant:8],
            [self.bar.trailingAnchor constraintEqualToAnchor:self.img.trailingAnchor constant:-8],
            [self.bar.bottomAnchor constraintEqualToAnchor:self.img.bottomAnchor constant:-8],
            [self.check.topAnchor constraintEqualToAnchor:self.img.topAnchor constant:6],
            [self.check.trailingAnchor constraintEqualToAnchor:self.img.trailingAnchor constant:-6],
            [self.check.widthAnchor constraintEqualToConstant:20], [self.check.heightAnchor constraintEqualToConstant:20],
            [self.badge.topAnchor constraintEqualToAnchor:self.img.topAnchor constant:6],
            [self.badge.leadingAnchor constraintEqualToAnchor:self.img.leadingAnchor constant:6],
            [self.badge.heightAnchor constraintEqualToConstant:16],
            [self.title.topAnchor constraintEqualToAnchor:self.img.bottomAnchor constant:7],
            [self.title.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:2],
            [self.title.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-2],
            [self.sub.topAnchor constraintEqualToAnchor:self.title.bottomAnchor constant:3],
            [self.sub.leadingAnchor constraintEqualToAnchor:self.title.leadingAnchor],
            [self.sub.trailingAnchor constraintEqualToAnchor:self.title.trailingAnchor],
        ]];
    }
    return self;
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:0.18 animations:^{ self.contentView.transform = h ? CGAffineTransformMakeScale(0.95, 0.95) : CGAffineTransformIdentity; }];
}
- (void)reset {
    self.check.hidden = YES; self.badge.hidden = YES; self.bar.hidden = YES;
    self.img.image = nil; self.img.contentMode = UIViewContentModeScaleAspectFill;
}
- (void)setItem:(CNItem *)it {
    [self reset];
    NSDictionary *m = it.meta;
    self.title.text = it.displayTitle;
    self.sub.text = it.subtitleLine.length ? it.subtitleLine : CNSize(it.size);
    double d = it.duration, p = it.resume;
    self.bar.hidden = !CNInProgress(it);
    self.bar.progress = d > 0 ? p / d : 0;
    self.check.hidden = !CNWatched(it) || !self.bar.hidden;
    NSArray *b = CNBadges(it);
    if ([b containsObject:@"4K"]) { self.badge.text = @" 4K "; self.badge.hidden = NO; }
    self.fallback.text = it.displayTitle;
    self.fallback.hidden = NO;
    NSString *poster = m[@"poster"];
    self.posterPath = poster;
    if (poster) {
        [CNMeta.shared image:poster size:@"w342" completion:^(UIImage *img) {
            if (![self.posterPath isEqualToString:poster]) return;
            self.img.image = img; self.fallback.hidden = img != nil;
        }];
    }
}
// فيديو خاص: اسم الملف وصورة من داخل الفيديو، بدون أي معلومات من الإنترنت
- (void)setPrivateItem:(CNItem *)it {
    [self reset];
    self.title.text = it.name.stringByDeletingPathExtension;
    self.sub.text = CNSize(it.size);
    double d = it.duration, p = it.resume;
    self.bar.hidden = !(d > 0 && p > 5);
    self.bar.progress = d > 0 ? p / d : 0;
    self.fallback.text = @"🎬"; self.fallback.hidden = NO;
    NSString *k = it.key; self.posterPath = k;
    CNThumb(it, ^(UIImage *img) {
        if (![self.posterPath isEqualToString:k] || !img) return;
        self.img.image = img; self.fallback.hidden = YES;
    });
}
- (void)setTitle:(NSString *)t sub:(NSString *)sub symbol:(NSString *)symbol {
    [self reset];
    self.title.text = t; self.sub.text = sub;
    self.fallback.hidden = YES; self.posterPath = nil;
    self.img.contentMode = UIViewContentModeCenter;
    self.img.tintColor = CNAccent;
    self.img.image = [UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:44 weight:UIImageSymbolWeightRegular]];
}
@end

#pragma mark - الخانة العريضة (تابع المشاهدة، الحلقة التالية)

@implementation CNWideCell
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.img = [UIImageView new];
        self.img.contentMode = UIViewContentModeScaleAspectFill; self.img.clipsToBounds = YES;
        self.img.layer.cornerRadius = 12; self.img.layer.cornerCurve = kCACornerCurveContinuous;
        self.img.backgroundColor = CNCard;
        CNGradientView *g = [CNGradientView new];
        [g setColors:@[[UIColor colorWithWhite:0 alpha:0], [UIColor colorWithWhite:0 alpha:0.85]] locations:@[@0.35, @1]];
        g.layer.cornerRadius = 12; g.clipsToBounds = YES;
        self.title = [UILabel new]; self.title.font = CNFont(15, UIFontWeightBold); self.title.textColor = UIColor.whiteColor;
        self.sub = [UILabel new]; self.sub.font = CNFont(12, UIFontWeightRegular); self.sub.textColor = [UIColor colorWithWhite:1 alpha:0.75];
        self.bar = [UIProgressView new];
        self.bar.progressTintColor = CNAccent; self.bar.trackTintColor = [UIColor colorWithWhite:1 alpha:0.25];
        UIImageView *play = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.circle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:34 weight:UIImageSymbolWeightRegular]]];
        play.tintColor = [UIColor colorWithWhite:1 alpha:0.92];
        play.layer.shadowOpacity = 0.5; play.layer.shadowRadius = 6; play.layer.shadowOffset = CGSizeZero;
        for (UIView *v in @[self.img, g, play, self.title, self.sub, self.bar]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.contentView addSubview:v]; }
        [NSLayoutConstraint activateConstraints:@[
            [self.img.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
            [self.img.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],
            [self.img.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [self.img.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
            [g.topAnchor constraintEqualToAnchor:self.img.topAnchor], [g.bottomAnchor constraintEqualToAnchor:self.img.bottomAnchor],
            [g.leadingAnchor constraintEqualToAnchor:self.img.leadingAnchor], [g.trailingAnchor constraintEqualToAnchor:self.img.trailingAnchor],
            [play.centerXAnchor constraintEqualToAnchor:self.img.centerXAnchor],
            [play.centerYAnchor constraintEqualToAnchor:self.img.centerYAnchor constant:-12],
            [self.bar.leadingAnchor constraintEqualToAnchor:self.img.leadingAnchor constant:12],
            [self.bar.trailingAnchor constraintEqualToAnchor:self.img.trailingAnchor constant:-12],
            [self.bar.bottomAnchor constraintEqualToAnchor:self.img.bottomAnchor constant:-10],
            [self.sub.leadingAnchor constraintEqualToAnchor:self.bar.leadingAnchor],
            [self.sub.trailingAnchor constraintEqualToAnchor:self.bar.trailingAnchor],
            [self.sub.bottomAnchor constraintEqualToAnchor:self.bar.topAnchor constant:-7],
            [self.title.leadingAnchor constraintEqualToAnchor:self.bar.leadingAnchor],
            [self.title.trailingAnchor constraintEqualToAnchor:self.bar.trailingAnchor],
            [self.title.bottomAnchor constraintEqualToAnchor:self.sub.topAnchor constant:-3],
        ]];
    }
    return self;
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    [UIView animateWithDuration:0.18 animations:^{ self.contentView.transform = h ? CGAffineTransformMakeScale(0.96, 0.96) : CGAffineTransformIdentity; }];
}
- (void)setItem:(CNItem *)it {
    NSDictionary *m = it.meta;
    BOOL ep = CNIsEpisode(it);
    self.title.text = ep ? (m[@"title"] ?: it.displayTitle) : it.displayTitle;
    double d = it.duration, p = it.resume;
    BOOL prog = CNInProgress(it);
    NSMutableArray *bits = [NSMutableArray array];
    if (ep && m[@"season"]) [bits addObject:[NSString stringWithFormat:L(@"م%@ ح%@"), CNNum([m[@"season"] intValue], 0), CNNum([m[@"episode"] intValue], 0)]];
    if (ep && [m[@"epTitle"] length]) [bits addObject:m[@"epTitle"]];
    if (prog && d > 0) [bits addObject:[NSString stringWithFormat:L(@"باقي %@"), CNRuntime((d - p) / 60.0).length ? CNRuntime((d - p) / 60.0) : L(@"أقل من دقيقة")]];
    else if (!prog && ep) [bits addObject:L(@"الحلقة التالية")];
    self.sub.text = [bits componentsJoinedByString:@" · "];
    self.bar.hidden = !prog; self.bar.progress = d > 0 ? p / d : 0;
    self.img.image = nil;
    NSString *src = m[@"still"] ?: CNBackdropURL(m);
    self.path = src;
    if (src) [CNMeta.shared image:src size:@"w780" completion:^(UIImage *img) { if ([self.path isEqualToString:src]) self.img.image = img; }];
    else CNThumb(it, ^(UIImage *img) { if (!self.path) self.img.image = img; });
}
@end

#pragma mark - الواجهة الكبيرة (أعلى المكتبة)

@implementation CNHeroCell
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.clipsToBounds = YES;
        self.img = [UIImageView new];
        self.img.contentMode = UIViewContentModeScaleAspectFill; self.img.clipsToBounds = YES;
        self.img.backgroundColor = CNCard;
        CNGradientView *top = [CNGradientView new];
        [top setColors:@[[UIColor colorWithWhite:0 alpha:0.55], [UIColor colorWithWhite:0 alpha:0]] locations:@[@0, @1]];
        CNGradientView *bot = [CNGradientView new];
        [bot setColors:@[[CNBg colorWithAlphaComponent:0], [CNBg colorWithAlphaComponent:0.75], CNBg] locations:@[@0.3, @0.72, @1]];
        self.logo = [UIImageView new];
        self.logo.contentMode = UIViewContentModeScaleAspectFit;
        self.logo.layer.shadowOpacity = 0.45; self.logo.layer.shadowRadius = 8; self.logo.layer.shadowOffset = CGSizeZero;
        self.title = [UILabel new];
        self.title.font = CNFont(32, UIFontWeightBold); self.title.textColor = UIColor.whiteColor;
        self.title.numberOfLines = 2; self.title.textAlignment = NSTextAlignmentCenter;
        self.title.adjustsFontSizeToFitWidth = YES; self.title.minimumScaleFactor = 0.6;
        self.info = [UILabel new];
        self.info.font = CNFont(13, UIFontWeightRegular); self.info.textColor = [UIColor colorWithWhite:1 alpha:0.8];
        self.info.textAlignment = NSTextAlignmentCenter; self.info.numberOfLines = 1;
        UIButtonConfiguration *pc = [UIButtonConfiguration filledButtonConfiguration];
        pc.baseBackgroundColor = UIColor.whiteColor; pc.baseForegroundColor = UIColor.blackColor;
        pc.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        pc.image = [UIImage systemImageNamed:@"play.fill"]; pc.imagePadding = 8;
        pc.contentInsets = NSDirectionalEdgeInsetsMake(11, 22, 11, 22);
        self.playBtn = [UIButton buttonWithConfiguration:pc primaryAction:nil];
        [self.playBtn addTarget:self action:@selector(tapPlay) forControlEvents:UIControlEventTouchUpInside];
        UIButtonConfiguration *ic = [UIButtonConfiguration grayButtonConfiguration];
        ic.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        ic.baseBackgroundColor = [UIColor colorWithWhite:1 alpha:0.18]; ic.baseForegroundColor = UIColor.whiteColor;
        ic.image = [UIImage systemImageNamed:@"info.circle"]; ic.imagePadding = 8;
        ic.attributedTitle = [[NSAttributedString alloc] initWithString:L(@"التفاصيل") attributes:@{NSFontAttributeName: CNFont(15, UIFontWeightBold)}];
        ic.contentInsets = NSDirectionalEdgeInsetsMake(11, 18, 11, 18);
        UIButton *infoBtn = [UIButton buttonWithConfiguration:ic primaryAction:nil];
        [infoBtn addTarget:self action:@selector(tapInfo) forControlEvents:UIControlEventTouchUpInside];
        UIStackView *btns = [[UIStackView alloc] initWithArrangedSubviews:@[self.playBtn, infoBtn]];
        btns.spacing = 12;
        self.bar = [UIProgressView new];
        self.bar.progressTintColor = CNAccent; self.bar.trackTintColor = [UIColor colorWithWhite:1 alpha:0.25];
        for (UIView *v in @[self.img, top, bot, self.logo, self.title, self.info, btns, self.bar]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.contentView addSubview:v]; }
        [NSLayoutConstraint activateConstraints:@[
            [self.img.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
            [self.img.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],
            [self.img.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [self.img.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
            [top.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
            [top.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [top.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
            [top.heightAnchor constraintEqualToConstant:140],
            [bot.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor],
            [bot.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [bot.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
            [bot.heightAnchor constraintEqualToAnchor:self.contentView.heightAnchor multiplier:0.7],
            [self.bar.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-30],
            [self.bar.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
            [self.bar.widthAnchor constraintEqualToConstant:150],
            [btns.bottomAnchor constraintEqualToAnchor:self.bar.topAnchor constant:-12],
            [btns.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
            [self.info.bottomAnchor constraintEqualToAnchor:btns.topAnchor constant:-14],
            [self.info.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:24],
            [self.info.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-24],
            [self.logo.bottomAnchor constraintEqualToAnchor:self.info.topAnchor constant:-12],
            [self.logo.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
            [self.logo.widthAnchor constraintLessThanOrEqualToAnchor:self.contentView.widthAnchor multiplier:0.66],
            [self.logo.widthAnchor constraintLessThanOrEqualToConstant:380],
            [self.logo.heightAnchor constraintEqualToConstant:86],
            [self.title.bottomAnchor constraintEqualToAnchor:self.info.topAnchor constant:-10],
            [self.title.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:24],
            [self.title.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-24],
        ]];
        NSLayoutConstraint *lw = [self.logo.widthAnchor constraintEqualToConstant:380];
        lw.priority = UILayoutPriorityDefaultLow; lw.active = YES;
    }
    return self;
}
- (void)tapPlay { if (self.onPlay) self.onPlay(); }
- (void)tapInfo { if (self.onInfo) self.onInfo(); }
- (void)setItem:(CNItem *)it title:(NSString *)showTitle {
    NSDictionary *m = it.meta;
    BOOL ep = CNIsEpisode(it);
    self.title.text = showTitle ?: (ep ? m[@"title"] : it.displayTitle);
    self.title.hidden = NO; self.logo.image = nil;
    NSMutableArray *bits = [NSMutableArray array];
    if (m[@"year"]) [bits addObject:[NSString stringWithFormat:@"%d", [m[@"year"] intValue]]];
    if (!ep && [m[@"runtime"] intValue] > 0) [bits addObject:CNRuntime([m[@"runtime"] intValue])];
    if ([m[@"vote"] doubleValue] > 0) [bits addObject:[NSString stringWithFormat:@"★ %@", CNNum([m[@"vote"] doubleValue], 1)]];
    NSMutableArray *gs = [NSMutableArray array];
    for (NSString *g in m[@"genres"]) { if (gs.count == 2) break; [gs addObject:CNGenre(g)]; }
    if (gs.count) [bits addObject:[gs componentsJoinedByString:@"، "]];
    if (ep && m[@"season"]) [bits addObject:[NSString stringWithFormat:L(@"م%@ ح%@"), CNNum([m[@"season"] intValue], 0), CNNum([m[@"episode"] intValue], 0)]];
    self.info.text = [bits componentsJoinedByString:@"  ·  "];
    BOOL prog = CNInProgress(it);
    UIButtonConfiguration *pc = self.playBtn.configuration;
    pc.attributedTitle = [[NSAttributedString alloc] initWithString:prog ? L(@"متابعة") : (ep ? [NSString stringWithFormat:L(@"تشغيل م%@ ح%@"), CNNum([m[@"season"] intValue], 0), CNNum([m[@"episode"] intValue], 0)] : L(@"تشغيل")) attributes:@{NSFontAttributeName: CNFont(15, UIFontWeightBold)}];
    self.playBtn.configuration = pc;
    self.bar.hidden = !prog;
    self.bar.progress = it.duration > 0 ? it.resume / it.duration : 0;
    NSString *bd = CNBackdropURL(m), *lg = CNLogoURL(m);
    self.path = bd;
    self.img.image = nil;
    if (bd) [CNMeta.shared image:bd size:@"w1280" completion:^(UIImage *img) { if ([self.path isEqualToString:bd]) { self.img.image = img; CNKenBurns(self.img); } }];
    if (lg) [CNMeta.shared image:lg size:@"logo" completion:^(UIImage *img) {
        if (![self.path isEqualToString:bd] || !img) return;
        self.logo.image = img; self.title.hidden = YES;
    }];
}
- (void)prepareForReuse { [super prepareForReuse]; [self.img.layer removeAnimationForKey:@"kb"]; }
@end

#pragma mark - عنوان القسم

@implementation CNHeaderView
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.title = [UILabel new]; self.title.font = CNFont(19, UIFontWeightBold); self.title.textColor = UIColor.whiteColor;
        self.detail = [UILabel new]; self.detail.font = CNFont(12, UIFontWeightRegular); self.detail.textColor = [UIColor colorWithWhite:1 alpha:0.5];
        self.sortBtn = [self pill:@"arrow.up.arrow.down"];
        self.filterBtn = [self pill:@"line.3.horizontal.decrease"];
        [self.sortBtn addTarget:self action:@selector(tapSort) forControlEvents:UIControlEventTouchUpInside];
        [self.filterBtn addTarget:self action:@selector(tapFilter) forControlEvents:UIControlEventTouchUpInside];
        UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[self.title, self.detail]];
        texts.axis = UILayoutConstraintAxisVertical; texts.spacing = 2;
        UIStackView *btns = [[UIStackView alloc] initWithArrangedSubviews:@[self.sortBtn, self.filterBtn]];
        btns.spacing = 8;
        self.buttons = btns;
        for (UIView *v in @[texts, btns]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self addSubview:v]; }
        [NSLayoutConstraint activateConstraints:@[
            [texts.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [texts.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6],
            [texts.trailingAnchor constraintLessThanOrEqualToAnchor:btns.leadingAnchor constant:-8],
            [btns.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [btns.centerYAnchor constraintEqualToAnchor:texts.centerYAnchor],
        ]];
    }
    return self;
}
- (UIButton *)pill:(NSString *)icon {
    UIButtonConfiguration *c = [UIButtonConfiguration grayButtonConfiguration];
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.baseBackgroundColor = CNCard; c.baseForegroundColor = UIColor.whiteColor;
    c.image = [UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]];
    c.imagePadding = 5;
    c.contentInsets = NSDirectionalEdgeInsetsMake(7, 12, 7, 12);
    return [UIButton buttonWithConfiguration:c primaryAction:nil];
}
- (void)setPill:(UIButton *)b text:(NSString *)t active:(BOOL)on {
    UIButtonConfiguration *c = b.configuration;
    c.attributedTitle = [[NSAttributedString alloc] initWithString:t attributes:@{NSFontAttributeName: CNFont(12, UIFontWeightBold)}];
    c.baseBackgroundColor = on ? CNAccent : CNCard;
    b.configuration = c;
}
- (void)tapSort { if (self.onSort) self.onSort(self.sortBtn); }
- (void)tapFilter { if (self.onFilter) self.onFilter(self.filterBtn); }
@end
