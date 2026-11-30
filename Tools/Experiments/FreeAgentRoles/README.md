# Did the free agent play the role the club projected?

Export the opening round of free agency and a later save from the same career after the season is on file. Replay all six bidding rounds and compare the official spring transactions to the later save. Each signing gets the workload and scout range its buyer would have seen entering that round. Position snaps come from the signed season. A player who changes clubs has his snaps credited to the team that received them.

```shell
python Tools/study_market.py roles spring.career roles.json --following-career next-spring.career
```

In two springs of seed 41827, the replay reproduced 420 signed contracts. Among offensive and defensive players, 174 projected starters had a median of 875.5 regular-season position snaps for the buyer. The 204 projected reserves had a median of 47. Sixteen players in the middle group had a median of 52. Kickers and punters have different opportunities and are excluded from these comparisons.

Seven projected starters in those groups recorded zero position snaps for the buyer. Eastgate tackle Justin Carter suffered a 50-week injury in the preseason. Blue Ridge receiver Gregory White was released and joined another club’s practice squad. The original projected job, the subsequent roster decisions and the injury record answer different questions.

## Competition at signing

The export includes the coach’s projected starters using only players signed at the bidding round, their expected availability at opening week and the staff’s existing film. It ranks the incoming veteran in that group on a copy of the roster. After the season, it ranks the buyer’s players by regular-season snaps at that position. Players tied on snaps share a rank. Players need at least one position snap to count. An unknown position in the archive makes the affected club’s workload ranking unavailable.

The first league produced 13 projected starters the spring coach ranked outside the starting group. One went on to earn a starter’s share of the position snaps. In the next two leagues, 239 of 304 projected starters earned that share when the coach also had them in the starting group. Only two of 33 did when the coach already ranked incumbent players ahead. All four additional spring transaction histories matched the replay. Injuries, new draft picks, cuts and different deployment can still change the result for an individual player. [Six springs by league and season](../../../docs/playtests/spring-workload-competition.json)
