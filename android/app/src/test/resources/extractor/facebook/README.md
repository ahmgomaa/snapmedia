# Facebook fixtures

Saved answers from Facebook, so a change on the site shows up as a failing check instead of as a
bug on a phone. Nothing here is fetched at test time.

| File | What it is |
| --- | --- |
| `video-page.html` | `https://www.facebook.com/facebook/videos/10153231379946729/` with a desktop user agent, captured 2026-12-11. Carries `og:type`, `og:title` and `og:description`; no `og:image` and no file url. Truncated to 20 KB of 487 KB; the `og:` tags are inside the kept part. The site asks `https://www.facebook.com/watch/?v=<id>`, which lands on this same page: `/videos/<id>/` without the page's own name in front of the id answers 404 for the same video. |
| `video-embed.html` | `https://www.facebook.com/video/embed?video_id=10153231379946729` with a desktop user agent, captured 2026-12-11. Carries one `hd_src` and one `sd_src`. Truncated to 65 KB; both urls are inside the kept part. |
| `embed-unavailable.html` | The same embed endpoint with an id that does not exist, captured 2026-12-11. Truncated to 26 KB; it says "Facebook Video Unavailable ... removed ... or is not visible due to privacy settings". |

A mobile user agent gets HTTP 400 and no content from the video page, which is why the metadata
request has to look like a desktop browser. That 400 is not stored as a fixture: a 400 with an
empty body is what the fake fetcher answers for any url it was not given.
