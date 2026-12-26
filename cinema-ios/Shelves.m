// شاشات الرفوف: المجلد الخاص (مع القفل)، وحلقات المسلسل، والقفل بالوجه أو رمز الجهاز، والصور المصغرة للفيديوهات الخاصة
#import "CN.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#pragma mark - القفل

void CNUnlock(NSString *reason, void (^done)(BOOL ok, NSString *err)) {
    LAContext *ctx = [LAContext new];
    NSError *e = nil;
    // بصمة الوجه، وإن فشلت أو لم تتوفر: رمز الجهاز
    if (![ctx canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&e]) {
        CNLog(@"unlock unavailable: %@", e.localizedDescription);
        done(NO, L(@"فعّل رمز الدخول أو بصمة الوجه في إعدادات الآيفون أولاً."));
        return;
    }
    [ctx evaluatePolicy:LAPolicyDeviceOwnerAuthentication localizedReason:reason reply:^(BOOL ok, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) CNLog(@"unlock failed: %@", err.localizedDescription);
            BOOL cancelled = err.code == LAErrorUserCancel || err.code == LAErrorSystemCancel || err.code == LAErrorAppCancel;
            done(ok, ok || cancelled ? nil : L(@"تعذّر التحقق من هويتك."));
        });
    }];
}

#pragma mark - الصور المصغرة

void CNThumb(CNItem *item, void (^done)(UIImage *img)) {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"thumbs"];
    NSString *path = [dir stringByAppendingPathComponent:[CNMD5(item.key) stringByAppendingString:@".jpg"]];
    static NSCache *cache; static dispatch_once_t o;
    dispatch_once(&o, ^{ cache = [NSCache new]; });
    UIImage *hit = [cache objectForKey:path];
    if (hit) { done(hit); return; }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        UIImage *img = [UIImage imageWithContentsOfFile:path];
        if (!img && !item.remoteURL) {
            [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
            NSURL *u = [item openURL];
            if (u) {
                AVURLAsset *asset = [AVURLAsset URLAssetWithURL:u options:nil];
                AVAssetImageGenerator *g = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
                g.appliesPreferredTrackTransform = YES;
                g.maximumSize = CGSizeMake(480, 480);
                double d = CMTimeGetSeconds(asset.duration);
                double t = isfinite(d) && d > 0 ? MIN(d * 0.1, 20) : 1;
                CGImageRef cg = [g copyCGImageAtTime:CMTimeMakeWithSeconds(t, 600) actualTime:NULL error:nil];
                if (cg) {
                    img = [UIImage imageWithCGImage:cg];
                    CGImageRelease(cg);
                    [UIImageJPEGRepresentation(img, 0.8) writeToFile:path atomically:YES];
                }
                [item closeURL];
            }
        }
        if (img) [cache setObject:img forKey:path];
        dispatch_async(dispatch_get_main_queue(), ^{ done(img); });
    });
}

#pragma mark - المجلد الخاص

@interface CNFolderVC () <UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDelegateFlowLayout, UIDocumentPickerDelegate>
@property (nonatomic, copy) NSString *fid;
@property (nonatomic, strong) UICollectionView *cv;
@property (nonatomic, strong) NSArray<CNItem *> *items;
@property (nonatomic, strong) UILabel *empty;
@property (nonatomic, strong) UIView *cover;
@property (nonatomic) BOOL copyImport;
@property (nonatomic, strong) UIDocumentPickerViewController *picker;
@end

@implementation CNFolderVC

- (instancetype)initWithFolder:(NSString *)fid { if ((self = [super init])) self.fid = fid; return self; }

- (BOOL)locked { return [[CNStore.shared folderWithID:self.fid][@"locked"] boolValue]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = CNBg;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    UICollectionViewFlowLayout *fl = [UICollectionViewFlowLayout new];
    fl.minimumInteritemSpacing = 12; fl.minimumLineSpacing = 18;
    self.cv = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:fl];
    self.cv.backgroundColor = CNBg;
    self.cv.dataSource = self; self.cv.delegate = self;
    self.cv.alwaysBounceVertical = YES;
    [self.cv registerClass:CNPosterCell.class forCellWithReuseIdentifier:@"c"];
    self.cv.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.cv];
    self.empty = [UILabel new];
    self.empty.numberOfLines = 0; self.empty.textAlignment = NSTextAlignmentCenter;
    self.empty.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    self.empty.text = L(@"المجلد فارغ.\n\nاضغط ＋ لإضافة فيديوهات من تطبيق الملفات،\nأو اضغط مطولاً على أي فيلم في المكتبة واختر «نقل إلى مجلد خاص».");
    self.empty.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.empty];
    [NSLayoutConstraint activateConstraints:@[
        [self.cv.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.cv.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.cv.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:16],
        [self.cv.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-16],
        [self.empty.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [self.empty.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:30],
        [self.empty.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-30],
    ]];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"plus"] style:UIBarButtonItemStylePlain target:self action:@selector(addMenu:)];
    [self.cv addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPress:)]];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:CNLibraryChanged object:nil];
    // المجلد المقفل: يُغلق عند الخروج من التطبيق، ويُغطّى في قائمة التطبيقات المفتوحة
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(resign) name:UIApplicationWillResignActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(active) name:UIApplicationDidBecomeActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(background) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [self refresh];
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)refresh {
    NSDictionary *f = [CNStore.shared folderWithID:self.fid];
    if (!f) { [self.navigationController popViewControllerAnimated:YES]; return; }
    self.title = f[@"name"];
    self.items = [CNStore.shared itemsInFolder:self.fid];
    self.empty.hidden = self.items.count > 0;
    [self.cv reloadData];
}

- (void)resign {
    if (!self.locked || self.cover || !self.view.window) return;
    self.cover = [[UIView alloc] initWithFrame:self.view.window.bounds];
    self.cover.backgroundColor = CNBg;
    UIImageView *lock = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"lock.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:48]]];
    lock.tintColor = CNAccent; lock.center = self.cover.center;
    lock.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [self.cover addSubview:lock];
    [self.view.window addSubview:self.cover];
}
- (void)active { [self.cover removeFromSuperview]; self.cover = nil; }
- (void)background {
    if (!self.locked) return;
    // لا نغلق شيئاً فوق المجلد (مثل فيلم يُبث للتلفزيون)، نرجع فقط من المجلد نفسه
    UINavigationController *nav = self.navigationController;
    NSUInteger i = [nav.viewControllers indexOfObject:self];
    if (i != NSNotFound && i > 0) [nav popToViewController:nav.viewControllers[i - 1] animated:NO];
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id)c {
    [super viewWillTransitionToSize:size withTransitionCoordinator:c];
    [c animateAlongsideTransition:^(id _) { [self.cv.collectionViewLayout invalidateLayout]; } completion:nil];
}
- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l sizeForItemAtIndexPath:(NSIndexPath *)ip {
    // الفيديوهات الخاصة غالباً أفقية: خانات أعرض من ملصقات الأفلام
    CGFloat w = cv.bounds.size.width;
    NSInteger cols = MAX(2, (NSInteger)floor((w + 12) / 170));
    CGFloat iw = floor((w - (cols - 1) * 12) / cols);
    return CGSizeMake(iw, iw * 1.5 + 48);
}
- (UIEdgeInsets)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l insetForSectionAtIndex:(NSInteger)s { return UIEdgeInsetsMake(12, 0, 30, 0); }
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return self.items.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    CNPosterCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"c" forIndexPath:ip];
    [c setPrivateItem:self.items[ip.item]];
    return c;
}

- (void)play:(CNItem *)it fromStart:(BOOL)fs {
    CNPlayerVC *pv = [[CNPlayerVC alloc] initWithItem:it fromStart:fs];
    pv.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:pv animated:YES completion:nil];
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip { [self play:self.items[ip.item] fromStart:NO]; }

// الضغط المطوّل: ورقة إجراءات (قوائم السياق تقلب العربي على آيفون بلغة إنجليزية)
- (void)longPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *ip = [self.cv indexPathForItemAtPoint:[g locationInView:self.cv]];
    if (!ip) return;
    CNItem *it = self.items[ip.item];
    UIView *src = [self.cv cellForItemAtIndexPath:ip];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:it.name.stringByDeletingPathExtension message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:L(@"تشغيل من البداية") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self play:it fromStart:YES]; }]];
    for (NSDictionary *f in CNStore.shared.folders) {
        if ([f[@"id"] isEqualToString:self.fid]) continue;
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"نقل إلى «%@»"), f[@"name"]] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ [CNStore.shared moveItem:it toFolder:f[@"id"]]; });
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إرجاع إلى المكتبة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ [CNStore.shared moveItem:it toFolder:nil]; });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حذف نهائياً") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) {
        [CNStore.shared removeItem:it deleteFile:it.path != nil || it.vault != nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = src ?: self.view;
    a.popoverPresentationController.sourceRect = src ? src.bounds : self.view.bounds;
    [self presentViewController:a animated:YES completion:nil];
}

- (void)addMenu:(UIBarButtonItem *)b {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"إضافة") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إضافة من الملفات (نسخ إلى المجلد)") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self pick:YES]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إضافة من الملفات (تشغيل من مكانه)") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self pick:NO]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.barButtonItem = b;
    [self presentViewController:a animated:YES completion:nil];
}

- (void)pick:(BOOL)copy {
    self.copyImport = copy;
    NSArray *types = @[UTTypeMovie, UTTypeVideo, UTTypeAudiovisualContent, UTTypeData];
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:copy];
    p.allowsMultipleSelection = YES;
    p.delegate = self;
    self.picker = p;
    CNLog(@"folder picker open copy=%d", copy);
    [self presentViewController:p animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    CNLog(@"folder picker picked %lu", (unsigned long)urls.count);
    self.picker = nil;
    [CNStore.shared importURLs:urls copy:self.copyImport folder:self.fid];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)c { self.picker = nil; }
@end

#pragma mark - حلقات المسلسل

@interface CNShowVC ()
@property (nonatomic, strong) NSArray<NSNumber *> *seasons;
@property (nonatomic, strong) NSDictionary<NSNumber *, NSArray<CNItem *> *> *bySeason;
@property (nonatomic, strong) NSArray<CNItem *> *all;
@end

@implementation CNShowVC

- (instancetype)initWithTitle:(NSString *)title items:(NSArray<CNItem *> *)items {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) { self.title = title; self.all = items; }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.backgroundColor = CNBg;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:CNLibraryChanged object:nil];
    [self reload];
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self reload]; }

- (void)reload {
    // نعيد قراءة الحلقات من المكتبة (قد تُنقل أو تُحذف)
    NSMutableSet *keys = [NSMutableSet set];
    for (CNItem *i in self.all) [keys addObject:i.key];
    NSMutableArray *live = [NSMutableArray array];
    for (CNItem *i in CNStore.shared.items) if ([keys containsObject:i.key] && ![CNStore.shared folderOf:i]) [live addObject:i];
    NSMutableDictionary *by = [NSMutableDictionary dictionary];
    for (CNItem *i in live) {
        NSNumber *s = i.meta[@"season"] ?: @0;
        if (!by[s]) by[s] = [NSMutableArray array];
        [by[s] addObject:i];
    }
    for (NSNumber *s in by) [by[s] sortUsingComparator:^NSComparisonResult(CNItem *a, CNItem *b) { NSNumber *x = a.meta[@"episode"] ?: @0, *y = b.meta[@"episode"] ?: @0; return [x compare:y]; }];
    self.bySeason = by;
    self.seasons = [by.allKeys sortedArrayUsingSelector:@selector(compare:)];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return self.seasons.count; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    NSInteger n = self.seasons[s].integerValue;
    return n > 0 ? [NSString stringWithFormat:L(@"الموسم %ld"), (long)n] : L(@"حلقات");
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return self.bySeason[self.seasons[s]].count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    CNItem *it = self.bySeason[self.seasons[ip.section]][ip.row];
    NSDictionary *m = it.meta;
    NSString *epTitle = m[@"epTitle"] ?: m[@"episodeTitle"];
    NSString *ep = m[@"episode"] ? [NSString stringWithFormat:L(@"الحلقة %@"), m[@"episode"]] : it.name;
    c.textLabel.text = epTitle.length ? [NSString stringWithFormat:@"%@ · %@", ep, epTitle] : ep;
    c.textLabel.textColor = UIColor.whiteColor;
    double d = it.duration, p = it.resume;
    BOOL watched = [[CNStore.shared stateFor:it][@"watched"] boolValue];
    c.detailTextLabel.text = watched ? L(@"تمت المشاهدة") : (d > 0 && p > 5 ? [NSString stringWithFormat:L(@"متابعة من %@"), CNTime(p)] : CNSize(it.size));
    c.detailTextLabel.textColor = watched ? [UIColor colorWithWhite:1 alpha:0.4] : (p > 5 ? CNAccent : [UIColor colorWithWhite:1 alpha:0.55]);
    c.imageView.image = [UIImage systemImageNamed:watched ? @"checkmark.circle.fill" : @"play.circle"];
    c.imageView.tintColor = watched ? [UIColor colorWithWhite:1 alpha:0.4] : CNAccent;
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    c.backgroundColor = CNCard;
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    CNItem *it = self.bySeason[self.seasons[ip.section]][ip.row];
    [self.navigationController pushViewController:[[CNDetailVC alloc] initWithItem:it] animated:YES];
}
@end
