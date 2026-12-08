# ==============================================================================
# BRM Term Project: Measurement validity (added for paper v4)
# Reads the cleaned main sample written by analysis.R and estimates a
# six-factor confirmatory measurement model on the retained items.
# Reports standardised loadings, composite reliability (CR), average variance
# extracted (AVE), Fornell-Larcker and HTMT discriminant validity.
# Usage: Rscript analysis/validity.R   (run after analysis.R, from repo root)
# ==============================================================================

suppressPackageStartupMessages({
  library(tidyverse)  # data handling
  library(readxl)     # read the clean Excel file
  library(lavaan)     # confirmatory factor analysis (CFA)
})

# Inputs: results of analysis.R and the clean item data
res <- readRDS("analysis/output/results.rds")
d   <- read_excel("data/clean/BRM_Survey_Clean.xlsx", sheet = "clean_data")
d   <- d[, unlist(res$retained_items)]           # item columns only (composites share the construct names)
items_all <- res$retained_items                   # list: construct -> retained items
stopifnot(nrow(d) == res$n_valid)
# Critical Thinking (two items, r ~ .24) produces an improper solution (Heywood case)
# when included, consistent with its failed reliability. It is reported separately
# and the measurement model is estimated on the remaining five constructs.
items <- items_all[setdiff(names(items_all), "CT")]
ct_r  <- cor(d[[items_all$CT[1]]], d[[items_all$CT[2]]])

# ---- CFA measurement model ---------------------------------------------------
# Method: confirmatory factor analysis (CFA) | Package: lavaan::cfa
# Builds lines like 'F_CR =~ CR1 + CR2 + CR3'  (=~ means 'is measured by')
model <- paste(vapply(names(items), function(k) {
  sprintf("F_%s =~ %s", k, paste(items[[k]], collapse = " + "))
}, character(1)), collapse = "\n")

# Maximum likelihood; std.lv = TRUE sets each factor's variance to 1
fit <- cfa(model, data = d, std.lv = TRUE, estimator = "ML", control = list(iter.max = 20000))
stopifnot(lavInspect(fit, "converged"))
# Standardised loadings (lambda): how strongly each item reflects its construct
std <- standardizedSolution(fit) %>% filter(op == "=~") %>%
  transmute(Construct = sub("^F_", "", lhs), Item = rhs, Loading = est.std)

# Model fit | lavaan::fitMeasures
# CFI, TLI acceptable > .90; RMSEA, SRMR acceptable < .08
fit_idx <- fitMeasures(fit, c("chisq", "df", "pvalue", "cfi", "tli", "rmsea", "srmr"))

# ---- CR and AVE --------------------------------------------------------------
# Composite reliability  CR  = (sum lambda)^2 / ((sum lambda)^2 + sum(1 - lambda^2)), good >= .70
# Average variance extracted  AVE = mean(lambda^2), good >= .50 (convergent validity)
cr_ave <- std %>% group_by(Construct) %>%
  summarise(
    n_items = n(),
    CR  = sum(Loading)^2 / (sum(Loading)^2 + sum(1 - Loading^2)),
    AVE = mean(Loading^2),
    min_loading = min(Loading),
    .groups = "drop"
  )

# ---- Fornell-Larcker: sqrt(AVE) vs latent correlations -----------------------
# Rule: sqrt(AVE) of a construct must exceed its correlations with every other construct
# Latent correlations | lavaan::lavInspect
phi <- lavInspect(fit, "cor.lv")
dimnames(phi) <- lapply(dimnames(phi), function(x) sub("^F_", "", x))
fl  <- phi
diag(fl) <- sqrt(cr_ave$AVE[match(rownames(phi), cr_ave$Construct)])
fl_ok <- sapply(rownames(fl), function(k) {
  others <- abs(phi[k, setdiff(colnames(phi), k)])
  fl[k, k] > max(others)
})

# ---- HTMT (Henseler et al. logic, computed from item correlations) ----------
# HTMT = mean correlation between items of two different constructs
#        / geometric mean of the correlations within each construct
# Good: below .85 (strict) or .90
R <- cor(d[, unlist(items)], use = "pairwise.complete.obs")
htmt_pair <- function(a, b) {
  ia <- items[[a]]; ib <- items[[b]]
  hetero <- mean(abs(R[ia, ib]))
  mono <- function(x) {
    if (length(x) < 2) return(1)
    m <- abs(R[x, x]); mean(m[upper.tri(m)])
  }
  hetero / sqrt(mono(ia) * mono(ib))
}
cn <- names(items)
htmt <- matrix(NA_real_, length(cn), length(cn), dimnames = list(cn, cn))
for (i in seq_along(cn)) for (j in seq_along(cn)) if (i > j) htmt[i, j] <- htmt_pair(cn[i], cn[j])
htmt_max <- max(htmt, na.rm = TRUE)
htmt_max_pair <- which(htmt == htmt_max, arr.ind = TRUE)
htmt_max_lbl <- paste(rownames(htmt)[htmt_max_pair[1, 1]], colnames(htmt)[htmt_max_pair[1, 2]], sep = "-")

# Save for the paper
validity <- list(
  loadings = std, cr_ave = cr_ave, fit = fit_idx,
  latent_cor = phi, fornell_larcker_ok = fl_ok,
  htmt = htmt, htmt_max = htmt_max, htmt_max_pair = htmt_max_lbl,
  n = nrow(d), ct_excluded = TRUE, ct_r = ct_r
)
saveRDS(validity, "analysis/output/validity.rds")

# Console summary
cat("CFA fit:\n"); print(round(fit_idx, 3))
cat("\nCR / AVE:\n"); print(cr_ave %>% mutate(across(where(is.numeric), ~ round(.x, 3))))
cat("\nLoadings:\n"); print(as.data.frame(std %>% mutate(Loading = round(Loading, 3))))
cat("\nFornell-Larcker satisfied:\n"); print(fl_ok)
cat("\nHTMT (max", round(htmt_max, 3), htmt_max_lbl, "):\n"); print(round(htmt, 3))
