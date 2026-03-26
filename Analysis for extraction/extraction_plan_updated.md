---
editor_options: 
  markdown: 
    wrap: 72
---

# Plan: Extract Exposure-Outcome Pair Datasets from Extraction_ready_data.xlsx

## Overview

This plan outlines the process to extract individual datasets for each
exposure-outcome pair from the meta-analysis data file.

## Source Data Summary

-   **File**: `Extraction_ready_data.xlsx`
-   **Sheet**: `Filtered data-for analysis`
-   **Records**: Studies with Include="yes"
-   **Data Structure**: Pipe-delimited results in column G
    (Multivariable analysis results)
-   **Unique exposures**: Multiple variants of arterial waveform
    parameters
-   **Unique outcomes**: Cardiovascular outcomes including mortality,
    events, and composites

## Data Structure

### Results Column Format

The column `Multivariable analysis results (arterial waveform only)`
(Column G) contains pipe-delimited results:

**Pipe-delimited format**:

```         
Exposure | Outcome | Effect Measure | Estimate | Lower CI | Upper CI | P-value | Scaling
PWV | All-cause mortality | HR | 1.43 | 1.37 | 1.48 | <0.001 | per unit increase
```

**Special cases**: - Some lines have cohort prefixes:
`Malmo|cf-PTT CV | outcome | ...` (9 parts total) - These are merged
during parsing: first two parts become `Malmo|cf-PTT CV` - Multiple
results per study are separated by newlines within the same cell

## Proposed Output Schema

Each CSV file will contain these columns:

| Column | Description |
|----------------------------|--------------------------------------------|
| `study_id` | Row index from original data |
| `title` | Study title |
| `authors` | Author list |
| `doi` | Digital Object Identifier |
| `year` | Publication year |
| `exposure` | Arterial waveform parameter (original) |
| `exposure_standardized` | Standardized exposure name |
| `outcome` | Cardiovascular outcome (original) |
| `outcome_standardized` | Standardized outcome name |
| `effect_measure` | HR, OR, RR, etc. |
| `estimate` | Point estimate |
| `ci_lower` | Lower bound of confidence interval |
| `ci_upper` | Upper bound of confidence interval |
| `p_value` | P-value (as string to preserve formatting) |
| `scaling` | How the exposure was scaled (per SD, per unit, threshold, etc.) |
| `sample_size` | Total sample size |
| `follow_up_months` | Follow-up duration in months |
| `percent_male` | Percentage male |
| `mean_age` | Age of participants |
| `study_design` | Study design type |
| `recruitment_setting` | Where participants were recruited |
| `measurement_method` | Waveform measurement method/device |
| `measurement_site` | Waveform measurement site |
| `adjustment_variables` | Variables adjusted for in model |

## Exposure Standardization

### Major Exposure Categories

| Standardized Name | Original Variants | Count |
|----|----|----|
| `PWV` | PWV, Aortic PWV, APWV | \~180 |
| `baPWV` | baPWV, Brachial-ankle PWV, - baPWV | \~215 |
| `cfPWV` | cfPWV, CF-PWV, cf-PWV, CFPWV | \~100 |
| `ePWV` | ePWV | 96 |
| `aPWV` | aPWV | 32 |
| `AIx` | AIx, AI, [AIx\@75](mailto:AIx@75){.email}, Augmentation Index | \~45 |
| `CAVI` | CAVI | 10 |
| `ABI` | ABI, ABPI, - ABI | \~20 |
| `Central_PP` | cPP, Central PP, CPP, fPP | \~15 |
| `Pb` | Pb, Backward pressure wave amplitude | \~10 |
| `Pf` | Pf, Forward pressure wave amplitude | \~10 |
| `AP` | AP, cAP, Augmentation pressure | \~15 |
| `Other` | All other exposures | \~remaining |

## Outcome Standardization

### Major Outcome Categories

| Standardized Name | Original Variants | Count |
|----------------------------|----------------------------|----------------|
| `All_cause_mortality` | All-cause mortality, Total mortality, All-Cause Mortality, All-cause deaths, Death, Overall mortality | \~180 |
| `CV_mortality` | Cardiovascular mortality, CVD mortality, CV mortality, Cardiac death, CV Mortality | \~140 |
| `MACE` | MACE, MACEs, Major Adverse Cardiovascular Events, MACCE | \~80 |
| `CV_events` | Cardiovascular events, CVD events, CV events, CVD, Incident CVD, Total CVEs | \~100 |
| `Stroke` | Stroke, Stroke or Cerebrovascular Events, Cerebrovascular events, Ischemic Stroke | \~50 |
| `Heart_failure` | Heart Failure, HF, HFpEF, HFrEF, Incident heart failure | \~45 |
| `Composite` | Composite cardiovascular endpoint, Composite events, Combined events | \~30 |
| `CHD` | CHD, CHD events, Coronary Heart Disease, New CAD | \~15 |
| `Other` | All other outcomes | \~remaining |

## File Naming Convention

Files will be named using standardized exposure and outcome names:

```         
{exposure_standardized}_{outcome_standardized}.csv
```

Examples: - `pwv_all_cause_mortality.csv` - `bapwv_cv_mortality.csv` -
`cfpwv_mace.csv` - `aix_cv_events.csv`

## Questions for Review

### 1. Exposure Grouping Strategy

Keep PWV variants separate (baPWV, cfPWV, ePWV, aPWV) since they measure
different things - baPWV = brachial-ankle PWV (reflects both central and
peripheral stiffness) - cfPWV = carotid-femoral PWV (gold standard for
aortic stiffness) - ePWV = estimated PWV (calculated from equations) -
aPWV = aortic PWV

### 2. Outcome Grouping Strategy

Use broad categories (All-cause mortality, CV mortality, MACE, CV
events, Stroke, Heart failure)

### 3. Handling Multiple Results Per Study

Some studies report multiple results for the same exposure-outcome pair
(e.g., different adjustment models, different subgroups). Include all
results as separate rows with a `model_note` column to distinguish them

### 4. Effect Measure Filtering

Include all effect measures (HR, OR, RR, β) but create a column to
filter

### 5. Minimum File Threshold

Only create files for exposure-outcome pairs with at least N studies. N
= 3 (skip pairs with fewer than 3 studies)

## Implementation Details

### Column Mapping (0-indexed)

``` python
COL_INCLUDE = 1         # Filter on "yes"
COL_TITLE = 2
COL_DOI = 3
COL_EXPOSURES = 4       # (for reference only)
COL_OUTCOMES = 6        # (for reference only)
COL_RESULTS = 7         # Pipe-delimited results
COL_ADJUSTMENT = 8
COL_DESIGN = 9
COL_FOLLOWUP = 10
COL_DEVICE = 11
COL_AGE = 12
COL_SITE = 13
COL_MALE_PCT = 14
COL_SAMPLE_SIZE = 15
COL_RECRUITMENT = 19
```

### Implementation Steps

1.  Load Excel file `Extraction_ready_data.xlsx`, sheet
    `Filtered data-for analysis`
2.  Filter rows where Include column = "yes"
3.  Parse pipe-delimited results from Column G (COL_RESULTS)
4.  Handle special case: 9-part lines with cohort prefixes
5.  Apply exposure standardization mapping (EXPOSURE_MAP)
6.  Apply outcome standardization mapping (OUTCOME_MAP)
7.  Extract and attach study metadata from other columns
8.  Flag lines with non-standard effect types or non-numeric values
9.  Group by standardized exposure-outcome pairs
10. Save each pair as CSV in `data_v4/` directory
11. Generate console summary with flagged lines and unmapped terms

### Output

-   **Directory**: `data_v4/`
-   **File naming**:
    `{exposure_standardized}_{outcome_standardized}.csv` (lowercase with
    underscores)
-   **Current output**: 77 CSV files generated
-   **Minimum threshold**: 1 study (no minimum filter applied)

## Current Implementation

The extraction script `extract_v4_data.py` successfully: - Parses
pipe-delimited results from the Excel file - Standardizes exposure and
outcome names using comprehensive mapping dictionaries - Handles edge
cases (cohort prefixes, missing data) - Flags problematic data for
review (non-standard effect types, non-numeric values) - Reports
unmapped exposures and outcomes - Generates one CSV per exposure-outcome
pair
