# Reading a three-season prospect file

Use an empty output directory, the ordinary Windows engine executable, and seeds 90615, 90619 and 90625. Keep the engine beside the shipped Swift runtime DLLs.

    python Tools/replay_overlooked_rookies.py ENGINE.exe OUTPUT SEED
    python Tools/replay_overlooked_rookies.py ENGINE.exe OUTPUT SEED --arm staff
    python Tools/replay_overlooked_rookies.py ENGINE.exe OUTPUT SEED --arm opportunity
    python Tools/inspect_overlooked_rookies.py ENGINE.exe OUTPUT/SEED staff

The staff arm leaves the existing chart alone. The opportunity arm moves the first drafted receiver to WR2 in year two if he is still on the GM's team. Later job changes, injuries and transactions play out normally. The same seed and copied opening career supply the independent control. On the first two initial staff runs I used the game's season-end action after three weekly advances; the opportunity replays and the independent North Sound run checked each scheduled game's first scrimmage snap. The archived totals agree. Opening-unit counts refer specifically to the GM's club in that year.

The original scouting file on a player from an earlier employer reflects the draft club's records. In seed 90615, Iron Harbor's GM studied Xavier Cooper, Matthew Moore and Marcel Alvarez but took the Lake City job before the draft. Lake City's opening file said “No film study yet.” The other two scout examples were filed with the actual drafting club.

- Rain City's Lance Price started behind 84-grade receivers Walter Knight and Alec Reese. He had 23 offensive snaps without a rookie target, caught four passes in year two and reached free agency in year three. His route technique moved from 44.0 to 46.5 over the first two offseason reviews, within a filed change of +2 to +4.
- Lake City's TE Matthew Moore was behind 89-grade Aidan Quinn. All 79 rookie snaps were on special teams. Moore played 687 offensive snaps in his second year on the unchanged chart. In the independent receiving-depth alternative he opened 12 games on offense. He returned to primarily special teams in year three. In the unchanged-chart career his technique moved 60.0 → 60.1 → 64.0 across two reviews.
- North Sound S Anton Bell opened four games as a rookie and spent 298 snaps on special teams. In year three he had 12 defensive and 310 special-teams snaps. His observed play recognition moved 61.0 → 63.5 over two offseason reviews against the scout's +1 to +5 projection. North Sound's defensive coach taught man coverage while the college report asked about zone recognition.
- North Sound WR Hugo Walker caught one deep pass among 25 rookie targets. His second season included 86 special-teams snaps and one short catch. A separate draft fork for possession receiver Ellis Barnes produced 35 catches on 57 targets under 20 air yards.

The numbers in three-year-checkpoints.json are an offline audit of the simulator's attributes. A GM sees the original scouting range, recorded games, and whatever observations their staff made public or has access to. The records cover three regular seasons and two completed annual development reviews.

To reproduce the additional filed possession-receiver case and compare the two engines:

    python Tools/replay_possession_receiver.py ORIGINAL.exe OUTPUT/90625
    python Tools/check_filed_receiver_catches.py ORIGINAL.exe CANDIDATE.exe OUTPUT --possession

The native screen observer copies a real North Sound save before launching the app on a verified private desktop at the minimum 760 × 545 window size.

    powershell -ExecutionPolicy Bypass -File Tools/Experiments/FiledReceiverRoles/private-receiver.ps1 -Executable SundayPersonnel.exe -CareerFile OUTPUT/90625/staff/season-1.career -CareerID GENERATED_UUID -Log qa.log
