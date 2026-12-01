comment_list <- '{"status_code":0,"has_more":1,"cursor":20,"comments":[
  {"cid":"11","aweme_id":"1","text":"first","digg_count":5,
   "reply_comment_total":1,"reply_id":"0","reply_to_reply_id":"0",
   "create_time":1654635786,"comment_language":"en",
   "is_author_digged":true,"author_pin":false,
   "user":{"uid":"100","sec_uid":"MS4","unique_id":"user","nickname":"User"}}
]}'
reply_list <- '{"status_code":0,"has_more":0,"cursor":1,"comments":[
  {"cid":"12","aweme_id":"1","text":"reply","digg_count":0,
   "reply_comment_total":0,"reply_id":"11","reply_to_reply_id":"0",
   "create_time":1654635800,"comment_language":"en",
   "is_author_digged":false,"author_pin":false,
   "user":{"uid":"101","sec_uid":"MS5","unique_id":"other","nickname":"Other"}}
]}'

test_that("parse_comments_hidden", {
  comments <- c(
    jsonlite::fromJSON(comment_list, simplifyVector = FALSE)$comments,
    jsonlite::fromJSON(reply_list, simplifyVector = FALSE)$comments
  )
  df <- parse_comments_hidden(comments)
  expect_s3_class(df, "tt_results")
  expect_equal(nrow(df), 2L)
  expect_equal(df$id, c("11", "12"))
  expect_equal(df$is_reply, c(FALSE, TRUE))
  # like the research API: video ID for comments, comment ID for replies
  expect_equal(df$parent_comment_id, c("1", "11"))
  expect_equal(df$reply_to_reply_id, c(NA_character_, NA_character_))
  expect_equal(df$like_count, c(5, 0))
  expect_equal(df$author_username, c("user", "other"))
  expect_equal(df$liked_by_creator, c(TRUE, FALSE))

  # no comments: same columns and types, so results can be combined
  empty <- parse_comments_hidden(list())
  expect_equal(nrow(empty), 0L)
  expect_equal(names(empty), names(df))
  expect_type(empty$parent_comment_id, "character")
  expect_no_error(dplyr::bind_rows(empty, df))
})

test_that("resolve_video_id", {
  expect_equal(resolve_video_id("7106594312292453675"), "7106594312292453675")
  expect_equal(
    resolve_video_id(
      "https://www.tiktok.com/@tiktok/video/7106594312292453675?lang=en"
    ),
    "7106594312292453675"
  )
  expect_equal(
    resolve_video_id(
      "https://www.tiktok.com/@chriskuvacyt/photo/7560013468020034848"
    ),
    "7560013468020034848"
  )
  expect_equal(resolve_video_id("not a url"), NA_character_)
})

test_that("get comments", {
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
  df <- tt_comments_hidden(
    "https://www.tiktok.com/@tiktok/video/7106594312292453675",
    max_pages = 1L,
    replies = TRUE,
    sleep_pool = 0.1,
    verbose = FALSE
  )
  expect_gt(sum(!df$is_reply), 0L)
  expect_gt(sum(df$is_reply), 0L)
  expect_true(all(df$video_id == "7106594312292453675"))
  expect_true(all(
    df$parent_comment_id[df$is_reply] %in% df$id[!df$is_reply]
  ))
  expect_equal(length(last_comments()), nrow(df))
})
