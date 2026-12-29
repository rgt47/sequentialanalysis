# Literature Search: Continuous and High-Frequency Monitoring in Trials
*2026-12-29 09:59 PST*

Supports `analysis/report/draft-recent-trials.Rmd`.

## Scope

Included: randomized comparative trials with sequential monitoring of
efficacy or futility, and surveys of interim analysis practice. Excluded:
single-arm trials, toxicity-only monitoring, and trial sequential analysis
of meta-analyses.

This was a structured search by one reader (an AI assistant), not a
systematic review. Titles were screened from the listed records only (at
most 60 per query). There was no duplicate screening. Embase and CENTRAL
were not searched. ClinicalTrials.gov was searched later (see the end). Landmark trials were added by name,
from prior knowledge and web searches.

## PubMed queries, run 2026-12-29

| Topic | Records | Listed |
|---|---|---|
| Triangular test or design, clinical trial publication types | 33 | 33 |
| Continuous or fully sequential, SPRT, sequential trial design | 43 | 43 |
| Bayesian sequential, adaptive or monitoring, with futility or superiority, RCT | 20 | 20 |
| Bayesian adaptive or sequential trial reviews | 2 | 2 |
| Anytime-valid, always valid, e-values, confidence sequences | 4 | 4 |
| Real-time or continuous monitoring with interim analyses or stopping rules | 17 | 17 |
| Sequential design reviews, first version | 988 | 60 |
| Sequential design reviews, excluding trial sequential analysis | 37 | 37 |

The first version of the reviews query was dominated by meta-analyses and
was replaced by the second.

Exact strings:

```
triangular: ("triangular test"[tiab] OR "triangular design"[tiab] OR
  "sequential triangular"[tiab]) AND (randomized controlled trial[pt]
  OR clinical trial[pt])
continuous: ("continuous sequential"[tiab] OR "fully sequential"[tiab]
  OR "sequential probability ratio"[tiab] OR "sequential trial
  design"[tiab]) AND (randomized controlled trial[pt] OR clinical
  trial[pt])
bayesian RCT: ("bayesian sequential"[tiab] OR "bayesian
  adaptive"[tiab] OR "bayesian monitoring"[tiab]) AND (futility[tiab]
  OR superiority[tiab]) AND randomized controlled trial[pt]
bayesian reviews: (bayesian[ti]) AND (adaptive[ti] OR sequential[ti])
  AND trials[ti] AND (review[ti] OR survey[ti] OR scoping[ti])
anytime-valid: ("anytime-valid"[tiab] OR "always valid"[tiab] OR
  "e-values"[ti] OR "confidence sequences"[tiab]) AND trial*[tiab]
real-time: ("real-time"[tiab] OR "continuous monitoring"[tiab]) AND
  ("interim analyses"[tiab] OR "stopping boundary"[tiab] OR
  "stopping rule"[tiab]) AND trial*[tiab]
reviews, final: ("sequential design"[ti] OR "sequential designs"[ti]
  OR "sequential methods"[ti] OR "group sequential"[ti] OR "interim
  analyses"[ti] OR "interim analysis"[ti] OR "early stopping"[ti] OR
  "stopped early"[ti]) AND (review[ti] OR survey[ti] OR "in
  practice"[ti] OR reporting[ti] OR "use of"[ti] OR prevalence[ti])
  AND trial*[tiab] NOT "trial sequential analysis"[tiab]
```

## Source actually read for each cited work

| Citation | Read |
|---|---|
| Hall and Ding 2008 (MADIT weekly monitoring) | Full-text passages |
| Proschan 2016; PREVAIL II 2016 | Full-text passages |
| Heparin platforms 2021; REMAP-CAP 2021; ESETT 2019 | Full-text passages |
| Walter 2020; Stevely 2015 | Abstract and full-text passages |
| RECOVERY-RS 2022 | Abstract; look counts from extracted summaries |
| EOLIA 2018 | Abstract; design from a secondary summary (The Bottom Line) |
| MADIT 1996; Fan 1999; Allard 1999; ASTIN 2003 | Abstract |
| Creatine 2003; valproic acid 2009; Brown 2000; Zhang 2023 | Abstract |

## Points to verify against full text

1. EOLIA: look schedule, triangular test and futility rule.
2. RECOVERY-RS: 11 planned and 3 conducted interim analyses, 4002 maximum.
3. Fan 1999: type of sequential boundary.
4. PREVAIL II: whether any futility rule existed, and how many of the
   planned looks were carried out. The board met seven times.
5. MADIT: role of the lower boundary. Hall and Ding describe its early part
   as the region for superiority of control. The no-difference
   interpretation of the rest is inferred from the triangular design.
6. Allard 1999: full author list for the bibliography entry.

## Considered and not used

- MADIT-II (2002): triangular design confirmed. Weekly monitoring appeared
  only in a search summary of an article that could not be opened.
- RENOVATE e-process analysis (Zampieri 2026): retrospective reanalysis,
  not prospective monitoring.
- Lithium in ALS (2012): the abstract does not state why the trial ended.
- PRINCIPLE (2021): regular interim analyses, interval not found.
- BNT162b2 vaccine (2020): few planned looks, details not verified.

## ClinicalTrials.gov search

*Added 2026-12-29 10:14 PST*

API version 2, `query.term`, limited to randomized allocation and to the
statuses recruiting, not yet recruiting, active not recruiting, and
enrolling by invitation. The registry held 56,952 such trials.

| Terms | Records |
|---|---|
| interim analysis, analyses, look, looks, monitoring | 136 |
| bayesian | 124 |
| group sequential; sequential design, analysis, trial, monitoring, testing; triangular test | 36 |
| stopping rule(s), stopping boundary(ies), alpha spending, early stopping, futility | 69 |
| platform trial, adaptive trial, adaptive design | 196 |
| Unique records | 490 |

A pattern match for a stated repeated schedule flagged 27 of the 490. Most
were false matches. Six records were then read in more detail.

Exact-phrase searches in the same population returned no records for
'fully sequential', 'continuous sequential', 'sequential probability
ratio', or 'no maximum sample size'. The single 'triangular' record was a
dental prosthesis study.

**Low sensitivity.** The records for SNAP (NCT05137119) and GBM AGILE
(NCT03970447) do not contain the words 'interim' or 'futility', although
both trials analyze repeatedly. Absence from this search is weak evidence
that a design is not in use.

| Trial | Stated schedule | Source read |
|---|---|---|
| GBM AGILE, NCT03970447 | Monthly, for limited efficacy | Abstract, 10.1200/JCO-25-01137 |
| SNAP, NCT05137119 | Every 500 patients reaching day 90 | Full-text passages, 10.1186/s13063-023-07718-x and 10.1056/NEJMoa2506905 |
| NCT07070479 | Every 16 patients assessed, minimum 32, maximum 208 | Registry record |
| NCT07960602 | At 50, then every 30, planned 300 | Registry record |
| NCT07029282 (MOM-CARE) | At 500 outcomes, then every 250, planned 3000 | Registry record |
| NCT06537609 | At 1000 per domain, then every 200, ceiling 2500 for most domains | Registry record |
| NCT07987720 | About six interim efficacy analyses in phase III | Registry record |
| NCT07144033 | Every 72 patients, planned 216 | Registry record |
