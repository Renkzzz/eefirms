contacts_fixture <- function(name = "register.json.zip") test_path("fixtures", "contacts", name)

test_that("parse_contacts() reads today's contacts, one row per company, without sole proprietors", {
  old <- options(eefirms.quiet = TRUE)
  on.exit(options(old))
  for (f in c("register.json", "register.json.zip")) {
    x <- parse_contacts(contacts_fixture(f))
    expect_s3_class(x, "tbl_df")
    expect_identical(names(x), ee_variables_names("contacts"))
    expect_identical(x$reg_code, c("10000001", "10000003", "80000004"))
    expect_identical(x$name[1], "Õnne Pagar OÜ")
    expect_identical(x$name[3], "MTÜ \"Kodu\" ä\\")
    expect_identical(x$email, c("info@onnepagar.example", NA, "kodu@example.org; juhatus@example.org"))
    expect_identical(x$mobile, c("+372 5000 0001", NA, NA))
    expect_identical(x$phone, c(NA, NA, "600 0000"))
    expect_identical(x$website, c("www.onnepagar.example", NA, NA))
    expect_identical(x$legal_form, c("OÜ", "AS", "MTÜ"))
  }
})

test_that("reading shows its progress on one line, up to 100%", {
  old <- options(eefirms.quiet = FALSE)
  on.exit(options(old))
  msgs <- character()
  withCallingHandlers(parse_contacts(contacts_fixture()), message = function(m) {
    msgs <<- c(msgs, conditionMessage(m))
    invokeRestart("muffleMessage")
  })
  expect_identical(paste(msgs, collapse = ""), "Reading: 10% 20% 30% 40% 50% 60% 70% 80% 90% 100%\n")
})

test_that("the block reader gives the same result whatever the block size", {
  old <- options(eefirms.quiet = TRUE)
  on.exit(options(old))
  whole <- parse_contacts(contacts_fixture("register.json"))
  for (size in c(37, 100, 333, 512, 1000, 2047)) {
    expect_identical(parse_contacts(contacts_fixture("register.json"), block = size), whole,
                     label = paste("block size", size))
  }
})

test_that("ee_contacts() downloads once a day and falls back to the saved copy offline", {
  cache <- tempfile("eefirms_cache")
  old <- options(eefirms.cache_dir = cache, eefirms.quiet = FALSE,
                 eefirms.contacts_url = file_url(contacts_fixture()))
  on.exit({ options(old); unlink(cache, recursive = TRUE) })
  msgs <- character()
  x <- withCallingHandlers(ee_contacts(), message = function(m) {
    msgs <<- c(msgs, conditionMessage(m))
    invokeRestart("muffleMessage")
  })
  expect_match(msgs[1], "happens once a day")
  expect_equal(nrow(x), 3)
  expect_false(file.exists(file.path(cache, "contacts", "register.json.zip")))
  options(eefirms.contacts_url = file_url(file.path(cache, "nowhere.zip")))
  expect_silent(y <- ee_contacts())
  expect_identical(x, y)
  file.rename(file.path(cache, "contacts", paste0("contacts_", Sys.Date(), ".rds")),
              file.path(cache, "contacts", "contacts_2026-01-02.rds"))
  msgs <- character()
  z <- withCallingHandlers(ee_contacts(), message = function(m) {
    msgs <<- c(msgs, conditionMessage(m))
    invokeRestart("muffleMessage")
  })
  expect_match(msgs[length(msgs)], "saved contact data from 2 January 2026")
  expect_identical(x, z)
  unlink(file.path(cache, "contacts"), recursive = TRUE)
  expect_error(suppressMessages(ee_contacts()), "Check your internet connection")
})

test_that("a file that is not the register gives a clear error", {
  cache <- tempfile("eefirms_cache")
  bad <- tempfile(fileext = ".zip")
  writeLines("not a zip", bad)
  old <- options(eefirms.cache_dir = cache, eefirms.quiet = TRUE, eefirms.contacts_url = file_url(bad))
  on.exit({ options(old); unlink(c(cache, bad), recursive = TRUE) })
  expect_error(ee_contacts(), "could not be read")
})
