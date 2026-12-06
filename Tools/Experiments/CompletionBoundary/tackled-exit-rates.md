# Completion boundary rates on matched denominators

The [Mac-slot comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47629069680) played 544 games per arm on the two held-out seeds. The table counts exits with a credited tackle divided by tackled completions. Games in both arms use the same opponent schedule. The replay counts recorded-depth completions without a score or contact fumble. The reference values come from the tackled-completion sample in [#434](https://github.com/MPags02/sunday-personnel/issues/434).

| Air yards | Before the queued change | Queued boundary model | Lateral travel cap | NFL reference |
| --- | ---: | ---: | ---: | ---: |
| 0–9 | 1018 / 14436 (7.05%) | 2578 / 14808 (17.41%) | 1754 / 14677 (11.95%) | 21.5% |
| 10–19 | 130 / 1508 (8.62%) | 266 / 1551 (17.15%) | 146 / 1526 (9.57%) | 24.1% |
| 20–29 | 34 / 404 (8.42%) | 111 / 392 (28.32%) | 72 / 384 (18.75%) | 33.5% |
| 30+ | 12 / 143 (8.39%) | 52 / 150 (34.67%) | 44 / 148 (29.73%) | 23.8% |

The [lateral travel trial](https://github.com/MPags02/sunday-personnel/actions/runs/47638982350/job/146048736088) used the same 544 games and the same definitions. It capped lateral travel by the distance available after allowing for the recorded forward gain and using the receiver's running time and speed. The contact allowance remained in place. The resulting exits and clocks can affect how games continue, so the number of tackled completions varies across columns. All trial exit credits went to the primary defender.

The cap moved the deepest band 4.94 percentage points closer to its reference and moved the 0–9, 10–19 and 20–29 bands 5.46, 7.58 and 9.57 points farther away. The deepest sample has about 150 tackled catches in each updated arm. Keep the queued boundary model as the release candidate and retain the trial for the remaining depth-specific calibration.
