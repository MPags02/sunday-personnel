# Single-season records after the queued long-kick change (#436)

The [matched replay](https://github.com/MPags02/sunday-personnel/actions/runs/47514543725) compares public `6f214b46` with the exact queued #402 patch applied to that source at `0a4734ef`. The same four seeds each play four regular seasons. Each arm counts 4,352 games. The NFL comparison uses the 2021–25 seasons from the [earlier opportunity study](https://github.com/MPags02/sunday-personnel/actions/runs/47512360098).

| Field-goal measure | Released | Queued #402 | NFL 2021–25 |
| --- | ---: | ---: | ---: |
| Highest team attempts per season, median | 46 | 45 | 44 |
| Made-field-goal leader's own attempts, median | 45 | 44 | 43 |
| Made-field-goal leader's makes, median | 41 | 39 | 40 |
| Attempts per team-game | 1.939 | 1.853 | 1.97 |
| Makes per 60–69-yard attempt | 49.0% | 35.3% | — |
| Individual 44-make record crossings in 16 seasons | 1 | 1 | — |

The released control here already shows fewer 44-make record crossings than the earlier `61a51fde` control. The #402 change brings the high-volume team and individual measures toward the observed targets and lowers total field-goal attempts. The separately tested #436 kick-choice candidate overlaps the same range-credit decision. Its results are retained for comparison, but the #402 patch remains the single release candidate for the kicking component.

The released and #402-projected arms respectively record one and two passing-yard crossings, five and one reception crossings, and two and one receiving-yard crossings. The kicker-only change changes later game and roster paths. These numbers do not isolate a receiver or quarterback mechanism. Recheck the passing and receiving side against the current receiving and passer usage work after those changes reach main.
