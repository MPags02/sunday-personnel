"""Write compact season and observable scramble/keeper totals from real closed Windows gamebooks."""

import argparse
from collections import Counter
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / 'Tools'))
from audit_simulation import read_career


def report(root):
    rows = []
    by_year = {}
    for path in sorted(root.glob("seed-*/seasons.json")):
        seeds = path.parent.name
        career = read_career(next(path.parent.glob('*.career')))
        for s in json.loads(path.read_text()):
            person = s["passer"]
            if person is None:
                continue
            line = s["season"]
            film = line.get("film", {})
            rush = line.get("rushUsage", {}).get("runs", [])
            carries = dict(zip(rush[::2], rush[1::2]))
            pid = str(person['id'])
            archived = next((season for season in career.get('playerHistory', {}).get(pid, []) if season['year'] == s['year']), None)
            if archived:
                teams = [int(key) for key, part in (archived.get('splits') or {str(archived['club']): archived['line']}).items() if part.get('snaps',0)>0]
            else:
                teams = [int(key) for key, lines in career.get('teamStatistics',{}).items() if lines.get(pid,{}).get('snaps',0)>0]
            row = {"seed": seeds, "year": s["year"], "passer": person["name"], "age": person["age"],
                   "openingClub": s["team"], "playedFor": [career['clubs'][key]['name'] for key in teams], "GMClub": s["gmClub"],
                   "openingSpeed": person["skills"]["speed"], "openingAwareness": person["skills"]["awareness"],
                   "openingPatience": person["style"]["patience"], "downfieldPreference": person["style"]["vertical"],
                   "pressure": film.get("pressuredDropbacks", 0), "sacks": line.get("sacksTaken", 0),
                   "attempts": line.get("attempts", 0), "spikes": line.get("spikes", 0),
                   "firstReads": film.get("quarterbackReads"), "carries": carries, "featuredBooks": s["games"]}
            rows.append(row)
            count = Counter()
            for play in s["film"]:
                if play["kind"] == "scramble":
                    count['scrambles'] += 1
                    count['pressuredScrambles'] += play['pressure'] is True
                    count['scrambleYards'] += play['yards']
                    count['scrambleSlides'] += play['slide'] is True
                    count['scrambleTackles'] += play['tackle'] is not None
                    count['scrambleExits'] += play['out'] is True
                    count['scrambleConversions'] += play['yards'] >= play['toGo']
                    if play['slide']:
                        assert play['tackle'] is None and not play['out'] and play['points'] == 0
                        count['slideYards'] += play['yards']
                        count[f"slidesOnDown{play['down']}"] += 1
                        count[f"convertedSlidesOnDown{play['down']}"] += play['yards'] >= play['toGo']
                elif play['kind'] == 'sack':
                    count['sacks'] += 1
                    count['sackYardsLost'] -= play['yards']
                else:
                    count['optionKeeps'] += 1
                    count['optionSlides'] += play['slide'] is True
            by_year[f"{seeds} {s['year']}"] = count
    total = sum(by_year.values(), Counter())
    total.setdefault('scrambleSlides', 0)
    return {"seasons": rows, "featuredGames": sum(row['featuredBooks'] for row in rows),
            "featuredGameTotals": dict(total), "perFeaturedSeason": by_year}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    args.output.write_text(json.dumps(report(args.directory), indent=2))
