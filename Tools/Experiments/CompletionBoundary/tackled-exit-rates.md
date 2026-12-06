# Completion boundary rates on matched denominators

The [Mac-slot comparison](https://github.com/MPags02/sunday-personnel/actions/runs/47629069680) played 544 games per arm on the two held-out seeds. The table counts exits with a credited tackle divided by tackled completions. Games in both arms use the same opponent schedule. The replay counts recorded-depth completions without a score or contact fumble. The reference values come from the tackled-completion sample in [#434](https://github.com/MPags02/sunday-personnel/issues/434).

| Air yards | Before the queued change | Queued boundary model | NFL reference |
| --- | ---: | ---: | ---: |
| 0–9 | 1018 / 14436 (7.05%) | 2578 / 14808 (17.41%) | 21.5% |
| 10–19 | 130 / 1508 (8.62%) | 266 / 1551 (17.15%) | 24.1% |
| 20–29 | 34 / 404 (8.42%) | 111 / 392 (28.32%) | 33.5% |
| 30+ | 12 / 143 (8.39%) | 52 / 150 (34.67%) | 23.8% |

The deepest band has 150 tackled completions in the queued arm. Its credited-exit rate is 34.67%. The other three bands remain below their reference rates. The trial results uses this same numerator and denominator.

The trial caps lateral travel by the distance available after allowing for the recorded forward gain and using the receiver's running time and speed. The contact allowance remains in place after that cap. The trial uses the same two held-out seeds and keeps the standard boundary, clock and pressure checks.
