# Six-season running-back escape comparison

The [hosted study](https://github.com/MPags02/sunday-personnel/actions/runs/47919113283) follows eight matched career seeds on released #474 and the running-back escape review. It follows clubs through development, injuries, transactions and roster turnover. In each season the observer separates running-back handoffs from all designed runs.

The reducer checks all 48 seasons per engine, their game counts and matching opening roster skill summaries. It compares each career at the same age, then computes the difference between the trial and control's season-one-to-six change. Its intervals resample careers, keeping the pairing and age series together. Rates and club spread in the report are averaged over seeds after calculation within each season.

The four hosted artifacts should be extracted into their artifact-named directories. The reducer emits the paired summaries with the underlying per-seed values and leaves the raw seasonal profiles in hosted storage.

```sh
python3 Tools/Experiments/RushingCareerDrift/compare-escape-careers.py ARTIFACTS_DIRECTORY results.json
```
