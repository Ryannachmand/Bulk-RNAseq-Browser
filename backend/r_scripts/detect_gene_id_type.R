# Gene identifier type detector.
#
# Patterns confirmed against GENCODE v46 (human) and vM35 (mouse):
#   versioned:   ENSG00000290825.1  / ENSMUSG00000102693.2
#   unversioned: ENSG00000290825    / ENSMUSG00000102693
#
# Returns one of:
#   "ensembl_versioned"   >= threshold of rows match  ENS(MUS)?G[11 digits].[version]
#   "ensembl_unversioned" >= threshold of rows match  ENS(MUS)?G[11 digits]
#   "symbol"              >= threshold of rows match  gene-symbol pattern (letter-led alphanumeric)
#   "unrecognized"        no single type reaches threshold

detect_gene_id_type <- function(ids, threshold = 0.90) {
  ids <- as.character(ids)
  n   <- length(ids)
  if (n == 0L) return("unrecognized")

  is_versioned   <- grepl("^ENS(MUS)?G[0-9]{11}\\.[0-9]+$", ids, perl = TRUE)
  is_unversioned <- grepl("^ENS(MUS)?G[0-9]{11}$",          ids, perl = TRUE)
  is_ensembl     <- is_versioned | is_unversioned
  # Gene symbols: letter-led alphanumeric, explicitly excluding Ensembl-like IDs
  is_symbol      <- grepl("^[A-Za-z][A-Za-z0-9\\-\\.]*$", ids, perl = TRUE) & !is_ensembl

  frac_versioned   <- sum(is_versioned)   / n
  frac_unversioned <- sum(is_unversioned) / n
  frac_symbol      <- sum(is_symbol)      / n

  if (frac_versioned   >= threshold) return("ensembl_versioned")
  if (frac_unversioned >= threshold) return("ensembl_unversioned")
  if (frac_symbol      >= threshold) return("symbol")
  return("unrecognized")
}
