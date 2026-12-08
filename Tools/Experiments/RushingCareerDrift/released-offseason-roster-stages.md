# Running-back speed across the offseason roster checkpoints

Across eight careers on the released personnel engine, the draft and camp opening checkpoint accounted for a **17.498-point cumulative decline in active-roster RB speed** over five offseasons. Returning players accounted for **9.673 points** of the decline and roster movement for **7.824**. The total uses full-precision values. Resumed rating and roster stages before the draft offset much of this loss. Across all nine offseason transitions, the cumulative speed change was **−2.859 points**. In-season development and turnover contribute a further −4.509 points in the previous opening-day accounting. [Hosted checkpoint report](https://github.com/MPags02/sunday-personnel/actions/runs/47990798495/job/147230992342)

The observer recorded active rosters at each checkpoint. The draft and camp opening row begins after the first market round and includes the draft and application of held-back camp work. The returning-player calculation follows the same player ID and position, while the roster component accounts for entries and exits and normalizes to the average roster size at that transition. All 40 offseason traces reconcile to the original season-end and opening-day ratings. Both complete calendar files match the earlier released engine run byte for byte. [Baseline skill account](released-personnel-skill-drift.md)

## Verified checkpoint totals

| Skill | Checkpoint | Change | Same players | Roster movement |
| --- | --- | ---: | ---: | ---: |
| RB speed | Season review preparation | +0.000 | +0.000 | +0.000 |
| RB speed | Reserve players returned | +1.189 | +0.000 | +1.189 |
| RB speed | Restore opening-season ratings | +2.960 | +2.960 | +0.000 |
| RB speed | Annual retention review | -0.360 | -0.781 | +0.421 |
| RB speed | Open free agency | +12.692 | +0.000 | +12.692 |
| RB speed | First market round | +2.347 | +0.000 | +2.347 |
| RB speed | Draft and camp opening | -17.498 | -9.673 | -7.824 |
| RB speed | GM cutdown | +0.346 | +0.000 | +0.346 |
| RB speed | Other camp work and Opening Day | -4.535 | +0.000 | -4.535 |
| RB power | Season review preparation | +0.000 | +0.000 | +0.000 |
| RB power | Reserve players returned | +0.711 | +0.000 | +0.711 |
| RB power | Restore opening-season ratings | +1.678 | +1.678 | +0.000 |
| RB power | Annual retention review | +3.015 | +2.783 | +0.231 |
| RB power | Open free agency | +8.447 | +0.000 | +8.447 |
| RB power | First market round | +1.751 | +0.000 | +1.751 |
| RB power | Draft and camp opening | -17.080 | -7.049 | -10.031 |
| RB power | GM cutdown | +1.248 | +0.000 | +1.248 |
| RB power | Other camp work and Opening Day | +1.255 | +0.000 | +1.255 |
| OL power | Season review preparation | +0.000 | +0.000 | +0.000 |
| OL power | Reserve players returned | -0.082 | +0.000 | -0.082 |
| OL power | Restore opening-season ratings | +0.967 | +0.967 | +0.000 |
| OL power | Annual retention review | +3.352 | +2.804 | +0.548 |
| OL power | Open free agency | +12.534 | +0.000 | +12.534 |
| OL power | First market round | +1.159 | +0.000 | +1.159 |
| OL power | Draft and camp opening | -14.538 | -5.015 | -9.524 |
| OL power | GM cutdown | -0.263 | +0.000 | -0.263 |
| OL power | Other camp work and Opening Day | -3.174 | +0.000 | -3.174 |
| LB awareness | Season review preparation | +0.000 | +0.000 | +0.000 |
| LB awareness | Reserve players returned | -1.399 | +0.000 | -1.399 |
| LB awareness | Restore opening-season ratings | -1.087 | -1.087 | +0.000 |
| LB awareness | Annual retention review | +5.548 | +5.696 | -0.148 |
| LB awareness | Open free agency | +9.653 | +0.000 | +9.653 |
| LB awareness | First market round | +2.180 | +0.000 | +2.180 |
| LB awareness | Draft and camp opening | -13.488 | -0.070 | -13.418 |
| LB awareness | GM cutdown | +1.190 | +0.000 | +1.190 |
| LB awareness | Other camp work and Opening Day | +2.155 | +0.000 | +2.155 |

The [queued backfield-wear change](https://github.com/MPags02/sunday-personnel/commit/03170846e91bf3bc31bcaf7c7b666fc7c6091379) removes an extra penalty for backs with a ceiling. The paired treatment study measures its contribution at annual retention and camp opening, alongside full-season rushing. The stage accounting above measures the released engine's changes across each checkpoint.
