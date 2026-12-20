#' @noRd
parse_video <- function(json_string, video_id) {
  tt_data <- jsonlite::fromJSON(json_string)

  video_url <- attr(json_string, "url_full")
  html_status <- attr(json_string, "html_status")

  video_data <- purrr::pluck(tt_data, "ItemModule")

  if (!is.null(video_data)) {
    video_timestamp <- purrr::pluck(
      video_data,
      video_id,
      "createTime",
      .default = NA_character_
    ) |>
      as.integer() |>
      as.POSIXct(tz = "UTC", origin = "1970-01-01")

    return(tibble::tibble(
      video_id = video_id,
      video_url = video_url,
      video_timestamp = video_timestamp,
      video_length = spluck(video_data, video_id, "video", "duration"),
      video_title = spluck(video_data, video_id, "desc"),
      video_locationcreated = spluck(video_data, video_id, "locationCreated"),
      video_diggcount = spluck(video_data, video_id, "stats", "diggCount"),
      video_sharecount = spluck(video_data, video_id, "stats", "shareCount"),
      video_commentcount = spluck(
        video_data,
        video_id,
        "stats",
        "commentCount"
      ),
      video_playcount = spluck(video_data, video_id, "stats", "playCount"),
      author_username = spluck(video_data, video_id, "author"),
      author_nickname = spluck(tt_data, "UserModule", "users", 1, "nickname"),
      author_bio = spluck(tt_data, "UserModule", "users", 1, "signature"),
      download_url = spluck(video_data, video_id, "video", "downloadAddr"),
      html_status = html_status,
      music = list(spluck(video_data, video_id, "music")),
      challenges = list(spluck(video_data, video_id, "challenges")),
      is_classified = isTRUE(spluck(
        video_data,
        video_id,
        "isContentClassified"
      )),
      video_status = spluck(
        tt_data,
        "__DEFAULT_SCOPE__",
        "webapp.video-detail",
        "statusMsg"
      ),
      video_status_code = spluck(
        tt_data,
        "__DEFAULT_SCOPE__",
        "webapp.video-detail",
        "statusCode"
      )
    ))
  }

  # for slideshows, the response of the item/detail endpoint in the same place
  # (see get_slideshow)
  detail <- purrr::pluck(tt_data, "__DEFAULT_SCOPE__", "webapp.video-detail")
  video_data <- purrr::pluck(detail, "itemInfo", "itemStruct")

  out <- parse_item(
    video_data = video_data,
    video_id = video_id,
    video_url = video_url,
    html_status = html_status,
    # the item/detail endpoint calls it status_msg
    video_status = purrr::pluck(
      detail,
      "statusMsg",
      .default = spluck(detail, "status_msg")
    ),
    video_status_code = spluck(detail, "statusCode")
  )
  if (is.null(video_data)) {
    if (isTRUE(grepl("/photo/", video_url, fixed = TRUE))) {
      # TikTok does not include data of slideshows in the page source
      out$is_slides <- TRUE
    } else {
      cli::cli_warn("No video data found")
    }
  }
  return(out)
}


# turns an itemStruct object (from the page data or the item/detail API) into
# one row of post metadata. video_data = NULL gives a row of NAs
#' @noRd
parse_item <- function(
  video_data,
  video_id,
  video_url,
  html_status,
  video_status = NA,
  video_status_code = NA
) {
  if (!is.null(video_data)) {
    video_timestamp <- purrr::pluck(
      video_data,
      "createTime",
      .default = NA_character_
    ) |>
      as.integer() |>
      as.POSIXct(tz = "UTC", origin = "1970-01-01")

    out <- tibble::tibble(
      video_id = video_id,
      video_url = video_url,
      video_timestamp = video_timestamp,
      video_length = spluck(video_data, "video", "duration"),
      video_title = spluck_chr(video_data, "desc"),
      video_locationcreated = spluck_chr(video_data, "locationCreated"),
      video_diggcount = spluck(video_data, "stats", "diggCount"),
      video_sharecount = spluck(video_data, "stats", "shareCount"),
      video_commentcount = spluck(video_data, "stats", "commentCount"),
      video_playcount = spluck(video_data, "stats", "playCount"),
      author_id = spluck_chr(video_data, "author", "id"),
      author_secuid = spluck_chr(video_data, "author", "secUid"),
      author_username = spluck_chr(video_data, "author", "uniqueId"),
      author_nickname = spluck_chr(video_data, "author", "nickname"),
      author_bio = spluck_chr(video_data, "author", "signature"),
      download_url = spluck_chr(video_data, "video", "downloadAddr"),
      html_status = html_status,
      music = list(spluck(video_data, "music")),
      challenges = list(spluck(video_data, "challenges")),
      video_is_ad = isTRUE(spluck(video_data, "isAd")),
      is_secret = isTRUE(spluck(video_data, "secret")),
      is_for_friend = isTRUE(spluck(video_data, "forFriend")),
      is_slides = FALSE,
      video_status = video_status,
      video_status_code = video_status_code,
      content_classified = purrr::pluck(
        video_data,
        "isContentClassified",
        .default = FALSE
      )
    )

    play_url <- spluck_chr(video_data, "video", "playAddr")
    if (is.na(out$download_url) || out$download_url == "") {
      out$download_url <- play_url
    } else if (!is.na(play_url) && play_url != "" && play_url != out$download_url) {
      # for some (mostly older) videos, downloadAddr points to a legacy
      # watermark endpoint that returns 403, so save_video falls back on this
      attr(out, "fallback_url") <- play_url
    }

    if (is.na(out$download_url) || out$download_url == "") {
      image_urls <- purrr::pluck(
        video_data,
        "imagePost",
        "images",
        "imageURL",
        "urlList"
      )
      if (length(image_urls) > 0L) {
        out$download_url <- toString(purrr::map_chr(image_urls, 1L))
        out$is_slides <- TRUE
      }
    }
  } else {
    # same column classes as above, so rows can be combined
    out <- tibble::tibble(
      video_id = video_id,
      video_url = video_url,
      video_timestamp = as.POSIXct(NA_real_, tz = "UTC", origin = "1970-01-01"),
      video_length = NA_integer_,
      video_title = NA_character_,
      video_locationcreated = NA_character_,
      video_diggcount = NA_integer_,
      video_sharecount = NA_integer_,
      video_commentcount = NA_integer_,
      video_playcount = NA_integer_,
      author_id = NA_character_,
      author_secuid = NA_character_,
      author_username = NA_character_,
      author_nickname = NA_character_,
      author_bio = NA_character_,
      download_url = NA_character_,
      html_status = html_status,
      music = list(NULL),
      challenges = list(NULL),
      video_is_ad = NA,
      is_secret = NA,
      is_for_friend = NA,
      is_slides = NA,
      video_status = video_status,
      video_status_code = video_status_code
    )
  }
  return(out)
}


#' @noRd
parse_search <- function(res) {
  if (length(purrr::pluck(res, "body")) == 0L) {
    cli::cli_abort(
      "Unfortunalty, the search endpoint has changed and returns empty results. See {.url https://github.com/JBGruber/traktok/issues/14}."
    )
  }

  tt_data <- res |>
    httr2::resp_body_json()

  tt_videos <- spluck(tt_data, "data")

  author_name <- vpluck(tt_videos, "item", "author", "uniqueId")
  video_id <- vpluck(tt_videos, "item", "id")
  video_url <- glue::glue(
    "https://www.tiktok.com/@{author_name}/video/{video_id}"
  )
  video_timestamp <- vpluck(tt_videos, "item", "createTime", val = "integer") |>
    as.integer() |>
    as.POSIXct(tz = "UTC", origin = "1970-01-01")

  out <- tibble::tibble(
    video_id = video_id,
    video_timestamp = video_timestamp,
    video_url = video_url,
    video_length = vpluck(
      tt_videos,
      "item",
      "video",
      "duration",
      val = "integer"
    ),
    video_title = vpluck(tt_videos, "item", "desc"),
    video_diggcount = vpluck(
      tt_videos,
      "item",
      "stats",
      "diggCount",
      val = "integer"
    ),
    video_sharecount = vpluck(
      tt_videos,
      "item",
      "stats",
      "shareCount",
      val = "integer"
    ),
    video_commentcount = vpluck(
      tt_videos,
      "item",
      "stats",
      "commentCount",
      val = "integer"
    ),
    video_playcount = vpluck(
      tt_videos,
      "item",
      "stats",
      "playCount",
      val = "integer"
    ),
    video_is_ad = vpluck(tt_videos, "item", "isAd", val = "logical"),
    author_name = vpluck(tt_videos, "item", "author", "uniqueId"),
    author_nickname = vpluck(tt_videos, "item", "author", "nickname"),
    author_followercount = vpluck(
      tt_videos,
      "item",
      "authorStats",
      "followerCount",
      val = "integer"
    ),
    author_followingcount = vpluck(
      tt_videos,
      "item",
      "authorStats",
      "followingCount",
      val = "integer"
    ),
    author_heartcount = vpluck(
      tt_videos,
      "item",
      "authorStats",
      "heartCount",
      val = "integer"
    ),
    author_videocount = vpluck(
      tt_videos,
      "item",
      "authorStats",
      "videoCount",
      val = "integer"
    ),
    author_diggcount = vpluck(
      tt_videos,
      "item",
      "authorStats",
      "diggCount",
      val = "integer"
    ),
    music = vpluck(tt_videos, "item", "music", val = "list"),
    challenges = vpluck(tt_videos, "item", "challenges", val = "list"),
    download_url = vpluck(tt_videos, "item", "video", "downloadAddr")
  )

  attr(out, "cursor") <- purrr::pluck(tt_data, "cursor", .default = NA)
  attr(out, "search_id") <- purrr::pluck(
    tt_data,
    "log_pb",
    "impr_id",
    .default = NA
  )
  attr(out, "has_more") <- as.logical(purrr::pluck(
    tt_data,
    "has_more",
    .default = FALSE
  ))

  return(out)
}


#' @noRd
#' @importFrom rlang .data
parse_user <- function(user_data) {
  user_info <- spluck(
    user_data,
    "__DEFAULT_SCOPE__",
    "webapp.user-detail",
    "userInfo"
  )

  user_info |>
    purrr::keep_at(c("user", "stats")) |>
    purrr::list_flatten(name_spec = "{inner}") |>
    purrr::list_flatten() |>
    as_tibble_onerow() |>
    dplyr::rename_with(clean_names) |>
    # for minimal backwards compatibility
    dplyr::rename(user_name = "unique_id", secUid = "sec_uid") |>
    dplyr::mutate(
      create_time = as_datetime(.data$create_time),
      nick_name_modify_time = as_datetime(.data$nick_name_modify_time)
    )
}

#' @noRd
parse_followers <- function(follower_data) {
  purrr::map(follower_data, function(f) {
    dplyr::bind_cols(f$user, f$stats)
  }) |>
    dplyr::bind_rows()
}


# parses comments (and replies) from the comment/list endpoints. Column names
# shared with the research API follow parse_api_comments
#' @noRd
parse_comments_hidden <- function(comments) {
  # replies point to the comment they belong to, comments have "0"
  reply_id <- vpluck(comments, "reply_id")
  reply_to <- vpluck(comments, "reply_to_reply_id")
  video_id <- vpluck(comments, "aweme_id")
  out <- tibble::tibble(
    id = vpluck(comments, "cid"),
    video_id = video_id,
    text = vpluck(comments, "text"),
    like_count = vpluck(comments, "digg_count", val = "double"),
    reply_count = vpluck(comments, "reply_comment_total", val = "double"),
    parent_comment_id = dplyr::if_else(
      reply_id %in% c("0", NA),
      video_id,
      reply_id
    ),
    create_time = vpluck(comments, "create_time", val = "double"),
    is_reply = !reply_id %in% c("0", NA),
    reply_to_reply_id = dplyr::if_else(
      reply_to %in% "0",
      NA_character_,
      reply_to
    ),
    comment_language = vpluck(comments, "comment_language"),
    liked_by_creator = vpluck(comments, "is_author_digged", val = "logical"),
    pinned_by_creator = vpluck(comments, "author_pin", val = "logical"),
    author_id = vpluck(comments, "user", "uid"),
    author_secuid = vpluck(comments, "user", "sec_uid"),
    author_username = vpluck(comments, "user", "unique_id"),
    author_nickname = vpluck(comments, "user", "nickname")
  )
  class(out) <- c("tt_results", class(out))
  return(out)
}
