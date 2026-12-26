# Notes for Claude (build environment)

Owner: Abdelaziz. Reply to him ONLY in Arabic, no Latin words (see memory). Each folder = one app; see README.md.

## iOS apps (theos, Objective-C, no Mac)
- Needs theos at /opt/theos + iOS toolchain + ldid. If missing in a fresh session:
  `bash -c "$(curl -fsSL https://raw.githubusercontent.com/theos/theos/master/bin/install-theos)"` (Linux installs toolchain),
  SDK: sparse-checkout iPhoneOS16.5.sdk from github theos/sdks into $THEOS/sdks (newer SDKs: github xybp888/iOS-SDKs).
- Build: `export THEOS=/opt/theos PATH=/opt/tools:$PATH; make FINALPACKAGE=1`
- Package: copy .theos/obj/<App>.app into Payload/, zip → .ipa (he sideloads it himself). Bump Info.plist version every release.
- New devices (foldable iPhone) letterbox apps linked with old SDK: use UIScene lifecycle and run
  `python3 tools/patchsdk.py <binary> 27.2 && ldid -S <binary>` after build (done in mushafi-ios).
- tilfaz-appletv: theos refuses appletv on Linux; compile with clang -target arm64-apple-tvos12.0 -isysroot AppleTVOS12.4.sdk, fakesign with ldid.
- Lessons: Info.plist ATS only NSAllowsArbitraryLoads; RTL via trait-override container, no UIContextMenu (use long-press + action sheet);
  never name a method set<Prop>: for an existing property; strip NSNull from JSON; keep crash reporter.

## Mac tools (file-tools-mac, video-tools-mac, video-downloader-mac)
- HTML/JS apps (index.html + lib/).

## mushafi-ios data
- Resources/fonts/p1..p604.ttf = KFGQPC V4 (1441H) page fonts (npm @tlawat/mushaf-fonts-qpc-v4, woff2→ttf; p307 uniFCD9 & p351 uniFCC3 patched from the tajweed set).
- Resources/quran.json built from QUL qpc-v4 words + layout (github tlawat/remotion-mushaf-line-renderer example/public/data/qpc-v4) and KFGQPC hafsData_v18 (github thetruetruth/quran-data-kfgqpc); page/line of all 6236 ayat verified equal.

## Cloud build (preferred, no local theos needed)
- .github/workflows/build-ios.yml builds on GitHub servers (theos cached) on every push touching *-ios/**, or on dispatch:
  `curl -s -X POST -H "Content-Type: application/json" https://api.github.com/repos/aalhosani10001-maker/apps/actions/workflows/build-ios.yml/dispatches -d '{"ref":"main","inputs":{"app":"remoti-ios"}}'`
  (gh CLI token is invalid in sessions; plain curl to api.github.com works through the proxy.)
- Status: GET .../actions/runs?per_page=1 → read only status/conclusion; on failure read the job step names, then the build-logs artifact (grep errors only).
- Output: GitHub release tagged <Name>-<version> with the .ipa (he can download it on the iPhone). First run 2026-12-02: remoti-ios 1.2.0 OK in 85s, binary signed.
- tools/ci-build.sh <app-dir> = same silent build locally (prints OK + path, or first 15 errors). Optional per-app post-build.sh <app-path> hook (e.g. patchsdk for mushafi-ios — not added yet).
- cinema-ios on CI OK (2026-12-03, 1.3): tools/fetch-mpv.sh pulls every binaryTarget from MPVKit Package.swift (tag 1.0.0) into /opt/mpv (cached, key mpv-ios-vN); cinema pre-build.sh regenerates msgsend_stubs.s via tools/gen-msgsend-stubs.py. iOS results (summary, logs, mpv-info.txt) are force-pushed to branch `builds-ios`. Note: ci-build exit code is masked by tee — always read summary.txt.
- MPVKit libavformat has NO hls/webvtt muxers and no ac3/eac3 encoders (mp4, mpegts muxers and aac encoder exist) — cinema AirPlay.m cuts fMP4 HLS segments by hand.
- Not yet verified on CI: mushafi-ios (patchsdk hook), tilfaz-appletv (custom clang build).

- builds-ios branch also carries the .ipa (<60 MB): `git fetch --depth 1 origin builds-ios && git checkout FETCH_HEAD -- X.ipa` style read.
- sawwaq-ios = three.js web game (game/ → web/) in a WKWebView shell; see its STATUS.md.

## Swift apps (*-apple, iPhone + Mac from one SwiftUI codebase)
- .github/workflows/build-apple.yml on macos-15: xcodegen + xcodebuild via <app>/ci/build.sh → release <Name>-<ver> with .ipa + -mac.zip.
- Dispatch with inputs {"app":"laqta-apple","shots":"yes"} for simulator screenshots. Results (ipa, mac zip, shots/, logs) are force-pushed to branch `builds` — fetch with `git fetch --depth 1 origin builds` (release assets and artifacts are NOT downloadable from the session: 403 / blob host blocked). macOS minutes cost 10x — use shots only for UI changes.
- CI uses Xcode 26 (step selects /Applications/Xcode_26*). iOS-26-only APIs: wrap in `#if compiler(>=6.2) && !targetEnvironment(simulator)` + `if #available` (VTSuperResolution is missing from the simulator SDK). Another session may push to main at the same time — fetch + rebase before push.
- Each app has STATUS.md (file map, decisions, open issues).
- Owner rule (2026-12-03): Western digits 0-9 only in every app/UI string — never Arabic-Indic digits; Arabic date formatters use Locale("ar@numbers=latn").
- Lessons (laqta 1.0.0): many small views inside a NavigationStack destination (per-thumbnail views in a timeline) hung the app in SwiftUI preference resolution — draw dense UI in one Canvas. Don't pass closures formed in @MainActor types to background code. AVPlayerLayer is black in the CI simulator — use a poster frame. Diagnose hangs with `sample <pid>` in ci/shots.sh + render counters in the diag log. Use "[skip ci]" in commit messages when dispatching a shots run manually.

## Workflow
- Code map: `pip install --break-system-packages graphifyy && graphify update .` inside a project folder.
- Commit + push after every delivered version so the next chat can continue.
- fahis-apple = Mac hardware checker (AppKit + web UI) + iPhone companion over TLS-PSK; see its STATUS.md. Lesson: on the CI Mac the Local Network prompt blocks Bonjour registration (nobody clicks Allow) — test links via 127.0.0.1; mDNS service names max 63 bytes (Arabic = 2 bytes/char).
- CI: macOS runners may be refused for capacity (job 'cancelled' with no steps) — dispatch macos-15, macos-15-intel and macos-14 together and cancel the rest.
- harfi-apple = Arabic/multilingual iPhone keyboard extension with its own C typing engine; see its STATUS.md. Real extension can be tested in the CI simulator by writing AppleKeyboards to .GlobalPreferences then rebooting it (ci/shots.sh).
