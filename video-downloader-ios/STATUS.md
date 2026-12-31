# محمّل الفيديو — iPhone (video-downloader-ios)
Browser + video downloader. Latest: 6.0 (build 10) — iPhone .ipa via theos; Mac version (Catalyst) via project.yml + ci/build.sh on build-apple.yml (dispatch app=video-downloader-ios), bundle com.abdelaziz.videograb, iOS 14+ (private connection needs iOS 17).

## Files
- main.m — app delegate, VGRTL container (VGWrapRTL), app lock / hide cover, crash reporter, VGArNum (Western digits), VGSize, localization.
- BrowserVC.m — browser screen: custom top address bar (host centered, full URL when editing, suggestions from favorites+history), bottom toolbar (back, forward, downloads, favorites, tabs glyph, ⋯ menu), tabs model, ad blocking, popup questions, link long-press sheet, video detection + quality sheet, deep scan.
- Chrome.m — shared UI: TabsVC (Safari/Chrome-style card grid with snapshots, normal/private segments), MenuVC (bottom sheet: quick buttons + grouped rows), SitesVC (favorites/history panel), VGHomeHTML (start page: favorites, frequently visited), VGSiteIcon/VGFavicon (letter icons + cached site icons).
- ListsVC.m — BookmarksVC (favorites), HistoryVC, ProxyVC (private connection servers), SettingsVC.
- Store.m — favorites/history JSON store, search engine, private data store, proxy (nw_proxy_config via dlsym, iOS 17+), server test via ipwho.is.
- Downloader.m — jobs, resumable direct + HLS downloads, session rebuilt on proxy change. TSRemuxer.m — TS→MP4. LibraryVC.m — downloads/files.

## Tab persistence (4.1)
- Application Support/VG/tabs/tabs.json (id, url, title, priv, desktop, cur) + <id>.state (WKWebView interactionState, back/forward history) + <id>.jpg thumbnail. Saved on URL/title KVO (debounced), navigation, snapshot, resign active, terminate. Private tabs kept too unless setting vg_keep_private is off (their cookies still wiped). Old NSUserDefaults vg_tabs migrated.

## 5.0 additions
- YouTube: detector reads movie_player.getPlayerResponse()/ytInitialPlayerResponse → hlsManifestUrl + progressive formats; googlevideo MSE pieces ignored. Experimental (not verified on device).
- Search suggestions (Google suggest, only when engine = Google and not private). Copied-link banner on becoming active (hasURLs + changeCount, reads pasteboard only on tap).
- Tab cards swipe to close. Keyboard shortcuts (Cmd T/W/L/R/[/]/D/Y/F, Shift-Cmd N/B/J/S/\, Esc).
- Library: extract audio to .m4a (AVAssetExportPresetAppleM4A); Mac: Show in Finder (NSWorkspace via runtime).
- Mac (Catalyst): VGDocs = ~/Downloads/تحميلات الفيديو; auto-save to Photos off by default on Mac (VGIsMac).

## 6.0 additions
- Shield.m: quick protection panel (shield button inside the address field): ads (content rules, per-site exceptions via if-domain ignore-previous-rules, key vg-ads-3-<hash>), pop-up blocking, sticky/overlay ad hider + cookie banner hider (VGShieldScript user script), redirect question, per-site off (vg_shield_off).
- New windows: user-initiated (WKNavigationAction _isUserInitiated via KVC, fallback linkActivated) open straight in a new tab like Chrome; script pop-ups blocked with a small bar to open them. Cmd-click / middle click (modifierFlags/buttonNumber via KVC) → background tab.
- Wide layout (Mac, iPad, width >= 700): tab strip at top (rebuildStrip), back/forward/reload/home left of the field, star/sites/downloads/tabs/menu right, favorites bar (vg_bmbar), bottom toolbar hidden. Mac: hidden title, min size 820x560, desktop user agent by default on Mac/iPad.
- Reopen closed page (Cmd-Shift-T), Cmd-1..9, Ctrl-Tab. ci/build.sh takes Mac screenshots (shot-mac*.png) after build.

## Decisions
- No UIContextMenu (mirrored Arabic): long-press → action sheets. Panels presented through VGWrapRTL.
- Private pages: non-persistent store, never saved/restored, wiped when the last one closes.
- "VPN" = in-app proxy (SOCKS5/HTTP) — real system VPN impossible with his sideload signing; user must bring a server.
- Owner rule: Western digits only.

## Open
- Never run on a device. 2026-12-11: he liked 4.0 and asked that pages never disappear after closing the app → 4.1.
