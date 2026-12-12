# Is a generated results file still the output of its inputs? Decided by content, never by date.
#
# The guard this replaces compared file modification dates with the roster's. A clone, a branch
# switch or a covariate correction changes dates without changing any input, so it failed on
# unchanged science and was being worked around by resetting dates. Here each results file
# records the sha256 of every input it was generated from, and of itself, in
# config/artifact_inputs.csv. Sourcing has no side effects.

ARTIFACT_LEDGER <- file.path("config", "artifact_inputs.csv")

.sha256 <- function(path) if (file.exists(path)) digest::digest(file = path, algo = "sha256") else NA_character_

read_artifact_ledger <- function(root = ".") {
  utils::read.csv(file.path(root, ARTIFACT_LEDGER), colClasses = "character")
}

#' Problems with the results files under `root` (empty = none).
#' @param ledger data frame: artifact, artifact_sha256, input, input_sha256 (one row per input)
#' @param artifacts results files that must be accounted for
#' @param known_stale files accepted as stale and exempt (named, so a new one still fails)
artifact_problems <- function(ledger, root = ".",
                              artifacts = list.files(root, pattern = "_results[.]csv$"),
                              known_stale = character(0)) {
  out <- character(0)
  for (a in setdiff(artifacts, known_stale)) {
    rows <- ledger[ledger$artifact == a, , drop = FALSE]
    if (!nrow(rows)) { out <- c(out, sprintf("%s has no recorded inputs", a)); next }
    if (!identical(.sha256(file.path(root, a)), rows$artifact_sha256[1]))
      out <- c(out, sprintf("%s differs from the output that was recorded", a))
    for (i in seq_len(nrow(rows)))
      if (!identical(.sha256(file.path(root, rows$input[i])), rows$input_sha256[i]))
        out <- c(out, sprintf("%s is stale: its input %s has changed since it was generated",
                              a, rows$input[i]))
  }
  out
}

#' Record what a results file was just generated from. Call it at the end of the generator.
record_artifact_inputs <- function(artifact, inputs, root = ".") {
  path <- file.path(root, ARTIFACT_LEDGER)
  led <- if (file.exists(path)) read_artifact_ledger(root) else NULL
  new <- data.frame(artifact = artifact, artifact_sha256 = .sha256(file.path(root, artifact)),
                    input = inputs, input_sha256 = vapply(file.path(root, inputs), .sha256, ""),
                    stringsAsFactors = FALSE, row.names = NULL)
  stopifnot("every input must exist" = !anyNA(new$input_sha256), !is.na(new$artifact_sha256[1]))
  led <- rbind(led[led$artifact != artifact, , drop = FALSE], new)
  utils::write.csv(led[order(led$artifact, led$input), ], path, row.names = FALSE)
  invisible(new)
}
