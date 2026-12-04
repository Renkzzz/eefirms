test_that("ee_panel() returns business companies as a sorted tibble", {
  local_fixture()
  p <- ee_panel()
  expect_s3_class(p, "tbl_df")
  expect_true(all(p$business))
  expect_false("80000004" %in% p$reg_code)
  expect_equal(nrow(p), 9)
  expect_identical(p[order(p$reg_code, p$year), ], p)
  expect_false(anyDuplicated(p[c("reg_code", "year")]) > 0)
})

test_that("columns match the data dictionary and have the right types", {
  local_fixture()
  p <- ee_panel()
  v <- read_dictionary()
  expect_identical(names(p), v$name[v$table == "panel"])
  expect_type(p$reg_code, "character")
  expect_type(p$sector, "character")
  expect_type(p$year, "integer")
  expect_s3_class(p$founded, "Date")
  expect_false(any(vapply(p, is.factor, TRUE)))
  expect_identical(p$name[p$reg_code == "10000001"][1], "Õnne Pagar OÜ")
})

test_that("years, sector and all_entities filter the panel", {
  local_fixture()
  expect_equal(unique(ee_panel(years = 2023)$year), 2023L)
  expect_equal(sort(unique(ee_panel(sector = "c")$reg_code)), c("10000001", "10000006"))
  expect_equal(nrow(ee_panel(years = 2022, sector = c("C", "F"))), 3)
  all <- ee_panel(all_entities = TRUE)
  expect_true("80000004" %in% all$reg_code)
  expect_equal(nrow(all), 11)
})

test_that("closed companies stay in the panel", {
  local_fixture()
  p <- ee_panel()
  closed <- p[p$reg_code == "10000003", ]
  expect_false(closed$in_register)
  expect_equal(closed$exit_year, 2025L)
  early <- p[p$reg_code == "10000005", ]
  expect_true(all(is.na(early$exit_year)))
})

test_that("bad input gives plain-English errors", {
  local_fixture()
  expect_error(ee_panel(years = 2018), "Available years: 2022-2023")
  expect_error(ee_panel(years = "2022"), "whole numbers")
  expect_error(ee_panel(sector = "Z"), "Unknown sector \"Z\"")
  expect_error(ee_panel(sector = "Z"), "C  Manufacturing")
  expect_error(ee_panel(all_entities = "yes"), "TRUE or FALSE")
})

test_that("the first download prints one line, later calls are silent", {
  local_fixture(quiet = FALSE)
  msgs <- character()
  withCallingHandlers(ee_panel(), message = function(m) {
    msgs <<- c(msgs, conditionMessage(m))
    invokeRestart("muffleMessage")
  })
  expect_equal(sum(grepl("Downloading .* This happens only once", msgs)), 1)
  expect_equal(sum(grepl("survivorship", msgs)), 1)
  expect_silent(ee_panel())
  new_session()
  expect_message(ee_panel(), "survivorship")
  expect_no_message(ee_panel(), message = "Downloading")
})

test_that("options(eefirms.quiet = TRUE) silences all messages", {
  local_fixture(quiet = TRUE)
  expect_silent(ee_panel())
})
