"""Reopen a real game and match its three Windows film entry points to the QB's actual finish."""

import argparse
import json
from pathlib import Path
import shutil

from career import engine, read_career


def review(executable, source, directory, seek_slide, existing=False):
    directory.mkdir(parents=True)
    file = directory / source.name
    shutil.copyfile(source, file)
    with engine(executable, directory) as send:
        send('load', key=file.stem)
        for week in ([None] if existing else range(1, 19)):
            if week is not None:
                send('week')
            game = read_career(file, include_history=False).get('latestGame') or {}
            current = (game.get('playedFixture') or {}).get('scheduled', {})
            if week is not None and current.get('week') != week:
                continue
            for event in game['events']:
                if event['kind'] != 'scramble' or event.get('passerID') != 2201 or ('scrambleSlide' in event['pass']) != seek_slide:
                    continue
                send('load', key=file.stem)
                pages = ['Film', 'Box/22/player/2201', 'Box/22/stat/Rushing yards']
                rows = []
                for page in pages:
                    response = send('view', screen=page)
                    row = next(r for r in response['rows'] if r['key'] == str(event['id']))
                    assert ('slide' in row['cells'][2]) == seek_slide
                    assert 'scramble' in row['cells'][2].lower()
                    assert event.get('carrierID') == 2201 and event['pass']['pressured']
                    if seek_slide:
                        assert event.get('ranOutOfBounds') is None and event.get('tackle') is None and event['points'] == 0
                    rows.append({'screen': page, 'columns': response['columns'], 'cells': row['cells']})
                return {'week': current['week'], 'fixture': current['fixture'], 'play': event['id'], 'down': event['down'], 'toGo': event['toGo'], 'spot': event['spot'], 'yards': event['yards'], 'firstDown': event['firstDown'], 'rows': rows}
    raise ValueError('No qualifying legal scramble across the full regular season')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    for arg in ('engine','opening_save','new_directory','output'):
        p.add_argument(arg, type=Path)
    p.add_argument('--slide', action='store_true')
    p.add_argument('--reopen-only', action='store_true')
    a = p.parse_args()
    a.output.write_text(json.dumps(review(a.engine,a.opening_save,a.new_directory,a.slide,a.reopen_only), indent=2))
