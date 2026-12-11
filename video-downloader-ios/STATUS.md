# محمّل الفيديو — iPhone (video-downloader-ios)
Browser + video downloader. Latest: 4.1 (build 8), bundle com.abdelaziz.videograb, iOS 14+ (private connection needs iOS 17).

## Files
- main.m — app delegate, VGRTL container (VGWrapRTL), app lock / hide cover, crash reporter, VGArNum (Western digits), VGSize, localization.
- BrowserVC.m — browser screen: custom top address bar (host centered, full URL when editing, suggestions from favorites+history), bottom toolbar (back, forward, downloads, favorites, tabs glyph, ⋯ menu), tabs model, ad blocking, popup questions, link long-press sheet, video detection + quality sheet, deep scan.
- Chrome.m — shared UI: TabsVC (Safari/Chrome-style card grid with snapshots, normal/private segments), MenuVC (bottom sheet: quick buttons + grouped rows), SitesVC (favorites/history panel), VGHomeHTML (start page: favorites, frequently visited), VGSiteIcon/VGFavicon (letter icons + cached site icons).
- ListsVC.m — BookmarksVC (favorites), HistoryVC, ProxyVC (private connection servers), SettingsVC.
- Store.m — favorites/history JSON store, search engine, private data store, proxy (nw_proxy_config via dlsym, iOS 17+), server test via ipwho.is.
- Downloader.m — jobs, resumable direct + HLS downloads, session rebuilt on proxy change. TSRemuxer.m — TS→MP4. LibraryVC.m — downloads/files.

## Tab persistence (4.1)
- Application Support/VG/tabs/tabs.json (id, url, title, priv, desktop, cur) + <id>.state (WKWebView interactionState, back/forward history) + <id>.jpg thumbnail. Saved on URL/title KVO (debounced), navigation, snapshot, resign active, terminate. Private tabs kept too unless setting vg_keep_private is off (their cookies still wiped). Old NSUserDefaults vg_tabs migrated.

## Decisions
- No UIContextMenu (mirrored Arabic): long-press → action sheets. Panels presented through VGWrapRTL.
- Private pages: non-persistent store, never saved/restored, wiped when the last one closes.
- "VPN" = in-app proxy (SOCKS5/HTTP) — real system VPN impossible with his sideload signing; user must bring a server.
- Owner rule: Western digits only.

## Open
- Never run on a device. 2026-12-11: he liked 4.0 and asked that pages never disappear after closing the app → 4.1.
