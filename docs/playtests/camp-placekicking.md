# Choosing a camp kicker

A camp roster decision should show the attempts the kicker actually faced. A 50-yard miss, a 19-yard make and ten kickoff appearances give the staff different information. The two exhibition kickers still compete on scouting, health and contract constraints. The GM can protect either player.

## Two ordinary 2027 draft classes

Start seed 93617 with Columbia Narrows. Complete 2026 and hold the remaining 2027 picks. Draft Warren O'Neill at 55, Samuel Lane at 87, Theo James at 119, Benjamin Carter at 151, Liam Holt at 183 and kicker Nolan Irving at 215. Play each exhibition. On the original game, the cutdown file showed Irving 2/3 and incumbent Sean Porter 1/1, both under the same long-range role label.

| Kicker | Actual preseason attempts | Staff decision | Original rookie-season outcome |
| --- | --- | --- | --- |
| Nolan Irving | Made 27 and 37, missed 50. Three extra points on three tries. | Release | Port Union claimed him. He made 21 of 24 field goals. |
| Sean Porter | Made 19. Four extra points on four tries. | Keep | Made 23 of 25 for Columbia. |

Protecting Irving on the same original cutdown file put him on Columbia's active roster instead. Holt went to another club's practice squad. Carter stayed in Columbia and played 20 snaps. In a second initial career, seed 93629 with Magnolia Forge, seventh-round punter Julián O'Brien went unsigned all year after 14 preseason punts. Late selections CB Keane Williams and OT Noel Ellington recorded 331 and zero regular-season snaps respectively. Fourteen of the two classes' sixteen drafted specialists attempted an NFL-style kick or punt as rookies.

The two camps illustrate how uncertain three exhibitions are. Rafael Campbell made all three camp attempts and all 35 in his first season. Mohamed Jennings made all four camp attempts and 18 of 28 in his first season.

## What changes

The cutdown file leads with actual made and missed field-goal distances for up to four attempts; longer samples use the same inside-48 and 48-plus assignments as college scouting. A previous camp can restore the last saved exhibition's attempts. Earlier distances stay unknown when only old totals survive. The season gamebook's aggregate storage is unchanged.

The staff compares each field goal to makes from its distance across 5,285 regulation field goals in the 2021–25 NFL regular seasons. In five-yard bands, the observed made fractions went from 99.2% inside 25 to 73.3% at 50–54, 63.5% at 55–59 and 44.1% at 60-plus. Extra points receive half weight. Twelve neutral attempts limit how much a small sample influences a close competition. Kickoffs and holding appearances add zero to the kicker's camp placement grade. [Play-by-play data](https://github.com/nflverse/nflverse-data/releases/tag/pbp) · [Packers' distance-by-distance camp competition](https://www.packers.com/news/5-takeaways-from-packers-family-night-practice-aug-3-2024) · [Packers' post-cutdown rookie waiver claim](https://www.packers.com/news/arrival-in-green-bay-is-homecoming-of-sorts-for-brayden-narveson-2024)

Both archived post-draft rosters were replayed on the runtime of `6c2a674` and the candidate. The original game and candidate produced identical existing individual preseason statistics, including 313 makes on 368 attempts. The candidate recorded all 368 distances. One of the 64 opening kicker choices changed. North Sound gave Jordan Burke and James Castillo the same 68 scouting score. Burke made from 50 and went 3/3 on extra points. Castillo made all six inside 48 and went 6/7 on extra points. Their old appearance bonuses were 1.125 and 3.0 points. The new camp kicking evidence provided 0.377 and 0.211 points, so Burke narrowly won the job.

At the Windows minimum of 760 × 545, the selected Irving file showed the full kicking line and the protection button without scrolling. On the recovered old camp, accepting the recommendation sent him to Port Union, where he made his only Week 1 attempt. Protecting him instead kept him in Columbia, where he made two of four in Week 1. Both outcomes survived reopening.

## Replaying an exported camp

Start from a copy taken after the draft or during training camp. Each command uses a temporary copy, approves the proposed roster, reopens the save and plays Week 1.

```text
python Tools/replay_camp_kickers.py path/to/PersonnelEngine.exe exported.career
python Tools/replay_camp_kickers.py path/to/PersonnelEngine.exe exported.career --protect 3027193
```
