# Coverage-relative recognition of a free rusher (#323)

The [hosted replay](https://github.com/MPags02/sunday-personnel/actions/runs/47645362402) ran eight paired careers with the [coverage-read recognition change](https://github.com/MPags02/sunday-personnel/commit/c9ca00b03e1dd1b2d95d1bc779f1776f8ba12846). Each arm measured opening and sixth-season games, for 4,352 games per arm. Both versions used the same eight starting seeds. Each recorded season contributed 272 games. The [39 focused cases](https://github.com/MPags02/sunday-personnel/actions/runs/47645362402/job/146068945442) passed, including both unchanged pressure-reference suites.

| Career season | Control sacks per attempt plus sack | Relative recognition | Paired change | 95% paired interval |
| --- | ---: | ---: | ---: | ---: |
| First | 7.840% | 7.599% | −0.241 pp | −0.364 to −0.118 pp |
| Sixth | 6.266% | 6.317% | +0.051 pp | −0.036 to +0.125 pp |
| Sixth minus first | −1.574 pp | −1.281 pp | +0.292 pp | +0.146 to +0.434 pp |

Each career has equal weight. Intervals use 10,000 bootstrap samples of the eight paired careers in seed order. Pass attempts and sacks reconcile with each replayed box score. The control recorded 11,970 opening and 9,721 sixth-season sacks. The relative recognition arm recorded 11,606 and 9,785.

Recognition on the free-rusher decision rose 1.901 points in the opening season and fell 0.604 points in the sixth. Discards rose 1.456 points in the opening season and fell 0.538 points in the sixth. Charted pressure exposure moved by +0.072 and −0.088 points. The recognition rule narrowed the age gap in seven of eight careers. Sixth-season sack rates rose in five of eight.

Hold this candidate. The sixth-season effect is small relative to the [earlier recognition intervention](https://github.com/MPags02/sunday-personnel/blob/1fb409ef25dcf476d908b0eead7bc3ab34b47448/Tools/Experiments/SacksAcrossSeasons/post-threat-decision-results.md), which recovered 0.666 points with the opening-season awareness restored for that decision. The production trial recovers most of its age gap through fewer opening sacks. A follow-up should retain the opening pressure profile while testing what the quarterback can see between the free rusher and the available outlet. [Issue #323](https://github.com/MPags02/sunday-personnel/issues/323)
