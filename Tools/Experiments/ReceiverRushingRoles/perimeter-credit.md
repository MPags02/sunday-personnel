# The player who blocked the force defender

In the 2026 Week 5 game between Silver Basin and Atlantic Reach, Zachary Reed took a jet handoff 21 yards for a touchdown with 1:25 remaining. His receiver, Mason Castillo, sealed Colby Guzmán. The initial review build credited Castillo with zero run-blocking assignments even though his snap chart named the assignment. The corrected gamebook credits him once. The original and corrected saves contain the same 156 events, a 59–17 final and 50 receiving yards for Castillo. [Before](perimeter-before.json) · [After](perimeter-after.json)

The assignment counts attempts for the eligible blocker even if the force defender stays outside. The five offensive linemen still get one run-blocking snap each. A named motion decoy or a canceled play adds no perimeter block. The reviewed regression exercises results with the runner held and with the initial defender beaten, the rusher's actual second tackler, and ordinary sweep alignments as well as short-yardage snaps.

```sh
python blocker.py /path/to/original/PersonnelEngine.exe /tmp/perimeter-original
python blocker.py /path/to/corrected/PersonnelEngine.exe /tmp/perimeter-corrected --check
```
