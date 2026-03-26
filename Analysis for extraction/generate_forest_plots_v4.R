# =============================================================================
# Forest Plot Generation for ABP Waveform and CVD Outcomes Meta-Analysis (v3)
# Uses data extracted from data_elicit_v3.xlsx into data_v3/ directory
# =============================================================================

# -----------------------------------------------------------------------------
# 1. Setup and Libraries
# -----------------------------------------------------------------------------
library(metafor)

# -----------------------------------------------------------------------------
# 2. Configuration
# -----------------------------------------------------------------------------
base_dir <- "C:/Users/user/Dropbox/ABP_Mortality_Meta analysis/Analysis for extraction"
input_dir <- file.path(base_dir, "data_v4")
output_dir <- file.path(base_dir, "data_v4", "output")

if (!dir.exists(output_dir)) {
  dir.create(output_dir, recursive = TRUE)
}

csv_files <- list.files(input_dir, pattern = "\\.csv$", full.names = TRUE)

cat("Found", length(csv_files), "CSV files to process\n")

# -----------------------------------------------------------------------------
# 3. Helper Functions
# -----------------------------------------------------------------------------

extract_first_author <- function(authors) {
  if (is.na(authors) || authors == "" || authors == "-") {
    return("Unknown")
  }
  first <- strsplit(as.character(authors), "[,;]")[[1]][1]
  words <- trimws(strsplit(first, "\\s+")[[1]])
  if (length(words) >= 1) {
    return(words[1])
  }
  return("Unknown")
}

# Extract year from DOI or title (v3 has no explicit year column)
extract_year <- function(doi, title) {
  # Try to find a 4-digit year in the DOI or title
  if (!is.na(doi) && doi != "") {
    m <- regmatches(doi, regexpr("(19|20)\\d{2}", doi))
    if (length(m) > 0) return(m[1])
  }
  if (!is.na(title) && title != "") {
    m <- regmatches(title, gregexpr("(19|20)\\d{2}", title))[[1]]
    if (length(m) > 0) return(tail(m, 1))
  }
  return("")
}

format_exposure <- function(exp) {
  exp <- gsub("_", " ", exp)
  exp_lower <- tolower(exp)
  lookup <- c(
    "pwv" = "PWV", "bapwv" = "baPWV", "cfpwv" = "cfPWV",
    "epwv" = "ePWV", "apwv" = "aPWV", "hapwv" = "haPWV",
    "aix" = "AIx", "abi" = "ABI", "cavi" = "CAVI",
    "central pp" = "Central PP", "pb" = "Pb", "pf" = "Pf",
    "ap" = "AP", "rm" = "RM", "ptt" = "PTT", "sevr" = "SEVR",
    "reflection magnitude" = "Reflection Magnitude",
    "reflection index" = "Reflection Index",
    "arterial compliance" = "Arterial Compliance",
    "dvp indices" = "DVP Indices",
    "distensibility" = "Distensibility",
    "excess pressure" = "Excess Pressure",
    "pp amplification" = "PP Amplification",
    "other" = "Other"
  )
  if (exp_lower %in% names(lookup)) return(lookup[exp_lower])
  paste0(toupper(substring(exp, 1, 1)), substring(exp, 2))
}

format_outcome <- function(out) {
  out <- gsub("_", " ", out)
  words <- strsplit(out, " ")[[1]]
  words <- sapply(words, function(w) {
    if (toupper(w) %in% c("CV", "CHD", "MACE", "MI")) {
      return(toupper(w))
    }
    paste0(toupper(substring(w, 1, 1)), substring(w, 2))
  })
  paste(words, collapse = " ")
}

mlabfun <- function(text, x) {
  list(bquote(paste(.(text),
                    " (Q = ", .(formatC(x$QE, digits=2, format="f")),
                    ", df = ", .(x$k - x$p), ", ",
                    "p = ", .(formatC(x$QEp, digits=3, format="f")), "; ",
                    I^2, " = ", .(formatC(x$I2, digits=1, format="f")), "%, ",
                    tau^2, " = ", .(formatC(x$tau2, digits=3, format="f")), ")")))
}

standardize_scaling <- function(scaling) {
  scaling <- tolower(scaling)
  if (grepl("per sd|per 1-sd|per 1 sd|per standard", scaling)) return("Per SD increase")
  if (grepl("threshold|above|below", scaling)) return("Threshold comparison")
  if (grepl("quantile|quartile|tertile", scaling)) return("Quantile comparison")
  if (grepl("per unit|per 1 m|per m/s|per 10|per 100|per 200|per 500|per 3", scaling)) return("Per unit increase")
  if (grepl("continuous", scaling)) return("Per unit increase")
  return("Other")
}

# -----------------------------------------------------------------------------
# 4. Main Forest Plot Function
# -----------------------------------------------------------------------------

create_forest_plot <- function(csv_file, output_dir) {
  
  filename <- basename(csv_file)
  filename_base <- gsub("\\.csv$", "", filename)
  
  # Parse exposure and outcome from filename
  known_exposures <- c("aix", "ap", "arterial_compliance", "bapwv", "cavi",
                       "central_pp", "cfpwv", "distensibility", "dvp_indices",
                       "epwv", "apwv", "hapwv", "excess_pressure", "other",
                       "pb", "pf", "pp_amplification", "ptt", "pwv",
                       "reflection_index", "reflection_magnitude", "sevr")
  
  exposure_raw <- NA
  outcome_raw <- NA
  for (exp in sort(known_exposures, decreasing = TRUE)) {
    if (startsWith(filename_base, paste0(exp, "_"))) {
      exposure_raw <- exp
      outcome_raw <- substring(filename_base, nchar(exp) + 2)
      break
    }
  }
  
  if (is.na(exposure_raw)) {
    parts <- strsplit(filename_base, "_", fixed = FALSE)[[1]]
    exposure_raw <- parts[1]
    outcome_raw <- paste(parts[-1], collapse = "_")
  }
  
  exposure_display <- format_exposure(exposure_raw)
  outcome_display <- format_outcome(outcome_raw)
  
  cat("Processing:", exposure_display, "+", outcome_display, "\n")
  
  data <- tryCatch({
    read.csv(csv_file, stringsAsFactors = FALSE)
  }, error = function(e) {
    cat("  Error reading file:", e$message, "\n")
    return(NULL)
  })
  
  if (is.null(data) || nrow(data) == 0) {
    cat("  Skipping - no data\n")
    return(NULL)
  }
  
  # Create study labels
  data$year <- mapply(extract_year, data$doi, data$title)
  data$short_title <- sapply(data$title, function(t) {
    words <- strsplit(trimws(t), "\\s+")[[1]]
    paste(head(words, 4), collapse = " ")
  })
  data$study_label <- ifelse(data$year != "",
                             paste0(data$short_title, " (", data$year, ")"),
                             data$short_title)
  
  # Standardize and coerce columns
  data$scaling_std <- sapply(data$scaling, standardize_scaling)
  data$effect_measure <- toupper(trimws(as.character(data$effect_measure)))
  data$estimate <- as.numeric(data$estimate)
  data$ci_lower <- as.numeric(data$ci_lower)
  data$ci_upper <- as.numeric(data$ci_upper)
  data$sample_size <- as.numeric(data$sample_size)
  
  # Filter valid ratio-scale estimates
  valid_idx <- !is.na(data$estimate) & data$estimate > 0 &
    !is.na(data$ci_lower) & data$ci_lower > 0 &
    !is.na(data$ci_upper) & data$ci_upper > 0
  
  df <- data[valid_idx, ]
  
  if (nrow(df) == 0) {
    cat("  Skipping - no valid data after filtering\n")
    return(NULL)
  }
  
  # Calculate effect sizes on log scale
  df$yi <- log(df$estimate)
  df$sei <- (log(df$ci_upper) - log(df$ci_lower)) / (2 * 1.96)
  
  valid_es <- is.finite(df$yi) & is.finite(df$sei) & df$sei > 0
  df <- df[valid_es, ]
  
  if (nrow(df) < 2) {
    cat("  Skipping - fewer than 2 valid studies after filtering\n")
    return(NULL)
  }
  
  cat("  Valid studies:", nrow(df), "\n")
  
  # Overall model
  res_overall <- tryCatch({
    rma(yi = yi, sei = sei, data = df, method = "REML")
  }, error = function(e) {
    cat("  Error fitting model:", e$message, "\n")
    return(NULL)
  })
  
  if (is.null(res_overall)) {
    return(NULL)
  }
  
  pooled_est <- exp(res_overall$b[1])
  pooled_ci <- exp(c(res_overall$ci.lb, res_overall$ci.ub))
  
  measure_label <- paste(unique(df$effect_measure), collapse = "/")
  
  cat("  Pooled estimate:", measure_label, "=", round(pooled_est, 2),
      "(95% CI:", round(pooled_ci[1], 2), "-", round(pooled_ci[2], 2), ")\n")
  cat("  I-squared =", round(res_overall$I2, 1), "%\n")
  
  # Subgroups
  df$subgroup <- factor(df$scaling_std)
  sub_counts <- table(df$subgroup)
  valid_subgroups <- names(sub_counts[sub_counts >= 2])
  
  sub_models <- list()
  if (length(valid_subgroups) > 1) {
    for (g in valid_subgroups) {
      sub_data <- df[df$subgroup == g, ]
      if (nrow(sub_data) >= 2) {
        sub_models[[g]] <- tryCatch({
          rma(yi = yi, sei = sei, data = sub_data, method = "REML")
        }, error = function(e) NULL)
      }
    }
  }
  
  n_studies <- nrow(df)
  n_valid_subgroups <- length(sub_models)
  
  # Right-side display columns
  study_est_ci <- sprintf("%.2f [%.2f, %.2f]",
                          df$estimate,
                          df$ci_lower,
                          df$ci_upper)
  
  effect_col <- ifelse(is.na(df$effect_measure) | df$effect_measure == "",
                       measure_label,
                       df$effect_measure)
  
  n_col <- ifelse(is.na(df$sample_size), "", as.character(df$sample_size))
  
  # Figure size
  plot_height <- max(8, 3 + n_studies * 0.38 + n_valid_subgroups * 1.6)
  plot_width <- 17
  
  output_file <- file.path(output_dir, paste0(filename_base, "_forest.jpg"))
  
  jpeg(output_file,
       width = plot_width, height = plot_height,
       units = "in", res = 300, quality = 95)
  
  par(mar = c(4, 5, 4, 2))
  
  if (n_valid_subgroups > 1) {
    
    # IMPORTANT:
    # Use ALL subgroup levels present in df for study ordering/layout,
    # not only the valid_subgroups with >=2 studies.
    subgroup_order <- names(sort(table(df$subgroup), decreasing = FALSE))
    ord <- order(df$subgroup)
    
    k_by <- table(df$subgroup[ord])
    gap <- 4
    start_row <- 5
    
    rows <- integer(0)
    header_rows <- numeric(0)
    diamond_rows <- numeric(0)
    
    cursor <- start_row
    for (g in names(k_by)) {
      kg <- as.integer(k_by[g])
      r <- rev(seq(cursor, cursor + kg - 1))
      rows <- c(rows, r)
      header_rows <- c(header_rows, max(r) + 1.2)
      diamond_rows <- c(diamond_rows, min(r) - 1.5)
      cursor <- cursor + kg + gap
    }
    
    ylim_top <- max(header_rows) + 3
    ylim_bot <- -4
    
    all_estimates <- exp(c(df$yi - 1.96 * df$sei,
                           df$yi + 1.96 * df$sei,
                           res_overall$ci.lb,
                           res_overall$ci.ub))
    
    xlim_min <- max(0.1, min(all_estimates, na.rm = TRUE) * 0.7)
    xlim_max <- min(50, max(all_estimates, na.rm = TRUE) * 1.8)
    
    possible_ticks <- c(0.25, 0.5, 0.75, 1, 1.5, 2, 3, 5, 10, 20)
    at_ticks <- possible_ticks[possible_ticks >= xlim_min & possible_ticks <= xlim_max]
    if (length(at_ticks) < 3) at_ticks <- c(0.5, 0.75, 1, 1.5, 2, 3)
    
    forest(res_overall,
           slab = df$study_label[ord],
           xlab = paste0("Effect Estimate (", measure_label, ")"),
           atransf = exp,
           refline = 0,
           order = ord,
           rows = rows,
           ylim = c(ylim_bot, ylim_top),
           xlim = c(log(xlim_min * 0.08), log(xlim_max * 12)),
           alim = log(c(xlim_min, xlim_max)),
           at = log(at_ticks),
           ilab = cbind(effect_col[ord], n_col[ord], study_est_ci[ord]),
           ilab.xpos = c(log(xlim_min * 0.20),
                         log(xlim_min * 0.42),
                         log(xlim_max * 3.10)),
           cex = 0.72,
           psize = 1,
           addfit = FALSE,
           addpred = FALSE,
           mlab = "",
           header = c("Study", ""))
    
    # Column headers
    op <- par(cex = 0.78, font = 2)
    text(log(xlim_min * 0.20), ylim_top - 0.2, "Measure", pos = 4)
    text(log(xlim_min * 0.42), ylim_top - 0.2, "N", pos = 4)
    text(log(xlim_max * 3.10), ylim_top - 0.2, "Estimate [95% CI]", pos = 4)
    par(op)
    
    # Subgroup headers and subgroup diamonds
    x_header <- par("usr")[1] + 0.01 * diff(par("usr")[1:2])
    
    for (i in seq_along(names(k_by))) {
      g <- names(k_by)[i]
      text(x_header, header_rows[i], pos = 4, g, font = 2, cex = 0.85)
      
      # Only add a subgroup pooled diamond if that subgroup has a model
      if (g %in% names(sub_models) && !is.null(sub_models[[g]])) {
        addpoly(sub_models[[g]],
                row = diamond_rows[i],
                atransf = exp,
                cex = 0.75,
                mlab = mlabfun(paste0("RE (", g, ")"), sub_models[[g]]))
      }
    }
    
    # Overall pooled diamond
    overall_row <- ylim_bot + 1
    addpoly(res_overall,
            row = overall_row,
            atransf = exp,
            cex = 0.8,
            mlab = mlabfun("RE Model (Overall)", res_overall))
    
  } else {
    
    all_estimates <- exp(c(df$yi - 1.96 * df$sei, df$yi + 1.96 * df$sei,
                           res_overall$ci.lb, res_overall$ci.ub))
    xlim_min <- max(0.1, min(all_estimates, na.rm = TRUE) * 0.7)
    xlim_max <- min(50, max(all_estimates, na.rm = TRUE) * 1.8)
    
    possible_ticks <- c(0.25, 0.5, 0.75, 1, 1.5, 2, 3, 5, 10, 20)
    at_ticks <- possible_ticks[possible_ticks >= xlim_min & possible_ticks <= xlim_max]
    if (length(at_ticks) < 3) at_ticks <- c(0.5, 0.75, 1, 1.5, 2, 3)
    
    forest(res_overall,
           slab = df$study_label,
           xlab = paste0("Effect Estimate (", measure_label, ")"),
           atransf = exp,
           refline = 0,                    # log(1) = 0; displays visually at 1
           cex = 0.75,
           psize = 1,
           xlim = c(log(xlim_min * 0.08), log(xlim_max * 12)),
           alim = log(c(xlim_min, xlim_max)),
           at = log(at_ticks),
           ilab = cbind(effect_col, n_col, study_est_ci),
           ilab.xpos = c(log(xlim_min * 0.20),
                         log(xlim_min * 0.42),
                         log(xlim_max * 3.10)),
           addpred = TRUE,
           mlab = mlabfun("RE Model", res_overall),
           header = c("Study", ""))
    
    usr <- par("usr")
    op <- par(cex = 0.8, font = 2)
    text(log(xlim_min * 0.20), usr[4] - 0.2, "Measure", pos = 4)
    text(log(xlim_min * 0.42), usr[4] - 0.2, "N", pos = 4)
    text(log(xlim_max * 3.10), usr[4] - 0.2, "Estimate [95% CI]", pos = 4)
    par(op)
  }
  
  title(main = paste0("Association Between ", exposure_display, " and ", outcome_display),
        cex.main = 1.3, font.main = 2, line = 1)
  
  mtext(paste0("(", n_studies, " studies, ", max(1, n_valid_subgroups), " scaling categories)"),
        side = 3, line = 0, cex = 0.9)
  
  dev.off()
  
  cat("  Saved:", output_file, "\n\n")
  
  return(list(
    exposure = exposure_display,
    outcome = outcome_display,
    n_studies = n_studies,
    n_valid = nrow(df),
    pooled_hr = pooled_est,
    ci_lower = pooled_ci[1],
    ci_upper = pooled_ci[2],
    i2 = res_overall$I2,
    output_file = output_file
  ))
}

# -----------------------------------------------------------------------------
# 5. Main Loop
# -----------------------------------------------------------------------------

cat("\n========================================\n")
cat("Starting Forest Plot Generation (v3 data)\n")
cat("========================================\n\n")

results <- list()

for (csv_file in csv_files) {
  result <- create_forest_plot(csv_file, output_dir)
  if (!is.null(result)) {
    results[[length(results) + 1]] <- result
  }
}

# -----------------------------------------------------------------------------
# 6. Summary Report
# -----------------------------------------------------------------------------

cat("\n========================================\n")
cat("Summary Report\n")
cat("========================================\n\n")

if (length(results) > 0) {
  summary_df <- do.call(rbind, lapply(results, function(r) {
    data.frame(
      Exposure = r$exposure,
      Outcome = r$outcome,
      N_Studies = r$n_studies,
      Pooled_HR = round(r$pooled_hr, 2),
      CI_Lower = round(r$ci_lower, 2),
      CI_Upper = round(r$ci_upper, 2),
      I2 = round(r$i2, 1),
      stringsAsFactors = FALSE
    )
  }))
  
  print(summary_df)
  
  summary_file <- file.path(output_dir, "forest_plot_summary.csv")
  write.csv(summary_df, summary_file, row.names = FALSE)
  cat("\nSummary saved to:", summary_file, "\n")
}

cat("\n========================================\n")
cat("Completed!", length(results), "forest plots generated\n")
cat("Output directory:", output_dir, "\n")
cat("========================================\n")
