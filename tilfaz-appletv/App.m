#import "TV.h"
#import <AVKit/AVKit.h>

// «تلفاز» لأبل تي في — نفس اشتراكاتك وقنواتك، بواجهة تناسب الريموت والشاشة الكبيرة

@class TVShowVC;
static void TVTextAlign(TVShowVC *s);
static UIFont *F(CGFloat s, UIFontWeight w) { return [UIFont systemFontOfSize:s weight:w]; }

#pragma mark - المشغّل

@interface TVPlayerHost : AVPlayerViewController
@property (nonatomic, strong) NSArray<TVItem *> *list;
@property (nonatomic) NSInteger index;
@property (nonatomic, strong) id timeObs;
@property (nonatomic, strong) UILabel *chanLabel;
@property (nonatomic) BOOL resumed;
@end

@implementation TVPlayerHost
- (TVItem *)item { return self.list[self.index]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.chanLabel = [UILabel new];
    self.chanLabel.font = F(44, UIFontWeightBold); self.chanLabel.textColor = UIColor.whiteColor;
    self.chanLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.65];
    self.chanLabel.textAlignment = NSTextAlignmentCenter; self.chanLabel.layer.cornerRadius = 16; self.chanLabel.clipsToBounds = YES;
    self.chanLabel.alpha = 0;
    [self.contentOverlayView addSubview:self.chanLabel];
    // البث المباشر: أعلى/أسفل في الريموت يقلّب القنوات
    if (self.item.kind == TVKindLive) {
        for (NSNumber *t in @[@(UIPressTypeUpArrow), @(UIPressTypeDownArrow)]) {
            UITapGestureRecognizer *g = [[UITapGestureRecognizer alloc] initWithTarget:self action:t.integerValue == UIPressTypeUpArrow ? @selector(prevChannel) : @selector(nextChannel)];
            g.allowedPressTypes = @[t];
            [self.view addGestureRecognizer:g];
        }
    }
    [self load];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.contentOverlayView.bounds;
    self.chanLabel.frame = CGRectMake(b.size.width - 760, 60, 700, 90);
}
- (void)load {
    TVItem *it = self.item;
    [self saveResume];
    if (self.timeObs) { [self.player removeTimeObserver:self.timeObs]; self.timeObs = nil; }
    NSURL *u = [NSURL URLWithString:it.url];
    if (!u) { [self fail:L(@"رابط التشغيل غير صالح.")]; return; }
    NSDictionary *opts = @{@"AVURLAssetHTTPHeaderFieldsKey": @{@"User-Agent": TVStore.shared.userAgent ?: @"VLC/3.0"}};
    AVURLAsset *a = [AVURLAsset URLAssetWithURL:u options:opts];
    AVPlayerItem *pi = [AVPlayerItem playerItemWithAsset:a];
    AVMutableMetadataItem *title = [AVMutableMetadataItem new];
    title.identifier = AVMetadataCommonIdentifierTitle; title.value = it.name; title.extendedLanguageTag = @"und";
    pi.externalMetadata = @[title];
    [pi addObserver:self forKeyPath:@"status" options:0 context:nil];
    if (!self.player) self.player = [AVPlayer playerWithPlayerItem:pi]; else [self.player replaceCurrentItemWithPlayerItem:pi];
    self.resumed = NO;
    __weak typeof(self) w = self;
    self.timeObs = [self.player addPeriodicTimeObserverForInterval:CMTimeMake(5, 1) queue:dispatch_get_main_queue() usingBlock:^(CMTime t) { [w saveResume]; }];
    [self.player play];
    [TVStore.shared addRecent:it];
    if (it.kind == TVKindLive) [self flashName];
}
- (void)observeValueForKeyPath:(NSString *)k ofObject:(AVPlayerItem *)pi change:(NSDictionary *)c context:(void *)ctx {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (pi != self.player.currentItem) return;
        if (pi.status == AVPlayerItemStatusFailed) {
            NSString *ext = self.item.url.pathExtension.lowercaseString;
            BOOL badFmt = [@[@"mkv", @"avi", @"flv", @"wmv"] containsObject:ext];
            [self fail:badFmt ? [NSString stringWithFormat:L(@"هذا الملف بصيغة %@، وأبل تي في ما يشغّل هذي الصيغة. شغّله من الجوال وحوّله للتلفزيون بزر العرض."), ext.uppercaseString]
                              : (self.item.kind == TVKindLive ? L(@"القناة ما اشتغلت. جرّب قناة ثانية، أو غيّر صيغة البث من الإعدادات.") : L(@"تعذّر تشغيل هذا الملف."))];
        } else if (pi.status == AVPlayerItemStatusReadyToPlay && !self.resumed) {
            self.resumed = YES;
            double r = [TVStore.shared resumeFor:self.item.uid];
            if (self.item.kind != TVKindLive && r > 30) [self.player seekToTime:CMTimeMakeWithSeconds(r - 5, 600)];
        }
    });
}
- (void)fail:(NSString *)msg {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:self.item.name message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حسناً") style:UIAlertActionStyleCancel handler:^(UIAlertAction *_) { if (self.item.kind != TVKindLive) [self dismissViewControllerAnimated:YES completion:nil]; }]];
    if (self.item.kind == TVKindLive) [a addAction:[UIAlertAction actionWithTitle:L(@"القناة التالية") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self nextChannel]; }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)saveResume {
    AVPlayerItem *pi = self.player.currentItem;
    if (!pi || self.item.kind == TVKindLive) return;
    double pos = CMTimeGetSeconds(self.player.currentTime), dur = CMTimeGetSeconds(pi.duration);
    if (isfinite(pos) && isfinite(dur) && dur > 0 && pos > 5) [TVStore.shared setResume:pos duration:dur forUid:self.item.uid];
}
- (void)flashName {
    self.chanLabel.text = self.item.number ? [NSString stringWithFormat:@"%@  %@", TVNum(self.item.number, 0), self.item.name] : self.item.name;
    self.chanLabel.alpha = 1;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideName) object:nil];
    [self performSelector:@selector(hideName) withObject:nil afterDelay:3];
}
- (void)hideName { [UIView animateWithDuration:0.4 animations:^{ self.chanLabel.alpha = 0; }]; }
- (void)nextChannel { if (self.list.count < 2) return; self.index = (self.index + 1) % self.list.count; [self load]; }
- (void)prevChannel { if (self.list.count < 2) return; self.index = (self.index - 1 + self.list.count) % self.list.count; [self load]; }
- (void)viewWillDisappear:(BOOL)a {
    [super viewWillDisappear:a];
    if (self.isBeingDismissed) {
        [self saveResume];
        if (self.timeObs) { [self.player removeTimeObserver:self.timeObs]; self.timeObs = nil; }
        [self.player pause];
        [NSNotificationCenter.defaultCenter postNotificationName:TVChanged object:nil];
    }
}
- (void)dealloc { @try { [self.player.currentItem removeObserver:self forKeyPath:@"status"]; } @catch (id e) {} }
@end

void TVPlay(UIViewController *from, TVItem *item, NSArray<TVItem *> *list) {
    TVPlayerHost *p = [TVPlayerHost new];
    NSArray *l = list.count ? list : @[item];
    NSUInteger i = [l indexOfObject:item];
    p.list = l; p.index = i == NSNotFound ? 0 : i;
    if (i == NSNotFound) p.list = @[item];
    [from presentViewController:p animated:YES completion:nil];
}

// فيلم: تشغيل / إكمال / مفضلة. مسلسل: يفتح المواسم. قناة: تشغيل مباشر
void TVOpenItem(UIViewController *from, TVItem *item, NSArray<TVItem *> *list) {
    if (item.kind == TVKindSeries && !item.url.length) { [from.navigationController pushViewController:[[TVShowVC alloc] initWithSeries:item] animated:YES]; return; }
    if (item.kind == TVKindLive) { TVPlay(from, item, list); return; }
    TVStore *st = TVStore.shared;
    double r = [st resumeFor:item.uid];
    NSMutableArray *bits = [NSMutableArray array];
    if (item.year.length) [bits addObject:item.year];
    if (item.rating.length && item.rating.doubleValue > 0) [bits addObject:[NSString stringWithFormat:@"★ %@", item.rating]];
    NSString *msg = [[bits componentsJoinedByString:@" · "] stringByAppendingFormat:@"%@%@", bits.count && item.plot.length ? @"\n\n" : @"", item.plot ?: @""];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:item.name message:msg preferredStyle:UIAlertControllerStyleAlert];
    if (r > 30) [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"إكمال من %@"), TVTime(r)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { TVPlay(from, item, list); }]];
    [a addAction:[UIAlertAction actionWithTitle:r > 30 ? L(@"من البداية") : L(@"تشغيل") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [st setResume:0 duration:0 forUid:item.uid]; TVPlay(from, item, list); }]];
    [a addAction:[UIAlertAction actionWithTitle:[st isFav:item] ? L(@"إزالة من المفضلة") : L(@"إضافة للمفضلة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [st toggleFav:item]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"رجوع") style:UIAlertActionStyleCancel handler:nil]];
    [from presentViewController:a animated:YES completion:nil];
}

#pragma mark - خلايا

@interface TVRowCell : UITableViewCell
@property (nonatomic, strong) UIImageView *logo;
@property (nonatomic, strong) UILabel *name, *sub;
@end
@implementation TVRowCell
- (instancetype)initWithStyle:(UITableViewCellStyle)s reuseIdentifier:(NSString *)r {
    if ((self = [super initWithStyle:s reuseIdentifier:r])) {
        _logo = [UIImageView new]; _logo.contentMode = UIViewContentModeScaleAspectFit; _logo.layer.cornerRadius = 10; _logo.clipsToBounds = YES;
        _logo.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
        _name = [UILabel new]; _name.font = F(32, UIFontWeightSemibold);
        _sub = [UILabel new]; _sub.font = F(24, UIFontWeightRegular); _sub.textColor = [UIColor colorWithWhite:1 alpha:0.6];
        for (UIView *v in @[_logo, _name, _sub]) { v.translatesAutoresizingMaskIntoConstraints = NO; [self.contentView addSubview:v]; }
        [NSLayoutConstraint activateConstraints:@[
            [_logo.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:20], [_logo.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_logo.widthAnchor constraintEqualToConstant:110], [_logo.heightAnchor constraintEqualToConstant:70],
            [_name.leadingAnchor constraintEqualToAnchor:_logo.trailingAnchor constant:24], [_name.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-20],
            [_name.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:14],
            [_sub.leadingAnchor constraintEqualToAnchor:_name.leadingAnchor], [_sub.trailingAnchor constraintEqualToAnchor:_name.trailingAnchor],
            [_sub.topAnchor constraintEqualToAnchor:_name.bottomAnchor constant:4]]];
    }
    return self;
}
@end

@interface TVPosterCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *img;
@property (nonatomic, strong) UILabel *name;
@property (nonatomic, strong) UIProgressView *bar;
@end
@implementation TVPosterCell
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _img = [UIImageView new]; _img.contentMode = UIViewContentModeScaleAspectFill; _img.clipsToBounds = NO;
        _img.adjustsImageWhenAncestorFocused = YES;
        _name = [UILabel new]; _name.font = F(24, UIFontWeightMedium); _name.textAlignment = NSTextAlignmentCenter; _name.textColor = [UIColor colorWithWhite:1 alpha:0.85];
        _bar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault]; _bar.progressTintColor = TVAccent;
        for (UIView *v in @[_img, _name, _bar]) [self.contentView addSubview:v];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.contentView.bounds;
    self.img.frame = CGRectMake(0, 0, b.size.width, b.size.height - 50);
    self.bar.frame = CGRectMake(12, b.size.height - 62, b.size.width - 24, 6);
    self.name.frame = CGRectMake(0, b.size.height - 40, b.size.width, 36);
}
- (void)didUpdateFocusInContext:(UIFocusUpdateContext *)c withAnimationCoordinator:(UIFocusAnimationCoordinator *)co {
    [co addCoordinatedAnimations:^{ self.name.textColor = self.focused ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.85]; self.name.transform = self.focused ? CGAffineTransformMakeTranslation(0, 24) : CGAffineTransformIdentity; } completion:nil];
}
@end

static UILabel *emptyLabel(void) {
    UILabel *l = [UILabel new]; l.font = F(34, UIFontWeightMedium); l.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    l.numberOfLines = 0; l.textAlignment = NSTextAlignmentCenter; l.hidden = YES;
    return l;
}
static NSString *emptyText(void) {
    TVStore *st = TVStore.shared;
    if (st.loading) return L(@"جاري تحميل القنوات…");
    if (st.loadError.length) return st.loadError;
    if (!st.playlists.count) return L(@"ما فيه اشتراك بعد.\nروح «الإعدادات» وأضف اشتراكك.");
    return L(@"ما فيه شي هنا.");
}

#pragma mark - البث المباشر: الفئات يمين والقنوات يسار

@interface TVLiveVC () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *groupsTV, *chanTV;
@property (nonatomic, strong) NSArray<NSString *> *groups;
@property (nonatomic, strong) NSArray<TVItem *> *channels;
@property (nonatomic) NSInteger groupIndex;
@property (nonatomic, strong) UILabel *empty;
@property (nonatomic, strong) NSMutableDictionary *nowCache;
@end
@implementation TVLiveVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.nowCache = [NSMutableDictionary dictionary];
    self.groupsTV = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.chanTV = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    for (UITableView *t in @[self.groupsTV, self.chanTV]) { t.dataSource = self; t.delegate = self; t.remembersLastFocusedIndexPath = YES; [self.view addSubview:t]; }
    [self.chanTV registerClass:TVRowCell.class forCellReuseIdentifier:@"c"];
    [self.groupsTV registerClass:UITableViewCell.class forCellReuseIdentifier:@"g"];
    self.chanTV.rowHeight = 110; self.groupsTV.rowHeight = 80;
    self.empty = emptyLabel(); [self.view addSubview:self.empty];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:TVChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:TVFavsChanged object:nil];
    [self reload];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds; CGFloat top = 150, gw = 520;
    BOOL rtl = TVIsArabic();
    self.groupsTV.frame = CGRectMake(rtl ? b.size.width - gw - 80 : 80, top, gw, b.size.height - top - 40);
    self.chanTV.frame = CGRectMake(rtl ? 80 : gw + 140, top, b.size.width - gw - 220, b.size.height - top - 40);
    self.empty.frame = CGRectInset(b, 200, 300);
}
- (void)reload {
    TVStore *st = TVStore.shared;
    NSMutableArray *g = [NSMutableArray arrayWithObject:L(@"كل القنوات")];
    if ([st favorites:TVKindLive].count) [g insertObject:L(@"المفضلة") atIndex:0];
    [g addObjectsFromArray:[st groups:TVKindLive] ?: @[]];
    self.groups = g;
    if (self.groupIndex >= (NSInteger)g.count) self.groupIndex = 0;
    [self pickGroup:self.groupIndex];
    [self.groupsTV reloadData];
    BOOL none = ![st items:TVKindLive].count;
    self.empty.hidden = !none; self.empty.text = emptyText();
    self.groupsTV.hidden = self.chanTV.hidden = none;
}
- (void)pickGroup:(NSInteger)i {
    self.groupIndex = i;
    TVStore *st = TVStore.shared;
    NSString *g = self.groups[i];
    NSArray *all = [st items:TVKindLive] ?: @[];
    if ([g isEqualToString:L(@"المفضلة")]) self.channels = [st favorites:TVKindLive];
    else if ([g isEqualToString:L(@"كل القنوات")]) self.channels = all;
    else self.channels = [all filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"group == %@", g]];
    [self.chanTV reloadData];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return t == self.groupsTV ? self.groups.count : self.channels.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (t == self.groupsTV) {
        UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"g" forIndexPath:ip];
        c.textLabel.text = self.groups[ip.row]; c.textLabel.font = F(30, ip.row == self.groupIndex ? UIFontWeightBold : UIFontWeightRegular);
        c.textLabel.textColor = ip.row == self.groupIndex ? TVAccent : nil;
        c.textLabel.textAlignment = TVIsArabic() ? NSTextAlignmentRight : NSTextAlignmentLeft;
        return c;
    }
    TVRowCell *c = [t dequeueReusableCellWithIdentifier:@"c" forIndexPath:ip];
    TVItem *it = self.channels[ip.row];
    c.name.text = [TVStore.shared isFav:it] ? [@"★ " stringByAppendingString:it.name] : it.name;
    c.name.textAlignment = c.sub.textAlignment = TVIsArabic() ? NSTextAlignmentRight : NSTextAlignmentLeft;
    TVLogo(c.logo, it.logo, it.name);
    c.sub.text = self.nowCache[it.uid] ?: @"";
    if (!self.nowCache[it.uid] && it.epgId.length) {
        self.nowCache[it.uid] = @"";
        [TVEPG.shared nowNext:it completion:^(NSArray<TVProgram *> *p) {
            if (!p.count) return;
            self.nowCache[it.uid] = [NSString stringWithFormat:L(@"الآن: %@"), p.firstObject.title];
            for (TVRowCell *v in self.chanTV.visibleCells) if (v == c) c.sub.text = self.nowCache[it.uid];
        }];
    }
    return c;
}
// التنقل بين الفئات يغيّر القنوات مباشرة
- (void)tableView:(UITableView *)t didUpdateFocusInContext:(UITableViewFocusUpdateContext *)ctx withAnimationCoordinator:(UIFocusAnimationCoordinator *)co {
    if (t == self.groupsTV && ctx.nextFocusedIndexPath && ctx.nextFocusedIndexPath.row != self.groupIndex) {
        [self pickGroup:ctx.nextFocusedIndexPath.row];
        [self.groupsTV reloadRowsAtIndexPaths:self.groupsTV.indexPathsForVisibleRows withRowAnimation:UITableViewRowAnimationNone];
    }
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    if (t == self.groupsTV) { [self pickGroup:ip.row]; [self setNeedsFocusUpdate]; return; }
    TVPlay(self, self.channels[ip.row], self.channels);
}
- (NSArray<id<UIFocusEnvironment>> *)preferredFocusEnvironments { return self.channels.count ? @[self.chanTV] : @[self.groupsTV]; }
// ضغطة مطوّلة على قناة: مفضلة
- (void)viewDidAppear:(BOOL)a {
    [super viewDidAppear:a];
    if (!self.chanTV.gestureRecognizers.count) {
        UILongPressGestureRecognizer *g = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hold:)];
        [self.chanTV addGestureRecognizer:g];
    }
}
- (void)hold:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *ip = nil;
    for (UITableViewCell *c in self.chanTV.visibleCells) if (c.focused) ip = [self.chanTV indexPathForCell:c];
    if (!ip) return;
    TVItem *it = self.channels[ip.row];
    [TVStore.shared toggleFav:it];
    [self.chanTV reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
}
@end

#pragma mark - الأفلام والمسلسلات: شبكة صور مع الفئات

@interface TVGridVC () <UICollectionViewDataSource, UICollectionViewDelegate, UITableViewDataSource, UITableViewDelegate>
@property (nonatomic) TVKind kind;
@property (nonatomic, strong) UITableView *groupsTV;
@property (nonatomic, strong) UICollectionView *cv;
@property (nonatomic, strong) NSArray<NSString *> *groups;
@property (nonatomic, strong) NSArray<TVItem *> *items;
@property (nonatomic) NSInteger groupIndex;
@property (nonatomic, strong) UILabel *empty;
@end
@implementation TVGridVC
- (instancetype)initWithKind:(TVKind)kind { if ((self = [super init])) _kind = kind; return self; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.groupsTV = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.groupsTV.dataSource = self; self.groupsTV.delegate = self; self.groupsTV.rowHeight = 76;
    [self.groupsTV registerClass:UITableViewCell.class forCellReuseIdentifier:@"g"];
    UICollectionViewFlowLayout *l = [UICollectionViewFlowLayout new];
    l.itemSize = CGSizeMake(250, 420); l.minimumInteritemSpacing = 48; l.minimumLineSpacing = 80;
    l.sectionInset = UIEdgeInsetsMake(40, 40, 60, 40);
    self.cv = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:l];
    self.cv.dataSource = self; self.cv.delegate = self; self.cv.remembersLastFocusedIndexPath = YES;
    [self.cv registerClass:TVPosterCell.class forCellWithReuseIdentifier:@"p"];
    [self.view addSubview:self.groupsTV]; [self.view addSubview:self.cv];
    self.empty = emptyLabel(); [self.view addSubview:self.empty];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:TVChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:TVFavsChanged object:nil];
    [self reload];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds; CGFloat top = 150, gw = 440;
    BOOL rtl = TVIsArabic();
    self.groupsTV.frame = CGRectMake(rtl ? b.size.width - gw - 60 : 60, top, gw, b.size.height - top - 40);
    self.cv.frame = CGRectMake(rtl ? 20 : gw + 80, top - 20, b.size.width - gw - 100, b.size.height - top);
    self.empty.frame = CGRectInset(b, 200, 300);
}
- (void)reload {
    TVStore *st = TVStore.shared;
    NSMutableArray *g = [NSMutableArray arrayWithObject:L(@"الكل")];
    if ([st recents:self.kind].count) [g insertObject:L(@"شاهدته مؤخراً") atIndex:0];
    if ([st favorites:self.kind].count) [g insertObject:L(@"المفضلة") atIndex:0];
    [g addObjectsFromArray:[st groups:self.kind] ?: @[]];
    self.groups = g;
    if (self.groupIndex >= (NSInteger)g.count) self.groupIndex = 0;
    [self pickGroup:self.groupIndex];
    [self.groupsTV reloadData];
    BOOL none = ![st items:self.kind].count;
    self.empty.hidden = !none; self.empty.text = emptyText();
    self.groupsTV.hidden = self.cv.hidden = none;
}
- (void)pickGroup:(NSInteger)i {
    self.groupIndex = i;
    TVStore *st = TVStore.shared;
    NSString *g = self.groups[i];
    NSArray *all = [st items:self.kind] ?: @[];
    if ([g isEqualToString:L(@"المفضلة")]) self.items = [st favorites:self.kind];
    else if ([g isEqualToString:L(@"شاهدته مؤخراً")]) self.items = [st recents:self.kind];
    else if ([g isEqualToString:L(@"الكل")]) self.items = all;
    else self.items = [all filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"group == %@", g]];
    [self.cv reloadData];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return self.groups.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"g" forIndexPath:ip];
    c.textLabel.text = self.groups[ip.row]; c.textLabel.font = F(28, ip.row == self.groupIndex ? UIFontWeightBold : UIFontWeightRegular);
    c.textLabel.textColor = ip.row == self.groupIndex ? TVAccent : nil;
    c.textLabel.textAlignment = TVIsArabic() ? NSTextAlignmentRight : NSTextAlignmentLeft;
    return c;
}
- (void)tableView:(UITableView *)t didUpdateFocusInContext:(UITableViewFocusUpdateContext *)ctx withAnimationCoordinator:(UIFocusAnimationCoordinator *)co {
    if (ctx.nextFocusedIndexPath && ctx.nextFocusedIndexPath.row != self.groupIndex) {
        [self pickGroup:ctx.nextFocusedIndexPath.row];
        [self.groupsTV reloadRowsAtIndexPaths:self.groupsTV.indexPathsForVisibleRows withRowAnimation:UITableViewRowAnimationNone];
    }
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip { [self pickGroup:ip.row]; }
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return self.items.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    TVPosterCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"p" forIndexPath:ip];
    TVItem *it = self.items[ip.item];
    c.name.text = [TVStore.shared isFav:it] ? [@"★ " stringByAppendingString:it.name] : it.name;
    TVLogo(c.img, it.logo, it.name);
    float pr = [TVStore.shared progressFor:it.uid];
    c.bar.hidden = pr <= 0.01; c.bar.progress = pr;
    return c;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip { TVOpenItem(self, self.items[ip.item], self.kind == TVKindMovie ? @[self.items[ip.item]] : nil); }
@end

#pragma mark - المسلسل: المواسم والحلقات

@interface TVShowVC () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) TVItem *show;
@property (nonatomic, strong) NSArray<TVItem *> *episodes;
@property (nonatomic, strong) NSArray<NSNumber *> *seasons;
@property (nonatomic) NSInteger seasonIndex;
@property (nonatomic, strong) UITableView *seasonTV, *epTV;
@property (nonatomic, strong) UIImageView *poster;
@property (nonatomic, strong) UILabel *titleL, *plot, *status;
@end
@implementation TVShowVC
- (instancetype)initWithSeries:(TVItem *)s { if ((self = [super init])) _show = s; return self; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = TVBg;
    self.poster = [UIImageView new]; self.poster.contentMode = UIViewContentModeScaleAspectFill; self.poster.clipsToBounds = YES; self.poster.layer.cornerRadius = 12;
    TVLogo(self.poster, self.show.logo, self.show.name);
    self.titleL = [UILabel new]; self.titleL.font = F(52, UIFontWeightBold); self.titleL.text = self.show.name; self.titleL.numberOfLines = 2;
    self.plot = [UILabel new]; self.plot.font = F(26, UIFontWeightRegular); self.plot.textColor = [UIColor colorWithWhite:1 alpha:0.7]; self.plot.numberOfLines = 6; self.plot.text = self.show.plot;
    self.status = [UILabel new]; self.status.font = F(30, UIFontWeightMedium); self.status.textColor = [UIColor colorWithWhite:1 alpha:0.6]; self.status.text = L(@"جاري تحميل الحلقات…");
    self.seasonTV = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.epTV = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    for (UITableView *t in @[self.seasonTV, self.epTV]) { t.dataSource = self; t.delegate = self; [t registerClass:UITableViewCell.class forCellReuseIdentifier:@"c"]; }
    [self.epTV registerClass:TVRowCell.class forCellReuseIdentifier:@"e"];
    self.seasonTV.rowHeight = 76; self.epTV.rowHeight = 110;
    for (UIView *v in @[self.poster, self.titleL, self.plot, self.status, self.seasonTV, self.epTV]) [self.view addSubview:v];
    TVTextAlign(self);
    [self load];
}
static void TVTextAlign(TVShowVC *s) {
    NSTextAlignment a = TVIsArabic() ? NSTextAlignmentRight : NSTextAlignmentLeft;
    s.titleL.textAlignment = s.plot.textAlignment = s.status.textAlignment = a;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds; BOOL rtl = TVIsArabic();
    CGFloat pw = 360, ph = 540, x = rtl ? b.size.width - pw - 90 : 90;
    self.poster.frame = CGRectMake(x, 90, pw, ph);
    CGFloat tx = rtl ? 90 : pw + 150, tw = b.size.width - pw - 240;
    self.titleL.frame = CGRectMake(tx, 90, tw, 130);
    self.plot.frame = CGRectMake(tx, 220, tw, 200);
    self.status.frame = CGRectMake(tx, 440, tw, 50);
    self.seasonTV.frame = CGRectMake(x, ph + 120, pw, b.size.height - ph - 150);
    self.epTV.frame = CGRectMake(tx, 440, tw, b.size.height - 470);
}
- (void)load {
    if (self.show.episodes.count) { [self setEps:self.show.episodes]; return; }
    [TVStore.shared seriesInfo:self.show completion:^(NSDictionary *info, NSArray<TVItem *> *eps, NSString *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([info[@"plot"] isKindOfClass:NSString.class] && !self.plot.text.length) self.plot.text = info[@"plot"];
            if (!eps.count) { self.status.text = err ?: L(@"ما لقينا حلقات لهذا المسلسل."); return; }
            [self setEps:eps];
        });
    }];
}
- (void)setEps:(NSArray<TVItem *> *)eps {
    self.episodes = eps;
    NSMutableOrderedSet *s = [NSMutableOrderedSet orderedSet];
    for (TVItem *e in eps) [s addObject:@(e.season)];
    self.seasons = [s.array sortedArrayUsingSelector:@selector(compare:)];
    // نبدأ من آخر موسم شاهدت فيه
    NSArray *rec = [TVStore.shared recents:TVKindSeries];
    for (TVItem *r in rec) for (TVItem *e in eps) if ([e.uid isEqualToString:r.uid]) { NSUInteger i = [self.seasons indexOfObject:@(e.season)]; if (i != NSNotFound) { self.seasonIndex = i; goto done; } }
    done:
    self.status.hidden = YES;
    [self.seasonTV reloadData]; [self.epTV reloadData];
    [self setNeedsFocusUpdate];
}
- (NSArray<TVItem *> *)seasonEps {
    if (!self.seasons.count) return @[];
    int s = [self.seasons[self.seasonIndex] intValue];
    return [self.episodes filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(TVItem *e, id b) { return e.season == s; }]];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return t == self.seasonTV ? self.seasons.count : self.seasonEps.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSTextAlignment a = TVIsArabic() ? NSTextAlignmentRight : NSTextAlignmentLeft;
    if (t == self.seasonTV) {
        UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"c" forIndexPath:ip];
        c.textLabel.text = [NSString stringWithFormat:L(@"الموسم %@"), TVNum([self.seasons[ip.row] intValue], 0)];
        c.textLabel.font = F(30, ip.row == self.seasonIndex ? UIFontWeightBold : UIFontWeightRegular);
        c.textLabel.textColor = ip.row == self.seasonIndex ? TVAccent : nil; c.textLabel.textAlignment = a;
        return c;
    }
    TVRowCell *c = [t dequeueReusableCellWithIdentifier:@"e" forIndexPath:ip];
    TVItem *e = self.seasonEps[ip.row];
    c.name.text = [NSString stringWithFormat:L(@"الحلقة %@"), TVNum(e.episode, 0)];
    float pr = [TVStore.shared progressFor:e.uid];
    c.sub.text = pr > 0.92 ? L(@"✓ شاهدتها") : pr > 0.01 ? [NSString stringWithFormat:L(@"شاهدت %@٪"), TVNum(round(pr * 100), 0)] : e.name;
    c.name.textAlignment = c.sub.textAlignment = a;
    TVLogo(c.logo, e.logo.length ? e.logo : self.show.logo, e.name);
    return c;
}
- (void)tableView:(UITableView *)t didUpdateFocusInContext:(UITableViewFocusUpdateContext *)ctx withAnimationCoordinator:(UIFocusAnimationCoordinator *)co {
    if (t == self.seasonTV && ctx.nextFocusedIndexPath && ctx.nextFocusedIndexPath.row != self.seasonIndex) {
        self.seasonIndex = ctx.nextFocusedIndexPath.row;
        [self.epTV reloadData];
        [self.seasonTV reloadRowsAtIndexPaths:self.seasonTV.indexPathsForVisibleRows withRowAnimation:UITableViewRowAnimationNone];
    }
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    if (t == self.seasonTV) return;
    NSArray *eps = self.seasonEps;
    TVOpenItem(self, eps[ip.row], eps);
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.epTV reloadData]; }
@end

#pragma mark - المفضلة

@interface TVFavVC () <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, strong) UICollectionView *cv;
@property (nonatomic, strong) NSArray<NSArray<TVItem *> *> *sections;
@property (nonatomic, strong) UILabel *empty;
@end
@implementation TVFavVC
- (void)viewDidLoad {
    [super viewDidLoad];
    UICollectionViewFlowLayout *l = [UICollectionViewFlowLayout new];
    l.itemSize = CGSizeMake(250, 420); l.minimumInteritemSpacing = 48; l.minimumLineSpacing = 80;
    l.sectionInset = UIEdgeInsetsMake(30, 90, 60, 90); l.headerReferenceSize = CGSizeMake(100, 80);
    self.cv = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:l];
    self.cv.dataSource = self; self.cv.delegate = self;
    [self.cv registerClass:TVPosterCell.class forCellWithReuseIdentifier:@"p"];
    [self.cv registerClass:UICollectionReusableView.class forSupplementaryViewOfKind:UICollectionElementKindSectionHeader withReuseIdentifier:@"h"];
    [self.view addSubview:self.cv];
    self.empty = emptyLabel(); [self.view addSubview:self.empty];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:TVFavsChanged object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:TVChanged object:nil];
    [self reload];
}
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; self.cv.frame = CGRectMake(0, 130, self.view.bounds.size.width, self.view.bounds.size.height - 130); self.empty.frame = CGRectInset(self.view.bounds, 200, 300); }
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self reload]; }
- (void)reload {
    TVStore *st = TVStore.shared;
    self.sections = @[[st favorites:TVKindLive], [st favorites:TVKindMovie], [st favorites:TVKindSeries]];
    BOOL none = !(self.sections[0].count + self.sections[1].count + self.sections[2].count);
    self.empty.hidden = !none; self.empty.text = L(@"ما فيه مفضلة بعد.\nفي القنوات: اضغط مطوّلاً على القناة.\nفي الأفلام: اختر الفيلم ثم «إضافة للمفضلة».");
    [self.cv reloadData];
}
- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)cv { return 3; }
- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return self.sections[s].count; }
- (CGSize)collectionView:(UICollectionView *)cv layout:(UICollectionViewLayout *)l referenceSizeForHeaderInSection:(NSInteger)s { return self.sections[s].count ? CGSizeMake(100, 80) : CGSizeZero; }
- (UICollectionReusableView *)collectionView:(UICollectionView *)cv viewForSupplementaryElementOfKind:(NSString *)k atIndexPath:(NSIndexPath *)ip {
    UICollectionReusableView *h = [cv dequeueReusableSupplementaryViewOfKind:k withReuseIdentifier:@"h" forIndexPath:ip];
    UILabel *l = [h viewWithTag:7];
    if (!l) { l = [UILabel new]; l.tag = 7; l.font = F(40, UIFontWeightBold); [h addSubview:l]; }
    l.frame = CGRectInset(h.bounds, 90, 0);
    l.textAlignment = TVIsArabic() ? NSTextAlignmentRight : NSTextAlignmentLeft;
    l.text = @[L(@"القنوات"), L(@"الأفلام"), L(@"المسلسلات")][ip.section];
    return h;
}
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    TVPosterCell *c = [cv dequeueReusableCellWithReuseIdentifier:@"p" forIndexPath:ip];
    TVItem *it = self.sections[ip.section][ip.item];
    c.name.text = it.name; TVLogo(c.img, it.logo, it.name);
    c.img.contentMode = ip.section == 0 ? UIViewContentModeScaleAspectFit : UIViewContentModeScaleAspectFill;
    float pr = [TVStore.shared progressFor:it.uid]; c.bar.hidden = pr <= 0.01; c.bar.progress = pr;
    return c;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    NSArray *s = self.sections[ip.section];
    TVOpenItem(self, s[ip.item], ip.section == 0 ? s : @[s[ip.item]]);
}
@end

#pragma mark - الإعدادات: الاشتراكات

void TVAddPlaylist(UIViewController *from, NSString *type) {
    BOOL x = [type isEqualToString:@"xtream"];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:x ? L(@"اشتراك سيرفر") : L(@"رابط قائمة قنوات")
        message:L(@"تقدر تكتب بالريموت، أو من الجوال: لما تطلع لوحة المفاتيح يجيك تنبيه على الآيفون تكتب منه.") preferredStyle:UIAlertControllerStyleAlert];
    void (^field)(NSString *, BOOL, UIKeyboardType) = ^(NSString *ph, BOOL secure, UIKeyboardType kb) {
        [a addTextFieldWithConfigurationHandler:^(UITextField *t) { t.placeholder = ph; t.secureTextEntry = secure; t.keyboardType = kb; t.autocapitalizationType = UITextAutocapitalizationTypeNone; t.autocorrectionType = UITextAutocorrectionTypeNo; }];
    };
    field(L(@"اسم القائمة (مثلاً: اشتراكي)"), NO, UIKeyboardTypeDefault);
    if (x) { field(L(@"رابط السيرفر مع المنفذ"), NO, UIKeyboardTypeURL); field(L(@"اسم المستخدم"), NO, UIKeyboardTypeASCIICapable); field(L(@"كلمة السر"), YES, UIKeyboardTypeASCIICapable); }
    else field(L(@"رابط القائمة"), NO, UIKeyboardTypeURL);
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إضافة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSArray<UITextField *> *f = a.textFields;
        NSString *(^v)(NSInteger) = ^NSString *(NSInteger i) { return i < (NSInteger)f.count ? [f[i].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @""; };
        NSMutableDictionary *p = [@{@"type": type} mutableCopy];
        p[@"name"] = v(0).length ? v(0) : (x ? L(@"اشتراكي") : L(@"قائمتي"));
        if (x) {
            NSString *srv = TVCleanURL(v(1)), *u = v(2), *pw = v(3);
            NSURLComponents *c = [NSURLComponents componentsWithString:srv];
            for (NSURLQueryItem *q in c.queryItems) { if ([q.name isEqualToString:@"username"] && !u.length) u = q.value; if ([q.name isEqualToString:@"password"] && !pw.length) pw = q.value; }
            if (c.queryItems.count) { c.query = nil; c.path = @""; srv = c.string ?: srv; }
            if (!srv.length || !u.length || !pw.length) { [from presentViewController:TVAlert(nil, L(@"اكتب رابط السيرفر واسم المستخدم وكلمة السر.")) animated:YES completion:nil]; return; }
            p[@"server"] = srv; p[@"user"] = u; p[@"pass"] = pw;
        } else {
            NSString *u = TVCleanURL(v(1));
            if (![u.lowercaseString hasPrefix:@"http"]) { [from presentViewController:TVAlert(nil, L(@"الرابط يجب أن يبدأ بـ http")) animated:YES completion:nil]; return; }
            NSURLComponents *c = [NSURLComponents componentsWithString:u];
            NSString *user = nil, *pass = nil;
            for (NSURLQueryItem *q in c.queryItems) { if ([q.name isEqualToString:@"username"]) user = q.value; if ([q.name isEqualToString:@"password"]) pass = q.value; }
            if (user.length && pass.length) { p[@"type"] = @"xtream"; p[@"user"] = user; p[@"pass"] = pass; c.query = nil; c.path = @""; p[@"server"] = c.string; }
            else p[@"url"] = u;
        }
        [TVStore.shared addPlaylist:p];
        UITabBarController *tabs = (UITabBarController *)from.tabBarController;
        if (tabs) tabs.selectedIndex = 0;
    }]];
    [from presentViewController:a animated:YES completion:nil];
}

@implementation TVSettingsVC
- (instancetype)init { return [super initWithStyle:UITableViewStyleGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"c"];
    [NSNotificationCenter.defaultCenter addObserver:self.tableView selector:@selector(reloadData) name:TVChanged object:nil];
    self.tableView.contentInset = UIEdgeInsetsMake(0, 200, 0, 200);
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 3; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return @[L(@"اشتراكاتي"), L(@"إضافة اشتراك"), L(@"صيغة البث المباشر")][s]; }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == 0) {
        NSDictionary *acc = TVStore.shared.account;
        if (acc[@"exp"]) { NSDate *d = [NSDate dateWithTimeIntervalSince1970:[acc[@"exp"] doubleValue]]; return [NSString stringWithFormat:L(@"الاشتراك المفعّل ينتهي %@"), [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterLongStyle timeStyle:NSDateFormatterNoStyle]]; }
        return L(@"اضغط على اشتراك لتفعيله، أو اضغط مطوّلاً لحذفه.");
    }
    if (s == 2) return L(@"أبل تي في يشغّل صيغة «إتش إل إس» أفضل. إذا القنوات ما اشتغلت جرّب الصيغة الثانية.");
    return nil;
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return s == 0 ? MAX(1, TVStore.shared.playlists.count) : 2; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"c" forIndexPath:ip];
    c.textLabel.textAlignment = TVIsArabic() ? NSTextAlignmentRight : NSTextAlignmentLeft;
    c.accessoryType = UITableViewCellAccessoryNone;
    TVStore *st = TVStore.shared;
    if (ip.section == 0) {
        if (!st.playlists.count) { c.textLabel.text = L(@"ما فيه اشتراكات بعد"); return c; }
        NSDictionary *p = st.playlists[ip.row];
        BOOL on = [p[@"id"] isEqual:st.active[@"id"]];
        c.textLabel.text = on ? [NSString stringWithFormat:@"✓  %@", p[@"name"]] : p[@"name"];
        return c;
    }
    if (ip.section == 1) { c.textLabel.text = ip.row == 0 ? L(@"اشتراك سيرفر (اسم مستخدم وكلمة سر)") : L(@"رابط قائمة قنوات"); return c; }
    NSString *cur = [st pref:@"livefmt"] ?: @"m3u8";
    NSString *f = ip.row == 0 ? @"m3u8" : @"ts";
    c.textLabel.text = [NSString stringWithFormat:@"%@%@", [cur isEqualToString:f] ? @"✓  " : @"", ip.row == 0 ? L(@"إتش إل إس (الأفضل لأبل تي في)") : L(@"تي إس")];
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    TVStore *st = TVStore.shared;
    if (ip.section == 0 && st.playlists.count) {
        NSDictionary *p = st.playlists[ip.row];
        UIAlertController *a = [UIAlertController alertControllerWithTitle:p[@"name"] message:nil preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:L(@"تفعيل") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [st activate:p[@"id"]]; }]];
        [a addAction:[UIAlertAction actionWithTitle:L(@"تحديث القنوات") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [st activate:p[@"id"]]; [st reload:YES]; }]];
        [a addAction:[UIAlertAction actionWithTitle:L(@"حذف") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { [st removePlaylist:p[@"id"]]; [t reloadData]; }]];
        [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
    } else if (ip.section == 1) TVAddPlaylist(self, ip.row == 0 ? @"xtream" : @"m3u");
    else if (ip.section == 2) { [st setPref:ip.row == 0 ? @"m3u8" : @"ts" key:@"livefmt"]; [st reload:YES]; [t reloadData]; }
}
@end

#pragma mark - التطبيق

@interface TVRTL : UIViewController
@property (nonatomic, strong) UIViewController *child;
@end
@implementation TVRTL
- (void)viewDidLoad {
    [super viewDidLoad];
    [self addChildViewController:self.child];
    self.child.view.frame = self.view.bounds;
    self.child.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.child.view];
    [self.child didMoveToParentViewController:self];
    if (TVIsArabic()) [self setOverrideTraitCollection:[UITraitCollection traitCollectionWithLayoutDirection:UITraitEnvironmentLayoutDirectionRightToLeft] forChildViewController:self.child];
}
- (NSArray<id<UIFocusEnvironment>> *)preferredFocusEnvironments { return @[self.child]; }
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation AppDelegate
static UIViewController *tab(UIViewController *vc, NSString *title) {
    vc.title = title;
    UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:vc];
    n.tabBarItem.title = title;
    return n;
}
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    TVStore *st = TVStore.shared;
    if (![st pref:@"livefmt"]) [st setPref:@"m3u8" key:@"livefmt"];
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback error:nil];
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.tintColor = TVAccent;
    UITabBarController *tabs = [UITabBarController new];
    tabs.viewControllers = @[tab([TVLiveVC new], L(@"البث المباشر")), tab([[TVGridVC alloc] initWithKind:TVKindMovie], L(@"الأفلام")),
                             tab([[TVGridVC alloc] initWithKind:TVKindSeries], L(@"المسلسلات")), tab([TVFavVC new], L(@"المفضلة")), tab([TVSettingsVC new], L(@"الإعدادات"))];
    if (!st.playlists.count) tabs.selectedIndex = 4;
    TVRTL *root = [TVRTL new]; root.child = tabs;
    self.window.rootViewController = root;
    [self.window makeKeyAndVisible];
    [st reload:NO];
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class)); }
}
