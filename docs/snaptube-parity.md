# SnapTube parity

What SnapTube 7.70.0 does, next to what this repository does today.

- SnapTube side: the static teardown of `com.snaptube.premium` 7.70.0.77050110
  (`snaptube-teardown-7.70.0-e622d5ea.md`, not checked into this repository). Section numbers
  below refer to it.
- Our side: `main` as of commit `e3a8c56`, read from the source tree, not from the README.
- Status is about behaviour that exists in the code. Where something is written but has never
  run, it says so; that is marked **partial**, not **done**.

Status values: **done** (the behaviour exists and is wired into a screen or a download path),
**partial** (some of it exists, or it exists but nothing calls it, or it is limited to one flavour
or one site), **missing** (no code), **absent on purpose** (a SnapTube feature we decided not to
build).

## 1. Getting a link in

| # | SnapTube (evidence) | Ours | Status | Proof |
| --- | --- | --- | --- | --- |
| 1.1 | Paste a link and download it (§6 step 0, `CopyLinkDownloadUtils`) | Paste field on Home and the Link tab; the URL goes to the native extractor | done | `lib/screens/link_screen.dart:33-66`, `lib/screens/home_screen.dart:84-123` |
| 1.2 | Share-target intake, `ACTION_SEND` from other apps (§3 `ActionSendDispatchActivity`) | Share target for `text/plain` and `text/*`; digs a URL out of text, subject, data URI, clip items or any extra | done | `android/app/src/main/AndroidManifest.xml:39-51`, `ShareReceiverActivity.java:106-157` |
| 1.3 | Deep-link `VIEW` filters for youtube.com, youtu.be, tiktok.com, instagram.com, facebook.com, plus a `snaptube://` scheme (§3) | No `VIEW` filter and no custom scheme; only `SEND` | missing | `AndroidManifest.xml:34-51` |
| 1.4 | Clipboard watcher offering "download the link you copied?" (§3 `ClipMonitorService`) | None | missing | no service in `AndroidManifest.xml` |
| 1.5 | In-app browser that detects media on the page (§8) | WebView plus a JS scan for `video`/`audio`/`source` and media links | done | `lib/screens/browser_screen.dart:86-119` |

## 2. Extraction

| # | SnapTube (evidence) | Ours | Status | Proof |
| --- | --- | --- | --- | --- |
| 2.1 | 36 per-site extractor implementations (§7) | 4: YouTube, TikTok, X, Facebook | partial | `extractor/ExtractorRegistry.java:11-16` |
| 2.2 | Plugin dex, hot-swappable extractors, `PluginId` versions (§7) | Extractors are compiled into the APK; adding a site means a new class and a new build | missing | `ExtractorRegistry.java` static block |
| 2.3 | YouTube through InnerTube `/player`, `/browse`, `/next`, reel endpoints (§7) | `/player` only, one call per client in a ladder | partial | `extractor/YouTubeExtractor.java:34,114-124,190-248` |
| 2.4 | InnerTube responses parsed as protobuf (705 generated classes, §7) | Parsed as JSON with `org.json`; no protobuf anywhere | partial | `YouTubeExtractor.java:190-248` |
| 2.5 | Signature and `n` decipher in bundled Rhino (§7) | Rhino 1.7.15 runs the player script on device; the helper is found by regex and the result is cached per call | done | `extractor/YouTubeJs.java:24-120`, `android/app/build.gradle.kts:83` |
| 2.6 | Proof-of-origin token, BotGuard, per-user (§7) | `PoTokenWebView` + `YouTubePoTokens` + `PoTokenStore`: hidden WebView, Create/GenerateIT, 6-hour TTL, 5-minute failure cooldown. Never executed anywhere | partial | `extractor/youtube/PoTokenWebView.java:42-463`, `YouTubePoTokens.java`, `PoTokenStore.java` |
| 2.7 | SABR handling for YouTube's adaptive streaming (`SabrFormatChangedException`, §6 step 5) | None; a mid-stream format change is not handled | missing | no equivalent class under `android/` |
| 2.8 | Refusal types `forbidden_region` and `forbidden_pirate_apk` (§6 step 1) | Four generic error strings; no region or policy refusal model | missing | `android/app/src/main/res/values/strings_extractor.xml:14-17` |
| 2.9 | `Format` carries `expireTime`, `timeToLive`, `playable`, `originTag`, `codec` (§6 step 1) | URL, container, MIME, width, height, size, bitrate, quality, headers. No expiry, no codec, no playable flag | partial | `extractor/SiteFormat.java:13-22` |
| 2.10 | TikTok page JSON with bitrate ladder and real sizes (§7) | Same, plus the `/aweme/v1/play/` redirector, photo-post images, and the music track as MP3 with a HEAD-probed size | done | `extractor/TikTokExtractor.java:149-275` |
| 2.11 | X/Twitter extraction (§7) | Syndication endpoint with the computed embed token, then guest-token GraphQL; sizes from HEAD | done | `extractor/TwitterExtractor.java:115-247` |
| 2.12 | Facebook extraction (§7) | Page scrape plus embed-player fallback; HEAD then ranged GET for sizes | done | `extractor/FacebookExtractor.java:74-140,224-280` |
| 2.13 | 48 built-in sites in `full_sites.json` (§5.2, §8) | 6 built-in site shortcuts and the 4 extractor sites | partial | `lib/services/curated_catalog.dart:15-57` |
| 2.14 | Instagram, Dailymotion, Vimeo and the rest of the long tail (§5.2) | No extractor; they fall to the direct-media and page-HTML scan | missing | `ExtractorRegistry.java` |

## 3. Choosing a format

| # | SnapTube (evidence) | Ours | Status | Proof |
| --- | --- | --- | --- | --- |
| 3.1 | Format cards with resolution, size and a checkbox (§5.3 `FormatSelectableView`) | Cards with a quality badge, label, size and a selected state, in a draggable sheet | done | `lib/widgets/format_picker_sheet.dart:254-342` |
| 3.2 | Separate audio and video tabs (§5.3 `MediaTypeFormatFragment`) | Two labelled sections in one sheet, "Music & Audio" and "Video Resolution" | partial | `format_picker_sheet.dart:76-79,172-193` |
| 3.3 | "More formats" behind the common ones (§5.3) | Every format the site reports is in the one list; no grouping or paging | partial | `format_picker_sheet.dart:168-195` |
| 3.4 | MP3 160K and M4A 128K audio options with copy about car stereos and watches (§6 step 2) | Whatever the site offers: MP3 from TikTok music and Internet Archive, M4A copied out of an MP4. No transcoding to MP3 | partial | `TikTokExtractor.java:237-247`, `open_media_api_service.dart:222-250`, `MainActivity.kt:53-147` |
| 3.5 | "Convert to audio" (§5.3) | "Extract Audio (M4A)", which works only when the source audio is AAC or AMR | partial | `lib/services/audio_extractor_service.dart`, `MainActivity.kt:53-147` |
| 3.6 | "Play as audio" preview (§5.3) | The player shows an audio visualiser for audio items; there is no per-format preview action | partial | `lib/screens/full_player_screen.dart:154-166,308-367` |
| 3.7 | Audio-track picker (§5.3 `AudioTrackChoiceActivity`) | None | missing | none |
| 3.8 | Subtitle and CC picker (§5.3 `SubtitleChoiceActivity`) | None | missing | none |
| 3.9 | Language picker (§5.3 `LanguageChoiceActivity`) | None | missing | none |
| 3.10 | Edit file name before download, 100-character limit (§5.3 `EditFileNameDialog`) | Name is the title plus a timestamp suffix; no edit step | missing | `lib/services/download_manager_service.dart:144-148` |
| 3.11 | Multi-select batch download (§5.3 `FABBatchDownload`, `BatchVideoSelectManager`) | None | missing | none |
| 3.12 | Playlist and channel "download all" (§13) | None | missing | none |

## 4. The download engine

| # | SnapTube (evidence) | Ours | Status | Proof |
| --- | --- | --- | --- | --- |
| 4.1 | Foreground service, `FOREGROUND_SERVICE_DATA_SYNC`, progress notification (§6 step 5) | None on the Flutter path: no service, no wake lock, no notification. A yt-dlp `ExtractorService` exists in the `ytdlp` flavour, is not declared in the manifest and is never started | missing | `AndroidManifest.xml:1-70`, `android/app/src/ytdlp/java/com/snapmedia/snapmedia/ExtractorService.java:37-148` |
| 4.2 | Queue persisted across restarts (§6 step 4) | Queue serialised to `SharedPreferences`; anything mid-download comes back paused | done | `download_manager_service.dart:62-102,581-584` |
| 4.3 | Max concurrent tasks (§9 `click_max_download_tasks`) | 1 to 4, settable in Settings | done | `download_manager_service.dart:310-337`, `lib/services/settings_service.dart:84-88` |
| 4.4 | Threads per task (§9 `download_threads_per_task`) | None | missing | none |
| 4.5 | Segmented parallel download with per-block verification and backup mirrors (§6 step 5) | Single stream per file | missing | `download_manager_service.dart:359-564` |
| 4.6 | MD5/CRC verification of the finished file (§6 step 5, step 7) | None | missing | none |
| 4.7 | Resume with `Range`, per-segment resume store (§6 step 5) | `Range` from the `.part` length, a 416 that restarts from zero, `.part` renamed on completion | done | `download_manager_service.dart:376-402,473-485` |
| 4.8 | Speed limit, two seek bars and a reset (§5.7) | Preset cap from 512 KB/s to 5 MB/s, enforced by sleeping between chunks | done | `download_manager_service.dart:440-454`, `settings_screen.dart:40-67` |
| 4.9 | Wi-Fi-only download (§5.7) | Parks tasks as `waitingForWifi` and resumes them when Wi-Fi or ethernet appears | done | `download_manager_service.dart:104-136,320-330` |
| 4.10 | Retry counters per task (§6 step 4) | Manual resume after a failure; no automatic retry or backoff | partial | `download_manager_service.dart:230-247` |
| 4.11 | HLS: master playlist, variants, AES-128 keys, TS and fMP4, segment merge (§6 step 5) | Recognised and refused with a message | missing | `strings_extractor.xml:8`, `MediaDetector.java:128-131` |
| 4.12 | DASH (§6 step 5) | Recognised and refused | missing | same |
| 4.13 | Mux of split video and audio via ffmpeg (§6 step 6) | None in the native flavour. ffmpeg ships in the `ytdlp` flavour and nothing initialises it | missing | `FormatResolver.java:61-74`, `android/app/src/native/java/com/snapmedia/snapmedia/YtDlpEngine.java:14-16` |
| 4.14 | Custom download path, SD card, uninstall warning (§5.4 `ChooseDownloadPathActivity`) | One fixed folder in app documents storage | missing | `download_manager_service.dart:339-347` |
| 4.15 | Existing-file conflict dialog (§5.3 `FileExistDialogFragment`) | A timestamp suffix avoids collisions; no dialog, no dedupe | partial | `download_manager_service.dart:145-148` |
| 4.16 | Not-enough-space dialog (§5.3 `NoEnoughSpaceDialog`) | No pre-check; a failure surfaces as the raw transport error on the task | partial | `download_manager_service.dart:542-551` |
| 4.17 | Media scanner notified so the file shows in galleries (§6 step 7) | In-app downloads stay in private storage and are never scanned; only the share-sheet path writes to public `Download/SnapMedia` | partial | `download_manager_service.dart:339-347`, `Downloader.java:50` |
| 4.18 | "Download complete, click to play" and "converting" notifications (§6 step 8) | None on the Flutter path | missing | none |

## 5. Files and library

| # | SnapTube (evidence) | Ours | Status | Proof |
| --- | --- | --- | --- | --- |
| 5.1 | Files view with All / Video / Music filters (§5.4) | Downloaded tab with All / Video / Music chips | done | `lib/screens/downloads_screen.dart:144-171` |
| 5.2 | Sort options (§5.4) | None; newest first by insertion | missing | none |
| 5.3 | Multi-select in the file list (§5.4) | None | missing | none |
| 5.4 | Storage meter (§5.4) | File count and total bytes in Settings | done | `lib/screens/settings_screen.dart:95-152`, `download_manager_service.dart:586-603` |
| 5.5 | Active tasks with progress, speed and ETA (§5.4) | Progress bar, bytes, speed; no ETA | partial | `downloads_screen.dart:232-369` |
| 5.6 | Pause all and continue all (§5.4) | Both | done | `downloads_screen.dart:111-121`, `download_manager_service.dart:249-282` |
| 5.7 | Task actions: open, share, retry, delete, lock to vault, detail (§5.4 `DownloadItemActionDialog`) | Play and delete on a finished file; pause/resume and cancel on an active one. No share, no detail, no explicit retry | partial | `downloads_screen.dart:207-222,341-363` |
| 5.8 | Recycle bin with 30-day recovery (§5.4) | None; delete is immediate and also deletes the file | missing | `download_manager_service.dart:284-308` |
| 5.9 | Local search over downloaded files (§5.4) | None | missing | none |
| 5.10 | Vault: PIN, security email, private folder, vault search (§5.6) | Removed on purpose in `8601769`, with its tests, strings and README claims | absent on purpose | `git show 8601769 --stat` |
| 5.11 | WhatsApp status and media saver (§5.1) | None | missing | none |

## 6. Player

| # | SnapTube (evidence) | Ours | Status | Proof |
| --- | --- | --- | --- | --- |
| 6.1 | Full-screen player with metadata (§5.5) | Full player with title, subtitle, seek bar, timestamps | done | `full_player_screen.dart:57-306` |
| 6.2 | Mini player (§5.5 `premium/minibar`) | Mini bar above the navigation bar, with play/pause, next and close | done | `lib/widgets/mini_player_bar.dart` |
| 6.3 | Floating window / picture-in-picture (§5.5, `WindowPlaybackService`) | None | missing | no PiP or overlay permission in `AndroidManifest.xml` |
| 6.4 | Background audio with notification controls (§13) | None; the player lives in the Flutter isolate | missing | `lib/services/player_controller_service.dart` |
| 6.5 | Speed control (§5.5) | 0.75x, 1x, 1.25x, 1.5x, 2x | done | `full_player_screen.dart:27,281-294` |
| 6.6 | Subtitles and CC on/off (§5.5) | None | missing | none |
| 6.7 | Audio-track switch (§5.5) | None | missing | none |
| 6.8 | Loop and repeat (§5.5) | Loop toggle | done | `player_controller_service.dart:232-239` |
| 6.9 | Shuffle (§5.5) | None | missing | none |
| 6.10 | Queue with next and previous (§5.5) | The list you started from becomes the queue; next and previous walk it | done | `player_controller_service.dart:88-147,241-261` |
| 6.11 | Gestures for seek, brightness and volume, with the fast-seek animation (§5.5) | None | missing | none |
| 6.12 | Lyrics (§5.5 `premium/lyric`) | None | missing | none |
| 6.13 | Local file preview and "play with SnapTube" handoff (§5.4, §13) | Downloaded files play offline through `video_player` | partial | `player_controller_service.dart:123-147` |
| 6.14 | Landscape and full-screen toggle (§5.5) | Orientation toggle between portrait and landscape | done | `full_player_screen.dart:30-50,127-135` |

## 7. Browser

| # | SnapTube (evidence) | Ours | Status | Proof |
| --- | --- | --- | --- | --- |
| 7.1 | Tabbed WebView host (§8 `WebTabsActivity`) | One WebView, no tabs | partial | `lib/screens/browser_screen.dart:65-157` |
| 7.2 | Incognito tabs (§5.2) | None | missing | none |
| 7.3 | Speed dial of 48 sites, drag-sort (§5.2, §8) | 6 built-in shortcuts plus your own, in a wrap grid, long-press to remove a custom one | partial | `curated_catalog.dart:15-57`, `home_screen.dart:378-401` |
| 7.4 | Bookmarks stored in `sites.db` (§9) | Star toggle per URL, stored as JSON in `SharedPreferences` | partial | `lib/services/settings_service.dart:96-169` |
| 7.5 | Web history and history search (§5.2) | None. Only the Home search box keeps a history, and that is search terms | partial | `settings_service.dart:171-193` |
| 7.6 | Per-site search URL templates (§8) | None; the URL bar searches Internet Archive | missing | `browser_screen.dart:455-473` |
| 7.7 | Injected JS that reports media URLs (§8) | JS scan of `video`/`audio`/`source` plus media-extension links, 12 entries | done | `browser_screen.dart:86-119,377-453` |
| 7.8 | Extract sites handed to an extractor instead of the page scan (§8) | Host match on the four extractor sites; the scan is skipped and the extractor result opens the same format sheet | done | `browser_screen.dart:176-278`, `lib/services/extractor_service.dart:160-188` |

## 8. Content and search

| # | SnapTube (evidence) | Ours | Status | Proof |
| --- | --- | --- | --- | --- |
| 8.1 | Home discovery feed (§5.1) | A fixed catalog of 12 Creative Commons items across 7 category chips | partial | `curated_catalog.dart:5-13,59-360` |
| 8.2 | Hot queries (§5.1) | None | missing | none |
| 8.3 | Mixed search across sites with per-site result tabs (§5.1) | Internet Archive and Wikimedia Commons only, merged and deduped | partial | `lib/services/open_media_api_service.dart:22-104` |
| 8.4 | YouTube search, feeds, shorts, subscriptions inside the app (§5.1) | None; a YouTube link is a single-video download, not a browse surface | missing | none |
| 8.5 | YouTube sign-in and library actions: history, Watch Later, likes, subscriptions (§5.7, §7 `/like`, `/comment`) | None. The app never authenticates as anyone | missing | none |
| 8.6 | Restricted mode (§13) | None | missing | none |

## 9. Settings and operations

| # | SnapTube (evidence) | Ours | Status | Proof |
| --- | --- | --- | --- | --- |
| 9.1 | Dark, light and automatic theme (§5.7 `ThemeDayNightSettingFragment`) | Dark and light only; `ThemeMode.system` is never set | partial | `lib/services/settings_service.dart:64-77` |
| 9.2 | Language switch, ~100 languages, restart to apply (§5.7, §9) | English only; no localisation delegates, no `values-*` folders | missing | `lib/` has no l10n, `pubspec.yaml:30-43` |
| 9.3 | Download settings: path, concurrent tasks, threads, speed, autoplay (§5.7) | Concurrent tasks and speed only | partial | `settings_screen.dart:184-223` |
| 9.4 | Notification settings, including the notification toolbar (§5.7) | None; there are no notifications | missing | none |
| 9.5 | Self-update: APK download, install, force-update screen (§5.8) | None; updates come from the CI release page | missing | `.github/workflows/build.yml:48-59` |
| 9.6 | Feedback via Zendesk and Intercom, log reporting (§5.8) | None | missing | none |

## 10. Growth and monetization

SnapTube ships a lot of this. None of it is here, and the two marked as decisions should stay
that way.

| # | SnapTube (evidence) | Ours | Status |
| --- | --- | --- | --- |
| 10.1 | Junk, photo and WhatsApp cleaner, app manager, phone boost, battery screens (§5.8) | None | absent on purpose |
| 10.2 | Notification toolbar drawn over other apps (§5.8) | None | absent on purpose |
| 10.3 | 26 ad positions, 5 mediation networks (§11) | None | absent on purpose |
| 10.4 | Download-time ad gate, delay tuned per user by an "anomaly score" (§6 step 3) | None | absent on purpose, and it should not be added |
| 10.5 | Cross-promo units that download and auto-launch another APK (§11) | None | absent on purpose, and it should not be added |
| 10.6 | Analytics, A/B exposure tracking, remote config (§11) | None | absent on purpose |

## 11. Where the teardown's own gap list has gone stale

The dossier's section 14 compares against a baseline that no longer exists. Its rows 1, 2, 5, 13
and the intro paragraph need reading with these corrections:

- It says SnapMedia blocks YouTube, TikTok, Instagram and Facebook by policy. That blocklist is
  gone; the four sites now have extractors and the browser hands their pages to them
  (`browser_screen.dart:176-183`).
- It says the format picker is a coarse 240-1080 list. It now shows every format the site reports,
  with real sizes, split into audio and video (`format_picker_sheet.dart`).
- It lists a Vault as present. It was removed deliberately, with its tests and strings
  (`git show 8601769`).
- It lists "ClipVault" as the source of the yt-dlp path and a foreground download service. Both
  files exist in the `ytdlp` flavour but nothing calls them, so they are not a capability yet
  (see 4.1 and 4.13).

## 12. Build order

Ordered by what a person notices first, and by whether the fix makes an existing claim true
rather than adding surface. Each line is one item from the tables above.

1. **Make the `ytdlp` flavour real or delete it** (4.1, 4.13). Nothing calls
   `YtDlpEngine.initAsync()`, and `ExtractorService` is not in the manifest, so the flavour ships
   libraries it never uses. Wiring it up buys the long tail of sites and ffmpeg muxing in one go.
2. **A foreground download service with a progress notification** (4.1, 4.18). Without it, a
   download can be killed when the app leaves the foreground, which is the first thing anyone
   notices on a large file.
3. **HLS and DASH** (4.11, 4.12). A large share of the sites worth downloading from serve a
   playlist, and today they are refused outright.
4. **Subtitle, audio-track and language pickers** (3.7, 3.8, 3.9). Three small pickers on data the
   extractor layer already receives and throws away.
5. **Batch and playlist download** (3.11, 3.12). The queue already supports N at a time; what is
   missing is choosing more than one item.
6. **Browser depth: tabs, web history, more sites** (7.1, 7.3, 7.5). This is how the app is used
   between links.
7. **My Files depth: sort, multi-select, share, recycle bin, local search** (5.2, 5.3, 5.7, 5.8,
   5.9). Cheapest wins in the whole list.
8. **Player depth: floating window, background audio, gestures, shuffle** (6.3, 6.4, 6.9, 6.11).
9. **Storage: a chosen folder, SD card, media scan, conflict and space dialogs** (4.14, 4.15,
   4.16, 4.17).
10. **Intake: deep-link `VIEW` filters and a clipboard offer** (1.3, 1.4).
11. **Settings and reach: localisation, auto theme, download threads** (9.1, 9.2, 4.4).
12. **Prove the token path** (2.6, 2.7). It is written and has never run. Until it runs on a
    device, the YouTube row in the README stays a claim about code, not about behaviour.
