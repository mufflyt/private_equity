#!/usr/bin/env python3
"""Minimal REDCap API driver for the migration rehearsal.

Exists because the shell is the wrong tool for this: zsh does not word-split unquoted
parameter expansions, so `for id in $line` sent all 100 record ids as a single records[0]
value and REDCap correctly reported that no such record existed. It also chunks, because a
528-row import in one request is large enough that the CDN in front of REDCap returns an
Akamai error page instead of the API response -- the import still COMMITS, so the response is
lost rather than the data, which is worse than a clean failure.
"""
import csv, io, json, sys, urllib.parse, urllib.request

API = "https://redcap.ucdenver.edu/api/"


def post(token, fields, files=None, timeout=300):
    data = dict(fields)
    data["token"] = token
    body = urllib.parse.urlencode(data).encode()
    req = urllib.request.Request(API, data=body)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read().decode("utf-8", "replace")


def export_records(token, fields=None):
    f = {"content": "record", "format": "csv", "type": "flat", "returnFormat": "json"}
    for i, name in enumerate(fields or []):
        f[f"fields[{i}]"] = name
    txt = post(token, f)
    if txt.lstrip().startswith("<"):
        raise RuntimeError("HTML instead of data -- CDN or login page")
    return list(csv.DictReader(io.StringIO(txt)))


def delete_all(token, chunk=50):
    """Delete every record, in chunks. Returns the number deleted."""
    ids = [r["record_id"] for r in export_records(token, ["record_id"])]
    total = 0
    for i in range(0, len(ids), chunk):
        part = ids[i:i + chunk]
        f = {"content": "record", "action": "delete", "returnFormat": "json"}
        for j, rid in enumerate(part):
            f[f"records[{j}]"] = rid
        out = post(token, f)
        if out.strip().isdigit():
            total += int(out)
        else:
            print(f"  delete chunk {i//chunk}: {out[:200]}", file=sys.stderr)
    return total


def import_csv(token, path, force_autonumber=False, chunk=75):
    """Import a CSV in chunks. Each chunk is its own atomic transaction."""
    rows = list(csv.DictReader(open(path)))
    hdr = list(rows[0].keys())
    created, errors = [], []
    for i in range(0, len(rows), chunk):
        part = rows[i:i + chunk]
        buf = io.StringIO()
        w = csv.DictWriter(buf, fieldnames=hdr)
        w.writeheader()
        w.writerows(part)
        f = {"content": "record", "action": "import", "format": "csv", "type": "flat",
             "overwriteBehavior": "normal", "returnFormat": "json",
             "returnContent": "auto_ids" if force_autonumber else "count",
             "data": buf.getvalue()}
        if force_autonumber:
            f["forceAutoNumber"] = "true"
        out = post(token, f)
        if out.lstrip().startswith("<"):
            errors.append((i, "HTML/CDN error -- data may still have committed"))
            continue
        try:
            parsed = json.loads(out)
        except json.JSONDecodeError:
            errors.append((i, out[:200]))
            continue
        if isinstance(parsed, dict) and "error" in parsed:
            errors.append((i, str(parsed["error"])[:300]))
        elif isinstance(parsed, list):
            created.extend(parsed)
        else:
            created.append(parsed)
        print(f"  rows {i+1}-{i+len(part)}: ok", file=sys.stderr)
    return created, errors


if __name__ == "__main__":
    cmd, token = sys.argv[1], sys.argv[2]
    if cmd == "count":
        print(len(export_records(token, ["record_id"])))
    elif cmd == "delete-all":
        print("deleted:", delete_all(token))
    elif cmd == "import":
        created, errors = import_csv(token, sys.argv[3],
                                     force_autonumber=(len(sys.argv) > 4 and sys.argv[4] == "auto"))
        print("created/updated:", len(created))
        for i, e in errors:
            print(f"ERROR at row {i}: {e}")
