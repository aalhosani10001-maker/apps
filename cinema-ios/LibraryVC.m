#import "CN.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface CNPosterCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *img;
@property (nonatomic, strong) UILabel *title, *sub, *fallback;
@property (nonatomic, strong) UIProgressView *bar;
@property (nonatomic, copy) NSString *posterPath;
@end

@implementation CNPosterCell
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.img = [UIImageView new];
        self.img.contentMode = UIViewContentModeScaleAspectFill;
        self.img.clipsToBounds = YES;
        self.img.layer.cornerRadius = 10;
        self.img.backgroundColor = CNCard;
        self.fallback = [UILabel new];
        self.fallback.numberOfLines = 4; self.fallback.textAlignment = NSTextAlignmentCenter;
        self.fallback.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        self.fallback.textColor = [UIColor colorWithWhite:1 alpha:0.75];
        self.title = [UILabel new];
        self.title.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        self.title.textColor = UIColor.whiteColor; self.title.numberOfLines = 2;
        self.sub = [UILabel new];
        self.sub.font = [UIFont systemFontOfSize:12]; self.sub.textColor = [UIColor colorWithWhite:1 alpha:0.55];
        self.bar = [UIProgressView new];
        self.bar.progressTintColor = CNAccent; self.bar.trackTintColor = [UIColor colorWithWhite:0 alpha:0.5];
        for (UIView *v in @[self.img, self.fallback, self.title, self.sub, self.bar]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.contentView addSubview:v]; }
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
            [self.title.topAnchor constraintEqualToAnchor:self.img.bottomAnchor constant:6],
            [self.title.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [self.title.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
            [self.sub.topAnchor constraintEqualToAnchor:self.title.bottomAnchor constant:2],
            [self.sub.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
            [self.sub.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
        ]];
    }
    return self;
}
- (void)setItem:(CNItem *)it {
    NSDictionary *m = it.meta;
    self.title.text = it.displayTitle;
    self.sub.text = it.subtitleLine.length ? it.subtitleLine : CNSize(it.size);
    double d = it.duration, p = it.resume;
    self.bar.hidden = !(d > 0 && p > 5);
    self.bar.progress = d > 0 ? p / d : 0;
    self.img.image = nil;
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
@end

@interface CNLibraryVC () <UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDelegateFlowLayout, UIDocumentPickerDelegate, UISearchResultsUpdating>
@property (nonatomic, strong) UICollectionView *cv;
@property (nonatomic, strong) NSArray<CNItem *> *shown;
@property (nonatomic, strong) UILabel *empty;
@property (nonatomic, strong) UISearchController *search;
@property (nonatomic) BOOL copyImport;
@property (nonatomic, strong) UIDocumentPickerViewController *picker;
@end

@implementation CNLibraryVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = L(@"أفلامي");
    self.view.backgroundColor = CNBg;
    UICollectionViewFlowLayout *fl = [UICollectionViewFlowLayout new];
    fl.minimumInteritemSpacing = 12; fl.minimumLineSpacing = 18;
    self.cv = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:fl];
    self.cv.backgroundColor = CNBg;
    self.cv.dataSource = self; self.cv.delegate = self;
    self.cv.alwaysBounceVertical = YES;
    [self.cv registerClass:CNPosterCell.class forCellWithReuseIdentifier:@"c"];
    self.cv.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.cv];
    [NSLayoutConstraint activateConstraints:@[
        [self.cv.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.cv.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.cv.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:16],
        [self.cv.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-16],
    ]];
    UIRefreshControl *rc = [UIRefreshControl new];
    [rc addTarget:self action:@selector(pull:) forControlEvents:UIControlEventValueChanged];
    self.cv.refreshControl = rc;

    self.empty = [UILabel new];
    self.empty.numberOfLines = 0; self.empty.textAlignment = NSTextAlignmentCenter;
    self.empty.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    self.empty.font = [UIFont systemFontOfSize:16];
    self.empty.text = L(@"لا توجد أفلام بعد.\n\nاضغط ＋ لإضافة أفلام من تطبيق الملفات،\nأو انسخ أفلامك إلى مجلد «سينما» في تطبيق الملفات،\nأو شارك أي فيلم من تطبيق آخر واختر «سينما».");
    self.empty.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.empty];
    [NSLayoutConstraint activateConstraints:@[
        [self.empty.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [self.empty.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:30],
        [self.empty.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-30],
    ]];

    self.search = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.search.searchResultsUpdater = self;
    self.search.obscuresBackgroundDuringPresentation = NO;
    self.search.searchBar.placeholder = L(@"ابحث في أفلامك");
    self.navigationItem.searchController = self.search;

    UIAction *pickCopy = [UIAction actionWithTitle:L(@"إضافة من الملفات (نسخ إلى التطبيق)") image:[UIImage systemImageNamed:@"square.and.arrow.down"] identifier:nil handler:^(UIAction *_) { [self pick:YES]; }];
    UIAction *pickLink = [UIAction actionWithTitle:L(@"إضافة من الملفات (تشغيل من مكانه)") image:[UIImage systemImageNamed:@"link"] identifier:nil handler:^(UIAction *_) { [self pick:NO]; }];
    UIAction *url = [UIAction actionWithTitle:L(@"تشغيل رابط بث") image:[UIImage systemImageNamed:@"globe"] identifier:nil handler:^(UIAction *_) { [self addURL]; }];
    UIBarButtonItem *add = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"plus"] menu:[UIMenu menuWithChildren:@[pickCopy, pickLink, url]]];
    UIBarButtonItem *gear = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"gearshape"] style:UIBarButtonItemStylePlain target:self action:@selector(settings)];
    self.navigationItem.rightBarButtonItems = @[add, gear];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:CNLibraryChanged object:nil];
    [self refresh];
}

- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self refresh]; }

- (void)refresh {
    NSString *q = self.search.searchBar.text.lowercaseString;
    NSMutableArray *a = [NSMutableArray array];
    for (CNItem *i in CNStore.shared.items) {
        if (q.length && ![i.displayTitle.lowercaseString containsString:q] && ![i.name.lowercaseString containsString:q] && ![[i.meta[@"original"] lowercaseString] containsString:q]) continue;
        [a addObject:i];
    }
    self.shown = a;
    self.empty.hidden = CNStore.shared.items.count > 0;
    [self.cv reloadData];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)s { [self refresh]; }

- (void)pull:(UIRefreshControl *)rc {
    [CNStore.shared reload];
    for (CNItem *i in CNStore.shared.items) if (!i.meta) [CNMeta.shared identify:i force:YES completion:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [rc endRefreshing]; });
}

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id)c {
    [super viewWillTransitionToSize:size withTransitionCoordinator:c];
    [c animateAlongsideTransition:^(id _) { [self.cv.collectionViewLayout invalidateLayout]; } completion:nil];
}

// عدد الأعمدة يتغير حسب عرض الشاشة: آيفون صغير، كبير، قابل للطي، آيباد
- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l sizeForItemAtIndexPath:(NSIndexPath *)ip {
    CGFloat w = cv.bounds.size.width;
    NSInteger cols = MAX(2, (NSInteger)floor((w + 12) / 140));
    CGFloat iw = floor((w - (cols - 1) * 12) / cols);
    return CGSizeMake(iw, iw * 1.5 + 48);
}
- (UIEdgeInsets)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l insetForSectionAtIndex:(NSInteger)s { return UIEdgeInsetsMake(12, 0, 30, 0); }

- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return self.shown.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    CNPosterCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"c" forIndexPath:ip];
    [c setItem:self.shown[ip.item]];
    return c;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    [self.navigationController pushViewController:[[CNDetailVC alloc] initWithItem:self.shown[ip.item]] animated:YES];
}

- (UIContextMenuConfiguration *)collectionView:(UICollectionView *)cv contextMenuConfigurationForItemAtIndexPath:(NSIndexPath *)ip point:(CGPoint)p {
    CNItem *it = self.shown[ip.item];
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray *s) {
        UIAction *play = [UIAction actionWithTitle:L(@"تشغيل") image:[UIImage systemImageNamed:@"play.fill"] identifier:nil handler:^(UIAction *_) {
            CNPlayerVC *pv = [[CNPlayerVC alloc] initWithItem:it fromStart:NO];
            pv.modalPresentationStyle = UIModalPresentationFullScreen;
            [self presentViewController:pv animated:YES completion:nil];
        }];
        UIAction *del = [UIAction actionWithTitle:L(@"حذف من المكتبة") image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(UIAction *_) {
            [CNStore.shared removeItem:it deleteFile:it.path != nil];
        }];
        del.attributes = UIMenuElementAttributesDestructive;
        return [UIMenu menuWithChildren:@[play, del]];
    }];
}

#pragma mark - الإضافة

- (void)pick:(BOOL)copy {
    self.copyImport = copy;
    if (self.search.isActive) self.search.active = NO;
    NSArray *types = @[UTTypeMovie, UTTypeVideo, UTTypeAudiovisualContent, UTTypeData];
    // النسخ: النظام ينسخ الملف بنفسه (أضمن)، التشغيل من مكانه: إشارة للملف الأصلي
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:copy];
    p.allowsMultipleSelection = YES;
    p.delegate = self;
    self.picker = p;
    UIViewController *top = self.navigationController ?: self;
    while (top.presentedViewController) top = top.presentedViewController;
    CNLog(@"picker open copy=%d from %@", copy, NSStringFromClass(top.class));
    [top presentViewController:p animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    CNLog(@"picker picked %lu: %@", (unsigned long)urls.count, [urls valueForKey:@"lastPathComponent"]);
    self.picker = nil;
    [CNStore.shared importURLs:urls copy:self.copyImport];
    if (self.copyImport) [self presentViewController:CNAlert(L(@"جاري النسخ"), L(@"تظهر الأفلام في المكتبة بعد انتهاء النسخ. الأفلام الكبيرة قد تأخذ دقيقة.")) animated:YES completion:nil];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)c { CNLog(@"picker cancelled"); self.picker = nil; }

- (void)addURL {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"تشغيل رابط بث") message:L(@"الصق رابط الفيلم المباشر") preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *t) {
        t.placeholder = @"https://"; t.keyboardType = UIKeyboardTypeURL; t.autocapitalizationType = UITextAutocapitalizationTypeNone;
        t.text = UIPasteboard.generalPasteboard.hasURLs ? UIPasteboard.generalPasteboard.URL.absoluteString : @"";
    }];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إضافة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSString *u = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (u.length) [CNStore.shared addRemote:u];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)settings { [self.navigationController pushViewController:[CNSettingsVC new] animated:YES]; }

@end
