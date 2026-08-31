source(file.path(dirname(normalizePath(
  sub("^--file=", "", commandArgs(FALSE)[startsWith(commandArgs(FALSE), "--file=")])
)), "detect_gene_id_type.R"))

pass <- 0L; fail <- 0L
expect <- function(label, got, want) {
  if (identical(got, want)) {
    message(sprintf("  PASS  %s", label)); pass <<- pass + 1L
  } else {
    message(sprintf("  FAIL  %s  got=%s  want=%s", label, got, want)); fail <<- fail + 1L
  }
}

# ── Ensembl versioned (human) ─────────────────────────────────────────────────
human_v <- c("ENSG00000290825.1", "ENSG00000223972.6", "ENSG00000227232.6",
             "ENSG00000278267.1", "ENSG00000243485.5")
expect("human versioned", detect_gene_id_type(human_v), "ensembl_versioned")

# ── Ensembl versioned (mouse) ─────────────────────────────────────────────────
mouse_v <- c("ENSMUSG00000102693.2", "ENSMUSG00000064842.3", "ENSMUSG00000051951.6",
             "ENSMUSG00000089699.2", "ENSMUSG00000102343.2")
expect("mouse versioned", detect_gene_id_type(mouse_v), "ensembl_versioned")

# ── Ensembl unversioned ────────────────────────────────────────────────────────
human_u <- c("ENSG00000290825", "ENSG00000223972", "ENSG00000227232",
             "ENSG00000278267", "ENSG00000243485")
expect("human unversioned", detect_gene_id_type(human_u), "ensembl_unversioned")

# ── Gene symbols ──────────────────────────────────────────────────────────────
# Includes GENCODE edge cases: underscore names (Y_RNA), digit-led (7SK, 5S_rRNA)
symbols <- c("DDX11L2", "DDX11L1", "WASH7P", "MIR6859-1", "MIR1302-2HG",
             "TP53", "GAPDH", "ACTB", "CDH5", "ENG",
             "Y_RNA", "Metazoa_SRP", "7SK", "5S_rRNA", "5_8S_rRNA")
expect("gene symbols (incl. underscore/digit-led)", detect_gene_id_type(symbols), "symbol")

# ── Majority threshold: 95% symbols with 5% Ensembl-like ────────────────────
# 19 symbols + 1 Ensembl → 95% symbol  →  classified as symbol
mixed_mostly_sym <- c(rep("TP53", 19), "ENSG00000000001.1")
expect("mostly symbols (95%)", detect_gene_id_type(mixed_mostly_sym), "symbol")

# ── GENCODE gene_name mix: symbols + unversioned Ensembl-as-name (novel genes) ─
# featureCounts --attributeType gene_name produces this ~1:2 split in GENCODE v46
gencode_mixed <- c(
  rep("ENSG00000290826", 20),   # unversioned Ensembl IDs used as gene_name
  rep("ENSG00000238009", 10),
  rep("TP53", 30), rep("GAPDH", 20), rep("ACTB", 20)  # proper symbols
)
expect("GENCODE gene_name mix (1/3 Ensembl-as-name + 2/3 symbol) → symbol",
       detect_gene_id_type(gencode_mixed), "symbol")

# ── Below threshold: 50/50 mix (versioned + symbol) → unrecognized ────────────
mixed_50 <- c(rep("TP53", 5), rep("ENSG00000000001.1", 5))
expect("50/50 versioned+symbol mix → unrecognized", detect_gene_id_type(mixed_50), "unrecognized")

# ── All random strings → unrecognized ────────────────────────────────────────
junk <- c("12345", "!@#$%", "123abc", "000000000", "ENSG_bad")
expect("junk identifiers → unrecognized", detect_gene_id_type(junk), "unrecognized")

# ── Edge: single ID ───────────────────────────────────────────────────────────
expect("single ensembl versioned", detect_gene_id_type("ENSG00000290825.1"), "ensembl_versioned")
expect("single symbol",            detect_gene_id_type("TP53"),              "symbol")

# ── Edge: empty vector ────────────────────────────────────────────────────────
expect("empty vector → unrecognized", detect_gene_id_type(character(0)), "unrecognized")

message(sprintf("\nResult: %d passed, %d failed", pass, fail))
if (fail > 0L) quit(status = 1L)
