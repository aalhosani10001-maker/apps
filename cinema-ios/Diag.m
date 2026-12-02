// سجل التشخيص: آخر الأحداث المهمة (البث، المخرج الصوتي، الأخطاء) مع زر نسخ، لإرسالها عند أي مشكلة
#import "CN.h"

static NSString *CNLogPath(void) {
    return [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"diag.log"];
}
static dispatch_queue_t CNLogQueue(void) {
    static dispatch_queue_t q; static dispatch_once_t o;
    dispatch_once(&o, ^{ q = dispatch_queue_create("diag", DISPATCH_QUEUE_SERIAL); });
    return q;
}

void CNLog(NSString *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    f.dateFormat = @"MM-dd HH:mm:ss";
    NSString *line = [NSString stringWithFormat:@"%@ %@\n", [f stringFromDate:NSDate.date], msg];
    dispatch_async(CNLogQueue(), ^{
        NSString *p = CNLogPath();
        NSString *old = [NSString stringWithContentsOfFile:p encoding:NSUTF8StringEncoding error:nil] ?: @"";
        NSString *all = [old stringByAppendingString:line];
        NSArray *lines = [all componentsSeparatedByString:@"\n"];
        if (lines.count > 400) all = [[lines subarrayWithRange:NSMakeRange(lines.count - 400, 400)] componentsJoinedByString:@"\n"];
        [all writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
    });
}

@interface CNDiagVC : UIViewController
@property (nonatomic, strong) UITextView *text;
@end

@implementation CNDiagVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = L(@"سجل التشخيص");
    self.view.backgroundColor = CNBg;
    self.text = [UITextView new];
    self.text.editable = NO;
    self.text.backgroundColor = CNBg;
    self.text.textColor = UIColor.whiteColor;
    self.text.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.text.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    self.text.textAlignment = NSTextAlignmentLeft;
    self.text.frame = self.view.bounds;
    self.text.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.text];
    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithTitle:L(@"نسخ") style:UIBarButtonItemStyleDone target:self action:@selector(copyLog)],
        [[UIBarButtonItem alloc] initWithTitle:L(@"مسح") style:UIBarButtonItemStylePlain target:self action:@selector(clearLog)]];
    [self load];
}
- (void)load {
    dispatch_async(CNLogQueue(), ^{
        NSString *s = [NSString stringWithContentsOfFile:CNLogPath() encoding:NSUTF8StringEncoding error:nil] ?: @"";
        NSString *v = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        s = [NSString stringWithFormat:@"Cinema %@ · iOS %@\n%@", v, UIDevice.currentDevice.systemVersion, s.length ? s : L(@"السجل فارغ.")];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.text.text = s;
            if (s.length) [self.text scrollRangeToVisible:NSMakeRange(s.length - 1, 1)];
        });
    });
}
- (void)copyLog { UIPasteboard.generalPasteboard.string = self.text.text; [self presentViewController:CNAlert(nil, L(@"تم نسخ السجل.")) animated:YES completion:nil]; }
- (void)clearLog {
    dispatch_async(CNLogQueue(), ^{ [NSFileManager.defaultManager removeItemAtPath:CNLogPath() error:nil]; dispatch_async(dispatch_get_main_queue(), ^{ [self load]; }); });
}
@end

UIViewController *CNDiagController(void) { return [CNDiagVC new]; }
