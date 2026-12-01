# Current and historical spring signing actions

In seed 65677, Lake City signed TE Devon Tanner for two fully guaranteed years at $15.15M per year in 2027. That spring's result let the GM promote him over Jack Bates. One full season later, the GM reopened the 2027 report before making a new 2028 bid. The archived 83 OVR and contract remained intact. The old result now offered a different action, promoting Tanner over Ethan Stokes in the 2028 lineup.

The regression plays the 2027 market, draft, camp and season. It reopens each spring independently for each engine, submits the real saved placement key, and checks the TE order after another reload. The current market keeps its signing shortcut. In the following spring the historical report still opens, the backend rejects the old key, and the normal roster still permits moving Tanner to TE1. The Swift market tests check same-year camp, obsolete rounds, injuries and club control.

```text
python Tools/Experiments/DatedSigningActions/replay.py PREVIOUS_ENGINE CANDIDATE_ENGINE EMPTY_DIRECTORY
```

A normal seed 65677 first-job, spring 2027 save can be passed with `--first-spring PATH.career` to skip the first season. To rerun only the two saved Windows screens from a previous simulation, use `--archived-case EXISTING_RUN_DIRECTORY`. All other steps use the normal headless Windows game commands. [Issue 121](https://github.com/MPags02/sunday-personnel/issues/121)
