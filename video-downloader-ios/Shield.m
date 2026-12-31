#import "VG.h"

// الحماية: إعدادات سريعة لكل نوع من الإزعاج، واستثناء موقع معيّن
static NSUserDefaults *D(void) { return NSUserDefaults.standardUserDefaults; }
static BOOL flag(NSString *k, BOOL def) { NSNumber *v = [D() objectForKey:k]; return v ? v.boolValue : def; }

BOOL VGShieldAds(void)       { return flag(@"vg_adblock", YES); }
BOOL VGShieldPopups(void)    { return flag(@"vg_popups", YES); }
BOOL VGShieldSticky(void)    { return flag(@"vg_sticky", YES); }
BOOL VGShieldCookies(void)   { return flag(@"vg_cookies", YES); }
BOOL VGShieldRedirects(void) { return flag(@"vg_redirects", YES); }

NSArray<NSString *> *VGShieldOffSites(void) {
    NSArray *a = [D() arrayForKey:@"vg_shield_off"];
    return [a isKindOfClass:NSArray.class] ? a : @[];
}
static NSString *site(NSString *host) {
    NSArray *p = [host.lowercaseString componentsSeparatedByString:@"."];
    if (p.count <= 2) return host.lowercaseString ?: @"";
    if ([p[p.count - 2] length] <= 3 && [p.lastObject length] == 2 && p.count >= 3) return [[p subarrayWithRange:NSMakeRange(p.count - 3, 3)] componentsJoinedByString:@"."];
    return [[p subarrayWithRange:NSMakeRange(p.count - 2, 2)] componentsJoinedByString:@"."];
}
BOOL VGShieldOffFor(NSString *host) { return host.length && [VGShieldOffSites() containsObject:site(host)]; }
void VGShieldSetOff(NSString *host, BOOL off) {
    if (!host.length) return;
    NSMutableArray *m = [VGShieldOffSites() mutableCopy];
    NSString *s = site(host);
    [m removeObject:s];
    if (off) [m addObject:s];
    [D() setObject:m forKey:@"vg_shield_off"];
}

// سكربت الصفحة: يخفي الإعلانات الثابتة أعلى وأسفل الصفحة، والنوافذ التي تغطيها، ورسائل الكوكيز
NSString *VGShieldScript(void) {
    NSDictionary *cfg = @{@"sticky": @(VGShieldSticky()), @"cookies": @(VGShieldCookies()), @"off": VGShieldOffSites()};
    NSString *json = [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:cfg options:0 error:nil] encoding:NSUTF8StringEncoding];
    return [NSString stringWithFormat:@"(function(){var C=%@;var h=location.hostname.toLowerCase();"
    "for(var i=0;i<C.off.length;i++){var s=C.off[i];if(h===s||h.slice(-s.length-1)==='.'+s)return;}"
    "if(!C.sticky&&!C.cookies)return;"
    "var AD=/(^|[-_ ])(ad|ads|adv|advert|advertisement|adunit|ad-slot|adslot|banner|sticky-ad|stickyad|anchor-ad|adhesion|promo|sponsor|sponsored|dfp|gpt|taboola|outbrain|mgid|popunder|interstitial|overlay-ad)([-_ ]|$)/i;"
    "var CK=/(cookie|consent|gdpr|cmp-|onetrust|didomi|cookiebot|privacy-banner)/i;"
    "var done=new WeakSet();"
    "function label(e){return((e.id||'')+' '+(typeof e.className==='string'?e.className:'')+' '+(e.getAttribute('aria-label')||''));}"
    "function hide(e){e.style.setProperty('display','none','important');done.add(e);}"
    "function check(e){if(done.has(e)||e===document.body||e===document.documentElement)return;var t=e.tagName;if(t==='HEADER'||t==='NAV')return;"
    "var cs=getComputedStyle(e);if(cs.position!=='fixed'&&cs.position!=='sticky')return;if(cs.display==='none'||cs.visibility==='hidden')return;"
    "var r=e.getBoundingClientRect(),vw=innerWidth,vh=innerHeight;if(r.width<40||r.height<20)return;"
    "var lb=label(e);"
    "if(C.cookies&&CK.test(lb)){hide(e);return;}"
    "if(!C.sticky)return;if(e.querySelector('input[type=search],input[type=text],video'))return;"
    "var frames=e.querySelectorAll('iframe,ins.adsbygoogle,[id^=google_ads],[id^=div-gpt-ad]').length;"
    "var edge=r.top<=4||r.bottom>=vh-4;var cover=r.width>=vw*0.8&&r.height>=vh*0.7;"
    "if(cover&&(frames||AD.test(lb))){hide(e);document.documentElement.style.overflow='';document.body.style.overflow='';return;}"
    "if(edge&&r.height<vh*0.4&&(frames||AD.test(lb))){hide(e);return;}"
    "if(r.width<vw*0.6&&r.height<vh*0.5&&frames&&!e.querySelector('a[href^=\"/\"]'))hide(e);}"
    "function scan(){var all=document.body?document.body.getElementsByTagName('*'):[];for(var i=0;i<all.length&&i<4000;i++)check(all[i]);}"
    "var q=0;function soon(){if(q)return;q=setTimeout(function(){q=0;scan();},400);}"
    "scan();new MutationObserver(soon).observe(document.documentElement,{childList:true,subtree:true});"
    "addEventListener('scroll',soon,{passive:true});setTimeout(scan,1500);setTimeout(scan,4000);})();", json];
}

#pragma mark - لوحة الحماية السريعة

// تُبنى من قائمة «المزيد» نفسها (مفاتيح تشغيل وإطفاء)
MenuVC *VGShieldPanel(NSString *host, NSInteger blocked, void (^changed)(void)) {
    MenuVC *m = [MenuVC new];
    BOOL siteOff = VGShieldOffFor(host);
    m.heading = siteOff ? L(@"الحماية متوقفة في هذا الموقع") : L(@"الحماية مفعّلة");
    m.subheading = host.length ? [NSString stringWithFormat:L(@"%@ · منعنا %@ في هذه الجلسة"), host, VGArNum(blocked, 0)] : [NSString stringWithFormat:L(@"منعنا %@ في هذه الجلسة"), VGArNum(blocked, 0)];
    MenuItem *(^sw)(NSString *, NSString *, NSString *, NSString *, BOOL) = ^MenuItem *(NSString *title, NSString *icon, NSString *detail, NSString *key, BOOL def) {
        MenuItem *i = [MenuItem title:title icon:icon run:nil];
        i.isSwitch = YES; i.on = flag(key, def); i.detail = detail;
        __weak MenuItem *wi = i;
        i.run = ^{ [D() setBool:wi.on forKey:key]; if (changed) changed(); };
        return i;
    };
    NSMutableArray *secs = [NSMutableArray array];
    if (host.length) {
        MenuItem *s = [MenuItem title:[NSString stringWithFormat:L(@"الحماية في %@"), host] icon:siteOff ? @"shield.slash" : @"checkmark.shield" run:nil];
        s.isSwitch = YES; s.on = !siteOff;
        __weak MenuItem *ws = s;
        s.run = ^{ VGShieldSetOff(host, !ws.on); if (changed) changed(); };
        [secs addObject:@[s]];
    }
    [secs addObject:@[
        sw(L(@"منع الإعلانات"), @"shield.lefthalf.filled", nil, @"vg_adblock", YES),
        sw(L(@"منع النوافذ المنبثقة"), @"macwindow.badge.plus", nil, @"vg_popups", YES),
        sw(L(@"إخفاء الإعلانات الثابتة أعلى وأسفل الصفحة"), @"rectangle.bottomthird.inset.filled", nil, @"vg_sticky", YES),
        sw(L(@"إخفاء رسائل الكوكيز"), @"hand.raised", nil, @"vg_cookies", YES),
        sw(L(@"السؤال قبل التحويل المفاجئ لموقع آخر"), @"arrow.triangle.turn.up.right.diamond", nil, @"vg_redirects", YES),
    ]];
    NSArray *trusted = [D() arrayForKey:@"vg_trusted"] ?: @[];
    NSArray *off = VGShieldOffSites();
    NSMutableArray *more = [NSMutableArray array];
    if (off.count) [more addObject:[MenuItem title:[NSString stringWithFormat:L(@"إعادة الحماية لكل المواقع المستثناة (%@)"), VGArNum(off.count, 0)] icon:@"arrow.counterclockwise" run:^{ [D() removeObjectForKey:@"vg_shield_off"]; if (changed) changed(); }]];
    if (trusted.count) [more addObject:[MenuItem title:[NSString stringWithFormat:L(@"مسح المواقع المسموح لها بالنوافذ (%@)"), VGArNum(trusted.count, 0)] icon:@"trash" run:^{ [D() removeObjectForKey:@"vg_trusted"]; }]];
    if (more.count) [secs addObject:more];
    m.sections = secs;
    return m;
}
