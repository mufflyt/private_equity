#!/usr/bin/env Rscript
# POST HOC. Not part of SAP.lock; requested by the PI on 2026-12-13 after the primary results
# were known. Model-standardized (counterfactual) Medicaid obtainment from the FROZEN primary
# obtainment model: the same fitted model, with ownership set to PE-backed and to non-PE for the
# same calls. Nothing is refitted. Reads primary_analysis_results.rds only.
#
#     Rscript posthoc_counterfactual.R
#
# Each call keeps its own vulnerability index and its pair's estimated random intercept.
# Intervals: 10,000 draws of the fixed effects from their estimated sampling distribution, pair
# intercepts held at their estimates. They do not make the comparison causal.
suppressMessages({library(glmmTMB); library(ggplot2)})
RES <- "primary_analysis_results.rds"
if (!file.exists(RES)) stop(RES, " does not exist; the primary analysis must be run first.", call. = FALSE)
r <- readRDS(RES); stopifnot(identical(r$analysis_mode, "production"))
m <- r$fit_ob_primary; f <- m$frame
b <- fixef(m)$cond; V <- vcov(m)$cond
stopifnot(identical(names(b), c("(Intercept)", "pe", "svi_z")))
u <- ranef(m)$cond$pair[as.character(f$pair), 1]
set.seed(20261213)
B <- rbind(b, MASS::mvrnorm(10000, b, V))                      # row 1 is the estimate itself
p_if <- function(pe, rows) plogis(outer(rep(1, sum(rows)), B[, 1]) + pe * outer(rep(1, sum(rows)), B[, 2]) +
                                    outer(f$svi_z[rows], B[, 3]) + u[rows])   # calls x draws
est <- function(x) c(estimate = unname(x[1]), lo = unname(quantile(x[-1], .025)), hi = unname(quantile(x[-1], .975)))
all_rows <- rep(TRUE, nrow(f)); pe_rows <- f$pe == 1
pe_all <- colMeans(p_if(1, all_rows)); non_all <- colMeans(p_if(0, all_rows))
non_on_pe <- colMeans(p_if(0, pe_rows)); n_pe <- sum(pe_rows); obs_pe <- sum(f$obtained[pe_rows])
out <- rbind(
  data.frame(class = "POST HOC", population = sprintf("all %d analysed Medicaid calls", nrow(f)),
             quantity = c("obtainment if every clinician were PE-backed", "obtainment if every clinician were non-PE",
                          "difference, PE-backed minus non-PE"),
             rbind(est(pe_all), est(non_all), est(pe_all - non_all))),
  data.frame(class = "POST HOC", population = sprintf("the %d Medicaid calls to PE-backed clinicians", n_pe),
             quantity = c("observed obtainment", "obtainment had the same calls gone to non-PE clinicians",
                          "appointments not obtained (counterfactual minus observed, calls)"),
             rbind(c(estimate = obs_pe / n_pe, lo = NA, hi = NA), est(non_on_pe), est(n_pe * non_on_pe - obs_pe))))
print(out, digits = 3, row.names = FALSE)
write.csv(out, "posthoc_counterfactual_results.csv", row.names = FALSE)

w <- prop.test(obs_pe, n_pe, correct = FALSE)$conf.int
d <- data.frame(what = factor(c("Observed,\nPE-backed", "Same calls,\nif non-PE"), levels = c("Observed,\nPE-backed", "Same calls,\nif non-PE")),
                p = c(obs_pe / n_pe, est(non_on_pe)[["estimate"]]), lo = c(w[1], est(non_on_pe)[["lo"]]), hi = c(w[2], est(non_on_pe)[["hi"]]))
g <- ggplot(d, aes(what, p, fill = what)) + geom_col(width = 0.6) + geom_errorbar(aes(ymin = lo, ymax = hi), width = 0.15) +
  geom_text(aes(y = 0.05, label = sprintf("%.1f%%", 100 * p)), colour = "white", size = 3.5) +
  scale_y_continuous(labels = function(x) paste0(round(100 * x), "%"), limits = c(0, 1)) +
  scale_fill_manual(values = c("#7F8C8D", "#BFC5C7"), guide = "none") +
  labs(x = NULL, y = sprintf("Medicaid calls offered an appointment (n = %d)", n_pe)) +
  theme_minimal(base_size = 10) + theme(panel.grid.major.x = element_blank())
ggsave("figures/fig_posthoc_counterfactual.png", g, width = 4.5, height = 4.5, dpi = 300)
source("R/artifact_inputs.R"); record_artifact_inputs("posthoc_counterfactual_results.csv", c("posthoc_counterfactual.R", RES))
cat("POST HOC. Wrote posthoc_counterfactual_results.csv and figures/fig_posthoc_counterfactual.png\n")
