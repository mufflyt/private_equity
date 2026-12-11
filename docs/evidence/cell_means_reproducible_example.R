# SYNTHETIC - NOT RESEARCH FINDINGS. pe/medicaid coded as integer 0/1 exactly as primary_analysis.Rmd:121,123.
suppressPackageStartupMessages({library(glmmTMB); library(emmeans)})
set.seed(20261211)
n_pair <- 100
d <- expand.grid(pair = factor(1:n_pair), pe = 0:1, medicaid = 0:1)
d$npi <- factor(paste(d$pair, d$pe)); d$svi_z <- rnorm(n_pair)[d$pair]
u <- rnorm(n_pair, 0, 0.5)[d$pair] + rnorm(nlevels(d$npi), 0, 0.5)[d$npi]
d$obtained <- rbinom(nrow(d), 1, plogis(2.5 - 0.3*d$pe - 0.7*d$medicaid - 1.5*d$pe*d$medicaid + 0.2*d$svi_z + u))
ds <- subset(d, obtained == 1)
ds$business_days <- rnbinom(nrow(ds), size = 2, mu = exp(2.4 + 0.1*ds$pe + 0.2*ds$medicaid + 0.5*ds$pe*ds$medicaid + 0.1*ds$svi_z))
dm <- subset(d, medicaid == 1)
fit_wt <- glmmTMB(business_days ~ pe * medicaid + svi_z + (1 | pair) + (1 | npi), family = nbinom2, data = ds)
fit_ob1 <- glmmTMB(obtained ~ pe + svi_z + (1 | pair), family = binomial, data = dm)
cat("== A. emmeans WITHOUT at= (integer coding). With this emmeans version it returns four rows here; the analysis passes at = 0:1 so the four cells never depend on that default\n")
print(as.data.frame(emmeans(fit_wt, ~ pe * medicaid, type = "response")))
cat("\n== B. emmeans WITH at = list(pe = 0:1, medicaid = 0:1): four cells\n")
em <- emmeans(fit_wt, ~ pe * medicaid, at = list(pe = 0:1, medicaid = 0:1), type = "response"); print(as.data.frame(em))
b <- fixef(fit_wt)$cond; g <- expand.grid(pe = 0:1, medicaid = 0:1)
cat("hand check max abs diff:", max(abs(as.data.frame(em)$response - with(g, exp(b[1] + b["pe"]*pe + b["medicaid"]*medicaid + b["pe:medicaid"]*pe*medicaid + b["svi_z"]*mean(ds$svi_z))))), "\n")
cat("\n== C. Absolute Medicaid obtainment difference, PE minus independent, percentage points (delta method)\n")
ad <- contrast(regrid(emmeans(fit_ob1, ~ pe, at = list(pe = 0:1))), "revpairwise"); print(confint(ad))
b1 <- fixef(fit_ob1)$cond; cat("hand check:", plogis(b1[1]+b1["pe"]+b1["svi_z"]*mean(dm$svi_z)) - plogis(b1[1]+b1["svi_z"]*mean(dm$svi_z)), "\n")
cat("\n== D. What the existing function returns on a supported class with this coding (glm): a derivative w.r.t. a 0/1 integer, no interaction cells, no SE\n")
print(mysterycall::mysterycall_marginal_effects(glm(business_days ~ pe * medicaid + svi_z, family = poisson, data = ds), term = c("pe","medicaid"), type = "response"))
