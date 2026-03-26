#!/usr/bin/env python3
"""
Extract exposure-outcome pair datasets from data_elicit_v3.xlsx
Filters on Include=="yes", parses pipe-delimited results, standardizes names,
and saves each exposure-outcome pair as a CSV in data_v3/
"""
import os
import re
import openpyxl
import csv
from collections import defaultdict

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
INPUT_FILE = os.path.join(BASE_DIR, "Extraction_ready_data.xlsx")
OUTPUT_DIR = os.path.join(BASE_DIR, "data_v4")

# =============================================================================
# Standardization mappings
# =============================================================================

EXPOSURE_MAP = {
    # AIx variants
    "aix": "AIx", "ai": "AIx", "aix75": "AIx", "aix@75": "AIx",
    "aix(75)": "AIx", "augmentation index": "AIx", "caix": "AIx",
    "cai": "AIx", "peripheral aix": "AIx",
    "- augmentation index at 75 beats per minute": "AIx",
    # Augmentation Pressure
    "ap": "AP", "cap": "AP", "augmentation pressure": "AP",
    "augmented pressure": "AP", "central augmented pressure": "AP",
    # Backward pressure wave
    "pb": "Pb", "backward pressure wave amplitude": "Pb",
    "backward pressure amplitude": "Pb", "backward wave amplitude": "Pb",
    "- backward pressure": "Pb",
    # Forward pressure wave
    "pf": "Pf", "forward pressure wave amplitude": "Pf",
    "forward pressure amplitude": "Pf", "forward wave amplitude": "Pf",
    "- forward pressure": "Pf",
    # Central PP
    "central pp": "Central_PP", "central pulse pressure": "Central_PP",
    "cpp": "Central_PP", "cpp": "Central_PP", "carotid pp": "Central_PP",
    "- central pp": "Central_PP", "- central pulse pressure": "Central_PP",
    "aortic pulse pressure": "Central_PP",
    # Reflection Magnitude
    "reflection magnitude": "Reflection_Magnitude", "rm": "Reflection_Magnitude",
    "- reflection magnitude": "Reflection_Magnitude",
    # SEVR
    "sevr": "SEVR", "buckberg index (sevr)": "SEVR", "l/e spti": "SEVR",
    # PWV (generic)
    "pwv": "PWV", "pulse wave velocity": "PWV",
    # cfPWV
    "cfpwv": "cfPWV", "cf-pwv": "cfPWV",
    "carotid-femoral pulse wave velocity": "cfPWV",
    "- cfpwv": "cfPWV",
    "pwvcf >13 m/s": "cfPWV",
    # baPWV
    "bapwv": "baPWV",
    # aPWV
    "apwv": "aPWV",
    # haPWV
    "hapwv": "haPWV",
    # Distensibility / compliance
    "dc": "Distensibility", "sc": "Distensibility",
    "aortic distensibility coefficient (dc)": "Distensibility",
    "ascending aortic distensibility": "Distensibility",
    "descending aortic distensibility": "Distensibility",
    "systolic rate constant": "Distensibility",
    "carotid peterson's elastic modulus (pem)": "Distensibility",
    "aortic peterson's elastic modulus (pem)": "Distensibility",
    "carotid peterson\u2019s elastic modulus (pem)": "Distensibility",
    "aortic peterson\u2019s elastic modulus (pem)": "Distensibility",
    "carotid pulse wave velocity (pwv)": "Distensibility",
    # Arterial compliance
    "c1": "Arterial_Compliance", "c2": "Arterial_Compliance",
    "ptc1": "Arterial_Compliance", "ptc2": "Arterial_Compliance",
    # DVP indices
    "dppi": "DVP_indices", "xspi": "DVP_indices", "ci-dvp": "DVP_indices",
    # Reflection index
    "reflection index": "Reflection_Index",
    # Reservoir pressure
    "reservoir pressure amplitude": "Other",
    # Characteristic impedance
    "characteristic impedance": "Other",
    # CAVI
    "cavi index >7.2": "CAVI",
    # Pulse pressure amplification
    "pulse pressure amplification": "PP_Amplification",
    "brachial/carotid pp": "PP_Amplification",
    # Excess pressure / wave reflection index
    "loge(excess pressure integral)": "Excess_Pressure",
    "loge(wave reflection index)": "Other",
    # Waveform morphology
    "incident pressure wave height": "Other",
    "upstroke time": "Other", "utcc": "Other",
    "amp": "Other", "c t": "Other",
    # Pulse wave transit time
    "pulse wave transit time": "PTT",
    "cf-ptt cv": "PTT",
    "malmo|cf-ptt cv": "PTT",
    "shanghai|cf-ptt cv": "PTT",
    # Greek / special
    "r-ai index >1": "Other",
    "%map": "Other",
    # Primary pressure wave
    "primary pressure wave amplitude": "Pf",
    # RWTT, WPE/QZc, QZc, beta0, omega
    "rwtt": "Other", "wpe/qzc": "Other", "qzc": "Other",
    "global reflection coefficient": "Other",
    "\u03b4\u03c9": "Other", "\u03b20": "Other",
    "\u03c9\u2081": "Other", "\u03c9\u2082": "Other",
}

OUTCOME_MAP = {
    # All-cause mortality
    "all-cause mortality": "All_cause_mortality",
    "all cause mortality": "All_cause_mortality",
    "death": "All_cause_mortality",
    "mortality": "All_cause_mortality",
    "total mortality": "All_cause_mortality",
    "overall survival": "All_cause_mortality",
    "in-hospital mortality": "All_cause_mortality",
    # CV mortality
    "cardiovascular mortality": "CV_mortality",
    "cv mortality": "CV_mortality",
    "cvd mortality": "CV_mortality",
    "fatal cardiovascular events": "CV_mortality",
    "cardiovascular and/or diabetes-related mortality": "CV_mortality",
    # CV events
    "cardiovascular events": "CV_events",
    "cv events": "CV_events",
    "cvd events": "CV_events",
    "cvd": "CV_events",
    "incident cvd": "CV_events",
    "incident cardiovascular disease": "CV_events",
    "fatal and nonfatal cv events": "CV_events",
    "all cve": "CV_events",
    "hard cve": "CV_events",
    "cv events and cv mortality": "CV_events",
    "fatal and nonfatal stroke and myocardial infarction": "CV_events",
    # MACE
    "mace": "MACE",
    "major adverse cardiovascular events": "MACE",
    "major cv events": "MACE",
    # Heart failure
    "heart failure": "Heart_failure",
    "hfref": "Heart_failure",
    "new-onset chf": "Heart_failure",
    "incident heart failure with reduced ejection fraction": "Heart_failure",
    # Composite endpoints
    "combined cardiovascular end point": "Composite",
    "combined cardiovascular endpoint": "Composite",
    "combined cardiovascular events": "Composite",
    "composite": "Composite",
    "composite endpoint": "Composite",
    "composite cardiovascular end point": "Composite",
    "composite renal and cardiovascular outcomes": "Composite",
    "primary endpoint": "Composite",
    "primary endpoint (death, mi, clinical restenosis)": "Composite",
    "all events": "Composite",
    "events": "Composite",
    "total events": "Composite",
    "cv endpoint": "Composite",
    # Mixed mortality/events
    "all-cause mortality/cv events": "Composite",
    # Stroke
    "stroke": "Stroke",
    # MI
    "myocardial infarction": "MI",
    # Cardiorenal
    "cardiorenal endpoint": "Composite",
    # PTT (this is an exposure appearing as outcome - flag it)
    "cf-ptt cv": "FLAGGED",
}

# =============================================================================
# Column indices (0-based) in v3 spreadsheet
# =============================================================================
COL_INCLUDE = 1
COL_TITLE = 2
COL_DOI = 3
COL_EXPOSURES = 4
COL_OUTCOMES = 6
COL_RESULTS = 7
COL_ADJUSTMENT = 8
COL_DESIGN = 9
COL_FOLLOWUP = 10
COL_DEVICE = 11
COL_AGE = 12
COL_SITE = 13
COL_MALE_PCT = 14
COL_SAMPLE_SIZE = 15
COL_RECRUITMENT = 19

# =============================================================================
# Main extraction
# =============================================================================

def extract_year_from_title_or_doi(title, doi):
    """Try to extract publication year from DOI or title."""
    if doi:
        # Some DOIs don't contain years, but we can try
        pass
    return ""

def standardize_exposure(raw):
    key = raw.strip().lower()
    return EXPOSURE_MAP.get(key, None)

def standardize_outcome(raw):
    key = raw.strip().lower()
    return OUTCOME_MAP.get(key, None)

def main():
    os.makedirs(OUTPUT_DIR, exist_ok=True)

    wb = openpyxl.load_workbook(INPUT_FILE)
    ws = wb['Filtered data-for analysis']

    all_results = []
    flagged_lines = []
    unmapped_exposures = defaultdict(int)
    unmapped_outcomes = defaultdict(int)

    for row_idx in range(2, ws.max_row + 1):
        include = ws.cell(row_idx, COL_INCLUDE).value
        if not include or str(include).strip().lower() != 'yes':
            continue

        title = ws.cell(row_idx, COL_TITLE).value or ""
        doi = ws.cell(row_idx, COL_DOI).value or ""
        adjustment = ws.cell(row_idx, COL_ADJUSTMENT).value or ""
        design = ws.cell(row_idx, COL_DESIGN).value or ""
        followup = ws.cell(row_idx, COL_FOLLOWUP).value or ""
        device = ws.cell(row_idx, COL_DEVICE).value or ""
        age = ws.cell(row_idx, COL_AGE).value or ""
        site = ws.cell(row_idx, COL_SITE).value or ""
        male_pct = ws.cell(row_idx, COL_MALE_PCT).value or ""
        sample_size = ws.cell(row_idx, COL_SAMPLE_SIZE).value or ""
        recruitment = ws.cell(row_idx, COL_RECRUITMENT).value or ""

        results_raw = ws.cell(row_idx, COL_RESULTS).value
        if not results_raw:
            continue

        lines = str(results_raw).strip().split('\n')
        for line in lines:
            parts = [p.strip() for p in line.split('|')]
            if len(parts) < 7:
                continue

            # Handle lines with 9+ parts where a cohort prefix is pipe-separated
            # from the exposure name (e.g. "Malmo|cf-PTT CV | outcome | ...")
            # Expected: Exposure | Outcome | EffectType | EffectSize | CI_L | CI_U | P | Scaling
            # If we have 9 parts, the first two are cohort|exposure, merge them
            if len(parts) == 9:
                parts = [parts[0] + "|" + parts[1]] + parts[2:]

            exposure_raw = parts[0]
            outcome_raw = parts[1]
            effect_type = parts[2]
            effect_size = parts[3]
            ci_lower = parts[4]
            ci_upper = parts[5]
            p_value = parts[6]
            scaling = parts[7] if len(parts) > 7 else ""

            # Flag problematic lines
            flags = []
            if effect_type.strip() not in ("HR", "OR", "RR"):
                flags.append(f"NON-STANDARD EFFECT TYPE: '{effect_type}'")
            try:
                float(effect_size)
            except ValueError:
                flags.append(f"NON-NUMERIC EFFECT SIZE: '{effect_size}'")
            try:
                float(ci_lower)
            except ValueError:
                if ci_lower.upper() != "NA":
                    flags.append(f"NON-NUMERIC CI_LOWER: '{ci_lower}'")
            try:
                float(ci_upper)
            except ValueError:
                if ci_upper.upper() != "NA":
                    flags.append(f"NON-NUMERIC CI_UPPER: '{ci_upper}'")

            exposure_std = standardize_exposure(exposure_raw)
            outcome_std = standardize_outcome(outcome_raw)

            if exposure_std is None:
                unmapped_exposures[exposure_raw] += 1
                exposure_std = "UNMAPPED"
            if outcome_std is None:
                unmapped_outcomes[outcome_raw] += 1
                outcome_std = "UNMAPPED"

            if flags or outcome_std == "FLAGGED":
                flagged_lines.append({
                    "row": row_idx,
                    "title": title[:80],
                    "line": line.strip()[:120],
                    "flags": "; ".join(flags) if flags else "OUTCOME FLAGGED",
                    "exposure_std": exposure_std,
                    "outcome_std": outcome_std,
                })

            record = {
                "study_id": row_idx,
                "title": title,
                "doi": doi,
                "exposure": exposure_raw,
                "exposure_standardized": exposure_std,
                "outcome": outcome_raw,
                "outcome_standardized": outcome_std,
                "effect_measure": effect_type,
                "estimate": effect_size,
                "ci_lower": ci_lower,
                "ci_upper": ci_upper,
                "p_value": p_value,
                "scaling": scaling,
                "sample_size": sample_size,
                "follow_up_months": followup,
                "percent_male": male_pct,
                "mean_age": age,
                "study_design": design,
                "recruitment_setting": recruitment,
                "measurement_method": device,
                "measurement_site": site,
                "adjustment_variables": adjustment,
            }
            all_results.append(record)

    wb.close()

    # =========================================================================
    # Report flagged lines
    # =========================================================================
    print("=" * 70)
    print("FLAGGED LINES (require review)")
    print("=" * 70)
    if flagged_lines:
        for fl in flagged_lines:
            print(f"\n  Row {fl['row']}: {fl['title']}")
            print(f"    Line: {fl['line']}")
            print(f"    Flags: {fl['flags']}")
            print(f"    Mapped to: {fl['exposure_std']} -> {fl['outcome_std']}")
    else:
        print("  None!")

    # =========================================================================
    # Report unmapped exposures/outcomes
    # =========================================================================
    if unmapped_exposures:
        print("\n" + "=" * 70)
        print("UNMAPPED EXPOSURES (mapped to 'UNMAPPED')")
        print("=" * 70)
        for exp, count in sorted(unmapped_exposures.items(), key=lambda x: -x[1]):
            print(f"  '{exp}': {count}")

    if unmapped_outcomes:
        print("\n" + "=" * 70)
        print("UNMAPPED OUTCOMES (mapped to 'UNMAPPED')")
        print("=" * 70)
        for out, count in sorted(unmapped_outcomes.items(), key=lambda x: -x[1]):
            print(f"  '{out}': {count}")

    # =========================================================================
    # Group by exposure-outcome pair and save CSVs
    # =========================================================================
    groups = defaultdict(list)
    for rec in all_results:
        exp_std = rec["exposure_standardized"]
        out_std = rec["outcome_standardized"]
        if exp_std in ("UNMAPPED",) or out_std in ("UNMAPPED", "FLAGGED"):
            continue
        key = (exp_std, out_std)
        groups[key].append(rec)

    # Save each group (minimum 1 study)
    fieldnames = [
        "study_id", "title", "doi",
        "exposure", "exposure_standardized", "outcome", "outcome_standardized",
        "effect_measure", "estimate", "ci_lower", "ci_upper", "p_value", "scaling",
        "sample_size", "follow_up_months", "percent_male", "mean_age",
        "study_design", "recruitment_setting", "measurement_method",
        "measurement_site", "adjustment_variables",
    ]

    print("\n" + "=" * 70)
    print("GENERATED CSV FILES")
    print("=" * 70)

    file_count = 0
    total_rows = 0
    for (exp_std, out_std), records in sorted(groups.items()):
        filename = f"{exp_std.lower()}_{out_std.lower()}.csv"
        filepath = os.path.join(OUTPUT_DIR, filename)

        with open(filepath, 'w', newline='', encoding='utf-8') as f:
            writer = csv.DictWriter(f, fieldnames=fieldnames)
            writer.writeheader()
            writer.writerows(records)

        n_studies = len(set(r["study_id"] for r in records))
        n_rows = len(records)
        total_rows += n_rows
        file_count += 1
        print(f"  {filename}: {n_rows} rows from {n_studies} studies")

    print(f"\nTotal: {file_count} files, {total_rows} result rows")
    print(f"Output directory: {OUTPUT_DIR}")

    # =========================================================================
    # Summary statistics
    # =========================================================================
    print("\n" + "=" * 70)
    print("SUMMARY")
    print("=" * 70)
    print(f"Included studies processed: {len(set(r['study_id'] for r in all_results))}")
    print(f"Total result lines parsed: {len(all_results)}")
    print(f"Flagged lines: {len(flagged_lines)}")
    print(f"CSV files created: {file_count}")
    print(f"Total rows in CSVs: {total_rows}")


if __name__ == "__main__":
    main()
