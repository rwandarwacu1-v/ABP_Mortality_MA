# =============================================================================
# Summary Forest Plots for ABP Waveform Meta-Analysis (v3)
# Plot 1: Grouped by EXPOSURE (rows = outcomes within each exposure)
# Plot 2: Grouped by OUTCOME (rows = exposures within each outcome)
# =============================================================================

library(ggplot2)
library(dplyr)
library(scales)

base_dir <- "C:/Users/user/Dropbox/ABP_Mortality_Meta analysis/Analysis for extraction"
output_dir <- file.path(base_dir, "data_v4", "output")

data <- read.csv(file.path(output_dir, "forest_plot_summary.csv"),
                 stringsAsFactors = FALSE)

# Drop the SEVR CV Mortality row -- extreme CI (0.18-65.68) distorts axis
data <- data %>% filter(!(Exposure == "SEVR" & Outcome == "CV Mortality"))

cat("Total meta-analyses to plot:", nrow(data), "\n")

# =============================================================================
# Shared helpers
# =============================================================================

data <- data %>%
  mutate(
    hr_ci_label = sprintf("%.2f (%.2f\u2013%.2f)", Pooled_HR, CI_Lower, CI_Upper),
    n_label     = sprintf("n=%d", N_Studies),
    i2_label    = sprintf("%.0f%%", I2),
    is_significant = (CI_Lower > 1) | (CI_Upper < 1)
  )

exposure_order <- c(
  "AIx", "AP", "Pb", "Pf", "Central PP", "Reflection Magnitude",
  "Arterial Compliance", "Distensibility", "PTT", "SEVR",
  "PWV", "cfPWV", "aPWV", "baPWV", "Other"
)

outcome_order <- c(
  "All Cause Mortality", "CV Mortality", "CV Events",
  "MACE", "Composite", "Heart Failure"
)

exposure_colors <- c(
  "AIx"                  = "#2166AC",
  "AP"                   = "#4393C3",
  "Pb"                   = "#762A83",
  "Pf"                   = "#9970AB",
  "Central PP"           = "#D6604D",
  "Reflection Magnitude" = "#B2182B",
  "Arterial Compliance"  = "#1B7837",
  "Distensibility"       = "#4DAF4A",
  "PTT"                  = "#FF7F00",
  "SEVR"                 = "#A65628",
  "PWV"                  = "#E7298A",
  "cfPWV"                = "#E78AC3",
  "aPWV"                 = "#FC8D62",
  "baPWV"                = "#8DA0CB",
  "Other"                = "#999999"
)

outcome_colors <- c(
  "All Cause Mortality" = "#D73027",
  "CV Mortality"        = "#F46D43",
  "CV Events"           = "#4575B4",
  "MACE"                = "#74ADD1",
  "Composite"           = "#8073AC",
  "Heart Failure"       = "#1B7837"
)

forest_theme <- function() {
  theme_minimal(base_size = 11) +
  theme(
    axis.text.y        = element_text(hjust = 1, size = 8.5),
    axis.ticks.y       = element_blank(),
    axis.line.x        = element_line(color = "grey40", linewidth = 0.5),
    axis.ticks.x       = element_line(color = "grey40"),
    panel.grid.major.y = element_blank(),
    panel.grid.minor   = element_blank(),
    panel.grid.major.x = element_line(color = "grey90", linewidth = 0.3),
    legend.position    = "bottom",
    legend.box         = "vertical",
    legend.margin      = margin(t = 10),
    legend.text        = element_text(size = 8),
    plot.title         = element_text(face = "bold", size = 13, hjust = 0),
    plot.subtitle      = element_text(size = 10, hjust = 0, color = "grey40"),
    plot.caption       = element_text(size = 7.5, hjust = 0, color = "grey50"),
    plot.margin        = margin(t = 20, r = 20, b = 20, l = 10)
  )
}

# =============================================================================
# PLOT 1: Grouped by EXPOSURE
# =============================================================================

build_exposure_plot <- function(data) {

  exp_levels <- intersect(exposure_order, unique(data$Exposure))
  out_levels <- intersect(outcome_order, unique(data$Outcome))

  df <- data %>%
    filter(Exposure %in% exp_levels, Outcome %in% out_levels) %>%
    mutate(
      Exposure = factor(Exposure, levels = rev(exp_levels)),
      Outcome  = factor(Outcome,  levels = out_levels)
    ) %>%
    arrange(Exposure, Outcome)

  # Build row positions: header row for each group, then data rows, then a gap
  header_gap <- 0.6  # space between header and first data row
  group_gap  <- 1.0  # space between groups

  row_labels <- character(0)    # y-axis labels (headers + data)
  row_positions <- numeric(0)   # y positions
  row_is_header <- logical(0)   # TRUE for group headers
  data_row_map <- integer(0)    # maps data rows to df row index

  cursor <- 1
  for (exp in rev(exp_levels)) {
    grp_idx <- which(df$Exposure == exp)
    if (length(grp_idx) == 0) next

    # Header row
    row_labels    <- c(row_labels, as.character(exp))
    row_positions <- c(row_positions, cursor)
    row_is_header <- c(row_is_header, TRUE)
    data_row_map  <- c(data_row_map, NA)
    cursor <- cursor + header_gap

    # Data rows
    for (i in seq_along(grp_idx)) {
      row_labels    <- c(row_labels, paste0("    ", as.character(df$Outcome[grp_idx[i]])))
      row_positions <- c(row_positions, cursor)
      row_is_header <- c(row_is_header, FALSE)
      data_row_map  <- c(data_row_map, grp_idx[i])
      cursor <- cursor + 1
    }
    cursor <- cursor + group_gap
  }

  # Build a plotting data frame for data rows only
  data_idx <- which(!row_is_header)
  plot_df <- df[data_row_map[data_idx], ]
  plot_df$row_position <- row_positions[data_idx]

  # Build label df for y-axis (all rows)
  label_df <- data.frame(
    pos   = row_positions,
    label = row_labels,
    is_header = row_is_header,
    stringsAsFactors = FALSE
  )

  x_min <- 0.5
  x_max <- 4
  x_ann <- x_max * 1.15
  x_n   <- x_max * 1.75
  x_i2  <- x_max * 2.05

  # Blank out header labels on y-axis (they'll be annotated as bold text)
  y_labels <- ifelse(label_df$is_header, "", label_df$label)

  p <- ggplot(plot_df, aes(x = Pooled_HR, y = row_position)) +
    geom_vline(xintercept = 1, linetype = "dashed", color = "grey40", linewidth = 0.5) +

    # Horizontal separator lines between groups (above each header)
    geom_hline(
      yintercept = row_positions[row_is_header] + 0.55,
      color = "grey85", linewidth = 0.3
    ) +

    geom_errorbarh(
      aes(xmin = pmax(CI_Lower, x_min * 0.26),
          xmax = pmin(CI_Upper, x_max),
          color = Exposure),
      height = 0.25, linewidth = 0.7
    ) +
    geom_point(
      aes(size = N_Studies, color = Exposure, shape = is_significant),
      fill = "white"
    ) +
    geom_text(aes(label = hr_ci_label, x = x_ann),
              hjust = 0, size = 2.6, color = "grey20") +
    geom_text(aes(label = n_label, x = x_n),
              hjust = 0, size = 2.6, color = "grey40") +
    geom_text(aes(label = i2_label, x = x_i2),
              hjust = 0, size = 2.6, color = "grey40") +
    scale_x_log10(
      limits = c(x_min * 0.25, x_max * 2.4),
      breaks = c(0.5, 1, 2, 4),
      labels = c("0.5", "1", "2", "4"),
      expand = c(0, 0)
    ) +
    scale_y_continuous(
      breaks = label_df$pos,
      labels = y_labels,
      expand = expansion(add = c(1, 2))
    ) +
    scale_color_manual(values = exposure_colors, guide = "none") +
    scale_size_continuous(range = c(2, 6), name = "N Studies") +
    scale_shape_manual(
      values = c("TRUE" = 16, "FALSE" = 1),
      name = "Significant",
      labels = c("TRUE" = "Yes (CI excludes 1)", "FALSE" = "No")
    ) +
    labs(
      title    = "Arterial Waveform Parameters and Cardiovascular Outcomes",
      subtitle = "Pooled hazard ratios from random-effects meta-analyses, grouped by exposure",
      x = "Hazard Ratio (95% CI, log scale)",
      y = NULL,
      caption = paste0(
        "AIx = Augmentation Index; AP = Augmentation Pressure; Pb = Backward Pressure Wave; ",
        "Pf = Forward Pressure Wave; Central PP = Central Pulse Pressure\n",
        "PTT = Pulse Transit Time; SEVR = Subendocardial Viability Ratio; ",
        "PWV = Pulse Wave Velocity; cfPWV = Carotid-Femoral PWV; ",
        "aPWV = Aortic PWV; baPWV = Brachial-Ankle PWV"
      )
    ) +
    forest_theme() +
    theme(
      axis.text.y = element_text(hjust = 1, size = 8.5)
    ) +
    coord_cartesian(clip = "off") +
    # Bold group headers on the y-axis (annotated text at left edge)
    annotate("text",
             x = rep(x_min * 0.25, sum(row_is_header)),
             y = row_positions[row_is_header],
             label = row_labels[row_is_header],
             hjust = 0, fontface = "bold", size = 3.2, color = "grey10") +
    # Column headers above the top row
    annotate("text", x = x_ann, y = max(row_positions) + 1.5,
             label = "HR (95% CI)", hjust = 0, fontface = "bold", size = 2.8) +
    annotate("text", x = x_n, y = max(row_positions) + 1.5,
             label = "N", hjust = 0, fontface = "bold", size = 2.8) +
    annotate("text", x = x_i2, y = max(row_positions) + 1.5,
             label = expression(I^2), hjust = 0, fontface = "bold", size = 2.8)

  list(plot = p, n_yrows = length(row_positions))
}

# =============================================================================
# PLOT 2: Grouped by OUTCOME
# =============================================================================

build_outcome_plot <- function(data) {

  out_levels <- intersect(outcome_order, unique(data$Outcome))
  exp_levels <- intersect(exposure_order, unique(data$Exposure))

  df <- data %>%
    filter(Exposure %in% exp_levels, Outcome %in% out_levels) %>%
    mutate(
      Outcome  = factor(Outcome,  levels = rev(out_levels)),
      Exposure = factor(Exposure, levels = exp_levels)
    ) %>%
    arrange(Outcome, Exposure)

  header_gap <- 0.6
  group_gap  <- 1.0

  row_labels    <- character(0)
  row_positions <- numeric(0)
  row_is_header <- logical(0)
  data_row_map  <- integer(0)

  cursor <- 1
  for (outc in rev(out_levels)) {
    grp_idx <- which(df$Outcome == outc)
    if (length(grp_idx) == 0) next

    row_labels    <- c(row_labels, as.character(outc))
    row_positions <- c(row_positions, cursor)
    row_is_header <- c(row_is_header, TRUE)
    data_row_map  <- c(data_row_map, NA)
    cursor <- cursor + header_gap

    for (i in seq_along(grp_idx)) {
      row_labels    <- c(row_labels, paste0("    ", as.character(df$Exposure[grp_idx[i]])))
      row_positions <- c(row_positions, cursor)
      row_is_header <- c(row_is_header, FALSE)
      data_row_map  <- c(data_row_map, grp_idx[i])
      cursor <- cursor + 1
    }
    cursor <- cursor + group_gap
  }

  data_idx <- which(!row_is_header)
  plot_df <- df[data_row_map[data_idx], ]
  plot_df$row_position <- row_positions[data_idx]

  label_df <- data.frame(
    pos   = row_positions,
    label = row_labels,
    is_header = row_is_header,
    stringsAsFactors = FALSE
  )

  x_min <- 0.5
  x_max <- 4
  x_ann <- x_max * 1.15
  x_n   <- x_max * 1.75
  x_i2  <- x_max * 2.05

  y_labels <- ifelse(label_df$is_header, "", label_df$label)

  p <- ggplot(plot_df, aes(x = Pooled_HR, y = row_position)) +
    geom_vline(xintercept = 1, linetype = "dashed", color = "grey40", linewidth = 0.5) +

    geom_hline(
      yintercept = row_positions[row_is_header] + 0.55,
      color = "grey85", linewidth = 0.3
    ) +

    geom_errorbarh(
      aes(xmin = pmax(CI_Lower, x_min * 0.26),
          xmax = pmin(CI_Upper, x_max),
          color = Outcome),
      height = 0.25, linewidth = 0.7
    ) +
    geom_point(
      aes(size = N_Studies, color = Outcome, shape = is_significant),
      fill = "white"
    ) +
    geom_text(aes(label = hr_ci_label, x = x_ann),
              hjust = 0, size = 2.6, color = "grey20") +
    geom_text(aes(label = n_label, x = x_n),
              hjust = 0, size = 2.6, color = "grey40") +
    geom_text(aes(label = i2_label, x = x_i2),
              hjust = 0, size = 2.6, color = "grey40") +
    scale_x_log10(
      limits = c(x_min * 0.25, x_max * 2.4),
      breaks = c(0.5, 1, 2, 4),
      labels = c("0.5", "1", "2", "4"),
      expand = c(0, 0)
    ) +
    scale_y_continuous(
      breaks = label_df$pos,
      labels = y_labels,
      expand = expansion(add = c(1, 2))
    ) +
    scale_color_manual(values = outcome_colors, guide = "none") +
    scale_size_continuous(range = c(2, 6), name = "N Studies") +
    scale_shape_manual(
      values = c("TRUE" = 16, "FALSE" = 1),
      name = "Significant",
      labels = c("TRUE" = "Yes (CI excludes 1)", "FALSE" = "No")
    ) +
    labs(
      title    = "Arterial Waveform Parameters and Cardiovascular Outcomes",
      subtitle = "Pooled hazard ratios from random-effects meta-analyses, grouped by outcome",
      x = "Hazard Ratio (95% CI, log scale)",
      y = NULL,
      caption = paste0(
        "CV = Cardiovascular; MACE = Major Adverse Cardiovascular Events\n",
        "AIx = Augmentation Index; AP = Augmentation Pressure; Pb = Backward Pressure Wave; ",
        "Pf = Forward Pressure Wave; Central PP = Central Pulse Pressure; ",
        "PWV = Pulse Wave Velocity"
      )
    ) +
    forest_theme() +
    theme(
      axis.text.y = element_text(hjust = 1, size = 8.5)
    ) +
    coord_cartesian(clip = "off") +
    # Bold group headers
    annotate("text",
             x = rep(x_min * 0.25, sum(row_is_header)),
             y = row_positions[row_is_header],
             label = row_labels[row_is_header],
             hjust = 0, fontface = "bold", size = 3.2, color = "grey10") +
    annotate("text", x = x_ann, y = max(row_positions) + 1.5,
             label = "HR (95% CI)", hjust = 0, fontface = "bold", size = 2.8) +
    annotate("text", x = x_n, y = max(row_positions) + 1.5,
             label = "N", hjust = 0, fontface = "bold", size = 2.8) +
    annotate("text", x = x_i2, y = max(row_positions) + 1.5,
             label = expression(I^2), hjust = 0, fontface = "bold", size = 2.8)

  list(plot = p, n_yrows = length(row_positions))
}

# =============================================================================
# Generate and save
# =============================================================================

res1 <- build_exposure_plot(data)
height_1 <- max(8, 2 + res1$n_yrows * 0.38)

ggsave(file.path(output_dir, "summary_by_exposure.png"),
       plot = res1$plot, width = 13, height = height_1, dpi = 300, bg = "white")
tryCatch(
  ggsave(file.path(output_dir, "summary_by_exposure.pdf"),
         plot = res1$plot, width = 13, height = height_1, device = pdf),
  error = function(e) cat("  PDF save failed (file locked?):", e$message, "\n")
)

cat("Saved summary_by_exposure.png (", res1$n_yrows, "y-rows,",
    round(height_1, 1), "in tall)\n")

res2 <- build_outcome_plot(data)
height_2 <- max(8, 2 + res2$n_yrows * 0.38)

ggsave(file.path(output_dir, "summary_by_outcome.png"),
       plot = res2$plot, width = 13, height = height_2, dpi = 300, bg = "white")
tryCatch(
  ggsave(file.path(output_dir, "summary_by_outcome.pdf"),
         plot = res2$plot, width = 13, height = height_2, device = pdf),
  error = function(e) cat("  PDF save failed (file locked?):", e$message, "\n")
)

cat("Saved summary_by_outcome.png and .pdf (", res2$n_yrows, "y-rows,",
    round(height_2, 1), "in tall)\n")

cat("\nDone. Output directory:", output_dir, "\n")
