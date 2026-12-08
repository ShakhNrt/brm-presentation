# ==============================================================================
# BRM Term Project: main analysis pipeline
# Study: The Cognitive Paradox of Generative AI (102 responses -> 81 valid)
# Run from the repository root:  Rscript analysis/analysis.R
#
# Step                              Method                          Package
#  1  Data screening                filters in order                dplyr (tidyverse)
#  2  Respondent profile            frequencies, percentages        dplyr (tidyverse)
#  3  Reliability                   Cronbach's alpha, Spearman-Brown psych
#  4  Common method bias            Harman's single-factor test     psych
#  5  Descriptives, correlations    mean, SD, Pearson r             psych
#  6-8 Hypothesis tests             mediation, 5,000 bootstrap      lavaan
#      Robustness checks            same models, 4 alternatives     lavaan
#  9  Export                        Excel and SPSS files            writexl, haven
# 10  Save results, figures         one results file for the paper  base R
# ==============================================================================

suppressPackageStartupMessages({
  library(tidyverse)  # data handling: dplyr, readr, tibble, stringr
  library(psych)      # reliability, Harman's test, descriptives, correlations
  library(lavaan)     # path models: mediation with bootstrap CIs
  library(haven)      # SPSS (.sav) export
  library(writexl)    # Excel (.xlsx) export
})

# ---- 0. Paths & Directories --------------------------------------------------
dir.create("data/clean", recursive = TRUE, showWarnings = FALSE)
dir.create("analysis/output", recursive = TRUE, showWarnings = FALSE)
dir.create("paper/figures", recursive = TRUE, showWarnings = FALSE)

# Input files: raw survey export, codebook, documented manual corrections
raw_csv      <- "data/raw/data_tidy.csv"
codebook_csv <- "data/raw/codebook.csv"
edits_file   <- "analysis/manual_edits.R"

stopifnot(file.exists(raw_csv), file.exists(codebook_csv), file.exists(edits_file))

# Read the data | readr::read_csv
raw_df   <- read_csv(raw_csv, show_col_types = FALSE)
codebook <- read_csv(codebook_csv, show_col_types = FALSE)
source(edits_file)

# Export untouched raw data + codebook to Excel (submission package item)
write_xlsx(
  list(data_tidy = raw_df, codebook = codebook),
  path = "data/raw/BRM_Survey_Raw.xlsx"
)

# Deduplicate by RESPONSE_ID and apply documented demographic fixes
df <- raw_df %>%
  distinct(RESPONSE_ID, .keep_all = TRUE)

n_raw   <- nrow(raw_df)
n_dedup <- nrow(df)

# Fill missing demographic cells from manual_edits.R (filled cells are never overwritten)
for (fix in DEMO_FIXES) {
  idx <- which(df$RESPONSE_ID == fix$id)
  if (length(idx) == 1) {
    for (nm in setdiff(names(fix), "id")) {
      if (is.na(df[[nm]][idx]) || df[[nm]][idx] == "") {
        df[[nm]][idx] <- fix[[nm]]
      }
    }
  }
}

# ---- 1. Data Screening (Step 1) ----------------------------------------------
# The 18 Likert items (1-5) of the six scales
likert_items <- c(
  "GAU1", "GAU2", "GAU5",
  "CR1",  "CR2",  "CR3",
  "CO2",  "CO3",  "CO4",
  "IO1",  "IO2",  "IO4",
  "AP2",  "AP3",  "AP4",
  "CT1",  "CT2",  "CT3"
)

df <- df %>%
  mutate(across(all_of(c(likert_items, "ATT")), as.numeric))

# Straight-lining check: SD of each person's 18 answers (SD = 0 = same answer everywhere)
df$item_sd <- apply(df[, likert_items], 1, function(x) {
  if (all(is.na(x))) NA_real_ else sd(x, na.rm = TRUE)
})

df <- df %>%
  mutate(
    # Screening filters, applied in order (each keeps only rows that passed the one before):
    # consent -> learner -> used AI for study -> attention check (ATT == 4)
    # -> no straight-lining -> not the researcher's own test response
    pass_manual   = !(RESPONSE_ID %in% EXCLUDE_IDS),
    pass_consent  = pass_manual  & CONSENT == "yes",
    pass_student  = pass_consent & !is.na(STUDENT) & STUDENT != "no",
    pass_screen   = pass_student & !is.na(SCREEN) & SCREEN == "yes",
    pass_att      = pass_screen  & !is.na(ATT) & ATT == 4,
    pass_straight = pass_att     & !is.na(item_sd) & item_sd > 0,
    pass_non_res  = pass_straight & (RESPONSE_ID != RESEARCHER_ID)
  )

# Table: responses remaining after each filter (102 -> 81)
screening_summary <- tibble(
  Step = c(
    "Raw submissions received",
    "After deduplicating response IDs",
    "After manual exclusions",
    "Agreed to informed consent",
    "Eligible learner status (not 'no')",
    "Used GenAI for study in past month",
    "Passed attention check",
    "Passed straight-lining check (item SD > 0)",
    "Analytic sample (excluding researcher response)"
  ),
  Remaining = c(
    n_raw,
    n_dedup,
    sum(df$pass_manual),
    sum(df$pass_consent),
    sum(df$pass_student),
    sum(df$pass_screen),
    sum(df$pass_att),
    sum(df$pass_straight),
    sum(df$pass_non_res)
  )
) %>%
  mutate(Excluded = lag(Remaining, default = first(Remaining)) - Remaining)

# Analytic sample (df_valid) and a copy with the researcher's response (robustness check)
df_valid_with_res <- df %>% filter(pass_straight)
df_valid          <- df %>% filter(pass_non_res)
n_valid           <- nrow(df_valid)
n_with_res        <- nrow(df_valid_with_res)
min_item_sd       <- round(min(df_valid$item_sd, na.rm = TRUE), 2)

# ---- 2. Respondent Profile (Step 2 -> Table 3) -------------------------------
# Helper: n and % for one categorical variable | dplyr::count
make_freq <- function(data, col, label_map, var_label) {
  vals <- data[[col]]
  known_codes <- names(label_map)
  df_cnt <- tibble(raw_val = vals) %>%
    mutate(raw_val = ifelse(is.na(raw_val), "Missing", as.character(raw_val))) %>%
    count(raw_val, name = "n")

  extra_codes <- setdiff(df_cnt$raw_val, known_codes)
  ord_levels  <- c(known_codes, extra_codes)

  df_cnt %>%
    mutate(
      ord      = match(raw_val, ord_levels),
      Category = recode(raw_val, !!!label_map, .default = raw_val),
      Percent  = round(100 * n / nrow(data), 1),
      Variable = var_label
    ) %>%
    arrange(ord) %>%
    select(Variable, raw_val, Category, n, Percent)
}

profile_raw <- bind_rows(
  make_freq(df_valid, "STUDENT", c(
    bachelor = "Bachelor's student", graduate = "Graduate student (Master's/PhD)",
    not_enrolled = "Non-enrolled learner (18+, studying)"
  ), "Learner Status"),
  make_freq(df_valid, "GENDER", c(
    female = "Female", male = "Male", na = "Prefer not to say"
  ), "Gender"),
  make_freq(df_valid, "YEAR", c(
    `1` = "Year 1", `2` = "Year 2", `3` = "Year 3", `4` = "Year 4", `5+` = "Year 5+"
  ), "Year of Study"),
  make_freq(df_valid, "MAJOR", c(
    business_econ = "Business & Economics",
    humanities_social = "Humanities & Social Sciences",
    science_eng = "Science & Engineering",
    arts_sports_health = "Arts, Sports & Health",
    other = "Other"
  ), "Field of Study"),
  make_freq(df_valid, "NATION", c(
    domestic = "Domestic (home country)", international = "International (abroad)"
  ), "Student Mobility Status"),
  make_freq(df_valid, "UNIV", c(
    keimyung = "Keimyung University",
    korea_other = "Other university in Korea",
    outside_korea = "University outside Korea"
  ), "University Location"),
  make_freq(df_valid, "LANG", c(
    en = "English", ko = "Korean", ru = "Russian", uz = "Uzbek"
  ), "Survey Language"),
  make_freq(df_valid, "AI_FREQ", c(
    daily = "Daily", several_week = "Several times a week",
    weekly = "About once a week", less_weekly = "Less than once a week",
    never = "Never"
  ), "GenAI Usage Frequency")
)

# Table 3: respondent profile
table3_profile <- profile_raw %>% select(Variable, Category, n, Percent)

get_prof <- function(var_col, val_code) {
  row <- profile_raw %>% filter(Variable == var_col, raw_val == val_code)
  if (nrow(row) == 0) list(n = 0L, pct = 0.0) else list(n = row$n[1], pct = row$Percent[1])
}

# Single numbers quoted in the paper text (for example, % bachelor students)
prof_stats <- list(
  bachelor      = get_prof("Learner Status", "bachelor"),
  graduate      = get_prof("Learner Status", "graduate"),
  not_enrolled  = get_prof("Learner Status", "not_enrolled"),
  female        = get_prof("Gender", "female"),
  male          = get_prof("Gender", "male"),
  gender_na     = get_prof("Gender", "na"),
  year1         = get_prof("Year of Study", "1"),
  year2         = get_prof("Year of Study", "2"),
  year3         = get_prof("Year of Study", "3"),
  year4         = get_prof("Year of Study", "4"),
  year5p        = get_prof("Year of Study", "5+"),
  maj_biz       = get_prof("Field of Study", "business_econ"),
  maj_arts      = get_prof("Field of Study", "arts_sports_health"),
  maj_other     = get_prof("Field of Study", "other"),
  maj_hum       = get_prof("Field of Study", "humanities_social"),
  maj_sci       = get_prof("Field of Study", "science_eng"),
  domestic      = get_prof("Student Mobility Status", "domestic"),
  international = get_prof("Student Mobility Status", "international"),
  univ_kmu      = get_prof("University Location", "keimyung"),
  univ_ko_oth   = get_prof("University Location", "korea_other"),
  univ_out      = get_prof("University Location", "outside_korea"),
  lang_ru       = get_prof("Survey Language", "ru"),
  lang_en       = get_prof("Survey Language", "en"),
  lang_uz       = get_prof("Survey Language", "uz"),
  lang_ko       = get_prof("Survey Language", "ko"),
  freq_daily    = get_prof("GenAI Usage Frequency", "daily"),
  freq_sev      = get_prof("GenAI Usage Frequency", "several_week"),
  freq_wk       = get_prof("GenAI Usage Frequency", "weekly"),
  freq_less     = get_prof("GenAI Usage Frequency", "less_weekly")
)

# ---- 3. Reliability Analysis (Step 3 -> Table 4) -----------------------------
# Method: Cronbach's alpha | Package: psych::alpha
#   alpha = k/(k-1) * (1 - sum of item variances / variance of the total score)
#   good >= .70, acceptable >= .60
# Rule: if alpha < .60, drop one item and keep the best-correlated pair.
# Two-item scales: Spearman-Brown, rho = 2r / (1 + r) (alpha is unreliable for 2 items)
construct_items_initial <- list(
  GAU = c("GAU1", "GAU2", "GAU5"),
  CR  = c("CR1",  "CR2",  "CR3"),
  CO  = c("CO2",  "CO3",  "CO4"),
  IO  = c("IO1",  "IO2",  "IO4"),
  AP  = c("AP2",  "AP3",  "AP4"),
  CT  = c("CT1",  "CT2",  "CT3")
)

construct_labels <- c(
  GAU = "GenAI Use (GAU)",
  CR  = "Cognitive Relief (CR)",
  CO  = "Cognitive Offloading (CO)",
  IO  = "Information Overload (IO)",
  AP  = "Academic Productivity (AP)",
  CT  = "Critical Thinking (CT)"
)

reliability_rows <- list()
retained_items   <- list()
rel_summary      <- list()

for (nm in names(construct_items_initial)) {
  items  <- construct_items_initial[[nm]]
  # Cronbach's alpha and corrected item-total correlations (r.drop) | psych::alpha
  a_full <- suppressWarnings(psych::alpha(df_valid[, items], check.keys = FALSE))
  alpha_full <- a_full$total$raw_alpha
  r_drop     <- a_full$item.stats$r.drop

  dropped_item <- NA_character_
  final_items  <- items

  # Below .60: try removing each item, keep the pair with the highest correlation
  if (alpha_full < 0.60) {
    best_r    <- -Inf
    best_drop <- NA_character_
    for (cand in items) {
      rem <- setdiff(items, cand)
      r_pair <- cor(df_valid[[rem[1]]], df_valid[[rem[2]]], use = "complete.obs")
      if (r_pair > best_r) {
        best_r    <- r_pair
        best_drop <- cand
      }
    }
    dropped_item <- best_drop
    final_items  <- setdiff(items, best_drop)
  }

  retained_items[[nm]] <- final_items

  if (length(final_items) == 2) {
    # Pearson r between the two remaining items | base R cor
    r_inter <- cor(df_valid[[final_items[1]]], df_valid[[final_items[2]]], use = "complete.obs")
    # Spearman-Brown reliability: rho = 2r / (1 + r)
    sb_rho  <- (2 * r_inter) / (1 + r_inter)
    final_metric_lbl <- sprintf("r = %.3f, SB = %.3f", r_inter, sb_rho)
    rel_summary[[nm]] <- list(
      n_items       = 2L,
      alpha_3       = round(alpha_full, 3),
      dropped       = dropped_item,
      retained      = final_items,
      r_inter_item  = round(r_inter, 3),
      spearman_brown = round(sb_rho, 3),
      alpha_final   = NA_real_,
      r_drop_min    = round(min(r_drop), 3),
      r_drop_by_item = setNames(round(r_drop, 3), items),
      item_cor      = round(cor(df_valid[, items]), 3)
    )
    for (i in seq_along(items)) {
      it <- items[i]
      is_drop <- !is.na(dropped_item) && it == dropped_item
      reliability_rows[[length(reliability_rows) + 1]] <- tibble(
        Construct       = construct_labels[[nm]],
        Code            = nm,
        Item            = it,
        Mean            = round(mean(df_valid[[it]], na.rm = TRUE), 2),
        SD              = round(sd(df_valid[[it]], na.rm = TRUE), 2),
        ItemTotal_r_3   = round(r_drop[i], 3),
        Alpha_3item     = round(alpha_full, 3),
        Status          = ifelse(is_drop, "Dropped", "Retained"),
        Final_Metric    = final_metric_lbl
      )
    }
  } else {
    rel_summary[[nm]] <- list(
      n_items       = 3L,
      alpha_3       = round(alpha_full, 3),
      dropped       = NA_character_,
      retained      = final_items,
      r_inter_item  = NA_real_,
      spearman_brown = NA_real_,
      alpha_final   = round(alpha_full, 3),
      r_drop_min    = round(min(r_drop), 3),
      r_drop_by_item = setNames(round(r_drop, 3), items),
      item_cor      = round(cor(df_valid[, items]), 3)
    )
    for (i in seq_along(items)) {
      it <- items[i]
      reliability_rows[[length(reliability_rows) + 1]] <- tibble(
        Construct       = construct_labels[[nm]],
        Code            = nm,
        Item            = it,
        Mean            = round(mean(df_valid[[it]], na.rm = TRUE), 2),
        SD              = round(sd(df_valid[[it]], na.rm = TRUE), 2),
        ItemTotal_r_3   = round(r_drop[i], 3),
        Alpha_3item     = round(alpha_full, 3),
        Status          = "Retained",
        Final_Metric    = sprintf("alpha = %.3f", alpha_full)
      )
    }
  }
}

# Table 4: reliability
table4_reliability <- bind_rows(reliability_rows)

# ---- 4. Common Method Bias: Harman's Single-Factor Test (Step 4) -------------
# Method: Harman's single-factor test | Package: psych::principal
# One unrotated component on all items; if it explains more than 50% of the
# variance, one common source (the survey method) dominates. Result: about 24%.
harman_18     <- psych::principal(df_valid[, likert_items], nfactors = 1, rotate = "none")
harman_18_pct <- round(harman_18$Vaccounted["Proportion Var", 1] * 100, 2)

# Same test on the 16 retained items
retained_all  <- unlist(retained_items, use.names = FALSE)
harman_16     <- psych::principal(df_valid[, retained_all], nfactors = 1, rotate = "none")
harman_16_pct <- round(harman_16$Vaccounted["Proportion Var", 1] * 100, 2)

# ---- 5. Composites, Descriptives & Correlations (Step 5 -> Table 5) ----------
# Composite score = mean of the retained items, per person | base R rowMeans
# IO_full and CT_full keep all three items (used in a robustness check)
add_composites <- function(d, ret_map, init_map) {
  d %>%
    mutate(
      GAU     = rowMeans(across(all_of(ret_map$GAU))),
      CR      = rowMeans(across(all_of(ret_map$CR))),
      CO      = rowMeans(across(all_of(ret_map$CO))),
      IO      = rowMeans(across(all_of(ret_map$IO))),
      AP      = rowMeans(across(all_of(ret_map$AP))),
      CT      = rowMeans(across(all_of(ret_map$CT))),
      IO_full = rowMeans(across(all_of(init_map$IO))),
      CT_full = rowMeans(across(all_of(init_map$CT)))
    )
}

df_valid          <- add_composites(df_valid, retained_items, construct_items_initial)
df_valid_with_res <- add_composites(df_valid_with_res, retained_items, construct_items_initial)

comp_vars <- c("GAU", "CR", "IO", "CO", "AP", "CT")
# Descriptives: mean, SD, skewness, kurtosis | psych::describe
desc_raw  <- psych::describe(df_valid[, comp_vars])
# Pearson correlations with p-values | psych::corr.test
corr_res  <- psych::corr.test(df_valid[, comp_vars], adjust = "none")

# Format r with stars: * p < .05, ** p < .01, *** p < .001
format_r <- function(r, p) {
  stars <- case_when(p < .001 ~ "***", p < .01 ~ "**", p < .05 ~ "*", TRUE ~ "")
  sprintf("%.3f%s", r, stars)
}

corr_mat_fmt <- matrix("", nrow = length(comp_vars), ncol = length(comp_vars),
                       dimnames = list(comp_vars, comp_vars))
for (i in seq_along(comp_vars)) {
  for (j in seq_along(comp_vars)) {
    if (i == j) {
      corr_mat_fmt[i, j] <- "—"
    } else if (i > j) {
      corr_mat_fmt[i, j] <- format_r(corr_res$r[i, j], corr_res$p[i, j])
    }
  }
}

# Table 5: descriptives and correlation matrix
table5_desc_corr <- tibble(
  Construct = construct_labels[comp_vars],
  Code      = comp_vars,
  Mean      = round(desc_raw$mean, 2),
  SD        = round(desc_raw$sd, 2),
  Skewness  = round(desc_raw$skew, 2),
  Kurtosis  = round(desc_raw$kurtosis, 2)
) %>%
  bind_cols(as_tibble(corr_mat_fmt))

desc_stats <- setNames(
  lapply(seq_along(comp_vars), function(i) {
    list(
      mean = round(desc_raw$mean[i], 2),
      sd   = round(desc_raw$sd[i], 2),
      skew = round(desc_raw$skew[i], 2),
      kurt = round(desc_raw$kurtosis[i], 2)
    )
  }),
  comp_vars
)

# ---- 6-8. Mediation Models A & B, 5,000 Bootstrap Resamples (Steps 6-8) ------
# Method: mediation (path analysis) | Package: lavaan
# Equations:  M = a*X           AI use -> mechanism
#             Y = c'*X + b*M    mechanism -> outcome, holding AI use constant
#             indirect = a*b    total c = c' + indirect
# lavaan syntax:  ~ regression   ~~ correlation   := new parameter   a1* names a path
#
# Model A: AI use (GAU) -> relief (CR) and overload (IO) -> productivity (AP)
modelA_syntax <- "
  CR ~ a1*GAU
  IO ~ a2*GAU
  AP ~ c_prime*GAU + b1*CR + b2*IO
  CR ~~ IO

  ind_CR    := a1 * b1
  ind_IO    := a2 * b2
  ind_total := ind_CR + ind_IO
  total     := c_prime + ind_total
"

# Model B: AI use (GAU) -> offloading (CO) -> critical thinking (CT)
modelB_syntax <- "
  CO ~ a*GAU
  CT ~ c_prime*GAU + b*CO

  ind_CO := a * b
  total  := c_prime + ind_CO
"

# Fit both models on any data set (reused for the robustness checks)
run_mediation <- function(data, n_boot = 5000, seed = 20261201,
                          io_col = "IO", ct_col = "CT") {
  d <- data %>% mutate(IO = .data[[io_col]], CT = .data[[ct_col]])
  # Up to 4 CPU cores to speed up the bootstrap | base R parallel
  nc <- max(1L, min(4L, parallel::detectCores(logical = TRUE) - 1L))
  # Fixed seed: the 5,000 random resamples are identical on every run
  set.seed(seed)
  # Estimate Model A by maximum likelihood | lavaan::sem
  # Bootstrap: refit on 5,000 resamples of the 81 respondents (drawn with replacement);
  # SE = SD of the 5,000 estimates
  fitA <- sem(modelA_syntax, data = d, se = "bootstrap", bootstrap = n_boot,
              parallel = "multicore", ncpus = nc)
  set.seed(seed)
  # Estimate Model B the same way
  fitB <- sem(modelB_syntax, data = d, se = "bootstrap", bootstrap = n_boot,
              parallel = "multicore", ncpus = nc)

  # Results table | lavaan::parameterEstimates   (peA = parameter estimates, Model A)
  #   est      = b, raw slope in scale points
  #   std.all  = beta, standardised slope = b * SD(X) / SD(Y)
  #   ci.lower / ci.upper = 95% percentile bootstrap CI (2.5th and 97.5th percentile)
  # filter(): keep regressions (~) and defined effects (:=), drop variances (~~)
  peA <- parameterEstimates(fitA, boot.ci.type = "perc", standardized = TRUE) %>%
    filter(op %in% c("~", ":=")) %>%
    mutate(Model = "Model A (Productivity)")
  # Same for Model B (peB)
  peB <- parameterEstimates(fitB, boot.ci.type = "perc", standardized = TRUE) %>%
    filter(op %in% c("~", ":=")) %>%
    mutate(Model = "Model B (Critical Thinking)")

  list(
    fitA = fitA,
    fitB = fitB,
    pe   = bind_rows(peA, peB),
    # R-squared: share of each outcome's variance explained | lavaan::lavInspect
    r2A  = lavInspect(fitA, "r2"),
    r2B  = lavInspect(fitB, "r2")
  )
}

# Main analysis: the 81 valid responses
main_res <- run_mediation(df_valid, n_boot = 5000, seed = 20261201)

# Table 6: readable path names with b, SE, beta, p and bootstrap CI | dplyr::transmute
table6_models <- main_res$pe %>%
  transmute(
    Model = Model,
    Path  = case_when(
      label == "a1"        ~ "GAU -> CR (a1)",
      label == "a2"        ~ "GAU -> IO (a2)",
      label == "b1"        ~ "CR -> AP (b1)",
      label == "b2"        ~ "IO -> AP (b2)",
      label == "c_prime" & str_detect(Model, "Model A") ~ "GAU -> AP (direct c')",
      label == "ind_CR"    ~ "Indirect: GAU -> CR -> AP (a1*b1)",
      label == "ind_IO"    ~ "Indirect: GAU -> IO -> AP (a2*b2)",
      label == "ind_total" ~ "Total indirect effect on AP",
      label == "total" & str_detect(Model, "Model A") ~ "Total effect: GAU -> AP (c)",
      label == "a"         ~ "GAU -> CO (a)",
      label == "b"         ~ "CO -> CT (b)",
      label == "c_prime" & str_detect(Model, "Model B") ~ "GAU -> CT (direct c')",
      label == "ind_CO"    ~ "Indirect: GAU -> CO -> CT (a*b)",
      label == "total" & str_detect(Model, "Model B") ~ "Total effect: GAU -> CT (c)",
      TRUE ~ paste(lhs, op, rhs)
    ),
    b         = round(est, 3),
    SE        = round(se, 3),
    beta      = round(std.all, 3),
    p         = round(pvalue, 4),
    CI_95_low = round(ci.lower, 3),
    CI_95_hi  = round(ci.upper, 3)
  )

# Decision rule for every hypothesis: significant if the 95% bootstrap CI
# excludes zero AND the effect has the predicted sign
get_row <- function(tbl, pat) tbl %>% filter(str_detect(Path, fixed(pat))) %>% slice(1)

eval_ci <- function(row, expected_sign = 1) {
  excludes_zero <- (row$CI_95_low > 0 & row$CI_95_hi > 0) || (row$CI_95_low < 0 & row$CI_95_hi < 0)
  sig <- excludes_zero && (sign(row$b) == expected_sign)
  ifelse(sig, "Supported", "Not supported")
}

# Pick each hypothesis row. Internal labels H1-H7c; the paper uses H1a-H3c (docs/V4-PLAN.md)
r_h1   <- get_row(table6_models, "GAU -> CR (a1)")
r_h2   <- get_row(table6_models, "GAU -> IO (a2)")
r_h3   <- get_row(table6_models, "GAU -> CO (a)")
r_h4   <- get_row(table6_models, "CR -> AP (b1)")
r_h5   <- get_row(table6_models, "IO -> AP (b2)")
r_h6   <- get_row(table6_models, "CO -> CT (b)")
r_h7a  <- get_row(table6_models, "Indirect: GAU -> CR -> AP")
r_h7b  <- get_row(table6_models, "Indirect: GAU -> IO -> AP")
r_h7c  <- get_row(table6_models, "Indirect: GAU -> CO -> CT")
r_dirA <- get_row(table6_models, "GAU -> AP (direct")
r_indT <- get_row(table6_models, "Total indirect effect on AP")
r_totA <- get_row(table6_models, "Total effect: GAU -> AP")
r_dirB <- get_row(table6_models, "GAU -> CT (direct")
r_totB <- get_row(table6_models, "Total effect: GAU -> CT")

# Table 7: hypothesis decisions
table7_hypotheses <- tibble(
  H = c("H1", "H2", "H3", "H4", "H5", "H6", "H7a", "H7b", "H7c"),
  Relationship = c(
    "GenAI use -> Cognitive relief (+)",
    "GenAI use -> Information overload (+)",
    "GenAI use -> Cognitive offloading (+)",
    "Cognitive relief -> Academic productivity (+)",
    "Information overload -> Academic productivity (-)",
    "Cognitive offloading -> Critical thinking (-)",
    "GenAI use -> Cognitive relief -> Academic productivity (+)",
    "GenAI use -> Information overload -> Academic productivity (-)",
    "GenAI use -> Cognitive offloading -> Critical thinking (-)"
  ),
  b    = c(r_h1$b, r_h2$b, r_h3$b, r_h4$b, r_h5$b, r_h6$b, r_h7a$b, r_h7b$b, r_h7c$b),
  beta = c(r_h1$beta, r_h2$beta, r_h3$beta, r_h4$beta, r_h5$beta, r_h6$beta, r_h7a$beta, r_h7b$beta, r_h7c$beta),
  Boot_CI = c(
    sprintf("[%.3f, %.3f]", r_h1$CI_95_low, r_h1$CI_95_hi),
    sprintf("[%.3f, %.3f]", r_h2$CI_95_low, r_h2$CI_95_hi),
    sprintf("[%.3f, %.3f]", r_h3$CI_95_low, r_h3$CI_95_hi),
    sprintf("[%.3f, %.3f]", r_h4$CI_95_low, r_h4$CI_95_hi),
    sprintf("[%.3f, %.3f]", r_h5$CI_95_low, r_h5$CI_95_hi),
    sprintf("[%.3f, %.3f]", r_h6$CI_95_low, r_h6$CI_95_hi),
    sprintf("[%.3f, %.3f]", r_h7a$CI_95_low, r_h7a$CI_95_hi),
    sprintf("[%.3f, %.3f]", r_h7b$CI_95_low, r_h7b$CI_95_hi),
    sprintf("[%.3f, %.3f]", r_h7c$CI_95_low, r_h7c$CI_95_hi)
  ),
  Decision = c(
    eval_ci(r_h1,  1),
    eval_ci(r_h2,  1),
    eval_ci(r_h3,  1),
    eval_ci(r_h4,  1),
    eval_ci(r_h5, -1),
    eval_ci(r_h6, -1),
    eval_ci(r_h7a, 1),
    eval_ci(r_h7b, -1),
    eval_ci(r_h7c, -1)
  )
)

# ---- Sensitivity Checks (5,000 bootstrap resamples each) ---------------------
# Robustness checks: rerun both models four ways | lavaan (via run_mediation)
#   1 enrolled students only   2 including the researcher's response
#   3 full 3-item overload and critical thinking scales   4 original form only
sens_enrolled <- run_mediation(df_valid %>% filter(STUDENT != "not_enrolled"), n_boot = 5000, seed = 20261201)
sens_with_res <- run_mediation(df_valid_with_res, n_boot = 5000, seed = 20261201)
sens_full3    <- run_mediation(df_valid, n_boot = 5000, seed = 20261201, io_col = "IO_full", ct_col = "CT_full")
# Responses collected through the duplicate form after the 5 Dec technical failure.
# Their Google response IDs come from the copy's own export in data/raw/form2/.
form2_ids     <- readxl::read_excel("data/raw/form2/BRM Survey Responces.xlsx", sheet = "data_tidy", col_types = "text")$RESPONSE_ID
is_form2      <- function(id) id %in% form2_ids
sens_form1    <- run_mediation(df_valid %>% filter(!is_form2(RESPONSE_ID)), n_boot = 5000, seed = 20261201)

# Same columns as Table 6 for each check
fmt_sens <- function(res, label_name) {
  res$pe %>%
    transmute(
      Sensitivity = label_name,
      Model = Model,
      label = label,
      b = round(est, 3),
      beta = round(std.all, 3),
      p = round(pvalue, 4),
      CI_low = round(ci.lower, 3),
      CI_hi = round(ci.upper, 3)
    )
}

sensitivity_checks <- bind_rows(
  fmt_sens(sens_enrolled, sprintf("Enrolled university students only (n = %d)", sum(df_valid$STUDENT != "not_enrolled"))),
  fmt_sens(sens_with_res, sprintf("Including researcher response (n = %d)", n_with_res)),
  fmt_sens(sens_full3,    sprintf("Full 3-item IO and CT scales (n = %d)", n_valid)),
  fmt_sens(sens_form1,    sprintf("Original form only, excluding duplicate-form responses (n = %d)", sum(!is_form2(df_valid$RESPONSE_ID))))
)

# Predicted sign of each hypothesis, to re-apply the decision rule
hyp_spec_map <- tibble(
  H         = c("H1", "H2", "H3", "H4", "H5", "H6", "H7a", "H7b", "H7c"),
  label     = c("a1", "a2", "a",  "b1", "b2", "b",  "ind_CR", "ind_IO", "ind_CO"),
  mod_pat   = c("Model A", "Model A", "Model B", "Model A", "Model A", "Model B", "Model A", "Model A", "Model B"),
  exp_sign  = c(1, 1, 1, 1, -1, -1, 1, -1, -1)
)

eval_sens_vec <- function(sens_df_one) {
  vapply(seq_len(nrow(hyp_spec_map)), function(i) {
    r <- sens_df_one %>%
      filter(label == hyp_spec_map$label[i], str_detect(Model, hyp_spec_map$mod_pat[i])) %>%
      slice(1)
    excludes_zero <- (r$CI_low > 0 & r$CI_hi > 0) || (r$CI_low < 0 & r$CI_hi < 0)
    sig <- excludes_zero && (sign(r$b) == hyp_spec_map$exp_sign[i])
    ifelse(sig, "Supported", "Not supported")
  }, character(1))
}

# Does each decision stay the same in all four checks? (Invariant = TRUE)
sens_decisions <- tibble(
  H               = hyp_spec_map$H,
  Main            = table7_hypotheses$Decision,
  Enrolled        = eval_sens_vec(fmt_sens(sens_enrolled, "enrolled")),
  With_Researcher = eval_sens_vec(fmt_sens(sens_with_res, "with_res")),
  Full_3Item      = eval_sens_vec(fmt_sens(sens_full3, "full3")),
  Form1_Only      = eval_sens_vec(fmt_sens(sens_form1, "form1"))
) %>%
  mutate(Invariant = (Main == Enrolled) & (Main == With_Researcher) & (Main == Full_3Item) & (Main == Form1_Only))

# Range of b and beta across the checks
sens_range <- function(lbl, mod_pat = NULL) {
  sub <- sensitivity_checks %>% filter(label == lbl)
  if (!is.null(mod_pat)) sub <- sub %>% filter(str_detect(Model, mod_pat))
  list(
    b_min    = min(sub$b),
    b_max    = max(sub$b),
    beta_min = min(sub$beta),
    beta_max = max(sub$beta)
  )
}

sens_ranges <- setNames(
  lapply(seq_len(nrow(hyp_spec_map)), function(i) {
    sens_range(hyp_spec_map$label[i], hyp_spec_map$mod_pat[i])
  }),
  hyp_spec_map$H
)

# ---- 9. Export Clean Data (.xlsx and .sav) -----------------------------------
write_xlsx(
  list(
    # Excel workbook: clean data plus all tables | writexl::write_xlsx
    clean_data            = df_valid,
    screening_summary     = screening_summary,
    table3_profile        = table3_profile,
    table4_reliability    = table4_reliability,
    table5_descriptives   = table5_desc_corr,
    table6_models         = table6_models,
    table7_hypotheses     = table7_hypotheses,
    sensitivity_checks    = sensitivity_checks,
    sensitivity_decisions = sens_decisions
  ),
  path = "data/clean/BRM_Survey_Clean.xlsx"
)

# SPSS file with value labels, so others can rerun the models (e.g. PROCESS) | haven
make_labelled <- function(x, labels_vec, var_label) {
  v <- haven::labelled(as.character(x), labels = setNames(names(labels_vec), unname(labels_vec)))
  attr(v, "label") <- var_label
  v
}

df_sav <- df_valid %>%
  select(-pass_manual, -pass_consent, -pass_student, -pass_screen, -pass_att, -pass_straight, -pass_non_res, -item_sd) %>%
  mutate(
    STUDENT = make_labelled(STUDENT, c(bachelor = "Bachelor's", graduate = "Graduate", not_enrolled = "Non-enrolled learner (18+)"), "Learner status"),
    AI_FREQ = make_labelled(AI_FREQ, c(daily = "Daily", several_week = "Several times/week", weekly = "Weekly", less_weekly = "Less than weekly", never = "Never"), "GenAI usage frequency"),
    GENDER  = make_labelled(GENDER,  c(female = "Female", male = "Male", na = "Prefer not to say"), "Gender"),
    MAJOR   = make_labelled(MAJOR,   c(business_econ = "Business & Economics", humanities_social = "Humanities & Social", science_eng = "Science & Engineering", arts_sports_health = "Arts, Sports & Health", other = "Other"), "Field of study"),
    NATION  = make_labelled(NATION,  c(domestic = "Domestic", international = "International"), "Mobility status"),
    UNIV    = make_labelled(UNIV,    c(keimyung = "Keimyung University", korea_other = "Other university in Korea", outside_korea = "University outside Korea"), "University location")
  )

comp_plain_names <- c(
  GAU = "GenAI Use", CR = "Cognitive Relief", CO = "Cognitive Offloading",
  IO  = "Information Overload", AP = "Academic Productivity", CT = "Critical Thinking"
)
for (nm in names(comp_plain_names)) {
  drp <- rel_summary[[nm]]$dropped
  drp_note <- ifelse(is.na(drp), "", sprintf("; %s dropped", drp))
  attr(df_sav[[nm]], "label") <- sprintf(
    "%s composite (mean of %s%s)",
    comp_plain_names[[nm]], paste(retained_items[[nm]], collapse = ", "), drp_note
  )
}
attr(df_sav$IO_full, "label") <- "Information Overload 3-item sensitivity composite (IO1, IO2, IO4)"
attr(df_sav$CT_full, "label") <- "Critical Thinking 3-item sensitivity composite (CT1, CT2, CT3)"

# Write the .sav file | haven::write_sav
haven::write_sav(df_sav, "data/clean/BRM_Survey_Clean.sav")

# ---- 10. Save full results bundle & generate figures -------------------------
# Every number used in the paper, saved once; paper.qmd reads this file
results_bundle <- list(
  n_raw              = n_raw,
  n_dedup            = n_dedup,
  n_excl_dup         = n_raw - n_dedup,
  n_excl_manual      = n_dedup - sum(df$pass_manual),
  n_excl_consent     = sum(df$pass_manual) - sum(df$pass_consent),
  n_excl_student     = sum(df$pass_consent) - sum(df$pass_student),
  n_excl_screen      = sum(df$pass_student) - sum(df$pass_screen),
  n_excl_att         = sum(df$pass_screen) - sum(df$pass_att),
  n_excl_straight    = sum(df$pass_att) - sum(df$pass_straight),
  n_excl_researcher  = sum(df$pass_straight) - sum(df$pass_non_res),
  min_item_sd        = min_item_sd,
  n_valid            = n_valid,
  n_with_res         = n_with_res,
  n_enrolled         = sum(df_valid$STUDENT != "not_enrolled"),
  n_not_enrolled     = sum(df_valid$STUDENT == "not_enrolled"),
  date_min           = min(as.Date(df_valid$TIMESTAMP)),
  date_max           = max(as.Date(df_valid$TIMESTAMP)),
  screening_summary  = screening_summary,
  profile_raw        = profile_raw,
  table3_profile     = table3_profile,
  prof_stats         = prof_stats,
  table4_reliability = table4_reliability,
  rel_summary        = rel_summary,
  retained_items     = retained_items,
  harman_18_pct      = harman_18_pct,
  harman_16_pct      = harman_16_pct,
  table5_desc_corr   = table5_desc_corr,
  desc_stats         = desc_stats,
  corr_r             = round(corr_res$r, 3),
  corr_p             = corr_res$p,
  table6_models      = table6_models,
  paths              = list(
    h1 = r_h1, h2 = r_h2, h3 = r_h3, h4 = r_h4, h5 = r_h5, h6 = r_h6,
    h7a = r_h7a, h7b = r_h7b, h7c = r_h7c,
    dirA = r_dirA, indT = r_indT, totA = r_totA, dirB = r_dirB, totB = r_totB
  ),
  table7_hypotheses  = table7_hypotheses,
  r2A                = round(main_res$r2A, 3),
  r2B                = round(main_res$r2B, 3),
  sensitivity_checks = sensitivity_checks,
  sens_decisions     = sens_decisions,
  n_form2_raw        = sum(is_form2(raw_df$RESPONSE_ID)),
  n_form2_valid      = sum(is_form2(df_valid$RESPONSE_ID)),
  n_form1_valid      = sum(!is_form2(df_valid$RESPONSE_ID)),
  sens_summary       = list(
    all_match = all(sens_decisions$Invariant),
    ranges    = sens_ranges,
    h1        = sens_ranges$H1,
    h4        = sens_ranges$H4,
    h7a       = sens_ranges$H7a
  )
)

# Save (base R saveRDS), then draw the figures (make_figures.R)
saveRDS(results_bundle, "analysis/output/results.rds")
source("analysis/make_figures.R")

# Short console summary
cat("\n=== ANALYSIS PIPELINE COMPLETE ===\n")
cat("Main Valid N (excl. researcher):", n_valid, "(enrolled:", results_bundle$n_enrolled, "| not_enrolled:", results_bundle$n_not_enrolled, ")\n")
cat("Sensitivity N (incl. researcher):", n_with_res, "\n")
cat("Harman single-factor (18 items):", harman_18_pct, "% | (16 retained items):", harman_16_pct, "%\n")
print(screening_summary)
print(table7_hypotheses)
