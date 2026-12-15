test_that("ee_details() without a type lists the tables, offline", {
  out <- capture.output(m <- ee_details())
  expect_true(any(grepl("\"exports\"", out, fixed = TRUE)))
  expect_true(any(grepl("?ee_join", out, fixed = TRUE)))
  expect_identical(m$type, c("taxes", "exports", "activities", "owners", "events", "pledges"))
})

test_that("ee_details() returns each table with the dictionary's columns", {
  local_fixture()
  for (t in c("taxes", "exports", "activities", "owners", "events", "pledges")) {
    x <- ee_details(t)
    expect_s3_class(x, "tbl_df")
    expect_identical(names(x), ee_variables_names(t), label = t)
  }
  expect_identical(ee_details("exports"), ee_exports())
  expect_identical(ee_details("taxes", years = 2023), ee_taxes(years = 2023))
  expect_identical(ee_details(" Exports "), ee_exports())
})

test_that("ee_details() filters years and explains wrong input", {
  local_fixture()
  expect_true(all(ee_details("exports", years = 2023)$year == 2023L))
  ev <- ee_details("events")
  ev23 <- ee_details("events", years = 2023)
  expect_identical(ev23$date, ev$date[format(ev$date, "%Y") == "2023" & !is.na(ev$date)])
  expect_error(ee_details("export"), "no detail table \"export\"")
  expect_error(ee_details("export"), "\"exports\", \"activities\"")
  expect_error(ee_details(2), "one name in quotes")
  expect_error(ee_details("owners", years = 2024), "shows the register today")
  expect_error(ee_details("exports", years = 2019), "Available years: 2022-2023")
  expect_error(ee_details("events", years = "2024"), "whole numbers")
})
