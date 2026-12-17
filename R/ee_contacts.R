#' Get today's contact data: e-mail, phone and website
#'
#' Downloads today's general-data file of the e-Business Register straight
#' from the register (about 220 MB) and reads the contact data of every
#' company: e-mail, mobile and phone numbers and website. One row per company
#' (sole proprietors are not included). Use it, for example, to send a
#' survey: [ee_sampling] shows how to draw a random, stratified, cluster or
#' quota sample of companies.
#'
#' Contact data change often, so they are not part of the eefirms data
#' versions: you always get the register as it is today. The first call of
#' the day takes about 2-5 minutes. The result is saved for the rest of the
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
      "This takes about 2-5 minutes and happens once a day.")
  old <- options(timeout = max(3600, getOption("timeout", 60)))
  on.exit(options(old), add = TRUE)
  res <- try_download(getOption("eefirms.contacts_url", contacts_url), zip)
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

# Read the contact data from the register's general-data JSON file (4-5 GB unpacked) without a JSON
# package. The file is pretty-printed: each company is a top-level object, its own fields are one
# indent deeper, its contact entries ("liik", then "sisu" and "lopp_kpv" on the following lines)
# deeper still. The file is read in raw blocks that are cut after the last complete company, and a few
# regular expressions pick out the fields. This is about four times faster than reading it line by line.
parse_contacts <- function(path, block = 32e6) {
  zipped <- grepl("\\.zip$", path)
  inner <- if (zipped) utils::unzip(path, list = TRUE)[1, ]
  con <- if (zipped) unz(path, inner$Name) else file(path)
  open(con, "rb")
  on.exit(close(con))
  progress <- progress_counter(if (zipped) inner$Length else file.size(path))
  fields <- list(); contacts <- list(); carry <- raw(); code <- NA_character_; pat <- NULL
  repeat {
    b <- readBin(con, "raw", block)
    last <- !length(b)
    progress(length(b), last)
    b <- c(carry, b)
    if (is.null(pat)) pat <- contact_patterns(b)
    if (is.null(pat)) { carry <- b; if (last) break else next }
    k <- if (last) length(b) else last_object_end(b, pat$object_end)
    carry <- b[seq_len(length(b) - k) + k]
    if (k > 0) {
      p <- contact_block(b[seq_len(k)], pat, code)
      fields[[length(fields) + 1L]] <- p$fields
      contacts[[length(contacts) + 1L]] <- p$contacts
      code <- p$code
    }
    if (last) break
  }
  contacts_table(do.call(rbind, fields), do.call(rbind, contacts))
}

# Shows "Reading: 10% 20% ... 100%" on one line, so a long read does not look frozen.
progress_counter <- function(total) {
  done <- 0; shown <- 0L; started <- FALSE
  function(bytes, last) {
    if (is_quiet() || !is.finite(total) || total <= 0) return(invisible())
    if (!started) { message("Reading:", appendLF = FALSE); started <<- TRUE }
    done <<- done + bytes
    step <- if (last) 10L else min(9L, as.integer(10 * done / total))
    while (shown < step) {
      shown <<- shown + 1L
      message(" ", 10L * shown, "%", appendLF = shown == 10L)
    }
  }
}

# Regular expressions for the fields, with the indents taken from the first company in the file.
contact_patterns <- function(b) {
  s <- rawToChar(b[seq_len(min(length(b), 1e5))])
  m <- regexpr('\n *"ariregistri_kood":', s, useBytes = TRUE)
  if (m < 0) return(NULL)
  top <- nchar(sub('^\n( *).*', "\\1", regmatches(s, m)), "bytes")
  ind <- function(extra) sprintf("\\n {%d}", top + extra)
  str <- '"((?:[^"\\\\]|\\\\.)*)"'
  list(code = paste0(ind(0), '"ariregistri_kood": *([0-9]+)'),
       name = paste0(ind(0), '"nimi": *', str),
       form = paste0(ind(4), '"oiguslik_vorm": *', str),
       contact = paste0(ind(12), '"liik": *"(EMAIL|MOB|TEL|WWW)",\\r?\\n[^\\n]*\\n {', top + 12,
                        '}"sisu": *(?:', str, '|null),\\r?\\n {', top + 12, '}"lopp_kpv": *(null|"[^"]*")'),
       object_end = charToRaw(paste0("\n", strrep(" ", top - 4), "}")))
}

# Position of the last byte of the last complete company in b (0 if there is none).
last_object_end <- function(b, end) {
  n <- length(b)
  for (from in c(max(1, n - 4e6), 1)) {
    hit <- grepRaw(end, b[from:n], fixed = TRUE, all = TRUE)
    if (length(hit)) return(from - 1L + hit[length(hit)] + length(end) - 1L)
    if (from == 1) return(0L)
  }
}

contact_block <- function(b, pat, code) {
  s <- rawToChar(b)
  Encoding(s) <- "bytes"
  grab <- function(p) {
    m <- gregexpr(p, s, perl = TRUE, useBytes = TRUE)[[1]]
    if (m[1] < 0) return(list(pos = integer(), cap = matrix(character(), 0, 3)))
    st <- attr(m, "capture.start"); ln <- attr(m, "capture.length")
    cap <- substring(s, st, st + ln - 1L)
    cap[st < 1 | ln < 0] <- NA
    Encoding(cap) <- "UTF-8"
    list(pos = as.integer(m), cap = matrix(cap, nrow = nrow(st)))
  }
  g <- lapply(pat[c("code", "name", "form", "contact")], grab)
  codes <- c(code, g$code$cap[, 1])
  owner <- function(p) codes[findInterval(p, c(0L, g$code$pos))]
  field <- function(x, f) data.frame(reg_code = owner(x$pos), v = json_unescape(x$cap[, 1]), field = rep(f, length(x$pos)))
  ct <- g$contact
  list(fields = rbind(field(g$name, "name"), field(g$form, "form")),
       contacts = data.frame(reg_code = owner(ct$pos), type = ct$cap[, 1],
                             value = json_unescape(ct$cap[, 2]),
                             end = ifelse(ct$cap[, 3] %in% "null", NA, ct$cap[, 3])),
       code = codes[length(codes)])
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
