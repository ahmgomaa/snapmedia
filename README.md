# SnapMedia

An Android app that saves video and audio from a link to the device and plays it back offline.
Flutter for the interface, Java and Kotlin for the parts that touch the network, the filesystem
and the media frameworks.

There are six ways to get a link in: the Android share sheet, opening a supported link with the
app from a browser or another app, the **Paste link?** offer when the clipboard holds one, the
paste field on **Home**, the **Link** tab, and the built-in **Browser**. There is one pipeline out: resolve the link to the
formats the site itself reports, show those formats with their real sizes, download the one you
pick, then play it without a connection.

Android only, `minSdk` 24. No web target, no iOS target.

## What works today

Read this as what the code does and what has actually been exercised, not as a roadmap. There is
no phone or emulator in the environment this was written in, so nothing here has been run on a
device. Every claim below is either a property of the code or a check made with a plain HTTP
request from a Linux machine.

| Area | What it does |
| --- | --- |
| Home | Search Internet Archive and Wikimedia Commons, browse a built-in catalog of 12 Creative Commons items across 7 category chips, and open any of 6 built-in site shortcuts (plus your own) in the browser. |
| Link tab | Paste a link, the on-device extractor reads it, and every format it reports is listed with its size. |
| Browser | A WebView with back, forward, reload, a bookmark star, and a page scan that lists the `<video>`, `<audio>`, `<source>` and direct media links it finds (12 at most). |
| Downloads | A queue with 1 to 4 downloads at a time, Wi-Fi-only parking, a speed cap, pause and resume that resumes the same file, pause all and resume all, and delete. The queue survives a restart; anything that was mid-download comes back paused. |
| Player | A full player and a mini player. Speed from 0.75x to 2x, loop, seek plus and minus 10 seconds, next and previous through the list you started from, and a landscape toggle. |
| Settings | Night mode, Wi-Fi-only downloads, maximum speed, how many downloads run at once, the size of what you have stored, and clearing the search history. |
| Audio | An "Extract Audio (M4A)" option for MP4 sources, which copies the audio track out with `MediaExtractor` and `MediaMuxer`. It only works when the source audio is AAC or AMR. |

### Per site

The four sites with a dedicated extractor. Everything else falls back to the direct-media and
page-HTML detection described further down.

| Site | Status |
| --- | --- |
| TikTok | Reads the item out of the page's `__UNIVERSAL_DATA_FOR_REHYDRATION__` JSON: the full bitrate ladder with real byte sizes, the duration, the music track, and the images on photo posts. Each rung carries the `/aweme/v1/play/` redirector rather than the CDN URL, because the CDN URL answers 403 outside the request that minted it, and the redirector needs the Referer header that every format keeps. The page shape and field names were checked with plain HTTP requests during development. The extractor has not been run on a device. |
| X | Two paths, cheapest first: the public syndication endpoint, whose `token` parameter is computed the way the site's own embed widget computes it, then the guest-token GraphQL call the logged-out web app makes. Sizes are not in either response, so each variant gets a HEAD request for its `Content-Length`. The syndication and guest-token paths were checked against public tweets in December 2026. The GraphQL path depends on a query id that X rotates; it is a constant in `TwitterExtractor.java` and will need updating when X next ships a client. Not run on a device. |
| Facebook | There is no public API for a video's files, so this scrapes. It tries the link's own page for `hd_src`, `sd_src`, `playable_url` and the `browser_native_*` variants, then the video embed player when the page comes back as a login wall. Sizes come from a HEAD request with a one-byte ranged GET as the fallback. Checked on one public video, through the embed branch only. Not run on a device. |
| YouTube | An InnerTube client ladder. `ANDROID`, `IOS` and `ANDROID_VR` are asked first and answer without a proof-of-origin token, returning media URLs that already carry the signature. If all three refuse, a token is minted by a hidden WebView running BotGuard and the `WEB` and `MWEB` clients are tried with it. The signature and `n` transforms can also be run locally in Rhino (`YouTubeJs.java`), but on the tokenless path there is nothing for them to do. A channel or home page carries no video id, so the extractor does not claim it and the page scan handles it instead. |

The tokenless `ANDROID` client was checked against the live InnerTube endpoint on 11 December
2026: the request came back `OK` with 1 progressive format (itag 18, 360p, no size reported) and
29 adaptive formats carrying real `contentLength` values up to 2160p, all with plain signed URLs
and no `n` parameter. That says the endpoint still answers that client. It does not say the app
works, because the app has not run on a device.

The proof-of-origin path is the least proven thing here. `PoTokenWebView.java` is written and
never executed anywhere: no device, no emulator, no instrumentation. If the tokenless clients
ever stop answering, that path is what has to be made to work, and nobody has seen it run once.

### Everything else

Links with no dedicated extractor go through the direct-media check and the page-HTML scan: the
content type and `Content-Length` from a HEAD request (a one-byte ranged GET when HEAD is
refused), then `og:video`, `<video>`/`<source>` tags, `contentUrl` in JSON, and any quoted URL
ending in a media extension. The share sheet path has no WebView, so it reads the HTML the server
sends and nothing more.

## What is not there

- Playlist streams. `.m3u8` and `.mpd` are recognised and then refused, because segment
  downloading, key handling and merging are not written.
- Subtitles, alternate audio tracks and audio languages. Nothing parses or stores them.
- Batch and playlist downloads. One link, one file.
- A download notification. The Flutter download path has no foreground service and no wake lock,
  so Android is free to stop a download once the app leaves the foreground.
- A custom download folder, an SD card option, or a media scan, so files written by the in-app
  downloads do not appear in other apps' galleries.
- A recycle bin, a local file search, sorting, or multi-select in My Files.
- Floating window or picture-in-picture playback, background audio, gestures, shuffle, lyrics.
- Multiple browser tabs, incognito, a web history, or per-site search.
- Localisation. The interface is English only, and the theme switch is dark or light with no
  follow-the-system option.
- Self-update, crash reporting, analytics.

## Where files land

- Downloads started in the app are written to the app's own documents directory under
  `downloads/`, not to the public `Download` folder, and they are removed with the app.
- Downloads started from the share sheet go through Android's `DownloadManager` and land in
  `Download/SnapMedia`, where other apps can see them.
- Those are two separate lists. **My Files** shows what the app's own queue wrote. A file that
  came in through the share sheet is recorded by `ExtractorHistory` on the native side and is not
  in that list.

## How it is built

Three layers.

**Flutter (`lib/`).** Screens, state and the download queue. `DownloadManagerService` owns the
queue and does the transfer with `dio`: a streamed response written into a `.part` file, a `Range`
header when a partial file is already there, a 416 that restarts from zero, and a token bucket that
sleeps between chunks to hold the speed cap. `PlayerControllerService` owns one `video_player`
controller and the queue the mini player and the full player share.

**The method channel.** Flutter asks the native side one question, `resolve`, on
`com.snapmedia.app/extractor`. `ExtractorBridge` answers it on its own thread by handing the URL to
`ExtractorRegistry`, which picks the site extractor, and returning a map of the title, the author,
the thumbnail, the duration and the formats. Each format carries its URL, container, MIME type,
width, height, byte size, bitrate, quality label and the request headers it needs. The same channel
also answers `status`, `recentDownloads` and `openPicker` for the native share picker; Flutter only
calls `resolve`.

**The native side (`android/`).** One class per site behind `SiteExtractor`: `name()`,
`matches(url)`, `extract(url) -> VideoResult`. Adding or repairing a site is one file, and the
picker, the share target and the download code do not change. `Http.java` is the small gzip-aware
client they share. `MediaDetector` and `PageMediaFinder` cover everything with no extractor:
extension and MIME sniffing, the media element scan, and the regex pass over a page's HTML.
`MainActivity.kt` answers a second channel, `com.snapmedia.app/audio_extractor`, with the
`MediaExtractor`/`MediaMuxer` audio copy.

### The two flavours

`android/app/build.gradle.kts` defines one flavour dimension with two values, and both are built
and attached to a GitHub release on every push to `main`.

- `native` is the app with the own site extractors only. No Python runtime, no yt-dlp, smaller APK.
- `ytdlp` adds `youtubedl-android` and its ffmpeg module beside the extractors, on the theory that
  yt-dlp covers the sites the extractors do not.

The reason for two: yt-dlp brings a Python runtime and its own native libraries with it, and most
of what this app is for is the four sites the extractors already handle. Keeping it in a second
flavour means the small build stays small and the wide build exists for the long tail.

What is wired today: `ExtractorBridge` calls `YtDlpEngine.initAsync()` at start-up when the
flavour has the engine, `ExtractorService` is declared in `android/app/src/ytdlp/AndroidManifest.xml`
with `foregroundServiceType="dataSync"` (the flavour's own manifest, because the class only exists
there), and `Downloader` sends extractor items to that service instead of handing the page URL to
the system download manager.

What is still unproven: no yt-dlp download has ever run. There is no device or emulator in the
environment this was built in, so the engine starting, the service launching and a file landing in
`Download/SnapMedia` are all compile-verified only. The `native` flavour is the one whose path has
been exercised furthest, and even that only up to the HTTP layer.

### The architecture

```
 Android share sheet            Home / Link paste            Browser tab
 (ACTION_SEND, text/*)          (Flutter text field)         (WebView)
          │                            │                          │
          │                            └──────────┬───────────────┘
          │                                       │
          │                          Flutter UI (lib/)
          │                                       │
          │                  MethodChannel  com.snapmedia.app/extractor
          │                                       │  {resolve: url}
          │                                       ▼
          │                        ExtractorBridge  (its own thread)
          │                                       │
          │                          ExtractorRegistry.find(url)
          │                                       │
          │            ┌──────────────┬───────────┴────────┬──────────────┐
          │         YouTube         TikTok                 X           Facebook
          │            │
          │            ├─ InnerTube /player, client ladder ANDROID → IOS → ANDROID_VR
          │            ├─ YouTubeJs (Rhino) for the sig and n transforms
          │            └─ PoTokenWebView (hidden WebView, BotGuard) → PoTokenStore
          │                                       │
          │                            VideoResult { title, author, thumbnail,
          │                                          duration, formats[] }
          │                                       │
          │                            Flutter format sheet (sizes, audio/video)
          │                                       │
          │                            DownloadManagerService (dio, 1-4 at a time)
          │                                       │
          │                     <app documents>/downloads/<name>_<n>.<ext>
          │                       .part + Range = resume across restarts
          │                                       │
          │                        requiresAudioExtraction? → MainActivity.kt
          │                                       └─ MediaExtractor + MediaMuxer → .m4a
          │
          └─→ ShareReceiverActivity
                    │
              FormatResolver: site extractor → yt-dlp (if it were wired) →
                    │         direct URL → page HTML scrape
                    ▼
              compact picker (MediaAdapter) → Downloader.enqueue
                    │
              Android DownloadManager → public Download/SnapMedia
```

## About the InnerTube keys

`extractor/YouTubeClientKeys.java` holds the two API keys the public YouTube web and Android
clients send with every request, and `extractor/youtube/YouTubeBotGuardKeys.java` holds the two
public constants the BotGuard token endpoints want. They are not our credentials and not the
user's: they ship inside Google's own clients and every third-party client sends the same values.
They live in those two labelled files so the extractor logic stays readable and a secret scanner
has one documented place to look. If they are rotated, those are the only files to change.

## Requirements

- Flutter 3.50.x with Dart 3.14 (the project's `environment` asks for `^3.14.0`).
- **The UI depends on `material_ui`, the split-out Material library, which needs Flutter >= 3.47
  and Dart >= 3.13.** Do not downgrade the SDK without replacing `package:material_ui` imports
  with `package:flutter/material.dart` first, or the build breaks.
- JDK 17 for local builds. CI uses JDK 21 because the release lint task of
  `webview_flutter_android` calls a Java 21 method.
- Android SDK 36, build-tools 36, CMake 3.22.1 and Ninja (a transitive `jni` plugin compiles
  native code), and the NDK the Flutter tool pins.

## Build

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --flavor native --target-platform android-arm64
```

The APK lands in `build/app/outputs/flutter-apk/`. Builds made by the `Build APKs` workflow are
signed with the project's test key, which lives in repository secrets (`SNAPMEDIA_KEYSTORE_BASE64`,
`SNAPMEDIA_KEYSTORE_PASSWORD`, `SNAPMEDIA_KEY_ALIAS`, `SNAPMEDIA_KEY_PASSWORD`), decoded into a temp
file for the build and deleted afterwards. The same key every run means each APK installs over the
one before it. It is a test key for personal builds and must never sign anything published to a
store. A local build with those variables unset falls back to the debug key, and such an APK will
not install over a workflow-signed one.

`.github/workflows/flutter.yml` runs `flutter analyze` and `flutter test` on a pinned Flutter
3.50.3 on every push to `main`. `.github/workflows/build.yml` builds APKs only on a manual
dispatch or a `v*` tag: both flavours as two parallel jobs, and a release is created only for the
tag, with its notes taken from the matching section of `CHANGELOG.md`. `test/snapmedia_test.dart` holds ten tests: the Internet Archive and
Wikimedia parsers, the link-to-extractor routing, the extractor-to-sheet mapping, the queue's
restart behaviour, and one widget test over the shell, the format sheet and the theme switch.

## Not part of this app

No ad gate before a download, no cross-promo that installs or launches another app, no analytics,
and no default site list of adult or pirate-streaming sources. Nothing here logs in as anyone or
touches an account.
