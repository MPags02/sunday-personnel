# Coming back to the coordinator job

The real GM was able to retain his staff or hire a known former coordinator without replacing the head coach. Both transactions fit the existing staff budget. The appointments, installed schemes and full player depth charts survived a Windows process restart. [Original blocked hires and sources](https://github.com/MPags02/sunday-personnel/issues/161)

| Saved review | Declined the reunion | Approved the reunion |
| --- | --- | --- |
| Fox River, 2030 | Leandro Turner stayed; 2031 record 11–6. QB Noah Fernández had 423 attempts, 2,632 yards and 23 sacks. | Ellis Berry returned to call spread for Amari Romero. Record 8–9. Fernández had 621 attempts, 3,914 yards and 49 sacks. |
| Silver Basin, 2050 | Sterling Hampton stayed; 2051 record 6–10–1, 370 points allowed. | Hayden Gaines returned as DC under Jordan Morris. Record 7–10, 333 points allowed. Gaines' record advanced from 85 to 102 regular-season games. |

These are two independent next seasons after ordinary free agency, drafting, camp and scheduling. They illustrate consequences a GM can see, including a disappointing record with increased passing production. Roster transactions and game draws can diverge. The comparison does not isolate the value of changing the coordinator.

The [transaction regression](../../../Windows/test-returning-coordinators.py) can regenerate Fox River's spring from the original `50ee53d` Windows release and seed 51671, or use a copied opening checkpoint. For the full-season comparison, run `follow.py ENGINE CHECKPOINT 230 "Offensive coordinator"` on that review. For the older 84217 Silver Basin review after 2050, use coach 266 and `"Defensive coordinator"`. Production/test revision `2036a68`. Each branch uses a new temporary saves directory.
