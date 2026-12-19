# Retrieve video comments

![\[Works on: Both\]](figures/api-both.svg)

Get comments of a video using either the Research API (if an
authentication token is present, see
[auth_research](https://jbgruber.github.io/traktok/reference/auth_research.md))
or otherwise the unofficial hidden API. See
[tt_comments_api](https://jbgruber.github.io/traktok/reference/tt_comments_api.md)
or
[tt_comments_hidden](https://jbgruber.github.io/traktok/reference/tt_comments_hidden.md)
respectively for information about these functions.

## Usage

``` r
tt_comments(video_id, ...)
```

## Arguments

- video_id:

  The id or URL of a video
  ([tt_comments_hidden](https://jbgruber.github.io/traktok/reference/tt_comments_hidden.md)
  also takes several).

- ...:

  Additional arguments to be passed to
  [tt_comments_api](https://jbgruber.github.io/traktok/reference/tt_comments_api.md)
  or
  [tt_comments_hidden](https://jbgruber.github.io/traktok/reference/tt_comments_hidden.md).

## Value

A data.frame of parsed comments.

## Examples

``` r
if (FALSE) { # \dontrun{
tt_comments("https://www.tiktok.com/@tiktok/video/7106594312292453675")
# OR
tt_comments("7106594312292453675")
} # }
```
