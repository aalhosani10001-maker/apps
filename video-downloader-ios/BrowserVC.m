#import "VG.h"

static NSString *const kDetectJS =
@"(function(){if(window.__vg)return;window.__vg=1;"
"var RE=/\\.(m3u8|mp4|m4v|mov|webm|mpd)(\\?|#|$)|\\/videoplayback\\?|mime=video|playlist\\.m3u8|\\/hls\\//i;"
"var seen={};"
"function send(u,el){try{if(!u||typeof u!=='string')return;if(u.indexOf('blob:')===0||u.indexOf('data:')===0)return;"
"u=new URL(u,location.href).href;if(seen[u])return;if(!el&&/googlevideo\\.com\\/videoplayback/i.test(u))return;if(!el&&!RE.test(u))return;if(/\\.(ts|m4s|aac|vtt|jpg|png|js|css)(\\?|$)/i.test(u)&&!el)return;seen[u]=1;"
"window.webkit.messageHandlers.vg.postMessage({url:u,page:location.href,title:(document.title||'')});}catch(e){}}"
"var of=window.fetch;if(of){window.fetch=function(i,o){try{send(typeof i==='string'?i:(i&&i.url))}catch(e){}return of.apply(this,arguments)}}"
"var oo=XMLHttpRequest.prototype.open;XMLHttpRequest.prototype.open=function(m,u){try{send(String(u))}catch(e){}return oo.apply(this,arguments)};"
"function scan(){try{var v=document.querySelectorAll('video,source');for(var i=0;i<v.length;i++){send(v[i].currentSrc||v[i].src,1)}}catch(e){}"
"try{var r=performance.getEntriesByType('resource');for(var j=0;j<r.length;j++)send(r[j].name)}catch(e){}}"
"function yt(){try{if(!/(^|\\.)youtube\\.com$/.test(location.hostname))return;var p=document.getElementById('movie_player');"
"var r=(p&&p.getPlayerResponse&&p.getPlayerResponse())||window.ytInitialPlayerResponse;var s=r&&r.streamingData;if(!s)return;"
"if(s.hlsManifestUrl)send(s.hlsManifestUrl,1);var f=s.formats||[];for(var k=0;k<f.length;k++){if(f[k].url)send(f[k].url,1)}}catch(e){}}"
"setInterval(yt,2000);"
"setInterval(scan,1500);document.addEventListener('play',scan,true);})();";

static NSString *const kLongPressJS =
@"(function(){if(window.__vglp)return;window.__vglp=1;"
"try{var st=document.createElement('style');st.textContent='a,a *,img{-webkit-touch-callout:none!important}';(document.head||document.documentElement).appendChild(st);}catch(e){}"
"var t=null,sx=0,sy=0,fired=0;"
"document.addEventListener('touchstart',function(e){var a=e.target&&e.target.closest&&e.target.closest('a[href]');if(!a||!e.touches.length)return;sx=e.touches[0].clientX;sy=e.touches[0].clientY;"
"t=setTimeout(function(){t=null;fired=Date.now();window.webkit.messageHandlers.vg.postMessage({lp:a.href,text:(a.innerText||'').slice(0,80)});},550);},{passive:true,capture:true});"
"['touchend','touchcancel'].forEach(function(n){document.addEventListener(n,function(){if(t){clearTimeout(t);t=null}},{passive:true,capture:true})});"
"document.addEventListener('touchmove',function(e){if(t&&e.touches.length&&(Math.abs(e.touches[0].clientX-sx)>10||Math.abs(e.touches[0].clientY-sy)>10)){clearTimeout(t);t=null}},{passive:true,capture:true});"
"document.addEventListener('click',function(e){if(Date.now()-fired<900){e.preventDefault();e.stopPropagation();}},true);})();";

#pragma mark - منع الإعلانات

static NSArray<NSString *> *adHosts(void) {
    return @[@"doubleclick.net", @"googlesyndication.com", @"googleadservices.com", @"adservice.google.com", @"googletagservices.com", @"g.doubleclick.net",
             @"adnxs.com", @"taboola.com", @"outbrain.com", @"mgid.com", @"revcontent.com", @"criteo.com", @"criteo.net", @"pubmatic.com", @"rubiconproject.com",
             @"openx.net", @"advertising.com", @"adform.net", @"smartadserver.com", @"amazon-adsystem.com", @"media.net", @"zedo.com", @"yieldmo.com",
             @"popads.net", @"popcash.net", @"propellerads.com", @"propellerclick.com", @"adsterra.com", @"adsterratech.com", @"exoclick.com", @"exosrv.com",
             @"juicyads.com", @"trafficjunky.net", @"trafficstars.com", @"hilltopads.net", @"hilltopads.com", @"a-ads.com", @"onclickads.net", @"onclkds.com",
             @"clickadu.com", @"adcash.com", @"monetag.com", @"ad-maven.com", @"admaven.com", @"pushame.com", @"richpush.co", @"popmyads.com", @"adspyglass.com",
             @"galaksion.com", @"clickaine.com", @"bidvertiser.com", @"plugrush.com", @"tsyndicate.com", @"realsrv.com", @"magsrv.com", @"juicyads.me",
             @"adtng.com", @"ero-advertising.com", @"zeroredirect1.com", @"onclickmax.com", @"onclickmega.com", @"adskeeper.com", @"adskeeper.co.uk",
             @"profitablecpmrate.com", @"profitablegatecpm.com", @"highperformanceformat.com", @"effectiveratecpm.com", @"displayvertising.com",
             @"whos.amung.us", @"histats.com", @"scorecardresearch.com", @"quantserve.com", @"moatads.com", @"adsafeprotected.com", @"doubleverify.com",
             @"2mdn.net", @"serving-sys.com", @"sharethrough.com", @"teads.tv", @"unrulymedia.com", @"vidoomy.com", @"aniview.com", @"spotxchange.com",
             @"adcolony.com", @"applovin.com", @"unityads.unity3d.com", @"inmobi.com", @"vungle.com", @"chartboost.com", @"startapp.com", @"admob.com"];
}
static BOOL isAdHost(NSString *host) {
    host = host.lowercaseString;
    if (!host.length) return NO;
    for (NSString *h in adHosts()) if ([host isEqualToString:h] || [host hasSuffix:[@"." stringByAppendingString:h]]) return YES;
    return NO;
}
// اسم الموقع الأساسي (example.com) للمقارنة بين الروابط
static NSString *siteOf(NSString *host) {
    NSArray *p = [host.lowercaseString componentsSeparatedByString:@"."];
    if (p.count <= 2) return host.lowercaseString;
    NSString *last2 = [[p subarrayWithRange:NSMakeRange(p.count - 2, 2)] componentsJoinedByString:@"."];
    // نطاقات مثل co.uk و com.sa
    if ([p[p.count - 2] length] <= 3 && [p.lastObject length] == 2 && p.count >= 3) return [[p subarrayWithRange:NSMakeRange(p.count - 3, 3)] componentsJoinedByString:@"."];
    return last2;
}
// وصف نوع الرابط بالعربي للمستخدم
static NSString *linkKind(NSURL *u, NSURL *from) {
    NSString *scheme = u.scheme.lowercaseString ?: @"";
    NSString *ext = u.pathExtension.lowercaseString ?: @"";
    NSString *all = u.absoluteString.lowercaseString ?: @"";
    if (isAdHost(u.host)) return L(@"⚠️ إعلان معروف");
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) return L(@"📱 يحاول فتح تطبيق آخر");
    if ([@[@"mp4", @"m3u8", @"mov", @"webm", @"mkv", @"m4v", @"mpd"] containsObject:ext]) return L(@"🎬 رابط فيديو مباشر");
    if ([@[@"apk", @"exe", @"dmg", @"zip", @"rar", @"7z", @"ipa", @"pkg", @"msi"] containsObject:ext]) return [NSString stringWithFormat:L(@"📦 ملف تنزيل (%@) — انتبه"), ext];
    if ([@[@"pdf", @"doc", @"docx"] containsObject:ext]) return [NSString stringWithFormat:L(@"📄 ملف مستند (%@)"), ext];
    for (NSString *k in @[@"popunder", @"clickid", @"/click", @"redirect", @"track", @"adserver", @"/aff", @"utm_campaign=pop", @"zoneid", @"/go/", @"smartlink"])
        if ([all containsString:k]) return L(@"⚠️ رابط تحويل مشبوه (غالباً إعلان)");
    if (from.host && [siteOf(u.host) isEqualToString:siteOf(from.host)]) return L(@"📄 صفحة من نفس الموقع");
    return [NSString stringWithFormat:L(@"🌐 موقع خارجي: %@"), u.host ?: @""];
}

static WKContentRuleList *gAdRules, *gOldRules;
static NSString *gAdRulesKey;
static BOOL adblockOn(void) { return VGShieldAds(); }
// قائمة المنع تُعاد بناؤها عند تغيير المواقع المستثناة
static void compileAdRules(void (^done)(void)) {
    NSArray *off = VGShieldOffSites();
    NSString *key = [NSString stringWithFormat:@"vg-ads-3-%lu", (unsigned long)[[off componentsJoinedByString:@","] hash]];
    if (gAdRules && [key isEqualToString:gAdRulesKey]) { if (done) done(); return; }
    NSMutableArray *rules = [NSMutableArray array];
    for (NSString *h in adHosts()) {
        NSString *re = [NSString stringWithFormat:@"^https?://([^/]*\\.)?%@[/:?]", [h stringByReplacingOccurrencesOfString:@"." withString:@"\\."]];
        [rules addObject:@{@"trigger": @{@"url-filter": re}, @"action": @{@"type": @"block"}}];
    }
    [rules addObject:@{@"trigger": @{@"url-filter": @".*"}, @"action": @{@"type": @"css-display-none", @"selector": @"ins.adsbygoogle, iframe[src*='doubleclick'], iframe[src*='googlesyndication'], [id^='google_ads'], [id^='div-gpt-ad'], .OUTBRAIN, [id^='taboola'], .trc_related_container, [class*='popunder'], [id*='popunder']"}}];
    if (off.count) {
        NSMutableArray *doms = [NSMutableArray array];
        for (NSString *d in off) [doms addObject:[@"*" stringByAppendingString:d]];
        [rules addObject:@{@"trigger": @{@"url-filter": @".*", @"if-domain": doms}, @"action": @{@"type": @"ignore-previous-rules"}}];
    }
    NSString *json = [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:rules options:0 error:nil] encoding:NSUTF8StringEncoding];
    [WKContentRuleListStore.defaultStore compileContentRuleListForIdentifier:key encodedContentRuleList:json completionHandler:^(WKContentRuleList *list, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (list) { gOldRules = gAdRules; gAdRules = list; gAdRulesKey = key; }
            if (done) done();
        });
    }];
}

#pragma mark - الصفحة الواحدة


@interface BrowserVC () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) NSMutableArray<VGTab *> *tabs;
@property (nonatomic, strong) VGTab *current;
@property (nonatomic, strong) UIView *webHost, *topBar, *fieldBox;
@property (nonatomic, strong) UITextField *urlField;
@property (nonatomic, strong) UIImageView *fieldIcon;
@property (nonatomic, strong) UIButton *grabBtn, *reloadBtn, *cancelBtn, *tabsBtn;
@property (nonatomic, strong) UIProgressView *loadBar;
@property (nonatomic, strong) UIBarButtonItem *libItem, *tabsItem, *backItem, *fwdItem, *moreItem, *bookItem;
@property (nonatomic, strong) UITableView *suggest;
@property (nonatomic, strong) NSArray<NSDictionary *> *suggestions;
@property (nonatomic, strong) NSArray<NSString *> *webSuggest;
@property (nonatomic, copy) NSString *webSuggestFor;
@property (nonatomic, strong) UIButton *clipBanner;
@property (nonatomic, strong) NSLayoutConstraint *stripH, *bmH, *reloadW, *shieldW;
@property (nonatomic, strong) UIStackView *leftStack, *rightStack, *stripStack, *bmStack;
@property (nonatomic, strong) UIScrollView *strip, *bmBar;
@property (nonatomic, strong) UIButton *shieldBtn, *wBack, *wFwd, *wReload, *wStar, *wTabs, *wMore;
@property (nonatomic) BOOL wide, laidOut;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *closedTabs;
@property (nonatomic) NSInteger blockedCount;
@property (nonatomic, strong) UILabel *toast;
@property (nonatomic, strong) UIButton *popupBar;
@property (nonatomic, strong) NSURLRequest *pendingPopup;
@property (nonatomic, weak) WKWebView *pendingPopupFrom;
- (void)tab:(VGTab *)t found:(NSString *)url page:(NSString *)page title:(NSString *)title;
- (void)linkHeld:(NSString *)href tab:(VGTab *)t;
@end

@implementation VGTab
- (void)userContentController:(WKUserContentController *)uc didReceiveScriptMessage:(WKScriptMessage *)m {
    NSDictionary *d = [m.body isKindOfClass:NSDictionary.class] ? m.body : nil;
    if (d[@"url"]) [self.owner tab:self found:d[@"url"] page:self.web.URL.absoluteString ?: d[@"page"] title:self.web.title ?: d[@"title"]];
    else if ([d[@"lp"] isKindOfClass:NSString.class]) [self.owner linkHeld:d[@"lp"] tab:self];
}
- (NSString *)host { return self.web.URL.host ?: self.pending.URL.host; }
- (NSString *)displayTitle {
    NSString *t = self.web.title.length ? self.web.title : (self.savedTitle.length ? self.savedTitle : self.host);
    if (!t.length) t = self.priv ? L(@"صفحة خفية") : L(@"صفحة البداية");
    return t;
}
@end

static NSString *const kDesktopUA = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15";
static NSString *shortHost(NSString *h) { return [h hasPrefix:@"www."] ? [h substringFromIndex:4] : h; }

// زر الصفحات: مربع بإطار ورقم بداخله مثل كروم
static UIImage *tabsGlyph(NSUInteger n) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(24, 24)];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(2.5, 2.5, 19, 19) cornerRadius:5];
        p.lineWidth = 1.8; [UIColor.blackColor setStroke]; [p stroke];
        NSString *s = n > 99 ? @":D" : [NSString stringWithFormat:@"%lu", (unsigned long)n];
        NSDictionary *at = @{NSFontAttributeName: [UIFont systemFontOfSize:n > 9 ? 10 : 12 weight:UIFontWeightBold], NSForegroundColorAttributeName: UIColor.blackColor};
        CGSize sz = [s sizeWithAttributes:at];
        [s drawAtPoint:CGPointMake((24 - sz.width) / 2, (24 - sz.height) / 2) withAttributes:at];
    }];
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

@implementation BrowserVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.tabs = [NSMutableArray array];

    // الشريط العلوي: خانة العنوان مثل سفاري
    self.topBar = [UIView new];
    self.topBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.topBar];
    UIView *hair = [UIView new];
    hair.backgroundColor = UIColor.separatorColor;
    hair.translatesAutoresizingMaskIntoConstraints = NO;
    [self.topBar addSubview:hair];

    self.fieldBox = [UIView new];
    self.fieldBox.layer.cornerRadius = 12; self.fieldBox.layer.cornerCurve = kCACornerCurveContinuous;
    self.fieldBox.translatesAutoresizingMaskIntoConstraints = NO;
    [self.topBar addSubview:self.fieldBox];
    self.fieldIcon = [UIImageView new];
    self.fieldIcon.contentMode = UIViewContentModeScaleAspectFit;
    self.fieldIcon.translatesAutoresizingMaskIntoConstraints = NO;
    [self.fieldBox addSubview:self.fieldIcon];

    UITextField *f = [UITextField new];
    f.borderStyle = UITextBorderStyleNone;
    f.font = [UIFont systemFontOfSize:16];
    f.keyboardType = UIKeyboardTypeWebSearch;
    f.autocapitalizationType = UITextAutocapitalizationTypeNone;
    f.autocorrectionType = UITextAutocorrectionTypeNo;
    f.spellCheckingType = UITextSpellCheckingTypeNo;
    f.returnKeyType = UIReturnKeyGo;
    f.clearButtonMode = UITextFieldViewModeWhileEditing;
    f.textAlignment = NSTextAlignmentCenter;
    f.delegate = self;
    [f addTarget:self action:@selector(typed) forControlEvents:UIControlEventEditingChanged];
    f.translatesAutoresizingMaskIntoConstraints = NO;
    [self.fieldBox addSubview:f];
    self.urlField = f;

    self.reloadBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.reloadBtn addTarget:self action:@selector(reloadOrStop) forControlEvents:UIControlEventTouchUpInside];
    self.reloadBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.fieldBox addSubview:self.reloadBtn];

    // زر الحماية داخل خانة العنوان: لوحة سريعة لمنع الإعلانات والنوافذ
    self.shieldBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.shieldBtn addTarget:self action:@selector(openShield) forControlEvents:UIControlEventTouchUpInside];
    self.shieldBtn.translatesAutoresizingMaskIntoConstraints = NO;
    self.shieldBtn.accessibilityLabel = L(@"الحماية من الإعلانات");
    [self.fieldBox addSubview:self.shieldBtn];

    self.cancelBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.cancelBtn setTitle:L(@"إلغاء") forState:UIControlStateNormal];
    self.cancelBtn.titleLabel.font = [UIFont systemFontOfSize:16];
    [self.cancelBtn addTarget:self action:@selector(cancelEditing) forControlEvents:UIControlEventTouchUpInside];
    self.cancelBtn.hidden = YES;
    [self.cancelBtn setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    // أزرار الشاشات الكبيرة (الماك والآيباد) بجانب خانة العنوان، مثل كروم
    UIButton *(^tb)(NSString *, SEL, NSString *) = ^UIButton *(NSString *icon, SEL sel, NSString *label) {
        UIButton *x = [UIButton buttonWithType:UIButtonTypeSystem];
        [x setImage:[UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightMedium]] forState:UIControlStateNormal];
        [x addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
        x.accessibilityLabel = label;
        [x.widthAnchor constraintEqualToConstant:34].active = YES; [x.heightAnchor constraintEqualToConstant:34].active = YES;
        return x;
    };
    self.wBack = tb(@"chevron.backward", @selector(goBack), L(@"رجوع"));
    self.wFwd = tb(@"chevron.forward", @selector(goForward), L(@"تقدّم"));
    self.wReload = tb(@"arrow.clockwise", @selector(reloadOrStop), L(@"تحديث"));
    UIButton *home = tb(@"house", @selector(goHome), L(@"صفحة البداية"));
    self.leftStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.wBack, self.wFwd, self.wReload, home]];
    self.leftStack.spacing = 2;
    self.wStar = tb(@"star", @selector(toggleFavorite), L(@"إضافة إلى المفضلة"));
    UIButton *sites = tb(@"book", @selector(openBookmarks), L(@"المفضلة والسجل"));
    UIButton *dls = tb(@"arrow.down.circle", @selector(openLibrary), L(@"التحميلات"));
    self.wTabs = tb(@"square.on.square", @selector(showTabs), L(@"عرض الصفحات"));
    UIButton *more = tb(@"ellipsis.circle", @selector(moreMenu), L(@"المزيد"));
    self.wMore = more;
    self.rightStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.wStar, sites, dls, self.wTabs, more]];
    self.rightStack.spacing = 2;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[self.leftStack, self.fieldBox, self.rightStack, self.cancelBtn]];
    row.spacing = 8; row.alignment = UIStackViewAlignmentCenter;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [self.topBar addSubview:row];

    // شريط الصفحات أعلى الشاشة (الشاشات الكبيرة)
    self.strip = [UIScrollView new];
    self.strip.showsHorizontalScrollIndicator = NO;
    self.strip.translatesAutoresizingMaskIntoConstraints = NO;
    self.stripStack = [UIStackView new];
    self.stripStack.spacing = 6; self.stripStack.alignment = UIStackViewAlignmentCenter;
    self.stripStack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.strip addSubview:self.stripStack];
    [self.topBar addSubview:self.strip];
    // شريط المفضلة تحت خانة العنوان (الشاشات الكبيرة)
    self.bmBar = [UIScrollView new];
    self.bmBar.showsHorizontalScrollIndicator = NO;
    self.bmBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.bmStack = [UIStackView new];
    self.bmStack.spacing = 4; self.bmStack.alignment = UIStackViewAlignmentCenter;
    self.bmStack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.bmBar addSubview:self.bmStack];
    [self.topBar addSubview:self.bmBar];
    self.closedTabs = [NSMutableArray array];

    self.loadBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleBar];
    self.loadBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.loadBar.progressTintColor = VGAccent;
    self.loadBar.trackTintColor = UIColor.clearColor;
    [self.topBar addSubview:self.loadBar];

    self.webHost = [UIView new];
    self.webHost.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view insertSubview:self.webHost belowSubview:self.topBar];

    // اقتراحات أثناء الكتابة: من المفضلة والسجل
    self.suggest = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.suggest.dataSource = self; self.suggest.delegate = self;
    self.suggest.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.suggest.hidden = YES;
    self.suggest.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.suggest];

    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.backgroundColor = VGAccent;
    b.tintColor = UIColor.whiteColor;
    [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [b setImage:[UIImage systemImageNamed:@"arrow.down.circle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    b.layer.cornerRadius = 24;
    b.layer.shadowColor = UIColor.blackColor.CGColor;
    b.layer.shadowOpacity = 0.22; b.layer.shadowRadius = 12; b.layer.shadowOffset = CGSizeMake(0, 5);
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 22, 0, 22);
    b.imageEdgeInsets = UIEdgeInsetsMake(0, -4, 0, 4);
    b.titleEdgeInsets = UIEdgeInsetsMake(0, 4, 0, -4);
    b.translatesAutoresizingMaskIntoConstraints = NO;
    b.hidden = YES;
    [b addTarget:self action:@selector(showFound) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:b];
    self.grabBtn = b;

    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    self.stripH = [self.strip.heightAnchor constraintEqualToConstant:0];
    self.bmH = [self.bmBar.heightAnchor constraintEqualToConstant:0];
    [NSLayoutConstraint activateConstraints:@[
        [self.topBar.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.topBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.topBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.strip.topAnchor constraintEqualToAnchor:g.topAnchor],
        [self.strip.leadingAnchor constraintEqualToAnchor:self.topBar.leadingAnchor constant:8],
        [self.strip.trailingAnchor constraintEqualToAnchor:self.topBar.trailingAnchor constant:-8],
        self.stripH,
        [self.stripStack.topAnchor constraintEqualToAnchor:self.strip.contentLayoutGuide.topAnchor],
        [self.stripStack.bottomAnchor constraintEqualToAnchor:self.strip.contentLayoutGuide.bottomAnchor],
        [self.stripStack.leadingAnchor constraintEqualToAnchor:self.strip.contentLayoutGuide.leadingAnchor],
        [self.stripStack.trailingAnchor constraintEqualToAnchor:self.strip.contentLayoutGuide.trailingAnchor],
        [self.stripStack.heightAnchor constraintEqualToAnchor:self.strip.frameLayoutGuide.heightAnchor],
        [self.stripStack.widthAnchor constraintGreaterThanOrEqualToAnchor:self.strip.frameLayoutGuide.widthAnchor],
        [row.topAnchor constraintEqualToAnchor:self.strip.bottomAnchor constant:7],
        [row.leadingAnchor constraintEqualToAnchor:self.topBar.leadingAnchor constant:12],
        [row.trailingAnchor constraintEqualToAnchor:self.topBar.trailingAnchor constant:-12],
        [self.bmBar.topAnchor constraintEqualToAnchor:row.bottomAnchor constant:7],
        [self.bmBar.leadingAnchor constraintEqualToAnchor:self.topBar.leadingAnchor constant:10],
        [self.bmBar.trailingAnchor constraintEqualToAnchor:self.topBar.trailingAnchor constant:-10],
        self.bmH,
        [self.bmStack.topAnchor constraintEqualToAnchor:self.bmBar.contentLayoutGuide.topAnchor],
        [self.bmStack.bottomAnchor constraintEqualToAnchor:self.bmBar.contentLayoutGuide.bottomAnchor],
        [self.bmStack.leadingAnchor constraintEqualToAnchor:self.bmBar.contentLayoutGuide.leadingAnchor],
        [self.bmStack.trailingAnchor constraintEqualToAnchor:self.bmBar.contentLayoutGuide.trailingAnchor],
        [self.bmStack.heightAnchor constraintEqualToAnchor:self.bmBar.frameLayoutGuide.heightAnchor],
        [self.bmStack.widthAnchor constraintGreaterThanOrEqualToAnchor:self.bmBar.frameLayoutGuide.widthAnchor],
        [self.topBar.bottomAnchor constraintEqualToAnchor:self.bmBar.bottomAnchor],
        [hair.leadingAnchor constraintEqualToAnchor:self.topBar.leadingAnchor], [hair.trailingAnchor constraintEqualToAnchor:self.topBar.trailingAnchor],
        [hair.bottomAnchor constraintEqualToAnchor:self.topBar.bottomAnchor], [hair.heightAnchor constraintEqualToConstant:0.5],
        [self.fieldBox.heightAnchor constraintEqualToConstant:42],
        [self.fieldIcon.leadingAnchor constraintEqualToAnchor:self.fieldBox.leadingAnchor constant:12],
        [self.fieldIcon.centerYAnchor constraintEqualToAnchor:self.fieldBox.centerYAnchor],
        [self.fieldIcon.widthAnchor constraintEqualToConstant:15], [self.fieldIcon.heightAnchor constraintEqualToConstant:15],
        [f.leadingAnchor constraintEqualToAnchor:self.fieldIcon.trailingAnchor constant:8],
        [f.trailingAnchor constraintEqualToAnchor:self.shieldBtn.leadingAnchor constant:-2],
        [f.topAnchor constraintEqualToAnchor:self.fieldBox.topAnchor], [f.bottomAnchor constraintEqualToAnchor:self.fieldBox.bottomAnchor],
        [self.shieldBtn.trailingAnchor constraintEqualToAnchor:self.reloadBtn.leadingAnchor],
        [self.shieldBtn.centerYAnchor constraintEqualToAnchor:self.fieldBox.centerYAnchor],
        [self.shieldBtn.heightAnchor constraintEqualToConstant:34],
        (self.shieldW = [self.shieldBtn.widthAnchor constraintEqualToConstant:32]),
        [self.reloadBtn.trailingAnchor constraintEqualToAnchor:self.fieldBox.trailingAnchor constant:-4],
        [self.reloadBtn.centerYAnchor constraintEqualToAnchor:self.fieldBox.centerYAnchor],
        (self.reloadW = [self.reloadBtn.widthAnchor constraintEqualToConstant:34]), [self.reloadBtn.heightAnchor constraintEqualToConstant:34],
        [self.loadBar.leadingAnchor constraintEqualToAnchor:self.topBar.leadingAnchor],
        [self.loadBar.trailingAnchor constraintEqualToAnchor:self.topBar.trailingAnchor],
        [self.loadBar.bottomAnchor constraintEqualToAnchor:self.topBar.bottomAnchor],
        [self.webHost.topAnchor constraintEqualToAnchor:self.topBar.bottomAnchor],
        [self.webHost.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.webHost.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.webHost.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.suggest.topAnchor constraintEqualToAnchor:self.topBar.bottomAnchor],
        [self.suggest.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.suggest.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.suggest.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [b.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [b.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-14],
        [b.heightAnchor constraintEqualToConstant:48],
    ]];

    UIBarButtonItem *sp = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    UIImageSymbolConfiguration *ic = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightRegular];
    self.backItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"chevron.backward" withConfiguration:ic] style:UIBarButtonItemStylePlain target:self action:@selector(goBack)];
    self.fwdItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"chevron.forward" withConfiguration:ic] style:UIBarButtonItemStylePlain target:self action:@selector(goForward)];
    self.libItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.down.circle" withConfiguration:ic] style:UIBarButtonItemStylePlain target:self action:@selector(openLibrary)];
    self.bookItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"book" withConfiguration:ic] style:UIBarButtonItemStylePlain target:self action:@selector(openBookmarks)];
    self.bookItem.accessibilityLabel = L(@"المفضلة والسجل");
    self.tabsBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.tabsBtn.frame = CGRectMake(0, 0, 44, 44);
    [self.tabsBtn addTarget:self action:@selector(showTabs) forControlEvents:UIControlEventTouchUpInside];
    [self.tabsBtn addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(tabsHeld:)]];
    self.tabsItem = [[UIBarButtonItem alloc] initWithCustomView:self.tabsBtn];
    self.tabsItem.accessibilityLabel = L(@"الصفحات المفتوحة");
    self.moreItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"ellipsis.circle" withConfiguration:ic] style:UIBarButtonItemStylePlain target:self action:@selector(moreMenu)];
    self.moreItem.accessibilityLabel = L(@"المزيد");
    self.toolbarItems = @[self.backItem, sp, self.fwdItem, sp, self.libItem, sp, self.bookItem, sp, self.tabsItem, sp, self.moreItem];
    compileAdRules(^{ [self applyAdRules]; });
    VGApplyProxy();

    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(jobsChanged) name:VGJobsChanged object:nil];
    [nc addObserver:self selector:@selector(openFromLibrary:) name:@"VGOpenURL" object:nil];
    [nc addObserver:self selector:@selector(refreshHomes) name:VGBookmarksChanged object:nil];
    [nc addObserver:self selector:@selector(updateField) name:VGProxyChanged object:nil];
    [nc addObserver:self selector:@selector(closeAll) name:@"VGCloseAllTabs" object:nil];
    [nc addObserver:self selector:@selector(adblockChanged) name:@"VGAdblockChanged" object:nil];
    [nc addObserver:self selector:@selector(appLeaving) name:UIApplicationWillResignActiveNotification object:nil];
    [nc addObserver:self selector:@selector(appActive) name:UIApplicationDidBecomeActiveNotification object:nil];
    [nc addObserver:self selector:@selector(appLeaving) name:UIApplicationWillTerminateNotification object:nil];
    [nc addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [self restoreTabs];
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"vg_always_private"]) [self newTab:nil lazy:nil priv:YES];
    [self jobsChanged];
}

- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    [self.navigationController setNavigationBarHidden:YES animated:a];
    [self.navigationController setToolbarHidden:self.wide animated:a];
    [self updateField];
}
- (void)viewWillDisappear:(BOOL)a {
    [super viewWillDisappear:a];
    if (self.navigationController.topViewController != self) {
        [self.navigationController setNavigationBarHidden:NO animated:a];
        [self.navigationController setToolbarHidden:YES animated:a];
        [self applyBarLook:NO];
    }
}

- (void)keyboard:(NSNotification *)n {
    CGRect k = [self.view convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
    CGFloat cover = MAX(0, self.view.bounds.size.height - k.origin.y);
    self.suggest.contentInset = UIEdgeInsetsMake(0, 0, cover, 0);
    self.suggest.scrollIndicatorInsets = self.suggest.contentInset;
}
- (void)appLeaving { [self saveTabs]; }

// رابط منسوخ: عند فتح التطبيق نعرض شريطاً صغيراً «فتح الرابط المنسوخ» (لا نقرأ الحافظة إلا إذا ضغطه)
- (void)appActive {
    UIPasteboard *pb = UIPasteboard.generalPasteboard;
    NSInteger cc = pb.changeCount;
    if (cc == [NSUserDefaults.standardUserDefaults integerForKey:@"vg_clip_seen"] || !pb.hasURLs) return;
    [NSUserDefaults.standardUserDefaults setInteger:cc forKey:@"vg_clip_seen"];
    if (!self.clipBanner) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.backgroundColor = VGInk;
        b.tintColor = UIColor.systemBackgroundColor;
        [b setTitleColor:UIColor.systemBackgroundColor forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        [b setImage:[UIImage systemImageNamed:@"link"] forState:UIControlStateNormal];
        [b setTitle:L(@"  فتح الرابط المنسوخ") forState:UIControlStateNormal];
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 18, 0, 18);
        b.layer.cornerRadius = 20;
        b.layer.shadowOpacity = 0.2; b.layer.shadowRadius = 10; b.layer.shadowOffset = CGSizeMake(0, 4);
        b.translatesAutoresizingMaskIntoConstraints = NO;
        [b addTarget:self action:@selector(clipTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:b];
        [NSLayoutConstraint activateConstraints:@[
            [b.topAnchor constraintEqualToAnchor:self.topBar.bottomAnchor constant:10],
            [b.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
            [b.heightAnchor constraintEqualToConstant:40]]];
        self.clipBanner = b;
    }
    [self.view bringSubviewToFront:self.clipBanner];
    self.clipBanner.alpha = 0; self.clipBanner.hidden = NO;
    [UIView animateWithDuration:0.25 animations:^{ self.clipBanner.alpha = 1; }];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideClip) object:nil];
    [self performSelector:@selector(hideClip) withObject:nil afterDelay:7];
}
- (void)hideClip { [UIView animateWithDuration:0.25 animations:^{ self.clipBanner.alpha = 0; } completion:^(BOOL f) { self.clipBanner.hidden = YES; }]; }
- (void)clipTapped {
    [self hideClip];
    NSString *s = UIPasteboard.generalPasteboard.URL.absoluteString ?: UIPasteboard.generalPasteboard.string;
    if (!s.length) return;
    // صفحة جديدة حتى لا تضيع الصفحة الحالية
    if ([self onWebPage]) [self newTab:nil lazy:nil priv:self.current.priv];
    [self go:s];
}

#pragma mark - اختصارات لوحة المفاتيح (الماك والآيباد)

- (BOOL)canBecomeFirstResponder { return YES; }
- (NSArray<UIKeyCommand *> *)keyCommands {
    UIKeyCommand *(^k)(NSString *, UIKeyModifierFlags, SEL, NSString *) = ^UIKeyCommand *(NSString *in, UIKeyModifierFlags m, SEL a, NSString *t) {
        UIKeyCommand *c = [UIKeyCommand keyCommandWithInput:in modifierFlags:m action:a];
        c.discoverabilityTitle = t;
        if ([c respondsToSelector:@selector(setWantsPriorityOverSystemBehavior:)]) c.wantsPriorityOverSystemBehavior = YES;
        return c;
    };
    UIKeyModifierFlags cmd = UIKeyModifierCommand, sh = UIKeyModifierCommand | UIKeyModifierShift;
    return @[k(@"t", cmd, @selector(kNewTab), L(@"صفحة جديدة")),
             k(@"n", sh, @selector(kPrivTab), L(@"صفحة خفية جديدة")),
             k(@"w", cmd, @selector(kClose), L(@"إغلاق الصفحة")),
             k(@"l", cmd, @selector(focusAddress), L(@"خانة العنوان")),
             k(@"r", cmd, @selector(reloadOrStop), L(@"تحديث")),
             k(@"[", cmd, @selector(goBack), L(@"رجوع")),
             k(@"]", cmd, @selector(goForward), L(@"تقدّم")),
             k(@"d", cmd, @selector(kFav), L(@"إضافة إلى المفضلة")),
             k(@"y", cmd, @selector(openHistory), L(@"السجل")),
             k(@"b", sh, @selector(kToggleBar), L(@"شريط المفضلة")),
             k(@"b", UIKeyModifierCommand | UIKeyModifierAlternate, @selector(openBookmarks), L(@"المفضلة")),
             k(@"\\", sh, @selector(showTabs), L(@"عرض الصفحات")),
             k(@"j", sh, @selector(openLibrary), L(@"التحميلات")),
             k(@"f", cmd, @selector(kFind), L(@"البحث في الصفحة")),
             k(@"s", sh, @selector(deepScan), L(@"فحص الصفحة عن فيديو")),
             k(UIKeyInputEscape, 0, @selector(cancelEditing), L(@"إلغاء")),
             k(@"t", sh, @selector(reopenClosed), L(@"إعادة فتح الصفحة المغلقة")),
             k(@"\t", UIKeyModifierControl, @selector(kNextTab), L(@"الصفحة التالية")),
             k(@"\t", UIKeyModifierControl | UIKeyModifierShift, @selector(kPrevTab), L(@"الصفحة السابقة")),
             k(@"1", cmd, @selector(selectTabNumber:), L(@"الصفحة 1")), k(@"2", cmd, @selector(selectTabNumber:), L(@"الصفحة 2")),
             k(@"3", cmd, @selector(selectTabNumber:), L(@"الصفحة 3")), k(@"4", cmd, @selector(selectTabNumber:), L(@"الصفحة 4")),
             k(@"5", cmd, @selector(selectTabNumber:), L(@"الصفحة 5")), k(@"9", cmd, @selector(selectTabNumber:), L(@"آخر صفحة"))];
}
- (void)kNewTab { [self newTab:nil lazy:nil priv:NO]; [self focusAddress]; }
- (void)kPrivTab { [self newTab:nil lazy:nil priv:YES]; [self focusAddress]; }
- (void)kClose { [self closeTab:self.current]; }
- (void)kFav { if ([self onWebPage] && [VGStore.shared bookmarkIndex:self.current.web.URL.absoluteString] == NSNotFound) [self saveBookmarkPrompt]; }
- (void)kFind { WKWebView *w = self.current.web; if ([w respondsToSelector:@selector(findInteraction)]) [w.findInteraction presentFindNavigatorShowingReplace:NO]; }
- (BOOL)currentIsPrivate { return self.current.priv; }

#pragma mark - الشاشات الكبيرة: شريط الصفحات وشريط المفضلة

static BOOL largeDevice(void) { return VGIsMac() || UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    BOOL w = VGIsMac() || self.view.bounds.size.width >= 700;
    if (w != self.wide || !self.laidOut) { self.laidOut = YES; self.wide = w; [self applyLayout]; }
}
- (BOOL)bmBarOn { NSNumber *v = [NSUserDefaults.standardUserDefaults objectForKey:@"vg_bmbar"]; return v ? v.boolValue : YES; }
- (void)applyLayout {
    BOOL w = self.wide;
    self.leftStack.hidden = !w;
    self.rightStack.hidden = !w;
    self.stripH.constant = w ? 38 : 0;
    self.strip.hidden = !w;
    self.reloadW.constant = w ? 0 : 34;
    self.reloadBtn.hidden = w;
    self.cancelBtn.hidden = YES;
    if (self.navigationController.topViewController == self) [self.navigationController setToolbarHidden:w animated:NO];
    [self rebuildStrip];
    [self rebuildBookmarksBar];
    [self updateNav];
}
- (void)rebuildBookmarksBar {
    BOOL show = self.wide && [self bmBarOn] && VGStore.shared.bookmarks.count;
    self.bmH.constant = show ? 30 : 0;
    self.bmBar.hidden = !show;
    for (UIView *v in self.bmStack.arrangedSubviews) { [self.bmStack removeArrangedSubview:v]; [v removeFromSuperview]; }
    if (!show) return;
    NSUInteger i = 0;
    for (NSDictionary *b in VGStore.shared.bookmarks) {
        UIButton *x = [UIButton buttonWithType:UIButtonTypeSystem];
        NSString *t = b[@"title"];
        if (t.length > 22) t = [[t substringToIndex:22] stringByAppendingString:@"…"];
        [x setTitle:[@" " stringByAppendingString:t ?: @""] forState:UIControlStateNormal];
        x.titleLabel.font = [UIFont systemFontOfSize:13];
        x.tintColor = self.current.priv ? UIColor.whiteColor : UIColor.labelColor;
        [x setTitleColor:x.tintColor forState:UIControlStateNormal];
        NSString *host = [NSURL URLWithString:b[@"url"]].host;
        [x setImage:[VGSiteIcon(host, 16) imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] forState:UIControlStateNormal];
        VGFavicon(host, ^(UIImage *img) {
            UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(16, 16)];
            UIImage *small = [r imageWithActions:^(UIGraphicsImageRendererContext *c) { [img drawInRect:CGRectMake(0, 0, 16, 16)]; }];
            [x setImage:[small imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] forState:UIControlStateNormal];
        });
        x.contentEdgeInsets = UIEdgeInsetsMake(0, 8, 0, 8);
        x.layer.cornerRadius = 8;
        x.tag = i++;
        [x addTarget:self action:@selector(bmTapped:) forControlEvents:UIControlEventTouchUpInside];
        [x addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(bmHeld:)]];
        [x.heightAnchor constraintEqualToConstant:28].active = YES;
        [self.bmStack addArrangedSubview:x];
    }
    UIView *spacer = [UIView new];
    [spacer setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [self.bmStack addArrangedSubview:spacer];
}
- (void)bmTapped:(UIButton *)b {
    if (b.tag >= (NSInteger)VGStore.shared.bookmarks.count) return;
    NSString *u = VGStore.shared.bookmarks[b.tag][@"url"];
    [self openURLString:u mode:0];
}
- (void)bmHeld:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || g.view.tag >= (NSInteger)VGStore.shared.bookmarks.count) return;
    NSDictionary *b = VGStore.shared.bookmarks[g.view.tag];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:b[@"title"] message:b[@"url"] preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:L(@"فتح في صفحة جديدة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self openURLString:b[@"url"] mode:1]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"فتح في صفحة خفية") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self openURLString:b[@"url"] mode:2]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حذف من المفضلة") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { [VGStore.shared removeBookmark:b[@"url"]]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = g.view; a.popoverPresentationController.sourceRect = g.view.bounds;
    [self presentViewController:a animated:YES completion:nil];
}

// شريط الصفحات: بطاقة لكل صفحة فيها أيقونة الموقع والعنوان وزر إغلاق
- (void)stripSoon {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(rebuildStrip) object:nil];
    [self performSelector:@selector(rebuildStrip) withObject:nil afterDelay:0.3];
}
- (void)rebuildStrip {
    if (!self.wide) return;
    for (UIView *v in self.stripStack.arrangedSubviews) { [self.stripStack removeArrangedSubview:v]; [v removeFromSuperview]; }
    BOOL privMode = self.current.priv;
    CGFloat avail = MAX(300, self.strip.bounds.size.width - 50);
    NSUInteger n = 0; for (VGTab *t in self.tabs) if (t.priv == privMode) n++;
    CGFloat cw = MAX(120, MIN(230, (avail / MAX(n, 1)) - 6));
    NSUInteger idx = 0;
    UIView *curChip = nil;
    for (VGTab *t in self.tabs) {
        idx++;
        if (t.priv != privMode) continue;
        BOOL cur = t == self.current;
        UIView *chip = [UIView new];
        chip.tag = idx - 1;
        chip.layer.cornerRadius = 10; chip.layer.cornerCurve = kCACornerCurveContinuous;
        chip.backgroundColor = cur ? (privMode ? [UIColor colorWithWhite:1 alpha:0.2] : UIColor.secondarySystemBackgroundColor) : UIColor.clearColor;
        if (cur && !privMode) { chip.layer.borderWidth = 0.5; chip.layer.borderColor = UIColor.separatorColor.CGColor; }
        UIImageView *ic = [[UIImageView alloc] initWithImage:t.host.length ? VGSiteIcon(t.host, 32) : [UIImage systemImageNamed:privMode ? @"eyeglasses" : @"house"]];
        ic.tintColor = UIColor.secondaryLabelColor;
        ic.layer.cornerRadius = 4; ic.clipsToBounds = YES;
        ic.translatesAutoresizingMaskIntoConstraints = NO;
        NSString *host = t.host;
        if (host.length) VGFavicon(host, ^(UIImage *img) { ic.image = img; });
        UILabel *lb = [UILabel new];
        lb.text = t.displayTitle;
        lb.font = [UIFont systemFontOfSize:12.5 weight:cur ? UIFontWeightSemibold : UIFontWeightRegular];
        lb.textColor = privMode ? UIColor.whiteColor : (cur ? UIColor.labelColor : UIColor.secondaryLabelColor);
        lb.translatesAutoresizingMaskIntoConstraints = NO;
        UIButton *x = [UIButton buttonWithType:UIButtonTypeSystem];
        [x setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:10 weight:UIImageSymbolWeightBold]] forState:UIControlStateNormal];
        x.tintColor = privMode ? UIColor.whiteColor : UIColor.secondaryLabelColor;
        x.tag = idx - 1;
        [x addTarget:self action:@selector(chipClose:) forControlEvents:UIControlEventTouchUpInside];
        x.translatesAutoresizingMaskIntoConstraints = NO;
        [chip addSubview:ic]; [chip addSubview:lb]; [chip addSubview:x];
        [NSLayoutConstraint activateConstraints:@[
            [chip.widthAnchor constraintEqualToConstant:cw], [chip.heightAnchor constraintEqualToConstant:32],
            [ic.leadingAnchor constraintEqualToAnchor:chip.leadingAnchor constant:10], [ic.centerYAnchor constraintEqualToAnchor:chip.centerYAnchor],
            [ic.widthAnchor constraintEqualToConstant:16], [ic.heightAnchor constraintEqualToConstant:16],
            [lb.leadingAnchor constraintEqualToAnchor:ic.trailingAnchor constant:7], [lb.centerYAnchor constraintEqualToAnchor:chip.centerYAnchor],
            [lb.trailingAnchor constraintEqualToAnchor:x.leadingAnchor constant:-2],
            [x.trailingAnchor constraintEqualToAnchor:chip.trailingAnchor constant:-4], [x.centerYAnchor constraintEqualToAnchor:chip.centerYAnchor],
            [x.widthAnchor constraintEqualToConstant:24], [x.heightAnchor constraintEqualToConstant:24]]];
        [chip setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [chip addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(chipTapped:)]];
        [chip addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(chipHeld:)]];
        [self.stripStack addArrangedSubview:chip];
        if (cur) curChip = chip;
    }
    UIButton *plus = [UIButton buttonWithType:UIButtonTypeSystem];
    [plus setImage:[UIImage systemImageNamed:@"plus" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    plus.tintColor = privMode ? UIColor.whiteColor : UIColor.labelColor;
    [plus addTarget:self action:@selector(kNewTabSameMode) forControlEvents:UIControlEventTouchUpInside];
    [plus.widthAnchor constraintEqualToConstant:32].active = YES; [plus.heightAnchor constraintEqualToConstant:32].active = YES;
    plus.accessibilityLabel = L(@"صفحة جديدة");
    [self.stripStack addArrangedSubview:plus];
    UIView *spacer = [UIView new];
    [spacer setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    [self.stripStack addArrangedSubview:spacer];
    if (curChip) dispatch_async(dispatch_get_main_queue(), ^{ [self.strip layoutIfNeeded]; [self.strip scrollRectToVisible:[self.strip convertRect:curChip.bounds fromView:curChip] animated:NO]; });
}
- (VGTab *)tabAtTag:(NSInteger)i { return (i >= 0 && i < (NSInteger)self.tabs.count) ? self.tabs[i] : nil; }
- (void)chipTapped:(UITapGestureRecognizer *)g { VGTab *t = [self tabAtTag:g.view.tag]; if (t) { [self snapCurrent:nil]; [self switchTo:t]; } }
- (void)chipClose:(UIButton *)b { VGTab *t = [self tabAtTag:b.tag]; if (t) [self closeTab:t]; }
- (void)chipHeld:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    VGTab *t = [self tabAtTag:g.view.tag];
    if (!t) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:t.displayTitle message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSString *u = t.web.URL.absoluteString ?: t.pending.URL.absoluteString;
    if (u.length && ![u isEqualToString:@"about:blank"]) {
        [a addAction:[UIAlertAction actionWithTitle:L(@"نسخ الرابط") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { UIPasteboard.generalPasteboard.string = u; }]];
        [a addAction:[UIAlertAction actionWithTitle:L(@"تكرار الصفحة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self openURLString:u mode:t.priv ? 2 : 1]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إغلاق الصفحة") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { [self closeTab:t]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إغلاق الصفحات الأخرى") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) {
        for (VGTab *o in [self.tabs copy]) if (o != t && o.priv == t.priv) [self closeTab:o]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = g.view; a.popoverPresentationController.sourceRect = g.view.bounds;
    [self presentViewController:a animated:YES completion:nil];
}
- (void)kNewTabSameMode { [self newTab:nil lazy:nil priv:self.current.priv]; [self focusAddress]; }
- (void)goHome { [self.current.found removeAllObjects]; [self updateGrab]; [self.current.web loadHTMLString:VGHomeHTML(self.current.priv) baseURL:nil]; }
- (void)toggleFavorite {
    if (![self onWebPage]) return;
    NSString *u = self.current.web.URL.absoluteString;
    if ([VGStore.shared bookmarkIndex:u] != NSNotFound) { [VGStore.shared removeBookmark:u]; [self showToast:L(@"أُزيل من المفضلة")]; [self updateNav]; }
    else [self saveBookmarkPrompt];
}
- (void)updateShieldBtn {
    BOOL off = [self onWebPage] && VGShieldOffFor(self.current.web.URL.host);
    BOOL any = VGShieldAds() || VGShieldPopups() || VGShieldSticky();
    NSString *icon = (off || !any) ? @"shield.slash" : (self.blockedCount ? @"checkmark.shield.fill" : @"checkmark.shield");
    [self.shieldBtn setImage:[UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    self.shieldBtn.tintColor = self.current.priv ? UIColor.whiteColor : ((off || !any) ? UIColor.secondaryLabelColor : UIColor.systemGreenColor);
}
// إعادة فتح آخر صفحة مغلقة
- (void)reopenClosed {
    NSDictionary *d = self.closedTabs.lastObject;
    if (!d) { [self showToast:L(@"لا توجد صفحات مغلقة")]; return; }
    [self.closedTabs removeLastObject];
    [self newTab:[NSURLRequest requestWithURL:[NSURL URLWithString:d[@"url"]]] lazy:nil priv:[d[@"priv"] boolValue]];
}
- (void)selectTabNumber:(UIKeyCommand *)c {
    NSInteger n = c.input.integerValue;
    NSMutableArray *same = [NSMutableArray array];
    for (VGTab *t in self.tabs) if (t.priv == self.current.priv) [same addObject:t];
    if (!same.count) return;
    VGTab *t = (n == 9 || n > (NSInteger)same.count) ? same.lastObject : same[n - 1];
    [self switchTo:t];
}
- (void)cycleTab:(NSInteger)dir {
    NSMutableArray *same = [NSMutableArray array];
    for (VGTab *t in self.tabs) if (t.priv == self.current.priv) [same addObject:t];
    if (same.count < 2) return;
    NSInteger i = [same indexOfObject:self.current];
    [self switchTo:same[(i + dir + same.count) % same.count]];
}
- (void)kNextTab { [self cycleTab:1]; }
- (void)kPrevTab { [self cycleTab:-1]; }
- (void)kToggleBar {
    if (!self.wide) { [self openBookmarks]; return; }
    [NSUserDefaults.standardUserDefaults setBool:![self bmBarOn] forKey:@"vg_bmbar"];
    [self rebuildBookmarksBar];
}
- (void)focusAddress { [self.urlField becomeFirstResponder]; }

#pragma mark - الصفحات

// حفظ الصفحات: كل الصفحات (العادية والخفية) تبقى بعد إغلاق التطبيق، مع سجل الرجوع والصورة المصغرة
static NSString *tabsDir(void) {
    NSString *d = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"VG/tabs"];
    [NSFileManager.defaultManager createDirectoryAtPath:d withIntermediateDirectories:YES attributes:nil error:nil];
    return d;
}
static BOOL keepPrivate(void) { NSNumber *v = [NSUserDefaults.standardUserDefaults objectForKey:@"vg_keep_private"]; return v ? v.boolValue : YES; }

- (void)saveTabsSoon {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(saveTabs) object:nil];
    [self performSelector:@selector(saveTabs) withObject:nil afterDelay:0.8];
}
- (void)saveTabs {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(saveTabs) object:nil];
    NSMutableArray *list = [NSMutableArray array];
    NSUInteger cur = 0;
    NSMutableSet *keepFiles = [NSMutableSet set];
    for (VGTab *t in self.tabs) {
        if (t.priv && !keepPrivate()) continue;
        if (!t.tid) t.tid = NSUUID.UUID.UUIDString;
        if (t == self.current) cur = list.count;
        NSString *u = t.web.URL.absoluteString ?: t.pending.URL.absoluteString;
        if ([u isEqualToString:@"about:blank"]) u = nil;
        NSString *title = t.web.title.length ? t.web.title : t.savedTitle;
        [list addObject:@{@"id": t.tid, @"url": u ?: @"", @"title": title ?: @"", @"priv": @(t.priv), @"desk": @(t.desktop)}];
        // سجل الرجوع والتقدم (من نظام الآيفون 15)
        id state = nil;
        if ([t.web respondsToSelector:@selector(interactionState)] && t.web.URL && u) state = t.web.interactionState;
        if (!state) state = t.pendingState;
        NSString *sp = [tabsDir() stringByAppendingPathComponent:[t.tid stringByAppendingString:@".state"]];
        if ([state isKindOfClass:NSData.class]) { [(NSData *)state writeToFile:sp atomically:YES]; [keepFiles addObject:sp.lastPathComponent]; }
        else if (state) {
            NSData *d = [NSKeyedArchiver archivedDataWithRootObject:state requiringSecureCoding:NO error:nil];
            if (d) { [d writeToFile:[sp stringByAppendingString:@"k"] atomically:YES]; [keepFiles addObject:[sp.lastPathComponent stringByAppendingString:@"k"]]; }
        }
        NSString *ip = [tabsDir() stringByAppendingPathComponent:[t.tid stringByAppendingString:@".jpg"]];
        if (t.thumb) {
            if (![NSFileManager.defaultManager fileExistsAtPath:ip] || t.thumb.accessibilityHint == nil) {
                [UIImageJPEGRepresentation(t.thumb, 0.7) writeToFile:ip atomically:YES];
                t.thumb.accessibilityHint = @"saved";
            }
            [keepFiles addObject:ip.lastPathComponent];
        }
    }
    NSData *d = [NSJSONSerialization dataWithJSONObject:@{@"tabs": list, @"cur": @(cur)} options:0 error:nil];
    [d writeToFile:[tabsDir() stringByAppendingPathComponent:@"tabs.json"] atomically:YES];
    // حذف ملفات الصفحات المغلقة
    for (NSString *f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:tabsDir() error:nil])
        if (![f isEqualToString:@"tabs.json"] && ![keepFiles containsObject:f]) [NSFileManager.defaultManager removeItemAtPath:[tabsDir() stringByAppendingPathComponent:f] error:nil];
}
- (void)restoreTabs {
    NSData *d = [NSData dataWithContentsOfFile:[tabsDir() stringByAppendingPathComponent:@"tabs.json"]];
    NSDictionary *s = d ? VGCleanJSON([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
    NSArray *list = [s isKindOfClass:NSDictionary.class] && [s[@"tabs"] isKindOfClass:NSArray.class] ? s[@"tabs"] : nil;
    if (!list) {   // ترحيل من الإصدارات السابقة
        NSDictionary *old = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"vg_tabs"];
        NSMutableArray *m = [NSMutableArray array];
        for (id u in ([old[@"urls"] isKindOfClass:NSArray.class] ? old[@"urls"] : @[])) [m addObject:@{@"url": [u isKindOfClass:NSString.class] ? u : @""}];
        list = m; s = @{@"cur": old[@"cur"] ?: @0};
    }
    NSMutableArray *made = [NSMutableArray array];
    for (NSDictionary *e in list) {
        if (![e isKindOfClass:NSDictionary.class]) continue;
        BOOL priv = [e[@"priv"] boolValue];
        if (priv && !keepPrivate()) continue;
        NSString *us = [e[@"url"] isKindOfClass:NSString.class] ? e[@"url"] : @"";
        NSURL *u = us.length ? [NSURL URLWithString:us] : nil;
        VGTab *t = [self newTab:nil lazy:[NSURLRequest requestWithURL:u ?: [NSURL URLWithString:@"about:blank"]] priv:priv];
        if (!u) t.pending = nil;
        t.tid = [e[@"id"] isKindOfClass:NSString.class] ? e[@"id"] : NSUUID.UUID.UUIDString;
        t.savedTitle = [e[@"title"] isKindOfClass:NSString.class] ? e[@"title"] : nil;
        t.desktop = [e[@"desk"] boolValue];
        if (t.desktop) t.web.customUserAgent = kDesktopUA;
        NSString *sp = [tabsDir() stringByAppendingPathComponent:[t.tid stringByAppendingString:@".state"]];
        NSData *st = [NSData dataWithContentsOfFile:sp];
        if (st) t.pendingState = st;
        else {
            NSData *ka = [NSData dataWithContentsOfFile:[sp stringByAppendingString:@"k"]];
            if (ka) {
                NSKeyedUnarchiver *un = [[NSKeyedUnarchiver alloc] initForReadingFromData:ka error:nil];
                un.requiresSecureCoding = NO;
                t.pendingState = [un decodeObjectForKey:NSKeyedArchiveRootObjectKey];
            }
        }
        UIImage *img = [UIImage imageWithContentsOfFile:[tabsDir() stringByAppendingPathComponent:[t.tid stringByAppendingString:@".jpg"]]];
        if (img) { img.accessibilityHint = @"saved"; t.thumb = img; }
        [made addObject:t];
    }
    if (!made.count) { [self newTab:nil lazy:nil priv:NO]; return; }
    NSUInteger cur = MIN([s[@"cur"] unsignedIntegerValue], made.count - 1);
    [self switchTo:made[cur]];
}
// فتح صفحة محفوظة: نرجع سجلها كاملاً إن وجد، وإلا نحمّل رابطها
- (void)loadPending:(VGTab *)t {
    id st = t.pendingState; NSURLRequest *r = t.pending;
    t.pendingState = nil; t.pending = nil;
    if (st && [t.web respondsToSelector:@selector(setInteractionState:)]) {
        @try { t.web.interactionState = st; if (t.web.URL || t.web.isLoading) return; } @catch (NSException *e) {}
    }
    if (r) [t.web loadRequest:r];
}
- (VGTab *)newTab:(NSURLRequest *)req { return [self newTab:req lazy:nil priv:self.current.priv]; }
- (VGTab *)newTab:(NSURLRequest *)req lazy:(NSURLRequest *)lazy priv:(BOOL)priv {
    VGTab *t = [VGTab new];
    t.owner = self;
    t.priv = priv;
    t.found = [NSMutableArray array];
    WKWebViewConfiguration *cfg = [WKWebViewConfiguration new];
    if (priv) cfg.websiteDataStore = VGPrivateStore();
    cfg.allowsInlineMediaPlayback = YES;
    cfg.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    [self installScripts:cfg.userContentController];
    [cfg.userContentController addScriptMessageHandler:t name:@"vg"];
    if (adblockOn() && gAdRules) [cfg.userContentController addContentRuleList:gAdRules];
    cfg.preferences.javaScriptCanOpenWindowsAutomatically = NO;
    WKWebView *w = [[WKWebView alloc] initWithFrame:CGRectZero configuration:cfg];
    t.desktop = largeDevice();   // الماك والآيباد: نسخة الكمبيوتر من المواقع مثل سفاري وكروم
    w.customUserAgent = t.desktop ? kDesktopUA : VGUserAgent;
    w.navigationDelegate = self;
    w.UIDelegate = self;
    w.allowsBackForwardNavigationGestures = YES;
    w.allowsLinkPreview = NO;
    w.translatesAutoresizingMaskIntoConstraints = NO;
    if ([w respondsToSelector:@selector(setFindInteractionEnabled:)]) w.findInteractionEnabled = YES;
    double zoom = [NSUserDefaults.standardUserDefaults doubleForKey:@"vg_zoom"];
    if (zoom > 0.3) w.pageZoom = zoom;
    UIRefreshControl *rc = [UIRefreshControl new];
    [rc addTarget:self action:@selector(pulled:) forControlEvents:UIControlEventValueChanged];
    w.scrollView.refreshControl = rc;
    [w addObserver:self forKeyPath:@"estimatedProgress" options:NSKeyValueObservingOptionNew context:nil];
    [w addObserver:self forKeyPath:@"loading" options:NSKeyValueObservingOptionNew context:nil];
    t.web = w;
    [self.tabs addObject:t];
    t.tid = NSUUID.UUID.UUIDString;
    [w addObserver:self forKeyPath:@"URL" options:NSKeyValueObservingOptionNew context:nil];
    [w addObserver:self forKeyPath:@"title" options:NSKeyValueObservingOptionNew context:nil];
    if (lazy) { t.pending = lazy; [self updateTabsItem]; return t; }
    [self switchTo:t];
    if (req) [w loadRequest:req]; else [w loadHTMLString:VGHomeHTML(priv) baseURL:nil];
    [self updateTabsItem];
    [self saveTabs];
    return t;
}
- (void)pulled:(UIRefreshControl *)rc {
    [rc endRefreshing];
    if ([self onWebPage]) [self.current.web reload];
    else [self.current.web loadHTMLString:VGHomeHTML(self.current.priv) baseURL:nil];
}

- (void)switchTo:(VGTab *)t {
    if (!t) return;
    [self.current.web removeFromSuperview];
    self.current = t;
    if (t.pending || t.pendingState) [self loadPending:t];
    else if (!t.web.URL && !t.web.isLoading) [t.web loadHTMLString:VGHomeHTML(t.priv) baseURL:nil];
    [self.webHost addSubview:t.web];
    [NSLayoutConstraint activateConstraints:@[
        [t.web.topAnchor constraintEqualToAnchor:self.webHost.topAnchor],
        [t.web.bottomAnchor constraintEqualToAnchor:self.webHost.bottomAnchor],
        [t.web.leadingAnchor constraintEqualToAnchor:self.webHost.leadingAnchor],
        [t.web.trailingAnchor constraintEqualToAnchor:self.webHost.trailingAnchor],
    ]];
    [self showAddress];
    self.loadBar.hidden = t.web.estimatedProgress >= 1 || !t.web.isLoading;
    [self updateGrab];
    [self updateNav];
    [self updateField];
    [self saveTabs];
}

- (void)closeTab:(VGTab *)t {
    if (![self.tabs containsObject:t]) return;
    NSString *cu = t.web.URL.absoluteString ?: t.pending.URL.absoluteString;
    if ([cu hasPrefix:@"http"]) { [self.closedTabs addObject:@{@"url": cu, @"priv": @(t.priv)}]; if (self.closedTabs.count > 20) [self.closedTabs removeObjectAtIndex:0]; }
    [t.web stopLoading];
    [t.web removeObserver:self forKeyPath:@"estimatedProgress"];
    [t.web removeObserver:self forKeyPath:@"loading"];
    [t.web removeObserver:self forKeyPath:@"URL"];
    [t.web removeObserver:self forKeyPath:@"title"];
    [t.web.configuration.userContentController removeScriptMessageHandlerForName:@"vg"];
    [t.web removeFromSuperview];
    NSUInteger i = [self.tabs indexOfObject:t];
    [self.tabs removeObject:t];
    BOOL anyPriv = NO; for (VGTab *x in self.tabs) if (x.priv) anyPriv = YES;
    if (!anyPriv) VGForgetPrivateStore();   // آخر صفحة خفية: تُمسح كوكيزها وبياناتها
    if (!self.tabs.count) { self.current = nil; [self newTab:nil lazy:nil priv:NO]; return; }
    if (self.current == t) {
        self.current = nil;
        VGTab *next = nil;
        for (NSInteger k = MIN(i, self.tabs.count - 1); k >= 0; k--) if (self.tabs[k].priv == t.priv) { next = self.tabs[k]; break; }
        [self switchTo:next ?: self.tabs[MIN(i, self.tabs.count - 1)]];
    }
    [self updateTabsItem];
    [self saveTabs];
}
- (void)closeAll { for (VGTab *t in [self.tabs copy]) [self closeTab:t]; }

- (void)updateTabsItem {
    NSUInteger n = 0;
    for (VGTab *t in self.tabs) if (t.priv == self.current.priv) n++;
    [self.tabsBtn setImage:tabsGlyph(MAX(n, 1)) forState:UIControlStateNormal];
    [self.wTabs setImage:tabsGlyph(MAX(n, 1)) forState:UIControlStateNormal];
    [self stripSoon];
}

- (void)updateNav {
    self.backItem.enabled = self.current.web.canGoBack;
    self.fwdItem.enabled = self.current.web.canGoForward;
    UIImageSymbolConfiguration *c = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold];
    [self.reloadBtn setImage:[UIImage systemImageNamed:self.current.web.isLoading ? @"xmark" : @"arrow.clockwise" withConfiguration:c] forState:UIControlStateNormal];
    self.reloadBtn.hidden = self.wide || ![self onWebPage] || self.urlField.isEditing;
    self.wBack.enabled = self.current.web.canGoBack;
    self.wFwd.enabled = self.current.web.canGoForward;
    [self.wReload setImage:[UIImage systemImageNamed:self.current.web.isLoading ? @"xmark" : @"arrow.clockwise" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightMedium]] forState:UIControlStateNormal];
    BOOL fav = [self onWebPage] && [VGStore.shared bookmarkIndex:self.current.web.URL.absoluteString] != NSNotFound;
    [self.wStar setImage:[UIImage systemImageNamed:fav ? @"star.fill" : @"star" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightMedium]] forState:UIControlStateNormal];
    self.wStar.tintColor = fav ? UIColor.systemYellowColor : nil;
    [self updateShieldBtn];
}

// شكل الأشرطة: فاتح رسمي في العادي، بنفسجي داكن في الخفي
- (void)applyBarLook:(BOOL)priv {
    UINavigationController *nav = self.navigationController;
    UIToolbarAppearance *ta = [UIToolbarAppearance new];
    if (priv) { [ta configureWithOpaqueBackground]; ta.backgroundColor = VGPrivColor; ta.shadowColor = UIColor.clearColor; }
    else [ta configureWithDefaultBackground];
    nav.toolbar.standardAppearance = ta;
    if ([nav.toolbar respondsToSelector:@selector(setScrollEdgeAppearance:)]) nav.toolbar.scrollEdgeAppearance = ta;
    nav.toolbar.tintColor = priv ? UIColor.whiteColor : VGInk;
}
- (void)updateField {
    BOOL priv = self.current.priv, vpn = VGProxyOn();
    self.topBar.backgroundColor = priv ? VGPrivColor : UIColor.systemBackgroundColor;
    self.fieldBox.backgroundColor = priv ? [UIColor colorWithWhite:1 alpha:0.13] : UIColor.tertiarySystemFillColor;
    self.urlField.textColor = priv ? UIColor.whiteColor : UIColor.labelColor;
    self.urlField.tintColor = priv ? UIColor.whiteColor : VGAccent;
    self.reloadBtn.tintColor = priv ? UIColor.whiteColor : UIColor.secondaryLabelColor;
    self.cancelBtn.tintColor = priv ? UIColor.whiteColor : VGInk;
    for (UIView *v in [self.leftStack.arrangedSubviews arrayByAddingObjectsFromArray:self.rightStack.arrangedSubviews]) if (v != self.wStar) v.tintColor = priv ? UIColor.whiteColor : VGInk;
    NSString *ph = priv ? L(@"بحث خفي أو رابط") : L(@"ابحث أو اكتب رابطاً");
    self.urlField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:ph attributes:@{NSForegroundColorAttributeName: priv ? [UIColor colorWithWhite:1 alpha:0.55] : UIColor.placeholderTextColor}];
    BOOL page = [self onWebPage];
    NSString *icon = vpn ? @"lock.shield.fill" : (priv ? @"eyeglasses" : (!page ? @"magnifyingglass" : (self.current.web.hasOnlySecureContent ? @"lock.fill" : @"exclamationmark.triangle")));
    self.fieldIcon.image = [UIImage systemImageNamed:icon];
    self.fieldIcon.tintColor = vpn ? UIColor.systemGreenColor : (priv ? [UIColor colorWithWhite:1 alpha:0.8] : UIColor.secondaryLabelColor);
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    if (self.navigationController.topViewController == self) [self applyBarLook:priv];
    [self updateTabsItem];
}
- (UIStatusBarStyle)preferredStatusBarStyle { return self.current.priv ? UIStatusBarStyleLightContent : UIStatusBarStyleDefault; }

// خارج الكتابة: اسم الموقع فقط في الوسط مثل سفاري
- (void)showAddress {
    if (self.urlField.isEditing) return;
    self.urlField.textAlignment = NSTextAlignmentCenter;
    self.urlField.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    self.urlField.text = [self onWebPage] ? shortHost(self.current.web.URL.host ?: @"") : @"";
    [self setNeedsStatusBarAppearanceUpdate];
}

#pragma mark - عارض الصفحات

- (void)snapCurrent:(void (^)(void))done {
    VGTab *t = self.current;
    WKSnapshotConfiguration *c = [WKSnapshotConfiguration new];
    c.snapshotWidth = @(360);
    if (!t.web.window) { if (done) done(); return; }
    [t.web takeSnapshotWithConfiguration:c completionHandler:^(UIImage *img, NSError *e) {
        if (img) { t.thumb = img; [self saveTabsSoon]; }
        if (done) done();
    }];
}
- (void)showTabs {
    [self.urlField resignFirstResponder];
    [self snapCurrent:^{
        TabsVC *tv = [TabsVC new];
        tv.browser = self;
        tv.showPrivate = self.current.priv;
        UIViewController *w = VGWrapRTL(tv);
        w.modalPresentationStyle = UIModalPresentationFullScreen;
        w.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
        [self presentViewController:w animated:YES completion:nil];
    }];
}
- (void)tabsHeld:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:L(@"صفحة جديدة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self newTab:nil lazy:nil priv:NO]; [self focusAddress]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"صفحة خفية جديدة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self newTab:nil lazy:nil priv:YES]; [self focusAddress]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إغلاق هذه الصفحة") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { [self closeTab:self.current]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:a from:self.tabsItem];
}

- (void)goBack { [self.current.web goBack]; }
- (void)goForward { [self.current.web goForward]; }
- (void)reloadOrStop {
    WKWebView *w = self.current.web;
    if (w.isLoading) [w stopLoading];
    else if ([self onWebPage]) [w reload];
    else [w loadHTMLString:VGHomeHTML(self.current.priv) baseURL:nil];
}

- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx {
    // تغيّر الرابط أو العنوان (حتى في المواقع التي لا تعيد تحميل الصفحة مثل يوتيوب): نحفظ
    if ([k isEqualToString:@"URL"] || [k isEqualToString:@"title"]) {
        [self saveTabsSoon];
        [self stripSoon];
        if (o == self.current.web && [k isEqualToString:@"URL"]) { [self showAddress]; [self updateNav]; }
        return;
    }
    if (o != self.current.web) return;
    float p = self.current.web.estimatedProgress;
    [self.loadBar setProgress:p animated:p > self.loadBar.progress];
    self.loadBar.hidden = p >= 1.0 || !self.current.web.isLoading;
    [self updateNav];
}

- (void)jobsChanged {
    NSInteger running = Downloader.shared.runningCount, waiting = 0;
    @synchronized (Downloader.shared.jobs) { for (DLJob *j in Downloader.shared.jobs) if (j.state == 4) waiting++; }
    NSInteger n = running + waiting;
    NSString *img = n == 0 ? @"arrow.down.circle" : (n <= 50 ? [NSString stringWithFormat:@"%ld.circle.fill", (long)n] : @"arrow.down.circle.fill");
    UIImageSymbolConfiguration *ic = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightRegular];
    self.libItem.image = [UIImage systemImageNamed:img withConfiguration:ic] ?: [UIImage systemImageNamed:@"arrow.down.circle.fill" withConfiguration:ic];
    self.libItem.accessibilityLabel = n ? [NSString stringWithFormat:L(@"التحميلات، %@ جارية"), VGArNum(n, 0)] : L(@"التحميلات");
}

// تحديث صفحات البداية المفتوحة بعد تغيير المفضلة
- (void)refreshHomes {
    [self rebuildBookmarksBar];
    for (VGTab *t in self.tabs) if (!t.pending && (!t.web.URL || [t.web.URL.absoluteString isEqualToString:@"about:blank"])) [t.web loadHTMLString:VGHomeHTML(t.priv) baseURL:nil];
    [self updateNav];
}
- (void)adblockChanged { [self shieldChanged]; }

#pragma mark - اللوحات والقائمة

- (void)presentPanel:(UIViewController *)vc half:(BOOL)half {
    UIViewController *w = VGWrapRTL(vc);
    w.modalPresentationStyle = UIModalPresentationPageSheet;
    if ([w respondsToSelector:@selector(sheetPresentationController)]) {
        UISheetPresentationController *s = w.sheetPresentationController;
        s.detents = half ? @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent] : @[UISheetPresentationControllerDetent.largeDetent];
        s.prefersGrabberVisible = YES;
        s.preferredCornerRadius = 18;
    }
    [self presentViewController:w animated:YES completion:nil];
}

- (void)openURLString:(NSString *)s mode:(NSInteger)mode {
    NSURL *u = [NSURL URLWithString:s];
    if (!u) return;
    NSURLRequest *r = [NSURLRequest requestWithURL:u];
    if (mode == 1) [self newTab:r lazy:nil priv:NO];
    else if (mode == 2) [self newTab:r lazy:nil priv:YES];
    else { [self.current.found removeAllObjects]; [self updateGrab]; [self.current.web loadRequest:r]; }
}
- (void)openBookmarks { [self presentPanel:[SitesVC panelFor:self tab:0] half:NO]; }
- (void)openHistory { [self presentPanel:[SitesVC panelFor:self tab:1] half:NO]; }
- (BOOL)onWebPage { NSString *u = self.current.web.URL.absoluteString; return u.length && ![u isEqualToString:@"about:blank"]; }

- (void)moreMenu {
    [self.urlField resignFirstResponder];
    WKWebView *w = self.current.web;
    BOOL page = [self onWebPage];
    NSString *url = w.URL.absoluteString;
    BOOL saved = page && [VGStore.shared bookmarkIndex:url] != NSNotFound;
    __weak typeof(self) ws = self;
    MenuVC *m = [MenuVC new];
    m.heading = page ? (w.title.length ? w.title : shortHost(w.URL.host)) : (self.current.priv ? L(@"تصفح خفي") : L(@"محمّل الفيديو"));
    m.subheading = page ? shortHost(w.URL.host) : L(@"تصفّح وحمّل بالجودة التي تختارها");
    MenuItem *priv = [MenuItem title:self.current.priv ? L(@"صفحة عادية") : L(@"صفحة خفية") icon:self.current.priv ? @"globe" : @"eyeglasses" run:^{ [ws newTab:nil lazy:nil priv:!ws.current.priv]; [ws focusAddress]; }];
    m.quick = @[
        [MenuItem title:L(@"صفحة جديدة") icon:@"plus.square.on.square" run:^{ [ws newTab:nil lazy:nil priv:ws.current.priv]; [ws focusAddress]; }],
        priv,
        [MenuItem title:L(@"المفضلة") icon:@"star" run:^{ [ws openBookmarks]; }],
        [MenuItem title:L(@"السجل") icon:@"clock.arrow.circlepath" run:^{ [ws openHistory]; }],
    ];
    NSMutableArray *sections = [NSMutableArray array];
    if (page) {
        MenuItem *fav = [MenuItem title:saved ? L(@"إزالة من المفضلة") : L(@"إضافة إلى المفضلة") icon:saved ? @"star.fill" : @"star" run:^{
            if (saved) { [VGStore.shared removeBookmark:url]; [ws showToast:L(@"أُزيل من المفضلة")]; }
            else [ws saveBookmarkPrompt]; }];
        fav.on = saved;
        NSMutableArray *pg = [NSMutableArray arrayWithObjects:fav,
            [MenuItem title:L(@"فحص الصفحة عن فيديو") icon:@"sparkle.magnifyingglass" run:^{ [ws deepScan]; }],
            [MenuItem title:L(@"مشاركة") icon:@"square.and.arrow.up" run:^{
                UIActivityViewController *av = [[UIActivityViewController alloc] initWithActivityItems:@[w.URL] applicationActivities:nil];
                av.popoverPresentationController.barButtonItem = ws.moreItem;
                [ws presentViewController:av animated:YES completion:nil]; }],
            [MenuItem title:L(@"نسخ الرابط") icon:@"link" run:^{ UIPasteboard.generalPasteboard.URL = w.URL; [ws showToast:L(@"تم نسخ الرابط")]; }], nil];
        if ([w respondsToSelector:@selector(findInteraction)]) [pg addObject:[MenuItem title:L(@"البحث في الصفحة") icon:@"doc.text.magnifyingglass" run:^{ [w.findInteraction presentFindNavigatorShowingReplace:NO]; }]];
        [pg addObject:[MenuItem title:self.current.desktop ? L(@"نسخة الجوال من الموقع") : L(@"نسخة الكمبيوتر من الموقع") icon:self.current.desktop ? @"iphone" : @"desktopcomputer" run:^{
            ws.current.desktop = !ws.current.desktop;
            w.customUserAgent = ws.current.desktop ? kDesktopUA : VGUserAgent;
            [w reload]; }]];
        MenuItem *zoom = [MenuItem title:L(@"حجم النص") icon:@"textformat.size" run:^{ [ws zoomMenu]; }];
        zoom.detail = [NSString stringWithFormat:@"%@%%", VGArNum(round(w.pageZoom * 100), 0)];
        [pg addObject:zoom];
        [sections addObject:pg];
    }
    NSInteger running = Downloader.shared.runningCount;
    MenuItem *dl = [MenuItem title:L(@"التحميلات") icon:@"arrow.down.circle" run:^{ [ws openLibrary]; }];
    if (running) dl.detail = [NSString stringWithFormat:L(@"%@ جارية"), VGArNum(running, 0)];
    MenuItem *vpn = [MenuItem title:L(@"الاتصال الخاص") icon:VGProxyOn() ? @"lock.shield.fill" : @"lock.shield" run:^{ [ws.navigationController pushViewController:[ProxyVC new] animated:YES]; }];
    vpn.detail = VGProxyOn() ? VGCurrentServer()[@"name"] : L(@"متوقف");
    vpn.on = VGProxyOn();
    MenuItem *ads = [MenuItem title:L(@"الحماية من الإعلانات والنوافذ") icon:@"checkmark.shield" run:^{ [ws openShield]; }];
    ads.detail = (VGShieldAds() || VGShieldPopups() || VGShieldSticky()) ? L(@"مفعّلة") : L(@"متوقفة");
    [sections addObject:@[dl, vpn, ads]];
    NSMutableArray *extra = [NSMutableArray array];
    if (self.closedTabs.count) [extra addObject:[MenuItem title:L(@"إعادة فتح الصفحة المغلقة") icon:@"arrow.uturn.backward" run:^{ [ws reopenClosed]; }]];
    if (self.wide) {
        MenuItem *bar = [MenuItem title:L(@"إظهار شريط المفضلة") icon:@"menubar.rectangle" run:nil];
        bar.isSwitch = YES; bar.on = [self bmBarOn];
        __weak MenuItem *wbar = bar;
        bar.run = ^{ [NSUserDefaults.standardUserDefaults setBool:wbar.on forKey:@"vg_bmbar"]; [ws rebuildBookmarksBar]; };
        [extra addObject:bar];
    }
    if (extra.count) [sections addObject:extra];
    [sections addObject:@[[MenuItem title:L(@"الإعدادات") icon:@"gearshape" run:^{
        SettingsVC *s = [SettingsVC new]; s.browser = ws; [ws.navigationController pushViewController:s animated:YES]; }]]];
    m.sections = sections;
    [self presentPanel:m half:YES];
}
- (void)saveBookmarkPrompt {
    WKWebView *w = self.current.web;
    NSString *url = w.URL.absoluteString;
    UIAlertController *r = [UIAlertController alertControllerWithTitle:L(@"إضافة إلى المفضلة") message:shortHost(w.URL.host) preferredStyle:UIAlertControllerStyleAlert];
    [r addTextFieldWithConfigurationHandler:^(UITextField *f) { f.text = w.title.length ? w.title : shortHost(w.URL.host); f.placeholder = L(@"الاسم"); f.clearButtonMode = UITextFieldViewModeAlways; }];
    [r addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [r addAction:[UIAlertAction actionWithTitle:L(@"حفظ") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [VGStore.shared addBookmark:url title:r.textFields.firstObject.text];
        [self showToast:L(@"أُضيف إلى المفضلة")];
        [self updateNav]; }]];
    [self presentViewController:r animated:YES completion:nil];
}
- (void)zoomMenu {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"حجم النص") message:L(@"يطبّق على كل الصفحات") preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *z in @[@0.75, @0.85, @1.0, @1.15, @1.3, @1.5, @1.75]) {
        NSString *t = [NSString stringWithFormat:@"%@%@%%", fabs(self.current.web.pageZoom - z.doubleValue) < 0.01 ? @"✓ " : @"", VGArNum(z.doubleValue * 100, 0)];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            [NSUserDefaults.standardUserDefaults setDouble:z.doubleValue forKey:@"vg_zoom"];
            for (VGTab *x in self.tabs) x.web.pageZoom = z.doubleValue; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:a from:self.moreItem];
}

#pragma mark - خانة العنوان والاقتراحات

- (void)setEditingUI:(BOOL)on {
    self.suggest.hidden = !on;
    self.grabBtn.alpha = on ? 0 : 1;
    [UIView animateWithDuration:0.2 animations:^{ self.cancelBtn.hidden = !on || self.wide; [self.topBar layoutIfNeeded]; }];
    [self updateNav];
}
- (void)textFieldDidBeginEditing:(UITextField *)t {
    t.textAlignment = NSTextAlignmentNatural;
    t.font = [UIFont systemFontOfSize:16];
    t.text = [self onWebPage] ? self.current.web.URL.absoluteString : @"";
    [self setEditingUI:YES];
    [self buildSuggestions];
    dispatch_async(dispatch_get_main_queue(), ^{ [t selectAll:nil]; });
}
- (void)textFieldDidEndEditing:(UITextField *)t { [self setEditingUI:NO]; [self showAddress]; }
- (void)cancelEditing { [self.urlField resignFirstResponder]; }
- (BOOL)textFieldShouldReturn:(UITextField *)t {
    NSString *s = t.text;
    [t resignFirstResponder];
    [self go:s];
    return YES;
}
- (void)typed { [self buildSuggestions]; }

- (void)buildSuggestions {
    NSString *q = [self.urlField.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].lowercaseString;
    if ([self onWebPage] && [q isEqualToString:self.current.web.URL.absoluteString.lowercaseString]) q = @"";
    NSMutableArray *out = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    if (q.length) {
        [out addObject:@{@"k": @"search", @"title": self.urlField.text, @"url": @""}];
        if ([self.webSuggestFor isEqualToString:q]) for (NSString *w in self.webSuggest)
            if (![w.lowercaseString isEqualToString:q]) [out addObject:@{@"k": @"search", @"title": w, @"url": @"", @"web": @1}];
        [self fetchWebSuggest:q];
    }
    else if (UIPasteboard.generalPasteboard.hasURLs || UIPasteboard.generalPasteboard.hasStrings) [out addObject:@{@"k": @"paste", @"title": L(@"لصق والانتقال"), @"url": @""}];
    void (^add)(NSDictionary *, NSString *) = ^(NSDictionary *d, NSString *kind) {
        NSString *u = d[@"url"]; if (!u.length || [seen containsObject:u] || out.count >= 12) return;
        if (q.length && ![[d[@"title"] lowercaseString] containsString:q] && ![u.lowercaseString containsString:q]) return;
        [seen addObject:u];
        [out addObject:@{@"k": kind, @"title": [d[@"title"] length] ? d[@"title"] : u, @"url": u}];
    };
    for (NSDictionary *b in VGStore.shared.bookmarks) add(b, @"fav");
    NSUInteger n = 0;
    if (!self.current.priv || q.length) for (NSDictionary *h in VGStore.shared.history) { if (++n > 2000) break; add(h, @"hist"); }
    self.suggestions = out;
    [self.suggest reloadData];
}
// اقتراحات البحث من محرك البحث أثناء الكتابة (لا تُطلب في الصفحات الخفية ولا للروابط)
- (void)fetchWebSuggest:(NSString *)q {
    if (q.length < 2 || self.current.priv || [NSUserDefaults.standardUserDefaults integerForKey:@"vg_engine"] != 0 || [q containsString:@"/"] || [q hasPrefix:@"http"] || [q isEqualToString:self.webSuggestFor]) return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(doWebSuggest:) object:nil];
    [self performSelector:@selector(doWebSuggest:) withObject:q afterDelay:0.25];
}
- (void)doWebSuggest:(NSString *)q {
    NSString *e = [q stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];
    e = [e stringByReplacingOccurrencesOfString:@"&" withString:@"%26"];
    NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"https://suggestqueries.google.com/complete/search?client=firefox&hl=%@&q=%@", VGIsArabic() ? @"ar" : @"en", e]];
    [[NSURLSession.sharedSession dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, NSError *err) {
        id j = d ? VGCleanJSON([NSJSONSerialization JSONObjectWithData:d options:0 error:nil]) : nil;
        NSMutableArray *list = [NSMutableArray array];
        if ([j isKindOfClass:NSArray.class] && [j count] > 1 && [j[1] isKindOfClass:NSArray.class])
            for (id w in j[1]) if ([w isKindOfClass:NSString.class] && list.count < 5) [list addObject:w];
        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *now = [self.urlField.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].lowercaseString;
            if (![now isEqualToString:q] || !self.urlField.isEditing) return;
            self.webSuggest = list; self.webSuggestFor = q;
            [self buildSuggestions];
        });
    }] resume];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return self.suggestions.count; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return self.urlField.text.length ? nil : L(@"المفضلة والزيارات الأخيرة"); }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"s"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"s"];
    NSDictionary *d = self.suggestions[ip.row];
    NSString *k = d[@"k"];
    c.textLabel.font = [UIFont systemFontOfSize:15.5];
    c.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    c.imageView.tintColor = UIColor.secondaryLabelColor;
    c.accessoryView = nil;
    if ([k isEqualToString:@"search"]) {
        c.textLabel.text = d[@"title"];
        c.detailTextLabel.text = [NSString stringWithFormat:L(@"بحث في %@"), VGEngineName([NSUserDefaults.standardUserDefaults integerForKey:@"vg_engine"])];
        c.imageView.image = [UIImage systemImageNamed:@"magnifyingglass"];
    } else if ([k isEqualToString:@"paste"]) {
        c.textLabel.text = d[@"title"];
        c.detailTextLabel.text = L(@"الرابط أو النص المنسوخ");
        c.imageView.image = [UIImage systemImageNamed:@"doc.on.clipboard"];
    } else {
        NSURL *u = [NSURL URLWithString:d[@"url"]];
        c.textLabel.text = d[@"title"];
        c.detailTextLabel.text = shortHost(u.host ?: d[@"url"]);
        c.imageView.image = VGSiteIcon(u.host, 28);
        NSString *host = u.host;
        VGFavicon(host, ^(UIImage *img) {
            if ([c.detailTextLabel.text isEqualToString:shortHost(host)]) { c.imageView.image = [self roundIcon:img]; [c setNeedsLayout]; }
        });
        if ([k isEqualToString:@"fav"]) {
            UIImageView *star = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"star.fill"]];
            star.tintColor = UIColor.systemYellowColor; star.frame = CGRectMake(0, 0, 14, 14);
            c.accessoryView = star;
        }
    }
    return c;
}
- (UIImage *)roundIcon:(UIImage *)img {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(28, 28)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *c) {
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 28, 28) cornerRadius:7] addClip];
        [UIColor.whiteColor setFill]; UIRectFill(CGRectMake(0, 0, 28, 28));
        [img drawInRect:CGRectMake(3, 3, 22, 22)];
    }];
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *d = self.suggestions[ip.row];
    NSString *k = d[@"k"];
    [self.urlField resignFirstResponder];
    if ([k isEqualToString:@"paste"]) [self pasteGo];
    else if ([k isEqualToString:@"search"]) [self go:d[@"title"]];
    else [self openURLString:d[@"url"] mode:0];
}

- (void)pasteGo {
    NSString *s = UIPasteboard.generalPasteboard.URL.absoluteString ?: UIPasteboard.generalPasteboard.string;
    if (!s.length) return;
    [self go:s];
}

- (void)go:(NSString *)text {
    NSString *s = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSRange r = [s rangeOfString:@"https?://\\S+" options:NSRegularExpressionSearch];
    if (r.location != NSNotFound) s = [s substringWithRange:r];
    else if (s.length && ![s containsString:@" "] && [s containsString:@"."]) s = [@"https://" stringByAppendingString:s];
    else if (s.length) s = VGSearchURL(s);
    NSURL *u = [NSURL URLWithString:s];
    if (!u) return;
    [self.current.found removeAllObjects];
    [self updateGrab];
    [self.current.web loadRequest:[NSURLRequest requestWithURL:u]];
}

- (VGTab *)tabFor:(WKWebView *)w {
    for (VGTab *t in self.tabs) if (t.web == w) return t;
    return nil;
}

- (void)webView:(WKWebView *)w didStartProvisionalNavigation:(WKNavigation *)n {
    if (w == self.current.web) { [self showAddress]; [self updateNav]; }
}
- (void)webView:(WKWebView *)w didCommitNavigation:(WKNavigation *)n {
    [[self tabFor:w].found removeAllObjects];
    if (w == self.current.web) { [self updateGrab]; [self updateNav]; [self showAddress]; [self updateField]; }
}
// إذا أغلق النظام محتوى الصفحة في الخلفية نعيد تحميلها بدل أن تظهر فارغة
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)w {
    if (w.URL) [w reload];
}
- (void)webView:(WKWebView *)w didFinishNavigation:(WKNavigation *)n {
    [self saveTabs];
    VGTab *ft = [self tabFor:w];
    if (ft && !ft.priv && w.URL) [VGStore.shared addHistory:w.URL.absoluteString title:w.title];
    if (w == self.current.web) {
        [self updateField];
        [self showAddress];
        [self updateNav];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (w == self.current.web) [self snapCurrent:nil]; });
    }
}

// الروابط التي تفتح نافذة جديدة: تفتح مباشرة في صفحة جديدة مثل كروم
// النوافذ التي تفتح وحدها بدون ضغط منك تُمنع، ويظهر شريط صغير لفتحها لو أردت
// ضغطة مع زر الأمر أو بزر الفأرة الأوسط (على الماك ولوحات المفاتيح)
static BOOL wantsBackground(WKNavigationAction *a) {
    @try {
        if ([a respondsToSelector:NSSelectorFromString(@"modifierFlags")]) {
            NSUInteger m = [[a valueForKey:@"modifierFlags"] unsignedIntegerValue];
            if (m & (1 << 20)) return YES;   // زر الأمر
        }
        if ([a respondsToSelector:NSSelectorFromString(@"buttonNumber")] && [[a valueForKey:@"buttonNumber"] integerValue] == 4) return YES;
    } @catch (NSException *e) {}
    return NO;
}
static BOOL userInitiated(WKNavigationAction *a) {
    @try { id v = [a valueForKey:@"_isUserInitiated"]; if ([v respondsToSelector:@selector(boolValue)]) return [v boolValue]; } @catch (NSException *e) {}
    return a.navigationType == WKNavigationTypeLinkActivated;
}
- (WKWebView *)webView:(WKWebView *)w createWebViewWithConfiguration:(WKWebViewConfiguration *)c forNavigationAction:(WKNavigationAction *)a windowFeatures:(WKWindowFeatures *)f {
    NSURL *u = a.request.URL;
    if (!u || [u.absoluteString isEqualToString:@"about:blank"]) return nil;
    BOOL guard = !VGShieldOffFor(w.URL.host);
    if (adblockOn() && guard && isAdHost(u.host)) { [self blockedAd:u]; return nil; }
    NSString *scheme = u.scheme.lowercaseString;
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) { [self askOpen:a.request from:w popup:YES]; return nil; }
    NSArray *trusted = [NSUserDefaults.standardUserDefaults arrayForKey:@"vg_trusted"] ?: @[];
    BOOL trustedSite = w.URL.host && [trusted containsObject:siteOf(w.URL.host)];
    BOOL suspicious = [linkKind(u, w.URL) hasPrefix:@"⚠️"];
    if (userInitiated(a) && !(guard && suspicious && VGShieldPopups())) {
        if (wantsBackground(a)) [self openBackground:a.request];
        else [self newTab:a.request];
        return nil;
    }
    if (!VGShieldPopups() || !guard || trustedSite) { [self newTab:a.request]; return nil; }
    [self showBlockedPopup:a.request from:w];
    return nil;
}
- (void)openBackground:(NSURLRequest *)r {
    [self newTab:nil lazy:r priv:self.current.priv];
    [self saveTabs];
    [self rebuildStrip];
    [self showToast:L(@"فُتح في صفحة جديدة بالخلفية")];
}
// شريط صغير أسفل الشاشة: «منعنا نافذة منبثقة» مع زر لفتحها
- (void)showBlockedPopup:(NSURLRequest *)r from:(WKWebView *)w {
    self.blockedCount++;
    [self updateShieldBtn];
    self.pendingPopup = r; self.pendingPopupFrom = w;
    if (!self.popupBar) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.94];
        b.tintColor = UIColor.whiteColor;
        [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        b.titleLabel.numberOfLines = 1; b.titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 16);
        b.layer.cornerRadius = 20;
        b.translatesAutoresizingMaskIntoConstraints = NO;
        [b addTarget:self action:@selector(popupBarTapped) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:b];
        [NSLayoutConstraint activateConstraints:@[
            [b.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-72],
            [b.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
            [b.widthAnchor constraintLessThanOrEqualToAnchor:self.view.widthAnchor constant:-32],
            [b.heightAnchor constraintEqualToConstant:40]]];
        self.popupBar = b;
    }
    [self.popupBar setTitle:[NSString stringWithFormat:L(@"🛡️ منعنا نافذة منبثقة (%@) · اضغط للخيارات"), shortHost(r.URL.host ?: @"")] forState:UIControlStateNormal];
    [self.view bringSubviewToFront:self.popupBar];
    self.popupBar.hidden = NO; self.popupBar.alpha = 1;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hidePopupBar) object:nil];
    [self performSelector:@selector(hidePopupBar) withObject:nil afterDelay:5];
}
- (void)hidePopupBar { [UIView animateWithDuration:0.25 animations:^{ self.popupBar.alpha = 0; } completion:^(BOOL f) { self.popupBar.hidden = YES; }]; }
- (void)popupBarTapped {
    [self hidePopupBar];
    if (self.pendingPopup) [self askOpen:self.pendingPopup from:self.pendingPopupFrom ?: self.current.web popup:YES];
}

// نافذة السؤال: الرابط ونوعه، وموافق أو لا
- (void)askOpen:(NSURLRequest *)req from:(WKWebView *)w popup:(BOOL)popup {
    NSURL *u = req.URL;
    NSString *full = u.absoluteString;
    if (full.length > 160) full = [[full substringToIndex:160] stringByAppendingString:@"…"];
    NSString *title = popup ? L(@"الصفحة تحاول فتح نافذة جديدة") : L(@"الصفحة تحاول نقلك لرابط آخر");
    NSString *msg = [NSString stringWithFormat:@"%@\n\n%@\n\n%@", linkKind(u, w.URL), u.host ?: (u.scheme ?: @""), full];
    UIAlertController *al = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    NSString *scheme = u.scheme.lowercaseString;
    BOOL web = [scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"];
    if (!web) {
        [al addAction:[UIAlertAction actionWithTitle:L(@"موافق — افتح التطبيق") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil]; }]];
    } else {
        [al addAction:[UIAlertAction actionWithTitle:popup ? L(@"موافق — افتح في صفحة جديدة") : L(@"موافق — انتقل إليه") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            if (popup) [self newTab:req];
            else { VGTab *t = [self tabFor:w]; t.allowOnce = u.absoluteString; [w loadRequest:req]; }
        }]];
        if (popup) [al addAction:[UIAlertAction actionWithTitle:L(@"افتحه في نفس الصفحة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            VGTab *t = [self tabFor:w]; t.allowOnce = u.absoluteString; [w loadRequest:req]; }]];
        if (w.URL.host && popup) [al addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"اسمح دائماً لموقع %@"), siteOf(w.URL.host)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            NSMutableArray *tr = [[NSUserDefaults.standardUserDefaults arrayForKey:@"vg_trusted"] ?: @[] mutableCopy];
            if (![tr containsObject:siteOf(w.URL.host)]) [tr addObject:siteOf(w.URL.host)];
            [NSUserDefaults.standardUserDefaults setObject:tr forKey:@"vg_trusted"];
            [self newTab:req];
        }]];
    }
    [al addAction:[UIAlertAction actionWithTitle:L(@"نسخ الرابط") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { UIPasteboard.generalPasteboard.URL = u; }]];
    [al addAction:[UIAlertAction actionWithTitle:L(@"رفض") style:UIAlertActionStyleCancel handler:^(UIAlertAction *x) { [self showToast:L(@"🛡️ تم رفض الرابط")]; }]];
    if (self.presentedViewController) return;   // لا نكدّس النوافذ
    [self presentViewController:al animated:YES completion:nil];
}

// منع التحويلات المفاجئة وروابط الإعلانات قبل أن تفتح
- (void)webView:(WKWebView *)w decidePolicyForNavigationAction:(WKNavigationAction *)a decisionHandler:(void (^)(WKNavigationActionPolicy))h {
    NSURL *u = a.request.URL;
    VGTab *t = [self tabFor:w];
    NSString *scheme = u.scheme.lowercaseString ?: @"";
    if (t.allowOnce && [t.allowOnce isEqualToString:u.absoluteString]) { t.allowOnce = nil; h(WKNavigationActionPolicyAllow); return; }
    BOOL main = a.targetFrame.isMainFrame;
    if ([@[@"about", @"blob", @"data", @"javascript"] containsObject:scheme]) { h(WKNavigationActionPolicyAllow); return; }
    BOOL guard = !VGShieldOffFor(w.URL.host);
    if (adblockOn() && guard && isAdHost(u.host)) {
        if (main) [self blockedAd:u];
        h(WKNavigationActionPolicyCancel); return;
    }
    if (!main) { h(WKNavigationActionPolicyAllow); return; }
    // ضغط مع زر الأمر (أو زر الفأرة الأوسط) يفتح الرابط في صفحة جديدة بالخلفية، مثل كروم
    if (a.navigationType == WKNavigationTypeLinkActivated && wantsBackground(a)) {
        h(WKNavigationActionPolicyCancel);
        [self openBackground:a.request];
        return;
    }
    // رابط يفتح تطبيقاً آخر (متجر، تطبيقات): نسأل
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) {
        h(WKNavigationActionPolicyCancel);
        [self askOpen:a.request from:w popup:NO];
        return;
    }
    // تحويل لموقع آخر بدون ضغط من المستخدم بعد اكتمال الصفحة = غالباً إعلان
    BOOL userTap = a.navigationType == WKNavigationTypeLinkActivated || a.navigationType == WKNavigationTypeFormSubmitted || a.navigationType == WKNavigationTypeBackForward || a.navigationType == WKNavigationTypeReload;
    if (VGShieldRedirects() && guard && !userTap && !w.isLoading && w.URL.host && u.host && ![siteOf(u.host) isEqualToString:siteOf(w.URL.host)]) {
        h(WKNavigationActionPolicyCancel);
        [self askOpen:a.request from:w popup:NO];
        return;
    }
    h(WKNavigationActionPolicyAllow);
}

- (void)blockedAd:(NSURL *)u {
    self.blockedCount++;
    [self showToast:[NSString stringWithFormat:L(@"🛡️ منعنا إعلاناً (%@)"), VGArNum(self.blockedCount, 0)]];
}
- (void)showToast:(NSString *)text {
    if (!self.toast) {
        self.toast = [UILabel new];
        self.toast.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.9]; self.toast.textColor = UIColor.whiteColor;
        self.toast.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold]; self.toast.textAlignment = NSTextAlignmentCenter;
        self.toast.layer.cornerRadius = 16; self.toast.clipsToBounds = YES;
        [self.view addSubview:self.toast];
    }
    self.toast.text = text;
    CGSize sz = [self.toast sizeThatFits:CGSizeMake(300, 32)];
    CGFloat w = MIN(self.view.bounds.size.width - 40, sz.width + 32);
    self.toast.frame = CGRectMake((self.view.bounds.size.width - w) / 2, self.view.bounds.size.height - self.view.safeAreaInsets.bottom - 80, w, 32);
    [self.view bringSubviewToFront:self.toast];
    self.toast.alpha = 1;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideToast) object:nil];
    [self performSelector:@selector(hideToast) withObject:nil afterDelay:1.8];
}
- (void)hideToast { [UIView animateWithDuration:0.3 animations:^{ self.toast.alpha = 0; }]; }

- (void)installScripts:(WKUserContentController *)uc {
    [uc addUserScript:[[WKUserScript alloc] initWithSource:kDetectJS injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:NO]];
    [uc addUserScript:[[WKUserScript alloc] initWithSource:kLongPressJS injectionTime:WKUserScriptInjectionTimeAtDocumentEnd forMainFrameOnly:YES]];
    [uc addUserScript:[[WKUserScript alloc] initWithSource:VGShieldScript() injectionTime:WKUserScriptInjectionTimeAtDocumentEnd forMainFrameOnly:YES]];
}
- (void)applyAdRules {
    for (VGTab *t in self.tabs) {
        WKUserContentController *uc = t.web.configuration.userContentController;
        if (gOldRules) [uc removeContentRuleList:gOldRules];
        if (!gAdRules) continue;
        [uc removeContentRuleList:gAdRules];
        if (adblockOn()) [uc addContentRuleList:gAdRules];
    }
}
// بعد أي تغيير في لوحة الحماية: نعيد السكربتات والقائمة ونحدّث الصفحة
- (void)shieldChanged {
    for (VGTab *t in self.tabs) {
        WKUserContentController *uc = t.web.configuration.userContentController;
        [uc removeAllUserScripts];
        [self installScripts:uc];
    }
    compileAdRules(^{ [self applyAdRules]; if ([self onWebPage]) [self.current.web reload]; [self updateShieldBtn]; });
}
- (void)openShield {
    [self.urlField resignFirstResponder];
    NSString *host = [self onWebPage] ? shortHost(self.current.web.URL.host) : nil;
    __weak typeof(self) ws = self;
    MenuVC *m = VGShieldPanel(host, self.blockedCount, ^{
        [NSObject cancelPreviousPerformRequestsWithTarget:ws selector:@selector(shieldChanged) object:nil];
        [ws performSelector:@selector(shieldChanged) withObject:nil afterDelay:0.3];
    });
    [self presentPanel:m half:YES];
}
- (void)shieldMenu {
    BOOL on = adblockOn();
    NSArray *trusted = [NSUserDefaults.standardUserDefaults arrayForKey:@"vg_trusted"] ?: @[];
    NSString *msg = [NSString stringWithFormat:L(@"يمنع الإعلانات والصفحات التي تفتح وحدها، ويسألك قبل أي نافذة جديدة أو تحويل مفاجئ.\nالمحظور في هذه الجلسة: %@"), VGArNum(self.blockedCount, 0)];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:on ? L(@"منع الإعلانات: مفعّل") : L(@"منع الإعلانات: متوقف") message:msg preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:on ? L(@"إيقاف منع الإعلانات") : L(@"تفعيل منع الإعلانات") style:on ? UIAlertActionStyleDestructive : UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [NSUserDefaults.standardUserDefaults setBool:!on forKey:@"vg_adblock"];
        compileAdRules(^{ [self applyAdRules]; [self.current.web reload]; });
    }]];
    if (trusted.count) [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"مسح المواقع المسموحة دائماً (%@)"), VGArNum(trusted.count, 0)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"vg_trusted"]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:a from:self.moreItem];
}

// ضغطة مطولة على رابط: ورقة خيارات بالعربي
- (void)linkHeld:(NSString *)href tab:(VGTab *)t {
    NSURL *link = [NSURL URLWithString:href];
    if (!link || self.presentedViewController) return;
    [[UIImpactFeedbackGenerator new] impactOccurred];
    WKWebView *w = t.web;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:link.host message:href.length > 140 ? [[href substringToIndex:140] stringByAppendingString:@"…"] : href preferredStyle:UIAlertControllerStyleActionSheet];
    NSString *ext = link.pathExtension.lowercaseString;
    if ([@[@"mp4", @"m3u8", @"mov", @"webm", @"m4v", @"mkv"] containsObject:ext]) [a addAction:[UIAlertAction actionWithTitle:L(@"⬇︎ تحميل هذا الفيديو") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [self tab:t found:href page:w.URL.absoluteString title:w.title]; [self showFound]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"فتح في صفحة جديدة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:link];
        if (w.URL) [r setValue:w.URL.absoluteString forHTTPHeaderField:@"Referer"];
        [self newTab:r]; }]];
    [a addAction:[UIAlertAction actionWithTitle:t.priv ? L(@"فتح في صفحة عادية") : L(@"فتح في صفحة خفية") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [self newTab:[NSURLRequest requestWithURL:link] lazy:nil priv:!t.priv]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إضافة إلى المفضلة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [VGStore.shared addBookmark:href title:link.host]; [self showToast:L(@"أُضيف إلى المفضلة")]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"فتح هنا") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { t.allowOnce = href; [w loadRequest:[NSURLRequest requestWithURL:link]]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"نسخ الرابط") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { UIPasteboard.generalPasteboard.URL = link; [self showToast:L(@"تم نسخ الرابط")]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"مشاركة الرابط") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        UIActivityViewController *av = [[UIActivityViewController alloc] initWithActivityItems:@[link] applicationActivities:nil];
        av.popoverPresentationController.sourceView = self.view; av.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
        [self presentViewController:av animated:YES completion:nil]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = self.view; a.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}
- (void)openFromLibrary:(NSNotification *)n {
    NSURL *u = [n.object isKindOfClass:NSString.class] ? [NSURL URLWithString:n.object] : nil;
    if (u) [self newTab:[NSURLRequest requestWithURL:u]];
}

- (void)webView:(WKWebView *)w decidePolicyForNavigationResponse:(WKNavigationResponse *)r decisionHandler:(void (^)(WKNavigationResponsePolicy))h {
    NSString *mime = r.response.MIMEType ?: @"";
    if (r.isForMainFrame && ([mime hasPrefix:@"video/"] || [mime containsString:@"mpegurl"])) {
        VGTab *t = [self tabFor:w];
        if (t) [self tab:t found:r.response.URL.absoluteString page:w.URL.absoluteString title:w.title];
    }
    h(WKNavigationResponsePolicyAllow);
}

#pragma mark - الاكتشاف

- (void)tab:(VGTab *)t found:(NSString *)url page:(NSString *)page title:(NSString *)title {
    if (!url.length) return;
    for (NSDictionary *x in t.found) if ([x[@"url"] isEqualToString:url]) return;
    [t.found addObject:@{@"url": url, @"page": page ?: url, @"title": title ?: @""}];
    if (t == self.current) [self updateGrab];
}

- (void)updateGrab {
    NSUInteger n = self.current.found.count;
    self.grabBtn.hidden = n == 0;
    [self.grabBtn setTitle:n > 1 ? [NSString stringWithFormat:L(@"تحميل الفيديو · %@"), VGArNum(n, 0)] : L(@"تحميل الفيديو") forState:UIControlStateNormal];
}

- (void)presentSheet:(UIAlertController *)a from:(id)src {
    UIView *v = nil;
    if (self.wide) v = (src == self.tabsItem) ? self.wTabs : self.wMore;
    if (!v && [src isKindOfClass:UIBarButtonItem.class] && !self.navigationController.toolbarHidden) a.popoverPresentationController.barButtonItem = src;
    else {
        if (!v) v = self.grabBtn.hidden ? self.topBar : self.grabBtn;
        a.popoverPresentationController.sourceView = v; a.popoverPresentationController.sourceRect = v.bounds;
    }
    [self presentViewController:a animated:YES completion:nil];
}
// أي قائمة أو ورقة بلا مكان تظهر منه (على الآيباد والماك) نثبتها تحت الشريط العلوي حتى لا يتوقف التطبيق
- (void)presentViewController:(UIViewController *)vc animated:(BOOL)anim completion:(void (^)(void))done {
    UIPopoverPresentationController *p = vc.popoverPresentationController;
    BOOL sheet = [vc isKindOfClass:UIAlertController.class] && [(UIAlertController *)vc preferredStyle] == UIAlertControllerStyleActionSheet;
    if (p && (sheet || [vc isKindOfClass:UIActivityViewController.class]) && !p.sourceView && !p.barButtonItem) {
        UIView *v = self.wide ? self.wMore : self.topBar;
        p.sourceView = v ?: self.view; p.sourceRect = (v ?: self.view).bounds;
    } else if (p && p.barButtonItem && self.navigationController.toolbarHidden && [self.toolbarItems containsObject:p.barButtonItem]) {
        p.barButtonItem = nil;
        UIView *v = self.wMore ?: self.topBar;
        p.sourceView = v; p.sourceRect = v.bounds;
    }
    [super presentViewController:vc animated:anim completion:done];
}

- (void)toast:(NSString *)t {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:t preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حسناً") style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (NSString *)resName:(int)h {
    if (h >= 2160) return L(@"فور كي");
    if (h >= 1440) return L(@"2 كي");
    if (h >= 1080) return L(@"فل إتش دي");
    if (h >= 720) return L(@"إتش دي");
    return L(@"عادية");
}

// يعرض كل الجودات المتاحة من كل الروابط المكتشفة، والمستخدم يختار
- (void)showFound {
    NSArray *found = [self.current.found copy];
    if (!found.count) return;
    UIAlertController *wait = [UIAlertController alertControllerWithTitle:nil message:L(@"جاري فحص الجودات المتاحة…") preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:wait animated:YES completion:nil];
    NSString *pageTitle = self.current.web.title;
    [Downloader.shared probe:found completion:^(NSArray<QOption *> *opts, NSString *err) {
        [wait dismissViewControllerAnimated:YES completion:^{
            if (!opts.count) { [self toast:err ?: L(@"لم أجد جودة قابلة للتحميل. شغّل الفيديو ثم حاول مرة ثانية.")]; return; }
            double dur = 0; for (QOption *o in opts) dur = MAX(dur, o.duration);
            NSString *msg = dur > 0 ? [NSString stringWithFormat:L(@"المدة %@ دقيقة · اختر الجودة التي تريدها"), VGArNum(dur / 60.0, 1)] : L(@"اختر الجودة التي تريدها");
            UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"الجودات المتاحة") message:msg preferredStyle:UIAlertControllerStyleActionSheet];
            for (QOption *o in opts) {
                NSString *res = o.height ? [NSString stringWithFormat:@"%@ — %@", VGArNum(o.height, 0), [self resName:o.height]] : L(@"جودة غير معروفة");
                NSString *sz = o.size > 0 ? [NSString stringWithFormat:L(@" · حوالي %@"), VGSize(o.size)] : @"";
                NSString *t = [NSString stringWithFormat:@"%@%@ · %@", res, sz, o.kind];
                [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
                    NSString *title = o.title.length ? o.title : (pageTitle.length ? pageTitle : L(@"فيديو"));
                    [Downloader.shared download:o.url variant:o.variant referer:o.page title:title];
                    [self started];
                }]];
            }
            [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
            [self presentSheet:a from:nil];
        }];
    }];
}

- (void)started {
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    [self showToast:L(@"⬇︎ بدأ التحميل — تابعه من زر التحميلات")];
}

- (void)deepScan {
    VGTab *tab = self.current;
    [tab.web evaluateJavaScript:@"document.documentElement.outerHTML" completionHandler:^(id html, NSError *e) {
        NSString *h = [html isKindOfClass:NSString.class] ? html : @"";
        h = [[[h stringByReplacingOccurrencesOfString:@"\\u002F" withString:@"/"] stringByReplacingOccurrencesOfString:@"\\/" withString:@"/"] stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"(?:https?:)?//[^\"'\\s<>()\\\\]+?\\.(?:m3u8|mp4|m4v|mov|webm)(?:\\?[^\"'\\s<>()\\\\]*)?" options:NSRegularExpressionCaseInsensitive error:nil];
        for (NSTextCheckingResult *m in [re matchesInString:h options:0 range:NSMakeRange(0, h.length)]) {
            NSString *u = [h substringWithRange:m.range];
            if ([u hasPrefix:@"//"]) u = [@"https:" stringByAppendingString:u];
            [self tab:tab found:u page:tab.web.URL.absoluteString title:tab.web.title];
        }
        if (tab.found.count) { [self showFound]; return; }
        NSRegularExpression *ifr = [NSRegularExpression regularExpressionWithPattern:@"<iframe[^>]+src=[\"']([^\"']+)[\"']" options:NSRegularExpressionCaseInsensitive error:nil];
        NSString *player = nil;
        for (NSTextCheckingResult *m in [ifr matchesInString:h options:0 range:NSMakeRange(0, h.length)]) {
            NSString *u = [h substringWithRange:[m rangeAtIndex:1]];
            if ([u rangeOfString:@"player|embed|video|vod|stream" options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].location != NSNotFound) { player = [u hasPrefix:@"//"] ? [@"https:" stringByAppendingString:u] : u; break; }
        }
        if (player) {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"وجدت مشغل فيديو داخل الصفحة") message:L(@"أفتحه في صفحة جديدة حتى ألتقط الفيديو منه؟ بعد فتحه شغّل الفيديو.") preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:L(@"افتح المشغل") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
                NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:player]];
                [r setValue:tab.web.URL.absoluteString forHTTPHeaderField:@"Referer"];
                [self newTab:r];
            }]];
            [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:a animated:YES completion:nil];
            return;
        }
        [self toast:L(@"لم أجد فيديو بعد. شغّل الفيديو في الصفحة أولاً ثم انتظر ثانيتين.")];
    }];
}

- (void)openLibrary {
    [self.urlField resignFirstResponder];
    [self.navigationController pushViewController:[LibraryVC new] animated:YES];
}

@end
