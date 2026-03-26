# Plan: Automated Forest Plot Generation for All Exposure-Outcome Pairs

## Objective
Generate forest plots for each exposure-outcome pair from extracted CSV files, and create summary visualizations grouped by exposure and outcome.

## Input Files
- **Source data**: `Extraction_ready_data.xlsx`
- **Extracted data**: 77 CSV files in `data_v4/` directory
- Each CSV represents an exposure-outcome pair with study-level data

## Output
- **Directory**: `data_v4/output/`
- **Individual forest plots**: JPG images, one per exposure-outcome pair
- **Summary visualizations**: PNG/PDF files grouped by exposure and outcome
- **Naming convention**: `{exposure}_{outcome}_forest.jpg`
- **Summary statistics**: `forest_plot_summary.csv`

## Column Mapping

| CSV Column | Usage in R Scripts | Notes |
|------------|-------------------|-------|
| `study_id` | Row identifier | From original Excel row number |
| `title` | Study labels | Used to create short study labels |
| `doi` | Year extraction | Parsed for 4-digit year |
| `exposure` | (reference) | Original exposure name |
| `exposure_standardized` | Plot grouping | Standardized exposure category |
| `outcome` | (reference) | Original outcome name |
| `outcome_standardized` | Plot grouping | Standardized outcome category |
| `effect_measure` | Effect type label | HR, RR, OR - displayed in plots |
| `estimate` | Point estimate | Log-transformed for meta-analysis |
| `ci_lower` | Lower CI | Log-transformed for SE calculation |
| `ci_upper` | Upper CI | Log-transformed for SE calculation |
| `p_value` | (optional) | Not used in current plots |
| `scaling` | Subgroup analysis | Standardized to create subgroups |
| `sample_size` | (metadata) | Not used in current plots |
| `follow_up_months` | (metadata) | Not used in current plots |
| Other columns | (metadata) | Preserved but not plotted |

## Data Processing Steps

### 1. Load and Filter Data
- Read each CSV file
- Filter for valid data:
  - `estimate > 0`
  - `ci_lower > 0` and not NA
  - `ci_upper > 0` and not NA
- Filter by effect measure (default: include HR, RR, OR)

### 2. Calculate Effect Sizes
```r
yi  <- log(estimate)           # Log-transformed effect
sei <- (log(ci_upper) - log(ci_lower)) / (2 * 1.96)  # Standard error
```

### 3. Handle Subgroups
Option A: Subgroup by `scaling` type (per SD vs per unit vs threshold)
Option B: Subgroup by `effect_measure` (HR vs RR vs OR)
Option C: No subgroups, all studies pooled

**Recommendation**: Option A - subgroup by scaling type, as this affects interpretation most

### 4. Generate Forest Plot
- Use `metafor::forest()` function
- Include:
  - Study labels: `First Author (Year)`
  - Effect estimates with 95% CI
  - Pooled estimate with diamond
  - Heterogeneity statistics (I², τ², Q)
  - Title with exposure and outcome names

### 5. Image Settings
- Resolution: 300 DPI
- Dimensions: Adaptive based on number of studies
  - Width: 3600 pixels (12 inches)
  - Height: 200 + (n_studies × 80) pixels minimum
- Format: JPEG (quality 95%)

## Implementation Scripts

### 1. `generate_forest_plots_v4.R`
Generates individual forest plots for each exposure-outcome pair.

**Key features**:
- Loops through all CSV files in `data_v4/`
- Filters valid data (positive estimates and CIs, finite effect sizes)
- Calculates log-transformed effect sizes: `yi = log(estimate)`
- Calculates standard errors: `sei = (log(ci_upper) - log(ci_lower)) / (2 * 1.96)`
- Creates subgroups by scaling type (Per SD, Per unit, Threshold, Quantile)
- Fits random-effects models using `metafor::rma()` with REML method
- Generates forest plots with subgroup diamonds if ≥2 scaling categories
- Saves as JPG (300 DPI, adaptive dimensions based on study count)
- Outputs summary CSV with pooled estimates and heterogeneity statistics

### 2. `create_summary_forest_plots_v4.R`
Creates two summary visualizations using ggplot2.

**Key features**:
- Reads `forest_plot_summary.csv` from script 1
- Filters out extreme outliers (e.g., SEVR CV Mortality)
- Generates two grouped forest plots:
  - **Plot 1**: Grouped by exposure (outcomes nested within)
  - **Plot 2**: Grouped by outcome (exposures nested within)
- Uses color-coding for exposure/outcome categories
- Shows HR, 95% CI, N studies, and I² for each meta-analysis
- Saves as PNG and PDF with adaptive height
- Implements custom theme with publication-quality formatting

## Label Formatting

### Title Format
```
"Association Between {Exposure} and {Outcome}"
```
Examples:
- "Association Between PWV and All-Cause Mortality"
- "Association Between baPWV and Cardiovascular Events"

### Study Label Format
```
"First Author (Year)"
```
Extract first author from `authors` column, combine with `year`.

## Edge Cases to Handle

1. **Missing CI values**: Skip rows with NA in ci_lower or ci_upper
2. **Very few studies (<3)**: Already filtered out during CSV creation
3. **Extreme estimates**: Flag but include (HR > 10 or < 0.1)
4. **Mixed effect measures**: Create separate forest plots or note in caption
5. **Single study per scaling type**: Include but note in output

## Implementation Decisions

### 1. Subgroup Strategy ✓
**Decision**: Subgroup by scaling type (standardized categories)
- Per SD increase
- Per unit increase
- Threshold comparison
- Quantile comparison
- Other

**Rationale**: Different scaling methods affect interpretation and cannot be directly pooled

### 2. Effect Measure Handling ✓
**Decision**: Include all effect measures (HR, RR, OR) together
- Pooled on log scale (all approximate hazard ratios for rare outcomes)
- Effect type displayed in axis label
- No separate filtering

### 3. Study Labels ✓
**Decision**: Short title + Year (extracted from DOI/title)
- Format: `"First 4 words of title (Year)"`
- Year extracted via regex from DOI or title
- Fallback to short title if no year found

### 4. Heterogeneity Reporting ✓
**Decision**: Report full heterogeneity statistics
- Q statistic with degrees of freedom and p-value
- I² percentage
- τ² (tau-squared)
- Displayed in forest plot caption

### 5. Additional Outputs ✓
- ✓ Summary statistics CSV generated
- ✓ Two summary visualization plots (by exposure and outcome)
- ✗ Funnel plots (not implemented)
- ✗ Leave-one-out sensitivity analysis (not implemented)

## File Organization

```
Analysis for extraction/
├── Extraction_ready_data.xlsx               # Source Excel file
├── extraction_plan.md                        # Extraction documentation (this plan)
├── forest_plot_plan.md                       # Forest plot documentation
├── extract_v4_data.py                        # Python extraction script
├── generate_forest_plots_v4.R                # R script for individual plots
├── create_summary_forest_plots_v4.R          # R script for summary plots
├── Column G.txt                              # Sample results column data
└── data_v4/                                  # Output directory
    ├── pwv_all_cause_mortality.csv           # Extracted CSV (1 of 77)
    ├── bapwv_all_cause_mortality.csv
    ├── cfpwv_cv_events.csv
    ├── ... (77 CSV files total)
    └── output/
        ├── pwv_all_cause_mortality_forest.jpg      # Individual forest plots
        ├── bapwv_all_cause_mortality_forest.jpg
        ├── ...
        ├── forest_plot_summary.csv                  # Summary statistics
        ├── summary_by_exposure.png                  # Summary plot 1
        ├── summary_by_exposure.pdf
        ├── summary_by_outcome.png                   # Summary plot 2
        └── summary_by_outcome.pdf
```

## Implementation Status

### Completed ✓
1. ✓ Python extraction script (`extract_v4_data.py`)
2. ✓ Exposure and outcome standardization mappings
3. ✓ CSV generation for all exposure-outcome pairs (77 files)
4. ✓ Individual forest plot generation script
5. ✓ Subgroup analysis by scaling type
6. ✓ Summary statistics CSV
7. ✓ Summary visualization plots (by exposure and outcome)
8. ✓ Adaptive plot sizing based on study count
9. ✓ Publication-quality formatting (300 DPI, proper labels)
10. ✓ Error handling and data validation

### Pipeline Workflow
1. **Extract**: Run `extract_v4_data.py` → generates 77 CSVs in `data_v4/`
2. **Visualize**: Run `generate_forest_plots_v4.R` → creates individual forest plots
3. **Summarize**: Run `create_summary_forest_plots_v4.R` → creates summary plots
