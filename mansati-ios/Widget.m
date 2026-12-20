#import "MN.h"
#import <Security/Security.h>
#import <UIKit/UIKit.h>

// 3.9: الودجت — التطبيق يكتب لقطة «مسلسلاتي» في مجلد مشترك، والودجت يقرأها
// وعلامات «شاهدت» من الودجت تُكتب في pending.json ويطبّقها التطبيق عند فتحه
static NSString *const kGroup = @"group.com.abdelaziz.mansati";

// بعد التوقيع الخارجي قد تتغير معرّفات المجموعة: نقرأ المسموح من ملف التوقيع ونستعمل كل القنوات
static NSDictionary *profileEnt(void) {
    static NSDictionary *e; static dispatch_once_t o;
    dispatch_once(&o, ^{
        NSData *raw = [NSData dataWithContentsOfURL:[NSBundle.mainBundle.bundleURL URLByAppendingPathComponent:@"embedded.mobileprovision"]];
        NSRange a = raw ? [raw rangeOfData:[@"<?xml" dataUsingEncoding:NSUTF8StringEncoding] options:0 range:NSMakeRange(0, raw.length)] : NSMakeRange(NSNotFound, 0);
        if (a.location == NSNotFound) { e = @{}; return; }
        NSRange b = [raw rangeOfData:[@"</plist>" dataUsingEncoding:NSUTF8StringEncoding] options:0 range:NSMakeRange(a.location, raw.length - a.location)];
        if (b.location == NSNotFound) { e = @{}; return; }
        NSDictionary *p = [NSPropertyListSerialization propertyListWithData:[raw subdataWithRange:NSMakeRange(a.location, NSMaxRange(b) - a.location)] options:0 format:nil error:nil];
        e = [p[@"Entitlements"] isKindOfClass:NSDictionary.class] ? p[@"Entitlements"] : @{};
    });
    return e;
}
static NSArray<NSURL *> *folders(void) {
    NSMutableOrderedSet *ids = [NSMutableOrderedSet orderedSetWithObject:kGroup];
    for (id g in profileEnt()[@"com.apple.security.application-groups"] ?: @[]) if ([g isKindOfClass:NSString.class]) [ids addObject:g];
    NSArray *sorted = [ids.array sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *g in sorted) { NSURL *u = [NSFileManager.defaultManager containerURLForSecurityApplicationGroupIdentifier:g]; if (u) [out addObject:u]; }
    return out;
}
static NSArray<NSString *> *keyGroups(void) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *g in profileEnt()[@"keychain-access-groups"] ?: @[]) {
        if (![g isKindOfClass:NSString.class] || [g isEqualToString:@"com.apple.token"]) continue;
        [out addObject:[g hasSuffix:@"*"] ? [[g substringToIndex:g.length - 1] stringByAppendingString:@"mansati"] : g];
    }
    return out;
}
static NSDictionary *kq(NSString *name, NSString *g) {
    return @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword, (__bridge id)kSecAttrService: @"mansati", (__bridge id)kSecAttrAccount: name, (__bridge id)kSecAttrAccessGroup: g};
}
static void writeAll(NSString *name, NSData *data) {
    for (NSURL *f in folders()) [data writeToURL:[f URLByAppendingPathComponent:[NSString stringWithFormat:@"mansati-%@.json", name]] atomically:YES];
    for (NSString *g in keyGroups()) {
        NSDictionary *q = kq(name, g);
        if (SecItemUpdate((__bridge CFDictionaryRef)q, (__bridge CFDictionaryRef)@{(__bridge id)kSecValueData: data}) == errSecItemNotFound) {
            NSMutableDictionary *add = [q mutableCopy]; add[(__bridge id)kSecValueData] = data; add[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlock;
            SecItemAdd((__bridge CFDictionaryRef)add, NULL);
        }
    }
}
static NSArray<NSData *> *readAll(NSString *name) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSURL *f in folders()) { NSData *d = [NSData dataWithContentsOfURL:[f URLByAppendingPathComponent:[NSString stringWithFormat:@"mansati-%@.json", name]]]; if (d) [out addObject:d]; }
    for (NSString *g in keyGroups()) {
        NSMutableDictionary *q = [kq(name, g) mutableCopy]; q[(__bridge id)kSecReturnData] = @YES; q[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
        CFTypeRef r = NULL;
        if (SecItemCopyMatching((__bridge CFDictionaryRef)q, &r) == errSecSuccess && r) [out addObject:(__bridge_transfer NSData *)r];
    }
    return out;
}
static void removeAll(NSString *name) {
    for (NSURL *f in folders()) [NSFileManager.defaultManager removeItemAtURL:[f URLByAppendingPathComponent:[NSString stringWithFormat:@"mansati-%@.json", name]] error:nil];
    for (NSString *g in keyGroups()) SecItemDelete((__bridge CFDictionaryRef)kq(name, g));
}

// 3.9.2: قناة السحابة — لا تحتاج أي صلاحيات توقيع. مستند باسم معرّف الجهاز للمطوّر (نفسه للتطبيق والودجت)
static NSDictionary *fbCfg(void) {
    static NSDictionary *c; static dispatch_once_t o;
    dispatch_once(&o, ^{ c = [NSDictionary dictionaryWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"GoogleService-Info" ofType:@"plist"]] ?: @{}; });
    return c;
}
static NSString *cloudURL(NSString *suffix) {
    NSString *k = fbCfg()[@"API_KEY"], *p = fbCfg()[@"PROJECT_ID"], *v = UIDevice.currentDevice.identifierForVendor.UUIDString.lowercaseString;
    if (!k.length || !p.length || !v.length) return nil;
    return [NSString stringWithFormat:@"https://firestore.googleapis.com/v1/projects/%@/databases/(default)/documents/widgets/w-%@%@?key=%@", p, v, suffix, k];
}
static void cloudPut(NSString *suffix, NSString *json) {
    NSString *u = cloudURL(suffix); if (!u) return;
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:u]];
    r.HTTPMethod = @"PATCH"; [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    r.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{@"fields": @{@"json": @{@"stringValue": json}, @"t": @{@"doubleValue": @(NSDate.date.timeIntervalSince1970)}}} options:0 error:nil];
    [[NSURLSession.sharedSession dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *res, NSError *e) {
        NSInteger code = [(NSHTTPURLResponse *)res statusCode];
        [NSUserDefaults.standardUserDefaults setObject:[NSString stringWithFormat:@"%ld", (long)(e ? -1 : code)] forKey:@"mn_wcloud"];
    }] resume];
}
static void cloudGet(NSString *suffix, void (^done)(NSString *json)) {
    NSString *u = cloudURL(suffix); if (!u) { done(nil); return; }
    [[NSURLSession.sharedSession dataTaskWithURL:[NSURL URLWithString:u] completionHandler:^(NSData *d, NSURLResponse *res, NSError *e) {
        NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        NSString *s = [j isKindOfClass:NSDictionary.class] ? j[@"fields"][@"json"][@"stringValue"] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ done([s isKindOfClass:NSString.class] ? s : nil); });
    }] resume];
}

NSString *MNWidgetChannels(void) {
    NSString *c = [NSUserDefaults.standardUserDefaults stringForKey:@"mn_wcloud"];
    return [NSString stringWithFormat:@"مجلدات %lu، مفاتيح %lu، سحابة %@، أُرسل %ld مسلسل", (unsigned long)folders().count, (unsigned long)keyGroups().count, [c isEqualToString:@"200"] ? @"تعمل" : c ? [@"رمز " stringByAppendingString:c] : @"لم تبدأ", (long)[NSUserDefaults.standardUserDefaults integerForKey:@"mn_wsent"]];
}
static NSString *code(NSDictionary *e) { return e ? [NSString stringWithFormat:@"م%@ · ح%@", e[@"s"], e[@"n"]] : @""; }
static NSDictionary *item(MNTitle *t, BOOL withEps) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"id"] = t.jwid ?: @""; d[@"title"] = t.title ?: @"";
    if (t.poster) d[@"poster"] = t.poster;
    if (t.badge) d[@"badge"] = t.badgeDay ? [NSString stringWithFormat:@"%@ · %@", t.badgeDay == 1 ? @"نزلت اليوم" : @"نزلت أمس", t.badge] : t.badge;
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
    [NSUserDefaults.standardUserDefaults setInteger:m.count forKey:@"mn_wsent"];
    if (data) { writeAll(@"widget", data); cloudPut(@"", [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]); }
}

// تطبيق ما علّمته من الودجت
static void applyMarks(NSArray *arr) {
    MNStore *st = MNStore.shared;
    BOOL any = NO;
    for (NSDictionary *p in arr) {
        if (![p isKindOfClass:NSDictionary.class] || ![p[@"ep"] isKindOfClass:NSString.class]) continue;
        NSString *sid = p[@"show"];
        MNTitle *show = nil;
        for (MNTitle *x in [[st list:NO] arrayByAddingObjectsFromArray:[st list:YES]]) if ([x.jwid isEqualToString:sid]) { show = x; break; }
        if (!show && [sid isKindOfClass:NSString.class]) { show = [MNTitle new]; show.jwid = sid; show.kind = @"SHOW"; }
        if (show && ![st episodeSeen:p[@"ep"]]) { [st setEpisode:p[@"ep"] seen:YES show:show]; any = YES; }
    }
    if (any) [NSNotificationCenter.defaultCenter postNotificationName:MNListChanged object:nil];
}
void MNWidgetApplyPending(void) {
    NSMutableArray *arr = [NSMutableArray array];
    for (NSData *d in readAll(@"pending")) {
        NSArray *a = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if ([a isKindOfClass:NSArray.class]) [arr addObjectsFromArray:a];
    }
    if (arr.count) { removeAll(@"pending"); applyMarks(arr); }
    cloudGet(@"-p", ^(NSString *json) {
        NSArray *a = json ? [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil] : nil;
        if (![a isKindOfClass:NSArray.class] || !a.count) return;
        cloudPut(@"-p", @"[]");
        applyMarks(a);
    });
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
