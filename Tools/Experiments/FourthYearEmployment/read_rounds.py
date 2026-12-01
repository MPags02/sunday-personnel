"""Keep a full club-by-club bidding trace and identify real first-round spending."""
from argparse import ArgumentParser
from pathlib import Path
import json
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from audit_simulation import read_career


def collect(directory):
    result = json.loads((directory/'first-market.json').read_bytes())
    rounds = []
    for number in range(1, 7):
        path = directory/f'clubs-before-round-{number}.json'
        if path.exists():
            rows = json.loads(path.read_bytes())
            assert len(rows) == 31
            rounds.append(dict(round=number, clubs=rows))
    result['rounds'] = rounds
    before = read_career(directory/'after-0-rounds.career', include_history=False)
    after = read_career(directory/'after-1-rounds.career', include_history=False)
    hirers = []
    for row in rounds[0]['clubs']:
        if not row['madeInquiry'] and not row['shortlisted']: continue
        old = next(c for c in before['clubs'] if c['name']==row['club'])
        new = next(c for c in after['clubs'] if c['id']==old['id'])
        original = {p['id'] for p in old['players']}
        hires = [dict(player=p['name'], position=p['position'], deal=after['market']['contracts'][str(p['id'])])
                 for p in new['players'] if p['id'] not in original]
        hirers.append(dict(club=new['name'], actualSignings=hires))
    result['firstRoundClubsThatCalled'] = hirers
    return result

if __name__ == '__main__':
    cli = ArgumentParser(description=__doc__)
    cli.add_argument('directory',type=Path)
    cli.add_argument('destination',type=Path)
    args = cli.parse_args()
    args.destination.write_text(json.dumps(collect(args.directory),indent=2,ensure_ascii=False)+'\n',encoding='utf8')
