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
  expect_false(anyDuplicated(df$id) > 0L)
  # the cache keeps duplicates
  expect_gte(length(last_comments()), nrow(df))
})

test_that("tt_comments_hidden pages, removes duplicates and gets replies", {
  local_mocked_bindings(auth_check = function(...) c(hidden = TRUE))
  local_mocked_bindings(
    get_cookies = function(...) "a=b",
    .package = "cookiemonster"
  )
  comment <- jsonlite::fromJSON(comment_list, simplifyVector = FALSE)$comments
  reply <- jsonlite::fromJSON(reply_list, simplifyVector = FALSE)$comments
  no_replies <- function(cm, id) {
    cm[[1]]$cid <- id
    cm[[1]]$reply_comment_total <- 0L
    cm
  }
  pages <- list(
    "0" = list(
      status_code = 0L,
      has_more = 1L,
      cursor = 20L,
      comments = c(comment, no_replies(comment, "13"))
    ),
    # overlaps with the first page
    "20" = list(
      status_code = 0L,
      has_more = 0L,
      cursor = 40L,
      comments = c(no_replies(comment, "13"), no_replies(comment, "14"))
    )
  )
  requested <- character()
  httr2::local_mocked_responses(function(req) {
    requested <<- c(requested, req$url)
    query <- httr2::url_parse(req$url)$query
    expect_equal(query$aid, "1988")
    if (grepl("/reply/", req$url, fixed = TRUE)) {
      expect_equal(query$comment_id, "11")
      body <- list(status_code = 0L, has_more = 0L, cursor = 1L, comments = reply)
    } else {
      body <- pages[[query$cursor]]
    }
    httr2::response_json(body = body)
  })

  df <- tt_comments_hidden("1", max_pages = Inf, sleep_pool = 0, verbose = FALSE)
  expect_equal(df$id, c("11", "13", "14", "12"))
  expect_equal(df$is_reply, c(FALSE, FALSE, FALSE, TRUE))
  expect_equal(length(requested), 3L)
  expect_equal(length(last_comments()), 5L)

  requested <- character()
  df <- tt_comments_hidden("1", sleep_pool = 0, verbose = FALSE)
  expect_equal(df$id, c("11", "13", "12"))
  expect_equal(length(requested), 2L)

  df <- tt_comments_hidden(
    "1",
    max_pages = Inf,
    replies = FALSE,
    sleep_pool = 0,
    verbose = FALSE
  )
  expect_equal(df$id, c("11", "13", "14"))

  # refused requests (empty body) and errors end paging with a warning
  httr2::local_mocked_responses(function(req) httr2::response(200L))
  expect_warning(
    df <- tt_comments_hidden("1", max_tries = 1L, verbose = FALSE),
    "refused"
  )
  expect_equal(nrow(df), 0L)
  httr2::local_mocked_responses(function(req) {
    httr2::response_json(body = list(status_code = 5L, status_msg = "nope"))
  })
  expect_warning(
    tt_comments_hidden("1", max_tries = 1L, verbose = FALSE),
    "status 5 \\(nope\\)"
  )
})
