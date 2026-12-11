# YouTube fixtures

Saved answers from YouTube, so a change on the site shows up as a failing check instead of as a bug
on a phone. Nothing here is fetched at test time.

| File | What it is |
| --- | --- |
| `player-visionos.json` | The InnerTube player answer for `dQw4w9WgXcQ` to the VISIONOS client, captured 2026-12-11. Holds `playabilityStatus`, the video details and `hlsManifestUrl`. The per-request `visitorData` session blob is blanked; nothing else is changed. |
| `master.m3u8` | The master playlist that answer points at, fetched the same day: eight `EXT-X-STREAM-INF` entries, 2160p down to 144p. |
| `variant-1080p.m3u8` | One variant playlist from that ladder (itag 137, 1080p H.264), same day. The test uses it as the answer for every variant, which is enough to check the size estimate: each rung is its own bitrate times this playlist's durations. |
| `player-android.json` | The player answer for the same video to the ANDROID client, captured 2026-12-11: 29 adaptive formats with file urls and no `hlsManifestUrl`. This is the path that has to pair video-only rungs with an AAC track, and it is also why the test can drive it: the HLS clients refuse an answer with no manifest and the site falls through to this one. `visitorData` blanked. |
| `player-bot-check.json` | A real refusal, captured 2026-12-11 for `jNQXAC9IVRw` with the IOS client: `playabilityStatus.status` is not OK and the reason is "Sign in to confirm you're not a bot". Kept as it came, `visitorData` blanked. |

The manifest addresses carry an expiry and a signature that change on every request, so the test
routes them by prefix rather than by exact url. Everything else is routed by exact url.

`player-audio-only.json` is `player-android.json` with the address taken off every video rung and
replaced by a `signatureCipher`, which is the shape a client returns when its video streams are
ciphered and only the audio rungs are playable. It is derived, not captured, and it is what the
"a video link never comes back with audio rows only" check is built on.
