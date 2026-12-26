#import "VG.h"
#import <AVKit/AVKit.h>

#pragma mark - خلية تحميل جارٍ

@interface VGJobCell : UITableViewCell
@property (nonatomic, strong) DLJob *job;
@property (nonatomic, strong) UILabel *name, *info;
@property (nonatomic, strong) UIProgressView *bar;
@property (nonatomic, strong) UIButton *pauseBtn, *stopBtn;
@end

@implementation VGJobCell
- (instancetype)initWithStyle:(UITableViewCellStyle)s reuseIdentifier:(NSString *)r {
    if ((self = [super initWithStyle:s reuseIdentifier:r])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _name = [UILabel new]; _name.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold]; _name.numberOfLines = 2;
        _info = [UILabel new]; _info.font = [UIFont monospacedDigitSystemFontOfSize:12.5 weight:UIFontWeightRegular]; _info.textColor = UIColor.secondaryLabelColor; _info.numberOfLines = 2;
        _bar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault]; _bar.progressTintColor = VGAccent;
        _bar.layer.cornerRadius = 2; _bar.clipsToBounds = YES;
        _pauseBtn = [self roundButton]; _stopBtn = [self roundButton];
        [_stopBtn setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightBold]] forState:UIControlStateNormal];
        _stopBtn.tintColor = UIColor.systemRedColor;
        _stopBtn.accessibilityLabel = L(@"إيقاف التحميل");
        UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[_name, _info, _bar]];
        text.axis = UILayoutConstraintAxisVertical; text.spacing = 6;
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[text, _pauseBtn, _stopBtn]];
        row.spacing = 10; row.alignment = UIStackViewAlignmentCenter; row.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:row];
        [NSLayoutConstraint activateConstraints:@[
            [row.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:12], [row.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-12],
            [row.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16], [row.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12],
            [_bar.heightAnchor constraintEqualToConstant:5]]];
        [_pauseBtn addTarget:self action:@selector(togglePause) forControlEvents:UIControlEventTouchUpInside];
        [_stopBtn addTarget:self action:@selector(stop) forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}
- (UIButton *)roundButton {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.backgroundColor = UIColor.tertiarySystemFillColor; b.layer.cornerRadius = 20;
    [b.widthAnchor constraintEqualToConstant:40].active = YES; [b.heightAnchor constraintEqualToConstant:40].active = YES;
    return b;
}
- (void)refresh {
    DLJob *j = self.job;
    self.name.text = j.title;
    self.info.text = j.status;
    self.info.textColor = j.state == 2 ? UIColor.systemRedColor : UIColor.secondaryLabelColor;
    self.bar.progress = j.progress;
    self.bar.progressTintColor = j.state == 3 ? UIColor.systemOrangeColor : VGAccent;
    NSString *icon = j.state == 0 ? @"pause.fill" : j.state == 4 ? @"pause.fill" : @"play.fill";
    NSString *ax = j.state == 0 || j.state == 4 ? L(@"إيقاف مؤقت") : (j.state == 2 ? L(@"إعادة المحاولة") : L(@"إكمال التحميل"));
    if (j.state == 2) icon = @"arrow.clockwise";
    [self.pauseBtn setImage:[UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightBold]] forState:UIControlStateNormal];
    self.pauseBtn.tintColor = j.state == 0 || j.state == 4 ? UIColor.labelColor : VGAccent;
    self.pauseBtn.accessibilityLabel = ax;
    [self.stopBtn setImage:[UIImage systemImageNamed:j.state == 2 ? @"trash" : @"xmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightBold]] forState:UIControlStateNormal];
    self.stopBtn.accessibilityLabel = j.state == 2 ? L(@"إزالة من القائمة") : L(@"إيقاف التحميل");
}
- (void)togglePause {
    [[UIImpactFeedbackGenerator new] impactOccurred];
    DLJob *j = self.job;
    if (j.state == 0 || j.state == 4) [Downloader.shared pause:j]; else [Downloader.shared resume:j];
    [self refresh];
}
- (void)stop {
    DLJob *j = self.job;
    if (j.state == 2) { [Downloader.shared remove:j]; return; }
    UIViewController *vc = (UIViewController *)self.nextResponder; while (vc && ![vc isKindOfClass:UIViewController.class]) vc = (UIViewController *)vc.nextResponder;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"إيقاف التحميل؟") message:L(@"سيُحذف ما تم تحميله من هذا الفيديو. للإيقاف المؤقت استخدم زر الإيقاف المؤقت.") preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:L(@"تراجع") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إيقاف وحذف") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { [Downloader.shared stop:j]; }]];
    [vc presentViewController:a animated:YES completion:nil];
}
@end

#pragma mark - خلية ملف محفوظ

@interface VGFileCell : UITableViewCell
@property (nonatomic, strong) UIImageView *thumb;
@property (nonatomic, strong) UILabel *name, *info, *dur;
@property (nonatomic, copy) NSString *path;
@end

@implementation VGFileCell
- (instancetype)initWithStyle:(UITableViewCellStyle)s reuseIdentifier:(NSString *)r {
    if ((self = [super initWithStyle:s reuseIdentifier:r])) {
        _thumb = [UIImageView new]; _thumb.contentMode = UIViewContentModeScaleAspectFill; _thumb.clipsToBounds = YES; _thumb.layer.cornerRadius = 8;
        _thumb.backgroundColor = UIColor.tertiarySystemFillColor;
        [_thumb.widthAnchor constraintEqualToConstant:112].active = YES; [_thumb.heightAnchor constraintEqualToConstant:63].active = YES;
        _dur = [UILabel new]; _dur.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightBold]; _dur.textColor = UIColor.whiteColor;
        _dur.backgroundColor = [UIColor colorWithWhite:0 alpha:0.7]; _dur.layer.cornerRadius = 4; _dur.clipsToBounds = YES; _dur.textAlignment = NSTextAlignmentCenter;
        _dur.translatesAutoresizingMaskIntoConstraints = NO;
        [_thumb addSubview:_dur];
        [NSLayoutConstraint activateConstraints:@[[_dur.trailingAnchor constraintEqualToAnchor:_thumb.trailingAnchor constant:-4], [_dur.bottomAnchor constraintEqualToAnchor:_thumb.bottomAnchor constant:-4], [_dur.heightAnchor constraintEqualToConstant:17]]];
        _name = [UILabel new]; _name.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]; _name.numberOfLines = 2;
        _info = [UILabel new]; _info.font = [UIFont systemFontOfSize:12]; _info.textColor = UIColor.secondaryLabelColor; _info.numberOfLines = 2;
        UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[_name, _info]]; text.axis = UILayoutConstraintAxisVertical; text.spacing = 4;
        UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[_thumb, text]]; row.spacing = 12; row.alignment = UIStackViewAlignmentCenter;
        row.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:row];
        [NSLayoutConstraint activateConstraints:@[[row.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:10], [row.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-10],
            [row.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16], [row.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-16]]];
    }
    return self;
}
@end

#pragma mark - الصور المصغّرة والمدة

static NSCache *thumbCache(void) { static NSCache *c; static dispatch_once_t o; dispatch_once(&o, ^{ c = [NSCache new]; }); return c; }
static void loadThumb(NSString *path, void (^done)(UIImage *img, double dur)) {
    NSString *key = path.lastPathComponent;
    NSArray *hit = [thumbCache() objectForKey:key];
    if (hit) { done(hit[0] == NSNull.null ? nil : hit[0], [hit[1] doubleValue]); return; }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"thumbs"];
        [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *tp = [dir stringByAppendingPathComponent:[key stringByAppendingString:@".jpg"]];
        AVURLAsset *a = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
        double dur = CMTimeGetSeconds(a.duration); if (!isfinite(dur)) dur = 0;
        UIImage *img = [UIImage imageWithContentsOfFile:tp];
        if (!img) {
            AVAssetImageGenerator *g = [AVAssetImageGenerator assetImageGeneratorWithAsset:a];
            g.appliesPreferredTrackTransform = YES; g.maximumSize = CGSizeMake(336, 336);
            CGImageRef cg = [g copyCGImageAtTime:CMTimeMakeWithSeconds(MIN(3, dur / 3), 600) actualTime:nil error:nil];
            if (cg) { img = [UIImage imageWithCGImage:cg]; CGImageRelease(cg); [UIImageJPEGRepresentation(img, 0.8) writeToFile:tp atomically:YES]; }
        }
        [thumbCache() setObject:@[img ?: (id)NSNull.null, @(dur)] forKey:key];
        dispatch_async(dispatch_get_main_queue(), ^{ done(img, dur); });
    });
}
static NSString *durText(double s) {
    if (s <= 0) return nil;
    int t = (int)round(s), h = t / 3600, m = (t % 3600) / 60, sec = t % 60;
    return h ? [NSString stringWithFormat:@" %d:%02d:%02d ", h, m, sec] : [NSString stringWithFormat:@" %d:%02d ", m, sec];
}

#pragma mark - شاشة التحميلات

@interface LibraryVC () <UISearchResultsUpdating>
@property (nonatomic, strong) NSArray<NSString *> *files, *allFiles;
@property (nonatomic, strong) NSArray<DLJob *> *active;
@property (nonatomic, strong) UILabel *emptyView;
@property (nonatomic, copy) NSString *filter;
@end

@implementation LibraryVC

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = L(@"التحميلات");
    [self.tableView registerClass:VGJobCell.class forCellReuseIdentifier:@"job"];
    [self.tableView registerClass:VGFileCell.class forCellReuseIdentifier:@"file"];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 86;
    UISearchController *sc = [[UISearchController alloc] initWithSearchResultsController:nil];
    sc.searchResultsUpdater = self; sc.obscuresBackgroundDuringPresentation = NO;
    sc.searchBar.placeholder = L(@"ابحث في ملفاتك");
    self.navigationItem.searchController = sc;
    self.navigationItem.hidesSearchBarWhenScrolling = YES;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"ellipsis.circle"] style:UIBarButtonItemStylePlain target:self action:@selector(more:)];
    self.emptyView = [UILabel new];
    self.emptyView.text = L(@"لا توجد تحميلات بعد.\nافتح صفحة فيها فيديو واضغط زر «تحميل الفيديو».");
    self.emptyView.numberOfLines = 0; self.emptyView.textAlignment = NSTextAlignmentCenter; self.emptyView.textColor = UIColor.secondaryLabelColor;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(jobsChanged:) name:VGJobsChanged object:nil];
    [self reload];
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; self.navigationController.toolbarHidden = YES; [self reload]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; self.navigationController.toolbarHidden = NO; }

// تحديث تقدّم تحميل واحد بدون إعادة بناء القائمة (حتى تبقى الأزرار قابلة للضغط)
- (void)jobsChanged:(NSNotification *)n {
    DLJob *j = n.object;
    if ([j isKindOfClass:DLJob.class]) {
        NSUInteger i = [self.active indexOfObject:j];
        if (i != NSNotFound) {
            VGJobCell *c = (VGJobCell *)[self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:i inSection:0]];
            if ([c isKindOfClass:VGJobCell.class]) [c refresh];
            return;
        }
    }
    [self reload];
}

- (void)reload {
    NSArray *all = [NSFileManager.defaultManager contentsOfDirectoryAtPath:VGDocs() error:nil] ?: @[];
    NSMutableArray *fs = [NSMutableArray array];
    for (NSString *n in all) {
        NSString *e = n.pathExtension.lowercaseString;
        if ([@[@"mp4", @"m4v", @"mov", @"webm", @"mkv", @"ts", @"m4a", @"mp3"] containsObject:e]) [fs addObject:[VGDocs() stringByAppendingPathComponent:n]];
    }
    [fs sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSDate *da = [[NSFileManager.defaultManager attributesOfItemAtPath:a error:nil] fileCreationDate];
        NSDate *db = [[NSFileManager.defaultManager attributesOfItemAtPath:b error:nil] fileCreationDate];
        return [db compare:da];
    }];
    self.allFiles = fs;
    if (self.filter.length) fs = [[fs filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *p, id b) { return [p.lastPathComponent rangeOfString:self.filter options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound; }]] mutableCopy];
    self.files = fs;
    NSMutableArray *act = [NSMutableArray array];
    @synchronized (Downloader.shared.jobs) { for (DLJob *j in Downloader.shared.jobs) if (j.state != 1) [act addObject:j]; }
    self.active = act;
    self.tableView.backgroundView = (!act.count && !self.allFiles.count) ? self.emptyView : nil;
    [self.tableView reloadData];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)sc { self.filter = sc.searchBar.text; [self reload]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 2; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    if (s == 0) return self.active.count ? [NSString stringWithFormat:L(@"التحميلات الجارية (%@)"), VGArNum(self.active.count, 0)] : nil;
    if (!self.files.count) return nil;
    double total = 0; for (NSString *f in self.allFiles) total += [[NSFileManager.defaultManager attributesOfItemAtPath:f error:nil] fileSize];
    return [NSString stringWithFormat:L(@"ملفاتي (%@) · %@"), VGArNum(self.allFiles.count, 0), VGSize(total)];
}
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == 0 && self.active.count) return L(@"التحميل يستمر حتى لو خرجت من التطبيق، وإذا انقطع يكمل من حيث توقف.");
    return nil;
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s == 0 ? self.active.count : self.files.count; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == 0) {
        VGJobCell *c = [t dequeueReusableCellWithIdentifier:@"job" forIndexPath:ip];
        c.job = self.active[ip.row];
        [c refresh];
        return c;
    }
    VGFileCell *c = [t dequeueReusableCellWithIdentifier:@"file" forIndexPath:ip];
    NSString *f = self.files[ip.row];
    c.path = f;
    NSDictionary *at = [NSFileManager.defaultManager attributesOfItemAtPath:f error:nil];
    NSDictionary *m = [Downloader.shared metaFor:f.lastPathComponent];
    c.name.text = f.lastPathComponent.stringByDeletingPathExtension;
    NSMutableArray *bits = [NSMutableArray arrayWithObject:VGSize(at.fileSize)];
    if ([m[@"quality"] length]) [bits addObject:m[@"quality"]];
    [bits addObject:f.pathExtension.uppercaseString];
    NSDateFormatter *df = [NSDateFormatter new]; df.locale = [NSLocale localeWithLocaleIdentifier:VGIsArabic() ? @"ar" : @"en"]; df.dateStyle = NSDateFormatterMediumStyle;
    [bits addObject:[df stringFromDate:at.fileCreationDate ?: NSDate.date]];
    c.info.text = [bits componentsJoinedByString:@" · "];
    c.thumb.image = nil; c.dur.hidden = YES;
    loadThumb(f, ^(UIImage *img, double dur) {
        if (![c.path isEqualToString:f]) return;
        c.thumb.image = img;
        NSString *d = durText(dur); c.dur.text = d; c.dur.hidden = !d;
    });
    c.accessoryType = UITableViewCellAccessoryNone;
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 1) [self play:self.files[ip.row]];
}

// السحب على الملف: حذف ومشاركة وخيارات
- (UISwipeActionsConfiguration *)tableView:(UITableView *)t trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == 0) {
        DLJob *j = self.active[ip.row];
        UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:L(@"حذف") handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) { [Downloader.shared remove:j]; done(YES); }];
        return [UISwipeActionsConfiguration configurationWithActions:@[del]];
    }
    NSString *f = self.files[ip.row];
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:L(@"حذف") handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) { [self confirmDelete:f done:done]; }];
    del.image = [UIImage systemImageNamed:@"trash"];
    UIContextualAction *more = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:L(@"خيارات") handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) { [self options:f from:[t cellForRowAtIndexPath:ip]]; done(YES); }];
    more.image = [UIImage systemImageNamed:@"ellipsis.circle"]; more.backgroundColor = UIColor.systemGrayColor;
    return [UISwipeActionsConfiguration configurationWithActions:@[del, more]];
}

- (void)confirmDelete:(NSString *)f done:(void (^)(BOOL))done {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"حذف الملف؟") message:f.lastPathComponent preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:L(@"تراجع") style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) { if (done) done(NO); }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حذف") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        [NSFileManager.defaultManager removeItemAtPath:f error:nil]; if (done) done(YES); [self reload]; }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)play:(NSString *)f {
    AVPlayerViewController *p = [AVPlayerViewController new];
    p.player = [AVPlayer playerWithURL:[NSURL fileURLWithPath:f]];
    [self presentViewController:p animated:YES completion:^{ [p.player play]; }];
}

- (void)options:(NSString *)f from:(UIView *)src {
    NSDictionary *m = [Downloader.shared metaFor:f.lastPathComponent];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:f.lastPathComponent.stringByDeletingPathExtension message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:L(@"▶︎ تشغيل") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self play:f]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حفظ في الصور") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [Downloader.shared saveToPhotos:f completion:^(BOOL ok, NSString *msg) {
            UIAlertController *x = [UIAlertController alertControllerWithTitle:nil message:ok ? L(@"تم الحفظ في الصور ✓") : msg preferredStyle:UIAlertControllerStyleAlert];
            [x addAction:[UIAlertAction actionWithTitle:L(@"حسناً") style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:x animated:YES completion:nil];
        }];
    }]];
    if (VGIsMac()) [a addAction:[UIAlertAction actionWithTitle:L(@"إظهار في الفايندر") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { VGRevealInFinder(f); }]];
    if (![f.pathExtension.lowercaseString isEqualToString:@"m4a"]) [a addAction:[UIAlertAction actionWithTitle:L(@"حفظ الصوت فقط (ملف صوتي)") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [Downloader.shared extractAudio:f completion:^(NSString *out, NSString *err) {
            [self reload];
            UIAlertController *x = [UIAlertController alertControllerWithTitle:nil message:out ? [NSString stringWithFormat:L(@"تم حفظ الصوت ✓\n%@"), out.lastPathComponent] : err preferredStyle:UIAlertControllerStyleAlert];
            [x addAction:[UIAlertAction actionWithTitle:L(@"حسناً") style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:x animated:YES completion:nil];
        }];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"مشاركة أو فتح في تطبيق آخر") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        UIActivityViewController *av = [[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:f]] applicationActivities:nil];
        av.popoverPresentationController.sourceView = src; av.popoverPresentationController.sourceRect = src.bounds;
        [self presentViewController:av animated:YES completion:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إعادة التسمية") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        UIAlertController *r = [UIAlertController alertControllerWithTitle:L(@"الاسم الجديد") message:nil preferredStyle:UIAlertControllerStyleAlert];
        [r addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = f.lastPathComponent.stringByDeletingPathExtension; tf.clearButtonMode = UITextFieldViewModeAlways; }];
        [r addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
        [r addAction:[UIAlertAction actionWithTitle:L(@"حفظ") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [Downloader.shared renameFile:f to:r.textFields.firstObject.text]; }]];
        [self presentViewController:r animated:YES completion:nil];
    }]];
    if ([m[@"page"] length]) [a addAction:[UIAlertAction actionWithTitle:L(@"فتح الصفحة المصدر") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"VGOpenURL" object:m[@"page"]];
        [self.navigationController popViewControllerAnimated:YES];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حذف") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { [self confirmDelete:f done:nil]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = src; a.popoverPresentationController.sourceRect = src.bounds;
    [self presentViewController:a animated:YES completion:nil];
}

// ضغطة مطولة على الملف: خيارات (بدون قائمة النظام التي تقلب العربي)
- (void)tableView:(UITableView *)t willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section != 1) return;
    for (UIGestureRecognizer *g in cell.gestureRecognizers) if ([g isKindOfClass:UILongPressGestureRecognizer.class]) return;
    [cell addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hold:)]];
}
- (void)hold:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    VGFileCell *c = (VGFileCell *)g.view;
    if ([c isKindOfClass:VGFileCell.class] && c.path) { [[UIImpactFeedbackGenerator new] impactOccurred]; [self options:c.path from:c]; }
}

- (void)more:(UIBarButtonItem *)b {
    NSNumber *np = [NSUserDefaults.standardUserDefaults objectForKey:@"vg_noPhotos"];
    BOOL photos = np ? !np.boolValue : !VGIsMac();
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:photos ? L(@"✓ الحفظ في الصور تلقائياً بعد التحميل") : L(@"الحفظ في الصور تلقائياً بعد التحميل") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [NSUserDefaults.standardUserDefaults setBool:photos forKey:@"vg_noPhotos"]; }]];
    BOOL anyPaused = NO, anyRunning = NO;
    for (DLJob *j in self.active) { if (j.state == 3 || j.state == 2) anyPaused = YES; if (j.state == 0 || j.state == 4) anyRunning = YES; }
    if (anyRunning) [a addAction:[UIAlertAction actionWithTitle:L(@"إيقاف مؤقت للكل") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { for (DLJob *j in self.active) [Downloader.shared pause:j]; }]];
    if (anyPaused) [a addAction:[UIAlertAction actionWithTitle:L(@"إكمال الكل") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { for (DLJob *j in self.active) if (j.state == 3 || j.state == 2) [Downloader.shared resume:j]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.barButtonItem = b;
    [self presentViewController:a animated:YES completion:nil];
}

@end
