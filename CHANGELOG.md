# Changelog

One section per release, newest first. The release notes on GitHub are this
section, word for word, and the app can bundle the same file.

## v0.1.0

First build to install on a phone.

- A new shell: home is where you paste a link and watch it download, with five tabs underneath.
- Home shows the live queue, with speed and time left for each download.
- Downloads run in a background service: they keep going with the app closed, resume from where they stopped, obey Wi-Fi only and the speed limit, and land in the phone's gallery.
- One row per resolution in the format picker, with a single download button.
- Silent video streams are labelled as silent, and the video stream can be muxed with its own audio track so 1080p has sound.
- HLS and DASH streams are handled, byte ranges respected, and a failed download says what actually went wrong.
- YouTube, TikTok, X and Facebook: the app asks the site for its real formats.
- TikTok photo posts are saved as photos and open in a preview instead of the video player.
- My Files filters by video, music and photos, and opens what you saved.
- Arabic and English, with right-to-left layouts.

Still needs a real device: a high-quality YouTube download with sound, the
streams a site splits into many parts, and background playback.
