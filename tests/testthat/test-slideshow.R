item_detail <- '{"statusCode":0,"statusMsg":"","itemInfo":{"itemStruct":{
  "id":"1","desc":"test","createTime":"1760202820",
  "author":{"uniqueId":"user","nickname":"User"},
  "video":{"duration":0},
  "imagePost":{"images":[
    {"imageURL":{"urlList":["https://a/1.jpeg","https://b/1.jpeg"]}},
    {"imageURL":{"urlList":["https://a/2.jpeg"]}}
  ]},
  "music":{"title":"song","playUrl":"https://a/1.mp3"},
  "isAd":true
}}}'

test_that("parse_item", {
  item <- jsonlite::fromJSON(item_detail)
  df <- parse_item(
    video_data = item$itemInfo$itemStruct,
    video_id = "1",
    video_url = "https://www.tiktok.com/@user/photo/1",
    html_status = 200L,
    video_status_code = item$statusCode
  )
  expect_equal(nrow(df), 1L)
  expect_true(df$is_slides)
  expect_equal(df$download_url, "https://a/1.jpeg, https://a/2.jpeg")
  expect_equal(df$author_username, "user")
  expect_equal(df$music[[1]]$playUrl, "https://a/1.mp3")
  expect_equal(df$video_status_code, 0L)
  expect_true(df$video_is_ad)

  # no data: same classes, so that rows can be combined either way round
  empty <- parse_item(NULL, "1", "https://www.tiktok.com/@user/photo/1", 200L)
  expect_equal(nrow(empty), 1L)
  expect_true(is.na(empty$is_slides))
  expect_true(is.na(empty$video_is_ad))
  expect_true(is.na(empty$download_url))
  expect_s3_class(empty$video_timestamp, "POSIXct")
  expect_type(empty$music, "list")
  expect_no_error(dplyr::bind_rows(empty[0, ], df))
  expect_no_error(dplyr::bind_rows(df[0, ], empty))
})

test_that("parse_video flags slideshows", {
  json <- structure(
    '{"test":1}',
    url_full = "https://www.tiktok.com/@user/photo/1",
    html_status = 200L
  )
  expect_no_warning(df <- parse_video(json, video_id = "1"))
  expect_true(df$is_slides)
  expect_true(is.na(df$download_url))
  # regular videos still warn
  attr(json, "url_full") <- "https://www.tiktok.com/@user/video/1"
  expect_warning(parse_video(json, video_id = "1"), "No video data found")
})

test_that("slideshows argument", {
  expect_error(
    tt_videos_hidden(
      "https://www.tiktok.com/@user/photo/1",
      slideshows = "yes"
    ),
    "slideshows"
  )

  # rows as tt_videos_hidden produces them before slideshows are handled
  video_row <- function(id, url) {
    parse_item(
      list(id = id, video = list(downloadAddr = "https://a/v.mp4")),
      video_id = id,
      video_url = url,
      html_status = 200L
    )
  }
  slide_row <- function(id, url) {
    df <- parse_item(NULL, video_id = id, video_url = url, html_status = 200L)
    df$is_slides <- TRUE
    df
  }
  out <- dplyr::bind_rows(
    slide_row("1", "https://www.tiktok.com/@user/photo/1"),
    video_row("2", "https://www.tiktok.com/@user/video/2"),
    slide_row("3", "https://www.tiktok.com/@user/photo/3")
  )
  idx <- which(out$is_slides %in% TRUE & is.na(out$download_url))
  expect_equal(idx, c(1L, 3L))

  # pretend to be tt_slideshow_hidden
  fake_slideshow <- function(slideshow_urls, ...) {
    item <- jsonlite::fromJSON(item_detail)
    dplyr::bind_rows(lapply(slideshow_urls, function(u) {
      df <- parse_item(
        video_data = item$itemInfo$itemStruct,
        video_id = extract_regex(u, "(?<=/photo/)(.+?)(?=\\?|$)"),
        video_url = u,
        html_status = 200L
      )
      df$video_fn <- "img.jpeg"
      df
    }))
  }
  local_mocked_bindings(tt_slideshow_hidden = fake_slideshow)

  # FALSE and non-interactive "ask": warn, keep rows
  rlang::local_interactive(FALSE)
  for (slideshows in list(FALSE, "ask")) {
    expect_warning(
      res <- add_slideshows(
        out,
        idx,
        slideshows,
        save_video = FALSE,
        overwrite = FALSE,
        dir = ".",
        sleep_pool = 1,
        verbose = FALSE
      ),
      "2 URLs are slideshows"
    )
    expect_equal(res, out)
  }

  # TRUE: rows are replaced in place
  res <- add_slideshows(
    out,
    idx,
    TRUE,
    save_video = FALSE,
    overwrite = FALSE,
    dir = ".",
    sleep_pool = 1,
    verbose = FALSE
  )
  expect_equal(res$video_id, c("1", "2", "3"))
  expect_equal(res$is_slides, c(TRUE, FALSE, TRUE))
  expect_equal(res$author_username, c("user", NA, "user"))
  expect_equal(res$video_fn, c("img.jpeg", NA, "img.jpeg"))
  expect_false(".order" %in% names(res))

  # only slideshows (nothing left to combine the results with)
  res <- add_slideshows(
    out[1, ],
    1L,
    TRUE,
    save_video = FALSE,
    overwrite = FALSE,
    dir = ".",
    sleep_pool = 1,
    verbose = FALSE
  )
  expect_equal(nrow(res), 1L)
  expect_equal(res$author_username, "user")

  # interactive "ask", answered with yes (askYesNo calls a function set as its
  # option instead of prompting)
  rlang::local_interactive(TRUE)
  withr::local_options(askYesNo = function(...) TRUE)
  capture.output(
    res <- add_slideshows(
      out,
      idx,
      "ask",
      save_video = FALSE,
      overwrite = FALSE,
      dir = ".",
      sleep_pool = 1,
      verbose = FALSE
    )
  )
  expect_equal(res$author_username, c("user", NA, "user"))
})

# how get_slideshow stores the item/detail response
wrap_detail <- function(body) {
  paste0('{"__DEFAULT_SCOPE__":{"webapp.video-detail":', body, "}}")
}
# item/detail response for a post that does not exist
not_available <- '{"extra":{},"log_pb":{},"statusCode":10204,"status_code":10204,"status_msg":""}'

test_that("slideshow data is parsed like a video page", {
  url <- "https://www.tiktok.com/@user/photo/1"
  json <- structure(wrap_detail(item_detail), url_full = url, html_status = 200L)
  df <- parse_video(json, video_id = "1")
  expect_true(df$is_slides)
  expect_equal(df$download_url, "https://a/1.jpeg, https://a/2.jpeg")
  expect_equal(df$author_username, "user")
  expect_equal(df$video_status_code, 0L)

  json <- structure(wrap_detail(not_available), url_full = url, html_status = 200L)
  expect_no_warning(df <- parse_video(json, video_id = "1"))
  expect_true(df$is_slides)
  expect_true(is.na(df$download_url))
  expect_equal(df$video_status_code, 10204L)
  expect_equal(df$video_status, "")

  expect_true(has_post_detail(wrap_detail(item_detail)))
  expect_true(has_post_detail(wrap_detail(not_available)))
  # the page of a slideshow
  expect_false(has_post_detail('{"__DEFAULT_SCOPE__":{"webapp.app-context":{}}}'))
  expect_false(has_post_detail(
    '{"__DEFAULT_SCOPE__":{"webapp.video-detail":{"statusCode":"404","statusMsg":"html_error"}}}'
  ))
  expect_false(has_post_detail('{"__DEFAULT_SCOPE__":'))
})

test_that("save_slides", {
  local_mocked_bindings(download_files = function(urls, fns, ...) fns)
  json <- structure(
    wrap_detail(item_detail),
    url_full = "https://www.tiktok.com/@user/photo/1",
    html_status = 200L
  )
  df <- save_slides(
    parse_video(json, video_id = "1"),
    dir = "d",
    save_images = TRUE,
    save_music = TRUE,
    overwrite = FALSE
  )
  expect_equal(df$video_fn, "d/user_video_1_1.jpeg, d/user_video_1_2.jpeg")
  expect_equal(df$music_fn, "d/user_video_1.mp3")
})

test_that("slideshows are read from the cache", {
  cache_dir <- tempfile()
  dir.create(cache_dir)
  on.exit(unlink(cache_dir, recursive = TRUE), add = TRUE)
  writeLines(wrap_detail(item_detail), file.path(cache_dir, "1.json"))
  writeLines(wrap_detail(not_available), file.path(cache_dir, "2.json"))
  # the page of a slideshow, as tt_videos_hidden caches it
  writeLines(
    '{"__DEFAULT_SCOPE__":{"webapp.app-context":{}}}',
    file.path(cache_dir, "3.json")
  )
  urls <- paste0("https://www.tiktok.com/@user/photo/", 1:3)

  local_mocked_bindings(
    auth_check = function(...) TRUE,
    slideshow_session = function(...) stop("browser started")
  )
  local_mocked_bindings(
    get_cookies = function(...) "a=1",
    .package = "cookiemonster"
  )

  # tt_slideshow_hidden
  expect_warning(
    df <- tt_slideshow_hidden(
      urls[1:2],
      save_images = FALSE,
      save_music = FALSE,
      cache_dir = cache_dir,
      verbose = FALSE
    ),
    "No data found for slideshow 2"
  )
  expect_equal(df$author_username, c("user", NA))
  expect_equal(df$video_status_code, c(0L, 10204L))
  expect_equal(df$is_slides, c(TRUE, TRUE))
  expect_error(
    tt_slideshow_hidden(urls[3], cache_dir = cache_dir, verbose = FALSE),
    "browser started"
  )
  expect_error(
    tt_slideshow_hidden(
      urls[1],
      overwrite = TRUE,
      cache_dir = cache_dir,
      verbose = FALSE
    ),
    "browser started"
  )

  # tt_videos_hidden does not open cached slideshows in the browser
  local_mocked_bindings(
    tt_slideshow_hidden = function(slideshow_urls, ...) {
      stop("browser started for ", toString(slideshow_urls))
    }
  )
  df <- tt_videos_hidden(
    urls[1:2],
    save_video = FALSE,
    cache_dir = cache_dir,
    slideshows = TRUE,
    verbose = FALSE
  )
  expect_equal(df$video_id, c("1", "2"))
  expect_equal(df$author_username, c("user", NA))
  expect_equal(df$download_url[1], "https://a/1.jpeg, https://a/2.jpeg")
  expect_equal(df$video_status_code, c(0L, 10204L))
  # but those of which only the page is cached
  expect_error(
    tt_videos_hidden(
      urls[3],
      save_video = FALSE,
      cache_dir = cache_dir,
      slideshows = TRUE,
      verbose = FALSE
    ),
    "browser started for https://www.tiktok.com/@user/photo/3"
  )
})

test_that("get slideshow", {
  skip_if(
    !isTRUE(auth_check(
      research = FALSE,
      hidden = TRUE,
      silent = TRUE,
      fail = FALSE
    )[
      "hidden"
    ])
  )
  skip_if_not_installed("chromote")
  skip_if_not(
    nzchar(Sys.which("chromium")) || nzchar(Sys.which("google-chrome"))
  )
  on.exit(
    {
      fr <- list.files(
        tempdir(),
        pattern = "7560013468020034848",
        full.names = TRUE
      )
      file.remove(fr)
    },
    add = TRUE,
    after = FALSE
  )
  url <- "https://www.tiktok.com/@chriskuvacyt/photo/7560013468020034848"
  df <- tt_slideshow_hidden(
    url,
    dir = tempdir(),
    cache_dir = tempdir(),
    verbose = FALSE
  )
  expect_equal(nrow(df), 1L)
  expect_true(df$is_slides)
  expect_equal(df$author_username, "chriskuvacyt")
  expect_equal(df$video_status_code, 0L)
  images <- unlist(strsplit(df$video_fn, ", ", fixed = TRUE))
  expect_equal(length(images), 5L)
  expect_true(all(file.exists(images)))
  expect_true(file.exists(df$music_fn))
  expect_gt(file.size(df$music_fn), 1000)
  expect_true(file.exists(file.path(tempdir(), "7560013468020034848.json")))

  # both functions read the cache without opening the browser again
  local_mocked_bindings(
    slideshow_session = function(...) stop("browser started")
  )
  df2 <- tt_slideshow_hidden(
    url,
    dir = tempdir(),
    cache_dir = tempdir(),
    verbose = FALSE
  )
  expect_equal(df2$video_fn, df$video_fn)
  expect_equal(df2$music_fn, df$music_fn)
  df3 <- tt_videos_hidden(
    url,
    dir = tempdir(),
    cache_dir = tempdir(),
    slideshows = TRUE,
    verbose = FALSE
  )
  expect_true(df3$is_slides)
  expect_equal(df3$author_username, "chriskuvacyt")
  expect_equal(df3$video_fn, df$video_fn)
  expect_equal(df3$music_fn, df$music_fn)
})
