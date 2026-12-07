#!/usr/bin/env python3
"""Export REDCap project 40415 as a labelled, typed CSV for Exploratory.io.

Exploratory imports CSV directly, which is why this writes CSV rather than .rds: writing .rds
needs a working R, and on this machine ~/R/library is built for R 4.6 while the framework's
Current symlink points at 4.4, so every library() segfaults. export_redcap_rds.R turns this
file into an .rds in one line once that is fixed (or run it from Exploratory's own R).

Coded radios/dropdowns become their codebook LABELS, because "Yes they accept Medicaid" groups
and charts correctly in a GUI and "1" does not. The raw code is kept alongside for the three
fields the analysis keys on, so nothing is lost.

  REDCAP_PE_TOKEN=... python3 export_redcap_for_exploratory.py     # live
  python3 export_redcap_for_exploratory.py --export=F.csv --dict=D.csv
"""
import csv, datetime as dt, os, re, sys
from qc_redcap import load, as_date, MEDICAID_SLOTS

KEEP_CODE = ("exclusions", "medicaid_status", "contacted1")  # analysis keys on these


def labels(meta):
    out = {}
    for r in meta:
        name = r.get("Variable / Field Name") or r.get("field_name")
        ftype = r.get("Field Type") or r.get("field_type") or ""
        ch = (r.get("Choices, Calculations, OR Slider Labels")
              or r.get("select_choices_or_calculations") or "")
        if not name:
            continue
        if ftype in ("radio", "dropdown") and ch.strip():
            out[name] = {c.split(",", 1)[0].strip(): c.split(",", 1)[1].strip()
                         for c in ch.split("|") if "," in c}
        elif ftype == "yesno":
            out[name] = {"1": "Yes", "0": "No"}
    return out


def main(args):
    recs, meta, source = load(args)
    lab = labels(meta)
    # physician_name is the 800-slot dropdown; its label is a whole roster line, so it stays a
    # number and gets a readable arm column instead.
    lab.pop("physician_name", None)
    num = {"calltime", "holdtime"}
    datef = {"calldate1", "calldate2", "appdate"}

    rows = []
    for r in recs:
        o = {}
        slot = (r.get("physician_name") or "").strip()
        o["record_id"] = r.get("record_id", "")
        o["slot"] = slot
        o["insurance_arm"] = ("Medicaid" if slot.isdigit() and int(slot) in MEDICAID_SLOTS
                              else "Blue Cross/Blue Shield" if slot.isdigit() else "")
        for k, v in r.items():
            if k in ("record_id", "physician_name"):
                continue
            v = (v or "").strip()
            if k in lab:
                o[k] = lab[k].get(v, v)
                if k in KEEP_CODE:
                    o[k + "_code"] = v
            elif k in datef:
                d = as_date(v)
                o[k] = d.isoformat() if d else ""
                if k == "calldate1":
                    m = re.search(r"\d{4}-\d{2}-\d{2}[ T](\d{2}:\d{2})", v)
                    o["calldate1_time"] = m.group(1) if m else ""
            elif k in num:
                o[k] = v if v.lstrip("-").isdigit() else ""
            else:
                o[k] = v
        c1, ap = as_date(r.get("calldate1", "")), as_date(r.get("appdate", ""))
        # CALENDAR days, named so. The SAP's primary outcome is BUSINESS days and is computed by
        # the analysis pipeline, not here -- a column called "wait" that quietly means calendar
        # days is exactly how the outcome got mis-specified once already.
        o["calendar_days_to_appointment"] = (ap - c1).days if (c1 and ap) else ""
        rows.append(o)

    cols = list(dict.fromkeys(k for r in rows for k in r))
    os.makedirs("outputs", exist_ok=True)
    stamp = dt.datetime.now().strftime("%Y-%m-%d_%H%M%S")
    out = f"outputs/redcap_40415_{stamp}.csv"
    with open(out, "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=cols, extrasaction="ignore")
        w.writeheader()
        w.writerows(rows)
    print(f"  source:  {source}\n  records: {len(rows)}\n  columns: {len(cols)}\n  wrote:   {out}")
    return out


if __name__ == "__main__":
    main(sys.argv[1:])
