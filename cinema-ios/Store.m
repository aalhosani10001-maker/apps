#import "CN.h"

static NSArray *videoExts(void) {
    static NSArray *a; static dispatch_once_t o;
    dispatch_once(&o, ^{ a = @[@"mkv", @"mp4", @"m4v", @"mov", @"avi", @"wmv", @"flv", @"webm", @"ts", @"m2ts", @"mts", @"mpg", @"mpeg", @"vob", @"3gp", @"ogv", @"rmvb", @"rm", @"divx", @"asf", @"f4v", @"iso", @"m3u8", @"dv", @"mxf"]; });
    return a;
}

@implementation CNItem {
    NSURL *_scoped;
}
- (NSURL *)openURL {
    if (self.remoteURL) return [NSURL URLWithString:self.remoteURL];
    if (self.path) return [NSURL fileURLWithPath:[CNDocs() stringByAppendingPathComponent:self.path]];
    if (self.vault) return [NSURL fileURLWithPath:[CNVault() stringByAppendingPathComponent:self.vault]];
    if (self.bookmark) {
        BOOL stale = NO;
        NSURL *u = [NSURL URLByResolvingBookmarkData:self.bookmark options:0 relativeToURL:nil bookmarkDataIsStale:&stale error:nil];
        if (u && [u startAccessingSecurityScopedResource]) _scoped = u;
        return u;
    }
    return nil;
}
- (void)closeURL { [_scoped stopAccessingSecurityScopedResource]; _scoped = nil; }
- (NSDictionary *)meta { return [CNStore.shared stateFor:self][@"meta"]; }
- (NSString *)displayTitle {
    NSDictionary *m = self.meta;
    if (m[@"title"]) {
        if (m[@"season"]) return [NSString stringWithFormat:@"%@ · %@", m[@"title"], [NSString stringWithFormat:L(@"م%@ ح%@"), CNNum([m[@"season"] intValue], 0), CNNum([m[@"episode"] intValue], 0)]];
        return m[@"title"];
    }
    NSDictionary *p = [CNMeta parseName:self.name];
    return p[@"title"] ?: self.name;
}
- (NSString *)subtitleLine {
    NSDictionary *m = self.meta;
    NSMutableArray *a = [NSMutableArray array];
    if (m[@"year"]) [a addObject:CNNum([m[@"year"] intValue], 0)];
    if (m[@"epTitle"]) [a addObject:m[@"epTitle"]];
    if ([m[@"vote"] doubleValue] > 0) [a addObject:[NSString stringWithFormat:@"★ %@", CNNum([m[@"vote"] doubleValue], 1)]];
    return [a componentsJoinedByString:@" · "];
}
- (double)resume { return [[CNStore.shared stateFor:self][@"pos"] doubleValue]; }
- (double)duration { return [[CNStore.shared stateFor:self][@"dur"] doubleValue]; }
@end

@interface CNStore ()
@property (nonatomic, strong, readwrite) NSArray<CNItem *> *items;
@property (nonatomic, strong) NSMutableDictionary *state;    // key -> dict
@property (nonatomic, strong) NSMutableArray *externals;     // [{key,name,bookmark,added}] أو روابط
@property (nonatomic, strong) NSMutableDictionary *settings;
@property (nonatomic, strong) NSMutableArray *folderList;
@end

@implementation CNStore

+ (instancetype)shared { static CNStore *s; static dispatch_once_t o; dispatch_once(&o, ^{ s = [CNStore new]; }); return s; }

- (NSString *)statePath { return [CNSupport() stringByAppendingPathComponent:@"state.plist"]; }

- (instancetype)init {
    if ((self = [super init])) {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:self.statePath];
        self.state = [NSMutableDictionary dictionary];
        for (NSString *k in d[@"state"]) self.state[k] = [d[@"state"][k] mutableCopy];
        self.externals = [d[@"externals"] mutableCopy] ?: [NSMutableArray array];
        self.settings = [d[@"settings"] mutableCopy] ?: [NSMutableDictionary dictionary];
        self.folderList = [NSMutableArray array];
        for (NSDictionary *f in d[@"folders"]) [self.folderList addObject:[f mutableCopy]];
        self.items = @[];
    }
    return self;
}

- (void)save {
    @synchronized (self) {
        NSDictionary *d = @{@"state": self.state, @"externals": self.externals, @"settings": self.settings, @"folders": self.folderList};
        [d writeToFile:self.statePath atomically:YES];
    }
}

- (NSString *)setting:(NSString *)k { return self.settings[k]; }
- (void)setSetting:(NSString *)v key:(NSString *)k { if (v.length) self.settings[k] = v; else [self.settings removeObjectForKey:k]; [self save]; }

- (NSMutableDictionary *)stateFor:(CNItem *)item {
    @synchronized (self) {
        NSMutableDictionary *s = self.state[item.key];
        if (!s) { s = [NSMutableDictionary dictionary]; self.state[item.key] = s; }
        return s;
    }
}
- (void)setState:(id)value key:(NSString *)k item:(CNItem *)item {
    NSMutableDictionary *s = [self stateFor:item];
    @synchronized (self) { if (value) s[k] = value; else [s removeObjectForKey:k]; }
    [self save];
}

- (void)reload {
    NSMutableArray *out = [NSMutableArray array];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSDirectoryEnumerator *en = [fm enumeratorAtPath:CNDocs()];
    for (NSString *rel in en) {
        if ([rel hasPrefix:@"."] || [rel containsString:@"/."]) continue;
        if (![videoExts() containsObject:rel.pathExtension.lowercaseString]) continue;
        NSDictionary *at = [fm attributesOfItemAtPath:[CNDocs() stringByAppendingPathComponent:rel] error:nil];
        if (![at.fileType isEqualToString:NSFileTypeRegular]) continue;
        CNItem *i = [CNItem new];
        i.key = [@"doc:" stringByAppendingString:rel];
        i.path = rel; i.name = rel.lastPathComponent; i.size = at.fileSize; i.added = at.fileCreationDate ?: at.fileModificationDate;
        [out addObject:i];
    }
    for (NSDictionary *e in self.externals) {
        CNItem *i = [CNItem new];
        i.key = e[@"key"]; i.name = e[@"name"]; i.bookmark = e[@"bookmark"]; i.remoteURL = e[@"url"]; i.vault = e[@"vault"];
        i.added = e[@"added"]; i.size = [e[@"size"] doubleValue];
        [out addObject:i];
    }
    [out sortUsingComparator:^NSComparisonResult(CNItem *a, CNItem *b) {
        NSDate *la = [self stateFor:a][@"last"] ?: a.added, *lb = [self stateFor:b][@"last"] ?: b.added;
        return [lb compare:la];
    }];
    self.items = out;
    dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:CNLibraryChanged object:nil]; });
    [CNMeta.shared identifyAll];
}

- (void)importURLs:(NSArray<NSURL *> *)urls copy:(BOOL)copy { [self importURLs:urls copy:copy folder:nil]; }

- (void)importURLs:(NSArray<NSURL *> *)urls copy:(BOOL)copy folder:(NSString *)fid {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        for (NSURL *u in urls) {
            BOOL scoped = [u startAccessingSecurityScopedResource];
            NSString *ext = u.pathExtension.lowercaseString;
            BOOL isSub = [@[@"srt", @"ass", @"ssa", @"vtt", @"sub"] containsObject:ext];
            if (copy || isSub || [u.path hasPrefix:CNDocs()]) {
                if (![u.path hasPrefix:CNDocs()] || [u.path containsString:@"/Inbox/"] || (fid && !isSub)) {
                    // داخل مجلد خاص: الملف يذهب إلى الخزنة المخفية عن تطبيق الملفات
                    NSString *base = (fid && !isSub) ? CNVault() : CNDocs();
                    NSString *dest = [base stringByAppendingPathComponent:u.lastPathComponent];
                    int n = 2;
                    while ([NSFileManager.defaultManager fileExistsAtPath:dest]) dest = [base stringByAppendingPathComponent:[NSString stringWithFormat:@"%@ %d.%@", u.lastPathComponent.stringByDeletingPathExtension, n++, ext]];
                    NSError *e = nil;
                    BOOL temp = [u.path containsString:@"/Inbox/"] || [u.path containsString:@"/tmp/"] || [u.path containsString:@"-Inbox/"];
                    if (temp) [NSFileManager.defaultManager moveItemAtURL:u toURL:[NSURL fileURLWithPath:dest] error:&e];
                    else [NSFileManager.defaultManager copyItemAtURL:u toURL:[NSURL fileURLWithPath:dest] error:&e];
                    CNLog(@"import %@ %@ -> %@", temp ? @"move" : @"copy", u.lastPathComponent, e ? e.localizedDescription : @"ok");
                    if (!e && fid && !isSub) {
                        NSString *vn = dest.lastPathComponent, *key = [@"vault:" stringByAppendingString:vn];
                        NSNumber *sz = [[NSFileManager.defaultManager attributesOfItemAtPath:dest error:nil] objectForKey:NSFileSize] ?: @0;
                        @synchronized (self) {
                            [self.externals addObject:@{@"key": key, @"name": vn, @"vault": vn, @"added": NSDate.date, @"size": sz}];
                            self.state[key] = [NSMutableDictionary dictionaryWithObject:fid forKey:@"folder"];
                        }
                    }
                }
            } else {
                NSError *be = nil;
                NSData *bm = [u bookmarkDataWithOptions:0 includingResourceValuesForKeys:nil relativeToURL:nil error:&be];
                CNLog(@"import link %@ scoped=%d bookmark=%@", u.lastPathComponent, scoped, bm ? @"ok" : be.localizedDescription);
                if (bm) {
                    NSNumber *sz = nil; [u getResourceValue:&sz forKey:NSURLFileSizeKey error:nil];
                    @synchronized (self) {
                        NSString *key = [@"bm:" stringByAppendingString:NSUUID.UUID.UUIDString];
                        [self.externals addObject:@{@"key": key, @"name": u.lastPathComponent, @"bookmark": bm, @"added": NSDate.date, @"size": sz ?: @0}];
                        if (fid) self.state[key] = [NSMutableDictionary dictionaryWithObject:fid forKey:@"folder"];
                    }
                }
            }
            if (scoped) [u stopAccessingSecurityScopedResource];
        }
        [self save];
        [self reload];
    });
}

- (void)addRemote:(NSString *)url {
    NSURL *u = [NSURL URLWithString:url];
    if (!u.scheme) return;
    NSString *name = u.lastPathComponent.length > 1 ? u.lastPathComponent.stringByRemovingPercentEncoding : u.host;
    @synchronized (self) { [self.externals addObject:@{@"key": [@"url:" stringByAppendingString:url], @"name": name ?: url, @"url": url, @"added": NSDate.date}]; }
    [self save];
    [self reload];
}

- (void)removeItem:(CNItem *)item deleteFile:(BOOL)del {
    if (item.path && del) [NSFileManager.defaultManager removeItemAtPath:[CNDocs() stringByAppendingPathComponent:item.path] error:nil];
    if (item.vault && del) [NSFileManager.defaultManager removeItemAtPath:[CNVault() stringByAppendingPathComponent:item.vault] error:nil];
    @synchronized (self) {
        NSMutableArray *keep = [NSMutableArray array];
        for (NSDictionary *e in self.externals) if (![e[@"key"] isEqualToString:item.key]) [keep addObject:e];
        self.externals = keep;
        [self.state removeObjectForKey:item.key];
    }
    [NSFileManager.defaultManager removeItemAtPath:[self subsDirFor:item] error:nil];
    [self save];
    [self reload];
}

- (NSString *)subsDirFor:(CNItem *)item {
    NSString *p = [[CNSupport() stringByAppendingPathComponent:@"subs"] stringByAppendingPathComponent:CNMD5(item.key)];
    [NSFileManager.defaultManager createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil];
    return p;
}

- (NSArray<NSString *> *)subtitlesFor:(CNItem *)item {
    NSMutableArray *out = [NSMutableArray array];
    NSArray *subExt = @[@"srt", @"ass", @"ssa", @"vtt", @"sub"];
    NSString *dir = [self subsDirFor:item];
    for (NSString *f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil])
        if ([subExt containsObject:f.pathExtension.lowercaseString]) [out addObject:[dir stringByAppendingPathComponent:f]];
    // ترجمة بنفس اسم الفيلم بجانبه
    if (item.path) {
        NSString *full = [CNDocs() stringByAppendingPathComponent:item.path];
        NSString *folder = full.stringByDeletingLastPathComponent, *stem = full.lastPathComponent.stringByDeletingPathExtension.lowercaseString;
        for (NSString *f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil])
            if ([subExt containsObject:f.pathExtension.lowercaseString] && [f.lowercaseString hasPrefix:stem]) [out addObject:[folder stringByAppendingPathComponent:f]];
    }
    return out;
}


#pragma mark - المجلدات الخاصة

- (NSArray<NSDictionary *> *)folders { @synchronized (self) { return [self.folderList copy]; } }

- (NSString *)addFolder:(NSString *)name {
    NSString *fid = NSUUID.UUID.UUIDString;
    @synchronized (self) { [self.folderList addObject:[@{@"id": fid, @"name": name.length ? name : L(@"مجلد جديد"), @"locked": @NO} mutableCopy]]; }
    [self save];
    dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:CNLibraryChanged object:nil]; });
    return fid;
}

- (NSDictionary *)folderWithID:(NSString *)fid {
    @synchronized (self) { for (NSDictionary *f in self.folderList) if ([f[@"id"] isEqualToString:fid]) return [f copy]; }
    return nil;
}

- (void)updateFolder:(NSString *)fid name:(NSString *)name locked:(NSNumber *)locked {
    @synchronized (self) {
        for (NSMutableDictionary *f in self.folderList) if ([f[@"id"] isEqualToString:fid]) {
            if (name.length) f[@"name"] = name;
            if (locked) f[@"locked"] = locked;
        }
    }
    [self save];
    dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:CNLibraryChanged object:nil]; });
}

- (void)removeFolder:(NSString *)fid {
    for (CNItem *i in [self itemsInFolder:fid]) [self moveItem:i toFolder:nil];
    @synchronized (self) {
        NSMutableArray *keep = [NSMutableArray array];
        for (NSDictionary *f in self.folderList) if (![f[@"id"] isEqualToString:fid]) [keep addObject:f];
        self.folderList = keep;
    }
    [self save];
    [self reload];
}

- (NSString *)folderOf:(CNItem *)item {
    NSString *fid = [self stateFor:item][@"folder"];
    return fid && [self folderWithID:fid] ? fid : nil;
}

- (NSArray<CNItem *> *)itemsInFolder:(NSString *)fid {
    NSMutableArray *a = [NSMutableArray array];
    for (CNItem *i in self.items) if ([[self folderOf:i] isEqualToString:fid]) [a addObject:i];
    return a;
}

static NSString *CNUniquePath(NSString *dir, NSString *name) {
    NSString *dest = [dir stringByAppendingPathComponent:name];
    int n = 2;
    while ([NSFileManager.defaultManager fileExistsAtPath:dest]) dest = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@ %d.%@", name.stringByDeletingPathExtension, n++, name.pathExtension]];
    return dest;
}

// ينقل حالة الفيلم (التقدم، المعلومات، الترجمات) من مفتاح قديم إلى جديد
- (void)migrateKey:(NSString *)old to:(NSString *)new {
    @synchronized (self) {
        if (self.state[old]) { self.state[new] = self.state[old]; [self.state removeObjectForKey:old]; }
    }
    NSString *subs = [CNSupport() stringByAppendingPathComponent:@"subs"];
    [NSFileManager.defaultManager moveItemAtPath:[subs stringByAppendingPathComponent:CNMD5(old)] toPath:[subs stringByAppendingPathComponent:CNMD5(new)] error:nil];
}

- (void)moveItem:(CNItem *)item toFolder:(NSString *)fid {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSError *e = nil;
    if (fid && item.path) {
        // من مكتبة الملفات إلى الخزنة المخفية
        NSString *dest = CNUniquePath(CNVault(), item.path.lastPathComponent);
        if (![fm moveItemAtPath:[CNDocs() stringByAppendingPathComponent:item.path] toPath:dest error:&e]) { CNLog(@"vault move failed: %@", e.localizedDescription); return; }
        NSString *vn = dest.lastPathComponent, *key = [@"vault:" stringByAppendingString:vn];
        [self migrateKey:item.key to:key];
        @synchronized (self) { [self.externals addObject:@{@"key": key, @"name": vn, @"vault": vn, @"added": item.added ?: NSDate.date, @"size": @(item.size)}]; }
        [self stateForKey:key][@"folder"] = fid;
    } else if (!fid && item.vault) {
        // من الخزنة إلى مكتبة الملفات
        NSString *dest = CNUniquePath(CNDocs(), item.vault);
        if (![fm moveItemAtPath:[CNVault() stringByAppendingPathComponent:item.vault] toPath:dest error:&e]) { CNLog(@"unvault move failed: %@", e.localizedDescription); return; }
        NSString *key = [@"doc:" stringByAppendingString:dest.lastPathComponent];
        @synchronized (self) {
            NSMutableArray *keep = [NSMutableArray array];
            for (NSDictionary *x in self.externals) if (![x[@"key"] isEqualToString:item.key]) [keep addObject:x];
            self.externals = keep;
        }
        [self migrateKey:item.key to:key];
        [[self stateForKey:key] removeObjectForKey:@"folder"];
    } else {
        NSMutableDictionary *st = [self stateFor:item];
        @synchronized (self) { if (fid) st[@"folder"] = fid; else [st removeObjectForKey:@"folder"]; }
    }
    [self save];
    [self reload];
}

- (NSMutableDictionary *)stateForKey:(NSString *)key {
    @synchronized (self) {
        NSMutableDictionary *s = self.state[key];
        if (!s) { s = [NSMutableDictionary dictionary]; self.state[key] = s; }
        return s;
    }
}
@end
