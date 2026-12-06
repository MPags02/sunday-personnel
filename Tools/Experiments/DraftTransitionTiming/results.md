# Final draft action on the released engine

The seller desk took a median 3.239 seconds of the 3.701-second final GM draft action in season 30. It accounted for about 88% of the instrumented action. Earlier GM actions in that draft took about 0.590 seconds at the median on the uninstrumented build. [#445](https://github.com/MPags02/sunday-personnel/issues/445)

| Stage | Season-one median | Season-30 median |
| --- | ---: | ---: |
| Remaining rival picks | 0.007 s | 0.324 s |
| Undrafted scouting files | 0.00007 s | 0.00007 s |
| Camp development | 0.010 s | 0.018 s |
| Seller desk | 0.125 s | 3.239 s |
| Offseason buyer desk | 0.020 s | 0.101 s |
| Medical recovery | 0.00012 s | 0.00043 s |
| Camp holdouts | 0.013 s | 0.015 s |
| Total final action | 0.178 s | 3.701 s |

The hosted Linux release builds used public engine `bfa200bc` and career seed 64511. At each age the runner reopened one unchanged draft checkpoint twice on the control and three times with instrumentation. Every completed career matched byte for byte. The uninstrumented final action took 0.174–0.177 seconds at season one and 3.650–3.674 at season 30. The instrumented final action took 0.177–0.178 seconds and 3.697–3.708 at the same checkpoints. These timings isolate the slow stage on the shared engine. A change intended for release still needs a paired Apple Silicon measurement. [Hosted trials and save hashes](https://github.com/MPags02/sunday-personnel/actions/runs/47709126777/job/146270443563)
