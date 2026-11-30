# Replay the six-prospect 2027 Blue Ridge class

From the repository root, run `python Tools/replay_scouting_choices.py PATH/TO/PersonnelEngine.exe NEW_FOLDER`. The study requires Python 3 and a Windows game package. It isolates the game’s saves and reopens them between stages. The new output directory contains `report.json` and five ordinary career files that can be imported into the desktop game. Every pre-draft decision uses only the public board and the team’s filed reports. The reader looks up professional statistics only after each draft and regular-season checkpoint.

The baseline is the authenticated package from [a9fa942](https://github.com/MPags02/sunday-personnel/commit/a9fa9423db1c8a575064c94b3d5978f6f2079cc1). Seed 69347, first job opening, original depth order. File a workout, role film and interview for each player in the order in the script. Blue Ridge’s first selection is No. 49, where it prefers Pierce to higher-ranked Frost. At its later picks it takes the first remaining prospect on the public board. It plays preseason and the rookie season with normal coach usage.

| Player | Filed role and evidence | Rookie role and recorded opportunity |
|---|---|---|
| Malachi Collins | Pass rusher, 337 college isolated rushes, well-supported 78–90 | Bayou Port EDGE1, 30 pressures and 3 sacks on 262 charted rushes |
| Luis Liu | Pass rusher, 102 college isolated rushes, developing 83–99 | Eastgate EDGE1, 37 pressures and 5 sacks on 247 charted rushes |
| Brennan Martin | In-line blocker, 19 college protection reps, 61–79 | Blue Ridge TE3, 4/5 pass-protection pickups |
| Jalen Patterson | In-line blocker, 12 college protection reps, 70–88 | Golden Gate TE1, 37/48 pass-protection pickups |
| André Pierce | Power runner, 139 college carries on role film, 77–89 power | Blue Ridge RB3, 17 carries for 57 yards and one TD; 14 of 17 runs outside wide zone |
| Emmanuel Frost | Power runner, 122 college carries on role film, 54–66 power | Columbia Narrows RB1, 246 carries for 819 yards and four TDs; 126 of 246 runs outside wide zone |

The saved Week 8 file records three offensive snaps and 41 special-teams snaps for Pierce, zero carries and 10 kickoff returns for 200 yards. It exercises [issue 71](https://github.com/MPags02/sunday-personnel/issues/71). The scouted file has Collins and Liu’s identical pass-rush takeaway but different certainty, for [issue 73](https://github.com/MPags02/sunday-personnel/issues/73). The unscouted file can also be used to reproduce [issue 72](https://github.com/MPags02/sunday-personnel/issues/72). Research into the strengths and limits of positional workouts should keep the coach’s source, the player’s role and that player’s actual rookie opportunities separate. [Eagles combine interviews](https://www.philadelphiaeagles.com/news/eagles-inside-the-making-of-an-nfl-scouting-combine-interview), [Eagles tight ends coach on Dallas Goedert’s college film](https://www.philadelphiaeagles.com/news/film-study-peelle-breaks-down-goedert-20600788).
