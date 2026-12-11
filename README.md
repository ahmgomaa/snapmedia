# SnapMedia — Open Media Downloader & Offline Player

**SnapMedia** is a Snaptube-inspired Android media discovery, open-catalog browser, multi-format downloader, and offline media player built with **Flutter** (`com.snapmedia.snapmedia`) and native Android **MediaExtractor / MediaMuxer** audio extraction.

---

## Features

- **Open-Media Discovery (`HomeScreen`)**
  - Curated public-domain and Creative Commons feed (Blender Open Movies, NASA media, Internet Archive, Wikimedia Commons).
  - Live multi-source search across **Internet Archive** (`archive.org/advancedsearch.php` & `/metadata/<id>`) and **Wikimedia Commons** (`commons.wikimedia.org/w/api.php`).
  - Direct non-DRM media URL inspector (`HEAD` / `Range` probe) with instant format selection.
  - Customizable **Open Media Sites** bookmarks grid with built-in portals and user-added websites.
  - Category tabs (`For You`, `Trending`, `Music`, `Short Clips`, `Animation`, `Nature & HD`, `Science & Space`) and search history chips.

- **Built-In Open Media Browser (`BrowserScreen`)**
  - Embedded Android `WebView` with Back/Forward/Reload controls, URL/search bar, loading progress indicator, and one-tap bookmarking.
  - JavaScript HTML5 `<video>`, `<audio>`, `<source>`, and direct media link detector (ignoring EME/DRM-protected `mediaKeys` streams) feeding a floating **Download FAB** with detected stream count.

- **Multi-Format Picker & Native Audio Extraction (`FormatPickerSheet` + `MainActivity.kt`)**
  - Grouped **Music & Audio** (`MP3`, `OGG`, `Extract Audio (M4A)`) and **Video Resolution** (`240p`–`1080p HD` MP4/WebM) cards with file sizes.
  - Native Android `MediaExtractor` + `MediaMuxer` `MethodChannel` (`com.snapmedia.app/audio_extractor`) to demux `.m4a` audio tracks cleanly from permitted `.mp4` downloads off the UI thread.

- **Download Queue & Offline Library (`DownloadsScreen` & `DownloadManagerService`)**
  - Concurrent queue scheduling (`1–4` simultaneous downloads), **Wi-Fi Only** guard via `connectivity_plus`, and configurable speed throttling (`Unlimited`, `512 KB/s`–`5 MB/s`).
  - True HTTP `Range` byte-offset **Pause / Resume** across partial `.part` files and persistent queue restoration across restarts.
  - **Downloaded** library with `All`, `Video`, and `Music` filters.

- **PIN-Locked Private Folder Vault (`PrivateVaultView` & `VaultService`)**
  - 4-digit PIN security backed by salted **SHA-256** hashing (`crypto`) and optional recovery word reset.
  - Stores private files in `<appDocDir>/.private_vault/` with a `.nomedia` file to hide private media from external Android media scanners.
  - Move completed files seamlessly between public downloads and the Private Vault.

- **Full-Screen Player & Floating Mini-Player (`FullPlayerScreen` & `MiniPlayerBar`)**
  - Plays both offline local files and online open-media previews with seek bar, `-10s` / `+10s`, Next/Previous queue controls, Loop toggle, `0.75x–2.0x` playback speed, and landscape rotation toggle.
  - Minimizes into a persistent **Floating Mini-Player** bar docked above the bottom navigation bar across all tabs.

- **Dark / Light Theme & Storage Meter (`SettingsScreen`)**
  - Snaptube-inspired crimson (`#FF3B30`) & gold (`#FFB800`) Material 3 design in **Night Mode** (dark obsidian) and **Standard Light Mode**.

---

## Open-Media Scope & Compliance

SnapMedia enforces [`RestrictedDomainPolicy`](lib/services/restricted_domain_policy.dart) across direct URL inspection and the built-in browser. It intentionally does **not** support DRM circumvention or downloading from download-restricted streaming/social platforms (such as YouTube, Netflix, Spotify, TikTok, Instagram, Facebook, or Twitch), and supports Creative Commons, public-domain archives, and direct non-DRM HTML5 media URLs only.

---

## Project Structure

```text
snapmedia/
├── android/app/src/main/
│   ├── AndroidManifest.xml
│   └── kotlin/com/snapmedia/snapmedia/MainActivity.kt   # MediaExtractor + MediaMuxer MethodChannel
├── lib/
│   ├── main.dart                                        # Provider bootstrap & SnapMediaApp
│   ├── models/                                          # MediaItem, DownloadTask, SiteBookmark
│   ├── screens/                                         # AppShell, Home, Browser, Downloads, FullPlayer, Settings
│   ├── services/                                        # APIs, CuratedCatalog, DownloadManager, Vault, Player, Settings, Policy
│   ├── theme/app_theme.dart                             # Dark & Light Material 3 themes
│   ├── utils/format_utils.dart                          # Size, speed, duration, filename helpers
│   └── widgets/                                         # MediaCard, FormatPickerSheet, MiniPlayerBar, PrivateVaultView
└── test/snapmedia_test.dart                             # Unit & widget test suite
```

---

## Development & Build Commands

```bash
flutter pub get
flutter analyze
flutter test -r expanded
flutter build apk --release
```

The release APK is generated at `build/app/outputs/flutter-apk/app-release.apk`.
