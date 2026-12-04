test_that("ee_save() writes Excel and CSV files and reports the path", {
  local_fixture(quiet = FALSE)
  p <- suppressMessages(ee_panel())
  xl <- file.path(tempdir(), "eefirms_test.xlsx")
  expect_message(path <- ee_save(p, xl), "Saved 9 rows to")
  expect_true(file.exists(xl))
  expect_identical(path, normalizePath(xl, "/"))
  csv <- file.path(tempdir(), "eefirms_test.csv")
  suppressMessages(ee_save(p, csv))
  bytes <- readBin(csv, "raw", 3)
  expect_identical(bytes, as.raw(c(0xef, 0xbb, 0xbf)))
  back <- utils::read.csv(csv, fileEncoding = "UTF-8-BOM", colClasses = c(reg_code = "character"))
  expect_equal(nrow(back), 9)
  expect_true("Õnne Pagar OÜ" %in% back$name)
  unlink(c(xl, csv))
})

test_that("ee_save() refuses tables too big for Excel and bad file names", {
  big <- data.frame(x = integer(1048576))
  expect_error(ee_save(big, file.path(tempdir(), "big.xlsx")), "Excel holds at most 1,048,575")
  expect_error(ee_save(big, file.path(tempdir(), "big.xlsx")), "save as .csv")
  expect_error(ee_save(mtcars, "data.sav"), "must end in .xlsx")
  expect_error(ee_save(mtcars), "Give a file name")
  expect_error(ee_save("firms", "a.xlsx"), "must be a table")
  expect_error(ee_save(mtcars, file.path(tempdir(), "no", "such", "folder", "a.csv")), "does not exist")
})

test_that("ee_variables() prints every row and returns the dictionary", {
  out <- capture.output(v <- ee_variables())
  expect_s3_class(v, "tbl_df")
  for (n in unique(v$name)) expect_true(any(grepl(n, out, fixed = TRUE)), label = n)
  expect_true(all(c("table", "name", "type", "unit", "label", "notes") %in% names(v)))
})

test_that("the bundled dictionary matches data-pipeline/variables.csv", {
  src <- test_path("..", "..", "data-pipeline", "variables.csv")
  skip_if_not(file.exists(src), "data-pipeline not available (installed package)")
  a <- utils::read.csv(src, colClasses = "character", na.strings = "")
  b <- utils::read.csv(system.file("extdata", "variables.csv", package = "eefirms"),
                       colClasses = "character", na.strings = "")
  expect_identical(a, b)
})

test_that("ee_cite() gives the data version, archive start, sources and pinning hint", {
  local_fixture()
  out <- capture.output(txt <- ee_cite())
  expect_match(txt, "data version 2026-01-05")
  expect_match(txt, "10 April 2025")
  expect_match(txt, "CC BY 4.0")
  expect_match(txt, "Tax and Customs Board")
  expect_match(txt, "options(eefirms.version = \"2026-01-05\")", fixed = TRUE)
  expect_true(length(out) > 5)
})
