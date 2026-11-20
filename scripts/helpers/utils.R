# Converts dates like "27.10.2026" into an ISO 8601 timestamp with
# time zone, e.g. "2026-10-27T00:00:00+01:00" (for timestamptz columns).
to_iso_timestamp <- function(x, format = "%d.%m.%Y", tz = "Europe/Berlin") {
  time <- as.POSIXct(x, format = format, tz = tz)
  if (any(is.na(time) & !is.na(x))) {
    stop("to_iso_timestamp(): some values do not match the format ", format)
  }
  out <- format(time, "%Y-%m-%dT%H:%M:%S%z")
  sub("([+-]\\d{2})(\\d{2})$", "\\1:\\2", out)
}