#import "VG.h"

static NSString *const kDetectJS =
@"(function(){if(window.__vg)return;window.__vg=1;"
"var RE=/\\.(m3u8|mp4|m4v|mov|webm|mpd)(\\?|#|$)|\\/videoplayback\\?|mime=video|playlist\\.m3u8|\\/hls\\//i;"
"var seen={};"
"function send(u,el){try{if(!u||typeof u!=='string')return;if(u.indexOf('blob:')===0||u.indexOf('data:')===0)return;"
"u=new URL(u,location.href).href;if(seen[u])return;if(!el&&!RE.test(u))return;if(/\\.(ts|m4s|aac|vtt|jpg|png|js|css)(\\?|$)/i.test(u)&&!el)return;seen[u]=1;"
"window.webkit.messageHandlers.vg.postMessage({url:u,page:location.href,title:(document.title||'')});}catch(e){}}"
"var of=window.fetch;if(of){window.fetch=function(i,o){try{send(typeof i==='string'?i:(i&&i.url))}catch(e){}return of.apply(this,arguments)}}"
"var oo=XMLHttpRequest.prototype.open;XMLHttpRequest.prototype.open=function(m,u){try{send(String(u))}catch(e){}return oo.apply(this,arguments)};"
"function scan(){try{var v=document.querySelectorAll('video,source');for(var i=0;i<v.length;i++){send(v[i].currentSrc||v[i].src,1)}}catch(e){}"
"try{var r=performance.getEntriesByType('resource');for(var j=0;j<r.length;j++)send(r[j].name)}catch(e){}}"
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

static NSString *esc(NSString *s) {
    s = s ?: @"";
    for (NSArray *p in @[@[@"&", @"&amp;"], @[@"<", @"&lt;"], @[@">", @"&gt;"], @[@"\"", @"&quot;"], @[@"'", @"&#39;"]]) s = [s stringByReplacingOccurrencesOfString:p[0] withString:p[1]];
    return s;
}
// الصفحة الرئيسية: المواقع المحفوظة كمربعات + طريقة الاستخدام
static NSString *homeHTML(BOOL priv) {
    BOOL ar = VGIsArabic();
    NSMutableString *tiles = [NSMutableString string];
    for (NSDictionary *b in VGStore.shared.bookmarks) {
        NSURL *u = [NSURL URLWithString:b[@"url"]];
        NSString *host = u.host ?: @"";
        NSString *letter = host.length ? [[host hasPrefix:@"www."] ? [host substringFromIndex:4] : host substringToIndex:1].uppercaseString : @"•";
        NSUInteger hue = host.hash % 360;
        [tiles appendFormat:@"<a class='t' href='%@'><span class='i' style='background:hsl(%lu,40%%,48%%)'>%@<img src='https://www.google.com/s2/favicons?sz=64&domain=%@' onerror='this.remove()'></span><span class='n'>%@</span></a>",
            esc(b[@"url"]), (unsigned long)hue, esc(letter), esc(host), esc(b[@"title"])];
    }
    NSString *css = @"<style>body{font-family:-apple-system;background:#f4f2ee;color:#151515;padding:22px 18px;line-height:1.7;margin:0}"
    "h1{font-size:26px;margin:8px 0 4px}h2{font-size:17px;margin:22px 0 8px;opacity:.7}.s{background:#fff;border-radius:16px;padding:14px 16px;margin:10px 0;border:1px solid #dedad2;font-size:15px}"
    "b{color:#e5482d}.g{display:grid;grid-template-columns:repeat(4,1fr);gap:14px 8px}.t{text-decoration:none;color:inherit;text-align:center;display:block}"
    ".i{position:relative;display:flex;align-items:center;justify-content:center;width:58px;height:58px;margin:0 auto 5px;border-radius:15px;color:#fff;font-weight:700;font-size:24px;overflow:hidden}"
    ".i img{position:absolute;inset:9px;width:40px;height:40px;background:#fff;border-radius:9px;padding:0}.n{font-size:12px;display:block;overflow:hidden;white-space:nowrap;text-overflow:ellipsis}"
    ".p{background:#2c2240;color:#efe9ff;border-radius:18px;padding:18px;margin-bottom:14px}.p h1{color:#fff}"
    "@media(prefers-color-scheme:dark){body{background:#121212;color:#f1efea}.s{background:#1c1c1c;border-color:#2e2e2e}}</style>";
    NSString *head = [NSString stringWithFormat:@"<html dir='%@' lang='%@'><head><meta name='viewport' content='width=device-width,initial-scale=1'>%@</head><body>", ar ? @"rtl" : @"ltr", ar ? @"ar" : @"en", css];
    NSMutableString *h = [head mutableCopy];
    if (priv) [h appendString:ar ? @"<div class='p'><h1>🕶 تصفح خفي</h1>لا يُحفظ أي شيء من هذه الصفحة: لا سجل، ولا كوكيز، ولا بيانات دخول. كل شيء يُمسح عند إغلاق الصفحات الخفية.</div>"
                                   : @"<div class='p'><h1>🕶 Private browsing</h1>Nothing from this page is kept: no history, cookies or logins. Everything is wiped when you close the private pages.</div>"];
    else [h appendString:ar ? @"<h1>محمّل الفيديو</h1>" : @"<h1>Video Downloader</h1>"];
    if (tiles.length) [h appendFormat:@"<h2>%@</h2><div class='g'>%@</div>", ar ? @"المواقع المحفوظة" : @"Saved sites", tiles];
    if (ar) [h appendString:@"<h2>طريقة التحميل</h2>"
        "<div class='s'><b>١.</b> اكتب رابطاً أو كلمة بحث في الأعلى، أو اضغط زر اللصق.</div>"
        "<div class='s'><b>٢.</b> شغّل الفيديو في الصفحة، فيظهر زر أحمر «تحميل الفيديو» مع كل الجودات وأحجامها.</div>"
        "<div class='s'>إذا لم يظهر الزر، اضغط زر الفحص في الشريط السفلي. وزر «المزيد» فيه حفظ المواقع والسجل والتصفح الخفي والاتصال الخاص.</div>"
        "</body></html>"];
    else [h appendString:@"<h2>How to download</h2>"
        "<div class='s'><b>1.</b> Type a link or search words above, or tap paste.</div>"
        "<div class='s'><b>2.</b> Play the video; a red “Download video” button appears with every quality and its size.</div>"
        "<div class='s'>If it doesn't appear, tap the scan button in the bottom bar. The “More” button has saved sites, history, private browsing and private connection.</div>"
        "</body></html>"];
    return h;
}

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
static BOOL adblockOn(void) { NSNumber *v = [NSUserDefaults.standardUserDefaults objectForKey:@"vg_adblock"]; return v ? v.boolValue : YES; }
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

static WKContentRuleList *gAdRules;
static void compileAdRules(void (^done)(void)) {
    if (gAdRules) { if (done) done(); return; }
    NSMutableArray *rules = [NSMutableArray array];
    for (NSString *h in adHosts()) {
        NSString *re = [NSString stringWithFormat:@"^https?://([^/]*\\.)?%@[/:?]", [h stringByReplacingOccurrencesOfString:@"." withString:@"\\."]];
        [rules addObject:@{@"trigger": @{@"url-filter": re}, @"action": @{@"type": @"block"}}];
    }
    [rules addObject:@{@"trigger": @{@"url-filter": @".*"}, @"action": @{@"type": @"css-display-none", @"selector": @"ins.adsbygoogle, iframe[src*='doubleclick'], iframe[src*='googlesyndication'], [id^='google_ads'], [id^='div-gpt-ad'], .OUTBRAIN, [id^='taboola'], .trc_related_container, [class*='popunder'], [id*='popunder']"}}];
    NSString *json = [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:rules options:0 error:nil] encoding:NSUTF8StringEncoding];
    [WKContentRuleListStore.defaultStore compileContentRuleListForIdentifier:@"vg-ads-1" encodedContentRuleList:json completionHandler:^(WKContentRuleList *list, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{ gAdRules = list; if (done) done(); });
    }];
}

#pragma mark - الصفحة الواحدة

@interface VGTab : NSObject <WKScriptMessageHandler>
@property (nonatomic, strong) WKWebView *web;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *found;
@property (nonatomic, weak) BrowserVC *owner;
@property (nonatomic, copy) NSString *allowOnce;   // رابط وافق عليه المستخدم
@property (nonatomic, strong) NSURLRequest *pending;  // صفحة محفوظة تُحمَّل عند فتحها
@property (nonatomic) BOOL priv, desktop;
@end

@interface BrowserVC ()
@property (nonatomic, strong) NSMutableArray<VGTab *> *tabs;
@property (nonatomic, strong) VGTab *current;
@property (nonatomic, strong) UIView *webHost;
@property (nonatomic, strong) UITextField *urlField;
@property (nonatomic, strong) UIImageView *fieldIcon;
@property (nonatomic, strong) UIButton *grabBtn;
@property (nonatomic, strong) UIProgressView *loadBar;
@property (nonatomic, strong) UIBarButtonItem *libItem, *tabsItem, *backItem, *fwdItem, *moreItem, *reloadItem, *bookItem;
@property (nonatomic) NSInteger blockedCount;
@property (nonatomic, strong) UILabel *toast;
- (void)tab:(VGTab *)t found:(NSString *)url page:(NSString *)page title:(NSString *)title;
- (void)linkHeld:(NSString *)href tab:(VGTab *)t;
@end

@implementation VGTab
- (void)userContentController:(WKUserContentController *)uc didReceiveScriptMessage:(WKScriptMessage *)m {
    NSDictionary *d = [m.body isKindOfClass:NSDictionary.class] ? m.body : nil;
    if (d[@"url"]) [self.owner tab:self found:d[@"url"] page:self.web.URL.absoluteString ?: d[@"page"] title:self.web.title ?: d[@"title"]];
    else if ([d[@"lp"] isKindOfClass:NSString.class]) [self.owner linkHeld:d[@"lp"] tab:self];
}
@end

static NSString *const kDesktopUA = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15";
static UIColor *privColor(void) { return [UIColor colorWithRed:0.20 green:0.15 blue:0.33 alpha:1]; }

@implementation BrowserVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.tabs = [NSMutableArray array];

    self.webHost = [UIView new];
    self.webHost.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.webHost];

    UITextField *f = [UITextField new];
    f.placeholder = L(@"ابحث أو اكتب رابطاً");
    f.borderStyle = UITextBorderStyleNone;
    f.backgroundColor = UIColor.tertiarySystemFillColor;
    f.layer.cornerRadius = 10;
    f.font = [UIFont systemFontOfSize:15];
    f.keyboardType = UIKeyboardTypeWebSearch;
    f.autocapitalizationType = UITextAutocapitalizationTypeNone;
    f.autocorrectionType = UITextAutocorrectionTypeNo;
    f.returnKeyType = UIReturnKeyGo;
    f.clearButtonMode = UITextFieldViewModeWhileEditing;
    f.delegate = self;
    f.frame = CGRectMake(0, 0, 280, 36);
    UIView *lv = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 32, 36)];
    self.fieldIcon = [[UIImageView alloc] initWithFrame:CGRectMake(9, 10, 16, 16)];
    self.fieldIcon.contentMode = UIViewContentModeScaleAspectFit;
    [lv addSubview:self.fieldIcon];
    f.leftView = lv; f.leftViewMode = UITextFieldViewModeAlways;
    self.urlField = f;
    self.navigationItem.titleView = f;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"doc.on.clipboard"] style:UIBarButtonItemStylePlain target:self action:@selector(pasteGo)];
    self.reloadItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.clockwise"] style:UIBarButtonItemStylePlain target:self action:@selector(reloadOrStop)];
    self.navigationItem.leftBarButtonItem = self.reloadItem;

    self.loadBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleBar];
    self.loadBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.loadBar.progressTintColor = VGAccent;
    [self.view addSubview:self.loadBar];

    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.backgroundColor = VGAccent;
    [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightBold];
    b.layer.cornerRadius = 26;
    b.layer.shadowOpacity = 0.25; b.layer.shadowRadius = 8; b.layer.shadowOffset = CGSizeMake(0, 3);
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 26, 0, 26);
    b.translatesAutoresizingMaskIntoConstraints = NO;
    b.hidden = YES;
    [b addTarget:self action:@selector(showFound) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:b];
    self.grabBtn = b;

    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.webHost.topAnchor constraintEqualToAnchor:g.topAnchor],
        [self.webHost.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.webHost.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.webHost.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.loadBar.topAnchor constraintEqualToAnchor:g.topAnchor],
        [self.loadBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.loadBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [b.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [b.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-16],
        [b.heightAnchor constraintEqualToConstant:52],
    ]];

    self.navigationController.toolbarHidden = NO;
    UIBarButtonItem *sp = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    // أسهم الرجوع والتقدم تتبع اتجاه اللغة تلقائياً
    self.backItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"chevron.backward"] style:UIBarButtonItemStylePlain target:self action:@selector(goBack)];
    self.fwdItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"chevron.forward"] style:UIBarButtonItemStylePlain target:self action:@selector(goForward)];
    UIBarButtonItem *scan = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"sparkle.magnifyingglass"] ?: [UIImage systemImageNamed:@"magnifyingglass"] style:UIBarButtonItemStylePlain target:self action:@selector(deepScan)];
    scan.accessibilityLabel = L(@"فحص الصفحة");
    self.bookItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"book"] style:UIBarButtonItemStylePlain target:self action:@selector(openBookmarks)];
    self.bookItem.accessibilityLabel = L(@"المواقع المحفوظة");
    self.tabsItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"square.on.square"] style:UIBarButtonItemStylePlain target:self action:@selector(showTabs)];
    self.libItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.down.circle"] style:UIBarButtonItemStylePlain target:self action:@selector(openLibrary)];
    self.moreItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"ellipsis.circle"] style:UIBarButtonItemStylePlain target:self action:@selector(moreMenu)];
    self.moreItem.accessibilityLabel = L(@"المزيد");
    self.toolbarItems = @[self.backItem, sp, self.fwdItem, sp, scan, sp, self.bookItem, sp, self.tabsItem, sp, self.libItem, sp, self.moreItem];
    compileAdRules(^{ [self applyAdRules]; });
    VGApplyProxy();

    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(jobsChanged) name:VGJobsChanged object:nil];
    [nc addObserver:self selector:@selector(openFromLibrary:) name:@"VGOpenURL" object:nil];
    [nc addObserver:self selector:@selector(refreshHomes) name:VGBookmarksChanged object:nil];
    [nc addObserver:self selector:@selector(updateField) name:VGProxyChanged object:nil];
    [nc addObserver:self selector:@selector(closeAll) name:@"VGCloseAllTabs" object:nil];
    [nc addObserver:self selector:@selector(adblockChanged) name:@"VGAdblockChanged" object:nil];
    [self restoreTabs];
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"vg_always_private"]) [self newTab:nil lazy:nil priv:YES];
    [self jobsChanged];
}

- (BOOL)currentIsPrivate { return self.current.priv; }

#pragma mark - الصفحات

// الصفحات المفتوحة تبقى كما هي بعد الخروج من التطبيق والرجوع (الخفية لا تُحفظ)
- (void)saveTabs {
    NSMutableArray *u = [NSMutableArray array];
    NSUInteger cur = 0;
    for (VGTab *t in self.tabs) {
        if (t.priv) continue;
        if (t == self.current) cur = u.count;
        NSString *s = t.web.URL.absoluteString ?: t.pending.URL.absoluteString;
        [u addObject:(s && ![s isEqualToString:@"about:blank"]) ? s : @""];
    }
    [NSUserDefaults.standardUserDefaults setObject:@{@"urls": u, @"cur": @(cur)} forKey:@"vg_tabs"];
}
- (void)restoreTabs {
    NSDictionary *s = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"vg_tabs"];
    NSArray *urls = [s[@"urls"] isKindOfClass:NSArray.class] ? s[@"urls"] : @[];
    if (!urls.count) { [self newTab:nil]; return; }
    NSUInteger cur = MIN([s[@"cur"] unsignedIntegerValue], urls.count - 1);
    NSMutableArray *made = [NSMutableArray array];
    for (NSUInteger i = 0; i < urls.count; i++) {
        NSURL *u = [urls[i] length] ? [NSURL URLWithString:urls[i]] : nil;
        VGTab *t = [self newTab:nil lazy:u ? [NSURLRequest requestWithURL:u] : [NSURLRequest requestWithURL:[NSURL URLWithString:@"about:blank"]] priv:NO];
        if (!u) t.pending = nil;
        [made addObject:t];
    }
    [self switchTo:made[cur]];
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
    [cfg.userContentController addUserScript:[[WKUserScript alloc] initWithSource:kDetectJS injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:NO]];
    [cfg.userContentController addUserScript:[[WKUserScript alloc] initWithSource:kLongPressJS injectionTime:WKUserScriptInjectionTimeAtDocumentEnd forMainFrameOnly:YES]];
    [cfg.userContentController addScriptMessageHandler:t name:@"vg"];
    if (adblockOn() && gAdRules) [cfg.userContentController addContentRuleList:gAdRules];
    cfg.preferences.javaScriptCanOpenWindowsAutomatically = NO;
    WKWebView *w = [[WKWebView alloc] initWithFrame:CGRectZero configuration:cfg];
    w.customUserAgent = VGUserAgent;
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
    if (lazy) { t.pending = lazy; [self updateTabsItem]; return t; }
    [self switchTo:t];
    if (req) [w loadRequest:req]; else [w loadHTMLString:homeHTML(priv) baseURL:nil];
    [self updateTabsItem];
    [self saveTabs];
    return t;
}
- (void)pulled:(UIRefreshControl *)rc {
    [rc endRefreshing];
    if (self.current.web.URL && ![self.current.web.URL.absoluteString isEqualToString:@"about:blank"]) [self.current.web reload];
    else [self.current.web loadHTMLString:homeHTML(self.current.priv) baseURL:nil];
}

- (void)switchTo:(VGTab *)t {
    [self.current.web removeFromSuperview];
    self.current = t;
    if (t.pending) { [t.web loadRequest:t.pending]; t.pending = nil; }
    else if (!t.web.URL && !t.web.isLoading) [t.web loadHTMLString:homeHTML(t.priv) baseURL:nil];
    [self.webHost addSubview:t.web];
    [NSLayoutConstraint activateConstraints:@[
        [t.web.topAnchor constraintEqualToAnchor:self.webHost.topAnchor],
        [t.web.bottomAnchor constraintEqualToAnchor:self.webHost.bottomAnchor],
        [t.web.leadingAnchor constraintEqualToAnchor:self.webHost.leadingAnchor],
        [t.web.trailingAnchor constraintEqualToAnchor:self.webHost.trailingAnchor],
    ]];
    NSString *u = t.web.URL.absoluteString;
    self.urlField.text = (u && ![u isEqualToString:@"about:blank"]) ? u : @"";
    self.loadBar.hidden = t.web.estimatedProgress >= 1 || !t.web.isLoading;
    [self updateGrab];
    [self updateNav];
    [self updateField];
    [self saveTabs];
}

- (void)closeTab:(VGTab *)t {
    [t.web stopLoading];
    [t.web removeObserver:self forKeyPath:@"estimatedProgress"];
    [t.web removeObserver:self forKeyPath:@"loading"];
    [t.web.configuration.userContentController removeScriptMessageHandlerForName:@"vg"];
    [t.web removeFromSuperview];
    NSUInteger i = [self.tabs indexOfObject:t];
    [self.tabs removeObject:t];
    BOOL anyPriv = NO; for (VGTab *x in self.tabs) if (x.priv) anyPriv = YES;
    if (!anyPriv) VGForgetPrivateStore();   // آخر صفحة خفية: تُمسح كل بياناتها
    if (!self.tabs.count) { self.current = nil; [self newTab:nil lazy:nil priv:NO]; return; }
    if (self.current == t) {
        self.current = nil;
        // نبقى في نفس النوع (خفي/عادي) إن وجد
        VGTab *next = nil;
        for (NSInteger k = MIN(i, self.tabs.count - 1); k >= 0; k--) if (self.tabs[k].priv == t.priv) { next = self.tabs[k]; break; }
        [self switchTo:next ?: self.tabs[MIN(i, self.tabs.count - 1)]];
    }
    [self updateTabsItem];
    [self saveTabs];
}
- (void)closeAll {
    for (VGTab *t in [self.tabs copy]) [self closeTab:t];
}

- (void)updateTabsItem {
    NSUInteger n = self.tabs.count;
    NSString *img = n <= 50 ? [NSString stringWithFormat:@"%lu.square", (unsigned long)n] : @"square.on.square";
    self.tabsItem.image = [UIImage systemImageNamed:n > 1 ? img : @"square.on.square"] ?: [UIImage systemImageNamed:@"square.on.square"];
}

- (void)updateNav {
    self.backItem.enabled = self.current.web.canGoBack;
    self.fwdItem.enabled = self.current.web.canGoForward;
    self.reloadItem.image = [UIImage systemImageNamed:self.current.web.isLoading ? @"xmark" : @"arrow.clockwise"];
    BOOL saved = [VGStore.shared bookmarkIndex:self.current.web.URL.absoluteString] != NSNotFound;
    self.bookItem.image = [UIImage systemImageNamed:saved ? @"book.fill" : @"book"];
}

// شكل خانة الرابط: بنفسجي في الخفي، وقفل أخضر عند تشغيل الاتصال الخاص
- (void)updateField {
    BOOL priv = self.current.priv, vpn = VGProxyOn();
    self.urlField.backgroundColor = priv ? privColor() : UIColor.tertiarySystemFillColor;
    self.urlField.textColor = priv ? UIColor.whiteColor : UIColor.labelColor;
    NSString *ph = priv ? L(@"تصفح خفي — ابحث أو اكتب رابطاً") : L(@"ابحث أو اكتب رابطاً");
    self.urlField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:ph attributes:@{NSForegroundColorAttributeName: priv ? [UIColor colorWithWhite:1 alpha:0.6] : UIColor.placeholderTextColor}];
    NSString *icon = vpn ? @"lock.shield.fill" : (priv ? @"eyeglasses" : (self.current.web.hasOnlySecureContent ? @"lock.fill" : @"globe"));
    self.fieldIcon.image = [UIImage systemImageNamed:icon];
    self.fieldIcon.tintColor = vpn ? UIColor.systemGreenColor : (priv ? UIColor.whiteColor : UIColor.secondaryLabelColor);
    self.navigationController.toolbar.barTintColor = priv ? privColor() : nil;
    self.navigationController.navigationBar.barTintColor = priv ? privColor() : nil;
    self.navigationController.toolbar.tintColor = priv ? UIColor.whiteColor : nil;
    self.navigationController.navigationBar.tintColor = priv ? UIColor.whiteColor : nil;
}

- (NSString *)tabTitle:(VGTab *)t {
    NSString *title = t.web.title.length ? t.web.title : (t.web.URL.host ?: (t.pending.URL.host ?: (t.priv ? L(@"صفحة خفية") : L(@"صفحة جديدة"))));
    if (title.length > 40) title = [[title substringToIndex:40] stringByAppendingString:@"…"];
    return t.priv ? [@"🕶 " stringByAppendingString:title] : title;
}

- (void)showTabs {
    NSUInteger np = 0; for (VGTab *t in self.tabs) if (t.priv) np++;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:L(@"الصفحات المفتوحة (%@)"), VGArNum(self.tabs.count, 0)] message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:L(@"＋ صفحة جديدة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [self newTab:nil lazy:nil priv:NO]; [self.urlField becomeFirstResponder]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"🕶 صفحة خفية جديدة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [self newTab:nil lazy:nil priv:YES]; [self.urlField becomeFirstResponder]; }]];
    for (VGTab *t in self.tabs) {
        NSString *mark = t == self.current ? @"● " : @"";
        NSString *cnt = t.found.count ? [NSString stringWithFormat:L(@" — %@ فيديو"), VGArNum(t.found.count, 0)] : @"";
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@%@%@", mark, [self tabTitle:t], cnt] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self switchTo:t]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إغلاق الصفحة الحالية") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { [self closeTab:self.current]; }]];
    if (np) [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"إغلاق ومسح كل الصفحات الخفية (%@)"), VGArNum(np, 0)] style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) {
        for (VGTab *t in [self.tabs copy]) if (t.priv) [self closeTab:t]; }]];
    if (self.tabs.count > 1) [a addAction:[UIAlertAction actionWithTitle:L(@"إغلاق كل الصفحات الأخرى") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) {
        for (VGTab *t in [self.tabs copy]) if (t != self.current) [self closeTab:t]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:a from:self.tabsItem];
}

- (void)goBack { [self.current.web goBack]; }
- (void)goForward { [self.current.web goForward]; }
- (void)reloadOrStop {
    WKWebView *w = self.current.web;
    if (w.isLoading) [w stopLoading];
    else if (w.URL && ![w.URL.absoluteString isEqualToString:@"about:blank"]) [w reload];
    else [w loadHTMLString:homeHTML(self.current.priv) baseURL:nil];
}

- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)ctx {
    if (o != self.current.web) return;
    float p = self.current.web.estimatedProgress;
    self.loadBar.progress = p;
    self.loadBar.hidden = p >= 1.0 || !self.current.web.isLoading;
    [self updateNav];
}

- (void)jobsChanged {
    NSInteger running = Downloader.shared.runningCount, waiting = 0;
    @synchronized (Downloader.shared.jobs) { for (DLJob *j in Downloader.shared.jobs) if (j.state == 4) waiting++; }
    NSInteger n = running + waiting;
    NSString *img = n == 0 ? @"arrow.down.circle" : (n <= 50 ? [NSString stringWithFormat:@"%ld.circle.fill", (long)n] : @"arrow.down.circle.fill");
    self.libItem.image = [UIImage systemImageNamed:img] ?: [UIImage systemImageNamed:@"arrow.down.circle.fill"];
    self.libItem.accessibilityLabel = n ? [NSString stringWithFormat:L(@"التحميلات، %@ جارية"), VGArNum(n, 0)] : L(@"التحميلات");
}

// تحديث الصفحات الرئيسية المفتوحة بعد تغيير المواقع المحفوظة
- (void)refreshHomes {
    for (VGTab *t in self.tabs) if (!t.pending && (!t.web.URL || [t.web.URL.absoluteString isEqualToString:@"about:blank"])) [t.web loadHTMLString:homeHTML(t.priv) baseURL:nil];
    [self updateNav];
}
- (void)adblockChanged { compileAdRules(^{ [self applyAdRules]; [self.current.web reload]; }); }

#pragma mark - المزيد

- (void)openURLString:(NSString *)s mode:(NSInteger)mode {
    NSURL *u = [NSURL URLWithString:s];
    if (!u) return;
    NSURLRequest *r = [NSURLRequest requestWithURL:u];
    if (mode == 1) [self newTab:r lazy:nil priv:NO];
    else if (mode == 2) [self newTab:r lazy:nil priv:YES];
    else { [self.current.found removeAllObjects]; [self updateGrab]; [self.current.web loadRequest:r]; }
}
- (void)openBookmarks {
    BookmarksVC *b = [BookmarksVC new]; b.browser = self;
    [self.navigationController pushViewController:b animated:YES];
}
- (BOOL)onWebPage { NSString *u = self.current.web.URL.absoluteString; return u.length && ![u isEqualToString:@"about:blank"]; }

- (void)moreMenu {
    WKWebView *w = self.current.web;
    BOOL page = [self onWebPage];
    NSString *url = w.URL.absoluteString;
    BOOL saved = page && [VGStore.shared bookmarkIndex:url] != NSNotFound;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:page ? (w.title.length ? w.title : w.URL.host) : nil message:page ? w.URL.host : nil preferredStyle:UIAlertControllerStyleActionSheet];
    if (page) [a addAction:[UIAlertAction actionWithTitle:saved ? L(@"★ إزالة من المواقع المحفوظة") : L(@"☆ حفظ الموقع") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        if (saved) { [VGStore.shared removeBookmark:url]; [self showToast:L(@"أُزيل من المواقع المحفوظة")]; }
        else [self saveBookmarkPrompt]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"🕘 السجل") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        HistoryVC *h = [HistoryVC new]; h.browser = self; [self.navigationController pushViewController:h animated:YES]; }]];
    [a addAction:[UIAlertAction actionWithTitle:self.current.priv ? L(@"🌐 صفحة عادية جديدة") : L(@"🕶 صفحة خفية جديدة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [self newTab:nil lazy:nil priv:!self.current.priv]; [self.urlField becomeFirstResponder]; }]];
    [a addAction:[UIAlertAction actionWithTitle:VGProxyOn() ? [NSString stringWithFormat:L(@"🔒 الاتصال الخاص: يعمل (%@)"), VGCurrentServer()[@"name"]] : L(@"🔓 الاتصال الخاص: متوقف") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [self.navigationController pushViewController:[ProxyVC new] animated:YES]; }]];
    if (page) {
        if ([w respondsToSelector:@selector(findInteraction)]) [a addAction:[UIAlertAction actionWithTitle:L(@"🔎 البحث في الصفحة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            [w.findInteraction presentFindNavigatorShowingReplace:NO]; }]];
        [a addAction:[UIAlertAction actionWithTitle:self.current.desktop ? L(@"📱 نسخة الجوال من الموقع") : L(@"🖥 نسخة الكمبيوتر من الموقع") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            self.current.desktop = !self.current.desktop;
            w.customUserAgent = self.current.desktop ? kDesktopUA : VGUserAgent;
            [w reload]; }]];
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"🔠 حجم النص: %@٪"), VGArNum(round(w.pageZoom * 100), 0)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self zoomMenu]; }]];
        [a addAction:[UIAlertAction actionWithTitle:L(@"📤 مشاركة الصفحة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            UIActivityViewController *av = [[UIActivityViewController alloc] initWithActivityItems:@[w.URL] applicationActivities:nil];
            av.popoverPresentationController.barButtonItem = self.moreItem;
            [self presentViewController:av animated:YES completion:nil]; }]];
        [a addAction:[UIAlertAction actionWithTitle:L(@"📋 نسخ الرابط") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { UIPasteboard.generalPasteboard.URL = w.URL; [self showToast:L(@"تم نسخ الرابط")]; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:L(@"🛡️ منع الإعلانات: %@"), adblockOn() ? L(@"مفعّل") : L(@"متوقف")] style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) { [self shieldMenu]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"⚙️ الإعدادات") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        SettingsVC *s = [SettingsVC new]; s.browser = self; [self.navigationController pushViewController:s animated:YES]; }]];
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:a from:self.moreItem];
}
- (void)saveBookmarkPrompt {
    WKWebView *w = self.current.web;
    NSString *url = w.URL.absoluteString;
    UIAlertController *r = [UIAlertController alertControllerWithTitle:L(@"حفظ الموقع") message:w.URL.host preferredStyle:UIAlertControllerStyleAlert];
    [r addTextFieldWithConfigurationHandler:^(UITextField *f) { f.text = w.title.length ? w.title : w.URL.host; f.placeholder = L(@"الاسم"); f.clearButtonMode = UITextFieldViewModeAlways; }];
    [r addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [r addAction:[UIAlertAction actionWithTitle:L(@"حفظ") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [VGStore.shared addBookmark:url title:r.textFields.firstObject.text];
        [self showToast:L(@"★ حُفظ في المواقع المحفوظة")];
        [self updateNav]; }]];
    [self presentViewController:r animated:YES completion:nil];
}
- (void)zoomMenu {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:L(@"حجم النص") message:L(@"يطبّق على كل الصفحات") preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *z in @[@0.75, @0.85, @1.0, @1.15, @1.3, @1.5, @1.75]) {
        NSString *t = [NSString stringWithFormat:@"%@%@٪", fabs(self.current.web.pageZoom - z.doubleValue) < 0.01 ? @"● " : @"", VGArNum(z.doubleValue * 100, 0)];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            [NSUserDefaults.standardUserDefaults setDouble:z.doubleValue forKey:@"vg_zoom"];
            for (VGTab *x in self.tabs) x.web.pageZoom = z.doubleValue; }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:L(@"إلغاء") style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:a from:self.moreItem];
}

#pragma mark - التنقل

- (void)pasteGo {
    NSString *s = UIPasteboard.generalPasteboard.string ?: UIPasteboard.generalPasteboard.URL.absoluteString;
    if (!s.length) return;
    self.urlField.text = s;
    [self go:s];
}

- (BOOL)textFieldShouldReturn:(UITextField *)t {
    [t resignFirstResponder];
    [self go:t.text];
    return YES;
}

// الروابط تُكتب دائماً من اليسار لليمين، والنص العادي حسب لغته
- (void)textFieldDidBeginEditing:(UITextField *)t { t.textAlignment = NSTextAlignmentNatural; }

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
    if (w == self.current.web && w.URL && ![w.URL.absoluteString isEqualToString:@"about:blank"]) self.urlField.text = w.URL.absoluteString;
}
- (void)webView:(WKWebView *)w didCommitNavigation:(WKNavigation *)n {
    [[self tabFor:w].found removeAllObjects];
    if (w == self.current.web) { [self updateGrab]; [self updateNav]; }
}
// إذا أغلق النظام محتوى الصفحة في الخلفية نعيد تحميلها بدل أن تظهر فارغة
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)w {
    if (w.URL) [w reload];
}
- (void)webView:(WKWebView *)w didFinishNavigation:(WKNavigation *)n {
    [self saveTabs];
    VGTab *ft = [self tabFor:w];
    if (ft && !ft.priv && w.URL) [VGStore.shared addHistory:w.URL.absoluteString title:w.title];
    if (w == self.current.web) [self updateField];
    if (w == self.current.web) {
        if (w.URL && ![w.URL.absoluteString isEqualToString:@"about:blank"]) self.urlField.text = w.URL.absoluteString;
        [self updateNav];
    }
}

// الروابط التي تفتح نافذة جديدة تفتح في صفحة جديدة
- (WKWebView *)webView:(WKWebView *)w createWebViewWithConfiguration:(WKWebViewConfiguration *)c forNavigationAction:(WKNavigationAction *)a windowFeatures:(WKWindowFeatures *)f {
    NSURL *u = a.request.URL;
    if (!u || [u.absoluteString isEqualToString:@"about:blank"]) return nil;
    if (adblockOn() && isAdHost(u.host)) { [self blockedAd:u]; return nil; }
    NSArray *trusted = [NSUserDefaults.standardUserDefaults arrayForKey:@"vg_trusted"] ?: @[];
    if (w.URL.host && [trusted containsObject:siteOf(w.URL.host)]) { [self newTab:a.request]; return nil; }
    [self askOpen:a.request from:w popup:YES];
    return nil;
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
    if (adblockOn() && isAdHost(u.host)) {
        if (main) [self blockedAd:u];
        h(WKNavigationActionPolicyCancel); return;
    }
    if (!main) { h(WKNavigationActionPolicyAllow); return; }
    // رابط يفتح تطبيقاً آخر (متجر، تطبيقات): نسأل
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) {
        h(WKNavigationActionPolicyCancel);
        [self askOpen:a.request from:w popup:NO];
        return;
    }
    // تحويل لموقع آخر بدون ضغط من المستخدم بعد اكتمال الصفحة = غالباً إعلان
    BOOL userTap = a.navigationType == WKNavigationTypeLinkActivated || a.navigationType == WKNavigationTypeFormSubmitted || a.navigationType == WKNavigationTypeBackForward || a.navigationType == WKNavigationTypeReload;
    if (adblockOn() && !userTap && !w.isLoading && w.URL.host && u.host && ![siteOf(u.host) isEqualToString:siteOf(w.URL.host)]) {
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
    self.toast.frame = CGRectMake((self.view.bounds.size.width - w) / 2, self.view.safeAreaInsets.top + 10, w, 32);
    self.toast.alpha = 1;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideToast) object:nil];
    [self performSelector:@selector(hideToast) withObject:nil afterDelay:1.8];
}
- (void)hideToast { [UIView animateWithDuration:0.3 animations:^{ self.toast.alpha = 0; }]; }

- (void)applyAdRules {
    for (VGTab *t in self.tabs) {
        WKUserContentController *uc = t.web.configuration.userContentController;
        if (!gAdRules) continue;
        [uc removeContentRuleList:gAdRules];
        if (adblockOn()) [uc addContentRuleList:gAdRules];
    }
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
    [a addAction:[UIAlertAction actionWithTitle:L(@"☆ حفظ في المواقع المحفوظة") style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [VGStore.shared addBookmark:href title:link.host]; [self showToast:L(@"★ حُفظ في المواقع المحفوظة")]; }]];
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
    [self.grabBtn setTitle:L(@"تحميل الفيديو") forState:UIControlStateNormal];
}

- (void)presentSheet:(UIAlertController *)a from:(id)src {
    if ([src isKindOfClass:UIBarButtonItem.class]) a.popoverPresentationController.barButtonItem = src;
    else { a.popoverPresentationController.sourceView = self.grabBtn; a.popoverPresentationController.sourceRect = self.grabBtn.bounds; }
    [self presentViewController:a animated:YES completion:nil];
}

- (void)toast:(NSString *)t {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:nil message:t preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:L(@"حسناً") style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (NSString *)resName:(int)h {
    if (h >= 2160) return L(@"فور كي");
    if (h >= 1440) return L(@"٢ كي");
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
    [self.navigationController pushViewController:[LibraryVC new] animated:YES];
}

@end
