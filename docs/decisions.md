# Decisions Log

**Project:** Identifying Everyday Risk Factors for Hypertension
**Data:** CDC NHANES 2017–2018
**Script covered:** `R/03-variables.R`
**Date:** 2026-11-04

This log records the choices made when turning the raw survey responses
into analysis variables, and why. `docs/data-quality-log.md` describes
what is true about the data; this file describes what we decided to do
with it. The CDC's definition of every variable is in `docs/codebook/`.

The sample at the start of this script is the 5,533 adults left after the
merge (see the data quality log). The final analysis sample is **5,218**.

---

## 1. Outcome: how "hypertension" is defined

**Decision:** a person is labelled **High** if their average systolic
blood pressure is 130 mmHg or higher, **or** their average diastolic
pressure is 80 mmHg or higher. Otherwise they are labelled **Low**.

**Why 130/80:** this is the threshold from the 2017 American College of
Cardiology / American Heart Association (ACC/AHA) guideline, the current
clinical standard. The older JNC7 guideline used 140/90. That is a real,
also defensible alternative, and using it would label fewer people High.
We did not use it.

**Why "or":** high blood pressure is diagnosed if either number is
elevated, so either one is enough.

**Averaging the readings:** each person has up to four readings of each
number. We average readings **2, 3 and 4** (`BPXSY2–4`, `BPXDI2–4`) and
skip reading 1. The first reading tends to run high because of a brief
nervous response to the procedure, and blood pressure research commonly
uses the later, calmer readings. Missing readings are ignored in the
average (`na.rm = TRUE`), so someone with only two readings is averaged
over those two.

**People with no usable reading:** 315 people had no valid reading at all
(5.7% of 5,533). R returns `NaN`, not `NA`, when it averages nothing, and
these people cannot be labelled, so they were removed. This leaves
**5,218** people, the final analysis sample.

**Result:**

| Label | People | Share |
| ----- | ------:| -----:|
| High  | 2,328  | 44.6% |
| Low   | 2,890  | 55.4% |

This is in line with the roughly 45% prevalence the CDC reports for U.S.
adults under the same definition, which is a useful check that the
pipeline is working.

**Limit of this definition:** it uses measured blood pressure only. It
does not take into account whether someone is on blood pressure
medication. A person whose pressure is controlled by medication is
labelled Low. Our outcome is therefore "elevated blood pressure at the
time of the exam," not "has a diagnosis of hypertension."

---

## 2. Smoking status

**Decision:** combine two questions into three groups.

| Group   | Rule                                                                     |
| ------- | ------------------------------------------------------------------------ |
| Never   | `SMQ020 == 2` (has not smoked 100 or more cigarettes in life)            |
| Current | `SMQ020 == 1` and `SMQ040` is 1 or 2 (smokes every day or some days)     |
| Former  | `SMQ020 == 1` and `SMQ040 == 3` (smoked 100 or more, does not smoke now) |

**Why two questions:** neither question alone identifies a former smoker.
`SMQ040` is only asked of people who answered Yes to `SMQ020`, which is
why it is blank for never-smokers (see the data quality log).

**Result:**

| Group   | People | Share |
| ------- | ------:| -----:|
| Never   | 3,089  | 59.2% |
| Former  | 1,208  | 23.2% |
| Current | 921    | 17.7% |
| Missing | 0      | 0%    |

Every person fits one of the three groups.

---

## 3. Physical activity level

**Decision:** combine two yes/no questions about recreational activity
into three groups.

| Group    | Rule                                                        |
| -------- | ----------------------------------------------------------- |
| High     | `PAQ650 == 1` (does vigorous recreational activity)         |
| Moderate | `PAQ650 == 2` and `PAQ665 == 1` (no vigorous, but moderate) |
| Low      | `PAQ650 == 2` and `PAQ665 == 2` (neither)                   |

**Trade-off:** NHANES has a much fuller activity questionnaire, including
work-related activity and minutes per week. We use only these two
recreational questions to get a simple three-level variable. Someone with
a physically demanding job but no recreational exercise is classified
Low. This is a deliberate simplification.

**Result:**

| Group    | People | Share |
| -------- | ------:| -----:|
| Low      | 2,738  | 52.5% |
| High     | 1,296  | 24.8% |
| Moderate | 1,184  | 22.7% |
| Missing  | 0      | 0%    |

---

## 4. Race / ethnicity

**Decision:** use the CDC variable `RIDRETH3` ("Race/Hispanic origin w/
NH Asian"), and convert its codes into labels.

**Codebook check:** before writing the labels we looked the codes up with
`nhanesCodebook("DEMO_J", "RIDRETH3")` and in
`docs/codebook/DEMO_J.htm`. The CDC describes the variable as a "recode
of reported race and Hispanic origin information, with Non-Hispanic Asian
Category."

| Code | CDC description                    | Label used         |
| ----:| ---------------------------------- | ------------------ |
| 1    | Mexican American                   | Mexican American   |
| 2    | Other Hispanic                     | Other Hispanic     |
| 3    | Non-Hispanic White                 | Non-Hispanic White |
| 4    | Non-Hispanic Black                 | Non-Hispanic Black |
| 6    | Non-Hispanic Asian                 | Non-Hispanic Asian |
| 7    | Other Race, including Multi-Racial | Other/Multi-Racial |

There is **no code 5** in this variable. The numbering skips from 4 to 6,
so the code values must be copied from the codebook, not guessed.

**Why `RIDRETH3` and not `RIDRETH1`:** `RIDRETH3` reports Non-Hispanic
Asian as its own group. The older variable folds it into "Other."

**Result:**

| Group              | People | Share |
| ------------------ | ------:| -----:|
| Non-Hispanic White | 1,811  | 34.7% |
| Non-Hispanic Black | 1,214  | 23.3% |
| Non-Hispanic Asian | 740    | 14.2% |
| Mexican American   | 700    | 13.4% |
| Other Hispanic     | 477    | 9.1%  |
| Other/Multi-Racial | 276    | 5.3%  |
| Missing            | 0      | 0%    |

**Note:** these group sizes reflect how NHANES samples people, not the
U.S. population. NHANES deliberately oversamples some groups, and this
analysis is unweighted.

---

## 5. Income group

**Decision:** use the income-to-poverty ratio `INDFMPIR` (household
income divided by the official poverty line for that household size) and
cut it into four groups.

| Group              | Rule               |
| ------------------ | ------------------ |
| Below poverty line | `INDFMPIR < 1`     |
| 1-2x poverty line  | `1 ≤ INDFMPIR < 2` |
| 2-4x poverty line  | `2 ≤ INDFMPIR < 4` |
| 4x+ poverty line   | `INDFMPIR ≥ 4`     |

A value of 1.0 means income exactly at the poverty line. NHANES caps the
variable at 5.0.

**Why this variable:** it measures economic position at the household
level, which is more meaningful than a country-level proxy.

**Result:**

| Group              | People  | Share     |
| ------------------ | -------:| ---------:|
| 1-2x poverty line  | 1,274   | 24.4%     |
| 2-4x poverty line  | 1,238   | 23.7%     |
| 4x+ poverty line   | 1,165   | 22.3%     |
| Below poverty line | 872     | 16.7%     |
| **Missing**        | **669** | **12.8%** |

**Missing income:** 669 people have no income-to-poverty ratio (they did
not report household income). They are kept in the dataset with a missing
income group. They will be left out of the predictive model, which needs
all of its variables, but they remain in analyses that do not use income.
Missing income is likely not random (people may decline to report income
for reasons related to their circumstances), so results by income group
describe only the people who reported income.

---

## 6. Age groups

**Decision:** cut age in years (`RIDAGEYR`) into five groups.

| Group | Ages                          |
| ----- | ----------------------------- |
| 18-29 | 18 up to but not including 30 |
| 30-44 | 30 up to but not including 45 |
| 45-59 | 45 up to but not including 60 |
| 60-74 | 60 up to but not including 75 |
| 75+   | 75 and older                  |

**Edge convention:** `cut(..., right = FALSE)` makes each group include
its lower edge and exclude its upper edge, so a 30-year-old is in "30-44",
not "18-29". A different convention would quietly move people between
groups, so it is written down here.

**Result:**

| Group   | People | Share |
| ------- | ------:| -----:|
| 18-29   | 975    | 18.7% |
| 30-44   | 1,131  | 21.7% |
| 45-59   | 1,201  | 23.0% |
| 60-74   | 1,344  | 25.8% |
| 75+     | 567    | 10.9% |
| Missing | 0      | 0%    |

---

## 7. Summary of the final dataset

- **5,218 adults** with a usable blood pressure (from 5,533 after the
  merge; 315 removed for having no valid reading).
- **Outcome:** 44.6% High, 55.4% Low.
- **Complete variables:** smoking status, activity level, race/ethnicity
  and age group have no missing values.
- **Incomplete variable:** income group is missing for 669 people (12.8%).

## 8. Peer feedback 1: age and physical activity are correlated

**Feedback (Directive 4B, issue 1):** logistic regression is sensitive to
correlated predictors, and age and physical activity are inversely
correlated. How might the model be modified, or a sensitivity analysis done?

**Decision:** keep both variables in the main model, and add a collinearity
check and a sensitivity analysis (`R/05-peer-feedback.R`). We did not drop
either one. Age is the strongest factor in the project, and activity is one
of the factors the project set out to study, so removing either would
change the question.

**Are they related?** Yes, but only modestly.

| Activity level | People | Average age | % with high blood pressure |
|---|---:|---:|---:|
| Low | 2,334 | 52.9 | 48.5% |
| Moderate | 1,035 | 53.6 | 48.5% |
| High | 1,120 | 39.3 | 31.3% |

The Spearman rank correlation between age and activity level (Low < Moderate
< High) is **-0.26**. The relationship is not a straight line: Low and
Moderate activity groups have almost the same average age, and it is the
High-activity group that is much younger.

**Checks and results**

| Check | Result |
|---|---|
| Variance inflation factor (VIF): age / BMI / activity | 1.20 / 1.08 / 1.17 |
| Age odds ratio, model with activity (A) / without activity (B) | 1.04 / 1.05 |
| High-activity odds ratio vs Low, with age (A) | 0.896 (95% CI 0.728 to 1.10) |
| High-activity odds ratio vs Low, without age (C) | 0.531 (95% CI 0.440 to 0.641) |
| Moderate-activity odds ratio vs Low, with age (A) / without age (C) | 1.10 (0.91 to 1.33) / 1.06 (0.884 to 1.27) |
| AIC, models A / B / C (lower is better) | about 3826 / 3825 / 4171 |
| Test accuracy, models A / B / C | 66.7% / 67.2% / 59.0% |
| Age × activity interaction (likelihood-ratio test) | deviance 0.98 on 2 df, p = 0.61 |

**Conclusion:** the overlap is real but mild, and it does not change our
conclusions.
- All three VIFs are far below the usual warning level of about 5.
- **Removing activity (B)** left age's odds ratio, the model fit
  (AIC 3825 against 3826) and test accuracy essentially unchanged. The
  accuracy difference is under 1 percentage point, fewer than 10 of the
  1,347 test people. So activity was not distorting age.
- **Removing age (C)** changed activity a lot. Without age, high activity
  looks strongly protective (odds ratio 0.53, about 47% lower odds). With age
  in the model it shrinks to 0.90, and its confidence interval includes 1,
  so there is no clear effect. The reason is that highly active people are
  younger (average age 39.3, against 52.9 for Low activity), so ignoring age
  credits activity with an effect that belongs to age. This is
  **confounding**. Model C also fits much worse (AIC 4171, accuracy 59.0%),
  so it is a diagnostic and not a candidate model.
- **Interaction:** there is no evidence that the effect of activity differs
  by age (p = 0.61), so a single activity effect for all ages is reasonable.

This confirms our earlier finding that activity shows no clear effect once
age is accounted for, and shows it is not an artefact of keeping both
variables in the model.

**Limits:**
- The VIF for activity uses a 1 to 3 coding of a three-level factor, so it is approximate.
- A sensitivity analysis shows how much results depend on a modelling
  choice. It does not prove which model is "true".
- Activity is self-reported and covers recreational activity only (§3), so a
  null effect here does not show that physical activity does not matter.
- The data are cross-sectional, so none of these results show cause.

## 9. Peer feedback 2: from two outcome classes to three

**Feedback (Directive 4B, issue 2):** how might the single binary
classifier become a multinomial (or multiple binary) classifier of high vs
normal vs low blood pressure?

**Decision:** split the old "Low" group into **Normal** and **Elevated**
using the 2017 ACC/AHA categories, and fit a multinomial logistic regression
(`nnet::multinom`) with Normal as the reference category. "High" is
unchanged, so the new model is a refinement of the old one, trained and
tested on the same people (3,142 for training, 1,347 for testing).

| Category | Rule | People | Share |
|---|---|---:|---:|
| Normal | systolic < 120 and diastolic < 80 | 2,092 | 40.1% |
| Elevated | systolic 120 to 129 and diastolic < 80 | 798 | 15.3% |
| High | systolic ≥ 130 or diastolic ≥ 80 | 2,328 | 44.6% |

**Check:** in the 4,489 people used for modelling (1,811 Normal, 692
Elevated, 1,986 High), every High person carries the old High label, and no
Normal or Elevated person does. The new High is the same label as before.

**Results (test set, 1,347 people)**

| Measure | Result |
|---|---|
| Three-category accuracy | 61.1% |
| Baseline (always guess the most common category) | 44.5% |
| Collapsed to High vs not High | 66.4% |
| Original binary model | 66.7% |
| Share of each category found: Normal / Elevated / High | 65.9% / 0.0% / 78.4% |

- **Beats the baseline by about 17 percentage points.** A three-way problem is harder, so a lower
  accuracy than the binary 66.7% is expected.
- **Collapsed back to High vs not High, the accuracy is essentially the same
  as the original model** (66.4% against 66.7%). The split adds detail
  without making the original answer worse.
- **Elevated was never predicted.** The model placed no test person in
  that category (every "Predicted Elevated" cell is 0), so none of the 209
  Elevated test people were found. Age and BMI do raise the odds of
  Elevated rather than Normal (odds ratio 1.04 per year of age, 95% CI 1.03
  to 1.05; 1.06 per BMI point, 95% CI 1.04 to 1.07), but never enough to make
  Elevated the single most likely category for anyone. A likely reason is that
  Elevated is the smallest group and sits between the other two, so the
  factors in this dataset cannot separate it from its neighbours.

**True "Low" blood pressure (hypotension) is not modelled as its own
class in this round.** We counted the people with an average systolic below
90 or an average diastolic below 60, the usual rule of thumb: **696 people
(13.3%)**. That is large enough to model, which is more than we expected before
checking. We still left it out, for these reasons:
1. A blood-pressure number alone does not make low blood pressure a medical
   problem. It matters when it causes symptoms, and we have no symptom or
   medication information, so many of these 696 people may be healthy.
2. **33 of them are the people with a diastolic reading of 0** (§7), a
   measurement artefact and not a physiological finding.
3. A Low class would need a rule for people who are Low on one number and High
   on the other, so that "High" stays the same label. We have not tested
   how many people that affects.
4. Given the result above, where even Elevated could not be recognised, we
   would not expect a fourth class to be easier. We have not tested that either.

**Alternatives considered:**
- **Ordinal logistic regression** (`MASS::polr`): the categories are ordered,
  and this model uses that order. It assumes each factor has the same effect at
  every step between categories, which we did not test.
- **Several binary models** (one per category against the rest): simpler to
  explain, but the separate probabilities do not add up to 1 and have to be
  reconciled.