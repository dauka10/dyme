#!/usr/bin/env python3
"""Turn engine-key.jsonl into a sheet parents can fill in (no engine verdicts on it).

    swift run behavior-report --export 30 7 > tools/parent-panel/engine-key.jsonl   # from Packages/DymeCore
    python3 make_sheet.py            # writes days-for-parents.md and answers-template.csv
"""
import csv, json, pathlib

here = pathlib.Path(__file__).parent
rows = [json.loads(l) for l in (here / "engine-key.jsonl").read_text().splitlines() if l.strip()]

out = ["# How did this day go?", "",
       "For each day, pick one answer: **much worse**, **worse**, **normal**, **better** or **much better** than an ordinary day,",
       "judged as a parent would judge their teenager's day (or your own). Write one short reason.",
       "Put your answers in `answers-<your initials>.csv` (copy `answers-template.csv`).", ""]
for n, r in enumerate(rows, 1):
    out += [f"## Day {n}  (`{r['id']}`)", "", "```", r["narrative"], "```", "",
            "Answer: much worse / worse / normal / better / much better  ·  Reason: ________", ""]
(here / "days-for-parents.md").write_text("\n".join(out))

with open(here / "answers-template.csv", "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(["id", "answer", "reason"])
    for r in rows:
        w.writerow([r["id"], "", ""])
print(f"{len(rows)} days written")
