# After the rookie contract

We followed every drafted quarterback with 4,000 passing yards in year four and every drafted back with 1,000 rushing yards in year four. Each player needed two further complete seasons of league gamebooks. The observer reconciles his attempts or carries and yards against the official season ledger in all three years. It also records his opening-day employer, contract and injury status. An opening-day free agent can still play later that year.

Two independent Windows careers on game revision `1f037bd` ran from 2026 through 2037. The GM accepted the first job, went through each spring, selected the highest-listed prospect at each club pick, approved camp and reopened the save. Rival clubs used their normal roster and market decisions.

| Club at hiring | Fourth-year 4,000-yard QBs | No attempts in either following year | Fourth-year 1,000-yard RBs | No carries in either following year |
| --- | ---: | ---: | ---: | ---: |
| Cypress City | 19 | 14 | 13 | 5 |
| Rain City | 12 | 4 | 16 | 9 |

All 18 idle quarterbacks and all 14 idle backs were healthy free agents on **both** subsequent opening days. Fox River’s Keith Beasley threw for 4,756 yards before the two idle seasons. Tidewater’s Wes Myers rushed for 1,683 yards before his two. Other players retained jobs. Iron Harbor quarterback Julian Jennings followed 4,582 yards with 4,225 and 3,967. Clifton Powell opened two seasons as a free agent after 1,670 rushing yards and still found work for 1,366 yards in the second season.

These observations identify an employment problem. They do not establish which club should have bid, whom a signing would displace or what salary the player would accept. The quarterback and running back investigations track those decisions separately. [Quarterback jobs](https://github.com/MPags02/sunday-personnel/issues/1) · [Running back jobs](https://github.com/MPags02/sunday-personnel/issues/9)

### Reproduce

Run from this directory with a Windows package from the revision being measured. Each command uses its own save directory. Preserve the opening file before advancing.

```powershell
python -B careers.py $engine .\opening-41827 --new 41827
$opening = (Get-ChildItem .\opening-41827 -Filter '*.career').FullName
python -B careers.py $engine .\as-played-41827 --opening $opening --seasons 12
```

Repeat with seed 551783. To compare revisions, replay the identical original opening file with the other executable in another directory. The JSON results include the SHA-256 digest of each starting save. Positions and workload thresholds describe the cohort. Teams kept their full range of roster choices.
