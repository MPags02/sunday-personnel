# Veteran punter pay and competing offers

In two independent careers, the five highest-paid working punters averaged roughly $8M a year under the original market. The trial changed the salary premium above the ordinary starter grade. It kept existing contracts, guarantees, the salary cap, franchise tender rules and the football simulation. [Trial source](https://github.com/MPags02/sunday-personnel/commit/0e985e16bb9fb51605aed0e72d4259ab842344fa) · [Original source](https://github.com/MPags02/sunday-personnel/commit/cfc894e9728bb89c11197685333aa390f115e68e)

## Two leagues played forward

Average annual salary of the five highest-paid rostered punters with 30 or more regular-season punts, in millions.

| Career | Season | Original | Trial |
|---|---:|---:|---:|
| 88367, after three completed seasons | 2029 | $8.266 | $4.726 |
| | 2030 | $8.266 | $3.707 |
| | 2031 | $8.153 | $3.707 |
| | 2032 | $8.761 | $3.813 |
| | 2033 | $7.841 | $3.804 |
| | 2034 | $8.457 | $3.785 |
| | 2035 | $8.070 | $3.670 |
| 41827, after twenty completed seasons | 2046 | $7.984 | $7.217 |
| | 2047 | $8.003 | $5.854 |
| | 2048 | $7.938 | $3.777 |
| | 2049 | $7.691 | $3.701 |

The contemporary NFL top five averaged $3.319M scaled to the game’s $255M cap. The 2035 and 2049 trial averages remained 11–12% higher. Daniel Bates still earned the $9.464M already contracted for 2046 and punted 60 times. His original save had two more years scheduled at that amount. At the two endpoints 31 and 34 players qualified on the original game and 32 and 33 in the trial. Each year included all six bidding rounds, a full draft, preseason, camp and the complete regular season. Later salaries reflect changing rosters and draft classes. [Punter contract table](https://overthecap.com/position/punter) · [NFL salary cap](https://operations.nfl.com/calendar-events/nfl-free-agency/nfl-salary-cap) · [All original player-seasons](stock-seasons.json.xz) · [All trial player-seasons](candidate-seasons.json.xz)

## The same scout and the same player

Matched every expiring kicker and punter on the 11 original seed-88367 retention saves. The rows below show median club estimates by the incumbent club’s projected grade. No club’s grades, roles, prior contracts or tender amounts changed in these matched observations. All 174 kicker estimates were identical. [334 individual comparisons](matched-quotes.json.xz)

| Projected grade | Punters | Original median | Trial median |
|---|---:|---:|---:|
| Under 70 | 26 | $0.750M | $0.750M |
| 70 to under 78 | 27 | $1.750M | $1.750M |
| 78 to under 86 | 36 | $2.700M | $2.500M |
| 86 to under 94 | 32 | $5.100M | $3.150M |
| 94 or higher | 39 | $7.700M | $3.500M |

## Who signed in spring 2029

* **Marcel Austin, Pacific Point.** His prior-salary tender floor stayed $8.272M. The original club applied the tender. In the trial he reached the market, drew four clubs and signed at Blue Ridge for three years at $3.456M per year with $6.946M guaranteed. He punted 77 times for 2,850 net yards. Pacific hired Felix Bryant for one year at $2.209M with $795,000 guaranteed. Bryant punted 70 times for 2,504 net yards. These are independent seasons with different opponents’ rosters. The [paired games](../README.md) control the football comparison.
* **A GM competing for Austin.** Atlantic’s $750,000 year with no guarantee lost to Blue Ridge. Three years at $4.20M per year and $8.70M guaranteed won against four rival clubs, leaving $78.669M in signing room. Both results survived reopening.
* **Remy Shah, a previously productive alternative.** Atlantic saw 82–88 and a projected starter role in each version. His displayed estimate moved from $4.50M to $3.00M. He accepted the GM’s one-year $3M guarantee in both versions. With no GM offer, the trial’s Columbia Narrows signed him for four years at $2.945M per year with $6.714M guaranteed. He punted 80 times. [Six GM offers and both unassisted markets](six-offers-and-two-markets.json)

## Replay

The Pacific input is the [original seed-88367 retention save](https://github.com/MPags02/sunday-personnel/blob/c6dd931291f1bfb28c612b31990aa2e3b4fe9882/Tools/Experiments/FranchiseTagRenewal/fixtures/pacific-2029.career.xz). The [mature seed-41827 input](seed-41827-after-20-seasons.career.xz) is the complete career after its 2045 season. Original uncompressed SHA-256 fingerprints are `dbb4976622183e59792929d10cea4067ba9e3ac68603e16916847295367dcb3e` and `e0173d065d91e83d2218094acf84888e955b060d7c6c8711bc2f9728191d78f6` respectively. Both inputs contain fictional league careers.

Run each command from this directory with a compiled Windows engine. The same commands accept either source revision above. Each run opens a temporary copy of the save.

```powershell
python -B play_markets.py C:/game/engine/PersonnelEngine.exe pacific-2029.career.xz 7
python -B play_markets.py C:/game/engine/PersonnelEngine.exe seed-41827-after-20-seasons.career.xz 4
python -B gm_offers.py C:/trial/engine/PersonnelEngine.exe pacific-2029.career.xz 2953 750 1 0
python -B gm_offers.py C:/trial/engine/PersonnelEngine.exe pacific-2029.career.xz 2953 4200 3 8700
python -B gm_offers.py C:/game/engine/PersonnelEngine.exe pacific-2029.career.xz 1553 3000 1 3000
```
