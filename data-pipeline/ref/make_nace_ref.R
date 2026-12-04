# Build ref/nace21_to_nace2.csv: for every NACE Rev. 2.1 class (4 digits, no dot),
# the NACE Rev. 2 section(s) its content maps to.
# Source: Eurostat correspondence table NACE Rev. 2.1 -> NACE Rev. 2, version 1.05,
# downloaded from the CSO Ireland classification page (file NACE2.1-NACE2_Table_V1.05_(2).xlsx):
# https://www.cso.ie/en/media/csoie/methods/cars/NACE2.1-NACE2_Table_V1.05_(2).xlsx
# Usage: Rscript make_nace_ref.R <xlsx> <out csv>
suppressMessages({ library(readxl); library(data.table) })
a <- commandArgs(TRUE)
x <- as.data.table(read_excel(a[1]))[LEVEL == 4]
div_to_section <- function(div) {            # NACE Rev. 2 division (int) -> section letter
  b <- c(1, 5, 10, 35, 36, 41, 45, 49, 55, 58, 64, 68, 69, 77, 84, 85, 86, 90, 94, 97, 99)
  LETTERS[findInterval(div, b)]
}
x[, `:=`(class21 = gsub("\\.", "", NACE21_Code), section2 = div_to_section(as.integer(substr(NACE2_Code, 1, 2))))]
out <- x[, .(sections = paste(sort(unique(section2)), collapse = ""),
             same_class = any(gsub("\\.", "", NACE2_Code) == class21[1])), by = class21]
fwrite(out, a[2])
cat(nrow(out), "classes;", out[nchar(sections) > 1, .N], "map to more than one section\n")
