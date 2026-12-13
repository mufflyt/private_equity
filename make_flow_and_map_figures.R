#!/usr/bin/env Rscript
# Figure 1 (participant flow) and Figure 2 (what happened to every call, and cumulative access
# to an appointment) for the submission. Descriptive: counts and proportions from the accepted call-level
# database; nothing is fitted. Every number in the flow is computed here, and the flow is
# checked for arithmetic closure by mysterycall_flow_spec() before it is drawn.
#
#     Rscript make_flow_and_map_figures.R
suppressMessages({library(readr); library(dplyr); library(ggplot2); library(patchwork); library(mysterycall)})
DB <- "pe_obgyn_fielded_call_outcomes.csv"
if (!file.exists(DB)) stop(DB, " does not exist; build and accept the study database first.", call. = FALSE)
d <- read_csv(DB, show_col_types = FALSE, guess_max = 5000, col_types = cols(NPI = "c")) %>%
  group_by(`Matched Pair ID`) %>% mutate(analysed = all(Eligible %in% TRUE)) %>% ungroup()
stopifnot(nrow(d) == 800, n_distinct(d$NPI) == 400)
a <- d[d$analysed, ]; scored <- a[!is.na(a$obtained), ]; lost <- a[is.na(a$obtained), ]
REASON <- c(`1` = "Closed health system", `2` = "Hold longer than 5 minutes", `3` = "Not the expected office or specialty",
            `5` = "Not answered", `8` = "Voicemail", `99` = "Incomplete or contradictory record")
stopifnot(all(as.character(lost$exclusions) %in% names(REASON)))
why_lost <- table(factor(REASON[as.character(lost$exclusions)], levels = REASON)); why_lost <- why_lost[why_lost > 0]
not_offered <- scored[scored$obtained == 0, ]
refused <- not_offered$exclusions == 0                         # reached, scored, no appointment, no other reason coded
stopifnot(all(not_offered$payer[refused] == "Medicaid"), all(not_offered$exclusions[!refused] == 9))
cell <- function(p, o) sum(scored$payer == p & scored$PE_or_Not == o)
L <- c(placed = sprintf("Calls placed\n(%d clinicians in %d matched pairs,\none Medicaid and one commercial call each)", n_distinct(d$NPI), n_distinct(d$`Matched Pair ID`)),
       pairs  = sprintf("Calls in the %d analyzed pairs\n(%d clinicians)", n_distinct(a$`Matched Pair ID`), n_distinct(a$NPI)),
       scored = sprintf("Reached a live person at the intended office and scored (obtainment analysis)\nMedicaid: %d PE-backed, %d non-PE; commercial: %d PE-backed, %d non-PE",
                        cell("Medicaid", "PE"), cell("Medicaid", "Non-PE"), cell("BCBS", "PE"), cell("BCBS", "Non-PE")),
       offered = "Appointment offered\n(wait-time analysis)")
got <- function(p, o) sum(scored$obtained[scored$payer == p & scored$PE_or_Not == o])
spec <- mysterycall_flow_spec(
  spine = setNames(c(nrow(d), nrow(a), nrow(scored), sum(scored$obtained)), L),
  exclusions = setNames(list(
    setNames(nrow(d) - nrow(a), sprintf("Pair not eligible: %d pairs containing %d ineligible clinicians\n(%d PE-backed, %d non-PE)",
             n_distinct(d$`Matched Pair ID`[!d$analysed]), n_distinct(d$NPI[!(d$Eligible %in% TRUE)]),
             n_distinct(d$NPI[!(d$Eligible %in% TRUE) & d$PE_or_Not == "PE"]), n_distinct(d$NPI[!(d$Eligible %in% TRUE) & d$PE_or_Not != "PE"]))),
    setNames(as.numeric(why_lost), names(why_lost)),
    c("Practice did not accept Medicaid" = sum(refused), "Not accepting new patients" = sum(!refused))), L[1:3]),
  splits = setNames(list(c("Medicaid\nPE-backed" = got("Medicaid", "PE"), "Medicaid\nnon-PE" = got("Medicaid", "Non-PE"),
                           "Commercial\nPE-backed" = got("BCBS", "PE"), "Commercial\nnon-PE" = got("BCBS", "Non-PE"))), L[["offered"]]))
print(spec)
mysterycall_strobe_diagram(spec, output_path = "figures/fig_flow.png", width = 11, height = 8.5, dpi = 300)

# ---- Figure 2: what happened to every call (A) and cumulative access to an appointment (B).
# PE platforms are pooled: several contribute only a handful of clinicians, so nothing is shown
# or estimated by platform.
grp <- function(x) factor(paste0(ifelse(x$payer == "Medicaid", "Medicaid", "Commercial"), ", ", ifelse(x$PE_or_Not == "PE", "PE-backed", "non-PE")),
                          levels = c("Commercial, non-PE", "Commercial, PE-backed", "Medicaid, non-PE", "Medicaid, PE-backed"))
FATE <- c("Appointment offered", "Medicaid not accepted", "Not accepting new patients", "No live person reached at the intended office")
a$fate <- factor(ifelse(is.na(a$obtained), FATE[4], ifelse(a$obtained == 1, FATE[1], ifelse(a$exclusions == 9, FATE[3], FATE[2]))), levels = rev(FATE))
a$group <- grp(a)
fa <- a %>% count(group, fate) %>% group_by(group) %>% mutate(p = n / sum(n), N = sum(n)) %>% ungroup()
stopifnot(all(fa$N == 156))
pa <- ggplot(fa, aes(p, group, fill = fate)) + geom_col(width = 0.7, colour = "white") +
  geom_text(aes(label = ifelse(n >= 8, n, "")), position = position_stack(vjust = 0.5), size = 3, colour = "white") +
  scale_x_continuous(labels = function(x) paste0(round(100 * x), "%"), expand = c(0, 0.01)) +
  scale_fill_manual(values = c("Appointment offered" = "#0C5A30", "Medicaid not accepted" = "#B03A2E",
                               "Not accepting new patients" = "#D4A017", "No live person reached at the intended office" = "#9AA5A8"),
                    breaks = FATE, guide = guide_legend(nrow = 2)) +
  labs(x = "Calls placed in the 156 analyzed pairs (156 per group)", y = NULL, fill = NULL, tag = "A") +
  theme_minimal(base_size = 10) + theme(legend.position = "bottom", panel.grid.major.y = element_blank())

HORIZON <- 90L                                                  # business days, as in the prespecified access analysis
scored$group <- grp(scored)
curve <- do.call(rbind, lapply(levels(scored$group), function(g) {
  x <- scored[scored$group == g, ]; w <- x$business_days_until_appointment[x$obtained == 1]
  data.frame(group = g, day = 0:HORIZON, p = vapply(0:HORIZON, function(t) sum(w <= t), 0) / nrow(x)) }))
curve$group <- factor(curve$group, levels = levels(scored$group))
pb <- ggplot(curve, aes(day, p, colour = group, linetype = group)) + geom_step(linewidth = 0.8) +
  scale_y_continuous(labels = function(x) paste0(round(100 * x), "%"), limits = c(0, 1)) +
  scale_x_continuous(breaks = seq(0, HORIZON, 10)) +
  scale_colour_manual(values = c("Commercial, non-PE" = "#7F8C8D", "Commercial, PE-backed" = "#7F8C8D", "Medicaid, non-PE" = "#0C5A30", "Medicaid, PE-backed" = "#0C5A30")) +
  scale_linetype_manual(values = c("Commercial, non-PE" = "dashed", "Commercial, PE-backed" = "solid", "Medicaid, non-PE" = "dashed", "Medicaid, PE-backed" = "solid")) +
  labs(x = "Business days after the call", y = "Calls reaching a live person with an\nappointment on or before that day", colour = NULL, linetype = NULL, tag = "B") +
  theme_minimal(base_size = 10) + theme(legend.position = "bottom") + guides(colour = guide_legend(nrow = 2))
ggsave("figures/fig_call_outcomes_and_access.png", pa / pb + plot_layout(heights = c(0.8, 1)), width = 7, height = 8, dpi = 300, bg = "white")
print(as.data.frame(fa)); print(curve[curve$day %in% c(10, 30, 60, 90), ], digits = 3, row.names = FALSE)
