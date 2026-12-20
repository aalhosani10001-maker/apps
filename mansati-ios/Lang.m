#import "MN.h"
#import <objc/runtime.h>

// 4.4: لغة التطبيق — عربي أو إنجليزي.
// الترجمة من ملف lang-en.json (كل نصوص التطبيق العربية ← إنجليزي)، وتطبَّق تلقائياً
// على كل النصوص اللي تنعرض (العناوين، الأزرار، القوائم…) فلا حاجة لتعديل كل شاشة.

static BOOL gEn;
static NSDictionary *gExact;
static NSArray *gPats;   // [regex, template, n]
static NSCache *gCache;
static NSCharacterSet *gArabic;

BOOL MNEn(void) { return gEn; }
NSInteger MNLang(void) { return gEn ? 1 : 0; }
void MNSetLang(NSInteger l) {
    [NSUserDefaults.standardUserDefaults setInteger:l forKey:@"mn_lang"];
    gEn = l == 1; [gCache removeAllObjects];
    [NSNotificationCenter.defaultCenter postNotificationName:MNThemeChanged object:@"lang"];
}
NSLocale *MNLocale(void) { return [NSLocale localeWithLocaleIdentifier:gEn ? @"en_US" : @"ar@numbers=latn"]; }

static void loadLang(void) {
    static dispatch_once_t o;
    dispatch_once(&o, ^{
        gEn = [NSUserDefaults.standardUserDefaults integerForKey:@"mn_lang"] == 1;
        gCache = [NSCache new]; gCache.countLimit = 3000;
        gArabic = [NSCharacterSet characterSetWithRange:NSMakeRange(0x0600, 0x100)];
        NSData *d = [NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"lang-en" ofType:@"json"]];
        NSDictionary *j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        gExact = [j[@"exact"] isKindOfClass:NSDictionary.class] ? j[@"exact"] : @{};
        NSMutableArray *ps = [NSMutableArray array];
        for (NSArray *p in j[@"pats"]) {
            NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:p[0] options:0 error:nil];
            if (rx) [ps addObject:@[rx, p[1]]];
        }
        gPats = ps;
    });
}

static NSString *mnExact(NSString *s) {
    NSString *e = gExact[s];
    if (e) return e;
    NSString *t = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (t.length && t.length != s.length && (e = gExact[t])) {
        NSRange r = [s rangeOfString:t];
        return [NSString stringWithFormat:@"%@%@%@", [s substringToIndex:r.location], e, [s substringFromIndex:NSMaxRange(r)]];
    }
    return nil;
}

NSString *MNT(NSString *s) {
    loadLang();
    if (!gEn || ![s isKindOfClass:NSString.class] || !s.length || [s rangeOfCharacterFromSet:gArabic].location == NSNotFound) return s;
    NSString *c = [gCache objectForKey:s];
    if (c) return c;
    NSString *out = mnExact(s);
    if (!out) for (NSArray *p in gPats) {
        NSRegularExpression *rx = p[0];
        NSTextCheckingResult *m = [rx firstMatchInString:s options:0 range:NSMakeRange(0, s.length)];
        if (!m) continue;
        NSMutableString *r = [p[1] mutableCopy];
        for (NSUInteger k = m.numberOfRanges - 1; k >= 1; k--) {
            NSRange g = [m rangeAtIndex:k];
            NSString *part = g.location == NSNotFound ? @"" : [s substringWithRange:g];
            [r replaceOccurrencesOfString:[NSString stringWithFormat:@"{%lu}", (unsigned long)k] withString:MNT(part) options:0 range:NSMakeRange(0, r.length)];
        }
        out = r; break;
    }
    if (!out) {   // نص مركّب: نترجم كل جزء بين الفواصل
        for (NSString *sep in @[@"\n", @" · ", @" — ", @"، ", @": "]) {
            if ([s rangeOfString:sep].location == NSNotFound) continue;
            NSArray *parts = [s componentsSeparatedByString:sep];
            NSMutableArray *tr = [NSMutableArray array]; BOOL changed = NO;
            for (NSString *p in parts) { NSString *x = MNT(p); if (![x isEqualToString:p]) changed = YES; [tr addObject:x]; }
            if (changed) { out = [tr componentsJoinedByString:[sep isEqualToString:@"، "] ? @", " : sep]; break; }
        }
    }
    if (!out) {   // بادئة معروفة + اسم: «الموسم 2» ...
        for (NSArray *p in @[@[@"الموسم ", @"Season "], @[@"الحلقة ", @"Episode "], @[@"شاهد على ", @"Watch on "], @[@"باقي ", @""], @[@"تنزل ", @"Out "], @[@"يصدر ", @"Out "]])
            if ([s hasPrefix:p[0]]) { out = [p[1] stringByAppendingString:MNT([s substringFromIndex:[p[0] length]])]; break; }
    }
    out = out ?: s;
    [gCache setObject:out forKey:s];
    return out;
}

static NSAttributedString *MNTA(NSAttributedString *a) {
    if (!gEn || !a.length || [a.string rangeOfCharacterFromSet:gArabic].location == NSNotFound) return a;
    NSMutableAttributedString *m = [a mutableCopy];
    NSMutableArray *runs = [NSMutableArray array];
    [a enumerateAttributesInRange:NSMakeRange(0, a.length) options:0 usingBlock:^(NSDictionary *attrs, NSRange r, BOOL *stop) { [runs addObject:[NSValue valueWithRange:r]]; }];
    for (NSValue *v in runs.reverseObjectEnumerator) {
        NSRange r = v.rangeValue;
        NSString *src = [a.string substringWithRange:r], *dst = MNT(src);
        if (![dst isEqualToString:src]) [m replaceCharactersInRange:r withString:dst];
    }
    // الفقرة العربية تصير من اليسار
    [m enumerateAttribute:NSParagraphStyleAttributeName inRange:NSMakeRange(0, m.length) options:0 usingBlock:^(NSParagraphStyle *ps, NSRange r, BOOL *stop) {
        if (!ps || [m.string rangeOfCharacterFromSet:gArabic options:0 range:r].location != NSNotFound) return;
        if (ps.alignment == NSTextAlignmentRight || ps.baseWritingDirection == NSWritingDirectionRightToLeft) {
            NSMutableParagraphStyle *p2 = [ps mutableCopy]; p2.alignment = NSTextAlignmentNatural; p2.baseWritingDirection = NSWritingDirectionNatural;
            [m addAttribute:NSParagraphStyleAttributeName value:p2 range:r];
        }
    }];
    return m;
}

static void swap(Class c, SEL a, SEL b) {
    Method x = class_getInstanceMethod(c, a), y = class_getInstanceMethod(c, b);
    if (x && y) method_exchangeImplementations(x, y);
}
static void swapClass(Class c, SEL a, SEL b) {
    Method x = class_getClassMethod(c, a), y = class_getClassMethod(c, b);
    if (x && y) method_exchangeImplementations(x, y);
}

@implementation UILabel (MNLang)
+ (void)load {
    loadLang();
    swap(self, @selector(setText:), @selector(mnl_setText:));
    swap(self, @selector(setAttributedText:), @selector(mnl_setAttributedText:));
    swap(self, @selector(setTextAlignment:), @selector(mnl_setTextAlignment:));
}
- (void)mnl_setText:(NSString *)t { [self mnl_setText:MNT(t)]; }
- (void)mnl_setAttributedText:(NSAttributedString *)t { [self mnl_setAttributedText:MNTA(t)]; }
- (void)mnl_setTextAlignment:(NSTextAlignment)a { [self mnl_setTextAlignment:gEn && a == NSTextAlignmentRight ? NSTextAlignmentNatural : a]; }
@end

@implementation UIButton (MNLang)
+ (void)load {
    swap(self, @selector(setTitle:forState:), @selector(mnl_setTitle:forState:));
    swap(self, @selector(setAttributedTitle:forState:), @selector(mnl_setAttributedTitle:forState:));
}
- (void)mnl_setTitle:(NSString *)t forState:(UIControlState)s { [self mnl_setTitle:MNT(t) forState:s]; }
- (void)mnl_setAttributedTitle:(NSAttributedString *)t forState:(UIControlState)s { [self mnl_setAttributedTitle:MNTA(t) forState:s]; }
@end

@implementation UITextField (MNLang)
+ (void)load { swap(self, @selector(setPlaceholder:), @selector(mnl_setPlaceholder:)); swap(self, @selector(setTextAlignment:), @selector(mnl_setTextAlignment:)); }
- (void)mnl_setPlaceholder:(NSString *)t { [self mnl_setPlaceholder:MNT(t)]; }
- (void)mnl_setTextAlignment:(NSTextAlignment)a { [self mnl_setTextAlignment:gEn && a == NSTextAlignmentRight ? NSTextAlignmentNatural : a]; }
@end

@implementation UISearchBar (MNLang)
+ (void)load { swap(self, @selector(setPlaceholder:), @selector(mnl_setPlaceholder:)); }
- (void)mnl_setPlaceholder:(NSString *)t { [self mnl_setPlaceholder:MNT(t)]; }
@end

@implementation UIViewController (MNLang)
+ (void)load { swap(self, @selector(setTitle:), @selector(mnl_setTitle:)); }
- (void)mnl_setTitle:(NSString *)t { [self mnl_setTitle:MNT(t)]; }
@end

@implementation UINavigationItem (MNLang)
+ (void)load { swap(self, @selector(setTitle:), @selector(mnl_setTitle:)); }
- (void)mnl_setTitle:(NSString *)t { [self mnl_setTitle:MNT(t)]; }
@end

@implementation UIBarItem (MNLang)
+ (void)load { swap(self, @selector(setTitle:), @selector(mnl_setTitle:)); }
- (void)mnl_setTitle:(NSString *)t { [self mnl_setTitle:MNT(t)]; }
@end

@implementation UITabBarItem (MNLang)
+ (void)load { swap(self, @selector(initWithTitle:image:selectedImage:), @selector(mnl_initWithTitle:image:selectedImage:)); }
- (instancetype)mnl_initWithTitle:(NSString *)t image:(UIImage *)i selectedImage:(UIImage *)s { return [self mnl_initWithTitle:MNT(t) image:i selectedImage:s]; }
@end

@implementation UIAlertController (MNLang)
+ (void)load {
    swapClass(self, @selector(alertControllerWithTitle:message:preferredStyle:), @selector(mnl_alertControllerWithTitle:message:preferredStyle:));
    swap(self, @selector(setMessage:), @selector(mnl_setMessage:));
}
+ (instancetype)mnl_alertControllerWithTitle:(NSString *)t message:(NSString *)m preferredStyle:(UIAlertControllerStyle)s { return [self mnl_alertControllerWithTitle:MNT(t) message:MNT(m) preferredStyle:s]; }
- (void)mnl_setMessage:(NSString *)m { [self mnl_setMessage:MNT(m)]; }
@end

@implementation UIAlertAction (MNLang)
+ (void)load { swapClass(self, @selector(actionWithTitle:style:handler:), @selector(mnl_actionWithTitle:style:handler:)); }
+ (instancetype)mnl_actionWithTitle:(NSString *)t style:(UIAlertActionStyle)s handler:(void (^)(UIAlertAction *))h { return [self mnl_actionWithTitle:MNT(t) style:s handler:h]; }
@end

@implementation UIContextualAction (MNLang)
+ (void)load { swapClass(self, @selector(contextualActionWithStyle:title:handler:), @selector(mnl_contextualActionWithStyle:title:handler:)); }
+ (instancetype)mnl_contextualActionWithStyle:(UIContextualActionStyle)s title:(NSString *)t handler:(UIContextualActionHandler)h { return [self mnl_contextualActionWithStyle:s title:MNT(t) handler:h]; }
@end

@implementation UISegmentedControl (MNLang)
+ (void)load {
    swap(self, @selector(initWithItems:), @selector(mnl_initWithItems:));
    swap(self, @selector(setTitle:forSegmentAtIndex:), @selector(mnl_setTitle:forSegmentAtIndex:));
    swap(self, @selector(insertSegmentWithTitle:atIndex:animated:), @selector(mnl_insertSegmentWithTitle:atIndex:animated:));
}
- (instancetype)mnl_initWithItems:(NSArray *)items {
    NSMutableArray *a = [NSMutableArray array];
    for (id x in items ?: @[]) [a addObject:[x isKindOfClass:NSString.class] ? MNT(x) : x];
    return [self mnl_initWithItems:a];
}
- (void)mnl_setTitle:(NSString *)t forSegmentAtIndex:(NSUInteger)i { [self mnl_setTitle:MNT(t) forSegmentAtIndex:i]; }
- (void)mnl_insertSegmentWithTitle:(NSString *)t atIndex:(NSUInteger)i animated:(BOOL)a { [self mnl_insertSegmentWithTitle:MNT(t) atIndex:i animated:a]; }
@end
