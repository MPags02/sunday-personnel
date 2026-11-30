# A prospective first-pressure comparison for tackles

[Issue 62](https://github.com/MPags02/sunday-personnel/issues/62) concerns the individual blocker’s external reference, used in the grade and valuation. The reference counts the first pressure allowed on a named assignment. Other rushers joining that pressure are recorded separately. A league-wide measure of any pressure serves a different purpose. The [NFL’s introduction to pressure probability](https://www.nfl.com/news/next-gen-stats-introduction-to-pressure-probability) explains why time and blocker/rusher assignment matter.

All results below use on-field source a9fa9423db1c8a575064c94b3d5978f6f2079cc1. The observer re-reduces each actual snap through GameRecord to verify the charged primary pressure and the preexisting expected grade. It restricts scoring to tackles assigned to the original edge duel, including one displaced when a fifth rusher arrived sooner. It excludes the additional fifth rusher’s separate matchup. The four/five distinction comes from the actual rush call. See [issue 66](https://github.com/MPags02/sunday-personnel/issues/66) for the separate coverage-shell assumption.

## Samples and results

The development group used the frozen 272-game 2027 calendar once and both sides of 102 featured games in six independent opening seasons. The held-out groups used both sides of every featured regular-season game in three new three-year careers (153 games) and six further independent opening seasons (102 games). Each signing, draft and season advance goes through the game. Featured games let us collect each named assignment; these are not whole-league nine- or six-season snap counts.

| Sample | Original edge sets | Actual first | Current expected | Call-only expected | Planned break expected | Brier, current / calls / planned |
|---|---:|---:|---:|---:|---:|---|
| Development |27,616|2,893|3,760.69|2,922.86|2,900.02|.09005 / .08786 / .08424|
| Three independent careers, years 1–3 |11,040|1,159|1,562.43|1,243.48|1,259.91|.09129 / .08835 / .08533|
| Six further opening seasons |7,629|792|1,039.88|809.48|814.19|.08950 / .08753 / .08468|

The call-only comparison uses short, deep or designed screen, actual four/five rush, and assigned help (solo, edge or inside). The clock comparison adds only the planned first-route break, before any pressure affects the QB. Neither uses actual play duration, whether a chip connects, quarterback identity, blocker identity or pressure arrival. Both are expressed in the same hundredths as the stored grades. Existing expected sums on earlier saves remain archived.

The simple comparison came closer on total calibration in both held-out groups. The clock version had better Brier and log loss in both groups and for each first-read family. For the 11,040 held-out sets, total negative log likelihood per observation was .32253/.30904/.29174. Across the 7,629 further sets it was .31682/.30695/.28915. These remain estimates, and the smaller screen and inside-help subsets have more uncertainty. Six additional opening seasons had 119 screen first pressures on 884 original edge sets, versus 101.79 expected from the planned model. A retained player’s own unusual results still matter: Malik Duarte allowed 21 on 285 sets in 2027 (old 32.11, clock 20.95), and Thomas Moore allowed 61 on 349 (old 52.39, clock 42.79). No gameplay or grade in the shipping game is changed by this study.

## Reproduce

Check out the exact game source above separately as SOURCE. From this branch’s Tools/Playtest directory, run:

```sh
python run_protection_calendar.py --source SOURCE --study edge-opportunities > train-frozen.tsv
python run_protection_calendar.py --source SOURCE --study edge-opportunities --career-seeds 28113 59217 85969 127303 140325 159091 > train-open.tsv
python compare_edge_pressure.py fit model.json train-frozen.tsv train-open.tsv --output development.json
python run_protection_calendar.py --source SOURCE --study edge-opportunities --career-seeds 36383 109231 176783 --years 3 > heldout.tsv
python compare_edge_pressure.py score planned_edge_pressure_model.json heldout.tsv --output heldout.json
python run_protection_calendar.py --source SOURCE --study edge-opportunities --career-seeds 42773 72871 83119 96383 133337 187273 > independent.tsv
python compare_edge_pressure.py score planned_edge_pressure_model.json independent.tsv --output independent.json
```

The frozen coefficients are in `planned_edge_pressure_model.json`. The score output includes each front, first read, type of assigned support, player and career year. The TSV distinguishes the pre-rush planned break from the actual play decision time for auditing. No realized outcome is passed as a predictor. See the preceding [tackle study](TacklePressureReference.md) for the whole-league historical mean and the exact game card where it affected a contract evaluation.
