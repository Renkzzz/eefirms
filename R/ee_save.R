#' Save a table to Excel or CSV
#'
#' Saves any table, for example the result of [ee_panel()], as an Excel file
#' (`.xlsx`) or a CSV file (`.csv`). The file type follows the ending of the
#' file name. R tells you the full path of the saved file.
#'
#' Excel holds at most 1,048,575 rows. For bigger tables, choose fewer years
#' or one sector, or save as `.csv`.
#'
#' @param data The table to save.
#' @param file File name ending in `.xlsx` or `.csv`, for example
#'   `"my_data.xlsx"`. Without a folder, the file goes to your working
#'   directory (see `getwd()`).
#' @return The full path of the file, invisibly.
#' @export
#' @examples
#' ee_save(data.frame(x = 1:3), file.path(tempdir(), "example.xlsx"))
ee_save <- function(data, file) {
  if (missing(data) || !is.data.frame(data)) {
    abort("The first argument must be a table, for example ee_save(firms, \"my_data.xlsx\").")
  }
  if (missing(file) || !is.character(file) || length(file) != 1 || is.na(file) || !nzchar(file)) {
    abort("Give a file name in quotes, for example ee_save(firms, \"my_data.xlsx\").")
  }
  ext <- tolower(tools::file_ext(file))
  if (!ext %in% c("xlsx", "csv")) {
    abort("The file name must end in .xlsx (Excel) or .csv, for example \"my_data.xlsx\".")
  }
  if (!dir.exists(dirname(file))) {
    abort("The folder ", normalizePath(dirname(file), "/", mustWork = FALSE), " does not exist.")
  }
  max_rows <- 1048575
  if (ext == "xlsx" && nrow(data) > max_rows) {
    abort("This table has ", format(nrow(data), big.mark = ","), " rows, but Excel holds at most ",
          "1,048,575. Choose fewer years (years = 2022:2024), one sector (sector = \"C\") ",
          "or save as .csv instead.")
  }
  if (nrow(data) > 200000) say("Saving ", format(nrow(data), big.mark = ","), " rows. This can take a minute.")
  ok <- tryCatch({
    if (ext == "xlsx") writexl::write_xlsx(as.data.frame(data), file) else write_csv_utf8(data, file)
    TRUE
  }, error = function(e) conditionMessage(e))
  path <- normalizePath(file, "/", mustWork = FALSE)
  if (!isTRUE(ok)) abort("Could not save ", path, ". If the file is open in Excel, close it and try again.", details(ok))
  say("Saved ", format(nrow(data), big.mark = ","), " rows to ", path)
  invisible(path)
}

# CSV in UTF-8 with a byte-order mark, so Excel shows Estonian letters correctly.
write_csv_utf8 <- function(data, file) {
  con <- file(file, open = "wb")
  on.exit(close(con))
  writeBin(as.raw(c(0xef, 0xbb, 0xbf)), con)
  data <- as.data.frame(data)
  for (j in which(vapply(data, is.character, TRUE))) data[[j]] <- enc2utf8(data[[j]])
  utils::write.csv(data, con, row.names = FALSE, na = "", fileEncoding = "")
}
