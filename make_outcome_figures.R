#!/usr/bin/env Rscript
# Figures 1 and 2 from the accepted analysis result object. Fits nothing and reads no call-level
# file: both figures are drawn from primary_analysis_results.rds, which primary_analysis.Rmd
# writes. The quarantined SIMULATED figures in manuscript/ are a different thing and are untouched.
#
#     Rscript make_outcome_figures.R
suppressMessages({library(ggplot2); library(dplyr)})
RES <- "primary_analysis_results.rds"
if (!file.exists(RES)) stop(RES, " does not exist; render primary_analysis.Rmd first.", call. = FALSE)
r <- readRDS(RES)
stopifnot("results must come from a production run" = identical(r$analysis_mode, "production"))
arm <- function(x) ifelse(grepl("^PE", x), "PE-backed", "Non-PE")
pay <- function(x) ifelse(x == "Medicaid", "Medicaid", "Commercial")
cols <- c(Commercial = "#0C5A30", Medicaid = "#7F8C8D")
base <- theme_minimal(base_size = 10) + theme(legend.position = "bottom", panel.grid.major.x = element_blank())

# Figure 1: observed obtainment with Wilson 95% intervals, analysed pairs.
t2 <- r$table2 %>% mutate(Ownership = arm(Ownership), Payer = pay(Payer), p = n_obtained / n)
w <- t(mapply(function(x, n) prop.test(x, n, correct = FALSE)$conf.int, t2$n_obtained, t2$n))
t2$lo <- w[, 1]; t2$hi <- w[, 2]
p1 <- ggplot(t2, aes(Ownership, p, fill = Payer)) +
  geom_col(position = position_dodge(0.8), width = 0.7) +
  geom_errorbar(aes(ymin = lo, ymax = hi), position = position_dodge(0.8), width = 0.2) +
  geom_text(aes(y = 0.04, label = sprintf("%d/%d", n_obtained, n)), position = position_dodge(0.8),
            colour = "white", size = 3) +
  scale_y_continuous(labels = function(x) paste0(round(100 * x), "%"), limits = c(0, 1)) +
  scale_fill_manual(values = cols) +
  labs(x = NULL, y = "Calls offered an appointment", fill = "Insurance presented") + base
ggsave("figures/fig_outcome_obtainment.png", p1, width = 6.5, height = 4.5, dpi = 300)

# Figure 2: observed waits among calls that obtained an appointment (the wait-time model frame).
f <- r$fit_wt_primary$frame %>%
  transmute(days = business_days, Ownership = ifelse(pe == 1, "PE-backed", "Non-PE"),
            Payer = ifelse(medicaid == 1, "Medicaid", "Commercial"))
stopifnot(nrow(f) == sum(r$table3$n))
p2 <- ggplot(f, aes(Ownership, days, fill = Payer)) +
  geom_boxplot(position = position_dodge(0.8), width = 0.7, outlier.size = 0.8) +
  scale_fill_manual(values = cols) +
  labs(x = NULL, y = "Business days to the offered appointment", fill = "Insurance presented") + base
ggsave("figures/fig_outcome_wait_times.png", p2, width = 6.5, height = 4.5, dpi = 300)
cat(sprintf("Wrote figures/fig_outcome_obtainment.png (%d calls) and figures/fig_outcome_wait_times.png (%d calls).\n",
            sum(t2$n), nrow(f)))
