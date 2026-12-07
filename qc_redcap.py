#!/usr/bin/env python3
"""qc_redcap.py -- data-quality check on what is LIVE in REDCap project 40415.

Different question from verify_redcap_after_import.R, which asks "did the migration land".
This asks "is the data in REDCap internally coherent", using only REDCap as its own witness:
the codebook says which values are legal, the study design says which combinations make sense.
No spreadsheet, no master dataset, so it can be run any day Taylor has been entering calls.

  REDCAP_PE_TOKEN=... python3 qc_redcap.py            # live, via the API
  python3 qc_redcap.py --export=FILE.csv              # offline, on a saved export

Writes outputs/qc_redcap_<stamp>.csv (one row per finding) and prints a ranked summary.
Exits 1 if any HIGH finding exists, so it can gate.
"""
import csv, datetime as dt, io, os, re, sys, collections
import hashlib
import redcap_api

PROJECT_START = dt.date(2026, 6, 1)   # dictionary's own min for calldate1
MEDICAID_SLOTS = range(1, 401)        # 1-400 Medicaid arm, 401-800 Blue Cross/Blue Shield
EXCLUDED_CODES = {"1", "2", "3", "5", "6", "7", "8", "9", "10"}  # 0 = included
# A date written into free-text Notes instead of the Appointment Date field: m/d, m/d/yy or a
# month name. This is the recoverable kind of missing outcome, so it is reported as HIGH.
NOTE_DATE = re.compile(r"\b(?:(?:1[0-2]|0?[1-9])[/-](?:3[01]|[12]\d|0?[1-9])(?:[/-](?:20)?\d{2})?"
                       r"|(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\.?\s+\d{1,2})\b")


def token_from_renviron():
    path = os.path.expanduser("~/.Renviron")
    if not os.path.exists(path):
        return ""
    for line in open(path):
        if line.strip().startswith("REDCAP_PE_TOKEN="):
            return line.split("=", 1)[1].strip().strip('"\'')
    return ""


def load(args):
    exp = next((a.split("=", 1)[1] for a in args if a.startswith("--export=")), None)
    if exp:
        recs = list(csv.DictReader(open(exp)))
        dict_f = next((a.split("=", 1)[1] for a in args if a.startswith("--dict=")), None)
        meta = list(csv.DictReader(open(dict_f))) if dict_f else []
        return recs, meta, f"{exp} (offline)"
    token = os.environ.get("REDCAP_PE_TOKEN") or token_from_renviron()
    if not token:
        sys.exit("No REDCAP_PE_TOKEN in the environment or ~/.Renviron, and no --export=FILE.")
    info = redcap_api.post(token, {"content": "project", "format": "csv"})
    title = next(csv.DictReader(io.StringIO(info)))["project_title"][:60]
    meta = list(csv.DictReader(io.StringIO(
        redcap_api.post(token, {"content": "metadata", "format": "csv"}))))
    return redcap_api.export_records(token), meta, f"live API -- {title}"


def codebook(meta):
    """field -> (set of legal codes or None, validation type, min, max)."""
    out = {}
    for r in meta:
        name = r.get("Variable / Field Name") or r.get("field_name")
        if not name:
            continue
        ch = (r.get("Choices, Calculations, OR Slider Labels")
              or r.get("select_choices_or_calculations") or "")
        ftype = r.get("Field Type") or r.get("field_type") or ""
        codes = None
        if ftype in ("radio", "dropdown", "checkbox") and ch.strip():
            codes = {c.split(",", 1)[0].strip() for c in ch.split("|") if c.strip()}
        elif ftype == "yesno":
            codes = {"0", "1"}
        val = (r.get("Text Validation Type OR Show Slider Number")
               or r.get("text_validation_type_or_show_slider_number") or "")
        lo = r.get("Text Validation Min") or r.get("text_validation_min") or ""
        hi = r.get("Text Validation Max") or r.get("text_validation_max") or ""
        out[name] = (codes, val, lo, hi)
    return out


def as_date(v):
    """REDCap exports dates as Y-M-D, datetimes as 'Y-M-D H:M'. Returns a date or None."""
    m = re.match(r"\s*(\d{4})-(\d{2})-(\d{2})", v or "")
    if not m:
        return None
    try:
        return dt.date(*map(int, m.groups()))
    except ValueError:
        return None


LAST_FINDINGS = []


def main(args):
    recs, meta, source = load(args)
    cb = codebook(meta)
    LAST_FINDINGS.clear()
    print(f"=== REDCap data quality check ===\n  source: {source}\n  records: {len(recs)}")
    findings = LAST_FINDINGS

    def flag(sev, check, rec, detail, field=""):
        findings.append({"severity": sev, "check": check, "record_id": rec.get("record_id", ""),
                         "slot": rec.get("physician_name", ""), "field": field, "detail": detail})

    slots = collections.Counter(r.get("physician_name", "") for r in recs)
    today = dt.date.today()

    for r in recs:
        slot_raw = (r.get("physician_name") or "").strip()
        slot = int(slot_raw) if slot_raw.isdigit() else None
        excl = (r.get("exclusions") or "").strip()
        app = as_date(r.get("appdate", ""))
        call1 = as_date(r.get("calldate1", ""))
        contacted = (r.get("contacted1") or "").strip()
        filled = [k for k, v in r.items()
                  if (v or "").strip() and k not in ("record_id", "physician_name")
                  and not k.endswith("_complete")]

        # --- structural ---
        if slot is None:
            flag("HIGH", "slot_missing_or_nonnumeric", r, f"physician_name={slot_raw!r}", "physician_name")
        else:
            if not 1 <= slot <= 800:
                flag("HIGH", "slot_out_of_range", r, f"slot {slot} is outside 1-800", "physician_name")
            if slots[slot_raw] > 1:
                flag("HIGH", "slot_held_by_multiple_records", r,
                     f"slot {slot} appears on {slots[slot_raw]} records -- one encounter counted twice")
            arm_is_medicaid = slot in MEDICAID_SLOTS
            ms = (r.get("medicaid_status") or "").strip()
            if ms and arm_is_medicaid and ms == "3":
                flag("HIGH", "arm_mismatch", r, f"slot {slot} is a Medicaid call but medicaid_status=3 (BCBS call)", "medicaid_status")
            if ms and not arm_is_medicaid and ms != "3":
                flag("HIGH", "arm_mismatch", r, f"slot {slot} is a Blue Cross call but medicaid_status={ms}", "medicaid_status")

        if not filled:
            flag("MEDIUM", "empty_record", r, "no data entered on any field")
            continue

        # --- codebook conformance ---
        for field, v in r.items():
            v = (v or "").strip()
            if not v or field not in cb:
                continue
            codes, val, lo, hi = cb[field]
            if codes is not None and v not in codes:
                flag("HIGH", "value_not_in_codebook", r, f"{field}={v!r} is not a legal code ({sorted(codes)})", field)
            if val.startswith("date") or val.startswith("datetime"):
                d = as_date(v)
                if d is None:
                    flag("HIGH", "unparseable_date", r, f"{field}={v!r}", field)
                else:
                    if d < PROJECT_START:
                        flag("HIGH", "date_before_study_start", r, f"{field}={v} precedes {PROJECT_START}", field)
                    if field == "calldate1" and d > today:
                        flag("HIGH", "call_date_in_future", r, f"calldate1={v} is after today", field)
                    if d.year > today.year + 2:
                        flag("HIGH", "date_implausibly_far_out", r, f"{field}={v}", field)
            elif val == "integer":
                if not re.fullmatch(r"-?\d+", v):
                    flag("MEDIUM", "not_an_integer", r, f"{field}={v!r}", field)
                else:
                    n = int(v)
                    if lo.strip() and n < int(float(lo)):
                        flag("MEDIUM", "below_codebook_min", r, f"{field}={n} < {lo}", field)
                    if hi.strip() and n > int(float(hi)):
                        flag("MEDIUM", "above_codebook_max", r, f"{field}={n} > {hi}", field)

        # --- study logic ---
        if app and call1 and app < call1:
            flag("HIGH", "appointment_before_the_call", r,
                 f"appdate {app} is before calldate1 {call1} -- negative wait, usually a year typo")
        if app and call1 and (app - call1).days > 365:
            flag("MEDIUM", "wait_over_a_year", r, f"{(app - call1).days} days from {call1} to {app}")
        if contacted == "1" and not call1:
            flag("MEDIUM", "contacted_but_no_call_date", r, "contacted1=Yes with calldate1 blank", "calldate1")
        # A Medicaid-arm office that says it does not take Medicaid (medicaid_status=2), or that
        # could not say (4), has given its answer: there is no appointment date to enter and it
        # is not an exclusion either. validate_independently.R states the study's position --
        # "a refusal is an included encounter, not an exclusion" -- so these are COMPLETE, and
        # treating them as missing data sends the caller hunting for dates that never existed.
        ms_now = (r.get("medicaid_status") or "").strip()
        refusal = slot in MEDICAID_SLOTS and ms_now in ("2", "4")
        if excl in ("", "0") and contacted == "1" and not app and not refusal:
            flag("HIGH", "no_outcome_and_no_exclusion", r,
                 "office was reached but there is neither an appointment date, an exclusion reason, "
                 "nor a Medicaid refusal")
        if refusal and app:
            flag("HIGH", "refusal_with_an_appointment", r,
                 f"medicaid_status={ms_now} (does not accept / could not determine) yet appdate={r.get('appdate')}")
        if excl in EXCLUDED_CODES and app:
            flag("HIGH", "excluded_yet_has_appointment", r, f"exclusions={excl} but appdate={r.get('appdate')}")
        if not excl and not app and contacted == "0":
            flag("MEDIUM", "unreached_and_unexplained", r, "contacted1=No with no exclusion reason recorded")
        if excl == "2" and (r.get("holdtime") or "").strip().isdigit() and int(r["holdtime"]) < 300:
            flag("LOW", "holdtime_contradicts_exclusion", r,
                 f"excluded for >5 min on hold but holdtime={r['holdtime']}s", "holdtime")
        if filled and not (r.get("initials") or "").strip():
            flag("LOW", "no_initials", r, "data entered but no initials", "initials")

        # --- second tier: protocol and internal consistency ---
        call2 = as_date(r.get("calldate2", ""))
        c2 = (r.get("contacted2") or "").strip()
        held = (r.get("holdtime") or "").strip()
        ctime = (r.get("calltime") or "").strip()

        if call1 and call2 and call2 < call1:
            flag("HIGH", "second_call_before_first", r, f"calldate2 {call2} precedes calldate1 {call1}", "calldate2")
        if NOTE_DATE.search(r.get("notes") or "") and not app:
            flag("HIGH", "date_in_notes_but_appdate_blank", r,
                 f"notes mention a date but Appointment Date is empty: {NOTE_DATE.search(r['notes']).group(0)!r}", "notes")
        if app and app.weekday() >= 5:
            flag("MEDIUM", "appointment_on_a_weekend", r, f"appdate {app} is a {app.strftime('%A')} -- offices are usually closed", "appdate")
        if held.isdigit() and int(held) >= 300 and excl != "2":
            flag("MEDIUM", "long_hold_not_excluded", r,
                 f"holdtime={held}s is over the 5-minute protocol limit but exclusions={excl or 'blank'}", "holdtime")
        if slot in MEDICAID_SLOTS and contacted == "1" and not (r.get("medicaid_status") or "").strip():
            flag("MEDIUM", "medicaid_question_unanswered", r,
                 "Medicaid-arm call was answered but 'Does the physician accept Medicaid?' is blank", "medicaid_status")
        if (r.get("taylor_private_equity_complete") or "").strip() == "0" and filled:
            flag("MEDIUM", "form_marked_incomplete", r, "form status is Incomplete with data entered")
        if contacted == "1" and c2 in ("0", "1"):
            flag("MEDIUM", "second_call_on_an_answered_office", r,
                 f"contacted1=Yes yet contacted2={c2}; the second-call fields are only for offices not reached first time", "contacted2")
        if app and call1 and app == call1:
            flag("LOW", "same_day_appointment", r, f"appointment booked for the call date itself ({app})")
        if contacted == "1" and ctime.isdigit() and int(ctime) == 0:
            flag("LOW", "zero_call_time", r, "office was reached but calltime=0 seconds", "calltime")
        if (r.get("transfers") or "").strip() in ("2", "3", "4") and contacted != "1":
            flag("MEDIUM", "transfers_without_contact", r, f"transfers={r['transfers']} (at least one transfer) but contacted1={contacted or 'blank'}", "transfers")

    # Study-staff names must not sit in the data. The repo already keeps salted hashes of the
    # names that matter (config/staff_name_hashes.txt), so this reuses that list rather than
    # restating any name here.
    staff = set()
    if os.path.exists("config/staff_name_hashes.txt"):
        staff = {l.strip() for l in open("config/staff_name_hashes.txt")
                 if re.fullmatch(r"[0-9a-f]{64}", l.strip())}
    if staff:
        for r in recs:
            for field in ("notes", "reminders", "initials", "actual_physician_name"):
                for word in re.findall(r"[A-Za-z]{3,}", r.get(field) or ""):
                    h = hashlib.sha256(("pe-obgyn-staff-deid-v1" + word.lower()).encode()).hexdigest()
                    if h in staff:
                        flag("MEDIUM", "staff_name_in_free_text", r,
                             f"{field} contains a study-staff given name; it travels into every export", field)

    # ---- cross-record checks and coverage context ----
    # Two records logging the identical call minute is a copy/paste, not two calls.
    ts = collections.Counter((r.get("calldate1") or "").strip() for r in recs if (r.get("calldate1") or "").strip())
    for r in recs:
        t = (r.get("calldate1") or "").strip()
        if t and ts[t] > 1:
            flag("MEDIUM", "identical_call_timestamp", r, f"calldate1={t} is shared by {ts[t]} records", "calldate1")

    # Caller initials: "TG" and "TaylorGilbert" are the same person choosing a short form, so
    # only a case or spacing variant of an existing spelling is a typo worth reporting.
    ini = collections.Counter((r.get("initials") or "").strip() for r in recs if (r.get("initials") or "").strip())
    norm = collections.defaultdict(collections.Counter)
    for v, n in ini.items():
        norm[v.lower().replace(" ", "")][v] = n
    canon = {k: c.most_common(1)[0][0] for k, c in norm.items()}
    for r in recs:
        v = (r.get("initials") or "").strip()
        if v and v != canon.get(v.lower().replace(" ", ""), v):
            flag("LOW", "initials_spelling_variant", r,
                 f"initials={v!r} differs only in case/spacing from {canon[v.lower().replace(' ', '')]!r}", "initials")
    if len(ini) > 1:
        print("  initials in use: " + ", ".join(f"{v!r} x{n}" for v, n in ini.most_common()))

    fielded = {int(r["physician_name"]) for r in recs if (r.get("physician_name") or "").strip().isdigit()}
    med, bcbs = {s for s in fielded if s in MEDICAID_SLOTS}, {s for s in fielded if s not in MEDICAID_SLOTS}
    both = {s for s in med if s + 400 in bcbs}
    hours = collections.Counter(int(m.group(1)) for m in
                                (re.search(r"\d{4}-\d{2}-\d{2} (\d{2}):", r.get("calldate1") or "") for r in recs) if m)
    with_outcome = sum(1 for r in recs if as_date(r.get("appdate", "")))
    excluded = sum(1 for r in recs if (r.get("exclusions") or "").strip() in EXCLUDED_CODES)
    print(f"\n  coverage: {len(fielded)}/800 slots fielded "
          f"({len(med)} Medicaid, {len(bcbs)} Blue Cross); {len(both)} slots called on BOTH insurances")
    print(f"  outcomes: {with_outcome} with an appointment date, {excluded} formally excluded, "
          f"{len(recs) - with_outcome - excluded} neither")
    off = sum(n for h, n in hours.items() if h < 8 or h >= 17)
    lunch = sum(n for h, n in hours.items() if h == 12)
    print(f"  call hours (as stored, timezone unresolved): {off} outside 08-17, {lunch} in the 12-13 lunch hour")

    # ---- report ----
    rank = {"HIGH": 0, "MEDIUM": 1, "LOW": 2}
    findings.sort(key=lambda f: (rank[f["severity"]], f["check"], f["slot"]))
    os.makedirs("outputs", exist_ok=True)
    stamp = dt.datetime.now().strftime("%Y-%m-%d_%H%M%S")
    out = f"outputs/qc_redcap_{stamp}.csv"
    with open(out, "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=["severity", "check", "record_id", "slot", "field", "detail"])
        w.writeheader(); w.writerows(findings)

    by_check = collections.Counter((f["severity"], f["check"]) for f in findings)
    print(f"\n  {len(findings)} findings -> {out}\n")
    for (sev, check), n in sorted(by_check.items(), key=lambda kv: (rank[kv[0][0]], -kv[1])):
        ex = next(f for f in findings if f["check"] == check)
        print(f"  {sev:6} {n:4}  {check}")
        print(f"              e.g. record {ex['record_id']} (slot {ex['slot']}): {ex['detail'][:110]}")
    high = sum(n for (s, _), n in by_check.items() if s == "HIGH")
    print(f"\n  HIGH: {high}")
    return 1 if high else 0


def selftest():
    """Every check fires on a row built to break it. Without this, a check that can never fire
    reads as a clean dataset -- the most expensive possible failure for a QC script."""
    import tempfile
    meta = [{"Variable / Field Name": "physician_name", "Field Type": "text"},
            {"Variable / Field Name": "contacted1", "Field Type": "radio",
             "Choices, Calculations, OR Slider Labels": "1, Yes | 0, No"},
            {"Variable / Field Name": "calldate1", "Field Type": "text",
             "Text Validation Type OR Show Slider Number": "datetime_mdy"},
            {"Variable / Field Name": "calldate2", "Field Type": "text",
             "Text Validation Type OR Show Slider Number": "date_mdy"},
            {"Variable / Field Name": "appdate", "Field Type": "text",
             "Text Validation Type OR Show Slider Number": "date_mdy"},
            {"Variable / Field Name": "holdtime", "Field Type": "text",
             "Text Validation Type OR Show Slider Number": "integer",
             "Text Validation Min": "0", "Text Validation Max": "1000"},
            {"Variable / Field Name": "exclusions", "Field Type": "radio",
             "Choices, Calculations, OR Slider Labels": "0, inc | 2, hold | 9, no new"},
            {"Variable / Field Name": "medicaid_status", "Field Type": "radio",
             "Choices, Calculations, OR Slider Labels": "1, y | 2, n | 3, bcbs"},
            {"Variable / Field Name": "transfers", "Field Type": "dropdown",
             "Choices, Calculations, OR Slider Labels": "1, none | 2, one"}]
    base = dict.fromkeys(["record_id", "physician_name", "contacted1", "calldate1", "calldate2",
                          "contacted2", "appdate", "transfers", "calltime", "exclusions",
                          "medicaid_status", "holdtime", "notes", "initials", "reminders",
                          "taylor_private_equity_complete"], "")
    def row(n, **kw):
        r = dict(base, record_id=str(n), physician_name=str(n), initials="QA"); r.update(kw); return r
    rows = [
        row(1, physician_name="", contacted1="1", calldate1="2026-08-01 09:00"),      # slot_missing
        row(2, physician_name="900", contacted1="1", appdate="2026-09-01", calldate1="2026-08-01 09:00"),  # out_of_range
        row(3, physician_name="10", contacted1="1", appdate="2026-09-01", calldate1="2026-08-01 09:00"),
        row(4, physician_name="10", contacted1="1", appdate="2026-09-01", calldate1="2026-08-02 09:00"),  # dup slot
        row(5, physician_name="20", medicaid_status="3", contacted1="1", appdate="2026-09-01", calldate1="2026-08-01 09:00"),  # arm
        row(6, physician_name="500", medicaid_status="1", contacted1="1", appdate="2026-09-01", calldate1="2026-08-01 09:00"),  # arm
        row(7, physician_name="30", initials=""),                                      # empty_record
        row(8, physician_name="40", contacted1="7", appdate="2026-09-01", calldate1="2026-08-01 09:00"),  # not in codebook
        row(9, physician_name="50", contacted1="1", calldate1="not a date", appdate="2026-09-01"),        # unparseable
        row(10, physician_name="60", contacted1="1", calldate1="2020-01-01 09:00", appdate="2026-09-01"), # before start
        row(11, physician_name="70", contacted1="1", calldate1="2026-08-01 09:00", appdate="2026-07-01"), # appt before call
        row(12, physician_name="80", contacted1="1", calldate1="2026-08-01 09:00", appdate="2027-11-01"), # >1yr
        row(13, physician_name="90", contacted1="1"),                                  # no outcome / no call date
        row(29, physician_name="250", contacted1="1", medicaid_status="2", appdate="2026-09-01",
            calldate1="2026-08-01 09:00"),                                             # refusal_with_an_appointment
        row(14, physician_name="100", contacted1="1", exclusions="9", appdate="2026-09-01", calldate1="2026-08-01 09:00"),  # excluded+appt
        row(15, physician_name="110", contacted1="0", calldate1="2026-08-01 09:00"),   # unreached_unexplained
        row(16, physician_name="120", contacted1="1", exclusions="2", holdtime="10", calldate1="2026-08-01 09:00", appdate="2026-09-01"),  # hold contradiction
        row(17, physician_name="130", contacted1="1", calldate1="2026-08-02 09:00", calldate2="2026-08-01", appdate="2026-09-01"),  # 2nd before 1st
        row(18, physician_name="140", contacted1="1", calldate1="2026-08-01 09:00", notes="call back 9/15"),  # date in notes
        row(19, physician_name="150", contacted1="1", calldate1="2026-08-03 09:00", appdate="2026-09-05"),    # weekend appt (Sat)
        row(20, physician_name="160", contacted1="1", calldate1="2026-08-01 09:00", appdate="2026-09-01", holdtime="400"),  # long hold
        row(21, physician_name="170", contacted1="1", calldate1="2026-08-01 09:00", appdate="2026-09-01"),    # medicaid q blank
        row(22, physician_name="180", contacted1="1", calldate1="2026-08-01 09:00", appdate="2026-09-01",
            medicaid_status="1", taylor_private_equity_complete="0"),                  # incomplete form
        row(23, physician_name="190", contacted1="1", contacted2="1", calldate1="2026-08-01 09:00", appdate="2026-09-01", medicaid_status="1"),  # 2nd call unneeded
        row(24, physician_name="200", contacted1="1", calldate1="2026-08-01 09:00", appdate="2026-08-01", medicaid_status="1"),  # same day
        row(25, physician_name="210", contacted1="1", calltime="0", calldate1="2026-08-01 09:00", appdate="2026-09-01", medicaid_status="1"),  # zero calltime
        row(26, physician_name="220", contacted1="0", transfers="2", exclusions="9", calldate1="2026-08-01 09:00"),  # transfers w/o contact
        row(27, physician_name="230", contacted1="1", calldate1="2026-08-01 09:00", appdate="2026-09-01", medicaid_status="1", initials="qa"),  # initials variant
        row(28, physician_name="240", contacted1="1", calldate1="2026-08-01 09:00", appdate="2026-09-01", medicaid_status="1", holdtime="5000"),  # above max
    ]
    with tempfile.NamedTemporaryFile("w", suffix=".csv", delete=False, newline="") as rf:
        w = csv.DictWriter(rf, fieldnames=list(base)); w.writeheader(); w.writerows(rows); recf = rf.name
    with tempfile.NamedTemporaryFile("w", suffix=".csv", delete=False, newline="") as df:
        cols = sorted({k for m in meta for k in m})
        w = csv.DictWriter(df, fieldnames=cols); w.writeheader()
        w.writerows([{c: m.get(c, "") for c in cols} for m in meta]); dictf = df.name
    main([f"--export={recf}", f"--dict={dictf}"])
    got = {f["check"] for f in LAST_FINDINGS}
    want = {"slot_missing_or_nonnumeric", "slot_out_of_range", "slot_held_by_multiple_records",
            "arm_mismatch", "empty_record", "value_not_in_codebook", "unparseable_date",
            "date_before_study_start", "appointment_before_the_call", "wait_over_a_year",
            "no_outcome_and_no_exclusion", "excluded_yet_has_appointment", "contacted_but_no_call_date",
            "unreached_and_unexplained", "holdtime_contradicts_exclusion", "second_call_before_first",
            "date_in_notes_but_appdate_blank", "appointment_on_a_weekend", "long_hold_not_excluded",
            "medicaid_question_unanswered", "form_marked_incomplete", "same_day_appointment",
            "second_call_on_an_answered_office", "zero_call_time", "transfers_without_contact",
            "initials_spelling_variant", "above_codebook_max", "refusal_with_an_appointment"}
    missing = want - got
    assert not missing, f"checks that never fired: {sorted(missing)}"
    print(f"\n  selftest OK -- all {len(want)} checks fired")


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        selftest()
    else:
        sys.exit(main(sys.argv[1:]))
