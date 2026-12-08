# ==============================================================================
# Figure & Slide-Table Generator (reads analysis/output/results.rds)
# ==============================================================================

suppressPackageStartupMessages({
  library(tidyverse)
})

res <- readRDS("analysis/output/results.rds")

dir.create("paper/figures", recursive = TRUE, showWarnings = FALSE)
dir.create("analysis/output", recursive = TRUE, showWarnings = FALSE)

draw_model_diagram <- function(boxes, arrows_df, title_txt, subtitle_txt, out_paths) {
  p <- ggplot() +
    geom_segment(
      data = arrows_df,
      aes(x = x1, y = y1, xend = x2, yend = y2,
          linetype = lty, color = col, linewidth = lwd),
      arrow = arrow(length = unit(0.24, "cm"), type = "closed")
    ) +
    geom_label(
      data = arrows_df,
      aes(x = lx, y = ly, label = lbl, color = col, fontface = face),
      size = 2.85, fill = "white", linewidth = 0, label.padding = unit(0.12, "lines")
    ) +
    geom_rect(
      data = boxes,
      aes(xmin = xmin, xmax = xmax, ymin = ymin, ymax = ymax,
          fill = fill, color = border),
      linewidth = 0.95
    ) +
    geom_text(
      data = boxes,
      aes(x = (xmin + xmax) / 2, y = (ymin + ymax) / 2, label = label),
      size = 3.45, fontface = "bold", color = "#1a1a1a", lineheight = 1.15
    ) +
    scale_linetype_identity() +
    scale_color_identity() +
    scale_fill_identity() +
    scale_linewidth_identity() +
    coord_cartesian(xlim = c(0, 10.2), ylim = c(0.1, 6.2), expand = FALSE) +
    theme_void(base_size = 12) +
    theme(
      plot.background  = element_rect(fill = "white", color = NA),
      panel.background = element_rect(fill = "white", color = NA),
      plot.margin      = margin(12, 16, 12, 16),
      plot.title       = element_text(face = "bold", size = 13.5, hjust = 0.5, margin = margin(b = 4)),
      plot.subtitle    = element_text(size = 9.0, color = "#444444", hjust = 0.5, lineheight = 1.25, margin = margin(b = 10))
    ) +
    labs(title = title_txt, subtitle = subtitle_txt)

  for (path in out_paths) {
    ggsave(path, plot = p, width = 10.8, height = 6.4, dpi = 300, bg = "white")
  }
}

boxes_base <- tibble(
  id     = c("GAU", "CR", "IO", "CO", "AP", "CT"),
  xmin   = c(0.20, 3.85, 3.85, 3.85, 7.75, 7.75),
  xmax   = c(2.15, 6.05, 6.05, 6.05, 10.00, 10.00),
  ymin   = c(2.55, 4.70, 2.55, 0.45, 3.60, 0.45),
  ymax   = c(3.75, 5.75, 3.60, 1.50, 4.80, 1.50),
  fill   = c("#eef3f8", "#eef7f1", "#fdf2f2", "#fdf2f2", "#f4f1f8", "#f4f1f8"),
  border = c("#2b5c8f", "#2e7d32", "#b71c1c", "#b71c1c", "#5e35b1", "#5e35b1")
)

# ---- Figure 1: Conceptual Model ----------------------------------------------
boxes_fig1 <- boxes_base %>%
  mutate(label = c(
    "Generative AI Use\n(GAU)",
    "Cognitive Relief\n(CR)",
    "Information Overload\n(IO)",
    "Cognitive Offloading\n(CO)",
    "Academic Productivity\n(AP)",
    "Critical Thinking\n(CT)"
  ))

arrows_fig1 <- tibble(
  x1 = c(2.15, 2.15, 2.15, 6.05, 6.05, 6.05),
  y1 = c(3.50, 3.10, 2.75, 5.20, 3.15, 0.98),
  x2 = c(3.85, 3.85, 3.85, 7.75, 7.75, 7.75),
  y2 = c(5.20, 3.10, 1.00, 4.45, 3.95, 0.98),
  lx = c(2.90, 3.00, 2.90, 6.90, 6.90, 6.90),
  ly = c(4.55, 3.38, 1.75, 4.98, 3.38, 1.25),
  lbl = c("H1a (+)", "H2a (+)", "H3a (+)", "H1b (+)", "H2b (-)", "H3b (-)"),
  lty = rep("solid", 6),
  col = c("#1f6f3d", "#9e2a2b", "#9e2a2b", "#1f6f3d", "#9e2a2b", "#9e2a2b"),
  lwd = rep(1.05, 6),
  face = rep("bold", 6)
)

draw_model_diagram(
  boxes_fig1, arrows_fig1,
  "Conceptual Model: Three Routes from Generative AI Use to Academic Outcomes",
  "H1 Relief route: H1a, H1b, H1c (GAU -> CR -> AP, +) | H2 Overload route: H2a, H2b, H2c (GAU -> IO -> AP, -)\nH3 Offloading route: H3a, H3b, H3c (GAU -> CO -> CT, -); direct paths GAU -> AP and GAU -> CT estimated",
  c("paper/figures/fig1_conceptual_model.png")
)

# ---- Figure 2: Empirical Results ---------------------------------------------
p   <- res$paths
r2A <- res$r2A
r2B <- res$r2B
ct_rel_val <- ifelse(
  res$rel_summary$CT$n_items == 2,
  res$rel_summary$CT$spearman_brown,
  res$rel_summary$CT$alpha_final
)
ct_low_rel <- is.na(ct_rel_val) || (ct_rel_val < 0.60)

boxes_fig2 <- boxes_base %>%
  mutate(label = c(
    "Generative AI Use\n(GAU)",
    sprintf("Cognitive Relief\n(CR, R² = %.3f)", r2A[["CR"]]),
    sprintf("Information Overload\n(IO, R² = %.3f)", r2A[["IO"]]),
    sprintf("Cognitive Offloading\n(CO, R² = %.3f)", r2B[["CO"]]),
    sprintf("Academic Productivity\n(AP, R² = %.3f)", r2A[["AP"]]),
    sprintf("Critical Thinking%s\n(CT, R² = %.3f)", ifelse(ct_low_rel, "*", ""), r2B[["CT"]])
  ))

fmt_path_lbl <- function(h, r) {
  sprintf("%s: beta = %.3f\n(b = %.3f [%.3f, %.3f])", h, r$beta, r$b, r$CI_95_low, r$CI_95_hi)
}

is_sig <- function(r, expected_sign) {
  excludes_zero <- (r$CI_95_low > 0 & r$CI_95_hi > 0) || (r$CI_95_low < 0 & r$CI_95_hi < 0)
  excludes_zero && (sign(r$b) == expected_sign)
}

sig_flags <- c(
  is_sig(p$h1, 1), is_sig(p$h2, 1), is_sig(p$h3, 1),
  is_sig(p$h4, 1), is_sig(p$h5, -1), (!ct_low_rel && is_sig(p$h6, -1))
)

arrows_fig2 <- tibble(
  x1 = c(2.15, 2.15, 2.15, 6.05, 6.05, 6.05),
  y1 = c(3.50, 3.10, 2.75, 5.20, 3.15, 0.98),
  x2 = c(3.85, 3.85, 3.85, 7.75, 7.75, 7.75),
  y2 = c(5.20, 3.10, 1.00, 4.45, 3.95, 0.98),
  lx = c(2.90, 3.00, 2.90, 6.90, 6.90, 6.90),
  ly = c(4.65, 3.48, 1.65, 5.10, 3.30, 1.38),
  lbl = c(
    fmt_path_lbl("H1a", p$h1),
    fmt_path_lbl("H2a", p$h2),
    fmt_path_lbl("H3a", p$h3),
    fmt_path_lbl("H1b", p$h4),
    fmt_path_lbl("H2b", p$h5),
    fmt_path_lbl("H3b", p$h6)
  ),
  lty  = ifelse(sig_flags, "solid", "dashed"),
  col  = ifelse(sig_flags, "#1b5e20", "#666666"),
  lwd  = ifelse(sig_flags, 1.25, 0.85),
  face = ifelse(sig_flags, "bold", "plain")
)

ct_sub_note <- ifelse(ct_low_rel, " | *CT reliability below .60 (H3b & H3c not interpretable)", "")
sub_fig2 <- sprintf(
  "N = %d (5,000 percentile bootstrap resamples) | Indirect H1c (CR): b = %.3f [%.3f, %.3f] | H2c (IO): b = %.3f [%.3f, %.3f] | H3c (CO): b = %.3f [%.3f, %.3f]\nModel A direct c' = %.3f [%.3f, %.3f], total c = %.3f [%.3f, %.3f]%s",
  res$n_valid,
  p$h7a$b, p$h7a$CI_95_low, p$h7a$CI_95_hi,
  p$h7b$b, p$h7b$CI_95_low, p$h7b$CI_95_hi,
  p$h7c$b, p$h7c$CI_95_low, p$h7c$CI_95_hi,
  p$dirA$b, p$dirA$CI_95_low, p$dirA$CI_95_hi,
  p$totA$b, p$totA$CI_95_low, p$totA$CI_95_hi,
  ct_sub_note
)

draw_model_diagram(
  boxes_fig2, arrows_fig2,
  "Estimated Path Coefficients and 95% Percentile Bootstrap CIs (Models A and B)",
  sub_fig2,
  c("paper/figures/fig2_results_model.png", "analysis/output/fig2_results_model.png")
)

# ---- Slide-Ready Table 7 Image -----------------------------------------------
h_new <- c(H1 = "H1a", H4 = "H1b", H7a = "H1c", H2 = "H2a", H5 = "H2b", H7b = "H2c",
           H3 = "H3a", H6 = "H3b", H7c = "H3c")
t7_plot_df <- res$table7_hypotheses %>%
  mutate(H = unname(h_new[H]),
         Decision = ifelse(H %in% c("H3b", "H3c") & ct_low_rel, "Not interpretable", Decision)) %>%
  arrange(H) %>%
  mutate(y = rev(seq_len(n())))

p_t7 <- ggplot(t7_plot_df) +
  geom_rect(aes(xmin = 0.4, xmax = 11.6, ymin = y - 0.42, ymax = y + 0.42,
                fill = ifelse(Decision == "Supported", "#eaf4ec", "#f7f7f7")),
            color = "#dddddd", linewidth = 0.4) +
  scale_fill_identity() +
  geom_text(aes(x = 0.6,  y = y, label = H),            hjust = 0, fontface = "bold", size = 3.8) +
  geom_text(aes(x = 1.4,  y = y, label = Relationship), hjust = 0, size = 3.45) +
  geom_text(aes(x = 6.7,  y = y, label = sprintf("%.3f", b)),    hjust = 1, size = 3.5) +
  geom_text(aes(x = 7.7,  y = y, label = sprintf("%.3f", beta)), hjust = 1, size = 3.5) +
  geom_text(aes(x = 8.1,  y = y, label = Boot_CI),      hjust = 0, size = 3.4) +
  geom_text(aes(x = 11.4, y = y, label = Decision,
                color = ifelse(Decision == "Supported", "#1b5e20", "#8b2635")),
            hjust = 1, fontface = "bold", size = 3.6) +
  scale_color_identity() +
  annotate("text", x = c(0.6, 1.4, 6.7, 7.7, 8.1, 11.4), y = 9.75,
           label = c("H", "Hypothesis Path", "b", "beta", "95% Boot CI", "Decision"),
           hjust = c(0, 0, 1, 1, 0, 1), fontface = "bold", size = 3.9, color = "#1a1a1a") +
  annotate("segment", x = 0.4, xend = 11.6, y = 9.45, yend = 9.45, linewidth = 0.8, color = "#333333") +
  xlim(0.3, 11.7) + ylim(0.4, 10.2) +
  theme_void(base_size = 11) +
  theme(
    plot.background = element_rect(fill = "white", color = NA),
    plot.title = element_text(face = "bold", size = 13, hjust = 0.5, margin = margin(t = 8, b = 4))
  ) +
  labs(title = sprintf("Summary of Hypothesis Tests (N = %d, 5,000 Bootstrap Resamples)", res$n_valid))

ggsave("analysis/output/table7_hypotheses.png", plot = p_t7, width = 11, height = 5.4, dpi = 300, bg = "white")
cat("Figures updated.\n")
