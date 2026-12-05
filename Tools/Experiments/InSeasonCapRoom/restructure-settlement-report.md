# In-season cap relief through a winning bid

[The final settlement replay](https://github.com/MPags02/sunday-personnel/actions/runs/47470942814/job/145519073175) loaded the Week 16 and Week 17 snapshots captured directly from released b113. The review source was `cb6ba659`, which adds the in-season replacement path to the projected contract restructure. Both snapshots found the same injured starter and open roster slot at club 0.

| Week | Room before bid | Booked one-year signing | Salary converted | Bonus per year | Net room created |
| --- | ---: | ---: | ---: | ---: | ---: |
| 16 | −$125,000 | $125,000 | $375,000 | $125,000 for three years | $250,000 |
| 17 | −$84,000 | $84,000 | $252,000 | $84,000 for three years | $168,000 |

The club signed the same punter in each independent replay. The same retained starter agreed to the conversion. The club stayed within each year's limit. Reopening the market round did not add a second bonus. In both ordinary-funded controls, the club signed the punter without converting salary. When the market was empty, the historical signing report and existing bonuses stayed intact. A separately funded GM beat the contingent offer with two bidders in each week, and club 0 posted no bonus.

[Targeted core checks](https://github.com/MPags02/sunday-personnel/actions/runs/47469033103/job/145512835190) passed all 51 tests on the same review. The [new integration](https://github.com/MPags02/sunday-personnel/actions/runs/47472491198) checks these snapshots and the released restriction on signing a player the club cut earlier in the season. The underlying salary conversion depends on the #274 release and its #271 and #349 accounting prerequisites.
