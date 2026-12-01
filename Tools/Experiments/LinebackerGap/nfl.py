"""Negative regular-season RB runs with a named credited TFL, by defender roster designation."""

import argparse
import json
from pathlib import Path
import duckdb


def measure(folder):
    db = duckdb.connect()
    db.execute("set threads=3")
    db.execute(
        """create table roster as select season,gsis_id,mode(position) pos,
        mode(nullif(ngs_position,'')) ngs, mode(nullif(depth_chart_position,'')) depth
        from read_csv_auto(?,union_by_name=true) where gsis_id is not null group by all""",
        [str(folder / "roster_202*.csv")],
    )
    db.execute(
        """create table backs as select p.* from read_csv_auto(?,union_by_name=true) p
        join roster r on p.rusher_player_id=r.gsis_id and p.season=r.season and r.pos='RB'
        where p.season between 2021 and 2025 and p.season_type='REG' and p.play_type='run'
          and coalesce(p.qb_kneel,0)=0 and coalesce(p.qb_scramble,0)=0
          and coalesce(p.penalty,0)=0 and coalesce(p.fumble,0)=0""",
        [str(folder / "play_by_play_202*.csv.gz")],
    )
    out = {}
    for year in range(2021, 2026):
        carries, losses, named = db.execute(
            """select count(*),count(*) filter(where yards_gained<0),
            count(*) filter(where yards_gained<0 and tackle_for_loss_1_player_id is not null)
            from backs where season=?""",
            [year],
        ).fetchone()
        groups = db.execute(
            """select coalesce(r.ngs,r.depth,r.pos,'unknown') as role,count(*)
            from backs b left join roster r on r.gsis_id=b.tackle_for_loss_1_player_id and r.season=b.season
            where b.season=? and b.yards_gained<0 and b.tackle_for_loss_1_player_id is not null
            group by role order by role""",
            [year],
        ).fetchall()
        out[year] = {
            "rb_carries": carries,
            "negative": losses,
            "named_primary_tfl": named,
            "listed_roles": dict(groups),
        }
    return out


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("csv_folder", type=Path)
    print(json.dumps(measure(cli.parse_args().csv_folder), indent=2))
