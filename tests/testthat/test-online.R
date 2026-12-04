# One end-to-end test against the real data server. Never runs on CRAN or offline.
test_that("the real data can be downloaded and used for a regression", {
  skip_on_cran()   # offline: skipped below when the data server cannot be reached (no curl dependency)
  skip_if(nzchar(Sys.getenv("EEFIRMS_SKIP_ONLINE")), "EEFIRMS_SKIP_ONLINE is set")
  old <- options(eefirms.cache_dir = file.path(tempdir(), "eefirms_online"), eefirms.quiet = TRUE,
                 eefirms.version = NULL, eefirms.manifest_url = NULL, eefirms.release_url = NULL)
  on.exit({ options(old); reset_state(); unlink(file.path(tempdir(), "eefirms_online"), recursive = TRUE) })
  reset_state()
  m <- tryCatch(get_manifest(), error = function(e) NULL)
  skip_if(is.null(m), "data server not reachable")
  y <- max(m$year[m$table == "panel" & m$rows > 100000])
  p <- ee_panel(years = y)
  expect_gt(nrow(p), 100000)
  expect_true("10234957" %in% p$reg_code)  # Telia Eesti AS
  expect_false(anyDuplicated(p$reg_code) > 0)
  fit <- stats::lm(roa ~ log_assets + leverage, data = p)
  expect_s3_class(fit, "lm")
})
