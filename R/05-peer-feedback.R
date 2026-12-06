# R/05-peer-feedback.R
# Directive 4B: two issues from the peer evaluations.
#  Issue 1: age and physical activity are correlated
#           -> collinearity check + sensitivity analysis
#  Issue 2: one binary outcome (High / Not high)
#           -> a three-category outcome (Normal / Elevated / High)

# STEP 1 -> Setup: load the data and rebuild the same split

library(dplyr)
library(ggplot2)
library(broom)
library(nnet)   # multinom(); it ships with R, nothing extra to install

dir.create("output/figures", recursive = TRUE, showWarnings = FALSE)

nhanes_adults <- readRDS("data/clean/nhanes_adults_clean.rds")

model_data <- nhanes_adults %>%
  mutate(
    hypertension_bin = if_else(hypertension == "High", 1, 0),
    smoking_status = factor(smoking_status, levels = c("Never", "Former", "Current")),
    activity_level = factor(activity_level, levels = c("Low", "Moderate", "High")),
    race_ethnicity = factor(race_ethnicity),
    income_group = factor(income_group)
  ) %>%
  filter(!is.na(BMXBMI), !is.na(smoking_status), !is.na(activity_level),
         !is.na(race_ethnicity), !is.na(income_group))

set.seed(1)
train_idx <- sample(seq_len(nrow(model_data)), size = 0.7 * nrow(model_data))
train <- model_data[train_idx, ]
test  <- model_data[-train_idx, ]

nrow(train); nrow(test)

# STEP 2 -> Issue 1: age and physical activity
# **The concern, in plain words.** A logistic regression tries to answer
# "what does activity add, *holding age fixed*?" If younger people are much
# more active, then activity and age carry overlapping information, and it
# becomes hard to tell their effects apart.

# How strongly are age and activity related?

# **Our plan:** do not assume the problem is big or small. Measure it first,
# then test whether our conclusions depend on it.

# Spearman correlation: age (years) against activity coded 1 = Low, 2 = Moderate, 3 = High
cor_age_activity <- cor(model_data$RIDAGEYR,
                        as.numeric(model_data$activity_level),
                        method = "spearman")
cor_age_activity

# Who is in each activity group?
activity_profile <- model_data %>%
  group_by(activity_level) %>%
  summarise(
    n = n(),
    mean_age = round(mean(RIDAGEYR), 1),
    high_bp_pct = round(mean(hypertension_bin) * 100, 1),
    .groups = "drop"
  )
activity_profile

# Figures

activity_mix <- model_data %>%
  count(age_group, activity_level) %>%
  group_by(age_group) %>%
  mutate(pct = n / sum(n) * 100) %>%
  ungroup()

p_mix <- ggplot(activity_mix, aes(x = age_group, y = pct, fill = activity_level)) +
  geom_col() +
  geom_label(aes(label = paste0(round(pct, 1), "%"), group = activity_level),
             position = position_stack(vjust = 0.5),
             fill = "white", linewidth = 0, show.legend = FALSE) +
  scale_fill_manual(values = c(Low = "#E1A657", Moderate = "#2F8F7F", High = "#13233A")) +
  labs(title = "Physical activity level within each age group",
       x = "Age group", y = "Percent of people", fill = "Activity level") +
  theme_minimal()

ggsave("output/figures/05-activity-by-age.png", p_mix, width = 7, height = 4.5, dpi = 150)
p_mix

# How much do the predictors overlap? (variance inflation factor)
# VIF = 1 / (1 - R^2), where R^2 says how well the OTHER predictors can
# reproduce this one. VIF = 1: no overlap. About 5 or more: worth a look.
# 10 or more: serious.

# **What this does:** for each predictor, it asks "how well can I rebuild this
# variable from all the other predictors?" If the answer is "almost perfectly",
# the variable adds little new information and its odds ratio becomes
# unstable. `activity_num` (coded 1–3) is a simple stand-in for the three-level
# factor, so treat its VIF as approximate.

vif_from <- function(formula, data) {
  r2 <- summary(lm(formula, data = data))$r.squared
  1 / (1 - r2)
}

train$activity_num <- as.numeric(train$activity_level)

vif_table <- tibble::tibble(
  predictor = c("Age (RIDAGEYR)", "BMI (BMXBMI)", "Activity level (coded 1-3)"),
  vif = round(c(
    vif_from(RIDAGEYR ~ BMXBMI + smoking_status + activity_level + race_ethnicity + income_group, train),
    vif_from(BMXBMI ~ RIDAGEYR + smoking_status + activity_level + race_ethnicity + income_group, train),
    vif_from(activity_num ~ RIDAGEYR + BMXBMI + smoking_status + race_ethnicity + income_group, train)
  ), 2)
)
vif_table

# Sensitivity analysis: re-fit the model three ways
# **What a sensitivity analysis is:** you change one assumption (here: which of
# the two correlated variables is in the model) and check whether the
# conclusions change. If they hardly move, the result is **robust**. If they
# move a lot, we would confirm it in the report.

full_formula <- hypertension_bin ~ RIDAGEYR + BMXBMI + smoking_status +
  activity_level + race_ethnicity + income_group

m_full  <- glm(full_formula, data = train, family = binomial)
m_noact <- glm(update(full_formula, . ~ . - activity_level), data = train, family = binomial)
m_noage <- glm(update(full_formula, . ~ . - RIDAGEYR),       data = train, family = binomial)

models <- list(
  "A: full model (original)" = m_full,
  "B: without activity"      = m_noact,
  "C: without age"           = m_noage
)

# Compare them on fit and on the test set
# **What AIC is:** a score of how well a model fits, with a penalty for extra
# variables. **Lower is better**, and differences of a few points are not
# meaningful. It is only comparable between models fitted on the same rows,
# which is true here.

test_accuracy <- function(m) {
  p <- predict(m, newdata = test, type = "response")
  mean(if_else(p >= 0.5, 1, 0) == test$hypertension_bin)
}

model_compare <- tibble::tibble(
  model = names(models),
  AIC = round(unname(sapply(models, AIC)), 1),
  test_accuracy = round(unname(sapply(models, test_accuracy)), 4)
)
model_compare


# The odds ratios for age and activity in each model
# Table

or_table <- bind_rows(lapply(names(models), function(nm) {
  broom::tidy(models[[nm]], exponentiate = TRUE, conf.int = TRUE) %>%
    mutate(model = nm)
})) %>%
  filter(term %in% c("RIDAGEYR", "activity_levelModerate", "activity_levelHigh")) %>%
  select(model, term, estimate, conf.low, conf.high, p.value) %>%
  mutate(across(c(estimate, conf.low, conf.high), ~ round(., 3)),
         p.value = signif(p.value, 3))
or_table

# Figure of the same table

or_plot_data <- or_table %>%
  mutate(term = recode(term,
                       RIDAGEYR = "Age (per year)",
                       activity_levelModerate = "Moderate vs Low activity",
                       activity_levelHigh = "High vs Low activity"))

p_sens <- ggplot(or_plot_data, aes(x = estimate, y = model, colour = model)) +
  geom_vline(xintercept = 1, linetype = "dashed", colour = "grey40") +
  geom_pointrange(aes(xmin = conf.low, xmax = conf.high), show.legend = FALSE) +
  facet_wrap(~ term, ncol = 1, scales = "free_x") +
  scale_colour_manual(values = c("#13233A", "#2F8F7F", "#E1A657")) +
  labs(title = "Do the odds ratios change when age or activity is removed?",
       subtitle = "Dashed line = no effect (odds ratio 1). Bars = 95% confidence intervals.",
       x = "Odds ratio", y = NULL) +
  theme_minimal()

ggsave("output/figures/05-sensitivity-odds-ratios.png", p_sens, width = 7.5, height = 6, dpi = 150)
p_sens

# Does the activity effect differ by age? (interaction)
# **What an interaction is:** it lets the effect of activity be *different* at
# different ages, instead of forcing one effect for everyone. `anova(...)`
# tests whether adding it improves the model more than chance would.

m_interact <- glm(update(full_formula, . ~ . + RIDAGEYR:activity_level),
                  data = train, family = binomial)

interaction_test <- anova(m_full, m_interact, test = "Chisq")
interaction_test

# STEP 3 -> Issue 2: "High vs not High" to several categories
# **The concern.** Our "Low" group is everyone below 130/80. That mixes people
# with healthy pressure and people who are already above normal but under the
# hypertension line. The reviewer reasonably asked whether the model can tell
# those apart.

# Define the categories
# The ACC/AHA guideline which is the same behind our 130/80 line.

# Category    Rule
# 
# Normal      systolic < 120 and diastolic < 80
# Elevated    systolic 120 - 129 and diastolic < 80
# High        systolic >= 130 or diastolic >= 80 (our existing label)


classify_bp <- function(sys, dia) {
  factor(
    case_when(
      sys >= 130 | dia >= 80 ~ "High",
      sys >= 120             ~ "Elevated",   # reached only if sys < 130 and dia < 80
      TRUE                   ~ "Normal"
    ),
    levels = c("Normal", "Elevated", "High")  # Normal = the reference level
  )
}

nhanes_adults$bp_category <- classify_bp(nhanes_adults$avg_systolic,
                                         nhanes_adults$avg_diastolic)

category_counts <- nhanes_adults %>%
  count(bp_category) %>%
  mutate(pct = round(n / sum(n) * 100, 1))
category_counts

# What about a real "Low" category
# Medically, "low" blood pressure
# (**hypotension**) usually means below about **90/60**. 
# We will count how many people that is in our sample:

low_bp <- nhanes_adults %>%
  mutate(
    is_low = avg_systolic < 90 | avg_diastolic < 60,
    has_zero_dia = BPXDI2 %in% 0 | BPXDI3 %in% 0 | BPXDI4 %in% 0
  ) %>%
  summarise(
    people_total = n(),
    people_low = sum(is_low, na.rm = TRUE),
    low_with_a_zero_reading = sum(is_low & has_zero_dia, na.rm = TRUE)
  )
low_bp

# Fit the multinomial model
# **What `multinom()` does:** it is the extension of logistic regression to
# more than two outcomes. It picks one category as the **reference** (Normal,
# because we listed it first in `levels`) and fits one set of coefficients for
# "Elevated vs Normal" and another for "High vs Normal". `trace = FALSE` hides
# the fitting log, and `maxit = 500` gives it enough steps to converge.

model_data$bp_category <- classify_bp(model_data$avg_systolic, model_data$avg_diastolic)

# Same rows, same split, now with the new column
train <- model_data[train_idx, ]
test  <- model_data[-train_idx, ]

# Sanity check: "High" here must be exactly the old High label
table(Category = model_data$bp_category, Old_label = model_data$hypertension_bin)

multi_formula <- bp_category ~ RIDAGEYR + BMXBMI + smoking_status +
  activity_level + race_ethnicity + income_group

m_multi <- nnet::multinom(multi_formula, data = train, trace = FALSE, maxit = 500)

# Evaluate on the test set
# **What each number means:**

# - **three_class_accuracy** is the share of test people placed in the right one of the three categories.
# - **three_class_baseline** is the accuracy of always guessing the most common category.
# A three-way problem is harder, so a lower accuracy than the binary 66.7% is
# expected and does not mean the model got worse.
# - **collapsed_to_binary** merges Normal and Elevated back into "not High" and
# scores High vs not High. This is the **fair comparison** with the original model.
# - **recall_by_class** is, for each real category, the share of its people the model found.
# Look for the weakest class. The middle one (Elevated) is often hardest, because it
# sits between the other two. **It is possible that the model almost never predicts
# Elevated**, giving a recall near 0. That is a legitimate result and not a
# coding error: the factors we have cannot separate "slightly elevated" from the
# groups on either side.

test$pred_category <- predict(m_multi, newdata = test, type = "class")

multi_cm <- table(Predicted = test$pred_category, Actual = test$bp_category)
multi_cm

multi_accuracy <- mean(test$pred_category == test$bp_category)
multi_baseline <- max(prop.table(table(train$bp_category)))
recall_by_class <- round(diag(multi_cm) / colSums(multi_cm), 3)

# Compare fairly with the old model: collapse to High vs not High
multi_as_binary_accuracy <- mean((test$pred_category == "High") ==
                                   (test$bp_category == "High"))

c(three_class_accuracy = multi_accuracy,
  three_class_baseline = multi_baseline,
  collapsed_to_binary  = multi_as_binary_accuracy,
  original_binary_model = test_accuracy(m_full))
recall_by_class

# The Odds ratios, for the report:

multi_or <- broom::tidy(m_multi, exponentiate = TRUE, conf.int = TRUE) %>%
  filter(term != "(Intercept)") %>%
  select(y.level, term, estimate, conf.low, conf.high, p.value) %>%
  mutate(across(c(estimate, conf.low, conf.high), ~ round(., 3)),
         p.value = signif(p.value, 3))
multi_or


# Two figures

# Figure 1: how many people fall in each category
p_cat <- ggplot(category_counts, aes(x = bp_category, y = n, fill = bp_category)) +
  geom_col(show.legend = FALSE) +
  geom_text(aes(label = paste0(n, " (", pct, "%)")), vjust = -0.4) +
  scale_fill_manual(values = c(Normal = "#2F8F7F", Elevated = "#E1A657", High = "#13233A")) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.12))) +
  labs(title = "Blood pressure categories in the final sample",
       x = NULL, y = "Number of people") +
  theme_minimal()

ggsave("output/figures/05-bp-categories.png", p_cat, width = 6.5, height = 4.5, dpi = 150)
p_cat

# Figure 2: three-category confusion matrix
cm_df <- as.data.frame(multi_cm)

p_multi_cm <- ggplot(cm_df, aes(x = Actual, y = Predicted, fill = Freq)) +
  geom_tile(colour = "white") +
  geom_text(aes(label = Freq), size = 5) +
  scale_fill_gradient(low = "white", high = "#2F8F7F", guide = "none") +
  scale_y_discrete(limits = rev) +   # list Normal at the top, as in a printed table
  labs(title = "Three-category model: predictions vs reality (test set)",
       x = "Actual category", y = "Predicted category") +
  theme_minimal()

ggsave("output/figures/05-multiclass-confusion-matrix.png", p_multi_cm,
       width = 6, height = 4.5, dpi = 150)
p_multi_cm


# Export the results

write.csv(vif_table,        "output/vif.csv",                       row.names = FALSE)
write.csv(model_compare,    "output/sensitivity_model_compare.csv", row.names = FALSE)
write.csv(or_table,         "output/sensitivity_odds_ratios.csv",   row.names = FALSE)
write.csv(category_counts,  "output/bp_category_counts.csv",        row.names = FALSE)
write.csv(low_bp,           "output/low_bp_check.csv",              row.names = FALSE)
write.csv(as.data.frame(multi_cm), "output/multiclass_confusion_matrix.csv", row.names = FALSE)
write.csv(multi_or,         "output/multiclass_odds_ratios.csv",    row.names = FALSE)

# New: who is in each activity group, recall per category, and the headline numbers
write.csv(activity_profile, "output/activity_profile.csv", row.names = FALSE)

write.csv(data.frame(group  = names(recall_by_class),
                     recall = as.numeric(recall_by_class)),
          "output/multiclass_recall.csv", row.names = FALSE)

write.csv(data.frame(
  cor_age_activity      = cor_age_activity,
  interaction_chisq     = interaction_test$Deviance[2],
  interaction_p         = interaction_test$`Pr(>Chi)`[2],
  three_class_accuracy  = multi_accuracy,
  three_class_baseline  = multi_baseline,
  collapsed_to_binary   = multi_as_binary_accuracy,
  original_binary_model = test_accuracy(m_full)
), "output/peer_feedback_summary.csv", row.names = FALSE)

