# Issue #28: Country case studies
#
# Looks at the countries the models get most wrong (from R/12_residuals.R),
# plus the United States, which the main dataset excludes (secondary
# enrollment missing in 12 of 20 years) but which is predicted here from its
# 8 fully reported years (md$usa: 2005, 2013-2019).
#
# Two models are followed throughout: the polynomial (best 4-predictor model)
# and OLS extended (best linear model; adds year, region, income group and the
# GDP x education interaction). For 2000-2014 the lines are in-sample fits;
# 2015-2019 are true out-of-sample predictions.
#
# Also cross-checks output/tables/outliers_flagged.csv: are the big misses
# explained by flagged shocks or data problems?

source("R/model_predictions.R")
library(ggplot2)

model_data <- readRDS("data/processed/model_data.rds")

case_models <- c("Polynomial", "OLS_extended")

case_countries <- c(
  "United States",
  "Lesotho", "Eswatini",       # HIV/AIDS: predicted far too high
  "Russian Federation",        # rich, low life expectancy: too high
  "Cabo Verde",                # region dummy pulls it down: too low
  "Costa Rica"                 # outlives its income: too low
)

# --------------------------------------------------
# 1. Predictions for every country-year (train + test) and the US
# --------------------------------------------------

all_rows <- rbind(
  cbind(model_data$train, period = "fit (2000-2014)"),
  cbind(model_data$test, period = "test (2015-2019)")
)
all_rows_scaled <- rbind(model_data$train_scaled, model_data$test_scaled)

usa <- model_data$usa
usa$period <- ifelse(usa$year >= 2015, "test (2015-2019)", "outside main data")

predict_frame <- function(df, df_scaled) {
  preds <- predict_models(df, df_scaled, case_models)
  out <- df[, c("country", "iso3c", "year", "region", "income", "period",
                "life_exp", "gdp_pc", "u5_mort", "sec_enroll")]
  for (id in case_models) {
    out[[paste0("pred_", id)]] <- preds[[id]]
    out[[paste0("resid_", id)]] <- out$life_exp - preds[[id]]
  }
  out
}

preds_all <- predict_frame(all_rows, all_rows_scaled)
preds_usa <- predict_frame(usa, model_data$usa_scaled)

case_preds <- rbind(
  preds_all[preds_all$country %in% case_countries, ],
  preds_usa
)
case_preds$country <- factor(case_preds$country, levels = case_countries)
case_preds <- case_preds[order(case_preds$country, case_preds$year), ]
rownames(case_preds) <- NULL

stopifnot(all(case_countries %in% case_preds$country))

# --------------------------------------------------
# 2. Summary per country: mean residual in the fit years and test years
# --------------------------------------------------
# Residual = actual - predicted: positive = model predicted too low.

summary_rows <- list()
for (cn in case_countries) {
  d <- case_preds[case_preds$country == cn, ]
  test_rows <- d$period == "test (2015-2019)"
  fit_rows <- d$period == "fit (2000-2014)"
  latest <- which.max(d$year)   # not every country has a 2019 row
  for (id in case_models) {
    r <- d[[paste0("resid_", id)]]
    summary_rows[[length(summary_rows) + 1]] <- data.frame(
      country = cn,
      model = model_label(id),
      income = as.character(d$income[1]),
      region = as.character(d$region[1]),
      latest_year = d$year[latest],
      life_exp_latest = d$life_exp[latest],
      gdp_pc_latest = round(d$gdp_pc[latest]),
      u5_mort_latest = d$u5_mort[latest],
      mean_resid_fit = if (any(fit_rows)) mean(r[fit_rows]) else NA_real_,
      mean_resid_test = mean(r[test_rows])
    )
  }
}
case_summary <- do.call(rbind, summary_rows)

cat("=== CASE STUDIES: mean residual (actual - predicted, years) ===\n")
print(case_summary, row.names = FALSE, digits = 3)

# --------------------------------------------------
# 3. Cross-check against the flagged outliers
# --------------------------------------------------
# Every flagged life-expectancy value that is in the main dataset, with the
# models' residual for that country-year and how unusual that residual is
# (percentile of |residual| across all 2,409 rows).

flags <- read.csv("output/tables/outliers_flagged.csv")
flags <- flags[flags$indicator == "life_exp", c("country", "iso3c", "year", "flag")]

flag_check <- merge(flags, preds_all, by = c("country", "iso3c", "year"))
for (id in case_models) {
  all_abs <- abs(preds_all[[paste0("resid_", id)]])
  flag_check[[paste0("abs_resid_pctile_", id)]] <-
    round(100 * ecdf(all_abs)(abs(flag_check[[paste0("resid_", id)]])))
}
flag_check <- flag_check[order(flag_check$year), c(
  "country", "year", "flag", "period", "life_exp",
  paste0("resid_", case_models), paste0("abs_resid_pctile_", case_models)
)]

flags_in_main <- nrow(flag_check)
flags_total <- nrow(flags)
flagged_cases <- intersect(flags$country, case_countries)

cat("\n=== FLAGGED LIFE-EXPECTANCY OUTLIERS IN THE MAIN DATASET ===\n")
cat(flags_in_main, "of", flags_total, "flagged values are in the main dataset;",
    sum(flag_check$period == "test (2015-2019)"), "are in the test years.\n")
cat("Case-study countries with a flagged life-expectancy value:",
    if (length(flagged_cases)) paste(flagged_cases, collapse = ", ") else "none", "\n")
print(flag_check, row.names = FALSE, digits = 3)

dir.create("output/tables", recursive = TRUE, showWarnings = FALSE)
dir.create("output/figures", recursive = TRUE, showWarnings = FALSE)

write.csv(case_preds, "output/tables/case_study_predictions.csv", row.names = FALSE)
write.csv(case_summary, "output/tables/case_study_summary.csv", row.names = FALSE)
write.csv(flag_check, "output/tables/case_study_outlier_check.csv", row.names = FALSE)

# --------------------------------------------------
# 4. Figure: actual vs predicted, 2000-2019, one panel per country
# --------------------------------------------------

line_data <- rbind(
  data.frame(country = case_preds$country, year = case_preds$year,
             series = "Actual", value = case_preds$life_exp),
  data.frame(country = case_preds$country, year = case_preds$year,
             series = "Polynomial", value = case_preds$pred_Polynomial),
  data.frame(country = case_preds$country, year = case_preds$year,
             series = "OLS extended", value = case_preds$pred_OLS_extended)
)
line_data$series <- factor(line_data$series,
                           levels = c("Actual", "Polynomial", "OLS extended"))

# Break lines where years are missing (the US has no 2006-2012), so the plot
# doesn't draw values that don't exist
line_data <- line_data[order(line_data$country, line_data$series, line_data$year), ]
line_data$segment <- ave(line_data$year, line_data$country, line_data$series,
                         FUN = function(y) cumsum(c(1, diff(y) > 1)))
seg_key <- paste(line_data$country, line_data$series, line_data$segment)
line_data$seg_n <- as.numeric(table(seg_key)[seg_key])

# Panel titles carry the story in a few words
panel_titles <- c(
  "United States" = "United States: rich, lives shorter",
  "Lesotho" = "Lesotho: HIV/AIDS",
  "Eswatini" = "Eswatini: HIV/AIDS",
  "Russian Federation" = "Russia: high income, low life expectancy",
  "Cabo Verde" = "Cabo Verde: far above its region",
  "Costa Rica" = "Costa Rica: outlives its income"
)
line_data$panel <- factor(panel_titles[as.character(line_data$country)],
                          levels = panel_titles)

series_colors <- c("Actual" = "#191919", "Polynomial" = "#257de0",
                   "OLS extended" = "#f47230")
series_widths <- c("Actual" = 1.1, "Polynomial" = 0.8, "OLS extended" = 0.8)

text_main <- "#191919"
text_muted <- "#666666"
grid_col <- "#e6e6e6"

fig <- ggplot(line_data, aes(x = year, y = value, colour = series)) +
  annotate("rect", xmin = 2014.5, xmax = 2019.5, ymin = -Inf, ymax = Inf,
           fill = "#f2f2f2") +
  geom_line(aes(linewidth = series, group = interaction(series, segment))) +
  geom_point(data = line_data[line_data$series == "Actual", ], size = 1.2) +
  # A single year (US 2005) has no line to draw, so show it as a dot
  geom_point(data = line_data[line_data$seg_n == 1 & line_data$series != "Actual", ],
             size = 1.6) +
  scale_colour_manual(values = series_colors) +
  scale_linewidth_manual(values = series_widths, guide = "none") +
  scale_x_continuous(breaks = c(2000, 2005, 2010, 2015, 2019)) +
  facet_wrap(~ panel, ncol = 3, scales = "free_y") +
  labs(
    title = "Case studies: actual life expectancy against the polynomial and OLS extended",
    subtitle = paste0(
      "Shaded = 2015-2019 test years (true predictions); earlier years are ",
      "in-sample fits. The US is not in the training data: only its 8 fully ",
      "reported years are shown."
    ),
    x = NULL, y = "Life expectancy (years)",
    caption = "Each panel has its own y-axis. Source: World Bank WDI."
  ) +
  theme_minimal(base_size = 11) +
  theme(
    text = element_text(colour = text_main),
    axis.text = element_text(colour = text_muted),
    panel.grid.minor = element_blank(),
    panel.grid.major = element_line(colour = grid_col, linewidth = 0.3),
    plot.title = element_text(face = "bold", size = 12),
    plot.title.position = "plot",
    plot.subtitle = element_text(size = 9.5),
    plot.caption = element_text(colour = text_muted, size = 8, hjust = 0),
    plot.caption.position = "plot",
    legend.position = "top",
    legend.justification = "left",
    legend.title = element_blank(),
    strip.text = element_text(face = "bold", hjust = 0, size = 9.5)
  )

ggsave("output/figures/case_studies.png", fig,
       width = 10, height = 6.5, dpi = 300, bg = "white")

cat("\nCase studies completed successfully!\n")
