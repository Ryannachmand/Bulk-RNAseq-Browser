suppressPackageStartupMessages({
  library(DESeq2)
  library(readr)
  library(jsonlite)
})

# Source gene ID type detector from the same directory as this script
.argv     <- commandArgs(FALSE)
.file_arg <- .argv[startsWith(.argv, "--file=")]
if (length(.file_arg) == 1L)
  source(file.path(dirname(normalizePath(sub("^--file=", "", .file_arg))), "detect_gene_id_type.R"))

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 1) stop("Usage: run_deseq2.R <params.json>")

params           <- fromJSON(args[1])
counts_csv_path  <- params$counts_csv_path
metadata_list    <- params$metadata        # named list: sample -> {condition, batch}
reference_level  <- params$reference_level
comparison_level <- params$comparison_level
gtf_path         <- params$gtf_path
output_csv_path  <- params$output_csv_path

# ── Load counts matrix ────────────────────────────────────────────────────────
message(sprintf("Loading counts matrix: %s", counts_csv_path))
counts_raw <- read_csv(counts_csv_path, show_col_types = FALSE)
gene_ids   <- counts_raw[[1]]
counts_mat <- as.matrix(counts_raw[, -1])
rownames(counts_mat) <- gene_ids
storage.mode(counts_mat) <- "integer"

# Detect gene identifier type so we can skip GTF symbol mapping for symbol input
id_type <- detect_gene_id_type(gene_ids)
message(sprintf("  Detected gene ID type: %s", id_type))
if (id_type == "unrecognized") {
  stop(paste0(
    "Unrecognized or mixed gene identifiers in row names. ",
    "Row names must be consistently either Ensembl gene IDs or gene symbols."
  ))
}

# ── Build colData from saved project metadata ─────────────────────────────────
samples <- colnames(counts_mat)
missing <- setdiff(samples, names(metadata_list))
if (length(missing) > 0) {
  stop(sprintf(
    "Samples in counts matrix have no metadata entry: %s",
    paste(missing, collapse = ", ")
  ))
}

conditions <- sapply(samples, function(s) metadata_list[[s]]$condition)
batches    <- sapply(samples, function(s) {
  b <- metadata_list[[s]]$batch
  if (is.null(b) || b == "") NA_character_ else b
})

present_levels <- unique(conditions)
for (lvl in c(reference_level, comparison_level)) {
  if (!lvl %in% present_levels) {
    stop(sprintf(
      "Condition level '%s' not found in metadata. Present levels: %s",
      lvl, paste(sort(present_levels), collapse = ", ")
    ))
  }
}

# Factor with all levels present — DESeq2 fits the full multi-level design
# and pairwise results are extracted via contrast= (Anjani lab convention).
col_data <- data.frame(
  condition = factor(conditions),
  batch     = batches,
  row.names = samples,
  stringsAsFactors = FALSE
)

has_batch <- !all(is.na(col_data$batch))
if (has_batch) {
  col_data$batch <- factor(col_data$batch)
  design_formula <- ~ batch + condition
  message("Design: ~ batch + condition")
} else {
  design_formula <- ~ condition
  message("Design: ~ condition")
}

message(sprintf(
  "DESeq2: %s vs %s (reference) | %d samples | %d condition levels",
  comparison_level, reference_level,
  nrow(col_data), nlevels(col_data$condition)
))

# ── Run DESeq2 ────────────────────────────────────────────────────────────────
dds <- DESeqDataSetFromMatrix(
  countData = counts_mat,
  colData   = col_data,
  design    = design_formula
)
dds <- DESeq(dds)
res <- results(dds, contrast = c("condition", comparison_level, reference_level))

res_df       <- as.data.frame(res)
res_df$gene  <- rownames(res_df)
res_df       <- res_df[, c("gene", "baseMean", "log2FoldChange", "lfcSE", "stat", "pvalue", "padj")]

# ── GTF-based gene symbol mapping ─────────────────────────────────────────────
if (id_type == "symbol") {
  # Row names are already gene symbols — no Ensembl→symbol lookup needed
  res_df$symbol <- res_df$gene
  message(sprintf(
    "Input is gene symbols — skipping GTF symbol mapping (%d genes)", nrow(res_df)
  ))
} else {
  # Pre-filter with awk — avoids loading the full GTF (~3 GB) into R memory
  message(sprintf("Parsing GTF for gene symbols: %s", basename(gtf_path)))
  gtf_cmd  <- paste("awk -F'\\t' '!/^#/ && $3==\"gene\"'", shQuote(gtf_path))
  pipe_con <- pipe(gtf_cmd, open = "r")
  gene_lines <- readLines(pipe_con)
  close(pipe_con)

  if (length(gene_lines) == 0) {
    warning("No gene records found in GTF; symbol column will equal gene_id")
    res_df$symbol <- res_df$gene
  } else {
    split_lines    <- strsplit(gene_lines, "\t", fixed = TRUE)
    attr_fields    <- vapply(split_lines,
                             function(x) if (length(x) >= 9L) x[[9L]] else "",
                             character(1L))
    gtf_gene_ids   <- sub('.*gene_id "([^"]+)".*',   "\\1", attr_fields, perl = TRUE)
    gtf_gene_names <- sub('.*gene_name "([^"]+)".*', "\\1", attr_fields, perl = TRUE)

    map_full <- setNames(gtf_gene_names, gtf_gene_ids)
    map_base <- setNames(gtf_gene_names, sub("\\.\\d+$", "", gtf_gene_ids, perl = TRUE))

    res_df$symbol <- vapply(res_df$gene, function(g) {
      s <- map_full[[g]]; if (!is.null(s)) return(s)
      g_base <- sub("\\.\\d+$", "", g, perl = TRUE)
      s <- map_full[[g_base]]; if (!is.null(s)) return(s)
      s <- map_base[[g]]; if (!is.null(s)) return(s)
      s <- map_base[[g_base]]; if (!is.null(s)) return(s)
      g
    }, character(1L))

    n_mapped <- sum(res_df$symbol != res_df$gene)
    message(sprintf("Symbol mapping: %d / %d genes mapped to a symbol", n_mapped, nrow(res_df)))
  }
}

res_df <- res_df[, c("gene", "symbol", "baseMean", "log2FoldChange", "lfcSE", "stat", "pvalue", "padj")]
write_csv(res_df, output_csv_path)
message(sprintf("Done. %d genes written to %s", nrow(res_df), output_csv_path))
