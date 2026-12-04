test_that("files are cached per data version and verified", {
  srv <- local_fixture()
  ee_panel()
  dir <- file.path(srv, "cache", "2026-01-05")
  expect_true(all(file.exists(file.path(dir, c("manifest.csv", "panel_2022.rds", "panel_2022.rds.md5")))))
  marker <- readLines(file.path(dir, "panel_2022.rds.md5"))
  m <- utils::read.csv(file.path(srv, "latest.csv"), colClasses = "character")
  expect_identical(marker[1], m$md5[m$file == "panel_2022.rds"])
})

test_that("the manifest is checked at most once per session", {
  srv <- local_fixture()
  ee_panel()
  file.remove(file.path(srv, "latest.csv"))
  expect_no_error(ee_panel(years = 2022))
})

test_that("with a cache and no internet, saved data are used with a short message", {
  srv <- local_fixture(quiet = FALSE)
  suppressMessages(ee_panel())
  new_session()
  go_offline(srv)
  .ee$note_shown <- TRUE
  expect_message(p <- ee_panel(), "No internet connection. Using your saved data")
  expect_equal(nrow(p), 9)
})

test_that("with no cache and no internet, the error says what to do", {
  srv <- local_fixture()
  go_offline(srv)
  expect_error(ee_panel(), "Check your internet connection")
  expect_error(ee_panel(), "no data are saved on this computer yet")
})

test_that("a damaged cached file is downloaded again", {
  srv <- local_fixture()
  p1 <- ee_panel()
  f <- file.path(srv, "cache", "2026-01-05", "panel_2023.rds")
  writeBin(as.raw(1:10), f)
  new_session()
  expect_identical(ee_panel(), p1)
})

test_that("a file whose md5 does not match the manifest is rejected", {
  srv <- local_fixture()
  m <- utils::read.csv(file.path(srv, "latest.csv"), colClasses = "character", na.strings = "")
  m$md5[m$file == "panel_2023.rds"] <- "00000000000000000000000000000000"
  utils::write.csv(m, file.path(srv, "latest.csv"), row.names = FALSE, na = "")
  expect_error(ee_panel(), "damaged")
  expect_false(file.exists(file.path(srv, "cache", "2026-01-05", "panel_2023.rds")))
})

test_that("a missing file on the server gives a plain-English error", {
  srv <- local_fixture()
  m <- utils::read.csv(file.path(srv, "latest.csv"), colClasses = "character", na.strings = "")
  m$url[m$file == "panel_2023.rds"] <- file_url(file.path(srv, "gone.rds"))
  utils::write.csv(m, file.path(srv, "latest.csv"), row.names = FALSE, na = "")
  expect_error(ee_panel(), "Check your internet connection")
})

test_that("options(eefirms.version) loads an older data version", {
  srv <- local_fixture()
  new <- ee_panel(years = 2022)
  options(eefirms.version = "2025-12-05")
  old <- ee_panel(years = 2022)
  expect_equal(old$revenue, new$revenue / 2)
  expect_true(dir.exists(file.path(srv, "cache", "2025-12-05")))
  expect_error(ee_taxes(), "(2025-12-05) has no tax data", fixed = TRUE)
  options(eefirms.version = NULL)
  expect_equal(ee_panel(years = 2022)$revenue, new$revenue)
})

test_that("a pinned version works offline once cached", {
  srv <- local_fixture()
  options(eefirms.version = "2025-12-05")
  a <- ee_panel()
  new_session()
  go_offline(srv)
  expect_identical(ee_panel(), a)
})

test_that("bad pinned versions give clear errors", {
  local_fixture()
  options(eefirms.version = "December 2025")
  expect_error(ee_panel(), "must be a date in quotes")
  options(eefirms.version = "2020-01-01")
  expect_error(ee_panel(), "Could not get data version 2020-01-01")
})

test_that("unchanged files are reused from an older cached version", {
  srv <- local_fixture()
  ee_firms()
  # Pretend a new data version appears whose firms file is identical.
  m <- utils::read.csv(file.path(srv, "latest.csv"), colClasses = "character", na.strings = "")
  m$data_version <- "2026-02-05"
  m$url <- file_url(file.path(srv, "nowhere.rds"))
  utils::write.csv(m, file.path(srv, "latest.csv"), row.names = FALSE, na = "")
  new_session()
  expect_equal(nrow(ee_firms()), 6)
  expect_true(file.exists(file.path(srv, "cache", "2026-02-05", "firms.rds")))
})
