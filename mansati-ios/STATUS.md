# منصّاتي — mansati-ios
iPhone catalog for the user's streaming platforms (UAE). Bundle com.abdelaziz.mansati, iOS 15+, theos ObjC. Current: 3.3 (build 28) — official sources + «ليل هادئ» theme.

## Sources (3.0)
- TMDB (official, free key in TMDB.m `TMDB_KEY`): browse/discover, search (Arabic+English), providers per country, details, seasons/episodes, cast, trailers, person credits, /find by IMDb id.
- IMDb official daily dataset title.ratings.tsv.gz (personal use) → Ratings.m packs to sorted uint64 file (id<<32 | votes<<8 | rating*10), mmap + binary search. MNTitle.imdb/votes getters read it live. Refresh daily on Wi-Fi.
- JustWatch GraphQL only in Watch.m: one request when a detail page opens / "watch" tapped → direct app links, leaving dates, Arabic subs/dub. Fallback: platform search URL / TMDB watch page.

## IDs
- Titles: "m:<tmdb>" / "s:<tmdb>"; seasons "s:<id>:<n>"; episodes "s:<id>:<s>:<e>". Old JustWatch ids (no ":") migrated by Migrate.m via IMDb id → /find (fallback search title+year); full pre-migration copy in Documents/mansati-before-3.0.json; unmatched retried after 1 day.
- Platforms: TMDB provider_id strings.

## Files
- main.m — app delegate, tabs, BG refresh, ratings refresh, update check every 6h (skipped while migration pending).
- Core.m — helpers, MNTitle/MNOffer/MNQuery, MNStore (state, list, episodes, backup/restore → triggers migration).
- Net.m — MNNet: queue (8 parallel, ≤30 req/s), 10s timeout, disk cache Caches/mnnet (sha256 of url+body), stale fallback on any failure, in-flight de-dup.
- TMDB.m — MNAPI: packages, feeds (titles:offset:count with local filters imdb/age/search-platforms; 6 rounds max), enrich (details+external_ids+providers+cert, 24h), details, episodes, showEpisodes (append season/1..20), refreshShows, checkUpdates, reminders, cast/trailer/person/findIMDb; imdb id map persisted (Application Support/imdb/map.plist).
- Ratings.m, Watch.m, Migrate.m — see above.
- Home.m (rows via titles feed; pull = forceFresh), Discover.m (search direct, no translation), Detail.m (offers open via MNWatch), Extra.m (actor page via TMDB), Views.m, List.m (settings footer shows rating update time), Cloud.m (Google sign-in, waiting for Firebase file).

## Decisions
- 2.1 batching/disk cache was not enough (JustWatch blocks home IP) → 3.0 moves all traffic to official sources (user approved 2026-12-03).
- No UIContextMenu (RTL mirrored) — long-press action sheet. Strip NSNull. Western digits only.

## Open
- TMDB key added 2026-12-10. Live probe (public WEB repo, tools/probe-mansati.py w/o TMDB part): IMDb ratings file 8.8MB 1.74M rows OK, JW link query + packages OK. TMDB responses not live-tested (private CI minutes exhausted; key must not go to the public repo).
- TV age filter applied locally from content ratings (unknown rating → excluded when age filter set).
- Widget not done (needs Swift).

## Theme (3.1, user picked «ليل هادئ»)
- MN.h: bg #12151C, card #1B2029, card2 #252B36, accent teal #5EC4B6 with dark text MNOnAccent #0E2B27, text MNText #E6E8EB, dim #8A93A3, gold #F2C94C.
- Poster: rating small dark pill bottom-left (gold text), seen/fav marks 18pt top-right, platform logos 17pt bottom-right, radius 12; home row items 106pt; thinner tab icons.
- Sort is an action sheet (no UIMenu). All digits Western; Arabic date formatter uses ar@numbers=latn.

## My list sections (3.2)
- MNFollowSections (List.m): mine «مسلسلاتي» (started/finished shows with unseen aired eps within 30 days or isNew → badge count; else next ep within 10 days → countdown), soon «قريباً» (>10 days, not-started premieres, caught-up shows with TMDB status In Production/Returning Series stored in track.status), continue «تابع المشاهدة», notstarted, watched.
- Home shows only «مسلسلاتي». قائمتي: «مسلسلاتي» row on top + segmented switcher (قريباً/أكملها/لم أبدأها/شاهدته, choice saved in mn_listGroup) + selected group row.
- 3.2.1: undated episodes after the last aired one count as NOT aired (old source gave no dates for unaired eps, so mark-watched/applyWatched marked future eps). repairFutureSeen at launch + dropFutureSeen on every episode refresh removes seen marks from unaired eps; future eps cannot be marked (clock icon in detail).
- 3.2.2 (user choice 2026-12-11): «مسلسلاتي» = every followed series: new eps first, then any dated next ep (no 10-day cap), then caught-up shows awaiting a new season (In Production/Returning Series) last. «قريباً» = not-started premieres only.
- 3.2.3: search with no platform logo picked shows ALL titles (TMDB), his-platform ones first; any enriched title (t.full) with no offer on his platforms shows gold «ليس على منصاتك» under its name in every grid (Views.m show:). Filters sheet switch «ابحث في كل المنصات…» browses all of TMDB. Built locally (theos installed by hand: root can't run install-theos; L1ghtmann toolchain + theos/sdks iPhoneOS16.5 + apt rsync). Private CI minutes exhausted since 2026-12-03.
- 3.2.4 (user 2026-12-12): «مسلسلاتي» = what he is watching: new unseen eps (fresh, count badge) → started backlog with unseen eps (any age, by last activity) → next ep within 14 days (countdown). «قريباً» = official date beyond 14 days (any started/finished show, plus not-started premieres). New tab «بلا موعد» (key waiting) = caught up, no date (In Production first, Returning Series, or ended-but-not-marked). Tabs: قريباً / بلا موعد / لم أبدأها / شاهدته.
- 3.3 (user idea 2026-12-12): قائمتي has a top switch مسلسلات | أفلام (mn_listMode). Series = previous sections (movies removed from لم أبدأها/شاهدته). Movies = 3 rows: لم أشاهده (on his platforms first), قريباً (MNTitle.released from TMDB release_date in the future, countdown; or year > this year), شاهدته. One forced checkUpdates on first launch of 3.3 to fill release dates.

## 3.4 (2026-12-12)
- MNQuery.notMine: only titles NOT on my platforms (packagesFor → all, forces enrich, passes rejects onPlatforms).
- Home bottom rows (type-aware: series if view type = series, else movies): «أفضل أفلام <year>», «أفضل أفلام <year-1>» (allPlatforms, IMDB_SCORE), «أفلام ليست على منصاتك» (notMine, imdb ≥ 7, last 3 years).
- Discover filter switch «فقط الأعمال التي ليست على منصاتي».

## 3.5 (2026-12-12)
- Google sign-in + Firestore sync live: Resources/GoogleService-Info.plist from Firebase project movie-10001 (bundle com.abdelaziz.mansati). Firestore doc users/{uid}; rules: owner-only.
- Settings dates use ar@numbers=latn.

## 3.6 (2026-12-12)
- Awards.m: MNAwards loads https://raw.githubusercontent.com/aalhosani10001-maker/WEB/awards/awards.json (built weekly by WEB/.github/workflows/awards.yml + awards/build.py from Wikidata: winners only, groups oscars/globes/emmys/bafta/palme/lion/bear/sag/critics; rows [id, group, year, cat]). MNAwardsVC (MNGridVC subclass): filter sheet award/year/type, enrich in chunks of 30 while scrolling. Home row «الفائزون بالجوائز» (follows top switch; page opens with movies+series).
- absorb now fills title/year/pop/vote/descAr (stubs start with id only).
- One-time mn_add36: adds STARZPLAY, Shahid VIP, TOD to my platforms if present in AE provider list.

## 3.6.1 (2026-12-12)
- Settings platform list was only my selected platforms since 3.0 (filter on types FLATRATE, TMDB packages have empty types) → removed filter; «كل المنصات» shows all AE providers again.
- restore merge: platforms = union (current order first), no longer replaced by the backup's list.
- add-once flag renamed mn_add362 so StarzPlay/Shahid/TOD are added again after his merge.

## 3.7 (2026-12-14)
- Horizontal rows started at the LEFT end (contentOffset 0) although the flow layout is flipped RTL, so the first items were hidden off the right edge. MNRTLStart(scroll) (Views.m, swizzled layoutSubviews for flagged scroll views) pins the start at the right edge, re-pins when content changes while the user is still at the start. Used on home/list rows, detail similar/genres/seasons/cast. Discover chips and platform bar already did this by hand.

## 3.8 (2026-12-14)
- «مسلسلاتي» order (home + My list): shows with unwatched aired episodes sorted by last activity (last episode marked first = right edge), then next-episode-within-14-days by countdown. Fresh-new no longer jumps ahead (badge still shows).

## 3.9 (2026-12-16) — widget
- Widget source: public WEB repo mansati-widget/ (SwiftUI + WidgetKit + AppIntents, iOS 17), built by WEB/.github/workflows/mansati-widget.yml on GitHub macOS (dispatch input os; arm64 queue was full, macos-13 retired — macos-14/15-intel/26 work) → branch widget-build (MansatiWidget.appex.zip, build.log, errors.txt).
- Vendored here: mansati-ios/Widget/MansatiWidget.appex; post-build.sh copies it into PlugIns and ldid-signs with widget-entitlements.plist; main app signed with entitlements.plist (app group group.com.abdelaziz.mansati).
- Widget.m: MNWidgetSave writes <group>/widget.json {mine:[id,title,poster,badge,note,soon,unseen:[{id,code}]], soon:[...]} on MNListChanged (1.5s debounce), launch, active, background. MNWidgetApplyPending applies <group>/pending.json [{ep,show}] written by the widget's MarkSeen intent.
- Deep link mansati://open?id=<jwid> (CFBundleURLTypes) → My list tab + detail.
- Widget refresh: intent reload is immediate; app-side changes reach the widget on its 15-min timeline (WidgetCenter not callable from ObjC).
- Sizes: small = first «مسلسلاتي» item + «شاهدت» button; medium = 4 posters with ✓ buttons; large = 4 posters + «قريباً» list.

## 3.9.1 (2026-12-19)
- [stated] widget appeared but empty on his phone. Likely cause: external signing changes the app-group id, so both sides saw no shared folder. Now app (Widget.m) and widget read the real groups from embedded.mobileprovision and use every channel: all app-group folders + shared keychain (keychain-access-groups, wildcard → <prefix>mansati). Files renamed mansati-widget.json / mansati-pending.json.
- Widget empty state shows «رمز 1» (no channel) or «رمز 2» (channel but no data) with channel count; Settings footer shows «ربط الودجت: مجلدات N، مفاتيح M».
- Widget workflow default runner macos-15-intel (macos-13 retired).

## 3.9.2 (2026-12-19)
- [stated] 3.9.1 widget showed «رمز 2 · قنوات 1»: the widget has one channel but the app writes elsewhere (signing gives each its own keychain group / no shared app group).
- New cloud channel independent of signing: Firestore doc widgets/w-<identifierForVendor> (field json = snapshot) and widgets/w-<idfv>-p (pending marks). App: Widget.m cloudPut/cloudGet with API key from GoogleService-Info.plist. Widget: key/project injected into appex Info.plist by post-build.sh (MNFirebaseKey/MNFirebaseProject) so the public WEB repo has no key. Widget keeps its own cache (Caches/mansati-last.json), picks newest of own/local/cloud.
- Needs Firestore rule: match /widgets/{id} { allow read: if true; allow write: if request.resource.data.keys().hasOnly([json,t]) && request.resource.data.json is string && request.resource.data.json.size() < 300000; }
- Diagnostics: widget empty state «رمز <local channels> · سحابة <http status>»; settings footer «ربط الودجت: … سحابة تعمل/رمز N».

## 3.10 (2026-12-19)
- «مسلسلاتي» sort key = max(last episode marked, release time of newest unseen aired episode) — a new episode moves the show to the right too.
- Detail «أعمال مشابهة»: TMDB /recommendations + /similar of the title, filtered: anime only with anime (genre 16 + ja), ko/ar/tr only same language, ≥1 shared genre; scored by shared genres + language + country; enriched, IMDb within ±1.2 of the title preferred; up to 12.

## 3.10.1
- Net.m: new top lane (getNow) — detail page, seasons, similar and story requests jump ahead of background enrichment (was stuck behind it: endless spinner, no similar, no translation).
- Core.m MNTranslateTo: three fallbacks (gtx, clients5 dict-chrome-ex, mymemory ≤480 chars), 8s timeout each.
- Detail.m loadSimilar: shows candidates immediately, re-ranks by IMDb after enrich.

## 4.0 (2026-12-20, user picked «نهار» mockup + day/night option, "do all improvements")
- Theme: MN.h colors are now MNColor(i) dynamic (night = old palette, day = #F6F4EF bg / #0F766E accent). Settings «المظهر»: حسب الجوال / ليل / نهار (mn_theme). main.m buildRoot rebuilds tabs on MNThemeChanged and sets UITraitCollection.currentTraitCollection so CGColors resolve right; MNTabs posts the change when the phone switches in mode 0.
- Home: table header = MNHeroView («تابع المشاهدة»: first «مسلسلاتي» show with an aired unseen ep; شاهد opens platform, شاهدت marks with spring check + haptic) + MNQuickBar. Quick bar platform buttons are now small logo pills (28pt logo, no name). Posters 118pt, row headings 20 heavy. Calendar button on home nav.
- Plus.m: MNPicks («مقترحة لك»: TMDB recommendations of ≥4★ rated + recent titles, my platforms only, cached 12h in mn_picks), MNCalendarVC (episodes of list shows, −1..60 days, grouped by day), custom lists (state.lists {id:{name,at,items}}; sheet from long-press & detail; MNCustomListsVC from قائمتي), episode/season ratings (state.eprate, long-press episode row or season button).
- Backup keys += rated, lists, eprate. Stats: «سنة YYYY» block. Detail: translated story stored into the title (descAr). Episode check animates.
- Widget unchanged (3.9.3 appex); still waiting for the user's diagnostic line if empty.

## 4.1 (2026-12-20)
- Genre «أنمي» (code anm): TMDB genre 16 + with_original_language=ja; titles get anm when animation + original_language ja; exclude anm is local-only (does not drop all animation).

## 4.2 (2026-12-20) user: "design did not change"
- Cause: theme default was «حسب الجوال» and his phone is dark → old night palette. Default is now «نهار» (mn_theme unset → 2).
- Fonts bundled (Resources/fonts, UIAppFonts): Noto Kufi Arabic Bold/ExtraBold for headings (size≥18 & bold), IBM Plex Sans Arabic for all other text; MNFont maps by weight. Row head 40pt tall, poster labels 20/18.
- Hero card always shows: falls back to the nearest upcoming episode (kicker «الحلقة القادمة», countdown, no شاهدت button).

## 4.3 (2026-12-20) user: closer to the mockup, smaller headings/spacing, two full rows visible on open
- MNRowLayout 100x150, MNPosterCell compact mode (height < w*1.5+20): title (white 13 bold, right) + ★score (right) + platform logo (left) inside the poster over a bottom gradient; grids keep labels below.
- Row cell: head Kufi Bold 16, «الكل ‹» 13, row height 204. Quick bar 80 tall (type 36, pills 50x34 with 22pt logos). Hero 164 tall, name 22.
- Budget on 852pt phone: nav 91 + header 258 + 2 rows 408 + tab 83 = 840.

## 4.4 (2026-12-20)
- Home hero is MNHeroCarousel: every show with an aired unseen ep (fallback: up to 10 upcoming), infinite paging with 3 reused MNHeroView pages; Arabic: next is on the left. Page dots.
- English UI: Lang.m + Resources/lang-en.json (421 exact + 76 format patterns generated from every Arabic literal). Swizzles UILabel/UIButton/UITextField/UISearchBar/VC+navitem/bar items/alerts/actions/contextual/segmented → MNT(). English = LTR container, MNRTLStart off, Right alignment → natural, story shows original English, dates en_US. Setting «اللغة» (mn_lang). New Arabic strings must be added to lang-en.json (regenerate with the extractor in STATUS notes).
- Widget 4.4 (WEB mansati-widget): small rotates through shows with unseen eps (timeline entry every 15 min, NextShow intent button "i/n ‹"), colors follow phone day/night. Appex vendored.

## 4.5 (2026-12-20)
- Bug: «مسلسلاتي» order — a show with an episode released TODAY got sort time = now (now − 0 days) on every rebuild, so it always beat a show you just marked. Fix: release time = start of the release day (List.m follow block).

## 4.6
- Episodes released today: sort time = moment the app first noticed it (state.epFirst[epId]); first run after upgrade stamps start of day so nothing jumps. Source (TMDB) has air date only, no hour.

## 4.7
- Two-part badge on «مسلسلاتي» posters: yellow «نزلت اليوم» / pale «نزلت أمس» (freshest unseen aired 0/1 days ago, MNTitle.badgeDay) + dark «باقي N». Count badges now say «باقي N حلقات». Hero sub adds «· باقي N». Widget snapshot badge = «نزلت اليوم · باقي 8», widget Badge splits it (widget 4.7 vendored).

## 4.8
- Poster marks (bookmark/check) drop below the badge when the badge reaches them (was covering «نزلت اليوم»).

## 4.9 (2026-12-29)
- Bug: «مسلسلاتي»/قريباً/بلا موعد empty for ~1 min after opening. Cause: MNStore restore (called by cloud pull when the cloud copy is newer) wiped epsCache, so follow sections had no episodes until refetch. Fix: restore keeps epsCache (Migrate resets it itself when needed).
