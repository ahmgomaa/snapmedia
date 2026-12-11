# SnapMedia

An Android downloader and offline player for video links, built with Flutter. Paste a link or
share one from another app, pick a real format the site reports, and the file lands on the
device with a player and a downloads list built in.

Android only. There is no web target. Links come in three ways: the share sheet, the paste
field on **Home** or the **Link** tab, and a **Browser** tab that opens a page in a WebView and
lists the HTML5 video and audio it finds there.

On the four sites the extractors handle (YouTube, TikTok, X, Facebook) the Browser tab does not
scan the page at all: those pages play through MSE and never expose an HTML5 source, so the tab
matches the host and hands the URL to the same extractor the Link tab uses.

## Where files land

- Downloads started in the app are written to the app's own private storage, not to the public
  `Download` folder, and they are removed with the app.
- Downloads started from the share sheet go through Android's `DownloadManager` and land in
  `Download/SnapMedia`, where other apps can see them.
- Every download goes to the same folder, with no lock and no hidden area. The file list in
  **My Files** is the only index of what has been downloaded.

## What works today

Read this as what has actually been run and seen, not as what the code intends.

| Site | Status |
| --- | --- |
| TikTok | Resolves through the public page JSON (`__UNIVERSAL_DATA_FOR_REHYDRATION__`): the bitrate ladder with real byte sizes. The page format and the field names were verified live from a Linux machine with a plain HTTP request; the extractor itself has not been run on a device. |
| X (Twitter) | Two paths: the public syndication endpoint first (no token), then the guest-token GraphQL call. The guest-token endpoint was verified live. The GraphQL path depends on a query id that is a constant in the code and that X rotates, so expect it to need updating; it has not been run on a device. |
| Facebook | Page HTML scrape for `hd_src` / `sd_src` / `playable_url`, with the video embed player as the fallback when the page comes back behind a login wall. Verified on one public video, and only through the embed branch. Not run on a device. |
| YouTube | InnerTube client ladder, response parsing and the signature / `n` decipher in Rhino are written. It does **not** resolve yet: YouTube wants a PoToken and the hidden-WebView token minter is not built. |

Nothing here has been exercised end to end on an Android device: there is no phone or emulator in
the environment the code was written in. The HTTP shapes above were checked with direct requests;
the Java and the app flow are compile-verified only.

Anything else falls back to the direct-media and page-HTML detection that ships with the app.

## How the extraction is built

One class per site behind a single interface, on the Android side:

```
android/app/src/main/java/com/snapmedia/snapmedia/extractor/
├── SiteExtractor.java     # name(), matches(url), extract(url) -> VideoResult
├── SiteFormat.java        # one choice: url, container, mime, size, bitrate, headers
├── VideoResult.java       # title, author, thumbnail, duration, formats, log line
├── ExtractorRegistry.java # picks the extractor for a link
├── TwitterExtractor.java
├── TikTokExtractor.java
├── FacebookExtractor.java
├── YouTubeExtractor.java  # InnerTube client ladder
├── YouTubeJs.java         # runs the player JS in Rhino for sig / n
├── PoTokenStore.java      # holds the token the hidden WebView mints
└── Http.java              # small gzip-aware HTTP helper
```

Adding or repairing a site means adding or editing one class. The picker, the share target and
the download service do not change.

Every resolution writes a per-site log line (`tiktok: 5 formats from page JSON`,
`youtube: ... via client ANDROID [...]`), which is what the Link screen shows under the title.

Flutter talks to this layer over the method channel `com.snapmedia.app/extractor`:

- `resolve` - link in, formats out. This is the only method the Flutter side calls.

The same channel also answers `status`, `recentDownloads` and `openPicker`, which the native
share picker (`ShareReceiverActivity`) uses; it drives the extractors without going through
Flutter. The `com.snapmedia.app/extractor_progress` event channel next to it is wired up on
both sides, but nothing sends progress events and nothing listens for them yet.

Extracting an audio track is a second channel, `com.snapmedia.app/audio_extractor`, handled in
`MainActivity.kt`. It copies the audio track of a downloaded video into an M4A file with
`MediaExtractor` and `MediaMuxer`. The muxer writes MPEG-4, so it only works when the source
audio is AAC or AMR; the Opus audio inside WebM files makes it fail.

## About the InnerTube keys

`extractor/YouTubeClientKeys.java` holds the two API keys the public YouTube web and Android
clients send with every InnerTube request. They are not our credentials and not the user's:
they ship inside YouTube's own clients and every third-party client sends the same public
values. They live in that one labelled file so the extractor logic stays readable and a secret
scanner has a single documented place to look. If YouTube rotates them, that file is the only
one to change.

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
flutter build apk --release --target-platform android-arm64
```

The APK lands in `build/app/outputs/flutter-apk/`. Release builds are signed with the debug
keystore so a personal build installs over the previous one; swap in a real keystore before
publishing anywhere.

`.github/workflows/build.yml` builds the APK on every push to `main` and attaches it to a
GitHub release.

## What is not done yet

- YouTube PoToken: needs a hidden WebView that runs BotGuard and mints the token on device.
- Facebook verification, and TikTok / X repair as their pages change.
- Separate audio-track, subtitle and language pickers.
- HLS and DASH assembly; a plain `.m3u8` is detected but not merged into one file.
- Instagram and the rest of the long tail.

## Not part of this app

No ad gate before a download, no cross-promo that installs or launches another app, and no
default site list of adult or pirate-streaming sources.
