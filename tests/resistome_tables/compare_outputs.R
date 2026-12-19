#!/usr/bin/env Rscript
#*******************************************************************************
# compare_outputs.R: are two runs of bin/resistome_tables.R the same, apart from
# what the housekeeping notes add (D-HK, report only)?
#
# Usage: compare_outputs.R <old output dir> <new output dir>
# Every .tsv of the old folder must exist in the new one and be byte-identical,
# except arg_long.tsv, where the new column intrinsic_flag is removed from the
# new file first. resistome_summary.md: every old line must still be there, in
# order; the new lines are listed. Exits non-zero on any difference.
#*******************************************************************************
a <- commandArgs(trailingOnly = TRUE)
if (length(a) != 2) stop("Usage: compare_outputs.R <old output dir> <new output dir>")
old <- a[1]; new <- a[2]; bad <- character(0); n <- 0
drop_col <- function(lines, col) {
  body <- lines[!startsWith(lines, "#")]; head <- lines[startsWith(lines, "#")]
  f <- strsplit(paste0(body, "\tEND"), "\t", fixed = TRUE)   # the sentinel keeps trailing empty fields
  k <- match(col, f[[1]])
  if (is.na(k)) return(lines)
  c(head, vapply(f, function(x) paste(x[-c(k, length(x))], collapse = "\t"), ""))
}
for (f in list.files(old, pattern = "\\.tsv$")) {
  n <- n + 1
  if (!file.exists(file.path(new, f))) { bad <- c(bad, paste("missing in new:", f)); next }
  lo <- readLines(file.path(old, f), warn = FALSE); ln <- readLines(file.path(new, f), warn = FALSE)
  if (f == "arg_long.tsv") ln <- drop_col(ln, "intrinsic_flag")
  if (!identical(lo, ln)) bad <- c(bad, paste("differs:", f))
}
mo <- readLines(file.path(old, "resistome_summary.md"), warn = FALSE); mn <- readLines(file.path(new, "resistome_summary.md"), warn = FALSE)
pos <- 0; for (l in mo) { k <- match(l, mn[(pos + 1):length(mn)]); if (is.na(k)) { bad <- c(bad, paste("summary line lost:", substr(l, 1, 70))); break }; pos <- pos + k }
added <- setdiff(mn, mo)
cat(sprintf("compare_outputs.R: %d tables compared; summary lines added: %d\n", n, length(added)))
if (length(bad)) { cat(paste0("  - ", bad, collapse = "\n"), "\n", sep = ""); quit(status = 1) }
cat("identical apart from the intrinsic_flag column and the added summary lines\n")
