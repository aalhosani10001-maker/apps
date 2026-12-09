// تقييمات آي إم دي بي من ملفها الرسمي اليومي (للاستخدام الشخصي): يُحمّل مرة يومياً ويُحفظ على الجهاز
// ويُقرأ منه فوراً بدون إنترنت. الصيغة على الجهاز: أزواج (رقم العمل، عدد الأصوات×256 + التقييم×10) مرتبة
#import "MN.h"
#import <zlib.h>

static NSData *gRatings;
static BOOL gBusy;

static NSString *ratingsPath(void) {
    NSString *d = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"imdb"];
    [NSFileManager.defaultManager createDirectoryAtPath:d withIntermediateDirectories:YES attributes:nil error:nil];
    return [d stringByAppendingPathComponent:@"ratings.bin"];
}
static int cmp64(const void *a, const void *b) { uint64_t x = *(const uint64_t *)a, y = *(const uint64_t *)b; return x < y ? -1 : x > y; }

@implementation MNRatings
+ (void)load {
    NSData *d = [NSData dataWithContentsOfFile:ratingsPath() options:NSDataReadingMappedIfSafe error:nil];
    if (d.length >= 8) gRatings = d;
}
+ (BOOL)ready { return gRatings.length >= 8; }
+ (NSDate *)updated { return [NSFileManager.defaultManager attributesOfItemAtPath:ratingsPath() error:nil].fileModificationDate; }

+ (double)rating:(NSString *)tt votes:(NSInteger *)votes {
    if (votes) *votes = 0;
    NSData *d = gRatings;
    if (tt.length < 3 || ![tt hasPrefix:@"tt"] || d.length < 8) return 0;
    uint32_t want = (uint32_t)[[tt substringFromIndex:2] longLongValue];
    const uint64_t *a = d.bytes;
    NSInteger lo = 0, hi = (NSInteger)(d.length / 8) - 1;
    while (lo <= hi) {
        NSInteger mid = (lo + hi) / 2;
        uint32_t id = (uint32_t)(a[mid] >> 32);
        if (id == want) {
            uint32_t p = (uint32_t)(a[mid] & 0xffffffff);
            if (votes) *votes = p >> 8;
            return (p & 0xff) / 10.0;
        }
        if (id < want) lo = mid + 1; else hi = mid - 1;
    }
    return 0;
}

// يحدّث الملف إذا مرّ عليه يوم (على الواي فاي)، أو فوراً إذا لم يوجد بعد
+ (void)refreshIfNeeded {
    NSDate *m = [self updated];
    if (gBusy || (m && -m.timeIntervalSinceNow < 22 * 3600 && gRatings)) return;
    gBusy = YES;
    NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration;
    c.allowsCellularAccess = gRatings == nil;   // التحديث اليومي على الواي فاي فقط، والتحميل الأول بأي اتصال
    c.timeoutIntervalForRequest = 30; c.timeoutIntervalForResource = 600;
    NSURLSession *s = [NSURLSession sessionWithConfiguration:c];
    [[s downloadTaskWithURL:[NSURL URLWithString:@"https://datasets.imdbws.com/title.ratings.tsv.gz"] completionHandler:^(NSURL *loc, NSURLResponse *res, NSError *e) {
        NSData *out = (!e && loc && [(NSHTTPURLResponse *)res statusCode] == 200) ? [self buildFrom:loc.path] : nil;
        if (out.length >= 8 && [out writeToFile:ratingsPath() atomically:YES]) {
            NSData *mapped = [NSData dataWithContentsOfFile:ratingsPath() options:NSDataReadingMappedIfSafe error:nil];
            dispatch_async(dispatch_get_main_queue(), ^{
                gRatings = mapped ?: out; gBusy = NO;
                [NSNotificationCenter.defaultCenter postNotificationName:MNRatingsReady object:nil];
            });
        } else dispatch_async(dispatch_get_main_queue(), ^{ gBusy = NO; });
        [s finishTasksAndInvalidate];
    }] resume];
}

// فك الضغط سطراً سطراً بدون تحميل الملف كله في الذاكرة
+ (NSData *)buildFrom:(NSString *)gzPath {
    gzFile f = gzopen(gzPath.fileSystemRepresentation, "rb");
    if (!f) return nil;
    gzbuffer(f, 1 << 17);
    NSMutableData *buf = [NSMutableData dataWithCapacity:1500000 * 8];
    char line[256];
    BOOL header = YES;
    while (gzgets(f, line, sizeof line)) {
        if (header) { header = NO; continue; }
        if (line[0] != 't' || line[1] != 't') continue;
        char *tab1 = strchr(line, '\t'); if (!tab1) continue;
        char *tab2 = strchr(tab1 + 1, '\t'); if (!tab2) continue;
        uint32_t id = (uint32_t)strtoul(line + 2, NULL, 10);
        double r = strtod(tab1 + 1, NULL);
        unsigned long v = strtoul(tab2 + 1, NULL, 10);
        if (!id || v < 5) continue;
        if (v > 0xFFFFFF) v = 0xFFFFFF;
        uint64_t e = ((uint64_t)id << 32) | ((uint64_t)v << 8) | (uint64_t)lround(r * 10);
        [buf appendBytes:&e length:8];
    }
    gzclose(f);
    if (buf.length < 8 * 1000) return nil;   // ملف ناقص: نبقي النسخة السابقة
    qsort(buf.mutableBytes, buf.length / 8, 8, cmp64);
    return buf;
}
@end
