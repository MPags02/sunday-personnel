# A division settled before the finale

Entering Week 18 of 2026, the Redwood City Lynx were 12–4. Golden Gate, their only pursuer, was 11–5. Redwood City had already won their meetings 41–30 and 21–16. Even a Redwood City loss combined with a Golden Gate win would crown the Lynx on head-to-head. The race still said “Clinched playoff berth · projected #3.” In a second league, 10–6 Red Mesa had swept 9–7 Sun Valley 25–17 and 30–24. They also had only a berth recognized. [Original issue](https://github.com/MPags02/sunday-personnel/issues/108)

The candidate applies the league's existing two-team head-to-head tiebreak to a clinch only if a single division rival can still tie the leader's current record. The series must be settled even after accounting for all scheduled rematches. A possible third participant, an undecided series or a chance of finishing outright ahead keeps the race open. Division titles confer a top-four seed, but the relative seed can still change. [NFL's division tiebreak](https://www.nfl.com/standings/tie-breaking-procedures)

To reproduce, play the first job from seed 91327 or the second from seed 40823. The observer independently enumerates every remaining win, loss and tie for the four division clubs. If a tie would reach an unknown points margin, all eligible leaders stay in contention. It checks the race language, plays Week 18 and reopens the actual seeded field. Six complete ordinary careers used the seed/zero-based offer pairs 31967/0, 38370/2, 40823/1, 45173/0, 51832/0 and 91327/0.

```text
python week.py PersonnelEngine.exe --seed 91327
python week.py PersonnelEngine.exe --seed 40823 --offer 1
python week.py PersonnelEngine.exe --fixture week-18.fixture
python weekly.py PersonnelEngine.exe 91327 0
```

Across six matched seasons, the field, byes and elimination outcomes stayed the same. Only the two decided Week 18 division labels changed. The weekly observer checked 379 clinch or elimination statements against the final seeded fields. In Weeks 16–18 it evaluated 39,312 division outcome combinations in both conferences. Of those, 1,088 allowed a tie still dependent on an unknown points margin. There were 32 division-weeks with at least three possible champions, six weeks with unequal games played around the bye, and 15 tied games in the underlying regular seasons. [Counts and exact status changes by seed](../../../docs/playtests/clinched-divisions-and-live-tiebreaks.json)
