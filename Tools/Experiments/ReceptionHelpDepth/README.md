# Reception help across depth bands (#440)

Each arm plays the same eight 272-game schedules. The first pair applies Claude's existing #427 shell landmarks to the exact #394 contact hold. The second pair applies the same shell patch to the refit 3 version of that contact hold. No production code changes are included.

Use a box-score assist per tackled non-touchdown completion. Exclude fumbles from both sources. Compare the reported 10–14 to 15–19, 15–19 to 20–24 and 20–24 to 25–29 reversals. The intervals resample whole seeded careers. NFL comparison uses the same bands and [2021–25 regular-season play-by-play](https://github.com/nflverse/nflverse-data/releases/tag/pbp).

Report the actual hold duration, contact angle and supporting safety's distance from the catch point on the plays where the route's helper function runs. Also record which tackles receive a box-score assist. An in-place counterfactual reuses the same pursuers and draws with the clean-wrap cap disabled. It measures how often the helper function would find a second defender within the longer hold and leaves the played result intact. Screens and other completions remain in the box-score denominator through the actual gamebook. Their absence from the route-helper trace is counted by route.
