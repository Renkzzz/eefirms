#' Get today's contact data: e-mail, phone and website
#'
#' Downloads today's general-data file of the e-Business Register straight
#' from the register (about 220 MB) and reads the contact data of every
#' company: e-mail, mobile and phone numbers and website. One row per company
#' (sole proprietors are not included). Use it, for example, to send a
#' survey to the companies in your sample; [ee_join] shows how.
#'
#' Contact data change often, so they are not part of the eefirms data
#' versions: you always get the register as it is today. The first call of
#' the day takes about 5-10 minutes. The result is saved for the rest of the
#' day, so later calls take seconds. Without internet you get the last saved
#' copy, if there is one.
#'
#' **Personal data.** Many addresses belong to people (for example
#' gmail.com addresses of the owner). Use them only to contact the companies,
#' keep them safe and never publish them in your thesis.
#'
#' @return A table (tibble) with the columns `reg_code`, `name`,
#'   `legal_form`, `email`, `mobile`, `phone` and `website`, sorted by
#'   `reg_code`. A company with several e-mail addresses or numbers has them
#'   in one cell, separated by `"; "`. Empty (`NA`) = none given.
#' @export
#' @examplesIf interactive()
#' c0 <- ee_contacts()
#' c0[c0$reg_code == "10234957", ]
ee_contacts <- function() {
  dir <- file.path(cache_root(), "contacts")
  today <- file.path(dir, paste0("contacts_", Sys.Date(), ".rds"))
  if (file.exists(today)) return(read_contacts(today))
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  zip <- file.path(dir, "register.json.zip")
  on.exit(unlink(zip))
  say("Downloading today's contact data from the e-Business Register (about 220 MB) and reading it.\n",
      "This takes about 5-10 minutes and happens once a day.")
  old <- options(timeout = max(3600, getOption("timeout", 60)))
  res <- try_download(getOption("eefirms.contacts_url", contacts_url), zip)
  options(old)
  if (!isTRUE(res)) return(contacts_offline(dir, res))
  x <- tryCatch(parse_contacts(zip), error = function(e) NULL)
  if (is.null(x) || nrow(x) < 3) {
    abort("The contact data from the e-Business Register could not be read. Please try again later.\n",
          "If this keeps happening, the register may have changed its file: write to the eefirms maintainer.")
  }
  saveRDS(x, today)
  unlink(setdiff(list.files(dir, "^contacts_.*\\.rds$", full.names = TRUE), today))
  x
}

contacts_url <- "https://avaandmed.ariregister.rik.ee/sites/default/files/avaandmed/ettevotja_rekvisiidid__yldandmed.json.zip"

read_contacts <- function(path) tibble::as_tibble(readRDS(path))

contacts_offline <- function(dir, res) {
  saved <- sort(list.files(dir, "^contacts_\\d{4}-\\d{2}-\\d{2}\\.rds$"), decreasing = TRUE)
  if (!length(saved)) {
    abort("Could not download the contact data from the e-Business Register.\n",
          "Check your internet connection and run the command again.", details(res))
  }
  d <- sub("^contacts_(.*)\\.rds$", "\\1", saved[1])
  say("Could not reach the e-Business Register. Using your saved contact data from ", format_date_en(d), ".")
  read_contacts(file.path(dir, saved[1]))
}

# Read the contact data from the register's general-data JSON file without a JSON package. The file
# is pretty-printed with one field per line: company fields at one indent, contact fields deeper.
# Lines are read in chunks; the last few lines of a chunk wait for the next one, so a contact entry
# (type, value two lines below, end date three lines below) is never cut in half.
parse_contacts <- function(path) {
  zipped <- grepl("\\.zip$", path)
  inner <- if (zipped) utils::unzip(path, list = TRUE)[1, ]
  con <- if (zipped) unz(path, inner$Name) else file(path)
  open(con, "rb")
  on.exit(close(con))
  progress <- progress_counter(if (zipped) inner$Length else file.size(path))
  firms <- list(); contacts <- list(); carry <- character(); code <- NA_character_; ind <- NULL
  repeat {
    l <- readLines(con, n = 500000L, warn = FALSE)
    last <- !length(l)
    progress(l, last)
    l <- c(carry, l)
    Encoding(l) <- "UTF-8"
    if (is.null(ind)) ind <- json_indents(l)
    n <- if (last) length(l) else max(0L, length(l) - 4L)
    p <- contact_chunk(l, ind, code, n)
    carry <- l[seq_len(length(l) - n) + n]
    firms[[length(firms) + 1L]] <- p$firms
    contacts[[length(contacts) + 1L]] <- p$contacts
    code <- p$code
    if (last) break
  }
  contacts_table(do.call(rbind, firms), do.call(rbind, contacts))
}

# Shows "Reading: 10% 20% ... 100%" on one line, so a long read does not look frozen.
progress_counter <- function(total) {
  done <- 0; shown <- 0L; started <- FALSE
  function(lines, last) {
    if (is_quiet() || !is.finite(total) || total <= 0) return(invisible())
    if (!started) { message("Reading:", appendLF = FALSE); started <<- TRUE }
    done <<- done + sum(nchar(lines, "bytes")) + length(lines)
    step <- if (last) 10L else min(9L, as.integer(10 * done / total))
    while (shown < step) {
      shown <<- shown + 1L
      message(" ", 10L * shown, "%", appendLF = shown == 10L)
    }
  }
}

# Indents of a company's fields (line '"ariregistri_kood":...') and of contact fields ('"liik":...').
json_indents <- function(l) {
  k <- grep('^ *"ariregistri_kood":', l)[1]
  if (is.na(k)) return(NULL)
  top <- strrep(" ", attr(regexpr("^ *", l[k]), "match.length"))
  list(code = paste0(top, '"ariregistri_kood":'), name = paste0(top, '"nimi":'),
       form = paste0(top, '    "oiguslik_vorm":'), type = paste0(top, '            "liik":"'),
       value = paste0(top, '            "sisu":'), end = paste0(top, '            "lopp_kpv":'))
}

# Lines 1..n are this chunk's; lines after n (the next chunk's start) are only looked at to finish
# a contact entry that begins in this chunk.
contact_chunk <- function(l, ind, code, n = length(l)) {
  if (is.null(ind) || !n) return(list(firms = NULL, contacts = NULL, code = code))
  ahead <- l
  l <- l[seq_len(n)]
  ic <- which(startsWith(l, ind$code))
  codes <- c(code, json_value(l[ic]))
  owner <- function(i) codes[findInterval(i, c(0L, ic))]
  pick <- function(prefix, field) {
    i <- which(startsWith(l, prefix))
    data.frame(reg_code = owner(i), v = json_value(l[i]), field = rep(field, length(i)))
  }
  firms <- rbind(pick(ind$name, "name"), pick(ind$form, "form"))
  it <- which(startsWith(l, ind$type))
  it <- it[it + 3L <= length(ahead)]
  it <- it[startsWith(ahead[it + 2L], ind$value) & startsWith(ahead[it + 3L], ind$end)]
  contacts <- data.frame(reg_code = owner(it), type = json_value(l[it]), value = json_value(ahead[it + 2L]),
                         end = json_value(ahead[it + 3L]))
  list(firms = firms, contacts = contacts, code = codes[length(codes)])
}

# The value of a '"key":value,' line, with JSON string escapes undone.
json_value <- function(x) {
  v <- sub('^ *"[^"]*": *', "", x)
  v <- sub(",$", "", v)
  str <- startsWith(v, '"')
  v[str] <- json_unescape(substr(v[str], 2L, nchar(v[str]) - 1L))
  v[!str & v == "null"] <- NA
  v
}

json_unescape <- function(s) {
  if (!any(grepl("\\", s, fixed = TRUE))) return(s)
  u <- grepl("\\\\u[0-9a-fA-F]{4}", s)
  if (any(u)) {
    s[u] <- vapply(s[u], function(z) {
      m <- gregexpr("\\\\u[0-9a-fA-F]{4}", z)
      regmatches(z, m) <- list(vapply(regmatches(z, m)[[1]], function(h) intToUtf8(strtoi(substr(h, 3, 6), 16L)), ""))
      z
    }, "", USE.NAMES = FALSE)
  }
  s <- gsub('\\\\(["/])', "\\1", s)
  s <- gsub("\\\\t", "\t", s)
  s <- gsub("\\\\n", " ", s)
  gsub("\\\\\\\\", "\\\\", s)
}

contacts_table <- function(fields, contacts) {
  fields <- fields[!is.na(fields$reg_code), ]
  nm <- fields[fields$field == "name", ]; fm <- fields[fields$field == "form", ]
  codes <- sort(unique(fields$reg_code))
  firms <- data.frame(reg_code = codes, v_name = nm$v[match(codes, nm$reg_code)],
                      v_form = fm$v[match(codes, fm$reg_code)])
  firms <- firms[!firms$v_form %in% "FIE", ]
  ct <- contacts[is.na(contacts$end) & contacts$reg_code %in% firms$reg_code & !is.na(contacts$value), ]
  ct$value <- trimws(ct$value)
  ct <- ct[nzchar(ct$value) & !duplicated(ct[c("reg_code", "type", "value")]), ]
  join <- function(type) {
    x <- ct[ct$type == type, ]
    v <- tapply(x$value, x$reg_code, paste, collapse = "; ")
    as.vector(v[firms$reg_code])
  }
  tibble::tibble(reg_code = sprintf("%08d", as.integer(firms$reg_code)), name = firms$v_name,
                 legal_form = firms$v_form, email = join("EMAIL"), mobile = join("MOB"),
                 phone = join("TEL"), website = join("WWW"))
}
