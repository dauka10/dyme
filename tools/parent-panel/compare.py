#!/usr/bin/env python3
"""Compare parents' answers with the engine.

    python3 compare.py answers-*.csv

Prints agreement per parent and lists the days where parents agree with each other but not with the engine:
those are candidate engine bugs. Days where parents disagree with each other need a person to decide.
"""
import csv, json, pathlib, sys
from collections import Counter

BANDS = {"much worse": "strongPenalty", "worse": "penalty", "normal": "neutral",
         "better": "reward", "much better": "strongReward"}
ORDER = list(BANDS.values())

here = pathlib.Path(__file__).parent
engine = {r["id"]: r["engine"] for r in map(json.loads, (here / "engine-key.jsonl").read_text().splitlines()) if r}
files = sys.argv[1:] or sorted(str(p) for p in here.glob("answers-*.csv") if "template" not in p.name)
if not files:
    sys.exit("No answers-*.csv files yet.")

votes = {}
for path in files:
    same = off1 = total = 0
    for row in csv.DictReader(open(path)):
        band = BANDS.get(row["answer"].strip().lower())
        if not band or row["id"] not in engine:
            continue
        votes.setdefault(row["id"], []).append(band)
        gap = abs(ORDER.index(band) - ORDER.index(engine[row["id"]]["band"]))
        total += 1; same += gap == 0; off1 += gap == 1
    print(f"{pathlib.Path(path).name}: same band {same}/{total}, off by one {off1}, off by two or more {total - same - off1}")

print("\nCandidate engine bugs (parents agree, engine differs):")
for day, vs in sorted(votes.items()):
    top, n = Counter(vs).most_common(1)[0]
    if len(vs) >= 2 and n == len(vs) and top != engine[day]["band"]:
        print(f"  {day}: parents {top}, engine {engine[day]['band']} ({engine[day]['delta']:+.1f})")
print("\nParents disagree with each other (a person decides):")
for day, vs in sorted(votes.items()):
    if len(set(vs)) > 1:
        print(f"  {day}: {', '.join(vs)}")
