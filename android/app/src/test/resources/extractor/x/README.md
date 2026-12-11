# X fixtures

| File | What it is |
| --- | --- |
| `syndication.json` | The answer from `cdn.syndication.twimg.com/tweet-result` for `https://x.com/NASA/status/2129970197230489816`, captured 2026-12-11: text, author, `mediaDetails` with four mp4 variants and `duration_millis`. A public post by a public account; nothing here belongs to anyone using the app. |
| `no-post.json` | The same shape with no media in it, written for the test: it is what the endpoint sends for a post that exists and holds no video. |

The guest-token path is not stored as a fixture: its query id rotates, its answers are large, and the
checks that need it write their own routes. A post that does not exist answers 404 with an empty
body, which is what the fake fetcher answers for any url it was not given.
