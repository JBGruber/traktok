the <- new.env()

# base function for extracting regex
#' @noRd
extract_regex <- function(str, pattern) {
  regmatches(
    str,
    regexpr(pattern, str, perl = TRUE)
  )
}


# check if selected directory exists
#' @noRd
check_dir <- function(dir, name) {
  if (!is.null(dir)) {
    if (!dir.exists(dir)) {
      msg <- paste0("The selected `", name, "` directory does not exist.")
      if (utils::askYesNo(paste(msg, "Do you want to create it?"))) {
        dir.create(dir, showWarnings = FALSE)
      } else {
        stop(msg)
      }
    }
  }
}


#' @noRd
check_live_setup <- function(needs_auth = TRUE) {
  if (interactive()) {
    rlang::check_installed(
      "rvest",
      reason = "to use this function",
      version = "1.0.4"
    )
    rlang::check_installed(
      "cookiemonster",
      reason = "to use this function",
      version = "0.0.4"
    )
  } else {
    out <- rlang::is_installed(
      "rvest",
      version = "1.0.4"
    )
    if (needs_auth) {
      out <- out +
        rlang::is_installed(
          "cookiemonster",
          version = "0.0.4"
        )
    }
    return(out)
  }
}


#' @noRd
wait <- function(sleep_pool, verbose = interactive()) {
  sleep <- stats::runif(1) * sample(sleep_pool, 1L)
  if (verbose) {
    cli::cli_progress_message(
      "\U23F2 waiting {round(sleep, 1)} seconds",
      current = FALSE
    )
  }
  Sys.sleep(sleep)
}


# vectorised safe pluck
#' @noRd
vpluck <- function(x, ..., val = "character") {
  dots <- list(...)
  switch(
    val,
    "character" = {
      def <- NA_character_
      val <- character(1)
    },
    "integer" = {
      def <- NA_integer_
      val <- integer(1)
    },
    "double" = {
      def <- NA_integer_
      val <- numeric(1)
    },
    "logical" = {
      def <- NA
      val <- logical(1)
    },
    "list" = {
      val <- list()
    }
  )
  if (!is.list(val)) {
    vapply(x, purrr::pluck, !!!dots, .default = def, FUN.VALUE = val)
  } else {
    purrr::map(x, purrr::pluck, !!!dots)
  }
}


# safe pluck
#' @noRd
spluck <- function(.x, ...) {
  purrr::pluck(.x, ..., .default = NA)
}

# safe pluck of a text field: NA_character_ if missing, so that rows with and
# without the field can be combined
#' @noRd
spluck_chr <- function(.x, ...) {
  as.character(spluck(.x, ...))
}


# makes sure list can be turned into tibble
#' @noRd
as_tibble_onerow <- function(l, ...) {
  l <- purrr::map(l, \(x) if (length(x) != 1) list(x) else x)
  tibble::as_tibble_row(l, ...)
}


# checks if object has a data or time class already
#' @noRd
is_datetime <- function(x) {
  methods::is(x, "POSIXct") +
    methods::is(x, "POSIXlt") +
    methods::is(x, "Date") >
    0
}


# converts TikTok timestamp to datetime
#' @noRd
as_datetime <- function(x) {
  # TikTok returns 0 for missing
  if (all(x > 0)) {
    as.POSIXct(x, origin = "1970-01-01")
  } else {
    NA
  }
}


# turns video ids into video URLs
#' @noRd
id2url <- function(x) {
  if (!is.character(x)) {
    cli::cli_abort("You need to supply a character vector of video URLs or IDs")
  }
  x[!grepl("\\D", x)] <- paste0(
    "https://www.tiktok.com/@/video/",
    x[!grepl("\\D", x)]
  )
  return(x)
}


# base R function to get clean column names
#' @noRd
clean_names <- function(x) {
  tolower(gsub(
    pattern = "(?<=.)([A-Z])",
    replacement = "_\\L\\1",
    x = x,
    perl = TRUE
  ))
}


# extract video and photo URLs from a session (might be slow but probably pretty
# robust)
#' @noRd
extract_urls_sess <- function(sess) {
  # TODO: also extract slideshows
  rvest::html_elements(
    sess,
    "[id*='grid-item-container'] a, [id*='column-item-video-container'] a"
  ) |>
    rvest::html_attr("href") |>
    unique() |>
    grep(pattern = "/video/|/photo/", x = _, value = TRUE)
}


# waits until a session shows posts or a captcha: TikTok renders both a few
# seconds after the page has loaded, so checking right away finds neither
#' @noRd
wait_for_posts <- function(sess, timeout) {
  deadline <- Sys.time() + timeout
  while (Sys.time() < deadline) {
    if (captcha_shown(sess) || length(extract_urls_sess(sess)) > 0L) {
      return(invisible(TRUE))
    }
    Sys.sleep(0.5)
  }
  invisible(FALSE)
}


# number of videos TikTok reports for the account opened in a session (NA if
# the page holds no user data)
#' @noRd
extract_video_count_sess <- function(sess) {
  json <- rvest::html_element(sess, "#__UNIVERSAL_DATA_FOR_REHYDRATION__") |>
    rvest::html_text()
  if (is.na(json)) {
    return(NA_integer_)
  }
  user_data <- tryCatch(jsonlite::fromJSON(json), error = function(e) list())
  count <- spluck(
    user_data,
    "__DEFAULT_SCOPE__",
    "webapp.user-detail",
    "userInfo",
    "stats",
    "videoCount"
  )
  suppressWarnings(as.integer(count[1]))
}


# converts a scroll time to a timestamp now + scroll time
#' @noRd
scroll2timestamp <- function(scroll) {
  if (is.numeric(scroll)) {
    return(Sys.time() + scroll)
  }
  value <- as.numeric(extract_regex(scroll, "^[0-9.]+"))
  unit <- extract_regex(scroll, "[A-z]+$")
  seconds <- switch(
    tolower(unit),
    "s" = value,
    "sec" = value,
    "secs" = value,
    "second" = value,
    "seconds" = value,
    "m" = value * 60,
    "min" = value * 60,
    "mins" = value * 60,
    "minute" = value * 60,
    "minutes" = value * 60,
    "h" = value * 3600,
    "hr" = value * 3600,
    "hrs" = value * 3600,
    "hour" = value * 3600,
    "hours" = value * 3600,
    "d" = value * 86400,
    "day" = value * 86400,
    "days" = value * 86400,
    cli::cli_abort(
      "Invalid unit. Use 's' (seconds), 'm' (minutes), 'h' (hours), or 'd' (days)"
    )
  )
  Sys.time() + seconds
}


# converts user input (Date, POSIXt, "YYYYMMDD" or ISO string) to a Date
#' @noRd
as_api_date <- function(x, arg = "start_date") {
  if (inherits(x, "Date")) {
    out <- x
  } else if (inherits(x, "POSIXt")) {
    # the API works in UTC
    out <- as.Date(x, tz = "UTC")
  } else if (is.character(x) && grepl("^\\d{8}$", x)) {
    out <- as.Date(x, format = "%Y%m%d")
  } else if (is.character(x)) {
    out <- tryCatch(as.Date(x), error = function(e) NA)
  } else {
    out <- NA
  }
  if (length(out) != 1L || is.na(out)) {
    cli::cli_abort(
      "{.code {arg}} needs to be a valid date or a string like, e.g., \"20210102\""
    )
  }
  return(out)
}


# splits a date range into consecutive windows of at most `max_days` days, as
# the research API only accepts a start and end date up to 30 days apart
#' @noRd
date_windows <- function(start_date, end_date, max_days = 30L) {
  from <- as_api_date(start_date, "start_date")
  to <- as_api_date(end_date, "end_date")
  if (from > to) {
    cli::cli_abort("{.code start_date} must not be after {.code end_date}")
  }
  starts <- seq.Date(from = from, to = to, by = paste(max_days + 1L, "day"))
  ends <- pmin(starts + max_days, to)
  list(from = starts, to = ends)
}


# attaches the information needed to resume a search to a result object
#' @noRd
add_search_attrs <- function(x) {
  attr(x, "search_id") <- the$search_id
  attr(x, "cursor") <- the$cursor
  attr(x, "start_date") <- the$start_date
  attr(x, "end_date") <- the$end_date
  return(x)
}


# prepares the stored TikTok cookies for a chromote/rvest live session
#' @noRd
live_cookies <- function() {
  cookies <- cookiemonster::get_cookies("^(www.)*tiktok.com", as = "list")
  lapply(cookies, function(el) {
    # add leading . where it's missing
    el$domain <- sub("^tiktok.com$", ".tiktok.com", el$domain)
    # cookiemonster stores flags as 0/1, Chrome insists on booleans
    el$secure <- as.logical(el$secure)
    el$httpOnly <- as.logical(el$httpOnly)
    return(el)
  })
}


# opens an empty live session with cookies set, ready to navigate
#' @noRd
live_session <- function(cookies = NULL) {
  rlang::check_installed("chromote", reason = "to use this function")
  sess <- rvest::read_html_live("about:blank")
  if (length(cookies)) {
    sess$session$Network$setCookies(cookies = cookies)
  }
  # rvest sets an outdated user agent, which makes TikTok refuse to serve some
  # data. Use the real one of the browser, minus the headless marker
  ua <- sess$session$Browser$getVersion()$userAgent
  sess$session$Network$setUserAgentOverride(
    userAgent = sub("HeadlessChrome", "Chrome", ua, fixed = TRUE)
  )
  return(sess)
}


# opens a URL in a live session (see live_session) and waits until it is loaded
#' @noRd
live_open <- function(url, cookies = NULL, timeout = 30) {
  sess <- live_session(cookies = cookies)
  loaded <- sess$session$Page$loadEventFired(wait_ = FALSE, timeout_ = timeout)
  sess$session$Page$navigate(url, wait_ = FALSE)
  # continue on timeout, the page might still be usable
  try(sess$session$wait_for(loaded), silent = TRUE)
  return(sess)
}


# authentication cookies for live sessions, or NULL if there are none (for
# functions that also work without logging in)
#' @noRd
live_cookies_optional <- function() {
  if (!rlang::is_installed("cookiemonster")) {
    return(NULL)
  }
  auth <- suppressWarnings(
    auth_check(research = FALSE, hidden = TRUE, silent = TRUE)
  )
  if (isTRUE(auth["hidden"])) live_cookies() else NULL
}


# downloads files unless they exist already, returns paths of existing files
#' @noRd
download_files <- function(urls, fns, overwrite = FALSE) {
  purrr::walk2(urls, fns, function(u, f) {
    if (overwrite || !file.exists(f)) {
      res <- try(curl::curl_download(u, f, quiet = TRUE), silent = TRUE)
      if (methods::is(res, "try-error")) {
        cli::cli_warn("Download of {.url {u}} failed.")
      }
    }
  })
  fns[file.exists(fns)]
}
