# Parent panel: does the engine judge a day like a parent would?

30 synthetic days (no real person's data). Parents see only the day's description, never the engine's answer.

1. `python3 make_sheet.py` → `days-for-parents.md` (send this) and `answers-template.csv`.
2. Each parent fills a copy, named `answers-<initials>.csv`. Answers: much worse / worse / normal / better / much better.
3. `python3 compare.py` → agreement per parent, candidate engine bugs, and days where parents disagree.

`engine-key.jsonl` holds the engine's verdicts (`swift run behavior-report --export 30 7`). Don't send it to parents.
Parents' answer files contain no personal data beyond initials; keep them out of git anyway (`answers-*.csv` is ignored).

The investor line this produces: *"The engine agreed with N parents on X of 30 days; here are the days it got wrong."*
Track 3 owns what happens to the candidate bugs.
