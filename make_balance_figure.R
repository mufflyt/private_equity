#!/usr/bin/env Rscript
# README Figure 3: covariate balance between the arms of the fielded roster.
#
#     Rscript make_balance_figure.R
#
# Reads pe_obgyn_final_calling_sheet_200_dedup.csv and analysis_manifest.csv. A covariate the
# manifest marks unreliable is not plotted. The figure is drawn from the same table that is
# printed and written to figures/fig_readme_covariate_balance.md, so every plotted value can be
# read off as a number. Replaces the matplotlib version in make_readme_figures.py.

suppressMessages(library(ggplot2))
source("R/balance.R")
roster <- read.csv("pe_obgyn_final_calling_sheet_200_dedup.csv", check.names = FALSE)
man <- read.csv("analysis_manifest.csv", colClasses = "character")
unreliable <- man$column[grepl("^Unreliable", man$notes)]
b <- balance_table(roster, unreliable)
stopifnot("an unreliable covariate must not be plotted" = !any(b$column %in% unreliable),
          "two arms of 200" = all(table(roster$PE_or_Not) == 200))
# The plotted values must reconcile with a second computation from the raw columns.
for (i in seq_len(nrow(b))) {
  x <- roster[[b$column[i]]]; g <- roster$PE_or_Not
  again <- (mean(x[g == "PE"], na.rm = TRUE) - mean(x[g == "Non-PE"], na.rm = TRUE)) /
    sqrt((sd(x[g == "PE"], na.rm = TRUE)^2 + sd(x[g == "Non-PE"], na.rm = TRUE)^2) / 2)
  stopifnot(isTRUE(all.equal(again, b$smd[i])))
}

b$covariate <- factor(b$covariate, levels = b$covariate)
b$outside <- abs(b$smd) > 0.1
p <- ggplot(b, aes(smd, covariate)) +
  geom_vline(xintercept = 0, colour = "grey40") +
  geom_vline(xintercept = c(-0.1, 0.1), colour = "grey70", linetype = "dashed") +
  geom_segment(aes(x = 0, xend = smd, yend = covariate, colour = outside), linewidth = 0.9) +
  geom_point(aes(colour = outside), size = 3.2) +
  scale_colour_manual(values = c(`FALSE` = "#2a6f97", `TRUE` = "#b5651d"), guide = "none") +
  scale_x_continuous(limits = c(-0.3, 0.3), breaks = (-3:3) / 10, labels = sprintf("%.1f", (-3:3) / 10)) +
  labs(title = "Covariate balance between the fielded arms",
       subtitle = sprintf("200 private equity and 200 private practice clinicians. Dashed lines mark ±0.10.%s",
                          if (length(unreliable)) sprintf("\nNot shown, marked unreliable: %s.", paste(unreliable, collapse = ", ")) else ""),
       x = "Standardized mean difference (private equity − private practice)", y = NULL) +
  theme_minimal(base_size = 11) +
  theme(panel.grid.minor = element_blank(), panel.grid.major.y = element_blank(),
        plot.title = element_text(face = "bold"), plot.title.position = "plot")
ggsave("figures/fig_readme_covariate_balance.png", p, width = 9.2, height = 5, dpi = 200, bg = "white")

tab <- b[rev(seq_len(nrow(b))), ]
md <- c("| Covariate | n, PE | n, control | Mean, PE | Mean, control | SMD |", "|---|---:|---:|---:|---:|---:|",
        sprintf("| %s | %d | %d | %s | %s | %.2f |", tab$covariate, tab$n_pe, tab$n_control,
                formatC(tab$mean_pe, format = "fg", digits = 4, big.mark = ","),
                formatC(tab$mean_control, format = "fg", digits = 4, big.mark = ","), tab$smd))
writeLines(md, "figures/fig_readme_covariate_balance.md")
cat(md, sep = "\n")
