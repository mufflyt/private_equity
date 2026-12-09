# Row-level data contract.
#
# Sourcing this file has no side effects.
#
# WHY THIS EXISTS ALONGSIDE analysis_manifest.csv. That manifest is a COLUMN contract: what each
# column means, where it came from, what distribution it should have. It cannot express anything
# about ROWS -- how many there should be, which of them must be unique, that every matched pair
# holds exactly one PE and one non-PE clinician, that the 800 call slots cover 1..800 once each,
# or that two artifacts describe the same 400 people.
#
# Those are the invariants that carry the design. A calling sheet that silently gained a row, a
# pair that lost its control, a record id issued twice: none of them is a column-level defect,
# none would fail gate_provenance(), and each one quietly changes what the study is.
#
# The tracked calling artifacts are committed, so unlike most of this repository's data checks
# these run in CI against the real files rather than being confined to a machine that happens to
# have the cohort.

ROW_CONTRACT <- "config/row_contract.yml"

read_row_contract <- function(path = ROW_CONTRACT) {
  if (!file.exists(path)) stop("No row contract at ", path, call. = FALSE)
  yaml::read_yaml(path)
}

# Read as character throughout, and do not let read.csv invent missingness.
read_dataset <- function(path) {
  utils::read.csv(path, colClasses = "character", check.names = FALSE,
                  na.strings = character(0))
}

# The rule engine (rows, unique, non_empty, domains, group_size, balanced_groups,
# id_coverage, columns_differ, complete_form, cross-dataset key agreement) was promoted to
# mysterycall::mysterycall_validate_row_contract(); the local copy was removed. Same YAML
# contract, same one-row-per-violation result (columns dataset, violation), same messages.
#' Validate every dataset in the contract. Returns one row per violation.
validate_row_contract <- function(contract = read_row_contract(), root = ".") {
  mysterycall::mysterycall_validate_row_contract(contract, root = root)
}

if (sys.nframe() == 0L) {
  v <- validate_row_contract()
  if (!nrow(v)) cat("Row contract satisfied: no violations.\n")
  else { cat(sprintf("%d violation(s):\n", nrow(v))); print(v, row.names = FALSE) }
  quit(status = if (nrow(v)) 1L else 0L)
}
