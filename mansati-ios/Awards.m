#import "MN.h"

// 3.6: الأعمال الفائزة بالجوائز — قائمة أسبوعية من ويكي بيانات (بيانات مفتوحة) يبنيها مستودع الويب العام
static NSString *const kAwardsURL = @"https://raw.githubusercontent.com/aalhosani10001-maker/WEB/awards/awards.json";

@interface MNAwards ()
@property (nonatomic, strong) NSArray<NSDictionary *> *groups;   // {k, n}
@property (nonatomic, strong) NSArray<NSString *> *cats;
@property (nonatomic, strong) NSArray<NSArray *> *rows;          // [id, group, year, cat]
@property (nonatomic) BOOL loading;
@end

@implementation MNAwards
+ (instancetype)shared { static MNAwards *a; static dispatch_once_t o; dispatch_once(&o, ^{ a = [MNAwards new]; }); return a; }
- (BOOL)ready { return self.rows.count > 0; }
- (void)load {
    if (self.loading) return;
    self.loading = YES;
    [MNNet.shared get:kAwardsURL maxAge:3 * 86400 low:YES done:^(id j, NSString *err) {
        self.loading = NO;
        if (![j isKindOfClass:NSDictionary.class] || ![j[@"rows"] isKindOfClass:NSArray.class]) return;
        NSMutableArray *rows = [NSMutableArray array];
        for (NSArray *r in j[@"rows"]) if ([r isKindOfClass:NSArray.class] && r.count >= 4 && [r[0] isKindOfClass:NSString.class]) [rows addObject:r];
        self.groups = [j[@"groups"] isKindOfClass:NSArray.class] ? j[@"groups"] : @[];
        self.cats = [j[@"cats"] isKindOfClass:NSArray.class] ? j[@"cats"] : @[];
        self.rows = rows;
        [NSNotificationCenter.defaultCenter postNotificationName:MNAwardsReady object:nil];
    }];
}
- (NSString *)groupName:(NSInteger)g { return g >= 0 && g < (NSInteger)self.groups.count ? (self.groups[g][@"n"] ?: @"") : @""; }
- (NSArray<NSNumber *> *)years:(NSInteger)type group:(NSInteger)g {
    NSMutableSet *s = [NSMutableSet set];
    for (NSArray *r in self.rows) {
        if (g >= 0 && [r[1] integerValue] != g) continue;
        if (type == 1 && ![r[0] hasPrefix:@"m:"]) continue;
        if (type == 2 && ![r[0] hasPrefix:@"s:"]) continue;
        if ([r[2] integerValue] > 0) [s addObject:r[2]];
    }
    return [s.allObjects sortedArrayUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) { return [b compare:a]; }];
}
- (NSArray<NSNumber *> *)groupsFor:(NSInteger)type {
    NSMutableSet *s = [NSMutableSet set];
    for (NSArray *r in self.rows) {
        if (type == 1 && ![r[0] hasPrefix:@"m:"]) continue;
        if (type == 2 && ![r[0] hasPrefix:@"s:"]) continue;
        [s addObject:r[1]];
    }
    return [s.allObjects sortedArrayUsingSelector:@selector(compare:)];
}
// كل عمل مرة واحدة، الأحدث أولاً، مع سطر «أفضل فيلم · الأوسكار 2026»
- (NSArray<MNTitle *> *)titles:(NSInteger)type group:(NSInteger)g year:(NSInteger)year {
    NSMutableDictionary *best = [NSMutableDictionary dictionary], *wins = [NSMutableDictionary dictionary];
    for (NSArray *r in self.rows) {
        NSString *tid = r[0];
        if (type == 1 && ![tid hasPrefix:@"m:"]) continue;
        if (type == 2 && ![tid hasPrefix:@"s:"]) continue;
        NSInteger gi = [r[1] integerValue], y = [r[2] integerValue];
        if (g >= 0 && gi != g) continue;
        if (year > 0 && y != year) continue;
        wins[tid] = @([wins[tid] integerValue] + 1);
        NSArray *b = best[tid];
        if (!b || y > [b[2] integerValue] || (y == [b[2] integerValue] && gi < [b[1] integerValue])) best[tid] = r;
    }
    NSArray *ids = [best.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSInteger ya = [best[a][2] integerValue], yb = [best[b][2] integerValue];
        if (ya != yb) return ya > yb ? NSOrderedAscending : NSOrderedDescending;
        NSInteger wa = [wins[a] integerValue], wb = [wins[b] integerValue];
        if (wa != wb) return wa > wb ? NSOrderedAscending : NSOrderedDescending;
        return [a compare:b];
    }];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *tid in ids) {
        NSArray *r = best[tid];
        MNTitle *t = [MNTitle new];
        t.jwid = tid; t.kind = [tid hasPrefix:@"s:"] ? @"SHOW" : @"MOVIE"; t.title = @"";
        NSInteger ci = [r[3] integerValue], y = [r[2] integerValue], n = [wins[tid] integerValue];
        NSString *cat = ci >= 0 && ci < (NSInteger)self.cats.count ? self.cats[ci] : @"";
        NSString *where = y ? [NSString stringWithFormat:@"%@ %ld", [self groupName:[r[1] integerValue]], (long)y] : [self groupName:[r[1] integerValue]];
        if (n > 1) t.note = [NSString stringWithFormat:@"%ld جوائز · %@", (long)n, where];
        else t.note = cat.length ? [NSString stringWithFormat:@"%@ · %@", cat, where] : where;
        [out addObject:t];
    }
    return out;
}
@end

#pragma mark - صفحة الفائزين

@interface MNGridVC (Priv) <UICollectionViewDataSource> @end

@interface MNAwardsVC ()
@property (nonatomic) NSInteger type, group, year;
@property (nonatomic, strong) NSArray<MNTitle *> *all;
@property (nonatomic, strong) NSMutableIndexSet *asked;
@end

@implementation MNAwardsVC
- (instancetype)initWithType:(NSInteger)type {
    if ((self = [super initWithItems:@[] title:@"الفائزون بالجوائز"])) { _type = type; _group = -1; _year = 0; _asked = [NSMutableIndexSet indexSet]; }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.emptyText = @"جاري تحميل قائمة الفائزين…";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"تصفية" style:UIBarButtonItemStylePlain target:self action:@selector(filter:)];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:MNAwardsReady object:nil];
    if (!MNAwards.shared.ready) [MNAwards.shared load];
    [self refresh];
}
- (NSString *)summary {
    MNAwards *a = MNAwards.shared;
    NSString *g = self.group >= 0 ? [a groupName:self.group] : @"كل الجوائز";
    NSString *y = self.year ? [NSString stringWithFormat:@"%ld", (long)self.year] : @"كل السنوات";
    NSString *k = self.type == 1 ? @"أفلام" : self.type == 2 ? @"مسلسلات" : @"أفلام ومسلسلات";
    return [NSString stringWithFormat:@"%@ · %@ · %@", k, g, y];
}
- (void)refresh {
    if (!MNAwards.shared.ready) return;
    self.all = [MNAwards.shared titles:self.type group:self.group year:self.year];
    [self.asked removeAllIndexes];
    self.navigationItem.prompt = [NSString stringWithFormat:@"%@ — %ld", self.summary, (long)self.all.count];
    self.emptyText = @"لا يوجد فائزون بهذا الاختيار.\nجرّب جائزة أو سنة ثانية.";
    [self setItems:self.all];
    [self fetchAround:0];
}
// نكمل بيانات الأعمال (الاسم والملصق والتقييم والمنصات) دفعة دفعة أثناء التمرير
- (void)fetchAround:(NSInteger)i {
    NSInteger start = (i / 30) * 30;
    if (start >= (NSInteger)self.all.count || [self.asked containsIndex:start]) return;
    [self.asked addIndex:start];
    NSArray *chunk = [self.all subarrayWithRange:NSMakeRange(start, MIN(30, (NSInteger)self.all.count - start))];
    [MNAPI.shared enrich:chunk low:NO done:^{ [NSNotificationCenter.defaultCenter postNotificationName:MNTitlesEnriched object:nil]; }];
}
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    UICollectionViewCell *c = [super collectionView:cv cellForItemAtIndexPath:ip];
    [self fetchAround:ip.item];
    [self fetchAround:ip.item + 30];
    return c;
}
- (void)present:(UIAlertController *)a from:(id)src {
    if ([src isKindOfClass:UIBarButtonItem.class]) a.popoverPresentationController.barButtonItem = src;
    else { a.popoverPresentationController.sourceView = self.view; a.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width - 40, 60, 1, 1); }
    [self presentViewController:a animated:YES completion:nil];
}
- (void)filter:(id)src {
    if (!MNAwards.shared.ready) { [MNAwards.shared load]; return; }
    MNAwards *aw = MNAwards.shared;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"تصفية الفائزين" message:self.summary preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:[@"الجائزة: " stringByAppendingString:self.group >= 0 ? [aw groupName:self.group] : @"الكل"] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self pickGroup:src]; }]];
    [a addAction:[UIAlertAction actionWithTitle:[@"السنة: " stringByAppendingString:self.year ? [NSString stringWithFormat:@"%ld", (long)self.year] : @"الكل"] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self pickYear:src]; }]];
    NSArray *types = @[@"أفلام ومسلسلات", @"أفلام فقط", @"مسلسلات فقط"];
    [a addAction:[UIAlertAction actionWithTitle:[@"النوع: " stringByAppendingString:types[self.type]] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [self pickType:src]; }]];
    if (self.group >= 0 || self.year) [a addAction:[UIAlertAction actionWithTitle:@"إلغاء التصفية" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { self.group = -1; self.year = 0; [self refresh]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إغلاق" style:UIAlertActionStyleCancel handler:nil]];
    [self present:a from:src];
}
- (void)pickGroup:(id)src {
    MNAwards *aw = MNAwards.shared;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"اختر الجائزة" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"كل الجوائز" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { self.group = -1; [self refresh]; }]];
    for (NSNumber *g in [aw groupsFor:self.type]) [a addAction:[UIAlertAction actionWithTitle:[aw groupName:g.integerValue] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        self.group = g.integerValue;
        if (self.year && ![[aw years:self.type group:self.group] containsObject:@(self.year)]) self.year = 0;
        [self refresh];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [self present:a from:src];
}
- (void)pickYear:(id)src {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"اختر السنة" message:@"سنة حفل توزيع الجوائز" preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"كل السنوات" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { self.year = 0; [self refresh]; }]];
    for (NSNumber *y in [MNAwards.shared years:self.type group:self.group]) [a addAction:[UIAlertAction actionWithTitle:y.stringValue style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { self.year = y.integerValue; [self refresh]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [self present:a from:src];
}
- (void)pickType:(id)src {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"النوع" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *types = @[@"أفلام ومسلسلات", @"أفلام فقط", @"مسلسلات فقط"];
    for (NSInteger i = 0; i < 3; i++) [a addAction:[UIAlertAction actionWithTitle:types[i] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        self.type = i;
        if (self.group >= 0 && ![[MNAwards.shared groupsFor:i] containsObject:@(self.group)]) self.group = -1;
        [self refresh];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [self present:a from:src];
}
@end
