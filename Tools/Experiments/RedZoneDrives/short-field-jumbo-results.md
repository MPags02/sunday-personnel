# Short-field jumbo play-calling trial (#386)

The [matched replay](https://github.com/MPags02/sunday-personnel/actions/runs/47653649252) ran six common four-season careers on the queued end-zone-breakup projection, covering 6,528 games in each arm. The trial halves the jumbo package's run bias from the 2–5 on second- and third-and-goal during ordinary clocks in one-score games. All 19 [focused cases](https://github.com/MPags02/sunday-personnel/actions/runs/47653649252/job/146095040418) passed, including field-goal clock, personnel, scrambles and both pressure references. [Earlier call-stage trace](https://github.com/MPags02/sunday-personnel/blob/daaf9fdcafba81470b67ffd3f29300136b221937/Tools/Experiments/RedZoneDrives/short-field-call-results.md)

| Measure | Control | Trial | Change | 95% paired interval |
| --- | ---: | ---: | ---: | ---: |
| Second-and-goal jumbo dropback share, ordinary clock | 104/372 (27.96%) | 117/401 (29.18%) | +1.22 pp | −3.16 to +7.25 pp |
| Third-and-goal jumbo dropback share, ordinary clock | 105/226 (46.46%) | 135/228 (59.21%) | +12.75 pp | +4.39 to +21.12 pp |
| Third-and-goal dropback share, all packages and clocks | 2,704/4,064 (66.54%) | 2,843/4,110 (69.17%) | +2.64 pp | +0.75 to +4.11 pp |
| Third-down designed carry share, 2–5 | 37.37% | 35.24% | −2.14 pp | −3.63 to −0.32 pp |
| Touchdowns per red-zone scrimmage visit | 59.42% | 59.18% | −0.24 pp | −0.88 to +0.42 pp |
| Touchdowns charted as runs per red-zone visit | 26.44% | 25.81% | −0.63 pp | −0.96 to −0.31 pp |
| League points per club-game | 20.34 | 20.07 | −0.28 | −0.66 to +0.08 |

Intervals resample the same six careers in both arms 10,000 times and recompute each rate from full counts. Earlier decisions can change subsequent game states. In aggregate, designed runs on second down from the 2–5 rose from 59.21% to 59.98%. Third-down carry selection moved toward the NFL's 24.04% in the historical sample. Red-zone conversion still sits above the NFL's 57.11% for visits with a scrimmage snap. The strongest observed result is the change in third-down play selection and the decline in touchdowns charted as runs. Hold this follow-up pending a third-down-only comparison and keep the original breakup in its release slot. [Issue #386](https://github.com/MPags02/sunday-personnel/issues/386)
