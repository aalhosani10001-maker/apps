#import "Q.h"

// مقاسات الصفحة بوحدة حجم الخط (s): نفس نسب مصحف المدينة
#define QW_TEXT 16.32       // عرض السطر = ٤٠٨٠٠ ÷ ٢٥٠٠
#define QW_MARGIN 0.95
#define QH_HEAD 1.55
#define QH_FOOT 1.45
#define QLH 1.62            // ارتفاع السطر
#define QBASE 1.30          // خط القاعدة من أعلى السطر
#define QH_BLOCK (14 * QLH + QBASE + 0.62)
#define QW_PAGE (QW_TEXT + 2 * QW_MARGIN)
#define QH_PAGE (QH_HEAD + QH_BLOCK + QH_FOOT)

typedef struct { NSInteger word; int ayah; CGFloat x, w, base; int line; } QWordBox;

#pragma mark - طبقات الألوان في خط التجويد

@interface QColorMap : NSObject
@property (nonatomic, strong) NSData *colr, *cpal;
@end
@implementation QColorMap @end

static uint16_t be16(const uint8_t *b) { return (uint16_t)((b[0] << 8) | b[1]); }
static uint32_t be32(const uint8_t *b) { return ((uint32_t)b[0] << 24) | ((uint32_t)b[1] << 16) | ((uint32_t)b[2] << 8) | b[3]; }

static QColorMap *colorMapFor(int page, CGFontRef f) {
    static NSCache *cache; static dispatch_once_t o; dispatch_once(&o, ^{ cache = [NSCache new]; cache.countLimit = 8; });
    QColorMap *m = [cache objectForKey:@(page)]; if (m) return m;
    m = [QColorMap new];
    CFDataRef c = CGFontCopyTableForTag(f, 'COLR'), p = CGFontCopyTableForTag(f, 'CPAL');
    m.colr = c ? (__bridge_transfer NSData *)c : [NSData data]; m.cpal = p ? (__bridge_transfer NSData *)p : [NSData data];
    [cache setObject:m forKey:@(page)];
    return m;
}
// يرسم حرفاً بطبقاته الملوّنة؛ اللون الأسود في الخط يأخذ لون حبر الثيم
static void drawColorGlyph(CGContextRef c, CTFontRef font, QColorMap *m, CGGlyph g, CGPoint pos, UIColor *ink) {
    const uint8_t *cr = m.colr.bytes; NSUInteger cl = m.colr.length;
    const uint8_t *pr = m.cpal.bytes; NSUInteger pl = m.cpal.length;
    if (cl >= 14) {
        uint16_t nBase = be16(cr + 2); uint32_t baseOff = be32(cr + 4), layOff = be32(cr + 8);
        int lo = 0, hi = nBase - 1;
        while (lo <= hi) {
            int mid = (lo + hi) / 2; const uint8_t *r = cr + baseOff + mid * 6;
            if (baseOff + mid * 6 + 6 > cl) break;
            uint16_t gid = be16(r);
            if (gid == g) {
                uint16_t first = be16(r + 2), n = be16(r + 4);
                for (uint16_t i = 0; i < n; i++) {
                    const uint8_t *L = cr + layOff + (first + i) * 4; if (layOff + (first + i) * 4 + 4 > cl) break;
                    CGGlyph lg = be16(L); uint16_t ci = be16(L + 2);
                    UIColor *col = ink;
                    if (ci != 0xFFFF && pl >= 12) {
                        uint32_t recOff = be32(pr + 8); uint16_t idx0 = be16(pr + 12);
                        NSUInteger at = recOff + (idx0 + ci) * 4;
                        if (at + 4 <= pl) {
                            const uint8_t *bgra = pr + at;
                            BOOL blackish = bgra[0] < 24 && bgra[1] < 24 && bgra[2] < 24;
                            if (!blackish) col = [UIColor colorWithRed:bgra[2] / 255.0 green:bgra[1] / 255.0 blue:bgra[0] / 255.0 alpha:bgra[3] / 255.0];
                        }
                    }
                    CGContextSetFillColorWithColor(c, col.CGColor);
                    CTFontDrawGlyphs(font, &lg, &pos, 1, c);
                }
                return;
            }
            if (gid < g) lo = mid + 1; else hi = mid - 1;
        }
    }
    CGContextSetFillColorWithColor(c, ink.CGColor);
    CTFontDrawGlyphs(font, &g, &pos, 1, c);
}

@implementation QPageView {
    NSMutableData *_boxes; NSMutableArray *_lines; CGFloat _s; CGRect _pageRect; CGFloat _textTop, _textLeft;
    NSMutableArray *_headers;  // [lineIndex, type, sura]
    CGFloat _layoutW, _layoutH; int _layoutPage; NSInteger _layoutTheme;
}
+ (CGFloat)aspect { return QW_PAGE / QH_PAGE; }
+ (CGSize)idealSizeForWidth:(CGFloat)w { return CGSizeMake(w, w / [self aspect]); }
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) { _highlight = -1; _hideFrom = _hideTo = -1; self.opaque = NO; self.backgroundColor = UIColor.clearColor; self.contentMode = UIViewContentModeRedraw; _showFrame = YES; }
    return self;
}
- (void)setPage:(int)p { _page = p; _layoutPage = 0; [self setNeedsDisplay]; }
- (void)setHighlight:(int)h { if (h == _highlight) return; _highlight = h; [self setNeedsDisplay]; }
- (void)setHideFrom:(int)h { _hideFrom = h; [self setNeedsDisplay]; }
- (void)setRevealWord:(NSInteger)r { _revealWord = r; [self setNeedsDisplay]; }

- (CTLineRef)lineFor:(NSString *)glyphs font:(CTFontRef)f CF_RETURNS_RETAINED {
    NSDictionary *at = @{(id)kCTFontAttributeName: (__bridge id)f, (id)kCTForegroundColorFromContextAttributeName: @YES};
    NSAttributedString *a = [[NSAttributedString alloc] initWithString:glyphs attributes:at];
    return CTLineCreateWithAttributedString((CFAttributedStringRef)a);
}

- (void)layoutIfNeededForSize {
    CGSize b = self.bounds.size;
    if (_layoutPage == _page && _layoutW == b.width && _layoutH == b.height) return;
    _layoutPage = _page; _layoutW = b.width; _layoutH = b.height;
    _boxes = [NSMutableData data]; _lines = [NSMutableArray array]; _headers = [NSMutableArray array];
    QData *q = QData.shared; if (!q.ready || _page < 1 || _page > 604) return;
    _s = MIN(b.width / QW_PAGE, b.height / QH_PAGE);
    CGFloat pw = _s * QW_PAGE, ph = _s * QH_PAGE;
    _pageRect = CGRectMake((b.width - pw) / 2, (b.height - ph) / 2, pw, ph);
    _textLeft = _pageRect.origin.x + QW_MARGIN * _s; _textTop = _pageRect.origin.y + QH_HEAD * _s;
    CGFontRef cg = [q pageFont:_page]; if (!cg) return;
    CTFontRef font = CTFontCreateWithGraphicsFont(cg, _s, NULL, NULL);
    NSArray *ls = q.pages[_page - 1];
    BOOL opening = _page <= 2;
    CGFloat lh = QLH * _s, tw = QW_TEXT * _s;
    CGFloat lh2 = opening ? lh * 1.25 : lh, off = opening ? (QH_BLOCK * _s - (ls.count - 1) * lh2 - QBASE * _s - 0.6 * _s) / 2 : 0;
    CGFloat gapNatural = _s * 100 / 2500.0 * 2.2;
    for (NSArray *l in ls) {
        int li = [l[0] intValue] - 1, type = [l[1] intValue]; BOOL centered = [l[2] boolValue];
        CGFloat base = _textTop + off + li * lh2 + QBASE * _s;
        if (type != 0) { [_headers addObject:@[@(base), @(type), l[5]]]; continue; }
        NSInteger a = [l[3] integerValue], z = [l[4] integerValue];
        NSMutableArray *cts = [NSMutableArray array]; CGFloat tot = 0; NSMutableArray *ws = [NSMutableArray array];
        for (NSInteger i = a; i <= z; i++) {
            CTLineRef ct = [self lineFor:q.glyphs[i - 1] font:font];
            CGFloat w = CTLineGetTypographicBounds(ct, NULL, NULL, NULL);
            [cts addObject:(__bridge_transfer id)ct]; [ws addObject:@(w)]; tot += w;
        }
        NSInteger n = cts.count; CGFloat gap, x;
        if (centered || n < 2) { gap = gapNatural; x = _textLeft + (tw + tot + gap * (n - 1)) / 2; }
        else { gap = (tw - tot) / (n - 1); x = _textLeft + tw; }
        for (NSInteger k = 0; k < n; k++) {
            CGFloat w = [ws[k] doubleValue]; x -= w;
            QWordBox bx = {a + k, [q ayahOfWord:a + k], x, w, base, li};
            [_boxes appendBytes:&bx length:sizeof bx];
            [_lines addObject:cts[k]];
            x -= gap;
        }
    }
    CFRelease(font);
}

- (void)drawRect:(CGRect)rect {
    [self layoutIfNeededForSize];
    QData *q = QData.shared; QTheme *t = QTheme.current;
    CGContextRef c = UIGraphicsGetCurrentContext();
    if (!_boxes.length && !_headers.count) return;
    CGFloat s = _s;
    // الورقة
    UIBezierPath *paper = [UIBezierPath bezierPathWithRect:_pageRect];
    [t.paper setFill]; [paper fill];
    if (_showFrame) {
        CGRect f1 = CGRectInset(_pageRect, 0.32 * s, 0.32 * s), f2 = CGRectInset(_pageRect, 0.48 * s, 0.48 * s);
        [[t.accent colorWithAlphaComponent:0.55] setStroke];
        UIBezierPath *p1 = [UIBezierPath bezierPathWithRoundedRect:f1 cornerRadius:0.5 * s]; p1.lineWidth = MAX(0.6, 0.06 * s); [p1 stroke];
        UIBezierPath *p2 = [UIBezierPath bezierPathWithRoundedRect:f2 cornerRadius:0.35 * s]; p2.lineWidth = MAX(0.4, 0.025 * s); [p2 stroke];
    }
    // الترويسة: اسم السورة يمين، الجزء يسار
    int sura = [q suraOfPage:_page], juz = [q juzOfPage:_page];
    NSMutableParagraphStyle *r = [NSMutableParagraphStyle new]; r.alignment = NSTextAlignmentRight; r.baseWritingDirection = NSWritingDirectionRightToLeft;
    NSMutableParagraphStyle *lft = [NSMutableParagraphStyle new]; lft.alignment = NSTextAlignmentLeft; lft.baseWritingDirection = NSWritingDirectionRightToLeft;
    NSMutableParagraphStyle *ctr = [NSMutableParagraphStyle new]; ctr.alignment = NSTextAlignmentCenter; ctr.baseWritingDirection = NSWritingDirectionRightToLeft;
    UIFont *hf = QHafs(0.62 * s); CGFloat hy = _pageRect.origin.y + 0.62 * s;
    CGRect hr = CGRectMake(_textLeft, hy, QW_TEXT * s, 0.9 * s);
    [[@"سُورَةُ " stringByAppendingString:[q suraNameDecorated:sura]] drawInRect:hr withAttributes:@{NSFontAttributeName: hf, NSForegroundColorAttributeName: t.accent, NSParagraphStyleAttributeName: r}];
    [[q juzName:juz] drawInRect:hr withAttributes:@{NSFontAttributeName: hf, NSForegroundColorAttributeName: t.accent, NSParagraphStyleAttributeName: lft}];
    // رقم الصفحة
    CGFloat fy = CGRectGetMaxY(_pageRect) - QH_FOOT * s + 0.25 * s;
    CGFloat cx = CGRectGetMidX(_pageRect), rr = 0.5 * s;
    UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - rr * 1.3, fy, rr * 2.6, rr * 1.7)];
    [[t.accent colorWithAlphaComponent:0.6] setStroke]; ring.lineWidth = MAX(0.5, 0.04 * s); [ring stroke];
    [QNum(_page) drawInRect:CGRectMake(cx - rr * 1.3, fy + 0.12 * s, rr * 2.6, rr * 1.6) withAttributes:@{NSFontAttributeName: QFont(0.62 * s, UIFontWeightMedium), NSForegroundColorAttributeName: t.ink, NSParagraphStyleAttributeName: ctr}];

    QWordBox *bx = (QWordBox *)_boxes.mutableBytes; NSInteger nb = _boxes.length / sizeof(QWordBox);
    // تظليل الآية
    if (_highlight >= 0) {
        [t.hl setFill];
        int curLine = -1; CGFloat minX = 0, maxX = 0, base = 0;
        for (NSInteger i = 0; i <= nb; i++) {
            BOOL hit = i < nb && bx[i].ayah == _highlight;
            if (hit && bx[i].line == curLine) { minX = MIN(minX, bx[i].x); maxX = MAX(maxX, bx[i].x + bx[i].w); continue; }
            if (curLine >= 0) {
                UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(minX - 0.15 * s, base - 1.12 * s, maxX - minX + 0.3 * s, 1.55 * s) cornerRadius:0.35 * s]; [p fill];
                curLine = -1;
            }
            if (hit) { curLine = bx[i].line; minX = bx[i].x; maxX = bx[i].x + bx[i].w; base = bx[i].base; }
        }
    }
    // الكلمات
    CGContextSaveGState(c);
    CGContextSetTextMatrix(c, CGAffineTransformIdentity);
    CGFloat H = self.bounds.size.height;
    CGContextTranslateCTM(c, 0, H); CGContextScaleCTM(c, 1, -1);
    CGContextSetFillColorWithColor(c, t.ink.CGColor);
    // مصحف التجويد: نفس ترتيب الكلمات، بخط المجمع الملوّن
    CGFontRef tjCG = QStore.shared.tajweed ? [q tajweedFont:_page] : NULL;
    CTFontRef tjFont = tjCG ? CTFontCreateWithGraphicsFont(tjCG, s, NULL, NULL) : NULL;
    QColorMap *tjMap = tjCG ? colorMapFor(_page, tjCG) : nil;
    BOOL tj = tjFont != NULL;
    for (NSInteger i = 0; i < nb; i++) {
        BOOL hidden = _hideFrom >= 0 && bx[i].ayah >= _hideFrom && bx[i].ayah <= _hideTo && bx[i].word > _revealWord && bx[i].word != [q lastWordOfAyah:bx[i].ayah];
        if (hidden) continue;
        if (tj) {
            CTLineRef tl = [self lineFor:q.glyphs[bx[i].word - 1] font:tjFont];
            for (id rr in (__bridge NSArray *)CTLineGetGlyphRuns(tl)) {
                CTRunRef run = (__bridge CTRunRef)rr; CFIndex n = CTRunGetGlyphCount(run);
                CGGlyph gs[n]; CGPoint ps[n]; CTRunGetGlyphs(run, CFRangeMake(0, n), gs); CTRunGetPositions(run, CFRangeMake(0, n), ps);
                for (CFIndex k = 0; k < n; k++) drawColorGlyph(c, tjFont, tjMap, gs[k], CGPointMake(bx[i].x + ps[k].x, H - bx[i].base + ps[k].y), t.ink);
            }
            CFRelease(tl);
            continue;
        }
        CGContextSetTextPosition(c, bx[i].x, H - bx[i].base);
        CTLineDraw((__bridge CTLineRef)_lines[i], c);
    }
    if (tjFont) CFRelease(tjFont);
    CGContextSetFillColorWithColor(c, t.ink.CGColor);
    // البسملة من خط الصفحة الأولى (نفس رسم المصحف)
    for (NSArray *h in _headers) if ([h[1] intValue] == 2) {
        CGFontRef cg1 = [q pageFont:1]; if (!cg1) break;
        CTFontRef f1 = CTFontCreateWithGraphicsFont(cg1, s, NULL, NULL);
        NSString *bs = [NSString stringWithFormat:@"%@%@%@%@", q.glyphs[0], q.glyphs[1], q.glyphs[2], q.glyphs[3]];
        NSMutableArray *parts = [NSMutableArray array]; CGFloat tot = 0; CGFloat gap = s * 0.25;
        for (int k = 0; k < 4; k++) { CTLineRef l = [self lineFor:q.glyphs[k] font:f1]; tot += CTLineGetTypographicBounds(l, NULL, NULL, NULL); [parts addObject:(__bridge_transfer id)l]; }
        (void)bs;
        CGFloat x = _textLeft + (QW_TEXT * s + tot + gap * 3) / 2, base = [h[0] doubleValue];
        for (id l in parts) { CGFloat w = CTLineGetTypographicBounds((__bridge CTLineRef)l, NULL, NULL, NULL); x -= w; CGContextSetTextPosition(c, x, H - base); CTLineDraw((__bridge CTLineRef)l, c); x -= gap; }
        CFRelease(f1);
    }
    CGContextRestoreGState(c);
    // الكلمات المخفية في التسميع
    if (_hideFrom >= 0) {
        [[t.dim colorWithAlphaComponent:0.28] setFill];
        for (NSInteger i = 0; i < nb; i++) {
            BOOL hidden = bx[i].ayah >= _hideFrom && bx[i].ayah <= _hideTo && bx[i].word > _revealWord && bx[i].word != [q lastWordOfAyah:bx[i].ayah];
            if (hidden) [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(bx[i].x + bx[i].w * 0.06, bx[i].base - 0.62 * s, bx[i].w * 0.88, 0.5 * s) cornerRadius:0.25 * s] fill];
        }
    }
    // ترويسة السورة
    for (NSArray *h in _headers) if ([h[1] intValue] == 1) {
        CGFloat base = [h[0] doubleValue]; int su = [h[2] intValue];
        CGRect fr = CGRectMake(_textLeft + 0.2 * s, base - 1.18 * s, QW_TEXT * s - 0.4 * s, 1.45 * s);
        [[t.accent colorWithAlphaComponent:t.dark ? 0.16 : 0.10] setFill];
        UIBezierPath *bg = [UIBezierPath bezierPathWithRoundedRect:fr cornerRadius:0.72 * s]; [bg fill];
        [t.accent setStroke]; bg.lineWidth = MAX(0.7, 0.07 * s); [bg stroke];
        UIBezierPath *in = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(fr, 0.16 * s, 0.16 * s) cornerRadius:0.58 * s]; in.lineWidth = MAX(0.4, 0.025 * s); [in stroke];
        for (int side = 0; side < 2; side++) {
            CGFloat dx = side ? CGRectGetMaxX(fr) - 1.1 * s : CGRectGetMinX(fr) + 1.1 * s, dy = CGRectGetMidY(fr), d = 0.28 * s;
            UIBezierPath *dm = [UIBezierPath bezierPath]; [dm moveToPoint:CGPointMake(dx, dy - d)]; [dm addLineToPoint:CGPointMake(dx + d, dy)]; [dm addLineToPoint:CGPointMake(dx, dy + d)]; [dm addLineToPoint:CGPointMake(dx - d, dy)]; [dm closePath];
            [t.accent setFill]; [dm fill];
        }
        NSString *name = [@"سُورَةُ " stringByAppendingString:[q suraNameDecorated:su]];
        UIFont *nf = QHafs(0.92 * s);
        CGRect tr = CGRectMake(fr.origin.x, CGRectGetMidY(fr) - nf.lineHeight / 2, fr.size.width, nf.lineHeight);
        [name drawInRect:tr withAttributes:@{NSFontAttributeName: nf, NSForegroundColorAttributeName: t.ink, NSParagraphStyleAttributeName: ctr}];
    }
}

- (int)ayahAtPoint:(CGPoint)p {
    [self layoutIfNeededForSize];
    QWordBox *bx = (QWordBox *)_boxes.mutableBytes; NSInteger nb = _boxes.length / sizeof(QWordBox);
    CGFloat lh = QLH * _s; int best = -1; CGFloat bd = CGFLOAT_MAX;
    for (NSInteger i = 0; i < nb; i++) {
        CGFloat top = bx[i].base - QBASE * _s - 0.05 * lh, bot = top + lh;
        if (p.y < top || p.y > bot) continue;
        CGFloat d = p.x < bx[i].x ? bx[i].x - p.x : (p.x > bx[i].x + bx[i].w ? p.x - bx[i].x - bx[i].w : 0);
        if (d < bd) { bd = d; best = bx[i].ayah; }
    }
    return bd < 3 * _s ? best : -1;
}
- (CGRect)rectOfAyah:(int)a {
    [self layoutIfNeededForSize];
    QWordBox *bx = (QWordBox *)_boxes.mutableBytes; NSInteger nb = _boxes.length / sizeof(QWordBox);
    CGRect r = CGRectNull;
    for (NSInteger i = 0; i < nb; i++) if (bx[i].ayah == a) r = CGRectUnion(r, CGRectMake(bx[i].x, bx[i].base - 1.1 * _s, bx[i].w, 1.5 * _s));
    return r;
}
@end
