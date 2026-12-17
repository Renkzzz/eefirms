#' Draw a survey sample: random, stratified, cluster, quota and other samples
#'
#' @description
#' For a survey of companies you need a list of companies to choose from (a
#' sampling frame). This page shows how to build one from eefirms tables and
#' how to draw nine kinds of samples from it with ordinary R commands. Run the
#' examples line by line; each one gives a table you can save with
#' [ee_save()].
#'
#' @section Step 1: build the sampling frame (once):
#' The frame `s0` has one row per company that is active today, filed an
#' annual report for 2024 or later, and has an e-mail address.
#' ```
#' f0 <- ee_firms()      # companies today: status, municipality
#' d0 <- ee_panel()      # annual reports: size, employees, revenue
#' c0 <- ee_contacts()   # today's e-mail addresses (2-5 minutes)
#'
#' # 1. Companies that are active today
#' s0 <- f0[f0$status == "registered", c("reg_code", "name", "sector", "county", "municipality")]
#'
#' # 2. Size from each company's latest annual report
#' d1 <- d0[d0$year >= 2024, c("reg_code", "year", "size_class", "employees", "revenue", "export_share")]
#' d1 <- d1[order(d1$reg_code, -d1$year), ]   # newest report first
#' d1 <- d1[!duplicated(d1$reg_code), ]       # keep only the newest one
#' s0 <- merge(s0, d1, by = "reg_code")
#'
#' # 3. E-mail address
#' s0 <- merge(s0, c0[, c("reg_code", "email")], by = "reg_code")
#' s0 <- s0[!is.na(s0$email) & !is.na(s0$sector) & !is.na(s0$size_class), ]
#'
#' nrow(s0)                            # number of companies in the frame
#' table(s0$sector, s0$size_class)     # companies by industry and size
#' ```
#' `size_class` is the size category of the annual report (micro, small,
#' medium, large). To use employees instead, make your own classes, for
#' example `s0$size <- cut(s0$employees, c(-Inf, 9, 49, 249, Inf),
#' labels = c("micro", "small", "medium", "large"))`. Describe the frame in
#' your thesis: who is in it, who is not, and the date of the contact data.
#'
#' @section Before you draw a sample:
#' * Run `set.seed()` with any number first. Then the same commands give the
#'   same sample again, and others can check your work.
#' * Usually only 5-20% of companies answer, so contact more companies than
#'   the number of answers you need.
#' * Save the sample: `ee_save(r1, "sample.xlsx")`.
#' ```
#' set.seed(2027)
#' n <- 400          # sample size
#' ```
#'
#' @section Probability samples:
#' Every company in the frame has a known chance to be chosen, so you can
#' generalise from the sample to all companies in the frame.
#'
#' **1. Simple random sample.** Every company has the same chance.
#' ```
#' r1 <- s0[sample(nrow(s0), n), ]
#' ```
#'
#' **2. Systematic random sample.** Sort the list, pick a random start and
#' then every k-th company. Sorting by industry and revenue spreads the
#' sample over industries and sizes.
#' ```
#' s1 <- s0[order(s0$sector, s0$revenue), ]
#' k <- floor(nrow(s1) / n)              # step: every k-th company
#' start <- sample(k, 1)                 # random start between 1 and k
#' r2 <- s1[seq(start, by = k, length.out = n), ]
#' ```
#'
#' **3. Stratified random sample.** Split the companies into groups (strata),
#' here industries, and draw from each group in proportion to its size.
#' ```
#' r3 <- do.call(rbind, lapply(split(s0, s0$sector), function(x) {
#'   x[sample.int(nrow(x), round(n * nrow(x) / nrow(s0))), ]
#' }))
#' table(r3$sector)
#' ```
#' Because of rounding, `nrow(r3)` can differ a little from `n`.
#'
#' **Two layers: industry and size.** Make one group for each combination
#' and draw the same number from each, so that small groups such as large
#' manufacturers are also represented. Then large groups are under-represented,
#' so give each company a weight (companies in the group / companies drawn)
#' and use it in your analysis, for example `lm(..., weights = weight)`.
#' ```
#' s0$stratum <- paste(s0$sector, s0$size_class)
#' r3b <- do.call(rbind, lapply(split(s0, s0$stratum), function(x) {
#'   x[sample.int(nrow(x), min(nrow(x), 5)), ]   # 5 per group, or all if fewer
#' }))
#' N_h <- table(s0$stratum)   # companies in each group
#' n_h <- table(r3b$stratum)   # companies drawn from each group
#' r3b$weight <- as.numeric(N_h[r3b$stratum] / n_h[r3b$stratum])
#' ```
#' To draw in proportion to group size instead, use the code of sample 3 with
#' `s0$stratum` in place of `s0$sector`.
#'
#' **4. Cluster sample.** Choose some groups at random and survey every
#' company in them. Here the groups are municipalities.
#' ```
#' kov <- unique(s0$municipality[!is.na(s0$municipality)])
#' chosen <- sample(kov, 5)                        # 5 random municipalities
#' r4 <- s0[s0$municipality %in% chosen, ]
#' ```
#' In a two-stage cluster sample you then draw companies at random within
#' the chosen municipalities, as in sample 1.
#'
#' @section Non-probability samples:
#' Here the chance to be chosen is unknown, so results describe the
#' companies that answered, not all companies. Say so in your thesis.
#'
#' **5. Quota sample.** Decide how many answers you need from each group,
#' for example in proportion to industries, and contact companies until each
#' quota is full.
#' ```
#' quota <- round(n * prop.table(table(s0$sector)))
#' quota
#' r5 <- s0[sample(nrow(s0)), ]   # the whole frame in random order: contact from the top
#' ```
#'
#' **6. Purposive sample.** Choose the companies that fit your research
#' question, for example large exporters.
#' ```
#' r6 <- subset(s0, export_share >= 0.5 & employees >= 50)
#' ```
#'
#' **7. Snowball sample.** Start with a few companies and ask each one to
#' name others. R can only pick the first companies; to add the data of a
#' company that was named, find it with `ee_firms("name")`.
#' ```
#' r7 <- s0[sample(nrow(s0), 10), ]   # starting companies
#' ```
#'
#' **8. Self-selection sample.** You share an open link (for example in a
#' newsletter) and anyone can answer. No frame is needed, but ask for the
#' registry code in the questionnaire: then you can compare who answered
#' with all companies.
#'
#' **9. Convenience sample.** Companies that are easy to reach, for example
#' those in your own town.
#' ```
#' r9 <- head(s0[s0$municipality %in% "Tartu linn", ], 100)
#' ```
#'
#' @section Check who answered:
#' Whatever the sample, compare the companies that answered with the frame.
#' If the survey answers `v0` have the column `reg_code`:
#' ```
#' v1 <- merge(v0, s0, by = "reg_code", all.x = TRUE)
#' round(prop.table(table(s0$size_class)), 2)   # all companies in the frame
#' round(prop.table(table(v1$size_class)), 2)   # companies that answered
#' ```
#' Large differences show that some kinds of companies answered more often
#' (non-response bias). Mention it in your thesis, or use weights.
#'
#' @section Personal data:
#' About 60% of the e-mail addresses are personal mailboxes (for example
#' gmail.com) and belong to people, so data protection rules (GDPR) apply.
#' Use them only to send your survey, keep the file safe, delete it when the
#' survey is over and never publish the addresses.
#'
#' @name ee_sampling
#' @aliases sampling survey-sample
#' @seealso [ee_contacts()], [ee_firms()], [ee_panel()], [ee_join], [ee_save()]
NULL
