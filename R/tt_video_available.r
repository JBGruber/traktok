library(httr2)
library(stringi)
req <- request("https://www.tiktok.com/@o_opssss/video/770664486833178550")
resp <- req_perform(req)


tt_video_available <- function(video_url) {
  reqs <- purrr::map(video_url, httr2::request)
  resps <- httr2::req_perform_parallel(
    reqs,
    max_active = 100L,
    on_error = "continue"
  )
  resps_successes(resps) |>
    purrr::map(tt_video_parse_available) |>
    dplyr::bind_rows()
}

tt_video_parse_available <- function(resp) {
  if (httr2::resp_status(resp) != 200L) {
    return(NA_character_)
  }
  status <- resp_body_string(resp) |>
    stringi::stri_extract_all(
      regex = '(?<=<script id="__UNIVERSAL_DATA_FOR_REHYDRATION__" type="application/json">).+?(?=</script>)'
    ) |>
    unlist() |>
    jsonlite::fromJSON(simplifyVector = FALSE) |>
    purrr::pluck(
      "__DEFAULT_SCOPE__",
      "webapp.video-detail"
    )
  tibble::tibble(
    video_url = resp_url(resp),
    status_code = as.character(purrr::pluck(
      status,
      "statusCode",
      .default = NA
    )),
    status_message = as.character(purrr::pluck(
      status,
      "statusMsg",
      .default = NA
    ))
  )
}
