# Changelog

## traktok (development version)

- new
  [`tt_comments_hidden()`](https://jbgruber.github.io/traktok/reference/tt_comments_hidden.md)
  collects comments (and replies) of videos from the endpoints the
  TikTok website uses, so no Research API access is needed.
- [`tt_comments()`](https://jbgruber.github.io/traktok/reference/tt_comments.md)
  now uses
  [`tt_comments_hidden()`](https://jbgruber.github.io/traktok/reference/tt_comments_hidden.md)
  when no Research API token is present, like the other shorthand
  functions (previously it was an alias of
  [`tt_comments_api()`](https://jbgruber.github.io/traktok/reference/tt_comments_api.md)).
- new
  [`tt_slideshow_hidden()`](https://jbgruber.github.io/traktok/reference/tt_slideshow_hidden.md)
  collects metadata, images and music of slideshows (photo posts), for
  which TikTok does not include data in the page source. It opens each
  post in a headless browser (needs the `chromote` package) and captures
  the post data the site requests itself
  ([\#23](https://github.com/JBGruber/traktok/issues/23)). With
  `cache_dir`, it saves that data as `<post ID>.json`, in the same
  format
  [`tt_videos_hidden()`](https://jbgruber.github.io/traktok/reference/tt_videos_hidden.md)
  uses for videos, and reads posts from there instead of opening them
  again.
- [`tt_videos_hidden()`](https://jbgruber.github.io/traktok/reference/tt_videos_hidden.md)
  (and
  [`tt_videos()`](https://jbgruber.github.io/traktok/reference/tt_videos_hidden.md))
  now recognise slideshows among the URLs and gained the argument
  `slideshows`: after all other posts are collected, it asks whether to
  collect the slideshows with
  [`tt_slideshow_hidden()`](https://jbgruber.github.io/traktok/reference/tt_slideshow_hidden.md)
  (`"ask"`, the default in interactive sessions), does so directly
  (`TRUE`) or leaves their rows empty with a warning (`FALSE`).
  Slideshow rows are marked with `is_slides = TRUE` either way.
- [`tt_videos_hidden()`](https://jbgruber.github.io/traktok/reference/tt_videos_hidden.md)
  (and
  [`tt_videos()`](https://jbgruber.github.io/traktok/reference/tt_videos_hidden.md))
  now pass `cache_dir` on to
  [`tt_slideshow_hidden()`](https://jbgruber.github.io/traktok/reference/tt_slideshow_hidden.md),
  so slideshows are cached like videos and read from the cache without a
  browser in later runs (previously only their page was cached, which
  has no data, so they were opened in the browser on every run).
  Slideshows whose data comes from the page or the cache now also have
  their music downloaded, as with
  [`tt_slideshow_hidden()`](https://jbgruber.github.io/traktok/reference/tt_slideshow_hidden.md).
- [`tt_user_videos_hidden()`](https://jbgruber.github.io/traktok/reference/tt_user_videos_hidden.md)
  now reads the number of videos TikTok reports for the account from the
  profile page and shows progress while scrolling as “X/Y videos found”.
  At the end, it warns when fewer videos were found than reported, and
  says whether a captcha, the `scroll` time limit or TikTok itself
  (which often overcounts and hides age-restricted videos from users
  whose age is not verified) is the likely reason. URLs are now
  collected while scrolling rather than only at the end, so videos the
  page drops from view are not lost.
- [`tt_user_videos_hidden()`](https://jbgruber.github.io/traktok/reference/tt_user_videos_hidden.md)
  now opens the profile with the browser’s real user agent (TikTok shows
  no videos to the outdated one `rvest` sets) and, if you are
  authenticated, logged in, which mostly avoids captchas. It still works
  without authentication.
- [`tt_user_videos_hidden()`](https://jbgruber.github.io/traktok/reference/tt_user_videos_hidden.md)
  and
  [`tt_search_hidden()`](https://jbgruber.github.io/traktok/reference/tt_search_hidden.md)
  now wait until TikTok has rendered the posts or a captcha before
  looking for either, and check for captchas after each scroll.
  Previously, short `scroll` times returned no URLs
  ([`tt_search_hidden()`](https://jbgruber.github.io/traktok/reference/tt_search_hidden.md)
  started its timer before the results were shown), and captchas that
  appeared a moment after the page loaded went unnoticed, so the
  functions returned empty results without a warning.
- [`tt_user_videos_hidden()`](https://jbgruber.github.io/traktok/reference/tt_user_videos_hidden.md)
  and
  [`tt_search_hidden()`](https://jbgruber.github.io/traktok/reference/tt_search_hidden.md)
  no longer stop scrolling after the first scroll when TikTok undoes it
  (which happens while the page is still settling), and
  [`tt_user_videos_hidden()`](https://jbgruber.github.io/traktok/reference/tt_user_videos_hidden.md)
  stops as soon as all videos TikTok reports for the account are found.
- text columns of
  [`tt_videos_hidden()`](https://jbgruber.github.io/traktok/reference/tt_videos_hidden.md)
  results (`video_locationcreated`, `author_id`, `author_bio` etc.) are
  now always character, also when TikTok leaves the field out.
  Previously, they could be logical, which made combining results with
  [`dplyr::bind_rows()`](https://dplyr.tidyverse.org/reference/bind_rows.html)
  fail in some cases.
- [`tt_videos_hidden()`](https://jbgruber.github.io/traktok/reference/tt_videos_hidden.md)
  (and
  [`tt_videos()`](https://jbgruber.github.io/traktok/reference/tt_videos_hidden.md))
  now also return the `video_is_ad` column, which
  [`tt_search_hidden()`](https://jbgruber.github.io/traktok/reference/tt_search_hidden.md)
  already had.
- [`auth_check()`](https://jbgruber.github.io/traktok/reference/auth_check.md)
  (and all functions that use it internally) now warns when the
  authentication cookies (`tt_chain_token`, `sessionid`, `sid_guard`)
  have expired. Browser-based functions like
  [`tt_search_hidden()`](https://jbgruber.github.io/traktok/reference/tt_search_hidden.md)
  silently discard expired cookies and ran logged out, even though
  [`auth_check()`](https://jbgruber.github.io/traktok/reference/auth_check.md)
  reported success.
- fixed
  [`tt_search_hidden()`](https://jbgruber.github.io/traktok/reference/tt_search_hidden.md)
  failing to set cookies in the browser session with recent versions of
  `cookiemonster`.
- after a captcha is solved manually, the updated cookies are now
  stored, so that later requests are less likely to hit another captcha.
- [`tt_search_api()`](https://jbgruber.github.io/traktok/reference/tt_search_api.md)
  no longer limits searches to 30 days: longer time spans are
  automatically split into consecutive 30 day windows (the maximum the
  API allows per request) and the results are combined. `max_pages`
  applies per window. The returned object (and
  [`last_query()`](https://jbgruber.github.io/traktok/reference/last_query.md))
  now also carries `start_date` and `end_date` attributes of the last
  queried window, so that interrupted searches can be picked back up.
  [`tt_user_videos_api()`](https://jbgruber.github.io/traktok/reference/tt_user_videos_api.md)
  uses this internally now.
- [`last_query()`](https://jbgruber.github.io/traktok/reference/last_query.md)
  now always attaches the `search_id` and `cursor` attributes
  (previously they were dropped when the cached videos could be parsed).
- the `cursor` attribute of
  [`tt_search_api()`](https://jbgruber.github.io/traktok/reference/tt_search_api.md)
  results now reflects the last page received (it was one page behind
  when `max_pages > 1`).
- [`tt_search_api()`](https://jbgruber.github.io/traktok/reference/tt_search_api.md)
  (and
  [`tt_user_videos_api()`](https://jbgruber.github.io/traktok/reference/tt_user_videos_api.md))
  now request and parse all fields of the video object listed in the API
  documentation. New columns are `favorites_count`, `video_duration`,
  `playlist_id`, `is_stem_verified`, `video_mention_list`, and the list
  columns `hashtag_info_list`, `sticker_info_list`, `effect_info_list`,
  `video_label` and `video_tag` (the latter with a `label` column
  explaining AI-generated and branded content tags). Fields the parser
  does not know are kept instead of dropped.
- fixed
  [`tt_search_api()`](https://jbgruber.github.io/traktok/reference/tt_search_api.md)
  failing to parse results that contain a video without music.
  `music_id` (and `playlist_id`) are now `NA` instead of `"0"` when a
  video has no music (or playlist), and ids that do not fit into an
  integer are no longer converted to scientific notation.
- count columns of
  [`tt_search_api()`](https://jbgruber.github.io/traktok/reference/tt_search_api.md)
  results (`view_count`, `like_count` etc.) are now doubles instead of
  integers, as counts above ~2.1 billion previously failed to parse.

## traktok 0.1.0

CRAN release: 2025-11-24

- first CRAN release

## traktok 0.0.8.9000

- revive tt_search_hidden
  ([\#14](https://github.com/JBGruber/traktok/issues/14); thanks for th
  hint [@michaelgoodier](https://github.com/michaelgoodier)!)

## traktok 0.0.7.9000

- overhauls tt_user_info_hidden (some breaking changes as names in the
  output have changed)

## traktok 0.0.6.9000

- adds access to additional Research API endpoints
  (tt_user_liked_videos_api, tt_user_pinned_videos_api,
  tt_user_follower_api, tt_user_following_api, tt_user_reposted_api, and
  tt_playlist_info_api)
- tt_videos_hidden now supports Video IDs
- adds tt_user_videos_api, a wrapper around tt_search_api to query user
  videos

## traktok 0.0.5.9000

- adds experimental tt_user_videos_hidden and tt_user_info_hidden that
  rely on chromote
