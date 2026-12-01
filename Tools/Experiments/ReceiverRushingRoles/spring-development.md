# Receiver development after a season on the perimeter

Seven receivers in 24 complete opening seasons carried or blocked on film and finished with zero targets. Two of them carried the ball. The old spring review counted only first- and second-read routes in its receiver assignment sample. Ground work sometimes appeared farther down the report under a generic label. [All seven seasons and players](no-target-assignment-film.json)

| Reopened 2026 season review | Regular-season work | Old assignment evidence | New assignment evidence | Old → new spring skill change |
| --- | --- | --- | --- | --- |
| Pedro Banks, 34, Atlantic Reach | 117 snaps, 101 on special teams, one carry for 8 yards, zero targets | 2 first-read routes | 2 first-read routes · 1 jet handoff | Hands −0.695 → −0.676 |
| Bryce Ingram, 32, Red Mesa | 12 snaps, zero targets | 1 first- and second-read routes | 1 second-read route · 1 run block | Strength −2.354 → −2.348 |
| Thomas Robinson, 25, Sun Valley | 10 snaps, zero assigned reads, zero targets | 10 regular-season snaps | 1 run block | Strength +0.119 → +0.120 |

The Rams describe teaching a new receiver the jet exchange and ball security, and explain what their receiving group learns as blockers. Those assignments give a receiver distinct practice opportunities. A completed handoff contributes to the existing handling sample. A recorded run block contributes to strength practice. The model retains the effects of coaching, player development and health. Both older players in the replay still declined. [Rams practice report](https://www.therams.com/news/10-observations-from-ota-no-3) · [Rams receivers on blocking, page 6](https://media.rams.1rmg.com/wp-content/uploads/2024/11/09084201/Rams-Transcripts-Friday-November-8-2024-LaFleur-Shula-Kupp-Nacua.pdf#page=6)

Each Windows run accepted the first GM job, finished its season and copied the review save. Both game versions opened the identical winter file, advanced into retention, reopened the resulting spring save and inspected each player's development report. Across the three pairs, all 4,965 prior-season stat lines matched. Of the 5,086 spring player comparisons, 265 receivers differed in handling, strength or both. The largest difference was 0.166 in handling and 0.0545 in strength. The two new receiver regressions also cover a veteran who already has a full handling sample and historical film without a classified carry. [Atlantic Reach](spring-91837.json) · [Red Mesa](spring-6026.json) · [Sun Valley](spring-845001.json)

Run the included observer from this folder with the original Windows engine from `80ef66d` and the candidate from `071a470`. Both paths below refer to `PersonnelEngine.exe` and each destination must be fresh. The observer writes only to its experiment folder.

```powershell
python -B spring_work.py $original ".\banks-original" --seed 91837
$winter = (Get-ChildItem ".\banks-original\pre-retention\*.career").FullName
python -B spring_work.py $candidate ".\banks-candidate" --seed 91837 --review-save $winter
python -B spring_compare.py ".\banks-original" ".\banks-candidate"
```

Repeat with 6026 and 845001 for the other two clubs. The season observer builds like `main.swift` in the [rushing study](README.md), using `low_work.swift` as its source.

```sh
./low-work 91837 6026 774992 60763 28501 1127017 845001 71318 5007 418937 178154 12343 677181 28571 611818 422071 608311 33581 43718 76177 55911 26230 93591 262250
```
