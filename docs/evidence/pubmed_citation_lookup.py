#!/usr/bin/env python3
"""Look up reference citations in PubMed by exact title (NCBI E-utilities, public, no key).

Used on 2026-12-13 to check the six references added to the submission manuscript against
PubMed before they were written into manuscript/references.bib. Prints authors, title,
journal, year, volume, issue, pages and DOI for each title.

    python3 docs/evidence/pubmed_citation_lookup.py
"""
import json, subprocess, time, urllib.parse


def get(url):
    return json.loads(subprocess.run(["curl", "-s", "-A", "citation-check", url], capture_output=True, text=True).stdout)
E = "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/"
titles = ["Insurance Acceptance, Appointment Wait Time, and Dermatologist Access Across Practice Types in the US",
          "Access to general obstetrics and gynecology care among Medicaid beneficiaries and the privately insured: a nationwide mystery caller study",
          "Medicaid coverage and access to obstetrics and gynecology subspecialists: findings from a national mystery caller study in the United States",
          "Geographic Variation in Private Equity Penetration Across Select Office-Based Physician Specialties in the US",
          "Association of Private Equity Acquisition of Physician Practices With Changes in Health Care Spending and Utilization",
          "The Impact of Private Equity Hospital Acquisitions on Maternal Health for Medicaid Patients"]
for t in titles:
    r = get(E + "esearch.fcgi?db=pubmed&retmode=json&term=" + urllib.parse.quote(t + "[Title]"))
    ids = r["esearchresult"]["idlist"]; time.sleep(0.4)
    print("\n##", t[:70], "->", ids)
    for i in ids[:2]:
        s = get(E + "esummary.fcgi?db=pubmed&retmode=json&id=" + i)["result"][i]; time.sleep(0.4)
        print(i, "|", "; ".join(a["name"] for a in s["authors"]))
        print("  ", s["title"]); print("  ", s["source"], "|", s["pubdate"], "|", s["volume"], "|", s["issue"], "|", s["pages"], "|", [x["value"] for x in s["articleids"] if x["idtype"] == "doi"])
