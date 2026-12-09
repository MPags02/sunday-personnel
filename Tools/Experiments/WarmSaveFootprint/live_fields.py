"""Compare isolated field sizes in two verified V8 warm autosaves."""

from pathlib import Path
import plistlib
import sys


def live_field_sizes(path: Path, age: int) -> tuple[int, dict[str, int]]:
    with path.open('rb') as source:
        envelope = plistlib.load(source, fmt=plistlib.FMT_BINARY)
    if envelope['version'] != 8:
        raise ValueError(f'{path.name} is not a V8 save')
    payload = envelope['dynasty']['live']
    career = plistlib.loads(payload, fmt=plistlib.FMT_BINARY)
    if len(career['history']) != age or career['week'] != 2:
        raise ValueError(f'{path.name} is not a season-{age}, week-2 checkpoint')
    sizes = {
        key: len(plistlib.dumps({key: value}, fmt=plistlib.FMT_BINARY))
        for key, value in career.items()
    }
    return len(payload), sizes


def report(season_one: Path, season_thirty: Path) -> None:
    early_total, early = live_field_sizes(season_one, age=1)
    late_total, late = live_field_sizes(season_thirty, age=30)
    keys = sorted(early.keys() | late.keys(), key=lambda key: (-late.get(key, 0), key))
    print('# Live career fields after warm autosave')
    print()
    print(f'Original live payload sizes were {early_total:,} and {late_total:,} bytes.')
    print('Each field is re-encoded separately with its key in a binary plist. Independent sizes include')
    print('plist overhead and do not share the original object table. They describe serialized data,')
    print('and cannot be added or used as memory or timing estimates. A dash marks an absent field.')
    print()
    print('| Field | Season 1 bytes | Season 30 bytes | Change in bytes |')
    print('| --- | ---: | ---: | ---: |')
    for key in keys:
        early_value = f'{early[key]:,}' if key in early else '—'
        late_value = f'{late[key]:,}' if key in late else '—'
        change = late.get(key, 0) - early.get(key, 0)
        print(f'| `{key}` | {early_value} | {late_value} | {change:+,} |')


if __name__ == '__main__':
    report(*(Path(arg) for arg in sys.argv[1:]))
