# Get comments of videos from the hidden API

![\[Works on: Unofficial API\]](figures/api-unofficial.svg)

Get comments (and replies to them) of videos from the endpoints the
TikTok website uses.

## Usage

``` r
tt_comments_hidden(
  video_urls,
  max_pages = 1L,
  replies = TRUE,
  sleep_pool = 1:5,
  max_tries = 5L,
  cookiefile = NULL,
  verbose = interactive()
)
```

## Arguments

- video_urls:

  vector of URLs or IDs to TikTok videos (or slideshows).

- max_pages:

  maximum number of pages to get per video (and per comment when
  `replies = TRUE`). A page holds up to 20 comments, often fewer because
  TikTok filters some out. Use `Inf` to get everything.

- replies:

  logical. Should replies to comments be collected as well? This needs
  at least one extra request for every comment that has replies.

- sleep_pool:

  a vector of numbers from which a waiting period is randomly drawn.

- max_tries:

  how often to retry if a request fails or TikTok refuses it (it then
  answers with an empty response).

- cookiefile:

  path to your cookiefile. Usually not needed after running
  [auth_hidden](https://jbgruber.github.io/traktok/reference/auth_hidden.md)
  once. See
  [`vignette("unofficial-api", package = "traktok")`](https://jbgruber.github.io/traktok/articles/unofficial-api.md)
  for more information on authentication.

- verbose:

  should the function print status updates to the screen?

## Value

a data.frame of comments.

## Details

TikTok does not send all comments it counts: the total shown on a video
is usually considerably higher than what can be collected, even with
`max_pages = Inf` and `replies = TRUE`. Without cookies (see
[auth_hidden](https://jbgruber.github.io/traktok/reference/auth_hidden.md)),
TikTok stops sending comments even earlier.

The columns `id`, `video_id`, `text`, `like_count`, `reply_count`,
`parent_comment_id` and `create_time` follow
[tt_comments_api](https://jbgruber.github.io/traktok/reference/tt_comments_api.md):
`parent_comment_id` is the video ID for comments and the ID of the
comment replied to for replies. IDs are returned as character, though,
as they are too long to be stored as numbers without losing precision.

If the function fails after already getting some comments, you can get
the unparsed comments collected so far with
[last_comments](https://jbgruber.github.io/traktok/reference/last_query.md).

## Examples

``` r
if (FALSE) { # \dontrun{
tt_comments_hidden(
  "https://www.tiktok.com/@tiktok/video/7106594312292453675"
)
# all comments, without replies
tt_comments_hidden("7106594312292453675", max_pages = Inf, replies = FALSE)
} # }
```
