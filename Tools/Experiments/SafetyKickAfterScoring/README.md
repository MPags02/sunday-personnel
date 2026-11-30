# The kick after a safety

The 4883104 Windows release went straight to the scoring team's next offensive snap at its own 35 after all four safeties in 34 ordinary 2028 and 2026 gamebooks. On the eight additional fixed 272-game regular-season schedules, 192 safeties produced 186 immediate plays from scrimmage, five finals and a single halftime kickoff. The quarter boundary matters. Schedule zero, fixture 47, ended the third quarter with Charles Aguilar sacking Gregory Jackson. The fourth quarter opened with Mohamed Little running from the 35. In fixture 178, Damian Buckley sacked Emilio Berry as the half expired and the scheduled third-quarter opening kickoff followed. [Reproduction and expected rules](https://github.com/MPags02/sunday-personnel/issues/102)

After an ordinary safety, the scored-on club must free kick from its 20 if a restart is due. On a final-play safety from a foul, the receivers have a separate half-extension option. The ordinary tackle and sack cases here have no such foul. The 2026 free-kick rules also distinguish a kick landing short of the receiving zone, a direct end-zone touchback and a kick that lands in the zone and then goes into the end zone. [NFL Rules 4-8-2, 6-1, 6-2-4 and 11-5-2](https://static.www.nfl.com/image/upload/fl_attachment/league/tqivdkzt9mu6wdgsh1ku.pdf)

There were 58 tagged regular-season safety restarts in 2021–25. Of 55 identifiable subsequent receiving scrimmage spots, five were the 35. Among the 15 ordinary kicks with a distance recorded from the 20 in the 2024–25 dynamic-kickoff sample, eleven came from listed kickers and four from listed punters. The previous three seasons had 35 measured kicks, all by punters. The modern cohort is small. Jason Myers' kick from Seattle's 20 and Marvin Mims' return gave Denver the ball at its 36. Chris Boswell and Derius Davis combined for a Los Angeles start at its 34. [Denver at Seattle, 2024](https://static.www.nfl.com/image/upload/v1725883318/gamecenter/7d4037fc-1312-11ef-afd1-646009f18b2e.pdf#page=12) · [Pittsburgh at Los Angeles, 2025](https://static.www.nfl.com/image/upload/v1762790748/gamecenter/f7d5339e-311e-11f0-b670-ae1250fadad1.pdf#page=8)

Compile `main.swift` against a testable PersonnelCore build, then supply the number of complete schedules. The same observer runs on the public and experimental engines. It preserves each scoring clock, starting spot, scoring and kicking clubs, return and ensuing possession. It also checks every non-scoring kick whose next snap is in the same period against its legal field spot. Starting players come from a fresh league for each calendar. Injuries within those standalone fixtures do not carry to the following week. The separate Windows gamebooks come from two careers with ordinary weekly injury and development transitions.

```text
SafetyKickAfterScoring 8
python nfl.py NFLVERSE_DATA_DIRECTORY
python career.py DIRECTORY_WITH_17_GAMEBOOKS
```
