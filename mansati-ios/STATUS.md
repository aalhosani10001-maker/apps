# منصّاتي — mansati-ios
iPhone catalog for Netflix/OSN+/Prime/Apple TV… (UAE) over JustWatch GraphQL. Bundle com.abdelaziz.mansati, iOS 15+, theos ObjC. Latest: 2.1 (build 20).

## Files
- main.m — app delegate, tabs, background refresh, update check on open (every 6h), crash reporter.
- Core.m — MNTitle/MNQuery/MNStore (state, list, episodes, backup) + MNAPI: gql queue (3 parallel, budget 30/min screens, 15/min background, 429 cooldown), disk cache Caches/mngql (SHA-256 key, stale fallback for screen requests), titles/details/showEpisodes, refreshShows, checkUpdates, reminders.
- Batch.m — request batching with GraphQL aliases: rows (6 home rows per request, split in halves on GQL error), peekRows (instant from disk), detailsBatch (15/request), episodesBatch (5 shows/request).
- Home.m — home rows; loadRowsMaxAge: shows saved rows instantly, refetches if older than 3h; pull = force.
- Discover.m, Detail.m, List.m, Extra.m, Views.m, Cloud.m (Google sign-in/Firestore, waiting for Firebase file).

## Decisions
- Root fix for 429 (2.1): JustWatch blocked his IP because each open fired ~20 home requests + details for every list title + episode refresh per show. Now ~3 home requests (cached 3h), checkUpdates 1 request / 15 titles every 6h, episodes 1 request / 5 shows.
- No UIContextMenu (RTL mirrored) — long-press action sheet. Strip NSNull. Western digits only.

## Open
- 2.1 built locally (cloud build minutes ran out this month). Verify 2.1 on device (can't reach JustWatch from build machine). If JustWatch rejects aliased batches → they auto-split; if still blocked, move episodes to a second source.
- Widget not done (needs Swift). Firebase settings file pending.
