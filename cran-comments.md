## Submission

This is a new submission.

## Test environments

* Local: Windows 11, R 4.4.1
* GitHub Actions: Windows, macOS and Ubuntu (R release), Ubuntu (R oldrel-1)

## R CMD check results

0 errors | 0 warnings | 1 note

* New submission.

## Notes for the reviewers

* **Internet resources.** The data (Estonian company annual reports and tax
  data, open data under CC BY 4.0) are prepared each month by a separate
  pipeline and published as GitHub release assets. The package downloads only
  the files a user asks for, checks their md5 sums, and stops with a short
  plain-English message when there is no connection (with no cache) or a file
  is broken. `ee_contacts()` downloads the daily open-data file of the
  Estonian e-Business Register in the same way.
* **Examples.** All examples that download data (60-220 MB) use
  `@examplesIf interactive()`, so they do not run during checks. The examples
  of `ee_save()`, `ee_variables()` and `ee_details()` run.
* **Tests.** Offline tests use small fixture files and `tempdir()`. The one
  online test uses `skip_on_cran()`.
* **Files.** Downloaded files are cached in `tools::R_user_dir("eefirms",
  "cache")`. The cache is managed: only the two newest data versions and the
  contact data of the last day are kept, older ones are deleted. Nothing is
  written anywhere else, except where the user saves a table with
  `ee_save(data, file)`.
* **Console output.** `ee_cite()`, `ee_variables()` and `ee_details()` without
  arguments exist to print a citation, the data dictionary and a list of
  tables (like `citation()`); they return the information invisibly. All other
  output uses `message()` and can be turned off with
  `options(eefirms.quiet = TRUE)`.
