# Linebacker awareness and run fits

The released engine uses a linebacker's awareness in the race to the run landmark and again when spotting the first wrap. The 75-to-92 awareness-only upgrade reduced opponent gains by 0.45 yards per carry in the preceding b161 study. This replay asks how much of that effect depends on each of the two uses.

All four experiment arms replay the same 272 fixtures from 16 calendars with the same selected starter, opponent, venue and game seed. The rated profiles are the original 75 baseline, the awareness-only 92 and the elite 92. The two isolated arms hold only a linebacker's awareness at 75 for the named calculation. The combined arm holds it at 75 for both. The other skills, runner awareness, backfield handoff read and wrap finish rules stay on their released paths.

The workflow compiles temporary copies of the football files for each arm. The committed engine comes from `952af5516def777a6707d387c6f5fbfea2364d6b`. The earlier position study supplies the observer and seed selection. The report reconciles matched fixtures and includes a calendar-level bootstrap. No temporary game records are kept by the workflow.
