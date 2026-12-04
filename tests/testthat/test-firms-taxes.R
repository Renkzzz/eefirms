test_that("ee_firms() returns all companies ever seen", {
  local_fixture()
  f <- ee_firms()
  expect_s3_class(f, "tbl_df")
  expect_equal(nrow(f), 6)
  expect_identical(f$reg_code, sort(f$reg_code))
  expect_false(f$in_register[f$reg_code == "10000003"])
})

test_that("ee_firms() search ignores case and Estonian letters", {
  local_fixture()
  expect_identical(ee_firms("onne")$reg_code, "10000001")
  expect_identical(ee_firms("ÕNNE pagar")$reg_code, "10000001")
  expect_identical(ee_firms("parnu")$reg_code, "10000006")
  expect_identical(ee_firms("1000000")$reg_code, c("10000001", "10000002", "10000003", "10000005", "10000006"))
  expect_identical(ee_firms(80000004)$reg_code, "80000004")
})

test_that("ee_firms() with no match returns an empty table and says so", {
  local_fixture(quiet = FALSE)
  suppressMessages(ee_firms())
  expect_message(x <- ee_firms("nothing like this"), "No company matches")
  expect_equal(nrow(x), 0)
  expect_error(ee_firms(c("a", "b")), "one name or registry code")
})

test_that("ee_taxes() returns sorted firm-quarter data", {
  local_fixture()
  t <- ee_taxes()
  expect_s3_class(t, "tbl_df")
  expect_equal(nrow(t), 12)
  expect_identical(t[order(t$reg_code, t$year, t$quarter), ], t)
  expect_identical(names(t), read_dictionary()$name[read_dictionary()$table == "taxes"])
  expect_true(is.na(t$tax_employees[12]))
  expect_error(ee_taxes(2019), "There are no tax data for 2019. Available years: 2023.")
})
