# Receiving timeouts before halftime punts

The receiving team now buys a punt return only once the offense's fourth-down choice
sends the punt unit. The call uses the existing fourth-down decision at the whistle.
If a timeout keeps the clock there, the next snap uses the same time and decision draw.

| Result | Published Settings | Punt-unit review |
| --- | ---: | ---: |
| Ordinary opening-calendar games | 2,176 | 2,176 |
| Ordinary receiving timeouts followed by a punt | 308 | 308 |
| Ordinary punts followed by a receiving reply in the same half | 296 | 296 |
| Controlled fourth-and-three punts with a receiving timeout spent | 3 | 3 |
| Controlled fourth-and-three offensive attempts | 8 | 8 |
| Controlled fourth-and-three offensive attempts with a receiving timeout spent | 8 | 0 |

The eight ordinary calendar ledgers match exactly, including the fixture, snap, time,
offense and receiving club for every logged timeout. The observer checked 345,460 plays
per build. The three controlled punt cases also match field for field. In the eight
controlled attempts the same play type occurs after 39 seconds of ordinary runoff,
with the receiving club's timeout still available.

A minimum of four yards to go would have suppressed 21 ordinary calls followed by a punt.
Nineteen of those calls bought an answering offensive snap. The controlled test supplies
the aggressive coach, skilled passer and weak punt leg used to reproduce the issue.
No wasted timeout appeared in the eight ordinary calendars.

## Reproduction

- [Published Settings](https://github.com/MPags02/sunday-personnel/commit/61fd5545e9c1e4979c49fef31066e425d17c666f)
- [Published replay](https://github.com/MPags02/sunday-personnel/actions/runs/49108951061/job/151064010969)
- [Exact product review](https://github.com/MPags02/sunday-personnel/commit/f2f0c573b466a9f36f0959216fc2213d7aba1223)
- [Review replay](https://github.com/MPags02/sunday-personnel/actions/runs/49109797067/job/151066683181)

| Archived input | Artifact ID | ZIP SHA-256 |
| --- | ---: | --- |
| Published Settings | 16674536642 | `1068afdee5540af615a050733f6fba09856a783acb7d338831fb4dd958deb775` |
| Punt-unit review | 16674707170 | `85280ee2549f7bbfe35b9ee7cf9f9289bd7ba77a543c07dfcbedb270b509ea63` |
