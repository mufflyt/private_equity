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
REASON <- c(`3` = "Reached a different office or specialty", `1` = "Closed health system (outside patients not booked)",
            `2` = "On hold longer than 5 minutes", `5` = "Telephone not answered", `8` = "Voicemail only",
            `99` = "Call record incomplete or contradictory")
stopifnot(all(as.character(lost$exclusions) %in% names(REASON)))
why_lost <- table(factor(REASON[as.character(lost$exclusions)], levels = REASON)); why_lost <- why_lost[why_lost > 0]
not_offered <- scored[scored$obtained == 0, ]
refused <- not_offered$exclusions == 0                         # reached, scored, no appointment, no other reason coded
stopifnot(all(not_offered$payer[refused] == "Medicaid"), all(not_offered$exclusions[!refused] == 9))
cell <- function(p, o) sum(scored$payer == p & scored$PE_or_Not == o)
L <- c(placed = sprintf("Telephone calls placed\n(%d physicians in %d matched pairs; each physician received\none call with Medicaid and one with commercial insurance)", n_distinct(d$NPI), n_distinct(d$`Matched Pair ID`)),
       pairs  = sprintf("Calls to the %d analyzed pairs\n(%d physicians)", n_distinct(a$`Matched Pair ID`), n_distinct(a$NPI)),
       scored = sprintf("Caller reached a live person at the intended office\n(analysis of whether an appointment was offered)\nMedicaid calls: %d private equity, %d non\u2013private equity\nCommercial insurance calls: %d private equity, %d non\u2013private equity",
                        cell("Medicaid", "PE"), cell("Medicaid", "Non-PE"), cell("BCBS", "PE"), cell("BCBS", "Non-PE")),
       offered = "Caller was offered an appointment\n(analysis of wait time)")
got <- function(p, o) sum(scored$obtained[scored$payer == p & scored$PE_or_Not == o])
spec <- mysterycall_flow_spec(
  spine = setNames(c(nrow(d), nrow(a), nrow(scored), sum(scored$obtained)), L),
  exclusions = setNames(list(
    setNames(nrow(d) - nrow(a), sprintf("Calls to %d pairs left out because the pair contained an ineligible member\n(%d did not meet the eligibility rules: %d private equity, %d non\u2013private equity)",
             n_distinct(d$`Matched Pair ID`[!d$analysed]), n_distinct(d$NPI[!(d$Eligible %in% TRUE)]),
             n_distinct(d$NPI[!(d$Eligible %in% TRUE) & d$PE_or_Not == "PE"]), n_distinct(d$NPI[!(d$Eligible %in% TRUE) & d$PE_or_Not != "PE"]))),
    setNames(as.numeric(why_lost), names(why_lost)),
    c("No appointment: practice did not accept Medicaid" = sum(refused), "No appointment: practice not accepting new patients" = sum(!refused))), L[1:3]),
  splits = setNames(list(c("Medicaid call,\nprivate equity\npractice" = got("Medicaid", "PE"), "Medicaid call,\nnon\u2013private equity\npractice" = got("Medicaid", "Non-PE"),
                           "Commercial call,\nprivate equity\npractice" = got("BCBS", "PE"), "Commercial call,\nnon\u2013private equity\npractice" = got("BCBS", "Non-PE"))), L[["offered"]]))
print(spec)
mysterycall_strobe_diagram(spec, output_path = "figures/fig_flow.png", width = 12, height = 9.5, dpi = 300)

# ---- Figure 2: what happened to every call (A) and cumulative access to an appointment (B).
# PE platforms are pooled: several contribute only a handful of clinicians, so nothing is shown
# or estimated by platform.
G <- c("Commercial insurance, non\u2013private equity practice", "Commercial insurance, private equity practice",
       "Medicaid, non\u2013private equity practice", "Medicaid, private equity practice")
grp <- function(x) factor(G[1 + (x$PE_or_Not == "PE") + 2 * (x$payer == "Medicaid")], levels = G)
FATE <- c("Appointment offered", "Refused: practice does not accept Medicaid", "Refused: practice not accepting new patients", "No live person reached at the intended office")
a$fate <- factor(ifelse(is.na(a$obtained), FATE[4], ifelse(a$obtained == 1, FATE[1], ifelse(a$exclusions == 9, FATE[3], FATE[2]))), levels = rev(FATE))
a$group <- grp(a)
fa <- a %>% count(group, fate) %>% group_by(group) %>% mutate(p = n / sum(n), N = sum(n)) %>% ungroup()
stopifnot(all(fa$N == 156))
pa <- ggplot(fa, aes(p, group, fill = fate)) + geom_col(width = 0.7, colour = "white") +
  geom_text(aes(label = ifelse(n >= 8, n, "")), position = position_stack(vjust = 0.5), size = 3, colour = "white") +
  scale_x_continuous(labels = function(x) paste0(round(100 * x), "%"), expand = c(0, 0.01)) +
  scale_fill_manual(values = setNames(c("#0C5A30", "#B03A2E", "#D4A017", "#9AA5A8"), FATE),
                    breaks = FATE, guide = guide_legend(nrow = 2)) +
  scale_y_discrete(labels = function(x) sub(", ", ",\n", x)) +
  labs(title = "What happened on each telephone call", x = "Share of the 156 calls placed in each group (numbers in bars are calls)", y = NULL, fill = NULL, tag = "A") +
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
  scale_colour_manual(values = setNames(c("#7F8C8D", "#7F8C8D", "#0C5A30", "#0C5A30"), G)) +
  scale_linetype_manual(values = setNames(c("dashed", "solid", "dashed", "solid"), G)) +
  labs(title = "How soon callers who reached a live person had an appointment",
       x = "Business days after the call", y = "Share of callers with an appointment\non or before that day", colour = NULL, linetype = NULL, tag = "B") +
  theme_minimal(base_size = 10) + theme(legend.position = "bottom", legend.key.width = grid::unit(1.2, "cm")) + guides(colour = guide_legend(nrow = 2))
ggsave("figures/fig_call_outcomes_and_access.png", pa / pb + plot_layout(heights = c(0.8, 1)), width = 8, height = 9.5, dpi = 300, bg = "white")
print(as.data.frame(fa)); print(curve[curve$day %in% c(10, 30, 60, 90), ], digits = 3, row.names = FALSE)
