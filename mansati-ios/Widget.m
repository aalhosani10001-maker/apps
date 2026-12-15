#import "MN.h"

// 3.9: الودجت — التطبيق يكتب لقطة «مسلسلاتي» في مجلد مشترك، والودجت يقرأها
// وعلامات «شاهدت» من الودجت تُكتب في pending.json ويطبّقها التطبيق عند فتحه
static NSString *const kGroup = @"group.com.abdelaziz.mansati";

static NSURL *groupDir(void) { return [NSFileManager.defaultManager containerURLForSecurityApplicationGroupIdentifier:kGroup]; }
static NSString *code(NSDictionary *e) { return e ? [NSString stringWithFormat:@"م%@ · ح%@", e[@"s"], e[@"n"]] : @""; }
static NSDictionary *item(MNTitle *t, BOOL withEps) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"id"] = t.jwid ?: @""; d[@"title"] = t.title ?: @"";
    if (t.poster) d[@"poster"] = t.poster;
    if (t.badge) d[@"badge"] = t.badge;
    if (t.note) d[@"note"] = t.note;
    d[@"soon"] = @(t.badgeSoon);
    if (withEps) {
        MNStore *st = MNStore.shared;
        NSMutableArray *u = [NSMutableArray array];
        for (NSDictionary *e in [st episodesOf:t.jwid]) {
            NSInteger dd = MNDaysUntil(e[@"date"]);
            if (dd == NSNotFound || dd > 0 || [st episodeSeen:e[@"id"]]) continue;
            [u addObject:@{@"id": e[@"id"], @"code": code(e)}];
            if (u.count >= 30) break;
        }
        d[@"unseen"] = u;
    }
    return d;
}

void MNWidgetSave(void) {
    NSURL *dir = groupDir();
    if (!dir) return;
    NSArray *mine = @[], *soon = @[];
    for (NSDictionary *s in MNFollowSections()) {
        if ([s[@"key"] isEqualToString:@"mine"]) mine = s[@"items"];
        if ([s[@"key"] isEqualToString:@"soon"]) soon = s[@"items"];
    }
    NSMutableArray *m = [NSMutableArray array], *so = [NSMutableArray array];
    for (MNTitle *t in mine) { [m addObject:item(t, YES)]; if (m.count >= 8) break; }
    for (MNTitle *t in soon) { [so addObject:item(t, NO)]; if (so.count >= 6) break; }
    NSDictionary *snap = @{@"updated": @(NSDate.date.timeIntervalSince1970), @"mine": m, @"soon": so};
    NSData *data = [NSJSONSerialization dataWithJSONObject:snap options:0 error:nil];
    [data writeToURL:[dir URLByAppendingPathComponent:@"widget.json"] atomically:YES];
}

// تطبيق ما علّمته من الودجت
void MNWidgetApplyPending(void) {
    NSURL *dir = groupDir();
    if (!dir) return;
    NSURL *f = [dir URLByAppendingPathComponent:@"pending.json"];
    NSData *data = [NSData dataWithContentsOfURL:f];
    if (!data) return;
    [NSFileManager.defaultManager removeItemAtURL:f error:nil];
    NSArray *arr = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![arr isKindOfClass:NSArray.class]) return;
    MNStore *st = MNStore.shared;
    for (NSDictionary *p in arr) {
        if (![p isKindOfClass:NSDictionary.class] || ![p[@"ep"] isKindOfClass:NSString.class]) continue;
        NSString *sid = p[@"show"];
        MNTitle *show = nil;
        for (MNTitle *x in [[st list:NO] arrayByAddingObjectsFromArray:[st list:YES]]) if ([x.jwid isEqualToString:sid]) { show = x; break; }
        if (!show && [sid isKindOfClass:NSString.class]) { show = [MNTitle new]; show.jwid = sid; show.kind = @"SHOW"; }
        if (show && ![st episodeSeen:p[@"ep"]]) [st setEpisode:p[@"ep"] seen:YES show:show];
    }
    [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
}

// تحديث اللقطة بعد أي تغيير (مع تأخير بسيط حتى لا تتكرر الكتابة)
void MNWidgetStart(void) {
    static id obs;
    if (obs) return;
    obs = [NSNotificationCenter.defaultCenter addObserverForName:MNListChanged object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        static NSInteger gen = 0; NSInteger g = ++gen;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (g == gen) MNWidgetSave(); });
    }];
    MNWidgetApplyPending();
    MNWidgetSave();
}
