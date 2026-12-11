# Instagram fixtures

Saved answers from Instagram, so a change on the site shows up as a failing check instead of as a
bug on a phone. Nothing here is fetched at test time.

| File | What it is |
| --- | --- |
| `oembed-reel.json` | `https://www.instagram.com/api/v1/oembed/?url=https://www.instagram.com/p/DPdpzY6kxxc/`, captured 2026-12-11. Caption, author, thumbnail, media id; no file url. |
| `oembed-photo.json` | The same endpoint for `DdmURC4iIv8`, captured 2026-12-11. |
| `post-shell.html` | `https://www.instagram.com/p/DPdpzY6kxxc/` with a desktop user agent, captured 2026-12-11. The signed-out application shell: no `og:` tags and no media in it. Truncated to 15 KB of 627 KB. A made-up shortcode returns the same document, which is why a shell is never read as "does not exist". |
| `post-with-video.html` | **Synthesized**, not captured. The `og:video` / `og:image` shape a post page carries when it is not a shell. It proves the parser reads that shape; it does not prove Instagram serves it to this app. |

What was measured from a datacenter address on 2026-12-11, and why the tests look the way they do:
the post page, the reel page and `/p/<code>/embed/captioned/` all answer the same shell; the media
info endpoint answers 302 on `i.instagram.com` and 401 on `www`; the web GraphQL query answers 401
`require_login`; `api.instagram.com/oembed` redirects away; the Googlebot and facebookexternalhit
user agents get the same shell. `/api/v1/oembed/` is the one public route that answers.
