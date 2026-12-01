"""Compare the same game week's starter injury on both advancement paths."""
import json
from pathlib import Path
import shutil
import sys
import tempfile

from replay import read_career, session


def compare(engine, source):
    start = read_career(source,include_history=False)
    with tempfile.TemporaryDirectory() as temporary:
        folder = Path(temporary)
        save = folder / (start['id'] + '.career')
        shutil.copyfile(source,save)
        with session(engine,folder,start['id']) as send:
            send('advanceCalendar',option=str(start['week'] + 1))
        alerts = read_career(save,include_history=False).get('calendarEvents',[])
        injured = [e for e in alerts if e['subject'] == 'injury']
        assert injured, 'Use an actual starter-injury week. See the two README captures.'
        shutil.copyfile(source,save)
        with session(engine,folder,start['id']) as send:
            send('week')
        with session(engine,folder,start['id']) as send:
            office = send('view',screen='Office')
            roster = send('view',screen='Roster')
            last = next(r for r in office['rows'] if r['key'] == 'last-game')
            film = send('view',screen=last['actions'][0]['option'])
            for alert in injured:
                row = next(r for r in roster['rows'] if r['key'] == str(alert['playerID']))
                name, slot = row['cells'][:2]
                print(json.dumps({'player':name,'slot':slot,'calendar':alert['detail'],
                    'namedOnOffice':name in json.dumps(office,ensure_ascii=False),
                    'lastGameRowsNamingPlayer':[i + 1 for i,r in enumerate(film['rows']) if name in json.dumps(r,ensure_ascii=False)],
                    'individualFile':[line for line in row['detail'].splitlines() if line.startswith('Medical')]},ensure_ascii=False))


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf8')
    compare(Path(sys.argv[1]).resolve(),Path(sys.argv[2]).resolve())
