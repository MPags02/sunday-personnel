"""Compare isolated field sizes in two verified V8 warm autosaves."""

from pathlib import Path
import plistlib
import sys


def read_live_fields(path: Path, age: int) -> tuple[int, dict]:
    with path.open('rb') as source:
        envelope = plistlib.load(source, fmt=plistlib.FMT_BINARY)
    if envelope['version'] != 8:
        raise ValueError(f'{path.name} is not a V8 save')
    payload = envelope['dynasty']['live']
    career = plistlib.loads(payload, fmt=plistlib.FMT_BINARY)
    if len(career['history']) != age or career['week'] != 2:
        raise ValueError(f'{path.name} is not a season-{age}, week-2 checkpoint')
    return len(payload), career


def field_sizes(fields: dict) -> dict[str, int]:
    return {
        key: len(plistlib.dumps({key: value}, fmt=plistlib.FMT_BINARY))
        for key, value in fields.items()
    }


def live_field_table(early: dict[str, int], late: dict[str, int]) -> None:
    keys = sorted(early.keys() | late.keys(), key=lambda key: (-late.get(key, 0), key))
    print('| Field | Season 1 bytes | Season 30 bytes | Change in bytes |')
    print('| --- | ---: | ---: | ---: |')
    for key in keys:
        start = f'{early[key]:,}' if key in early else '—'
        end = f'{late[key]:,}' if key in late else '—'
        change = late.get(key, 0) - early.get(key, 0)
        print(f'| `{key}` | {start} | {end} | {change:+,} |')


def collection_size(value: object) -> str:
    return f'{len(value):,}' if isinstance(value, (dict, list)) else '—'


def market_field_table(early: dict, late: dict) -> None:
    start = field_sizes(early)
    end = field_sizes(late)
    change = {key: end.get(key, 0) - start.get(key, 0) for key in start.keys() | end.keys()}
    keys = sorted(change, key=lambda key: (-change[key], key))
    print()
    print('## Contract market fields')
    print()
    print('Counts describe immediate entries in the encoded plist arrays and dictionaries.')
    print('Scalar values and absent collections have a dash.')
    print()
    print('| Field | Season 1 bytes | Season 30 bytes | Change in bytes | Season 1 entries | Season 30 entries |')
    print('| --- | ---: | ---: | ---: | ---: | ---: |')
    for key in keys:
        early_bytes = f'{start[key]:,}' if key in start else '—'
        late_bytes = f'{end[key]:,}' if key in end else '—'
        early_entries = collection_size(early.get(key))
        late_entries = collection_size(late.get(key))
        print(f'| `{key}` | {early_bytes} | {late_bytes} | {change[key]:+,} | {early_entries} | {late_entries} |')


def report(season_one: Path, season_thirty: Path) -> None:
    early_total, early = read_live_fields(season_one, age=1)
    late_total, late = read_live_fields(season_thirty, age=30)
    early_market, late_market = early['market'], late['market']
    if not isinstance(early_market, dict) or not isinstance(late_market, dict):
        raise ValueError('Expected the two saved contract markets to be dictionaries')

    print('# Live career fields after warm autosave')
    print()
    print(f'Original live payload sizes were {early_total:,} and {late_total:,} bytes.')
    print('Each field is re-encoded separately with its key in a binary plist. Independent sizes include')
    print('plist overhead and do not share the original object table. They describe serialized data,')
    print('and cannot be added or used as memory or timing estimates. A dash marks an absent field.')
    print()
    live_field_table(field_sizes(early), field_sizes(late))
    market_field_table(early_market, late_market)


if __name__ == '__main__':
    report(*(Path(arg) for arg in sys.argv[1:]))
