#import "MN.h"

// 4.0: مقترحة لك، التقويم، القوائم الخاصة، تقييم الحلقات والمواسم

#pragma mark - مقترحة لك

@interface MNPicks ()
@property (nonatomic, strong) NSArray<MNTitle *> *items;
@property (nonatomic) BOOL busy;
@end

@implementation MNPicks
+ (instancetype)shared { static MNPicks *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [MNPicks new]; }); return s; }
- (instancetype)init {
    if ((self = [super init])) {
        NSMutableArray *a = [NSMutableArray array];
        for (NSDictionary *d in [NSUserDefaults.standardUserDefaults arrayForKey:@"mn_picks"] ?: @[]) { MNTitle *t = [MNTitle fromDict:d]; if (t) [a addObject:t]; }
        _items = a;
    }
    return self;
}
// البذور: ما قيّمته 4 نجوم فأكثر، ثم آخر ما شاهدته
- (NSArray<MNTitle *> *)seeds {
    MNStore *st = MNStore.shared;
    NSMutableArray *o = [NSMutableArray array]; NSMutableSet *ids = [NSMutableSet set];
    NSDictionary *rated = [st.state[@"rated"] isKindOfClass:NSDictionary.class] ? st.state[@"rated"] : @{};
    NSArray *keys = [rated.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) { return [@([st myRating:b]) compare:@([st myRating:a])]; }];
    for (NSString *k in keys) if ([st myRating:k] >= 4 && MNKindOf(k)) { MNTitle *t = [MNTitle fromDict:rated[k]]; if (t) { [o addObject:t]; [ids addObject:k]; } if (o.count >= 4) break; }
    NSMutableArray *recent = [NSMutableArray array];
    for (MNTitle *t in [[st list:NO] arrayByAddingObjectsFromArray:[st list:YES]]) if (MNKindOf(t.jwid) && ![ids containsObject:t.jwid] && [st activity:t.jwid] > 0) [recent addObject:t];
    [recent sortUsingComparator:^NSComparisonResult(MNTitle *a, MNTitle *b) { return [@([st activity:b.jwid]) compare:@([st activity:a.jwid])]; }];
    for (MNTitle *t in recent) { if (o.count >= 6) break; [o addObject:t]; }
    return o;
}
- (void)refresh {
    double last = [NSUserDefaults.standardUserDefaults doubleForKey:@"mn_picksAt"];
    if (self.busy || (self.items.count && NSDate.date.timeIntervalSince1970 - last < 12 * 3600)) return;
    NSArray *seeds = [self seeds];
    if (!seeds.count) return;
    self.busy = YES;
    MNStore *st = MNStore.shared;
    NSMutableDictionary *score = [NSMutableDictionary dictionary], *byId = [NSMutableDictionary dictionary];
    __block NSInteger left = seeds.count;
    for (MNTitle *s in seeds) {
        NSString *kind = MNKindOf(s.jwid), *path = [NSString stringWithFormat:@"/%@/%@/recommendations", kind, MNTMDBId(s.jwid)];
        double w = [st myRating:s.jwid] >= 4 ? 2 : 1;
        [MNNet.shared get:MNTMDBURL(path, @{@"language": @"en-US", @"page": @"1"}) maxAge:3 * 86400 low:YES done:^(id j, NSString *err) {
            NSArray *res = [j isKindOfClass:NSDictionary.class] && [j[@"results"] isKindOfClass:NSArray.class] ? j[@"results"] : @[];
            NSInteger rank = 0;
            for (NSDictionary *r in res) {
                MNTitle *x = MNTitleFromTMDB(r, kind);
                if (!x || [st inList:x.jwid] || [st watched:x.jwid]) continue;
                score[x.jwid] = @([score[x.jwid] doubleValue] + w * (1.0 - rank++ / 40.0) + [r[@"vote_average"] doubleValue] / 20.0);
                if (!byId[x.jwid]) byId[x.jwid] = x;
            }
            if (--left > 0) return;
            NSArray *ids = [score keysSortedByValueUsingComparator:^NSComparisonResult(id a, id b) { return [b compare:a]; }];
            NSMutableArray *cand = [NSMutableArray array];
            for (NSString *k in ids) { if (MNKindOf(k)) [cand addObject:byId[k]]; if (cand.count >= 40) break; }
            [MNAPI.shared enrich:cand low:YES done:^{
                NSMutableArray *out = [NSMutableArray array], *dicts = [NSMutableArray array];
                for (MNTitle *t in cand) if (t.myOffers.count) { [out addObject:t]; [dicts addObject:t.dict]; if (out.count >= 24) break; }
                self.busy = NO;
                if (!out.count) return;
                self.items = out;
                [NSUserDefaults.standardUserDefaults setObject:dicts forKey:@"mn_picks"];
                [NSUserDefaults.standardUserDefaults setDouble:NSDate.date.timeIntervalSince1970 forKey:@"mn_picksAt"];
                [NSNotificationCenter.defaultCenter postNotificationName:MNPicksReady object:nil];
            }];
        }];
    }
}
- (NSArray<MNTitle *> *)itemsForType:(NSInteger)type {
    MNStore *st = MNStore.shared;
    return [self.items filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(MNTitle *t, id b) {
        if ([st inList:t.jwid] || [st watched:t.jwid]) return NO;
        return type == 0 || (type == 1 && !t.isShow) || (type == 2 && t.isShow);
    }]];
}
@end

#pragma mark - تقييم الحلقات والمواسم

NSInteger MNPartRating(NSString *pid) {
    NSDictionary *m = [MNStore.shared.state[@"eprate"] isKindOfClass:NSDictionary.class] ? MNStore.shared.state[@"eprate"] : nil;
    return [m[pid] integerValue];
}
void MNRatePart(NSString *pid, NSString *what, UIViewController *from, UIView *source, void (^done)(void)) {
    MNStore *st = MNStore.shared;
    NSInteger cur = MNPartRating(pid);
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[@"تقييمك لـ" stringByAppendingString:what] message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSInteger n = 5; n >= 1; n--) {
        NSMutableString *stars = [NSMutableString string]; for (NSInteger i = 0; i < n; i++) [stars appendString:@"★"];
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@%@", stars, n == cur ? @"  ✓" : @""] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            if (![st.state[@"eprate"] isKindOfClass:NSMutableDictionary.class]) st.state[@"eprate"] = [NSMutableDictionary dictionaryWithDictionary:st.state[@"eprate"] ?: @{}];
            st.state[@"eprate"][pid] = @(n); [st save];
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
            if (done) done();
        }]];
    }
    if (cur) [a addAction:[UIAlertAction actionWithTitle:@"إزالة التقييم" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        if ([st.state[@"eprate"] isKindOfClass:NSMutableDictionary.class]) [st.state[@"eprate"] removeObjectForKey:pid];
        [st save]; if (done) done();
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = source; a.popoverPresentationController.sourceRect = source.bounds;
    [from presentViewController:a animated:YES completion:nil];
}

#pragma mark - القوائم الخاصة

static NSMutableDictionary *mnLists(void) {
    MNStore *st = MNStore.shared;
    if (![st.state[@"lists"] isKindOfClass:NSMutableDictionary.class]) {
        NSMutableDictionary *m = [NSMutableDictionary dictionary];
        if ([st.state[@"lists"] isKindOfClass:NSDictionary.class]) for (NSString *k in st.state[@"lists"]) m[k] = [st.state[@"lists"][k] mutableCopy];
        st.state[@"lists"] = m;
    }
    return st.state[@"lists"];
}
NSArray<NSDictionary *> *MNCustomLists(void) {   // {id, name, items:[MNTitle]}
    NSMutableArray *o = [NSMutableArray array];
    NSDictionary *all = mnLists();
    for (NSString *k in all) {
        NSDictionary *l = all[k]; if (![l isKindOfClass:NSDictionary.class]) continue;
        NSDictionary *items = [l[@"items"] isKindOfClass:NSDictionary.class] ? l[@"items"] : @{};
        NSArray *keys = [items keysSortedByValueUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [b[@"added"] ?: @0 compare:a[@"added"] ?: @0]; }];
        NSMutableArray *ts = [NSMutableArray array];
        for (NSString *j in keys) { MNTitle *t = [MNTitle fromDict:items[j]]; if (t) [ts addObject:t]; }
        [o addObject:@{@"id": k, @"name": l[@"name"] ?: @"", @"items": ts, @"at": l[@"at"] ?: @0}];
    }
    [o sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) { return [a[@"at"] compare:b[@"at"]]; }];
    return o;
}
static void mnSaveLists(void) { [MNStore.shared save]; [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil]; }
static void mnToggleIn(NSString *lid, MNTitle *t) {
    NSMutableDictionary *l = [mnLists()[lid] mutableCopy]; if (!l) return;
    NSMutableDictionary *items = [l[@"items"] isKindOfClass:NSDictionary.class] ? [l[@"items"] mutableCopy] : [NSMutableDictionary dictionary];
    if (items[t.jwid]) [items removeObjectForKey:t.jwid];
    else { NSMutableDictionary *d = [t.dict mutableCopy]; d[@"added"] = @(NSDate.date.timeIntervalSince1970); items[t.jwid] = d; }
    l[@"items"] = items; mnLists()[lid] = l;
    mnSaveLists();
}
static void mnNewList(UIViewController *from, void (^done)(NSString *lid)) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"قائمة جديدة" message:@"مثلاً: أفلام العيد، أشوفها مع العيال" preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) { f.placeholder = @"اسم القائمة"; f.textAlignment = NSTextAlignmentRight; }];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"إنشاء" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *n = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!n.length) return;
        NSString *lid = [NSString stringWithFormat:@"l%.0f", NSDate.date.timeIntervalSince1970 * 1000];
        mnLists()[lid] = [@{@"name": n, @"at": @(NSDate.date.timeIntervalSince1970), @"items": @{}} mutableCopy];
        mnSaveLists();
        if (done) done(lid);
    }]];
    [from presentViewController:a animated:YES completion:nil];
}
void MNAddToCustomList(MNTitle *t, UIViewController *from, UIView *source) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"قوائمي الخاصة" message:t.title preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary *l in MNCustomLists()) {
        BOOL in = [[l[@"items"] valueForKey:@"jwid"] containsObject:t.jwid];
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@%@", in ? @"✓ " : @"", l[@"name"]] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            mnToggleIn(l[@"id"], t); [[UISelectionFeedbackGenerator new] selectionChanged];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"＋ قائمة جديدة…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        mnNewList(from, ^(NSString *lid) { mnToggleIn(lid, t); });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = source ?: from.view; a.popoverPresentationController.sourceRect = (source ?: from.view).bounds;
    [from presentViewController:a animated:YES completion:nil];
}

@interface MNCustomListsVC () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tv;
@property (nonatomic, strong) NSArray *lists;
@end
@implementation MNCustomListsVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"قوائمي الخاصة";
    self.view.backgroundColor = MNBg;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tv.backgroundColor = MNBg; self.tv.dataSource = self; self.tv.delegate = self;
    [self.view addSubview:self.tv];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"plus"] style:UIBarButtonItemStylePlain target:self action:@selector(add)];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:MNListChanged object:nil];
    [self reload];
}
- (void)reload { self.lists = MNCustomLists(); [self.tv reloadData]; }
- (void)add { mnNewList(self, nil); }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return MAX(1, self.lists.count); }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    c.backgroundColor = MNCard; c.textLabel.font = MNFont(16, UIFontWeightSemibold); c.detailTextLabel.textColor = MNDim;
    if (!self.lists.count) {
        c.textLabel.text = @"ما عندك قوائم بعد — اضغط ＋ فوق، أو اضغط مطوّلاً على أي ملصق واختر «أضف لقائمة خاصة»";
        c.textLabel.numberOfLines = 0; c.textLabel.textColor = MNDim; c.textLabel.font = MNFont(14, UIFontWeightRegular);
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        return c;
    }
    NSDictionary *l = self.lists[ip.row];
    c.textLabel.text = l[@"name"]; c.textLabel.textColor = MNText;
    c.detailTextLabel.text = MNCount([l[@"items"] count], @"title");
    c.imageView.image = [UIImage systemImageNamed:@"list.star"]; c.imageView.tintColor = MNAccent;
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (!self.lists.count) return;
    NSDictionary *l = self.lists[ip.row];
    MNGridVC *g = [[MNGridVC alloc] initWithItems:l[@"items"] title:l[@"name"]];
    g.emptyText = @"القائمة فاضية — اضغط مطوّلاً على أي ملصق واختر «أضف لقائمة خاصة».";
    [self.navigationController pushViewController:g animated:YES];
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tv trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (!self.lists.count) return nil;
    NSDictionary *l = self.lists[ip.row];
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"حذف" handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
        [mnLists() removeObjectForKey:l[@"id"]]; mnSaveLists(); done(YES);
    }];
    UIContextualAction *ren = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"تسمية" handler:^(UIContextualAction *a, UIView *v, void (^done)(BOOL)) {
        UIAlertController *al = [UIAlertController alertControllerWithTitle:@"اسم جديد" message:nil preferredStyle:UIAlertControllerStyleAlert];
        [al addTextFieldWithConfigurationHandler:^(UITextField *f) { f.text = l[@"name"]; f.textAlignment = NSTextAlignmentRight; }];
        [al addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
        [al addAction:[UIAlertAction actionWithTitle:@"حفظ" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            NSString *n = al.textFields.firstObject.text; if (!n.length) return;
            NSMutableDictionary *m = [mnLists()[l[@"id"]] mutableCopy]; m[@"name"] = n; mnLists()[l[@"id"]] = m; mnSaveLists();
        }]];
        [self presentViewController:al animated:YES completion:nil];
        done(YES);
    }];
    ren.backgroundColor = MNAccent;
    return [UISwipeActionsConfiguration configurationWithActions:@[del, ren]];
}
@end

#pragma mark - التقويم

@interface MNCalendarVC () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tv;
@property (nonatomic, strong) NSArray<NSArray *> *days;   // [عنوان اليوم، [{t, ep}]]
@end
@implementation MNCalendarVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"تقويم الحلقات";
    self.view.backgroundColor = MNBg;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tv = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tv.backgroundColor = MNBg; self.tv.dataSource = self; self.tv.delegate = self; self.tv.rowHeight = 76;
    [self.view addSubview:self.tv];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:MNListChanged object:nil];
    [self reload];
}
- (void)reload {
    MNStore *st = MNStore.shared;
    NSMutableDictionary *byDate = [NSMutableDictionary dictionary];
    NSMutableSet *done = [NSMutableSet set];
    for (MNTitle *t in [st list:NO]) {
        if (!t.isShow || [done containsObject:t.jwid]) continue;
        [done addObject:t.jwid];
        for (NSDictionary *e in [st episodesOf:t.jwid]) {
            NSInteger d = MNDaysUntil(e[@"date"]);
            if (d == NSNotFound || d < -1 || d > 60) continue;
            NSMutableArray *a = byDate[e[@"date"]] ?: [NSMutableArray array];
            [a addObject:@{@"t": t, @"ep": e}];
            byDate[e[@"date"]] = a;
        }
    }
    NSDateFormatter *in = [NSDateFormatter new]; in.dateFormat = @"yyyy-MM-dd"; in.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    NSDateFormatter *out = [NSDateFormatter new]; out.locale = [NSLocale localeWithLocaleIdentifier:@"ar@numbers=latn"]; out.dateFormat = @"EEEE d MMMM";
    NSMutableArray *days = [NSMutableArray array];
    for (NSString *k in [byDate.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSInteger d = MNDaysUntil(k);
        NSString *label = [out stringFromDate:[in dateFromString:k]] ?: k;
        if (d == 0) label = [@"اليوم · " stringByAppendingString:label];
        else if (d == 1) label = [@"بكرة · " stringByAppendingString:label];
        else if (d == -1) label = [@"أمس · " stringByAppendingString:label];
        [days addObject:@[label, byDate[k]]];
    }
    self.days = days;
    [self.tv reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return MAX(1, self.days.count); }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return self.days.count ? [self.days[s][1] count] : 1; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s { return self.days.count ? self.days[s][0] : nil; }
- (void)tableView:(UITableView *)tv willDisplayHeaderView:(UIView *)v forSection:(NSInteger)s {
    if ([v isKindOfClass:UITableViewHeaderFooterView.class]) { UITableViewHeaderFooterView *h = (id)v; h.textLabel.font = MNFont(15, UIFontWeightHeavy); h.textLabel.textColor = MNAccent; }
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    c.backgroundColor = MNCard;
    if (!self.days.count) {
        c.textLabel.text = @"ما فيه حلقات قادمة خلال الشهرين الجايين في مسلسلات قائمتك.";
        c.textLabel.numberOfLines = 0; c.textLabel.textColor = MNDim; c.textLabel.font = MNFont(14, UIFontWeightRegular);
        return c;
    }
    NSDictionary *it = self.days[ip.section][1][ip.row];
    MNTitle *t = it[@"t"]; NSDictionary *e = it[@"ep"];
    c.textLabel.text = t.title; c.textLabel.font = MNFont(16, UIFontWeightBold); c.textLabel.textColor = MNText;
    NSString *name = [e[@"title"] length] ? [@" — " stringByAppendingString:e[@"title"]] : @"";
    c.detailTextLabel.text = [NSString stringWithFormat:@"الموسم %@ · الحلقة %@%@", e[@"s"], e[@"n"], name];
    c.detailTextLabel.textColor = MNDim; c.detailTextLabel.font = MNFont(13, UIFontWeightRegular);
    c.imageView.image = [UIImage systemImageNamed:@"tv"]; c.imageView.tintColor = MNDim;
    if (t.poster) { c.imageView.image = [self blank]; c.imageView.layer.cornerRadius = 6; c.imageView.clipsToBounds = YES; MNImage(c.imageView, t.poster, 40); }
    BOOL seen = [MNStore.shared episodeSeen:e[@"id"]];
    if (seen) { UIImageView *ck = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill"]]; ck.tintColor = MNAccent; c.accessoryView = ck; }
    else c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return c;
}
- (UIImage *)blank {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(40, 60), NO, 0);
    [MNCard2 setFill]; UIRectFill(CGRectMake(0, 0, 40, 60));
    UIImage *i = UIGraphicsGetImageFromCurrentImageContext(); UIGraphicsEndImageContext(); return i;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (!self.days.count) return;
    MNTitle *t = self.days[ip.section][1][ip.row][@"t"];
    [self.navigationController pushViewController:[[MNDetailVC alloc] initWithTitle:t] animated:YES];
}
@end
