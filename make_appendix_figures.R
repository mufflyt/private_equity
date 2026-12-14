#!/usr/bin/env Rscript
# Four further figures for the submission, all from accepted artifacts; nothing is fitted.
#
#     Rscript make_appendix_figures.R
#
#   fig_forest_sensitivity.png   primary and sensitivity analyses (from primary_analysis_results.rds)
#   fig_paired_obtainment.png    POST HOC, descriptive: the same clinician's Medicaid and commercial calls
#   fig_paired_waits.png         POST HOC, descriptive: the same clinician's two wait times
#   fig_balance_analyzed.png     covariate balance in the 312 analysed clinicians
# Private equity platforms are pooled throughout. The two paired figures were not in SAP.lock.
suppressMessages({library(readr); library(dplyr); library(ggplot2); library(tidyr)})
source("R/import_checks.R"); source("R/table1.R"); source("R/pe_helpers.R"); source("R/analysis_gates.R"); source("R/balance.R")
for (f in c("pe_obgyn_fielded_call_outcomes.csv", "primary_analysis_results.rds"))
  if (!file.exists(f)) stop(f, " does not exist; the accepted database and primary analysis are needed.", call. = FALSE)
r <- readRDS("primary_analysis_results.rds"); stopifnot(identical(r$analysis_mode, "production"))
d <- read_csv("pe_obgyn_fielded_call_outcomes.csv", show_col_types = FALSE, guess_max = 5000, col_types = cols(NPI = "c")) %>%
  group_by(`Matched Pair ID`) %>% mutate(analysed = all(Eligible %in% TRUE)) %>% ungroup() %>% filter(analysed)
OWN <- c(PE = "Private equity practice", `Non-PE` = "Non–private equity practice")
GREEN <- "#0C5A30"; GREY <- "#7F8C8D"; RED <- "#B03A2E"
base <- theme_minimal(base_size = 10) + theme(plot.title.position = "plot", panel.grid.minor = element_blank())

# ---- forest plot: the primary analysis and every sensitivity analysis, both outcomes
e <- readRDS("primary_analysis_effects.rds")
LAB <- c(sensitivity_1 = "Excluding pairs that share a telephone line", sensitivity_2 = "Clustering on telephone line",
         sensitivity_3 = "Address-level vulnerability index only", sensitivity_4 = "Without the vulnerability index",
         sensitivity_5 = "Complete case", sensitivity_6 = "All 200 called pairs", sensitivity_7 = "Eligibility by taxonomy alone",
         sensitivity_8 = "Excluding comparison physicians in\norganizations of more than 10", sensitivity_9 = "Adjusted for practice size and rurality")
s <- as.data.frame(r$sensitivities); stopifnot(setequal(unique(s$sensitivity_id), names(LAB)))
ci <- do.call(rbind, strsplit(s$CI, "-")); s$lo <- as.numeric(ci[, 1]); s$hi <- as.numeric(ci[, 2])
PAN <- c(ob = "Appointment offered to Medicaid callers:\nodds ratio, private equity vs. non–private equity",
         wt = "Wait time: ratio of the Medicaid-to-commercial\nwait ratio, private equity vs. non–private equity")
ps <- r$platform_sensitivity
fp <- rbind(
  data.frame(label = "Primary analysis (156 pairs)", panel = PAN[c("ob", "wt")], est = e$estimate[1:2], lo = e$ci_lower[1:2], hi = e$ci_upper[1:2], kind = "Primary"),
  data.frame(label = LAB[s$sensitivity_id], panel = ifelse(grepl("^obtainment", s$Outcome), PAN[["ob"]], PAN[["wt"]]), est = s$Estimate, lo = s$lo, hi = s$hi, kind = "Sensitivity"),
  data.frame(label = "Platform-level cluster bootstrap", panel = PAN[c("ob", "wt")], est = exp(c(ps$obtainment$estimate, ps$wait_time$estimate)),
             lo = exp(c(ps$obtainment$boot_ci[1], ps$wait_time$boot_ci[1])), hi = exp(c(ps$obtainment$boot_ci[2], ps$wait_time$boot_ci[2])), kind = "Sensitivity"))
ord <- c("Primary analysis (156 pairs)", unname(LAB), "Platform-level cluster bootstrap")
fp$label <- factor(fp$label, levels = rev(ord)); fp$panel <- factor(fp$panel, levels = PAN)
g <- ggplot(fp, aes(est, label, colour = kind)) + geom_vline(xintercept = 1, linetype = 2, colour = "grey50") +
  geom_errorbar(aes(xmin = lo, xmax = hi), width = 0.25, orientation = "y") + geom_point(aes(shape = kind), size = 2.6) +
  geom_text(aes(x = Inf, label = sprintf("%.2f (%.2f–%.2f)", est, lo, hi)), hjust = 1.05, size = 2.7, colour = "grey20") +
  facet_wrap(~panel, scales = "free_x") + scale_x_log10(expand = expansion(mult = c(0.05, 0.55))) +
  scale_colour_manual(values = c(Primary = GREEN, Sensitivity = "grey30"), guide = "none") + scale_shape_manual(values = c(Primary = 18, Sensitivity = 16), guide = "none") +
  labs(x = "Ratio and 95% confidence interval (log scale); 1 = no difference", y = NULL) + base + theme(panel.grid.major.y = element_blank(), strip.text = element_text(hjust = 0))
ggsave("figures/fig_forest_sensitivity.png", g, width = 9.5, height = 4.8, dpi = 300, bg = "white")

# ---- POST HOC, descriptive: clinicians reached by a live person on BOTH calls
w <- d %>% mutate(ins = ifelse(payer == "Medicaid", "medicaid", "commercial")) %>%
  select(NPI, PE_or_Not, ins, obtained, wait = business_days_until_appointment) %>%
  pivot_wider(names_from = ins, values_from = c(obtained, wait))
both <- w %>% filter(!is.na(obtained_medicaid), !is.na(obtained_commercial))
PAT <- c("Both callers offered an appointment", "Commercial caller only", "Medicaid caller only", "Neither caller")
both$pattern <- factor(with(both, ifelse(obtained_medicaid == 1 & obtained_commercial == 1, PAT[1], ifelse(obtained_commercial == 1, PAT[2],
                       ifelse(obtained_medicaid == 1, PAT[3], PAT[4])))), levels = rev(PAT))
pt <- both %>% count(PE_or_Not, pattern) %>% group_by(PE_or_Not) %>% mutate(N = sum(n), p = n / N) %>% ungroup() %>%
  mutate(group = factor(sprintf("%s\n(%d physicians reached on both calls)", OWN[PE_or_Not], N), levels = sprintf("%s\n(%d physicians reached on both calls)", OWN, tapply(N, PE_or_Not, max)[names(OWN)])))
g <- ggplot(pt, aes(p, group, fill = pattern)) + geom_col(width = 0.6, colour = "white") +
  geom_text(aes(label = ifelse(n >= 4, sprintf("%d (%.0f%%)", n, 100 * p), "")), position = position_stack(vjust = 0.5), size = 3, colour = "white") +
  scale_x_continuous(labels = function(x) paste0(round(100 * x), "%"), expand = c(0, 0.01)) +
  scale_fill_manual(values = setNames(c(GREEN, RED, "#D4A017", GREY), PAT), breaks = PAT, guide = guide_legend(nrow = 2)) +
  labs(title = "The same physician's office, called once with each insurance", x = "Share of physicians", y = NULL, fill = NULL) +
  base + theme(legend.position = "bottom", panel.grid.major.y = element_blank())
ggsave("figures/fig_paired_obtainment.png", g, width = 8, height = 3.8, dpi = 300, bg = "white")

pw <- both %>% filter(obtained_medicaid == 1, obtained_commercial == 1) %>% mutate(own = factor(OWN[PE_or_Not], levels = OWN), diff = wait_medicaid - wait_commercial)
lim <- c(0, quantile(c(pw$wait_medicaid, pw$wait_commercial), 0.98))
g <- ggplot(pw, aes(wait_commercial, wait_medicaid)) + geom_abline(linetype = 2, colour = "grey50") + geom_point(alpha = 0.55, colour = GREEN, size = 1.6) +
  facet_wrap(~own) + coord_equal(xlim = lim, ylim = lim) +
  labs(title = "Wait offered to the Medicaid caller and to the commercial caller by the same physician's office",
       subtitle = "Each point is one physician offered an appointment on both calls. Points above the dashed line: the Medicaid caller waited longer.",
       x = "Wait offered to the commercial caller (business days)", y = "Wait offered to the Medicaid caller\n(business days)") + base + theme(plot.subtitle = element_text(size = 8))
ggsave("figures/fig_paired_waits.png", g, width = 8.5, height = 4.6, dpi = 300, bg = "white")

# ---- covariate balance in the analysed clinicians (matching variables and model covariate)
chr <- function(path, ...) read_csv(path, show_col_types = FALSE, col_types = cols(...))
t1 <- suppressMessages(table1_frame(roster = chr("pe_obgyn_final_calling_sheet_200_dedup.csv", NPI = "c"), db = chr("pe_obgyn_study_database_with_churn.csv", .default = "c"),
                                    org = chr("data/comparator/comparator_adjudication.csv", .default = "c"), cov = chr("data/covariates/table1_covariates.csv", NPI = "c")))
a <- table1_analytic(t1); is_pe <- a$ownership == "Private equity"; stopifnot(sum(is_pe) == 156, sum(!is_pe) == 156)
V <- list("Female" = as.numeric(a$gender == "Female"), "Doctor of osteopathic medicine" = as.numeric(a$credential == "DO"), "Age, years" = a$age,
          "Years in practice" = a$years, "Years with Open Payments records" = a$open_payments, "Social Vulnerability Index of the practice census tract" = a$svi)
bal <- data.frame(covariate = names(V), smd = vapply(V, smd, 0, is_pe = is_pe), n = vapply(V, function(x) sum(!is.na(x)), 0L))
bal$covariate <- factor(bal$covariate, levels = bal$covariate[order(abs(bal$smd))]); bal$outside <- abs(bal$smd) > 0.1
g <- ggplot(bal, aes(smd, covariate)) + geom_vline(xintercept = 0, colour = "grey40") + geom_vline(xintercept = c(-0.1, 0.1), linetype = 2, colour = "grey70") +
  geom_segment(aes(x = 0, xend = smd, yend = covariate, colour = outside), linewidth = 0.9) + geom_point(aes(colour = outside), size = 3) +
  geom_text(aes(label = sprintf("%.2f", smd), hjust = ifelse(smd < 0, 1.4, -0.4)), size = 3) +
  scale_colour_manual(values = c(`FALSE` = GREEN, `TRUE` = "#B5651D"), guide = "none") + scale_x_continuous(limits = c(-0.45, 0.45)) +
  labs(title = "Balance of physician characteristics between the analyzed groups",
       subtitle = "156 private equity and 156 non–private equity physicians. Dashed lines mark a standardized difference of 0.10.",
       x = "Standardized mean difference (private equity minus non–private equity)", y = NULL) + base + theme(panel.grid.major.y = element_blank(), plot.subtitle = element_text(size = 8))
ggsave("figures/fig_balance_analyzed.png", g, width = 8.5, height = 3.8, dpi = 300, bg = "white")

cat("\nPOST HOC, descriptive. Clinicians reached on both calls, by pattern:\n"); print(as.data.frame(pt[, c("PE_or_Not", "pattern", "n", "N", "p")]), digits = 3)
cat("\nClinicians offered an appointment on both calls; Medicaid wait minus commercial wait, business days:\n")
print(as.data.frame(pw %>% group_by(PE_or_Not) %>% summarise(n = n(), median_diff = median(diff), q1 = quantile(diff, .25), q3 = quantile(diff, .75), medicaid_longer = sum(diff > 0), same = sum(diff == 0), commercial_longer = sum(diff < 0))))
cat("\nStandardized differences, analysed clinicians:\n"); print(bal[, c("covariate", "smd", "n")], digits = 2, row.names = FALSE)
