#' Get video metadata and video files from URLs
#'
#' @description \ifelse{html}{\figure{api-unofficial.svg}{options: alt='[Works on:
#'   Unofficial API]'}}{\strong{[Works on: Unofficial API]}}
#'
#' @param video_urls vector of URLs or IDs to TikTok videos.
#' @param save_video logical. Should the videos be downloaded.
#' @param overwrite logical. If save_video=TRUE and the file already exists,
#'   should it be overwritten?
#' @param dir directory to save videos files to.
#' @param cache_dir if set to a path, the data TikTok sends about each post is
#'   written to disk as one JSON file (\code{<post ID>.json}), and posts with a
#'   file there are read from it instead of requested again (unless
#'   \code{overwrite = TRUE}). This is useful if you have many videos and want
#'   to pick up where you left if something goes wrong. The data of slideshows
#'   collected in the browser (see \code{slideshows}) is saved there in the same
#'   format, so they are only opened in the browser once.
#' @param sleep_pool a vector of numbers from which a waiting period is randomly
#'   drawn.
#' @param max_tries how often to retry if a request fails.
#' @param cookiefile path to your cookiefile. Usually not needed after running
#'   \link{auth_hidden} once. See \code{vignette("unofficial-api", package =
#'   "traktok")} for more information on authentication.
#' @param verbose should the function print status updates to the screen?
#' @param slideshows what to do when a URL turns out to be a slideshow (photo
#'   post). TikTok does not include data for these in the page source, so they
#'   have to be opened in a (headless) browser, which is slower and needs the
#'   \code{chromote} package. \code{"ask"} (the default) asks whether to do that
#'   once all other posts are collected (treated as \code{FALSE} in
#'   non-interactive sessions), \code{TRUE} does it without asking, and
#'   \code{FALSE} leaves the rows empty. See \link{tt_slideshow_hidden}.
#' @param ... handed to \code{tt_videos_hidden} (for tt_videos) and (further) to
#'   \link{tt_request_hidden}.
#'
#' @details The function will wait between scraping two videos to make it less
#'   obvious that a scraper is accessing the site. The period is drawn randomly
#'   from the `sleep_pool` and multiplied by a random fraction.
#'
#' @details Note that the video file has to be requested in the same session as
#'   the metadata. So while the URL to the video file is included in the
#'   metadata, this link will not work in most cases.
#'
#' @details Slideshows (photo posts) are collected differently, see
#'   \code{slideshows} and \link{tt_slideshow_hidden}. Their images are
#'   downloaded instead of a video file if \code{save_video = TRUE}.
#'
#' @return a data.frame containing post metadata.
#' @export
#'
#' @examples
#' \dontrun{
#' tt_videos("https://www.tiktok.com/@tiktok/video/7106594312292453675")
#' }
tt_videos_hidden <- function(
  video_urls,
  save_video = TRUE,
  overwrite = FALSE,
  dir = ".",
  cache_dir = NULL,
  sleep_pool = 1:10,
  max_tries = 5L,
  cookiefile = NULL,
  verbose = interactive(),
  slideshows = "ask",
  ...
) {
  if (!identical(slideshows, "ask") && !rlang::is_bool(slideshows)) {
    cli::cli_abort(
      "{.arg slideshows} must be {.val ask}, {.code TRUE} or {.code FALSE}."
    )
  }
  video_urls <- unique(video_urls)
  n_urls <- length(video_urls)
  video_urls <- id2url(video_urls)

  if (verbose) {
    cli::cli_alert_info("Getting {n_urls} unique link{?s}")
  }
  if (!is.null(cookiefile)) {
    cookiemonster::add_cookies(cookiefile)
  }
  # auth not neccesary at the moment, here to check if cookiemonster is set up
  auth_check(research = FALSE, hidden = TRUE, silent = TRUE, fail = TRUE)
  cookies <- cookiemonster::get_cookies("^(www.)*tiktok.com", as = "string")
  if (nchar(cookies) <= 1L) {
    cli::cli_alert_danger(
      "No TikTok cookies found. This will likely fail. See {.help auth_check}."
    )
  }

  f_name <- ""

  check_dir(dir, "dir")
  check_dir(cache_dir, "cache_dir")

  out <- dplyr::bind_rows(purrr::map(video_urls, function(u) {
    video_id <- extract_regex(
      u,
      "(?<=/video/)(.+?)(?=\\?|$)|(?<=/photo/)(.+?)(?=\\?|$)|(?<=https://vm.tiktok.com/).+?(?=/|$)"
    )
    i <- which(u == video_urls)
    done_msg <- ""
    if (verbose) {
      cli::cli_progress_step(
        "Getting video {video_id}",
        msg_done = "Got video {video_id} ({i}/{n_urls}). {done_msg}"
      )
    }

    the$retries <- 5L
    video_dat <- get_video(
      url = u,
      video_id = video_id,
      overwrite = overwrite,
      cache_dir = cache_dir,
      max_tries = max_tries,
      cookies = cookies,
      verbose = verbose
    )

    if (isTRUE(video_dat$is_slides) && is.na(video_dat$download_url)) {
      done_msg <- "Slideshow, no data in page source."
    }

    if (isTRUE(video_dat$video_status_code == 0L)) {
      if (save_video) {
        if (!isTRUE(video_dat$is_slides)) {
          video_fn <- file.path(
            dir,
            paste0(
              video_dat$author_username,
              "_video_",
              video_dat$video_id,
              ".mp4"
            )
          )

          f_name <- save_video(
            video_dat = video_dat,
            video_fn = video_fn,
            overwrite = overwrite,
            max_tries = max_tries,
            cookies = cookies
          )

          f_size <- file.size(f_name)
          if (methods::is(f_name, "try-error")) {
            cli::cli_warn("Video {video_id} could not be downloaded.")
          } else if (isTRUE(f_size > 1000)) {
            done_msg <- glue::glue(
              "File size: {utils:::format.object_size(f_size, 'auto')}."
            )
          } else {
            cli::cli_warn(
              "Video {video_id} has a very small file size (less than 1kB) and is likely corrupt."
            )
          }
          video_dat$video_fn <- video_fn
        } else if (!is.na(video_dat$download_url)) {
          # slideshows with data (in the page or cached by tt_slideshow_hidden)
          video_dat <- save_slides(
            video_dat,
            dir = dir,
            save_images = TRUE,
            save_music = TRUE,
            overwrite = overwrite
          )
        }
      }
    }

    if (all(i != n_urls, !isTRUE(the$skipped))) {
      wait(sleep_pool, verbose)
    }
    the$skipped <- FALSE # reset skipped
    attr(video_dat, "fallback_url") <- NULL

    return(video_dat)
  }))

  # the page of a slideshow has neither its data nor a status, so these need the
  # browser. Slideshows with a status are cached by tt_slideshow_hidden or not
  # available, and opening them again would not change that
  slides <- which(
    out$is_slides %in% TRUE &
      is.na(out$download_url) &
      (is.na(out$video_status_code) | out$video_status %in% "html_error")
  )
  if (length(slides) > 0L) {
    out <- add_slideshows(
      out = out,
      idx = slides,
      slideshows = slideshows,
      save_video = save_video,
      overwrite = overwrite,
      dir = dir,
      cache_dir = cache_dir,
      sleep_pool = sleep_pool,
      verbose = verbose
    )
  }
  return(out)
}


#' Get slideshow metadata, images and music from URLs
#'
#' @description \ifelse{html}{\figure{api-unofficial.svg}{options: alt='[Works on:
#'   Unofficial API]'}}{\strong{[Works on: Unofficial API]}}
#'
#'   TikTok does not include the data of slideshows (photo posts) in the page
#'   source that \link{tt_videos_hidden} relies on. This function instead opens
#'   each post in a (headless) browser, waits until the site has requested the
#'   post data itself and collects metadata, images and music from there. This
#'   is considerably slower than \link{tt_videos_hidden} and needs the
#'   \code{chromote} package (and a Chrome or Chromium browser) installed.
#'
#' @param slideshow_urls vector of URLs or IDs to TikTok slideshows (photo
#'   posts).
#' @param save_images logical. Should the images be downloaded.
#' @param save_music logical. Should the music of the slideshows be downloaded
#'   (as mp3).
#' @param cache_dir if set to a path, the data TikTok sends about each post is
#'   written to disk as one JSON file (\code{<post ID>.json}), in the same
#'   format as \link{tt_videos_hidden} uses for videos, and posts with such a
#'   file are read from it instead of opened in the browser again (unless
#'   \code{overwrite = TRUE}).
#' @param solve_captchas open browser to solve appearing captchas manually.
#' @param timeout maximum time (in seconds) to wait for a post to load.
#' @param headless should the browser window stay hidden?
#' @inheritParams tt_videos_hidden
#'
#' @details Images are saved as \code{<author>_video_<id>_<n>.jpeg} and the
#'   music as \code{<author>_video_<id>.mp3} in \code{dir}. The paths are
#'   returned in the columns \code{video_fn} (comma-separated) and
#'   \code{music_fn}. Metadata about the music is in the \code{music} column.
#'
#' @details With the same \code{cache_dir}, \link{tt_videos_hidden} reads the
#'   slideshows cached by this function like videos, without a browser.
#'
#' @return a data.frame with the same columns as \link{tt_videos_hidden}.
#' @export
#'
#' @examples
#' \dontrun{
#' tt_slideshow_hidden(
#'   "https://www.tiktok.com/@chriskuvacyt/photo/7560013468020034848"
#' )
#' }
tt_slideshow_hidden <- function(
  slideshow_urls,
  save_images = TRUE,
  save_music = TRUE,
  overwrite = FALSE,
  dir = ".",
  cache_dir = NULL,
  solve_captchas = FALSE,
  timeout = 30L,
  sleep_pool = 1:10,
  cookiefile = NULL,
  verbose = interactive(),
  headless = TRUE
) {
  slideshow_urls <- unique(slideshow_urls)
  n_urls <- length(slideshow_urls)
  slideshow_urls <- id2url(slideshow_urls)

  if (verbose) {
    cli::cli_alert_info("Getting {n_urls} unique slideshow link{?s}")
  }
  if (!is.null(cookiefile)) {
    cookiemonster::add_cookies(cookiefile)
  }
  auth_check(research = FALSE, hidden = TRUE, silent = TRUE, fail = TRUE)
  check_dir(dir, "dir")
  check_dir(cache_dir, "cache_dir")

  # the browser is only started for the first post that is not in the cache
  sess <- NULL
  state <- new.env()
  on.exit(
    if (!is.null(sess)) try(sess$session$close(), silent = TRUE),
    add = TRUE
  )

  dplyr::bind_rows(purrr::map(slideshow_urls, function(u) {
    video_id <- extract_regex(
      u,
      "(?<=/video/)(.+?)(?=\\?|$)|(?<=/photo/)(.+?)(?=\\?|$)|(?<=https://vm.tiktok.com/).+?(?=/|$)"
    )
    i <- which(u == slideshow_urls)
    done_msg <- ""
    if (verbose) {
      cli::cli_progress_step(
        "Getting slideshow {video_id}",
        msg_done = "Got slideshow {video_id} ({i}/{n_urls}). {done_msg}"
      )
    }

    json <- NULL
    json_fn <- ""
    if (!is.null(cache_dir)) {
      json_fn <- file.path(cache_dir, paste0(video_id, ".json"))
    }
    if (!overwrite && file.exists(json_fn)) {
      json <- readChar(json_fn, nchars = file.size(json_fn), useBytes = TRUE)
      attr(json, "url_full") <- u
      attr(json, "html_status") <- 200L
      # tt_videos_hidden caches the page, which has no data for slideshows
      if (!has_post_detail(json)) {
        json <- NULL
      }
    }
    from_cache <- !is.null(json)

    if (!from_cache) {
      if (is.null(sess)) {
        sess <<- slideshow_session(state, headless = headless)
      }
      rm(list = ls(state), envir = state)
      json <- get_slideshow(
        sess = sess,
        url = u,
        state = state,
        timeout = timeout,
        solve_captchas = solve_captchas
      )
      if (!is.null(state$url)) {
        # resolved URL, e.g., for short links
        u <- state$url
        id <- extract_regex(
          u,
          "(?<=/video/)(.+?)(?=\\?|$)|(?<=/photo/)(.+?)(?=\\?|$)"
        )
        if (length(id) == 1L) {
          video_id <- id
        }
      }
      if (!is.null(json)) {
        attr(json, "url_full") <- u
        attr(json, "html_status") <- if (is.null(state$html_status)) {
          NA
        } else {
          state$html_status
        }
        if (!is.null(cache_dir)) writeLines(json, json_fn, useBytes = TRUE)
      }
    }

    if (!is.null(json)) {
      video_dat <- parse_video(json, video_id)
    } else {
      video_dat <- parse_item(
        video_data = NULL,
        video_id = video_id,
        video_url = u,
        html_status = if (is.null(state$html_status)) NA else state$html_status
      )
      # fall back to the rendered page for at least the image links
      image_urls <- rvest::html_elements(sess, ".swiper-slide img") |>
        rvest::html_attr("src") |>
        unique()
      if (length(image_urls) > 0L) {
        video_dat$download_url <- toString(image_urls)
        done_msg <- "Only images found."
      }
    }
    video_dat$is_slides <- TRUE

    if (is.na(video_dat$download_url)) {
      cli::cli_warn("No data found for slideshow {video_id}")
    } else {
      video_dat <- save_slides(
        video_dat,
        dir = dir,
        save_images = save_images,
        save_music = save_music,
        overwrite = overwrite
      )
      if (save_images) {
        n_images <- if (is.na(video_dat$video_fn)) {
          0L
        } else {
          length(strsplit(video_dat$video_fn, ", ", fixed = TRUE)[[1]])
        }
        done_msg <- paste(
          n_images,
          if (n_images == 1L) "image" else "images",
          "saved."
        )
      }
    }

    if (i != n_urls && !from_cache) {
      wait(sleep_pool, verbose)
    }
    return(video_dat)
  }))
}


# starts the browser for tt_slideshow_hidden. The page requests the post data
# from the item/detail endpoint (which can only be called with tokens the site
# generates): `state` records that response for get_slideshow
#' @noRd
slideshow_session <- function(state, headless) {
  check_live_setup(needs_auth = FALSE)
  sess <- live_session(cookies = live_cookies())
  if (!headless) {
    sess$view()
  }
  sess$session$Network$enable()
  sess$session$Network$responseReceived(callback = function(msg) {
    # first document after navigating is the page itself (later ones iframes)
    if (identical(msg$type, "Document") && is.null(state$url)) {
      state$html_status <- msg$response$status
      state$url <- msg$response$url
    } else if (grepl("/api/item/detail/", msg$response$url, fixed = TRUE)) {
      state$request_id <- msg$requestId
    }
  })
  sess$session$Network$loadingFinished(callback = function(msg) {
    if (identical(msg$requestId, state$request_id)) {
      state$finished <- TRUE
    }
  })
  # reset captcha warning
  the$captcha <- NULL
  return(sess)
}


# navigates the session to a slideshow and waits until the site has loaded the
# post data. Returns the item/detail response as a JSON string (or NULL), in
# the structure of the data in the page of a video: {"__DEFAULT_SCOPE__":
# {"webapp.video-detail": <response>}}. The response has the same fields
# (statusCode, itemInfo etc.), so slideshows are cached and parsed (by
# parse_video) like videos
#' @noRd
get_slideshow <- function(sess, url, state, timeout, solve_captchas) {
  loaded <- sess$session$Page$loadEventFired(wait_ = FALSE, timeout_ = timeout)
  sess$session$Page$navigate(url, wait_ = FALSE)
  # continue on timeout, the data might still arrive
  try(sess$session$wait_for(loaded), silent = TRUE)

  deadline <- Sys.time() + timeout
  while (Sys.time() < deadline) {
    # also processes pending browser events, which triggers the callbacks
    solve_captcha(sess, solve = solve_captchas)
    if (isTRUE(state$finished)) {
      body <- sess$session$Network$getResponseBody(
        requestId = state$request_id
      )$body
      # TikTok answers with an empty body when it refuses the request
      if (nzchar(body) && jsonlite::validate(body)) {
        return(paste0('{"__DEFAULT_SCOPE__":{"webapp.video-detail":', body, "}}"))
      }
      state$finished <- FALSE
    }
    Sys.sleep(0.5)
  }
  return(NULL)
}


# whether a cached JSON has TikTok's answer about the post: its data, or the
# status of a post that is not available. The pages of slideshows have neither
#' @noRd
has_post_detail <- function(json) {
  detail <- try(
    purrr::pluck(
      jsonlite::fromJSON(json),
      "__DEFAULT_SCOPE__",
      "webapp.video-detail"
    ),
    silent = TRUE
  )
  is.list(detail) && !identical(detail$statusMsg, "html_error")
}


# downloads the images (and music) of a slideshow and adds their paths to its
# row (video_fn and music_fn)
#' @noRd
save_slides <- function(video_dat, dir, save_images, save_music, overwrite) {
  author <- video_dat$author_username
  if (is.na(author)) {
    author <- "unknown"
  }
  fn_stem <- file.path(dir, paste0(author, "_video_", video_dat$video_id))
  if (save_images) {
    image_urls <- strsplit(video_dat$download_url, ", ", fixed = TRUE) |>
      unlist()
    image_fns <- download_files(
      image_urls,
      paste0(fn_stem, "_", seq_along(image_urls), ".jpeg"),
      overwrite = overwrite
    )
    video_dat$video_fn <- if (length(image_fns) > 0L) {
      toString(image_fns)
    } else {
      NA_character_
    }
  }
  music_url <- spluck(video_dat$music[[1]], "playUrl")
  if (save_music && is.character(music_url) && isTRUE(nzchar(music_url))) {
    music_fn <- download_files(
      music_url,
      paste0(fn_stem, ".mp3"),
      overwrite = overwrite
    )
    video_dat$music_fn <- if (length(music_fn)) music_fn else NA_character_
  }
  return(video_dat)
}


# decides whether to collect slideshows found by tt_videos_hidden and replaces
# their empty rows
#' @noRd
add_slideshows <- function(
  out,
  idx,
  slideshows,
  save_video,
  overwrite,
  dir,
  sleep_pool,
  verbose,
  cache_dir = NULL
) {
  n <- length(idx)
  if (identical(slideshows, "ask")) {
    slideshows <- FALSE
    if (rlang::is_interactive()) {
      slideshows <- isTRUE({
        cli::cli_alert_info(
          c(
            "{n} of the URLs {?is a/are} slideshow{?s}, which must be opened in a (headless) browser to get their data. This is generally",
            " slow and you might need to install some additional packages (see {.help tt_slideshow_hidden}). Do it now?"
          )
        )
        askYesNo(NULL, default = FALSE)
      })
      cli::cli_alert_info(
        "To turn the dialogue off, set {.code slideshows = TRUE} (or {.code FALSE})"
      )
      if (!slideshows) {
        if (verbose) {
          cli::cli_alert_info(
            "You can collect them later with {.fn tt_slideshow_hidden}."
          )
        }
        return(out)
      }
    }
  }
  if (!isTRUE(slideshows)) {
    cli::cli_warn(c(
      "{n} URL{?s} {?is a slideshow/are slideshows}, for which TikTok does not include data in the page source.",
      "i" = "Use {.code slideshows = TRUE} or {.fn tt_slideshow_hidden} to collect {cli::qty(n)}{?it/them} with a (headless) browser."
    ))
    return(out)
  }

  urls <- out$video_url[idx]
  idx <- idx[!duplicated(urls)]
  slides <- tt_slideshow_hidden(
    slideshow_urls = unique(urls),
    save_images = save_video,
    save_music = save_video,
    overwrite = overwrite,
    dir = dir,
    cache_dir = cache_dir,
    sleep_pool = sleep_pool,
    verbose = verbose
  )
  # replace the empty rows, keeping the original order
  slides$.order <- idx
  out$.order <- seq_len(nrow(out))
  out <- dplyr::bind_rows(out[-idx, ], slides)
  out <- out[order(out$.order), ]
  out$.order <- NULL
  return(out)
}


#' Get comments of videos from the hidden API
#'
#' @description \ifelse{html}{\figure{api-unofficial.svg}{options: alt='[Works on:
#'   Unofficial API]'}}{\strong{[Works on: Unofficial API]}}
#'
#'   Get comments (and replies to them) of videos from the endpoints the TikTok
#'   website uses.
#'
#' @param video_urls vector of URLs or IDs to TikTok videos (or slideshows).
#' @param max_pages maximum number of pages to get per video (and per comment
#'   when \code{replies = TRUE}). A page holds up to 20 comments, often fewer
#'   because TikTok filters some out. Use \code{Inf} to get everything.
#' @param replies logical. Should replies to comments be collected as well?
#'   This needs at least one extra request for every comment that has replies.
#' @param max_tries how often to retry if a request fails or TikTok refuses it
#'   (it then answers with an empty response).
#' @inheritParams tt_videos_hidden
#'
#' @details TikTok does not send all comments it counts: the total shown on a
#'   video is usually considerably higher than what can be collected, even with
#'   \code{max_pages = Inf} and \code{replies = TRUE}. Without cookies (see
#'   \link{auth_hidden}), TikTok stops sending comments even earlier.
#'
#' @details The columns \code{id}, \code{video_id}, \code{text},
#'   \code{like_count}, \code{reply_count}, \code{parent_comment_id} and
#'   \code{create_time} follow \link{tt_comments_api}: \code{parent_comment_id}
#'   is the video ID for comments and the ID of the comment replied to for
#'   replies. IDs are returned as character, though, as they are too long to be
#'   stored as numbers without losing precision.
#'
#' @details If the function fails after already getting some comments, you can
#'   get the unparsed comments collected so far with \link{last_comments}.
#'
#' @return a data.frame of comments.
#' @export
#'
#' @examples
#' \dontrun{
#' tt_comments_hidden(
#'   "https://www.tiktok.com/@tiktok/video/7106594312292453675"
#' )
#' # all comments, without replies
#' tt_comments_hidden("7106594312292453675", max_pages = Inf, replies = FALSE)
#' }
tt_comments_hidden <- function(
  video_urls,
  max_pages = 1L,
  replies = TRUE,
  sleep_pool = 1:5,
  max_tries = 5L,
  cookiefile = NULL,
  verbose = interactive()
) {
  video_urls <- unique(video_urls)
  n_urls <- length(video_urls)
  if (!is.null(cookiefile)) {
    cookiemonster::add_cookies(cookiefile)
  }
  auth_check(research = FALSE, hidden = TRUE, silent = TRUE, fail = TRUE)
  cookies <- cookiemonster::get_cookies("^(www.)*tiktok.com", as = "string")
  if (nchar(cookies) <= 1L) {
    cli::cli_alert_danger(
      "No TikTok cookies found. TikTok will stop sending comments early. See {.help auth_check}."
    )
  }
  # reset cache
  the$comments <- list()

  get_pages <- function(endpoint, query) {
    get_comment_pages(
      endpoint = endpoint,
      query = query,
      cookies = cookies,
      max_pages = max_pages,
      max_tries = max_tries,
      sleep_pool = sleep_pool,
      verbose = verbose
    )
  }

  out <- purrr::map(seq_along(video_urls), function(i) {
    video_id <- resolve_video_id(video_urls[i])
    if (is.na(video_id)) {
      cli::cli_warn("Could not find a video ID in {.val {video_urls[i]}}.")
      return(NULL)
    }
    n_comments <- 0L
    if (verbose) {
      cli::cli_progress_step(
        "Getting comments of video {video_id}",
        msg_done = "Got {n_comments} comment{?s} of video {video_id} ({i}/{n_urls})."
      )
    }
    comments <- get_pages("/api/comment/list/", list(aweme_id = video_id))
    if (replies) {
      has_replies <- vpluck(comments, "reply_comment_total", val = "double") > 0
      reply_list <- purrr::map(comments[has_replies %in% TRUE], function(cm) {
        wait(sleep_pool, verbose)
        get_pages(
          "/api/comment/list/reply/",
          list(comment_id = cm$cid, item_id = video_id)
        )
      })
      comments <- c(comments, unlist(reply_list, recursive = FALSE))
    }
    # pages overlap sometimes
    comments <- comments[!duplicated(vpluck(comments, "cid"))]
    n_comments <- length(comments)
    if (i != n_urls) {
      wait(sleep_pool, verbose)
    }
    return(comments)
  })

  if (verbose) {
    cli::cli_progress_step("Parsing comments")
  }
  parse_comments_hidden(unlist(out, recursive = FALSE))
}


# pages through a comment (or reply) list endpoint. Returns the unparsed comments
#' @noRd
get_comment_pages <- function(
  endpoint,
  query,
  cookies,
  max_pages,
  max_tries,
  sleep_pool,
  verbose
) {
  comments <- list()
  cursor <- 0L
  page <- 0L
  repeat {
    page <- page + 1L
    req <- httr2::request("https://www.tiktok.com") |>
      httr2::req_url_path(endpoint) |>
      # requests without aid fail
      httr2::req_url_query(!!!query, aid = 1988L, count = 20L, cursor = cursor) |>
      httr2::req_options(cookie = cookies) |>
      httr2::req_retry(
        max_tries = max_tries,
        retry_on_failure = TRUE,
        # TikTok answers with an empty body when it refuses a request
        is_transient = function(resp) {
          httr2::resp_status(resp) %in% c(429L, 503L) ||
            !httr2::resp_has_body(resp)
        }
      ) |>
      httr2::req_timeout(seconds = 60L) |>
      httr2::req_error(is_error = function(resp) FALSE)
    resp <- try(httr2::req_perform(req), silent = TRUE)
    res <- NULL
    if (!methods::is(resp, "try-error") && httr2::resp_has_body(resp)) {
      res <- try(httr2::resp_body_json(resp), silent = TRUE)
    }
    if (is.null(res) || methods::is(res, "try-error")) {
      cli::cli_warn(
        "TikTok refused to send comments ({.url {req$url}}), returning what was collected."
      )
      break
    }
    if (!isTRUE(res$status_code == 0L)) {
      cli::cli_warn(
        "TikTok returned status {res$status_code} ({res$status_msg}) for {.url {req$url}}."
      )
      break
    }
    new <- purrr::pluck(res, "comments", .default = list())
    comments <- c(comments, new)
    the$comments <- c(the$comments, new)
    if (!isTRUE(res$has_more == 1L) || page >= max_pages) {
      break
    }
    cursor <- res$cursor
    wait(sleep_pool, verbose)
  }
  return(comments)
}


# gets the video ID from a URL or ID, following short links if necessary
#' @noRd
resolve_video_id <- function(x) {
  if (!grepl("\\D", x)) {
    return(x)
  }
  id_regex <- "(?<=/video/|/photo/)\\d+"
  id <- extract_regex(x, id_regex)
  if (length(id) == 0L && grepl("^https?://", x)) {
    # short links (e.g., vm.tiktok.com) redirect to the full URL
    resp <- try(
      httr2::request(x) |>
        httr2::req_error(is_error = function(r) FALSE) |>
        httr2::req_perform(),
      silent = TRUE
    )
    if (!methods::is(resp, "try-error")) {
      id <- extract_regex(resp$url, id_regex)
    }
  }
  if (length(id) == 0L) NA_character_ else id
}


#' @noRd
get_video <- function(
  url,
  video_id,
  overwrite,
  cache_dir,
  max_tries,
  cookies,
  verbose
) {
  json_fn <- ""
  if (!is.null(cache_dir)) {
    json_fn <- file.path(cache_dir, paste0(video_id, ".json"))
  }

  if (overwrite || !file.exists(json_fn)) {
    tt_json <- tt_request_hidden(url, max_tries = max_tries)
    if (!is.null(cache_dir)) writeLines(tt_json, json_fn, useBytes = TRUE)
  } else {
    tt_json <- readChar(json_fn, nchars = file.size(json_fn), useBytes = TRUE)
    # TODO: not ideal as not consistent with request
    attr(tt_json, "url_full") <- url
    attr(tt_json, "html_status") <- 200L
    the$skipped <- TRUE
  }
  # make sure json can be parsed, otherwise retry
  out <- try(parse_video(tt_json, video_id), silent = TRUE)
  if (methods::is(out, "try-error") && the$retries > 0) {
    the$retries <- the$retries - 1
    out <- get_video(
      url,
      video_id,
      overwrite = TRUE, # most common reason for failure here is a malformed cached json
      cache_dir,
      max_tries,
      cookies,
      verbose
    )
  }
  return(out)
}


#' @noRd
save_video <- function(video_dat, video_fn, overwrite, max_tries, cookies) {
  # downloadAddr first, then playAddr if parse_item kept it as a fallback
  video_urls <- c(video_dat$download_url, attr(video_dat, "fallback_url"))
  f <- structure("", class = "try-error")
  if (!is.na(video_urls[1])) {
    if (overwrite || !file.exists(video_fn)) {
      while (methods::is(f, "try-error") && max_tries > 0) {
        the$skipped <- FALSE
        for (video_url in video_urls) {
          h <- curl::handle_setopt(
            curl::new_handle(),
            cookie = cookies,
            referer = "https://www.tiktok.com/"
          )
          f <- try(
            curl::curl_download(
              video_url,
              video_fn,
              quiet = TRUE,
              handle = h
            ),
            silent = TRUE
          )
          if (!methods::is(f, "try-error")) break
        }

        max_tries <- max_tries - 1
        if (methods::is(f, "try-error") && max_tries > 0) {
          cli::cli_alert_warning(
            "Download failed, retrying after 10 seconds. {max_tries} left."
          )
          # if this fails, the download links have likely expired, so better
          # get new ones
          new_dat <- get_video(
            url = video_dat$video_url,
            video_id = video_dat$video_id,
            overwrite = TRUE,
            cache_dir = NULL,
            max_tries = 1,
            cookies = NULL,
            verbose = FALSE
          )
          video_urls <- c(new_dat$download_url, attr(new_dat, "fallback_url"))
          Sys.sleep(10)
        }
      }
    } else if (file.exists(video_fn)) {
      f <- video_fn
      the$skipped <- TRUE
    }
  } else {
    cli::cli_warn("No valid video URL found for download.")
  }
  return(f)
}


#' Get json string from a TikTok URL using the hidden API
#'
#' @description \ifelse{html}{\figure{api-unofficial.svg}{options:
#'   alt='[Works on: Unofficial API]'}}{\strong{[Works on: Unofficial API]}}
#'
#'   Use this function in case you want to check the full data for a given
#'   TikTok video or account. In tt_videos, only an opinionated selection of
#'   data is included in the final object. If you want some different
#'   information, you can use this function.
#'
#' @param url a URL to a TikTok video or account
#'
#' @inheritParams tt_videos_hidden
#' @return a json string containing post or account data.
#' @export
tt_request_hidden <- function(url, max_tries = 5L, cookiefile = NULL) {
  if (!is.null(cookiefile)) {
    cookiemonster::add_cookies(cookiefile)
  }
  # auth not neccesary at the moment, here to check if cookiemonster is set up
  auth_check(research = FALSE, hidden = TRUE, silent = TRUE, fail = TRUE)
  cookies <- cookiemonster::get_cookies("^(www.)*tiktok.com", as = "string")
  if (nchar(cookies) <= 1L) {
    cli::cli_alert_danger(
      "No TikTok cookies found. This will likely fail. See {.help auth_check}."
    )
  }

  req <- httr2::request(url) |>
    httr2::req_headers(
      "Accept-Encoding" = "gzip, deflate, sdch",
      "Accept-Language" = "en-US,en;q=0.8",
      "Upgrade-Insecure-Requests" = "1",
      "User-Agent" = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/56.0.2924.87 Safari/537.36",
      "Accept" = "text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8",
      "Cache-Control" = "max-age=0",
      "Connection" = "keep-alive"
    ) |>
    httr2::req_options(cookie = cookies) |>
    httr2::req_retry(max_tries = max_tries) |>
    httr2::req_timeout(seconds = 60L) |>
    httr2::req_error(is_error = function(x) FALSE)

  res <- httr2::req_perform(req)
  status <- httr2::resp_status(res)
  if (status >= 400) {
    cli::cli_warn(
      "Retrieving {url} resulted in html status {status}, the row will contain NAs."
    )
    out <- paste0(
      '{"__DEFAULT_SCOPE__":{"webapp.video-detail":{"statusCode":"',
      status,
      '","statusMsg":"html_error"}}}'
    )
  } else {
    out <- res |>
      httr2::resp_body_html() |>
      rvest::html_node("#SIGI_STATE,#__UNIVERSAL_DATA_FOR_REHYDRATION__") |>
      rvest::html_text()
  }

  if (isFALSE(nchar(out) > 10)) {
    stop("no json found")
  }

  attr(out, "url_full") <- res$url
  attr(out, "html_status") <- status
  attr(out, "set-cookies") <- httr2::resp_headers(res)[["set-cookie"]]
  return(out)
}


#' Search videos
#'
#' @description \ifelse{html}{\figure{api-unofficial.svg}{options: alt='[Works
#'   on: Unofficial API]'}}{\strong{[Works on: Unofficial API]}}
#'
#'   This is the version of \link{tt_search} that explicitly uses the unofficial
#'   API. Use \link{tt_search_api} for the Research API version.
#'
#' @param query query as one string.
#' @param headless open the browser to show the scrolling.
#' @param ... Additional arguments to be passed to the
#'   \code{\link{tt_videos_hidden}} function.
#'
#' @inheritParams tt_user_videos_hidden
#'
#' @details The function will wait between scraping search results. Tiktok will
#'   prompt a login after 6-60 results if you are not logged in. With a logged
#'   in account, you will get more until you encounter a captcha. For more
#'   details see the unofficial-api vignette: \code{vignette("unofficial-api",
#'   package = "traktok")}
#'
#' @return a data.frame containing metadata searched posts or character vector
#'   of URLs.
#' @export
#'
#' @examples
#' \dontrun{
#' # search videos with hastag #rstats for default time
#' tt_search_hidden("#rstats")
#'
#' # search videos for 10 seconds
#' tt_search_hidden("#rstats", scroll = "10s")
#' tt_search_hidden("#rstats", scroll = 10)
#'
#' # search videos for 10 minutes
#' tt_search_hidden("#rstats", scroll = "10m")
#' tt_search_hidden("#rstats", scroll = "10mins")
#'
#' # search videos for 10 hours
#' tt_search_hidden("#rstats", scroll = "10h")
#' tt_search_hidden("#rstats", scroll = "10hours")
#'
#' # search videos until all are found
#' tt_search_hidden("#rstats", scroll = Inf)
#' # the functions runs until the end of all search results, which can take a
#' # long time. You can cancel the search and retrieve all collected results
#' # with last_query though!
#' last_query()
#' }
tt_search_hidden <- function(
  query,
  solve_captchas = FALSE,
  timeout = 5L,
  scroll = "5m",
  return_urls = FALSE,
  save_video = FALSE,
  verbose = interactive(),
  headless = TRUE,
  ...
) {
  if (
    !isTRUE(auth_check(
      research = FALSE,
      hidden = TRUE,
      silent = TRUE,
      fail = TRUE
    ))
  ) {
    cli::cli_abort(
      "This function needs authentication. See {.help auth_hidden}."
    )
  }
  cookies <- live_cookies()

  search_url <- httr2::request("https://www.tiktok.com/search") |>
    httr2::req_url_query(q = query) |>
    purrr::pluck("url")
  if (verbose) {
    cli::cli_progress_step("Opening {.url {search_url}} at {Sys.time()}")
  }
  # reset captcha warning
  the$captcha <- NULL
  sess <- live_open(search_url, cookies = cookies)
  if (!headless) {
    sess$view()
  }
  wait_for_posts(sess, timeout = 3 * timeout)
  # start counting after the results are shown
  max_time <- scroll2timestamp(scroll)
  #scroll as far as possible
  last_y <- -1
  wait <- 0
  if (verbose) {
    cli::cli_progress_bar(
      format = "{cli::pb_spin} Scrolling down ({last_y}px scrolled; waiting {round(wait, 1)} s)",
      clear = FALSE
    )
  }

  solve_captcha(sess, solve = solve_captchas)
  n_stalled <- 0L
  # the$captcha is only TRUE while an unsolved captcha blocks the page
  while (!isTRUE(the$captcha)) {
    last_y <- sess$get_scroll_position()$y
    sess$scroll_to(top = 10^5)
    wait <- timeout * stats::runif(1, 1, 3)
    if (verbose) {
      cli::cli_progress_update(force = TRUE)
    }
    Sys.sleep(wait)
    sess$scroll_to(top = 10^5)
    # check after waiting, as captchas appear with a delay
    captcha <- captcha_shown(sess)
    solve_captcha(sess, solve = solve_captchas)
    the$videos <- extract_urls_sess(sess)
    # stop at the bottom of the page: when scrolling twice in a row did not move
    # the page (TikTok sometimes undoes the first scroll), unless a (solved)
    # captcha stopped TikTok from loading more results
    stalled <- !captcha && sess$get_scroll_position()$y <= last_y
    n_stalled <- if (stalled) n_stalled + 1L else 0L
    if (Sys.time() >= max_time || n_stalled >= 2L) {
      break
    }
  }
  if (verbose) {
    cli::cli_progress_step("Collecting discovered URLs")
  }
  urls <- extract_urls_sess(sess)
  if (return_urls) {
    return(urls)
  }
  if (verbose) {
    cli::cli_progress_step("Collecting post data from {length(urls)} URLs")
  }
  tt_videos_hidden(urls, save_video = save_video, verbose = verbose, ...)
}


#' Get infos about a user from the hidden API
#'
#' @description \ifelse{html}{\figure{api-unofficial.svg}{options:
#'   alt='[Works on: Unofficial API]'}}{\strong{[Works on: Unofficial API]}}
#'
#' Access the publicly available information about a user.
#'
#' @param username A URL to a video or username.
#' @param parse Whether to parse the data into a data.frame (set to FALSE to get
#'   the full list).
#'
#' @return A data.frame or list of user info.
#' @export
#'
#' @examples
#' \dontrun{
#' df <- tt_user_info_hidden("https://www.tiktok.com/@fpoe_at")
#' }
tt_user_info_hidden <- function(username, parse = TRUE) {
  rlang::check_installed(
    "rvest",
    reason = "to use this function",
    version = "1.0.4"
  )

  if (!grepl("^http[s]*://", username)) {
    username <- paste0("https://www.tiktok.com/@", username)
  }

  if (!grepl("^http[s]*://[www.]*tiktok\\.com/@.+", username)) {
    cli::cli_abort(
      "The provided username does not resolve to a TikTok account URL: {username}"
    )
  }

  sess <- rvest::read_html_live(username)

  json <- sess |>
    rvest::html_element("#__UNIVERSAL_DATA_FOR_REHYDRATION__") |>
    rvest::html_text()

  if (!is.na(json)) {
    user_data <- json |>
      jsonlite::fromJSON()
  } else {
    cli::cli_alert_warning("Could not retrieve data for user")
    user_data <- list()
  }

  if (parse) {
    return(parse_user(user_data))
  } else {
    return(user_data)
  }
}


#' @title Get followers and following of a user from the hidden API
#'
#' @description \ifelse{html}{\figure{api-unofficial.svg}{options: alt='[Works on:
#'   Unofficial API]'}}{\strong{[Works on: Unofficial API]}}
#'
#'   Get up to 5,000 accounts who follow a user or accounts a user follows.
#'
#' @param secuid The secuid of a user. You can get it with
#'   \link{tt_user_info_hidden} by querying an account (see example).
#' @inheritParams tt_videos_hidden
#'
#' @return a data.frame of followers
#' @export
#'
#' @examples
#' \dontrun{
#' df <- tt_user_info_hidden("https://www.tiktok.com/@fpoe_at")
#' tt_get_follower_hidden(df$secUid)
#' }
tt_get_following_hidden <- function(
  secuid,
  sleep_pool = 1:10,
  max_tries = 5L,
  cookiefile = NULL,
  verbose = interactive()
) {
  if (!is.null(cookiefile)) {
    cookiemonster::add_cookies(cookiefile)
  }
  if (
    !isTRUE(auth_check(
      research = FALSE,
      hidden = TRUE,
      silent = TRUE,
      fail = TRUE
    ))
  ) {
    cli::cli_abort(
      "This function needs authentication. See {.help auth_hidden}."
    )
  }
  cookies <- cookiemonster::get_cookies("^(www.)*tiktok.com", as = "string")

  new_data <- list(minCursor = 0, total = Inf, hasMore = TRUE)
  follower_data <- list()

  while (isTRUE(new_data$hasMore)) {
    if (verbose) {
      cli::cli_progress_step(
        msg = ifelse(
          length(follower_data) == 0L,
          "Getting followers...",
          "Getting more followers..."
        ),
        msg_done = "Got {length(follower_data)} followers."
      )
    }
    resp <- httr2::request("https://www.tiktok.com/api/user/list/") |>
      httr2::req_url_query(
        count = "30",
        minCursor = new_data$minCursor,
        scene = "21",
        secUid = secuid,
      ) |>
      httr2::req_options(cookie = cookies) |>
      httr2::req_retry(max_tries = max_tries) |>
      httr2::req_perform()

    new_data <- try(httr2::resp_body_json(resp), silent = TRUE)
    if (methods::is(new_data, "try-error")) {
      new_data <- list(minCursor = 0, total = Inf, hasMore = TRUE)
    } else {
      follower_data <- c(
        follower_data,
        purrr::pluck(new_data, "userList", .default = list())
      )
    }
    if (isTRUE(new_data$hasMore)) wait(sleep_pool)
  }
  if (verbose) {
    cli::cli_progress_done()
  }

  if (verbose) {
    cli::cli_progress_step(
      msg = "Parsing results"
    )
  }
  return(parse_followers(follower_data))
}


#' @rdname tt_get_following_hidden
#' @export
tt_get_follower_hidden <- function(
  secuid,
  sleep_pool = 1:10,
  max_tries = 5L,
  cookiefile = NULL,
  verbose = interactive()
) {
  if (!is.null(cookiefile)) {
    cookiemonster::add_cookies(cookiefile)
  }
  if (
    !isTRUE(auth_check(
      research = FALSE,
      hidden = TRUE,
      silent = TRUE,
      fail = TRUE
    ))
  ) {
    cli::cli_abort(
      "This function needs authentication. See {.help auth_hidden}."
    )
  }
  cookies <- cookiemonster::get_cookies("^(www.)*tiktok.com", as = "string")

  new_data <- list(minCursor = 0, total = Inf, hasMore = TRUE)
  follower_data <- list()

  while (isTRUE(new_data$hasMore)) {
    if (verbose) {
      cli::cli_progress_step(
        msg = ifelse(
          length(follower_data) == 0L,
          "Getting followers...",
          "Getting more followers..."
        ),
        msg_done = "Got {length(follower_data)} followers."
      )
    }
    resp <- httr2::request("https://www.tiktok.com/api/user/list/") |>
      httr2::req_url_query(
        count = "30",
        minCursor = new_data$minCursor,
        scene = "67",
        secUid = secuid,
      ) |>
      httr2::req_options(cookie = cookies) |>
      httr2::req_retry(max_tries = max_tries) |>
      httr2::req_perform()

    new_data <- try(httr2::resp_body_json(resp), silent = TRUE)
    if (methods::is(new_data, "try-error")) {
      new_data <- list(minCursor = 0, total = Inf, hasMore = TRUE)
    } else {
      follower_data <- c(
        follower_data,
        purrr::pluck(new_data, "userList", .default = list())
      )
    }
    if (isTRUE(new_data$hasMore)) wait(sleep_pool)
  }
  if (verbose) {
    cli::cli_progress_done()
  }

  if (verbose) {
    cli::cli_progress_step(
      msg = "Parsing results"
    )
  }
  return(parse_followers(follower_data))
}


#' Get videos from a TikTok user's profile
#'
#' This function uses rvest to scrape a TikTok user's profile and retrieve any
#' hidden videos.
#' @description \ifelse{html}{\figure{api-unofficial.svg}{options: alt='[Works
#'   on: Unofficial API]'}}{\strong{[Works on: Unofficial API]}}
#'
#'   Get all videos posted by a TikTok user.
#'
#' @param username The username of the TikTok user whose hidden videos you want
#'   to retrieve.
#' @param solve_captchas open browser to solve appearing captchas manually.
#' @param return_urls return video URLs instead of downloading the vidoes.
#' @param save_video passed to \code{\link{tt_videos_hidden}} if `return_urls =
#'   FALSE`.
#' @param timeout time (in seconds) to wait between scrolling and solving
#'   captchas.
#' @param scroll how long to keep scrolling before returning results. Can be a
#'   numeric value of seconds or a string with seconds, minutes, hours or days
#'   (see examples).
#' @param verbose should the function print status updates to the screen?
#' @param ... Additional arguments to be passed to the
#'   \code{\link{tt_videos_hidden}} function.
#'
#' @return A list of video data or URLs, depending on the value of
#'   \code{return_urls}.
#'
#' @return a data.frame containing metadata of user posts or character vector of
#'   URLs.
#' @examples
#' \dontrun{
#' # Get hidden videos from the user "fpoe_at"
#' tt_user_videos_hidden("fpoe_at")
#' }
#' @export
tt_user_videos_hidden <- function(
  username,
  solve_captchas = FALSE,
  return_urls = FALSE,
  save_video = FALSE,
  timeout = 5L,
  scroll = "5m",
  verbose = interactive(),
  ...
) {
  check_live_setup(needs_auth = FALSE)

  if (!grepl("^http[s]*://", username)) {
    username <- paste0("https://www.tiktok.com/@", username)
  }

  if (!grepl("^http[s]*://[www.]*tiktok\\.com/@.+", username)) {
    cli::cli_abort(
      "The provided username does not resolve to a TikTok account URL: {username}"
    )
  }

  if (verbose) {
    cli::cli_progress_step("Opening {username}")
  }
  # reset captcha warning
  the$captcha <- NULL
  # logged in, TikTok shows the profile without a captcha (mostly), but the
  # function also works without
  sess <- live_open(username, cookies = live_cookies_optional())
  wait_for_posts(sess, timeout = 3 * timeout)
  solve_captcha(sess, solve = solve_captchas)
  # number of videos TikTok reports for the account, to compare with how many
  # can actually be found by scrolling
  video_count <- extract_video_count_sess(sess)
  urls <- extract_urls_sess(sess)
  found <- function() {
    if (is.na(video_count)) {
      paste(length(urls), "videos found")
    } else {
      paste0(length(urls), "/", video_count, " videos found")
    }
  }
  status <- found()
  #scroll as far as possible
  max_time <- scroll2timestamp(scroll)
  if (verbose) {
    cli::cli_progress_bar(
      format = "{cli::pb_spin} Scrolling down ({status})"
    )
  }
  n_stalled <- 0L
  # the$captcha is only TRUE while an unsolved captcha blocks the page
  while (!isTRUE(the$captcha)) {
    last_y <- sess$get_scroll_position()$y
    sess$scroll_to(top = 10^5)
    if (verbose) {
      cli::cli_progress_update()
    }
    Sys.sleep(timeout * stats::runif(1, 1, 3))
    # check after waiting, as captchas appear with a delay
    captcha <- captcha_shown(sess)
    solve_captcha(sess, solve = solve_captchas)
    # accumulate, in case the page drops videos that scrolled out of view
    urls <- union(urls, extract_urls_sess(sess))
    status <- found()
    # stop at the bottom of the page: when scrolling twice in a row did not move
    # the page (TikTok sometimes undoes the first scroll), unless a (solved)
    # captcha stopped TikTok from loading more videos
    stalled <- !captcha && sess$get_scroll_position()$y <= last_y
    n_stalled <- if (stalled) n_stalled + 1L else 0L
    if (
      Sys.time() >= max_time ||
        n_stalled >= 2L ||
        isTRUE(length(urls) >= video_count)
    ) {
      break
    }
  }
  timed_out <- Sys.time() >= max_time
  if (verbose) {
    cli::cli_progress_step("Collecting discovered URLs")
  }
  urls <- union(urls, extract_urls_sess(sess))
  if (verbose) {
    cli::cli_progress_done()
    if (is.na(video_count)) {
      cli::cli_alert_success("{length(urls)} URLs discovered")
    } else {
      cli::cli_alert_success(
        "{length(urls)} of {video_count} videos discovered"
      )
    }
    missing <- video_count - length(urls)
    if (isTRUE(missing > 0)) {
      cli::cli_alert_warning(
        "TikTok reports {video_count} videos for this account, but {missing} could not be found on the profile page."
      )
      if (isTRUE(the$captcha)) {
        cli::cli_alert_info(
          "A captcha blocked scrolling; set {.arg solve_captchas} to {.code TRUE} to solve it in the browser."
        )
      } else if (timed_out) {
        cli::cli_alert_info(
          "Scrolling stopped after the time set in {.arg scroll}; a longer time might find more."
        )
      } else {
        cli::cli_alert_info(
          "TikTok's count is often higher than what the profile shows, and it hides age-restricted videos from users whose age is not verified."
        )
      }
    }
  }
  if (return_urls) {
    return(urls)
  }
  if (verbose) {
    cli::cli_progress_step("Collecting post data from {length(urls)} URLs")
  }
  tt_videos_hidden(urls, save_video = save_video, verbose = verbose, ...)
}


#' Check if captcha is shown on screen and open the browser for the user to
#' solve it
#' @noRd
solve_captcha <- function(sess, solve) {
  if (!captcha_shown(sess)) {
    the$view <- NULL
    the$captcha <- NULL
    return(TRUE)
  }
  # display status once
  if (is.null(the$captcha)) {
    cli::cli_alert_info("Captcha discovered")
    the$captcha <- TRUE
  }
  if (!solve) {
    return(FALSE)
  }
  if (is.null(the$view)) {
    the$view <- sess$view()
  }
  while (captcha_shown(sess)) {
    Sys.sleep(1)
  }
  cli::cli_alert_success("Captcha solved, updating cookies")
  cookiemonster::add_cookies(session = sess)
  the$view <- NULL
  the$captcha <- NULL
  return(TRUE)
}


#' Check if a captcha is shown on screen
#' @noRd
captcha_shown <- function(sess) {
  length(rvest::html_element(
    sess,
    "#captcha-verify-image,.captcha-verify-container"
  )) >
    0L
}
