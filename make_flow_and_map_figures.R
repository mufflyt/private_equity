#!/usr/bin/env Rscript
# Figure 1 (participant flow) and Figure 2 (Medicaid appointment obtainment by state and by PE
# platform) for the submission. Descriptive: counts and proportions from the accepted call-level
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
       scored = sprintf("Reached the intended office and scored (obtainment analysis)\nMedicaid: %d PE-backed, %d non-PE; commercial: %d PE-backed, %d non-PE",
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

# ---- Figure 2: Medicaid obtainment by state (A) and by PE platform (B), analysed scored Medicaid calls
m <- scored[scored$payer == "Medicaid", ]
MIN_CALLS <- 5L                                                 # states with fewer calls are shown without a rate
st <- m %>% group_by(state = State) %>% summarise(calls = n(), rate = mean(obtained), .groups = "drop") %>%
  mutate(rate = ifelse(calls >= MIN_CALLS, rate, NA_real_))
pa <- mysterymaps::mysterymaps_geographic_map(st, outcome_col = "rate", fill_label = "Medicaid calls\noffered an\nappointment",
                                               palette = "cividis", low_states_warn = 0L) + labs(tag = "A")
wil <- function(x, n) { ci <- prop.test(x, n, correct = FALSE)$conf.int; data.frame(p = x / n, lo = ci[1], hi = ci[2]) }
pl <- m %>% filter(PE_or_Not == "PE") %>% group_by(Platform) %>% summarise(x = sum(obtained), n = n(), .groups = "drop") %>%
  arrange(desc(n)) %>% mutate(label = sprintf("Platform %s (%d/%d)", LETTERS[seq_len(n())], x, n))
ref <- m %>% group_by(PE_or_Not) %>% summarise(x = sum(obtained), n = n()) %>%
  mutate(label = sprintf("%s (%d/%d)", ifelse(PE_or_Not == "PE", "All PE-backed", "All non-PE"), x, n))
pb_d <- bind_rows(cbind(group = "By PE platform", pl[, c("label", "x", "n")]), cbind(group = "Overall", ref[, c("label", "x", "n")]))
pb_d <- cbind(pb_d, do.call(rbind, Map(wil, pb_d$x, pb_d$n))); pb_d$label <- factor(pb_d$label, levels = rev(pb_d$label))
pb <- ggplot(pb_d, aes(p, label)) + geom_vline(xintercept = ref$x[ref$PE_or_Not != "PE"] / ref$n[ref$PE_or_Not != "PE"], linetype = 2, colour = "grey50") +
  geom_errorbar(aes(xmin = lo, xmax = hi), width = 0.2, orientation = "y") + geom_point(aes(size = n), colour = "#0C5A30") +
  facet_grid(group ~ ., scales = "free_y", space = "free_y") + scale_size_area(max_size = 5, guide = "none") +
  scale_x_continuous(labels = function(x) paste0(round(100 * x), "%"), limits = c(0, 1)) +
  labs(x = "Medicaid calls offered an appointment (95% CI)", y = NULL, tag = "B") + theme_minimal(base_size = 10) +
  theme(panel.grid.major.y = element_blank(), strip.text.y = element_text(angle = 0))
ggsave("figures/fig_medicaid_by_state_and_platform.png", pa / pb + plot_layout(heights = c(0.75, 1)), width = 7, height = 8, dpi = 300, bg = "white")
cat("States shaded:", sum(!is.na(st$rate)), "of", nrow(st), "\n"); print(as.data.frame(st[order(-st$calls), ]), digits = 3); print(pb_d[, c("label", "p", "lo", "hi")], digits = 3)
