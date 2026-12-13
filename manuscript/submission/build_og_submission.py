#!/usr/bin/env python3
"""Build the Obstetrics & Gynecology submission files and refuse to if a journal limit is exceeded.

    python3 manuscript/submission/build_og_submission.py OUTPUT_DIR

og_manuscript.md is the condensed text. og_appendix.md is GENERATED here from the full-length
manuscript (manuscript_cite.md), so the online appendixes cannot drift from it. Fits nothing.
Limits (journal's Information for Authors, checked 2026-12-13): text 3,000 words, abstract 300,
precis 25, title 100 characters, 30 references, 5 tables and figures combined.
"""
import re, subprocess, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
MS = HERE.parent
out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
s = (HERE / "og_manuscript.md").read_text()
full = (MS / "manuscript_cite.md").read_text()

words = lambda t: len(re.sub(r"\[@[^\]]*\]|[*#|]|http\S+", " ", t).split())
between = lambda t, a, b: t[t.index(a) + len(a):t.index(b)]
counts = {
    "title characters": (len(s.split("\n")[0][2:]), 100),
    "precis words": (words(between(s, "## Précis", "## Abstract")), 25),
    "abstract words": (words(between(s, "## Abstract", "## Introduction")), 300),
    "text words": (sum(words(between(s, a, b)) for a, b in [("## Introduction", "## Methods"), ("## Methods", "## Results"),
                                                               ("## Results", "## Discussion"), ("## Discussion", "## References")]), 3000),
    "references": (len({k for m in re.findall(r"\[@([^\]]+)\]", s) for k in re.split(r";\s*@?", m)}), 30),
    "tables and figures": (len(re.findall(r"(?m)^\*\*(Table|Figure) \d", s)), 5),
}
for k, (n, lim) in counts.items():
    print(f"{k:22s} {n:5d} of {lim}")
over = [k for k, (n, lim) in counts.items() if n > lim]
if over:
    sys.exit("Over the journal limit: " + ", ".join(over))
for a, b, x in re.findall(r"(\d+) of (\d+) (?:[A-Za-z ]+)?\((\d+\.\d)%\)", s) + re.findall(r"(\d+)/(\d+) \((\d+\.\d)\)", s):
    assert abs(100 * int(a) / int(b) - float(x)) <= 0.051, f"{a}/{b} is not {x}%"

def section(title):                       # a ### section of the full manuscript, without its heading
    body = full[full.index("### " + title):]
    body = body[body.index("\n") + 1:]
    return body[:re.search(r"(?m)^##+ ", body).start()].strip()
def block(start, end):                    # a table with its note
    return full[full.index(start):full.index(end)].strip()
def para(start):
    i = full.index(start); return full[i:full.index("\n", i)]

appendix = "\n\n".join([
    "# Appendixes\n\nSupplemental digital content for: Private Equity Ownership and Medicaid Appointment Access in Obstetrics and Gynecology",
    "## Appendix 1. Supplemental Methods",
    "### Cohort Identification and Matching", section("Cohort Identification and Matching"),
    "### Contextual Covariates and Geographic Linkage", section("Contextual Covariates and Geographic Linkage"),
    "### Statistical Analysis", section("Statistical Analysis"),
    "### Sample Size and Power", section("Sample Size and Power"),
    "## Appendix 2. Call Disposition, Adjudication, and Protocol Deviations", section("Protocol Adherence"),
    "## Appendix 3. Leave-One-Platform-Out Sensitivity Analysis",
    block("| Platform omitted |", "**Supplemental Table 3."),
    "## Appendix 4. Supplementary and Post Hoc Analyses",
    para("End-to-end access, which counts"), para("In supplementary analyses that were not prespecified"),
    "## Appendix 5. Baseline Characteristics of All 400 Called Clinicians",
    block("**Supplemental Table 3.", "### Figure Legends").split("\n", 1)[1].strip(),
    (HERE / "og_appendix_posthoc.md").read_text().strip(),      # written by hand from posthoc_counterfactual.R
    (HERE / "og_appendix_figures.md").read_text().strip(),
    "## References\n\n::: {#refs}\n:::",
])
for a, b in [("Supplemental Table 2", "Appendix 3"), ("Supplemental Table 3", "Appendix 5"),
             ("Supplementary Appendix S1", "the public study repository"), ("Supplementary Appendix S2", "the public study repository"),
             ("analysed", "analyzed"), ("organisation", "organization"), ("practising", "practicing"), ("p-value", "*P*")]:
    appendix = appendix.replace(a, b)
(HERE / "og_appendix.md").write_text(appendix + "\n")

pandoc = ["quarto", "pandoc", "--citeproc", "--bibliography", str(MS / "references.bib"), "--csl", str(MS / "ama.csl"),
          "--reference-doc", str(MS / "pandoc-reference.docx")]
subprocess.run(pandoc + ["--resource-path", str(HERE)] + [str(HERE / "og_manuscript.md"), "-o", str(out / "Manuscript.docx")], check=True)
subprocess.run(pandoc + ["--resource-path", str(HERE)] + [str(HERE / "og_appendix.md"), "-o", str(out / "Appendixes_supplemental_digital_content.docx")], check=True)
print("Wrote", out / "Manuscript.docx", "and", out / "Appendixes_supplemental_digital_content.docx")
