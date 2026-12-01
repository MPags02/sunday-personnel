# Signed practice players in veteran scouting

A spring market report shows the present overall rating to any club that actually employed the player during the previous competitive season. This includes an accepted practice contract, even before the first training session.

| Windows career | Former-club card | Control |
| --- | --- | --- |
| Channel Bay, spring 2027, untouched active-roster-only archive | K Julian Garza, 18 healthy weeks on the 2026 practice squad and zero active snaps. The old build showed 72–80. The new build showed 75 in Free agents and in the pending bid after reload. | André Malone stayed 94. The shared core checked all 32 observers for each athlete. Only Channel Bay knew the exact grade. |
| Fresh Channel Bay job, seed 4812 | Sign Garza to the practice squad and immediately release him. He showed 69–81 at signing. Advance through review and retention and reopen spring. His Gulf Landing club card now shows 77 to Channel Bay. | Channel Bay had zero snaps and zero weekly training entries for Garza. His 93 active snaps came with another club. |

The second run records the contract when it is executed. The first reopens the prior active-only roster file marked complete and recovers positively dated practice attendance. Older careers where a player left before his first practice and only the transaction receipts survive are a separate migration.

Run the headless replay with an isolated directory, the integrated Windows engines before and after the change, and the original pre-bid career. The seed 4812 input can be regenerated with the [prior roster study](https://github.com/MPags02/sunday-personnel/tree/83c4df8/Tools/Experiments/PriorRosterMembership).

```text
python season.py CANDIDATE_ENGINE PREVIOUS_ENGINE OLD_SPRING.career NEW_OUTPUT_DIRECTORY
```

The included Swift observer calls the shared membership API for all 32 teams. Pass a folder holding one career, the player ID and the expected employer IDs. The archived 2032 Cypress City spring also recovered Cedric Freeman's zero-snap 2031 practice work exclusively for club 9.
