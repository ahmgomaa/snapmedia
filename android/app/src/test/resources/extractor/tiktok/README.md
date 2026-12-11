# TikTok fixtures

| File | What it is |
| --- | --- |
| `post.html` | The public page for `https://www.tiktok.com/@tiktok/video/7106594312292453675`, captured 2026-12-11 with a desktop user agent, kept whole because the post lives in one `__UNIVERSAL_DATA_FOR_REHYDRATION__` script blob. Six video rungs, one music track, no photos. It is a public post by TikTok's own account; no account of anyone using the app appears in it. |
| `private.json` | TikTok's own status message for a post it will not show, cut down to the fields the engine reads: a rehydration blob whose `webapp.video-detail` carries `statusMsg`. The site's wording, not ours. |

`no-video` cases are not stored: a 404 with an empty body is what the fake fetcher answers for any
url it was not given, and that is the shape a missing post takes.
