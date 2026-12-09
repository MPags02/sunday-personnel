"""Audit regular-season game, season and career statistics in exported Sunday Personnel careers."""

import argparse
import json
import math
import os
import plistlib
import re
import shutil
import subprocess
from collections import Counter, defaultdict
from pathlib import Path
from statistics import median
from tempfile import TemporaryDirectory


# Weekly game-log keys and their season box-score fields. Compare signed yards as well as counts.
STATS = {
    "passAttempts": "attempts", "completions": "completions", "passing": "passYards",
    "carries": "rushes", "rushing": "rushYards", "targets": "targets", "catches": "catches",
    "receiving": "receivingYards", "sacks": "defensiveSacks", "pressures": "pressures",
    "takeaways": "takeaways", "defensiveInterceptions": "interceptionsMade",
    "fieldGoals": "fieldGoals", "fgAttempts": "fieldGoalAttempts",
}
LEADERS = ("passing", "rushing", "receiving", "catches", "sacks")


def load_archive_page(data, expanded_size=None):
    """Read an original binary plist or its compressed raw LZ4 block."""
    return plistlib.loads(expand_archive_page(data, expanded_size))


def expand_archive_page(data, expanded_size=None):
    if expanded_size is None:
        return data
    if not len(data) < expanded_size <= min(128 * 1024 * 1024, len(data) * 255):
        raise ValueError("Invalid archive page size")

    result = bytearray()
    position = 0

    def length(value):
        nonlocal position
        if value != 15:
            return value
        while position < len(data):
            extra = data[position]
            position += 1
            value += extra
            if extra < 255:
                return value
        raise ValueError("Truncated archive block length")

    while position < len(data):
        token = data[position]
        position += 1
        literals = length(token >> 4)
        if position + literals > len(data) or len(result) + literals > expanded_size:
            raise ValueError("Invalid archive block literals")
        result.extend(data[position:position + literals])
        position += literals
        if position == len(data):
            if len(result) != expanded_size:
                raise ValueError("Archive block did not expand to its stored size")
            return result
        if position + 2 > len(data):
            raise ValueError("Truncated archive block offset")
        distance = data[position] | (data[position + 1] << 8)
        position += 2
        match = length(token & 15) + 4
        if not 0 < distance <= len(result) or len(result) + match > expanded_size:
            raise ValueError("Invalid archive block match")
        copies, remainder = divmod(match, distance)
        previous = result[-distance:]
        result.extend(previous * copies)
        result.extend(previous[:remainder])
    raise ValueError("Archive block has no final literal sequence")


def checked_archive_bytes(page, field, *, count=None, checksum_field="checksum"):
    data = page[field]
    checksum = 14695981039346656037
    for byte in data:
        checksum = ((checksum ^ byte) * 1099511628211) & 0xffffffffffffffff
    if count is not None:
        checksum = ((checksum ^ count) * 1099511628211) & 0xffffffffffffffff
    if checksum != page[checksum_field]:
        raise ValueError("Archive page checksum does not match")
    return data


def restore_vault(career, vault):
    """Put completed seasons back in front of the live career's lists."""
    if "filedFilm" in vault:
        if vault.get("film") or not vault["filedFilm"]:
            raise ValueError("Invalid filed film archive")
        films = []
        for entry in vault["filedFilm"]:
            film = entry["header"].copy()
            if "keyPlays" in entry:
                film["plays"] = plistlib.loads(checked_archive_bytes(entry["keyPlays"], "bytes"))
            films.append(film)
        vault = {**vault, "film": films}
    for key, field in (("film", "filmArchive"), ("playoffBooks", "otherPlayoffBooks"), ("retirees", "retirees")):
        if vault.get(key):
            career[field] = vault[key] + career.get(field, [])
    for key, field in (("leagueGames", "leagueGameSeasons"), ("draftClasses", "draftArchive")):
        if vault.get(key):
            career[field] = {**vault[key], **career.get(field, {})}
    if "filedDraftClasses" in vault:
        files = vault["filedDraftClasses"]
        draft = career.setdefault("draftArchive", {})
        if not files or files.keys() & draft.keys():
            raise ValueError("Invalid filed prospect archive")
        for player, page in files.items():
            key = int(player)
            prospect = plistlib.loads(checked_archive_bytes(page, "bytes", count=key & 0xffffffffffffffff))
            if prospect["athlete"]["id"] != key:
                raise ValueError("Invalid filed prospect identity")
            draft[player] = prospect
    transactions = vault.get("transactions", {})
    if "filedTransactions" in vault:
        filed = vault["filedTransactions"]
        if transactions or not filed:
            raise ValueError("Invalid filed transaction archive")
        transactions = {}
        for year, page in filed.items():
            count = page["count"]
            if type(count) is not int or count < 0:
                raise ValueError("Invalid filed transaction count")
            rows = plistlib.loads(checked_archive_bytes(page, "bytes", count=count))
            if not isinstance(rows, list) or len(rows) != count:
                raise ValueError("Invalid filed transaction rows")
            transactions[year] = rows
    if transactions:
        market = career["market"]
        market["transactionSeasons"] = {**transactions, **market.get("transactionSeasons", {})}
    injuries = vault.get("injuries", {}).copy()
    if "filedMedical" in vault:
        filed = vault["filedMedical"]
        if not filed or set(injuries) & set(filed):
            raise ValueError("Invalid filed medical archive")
        for player, page in filed.items():
            count = page["count"]
            if type(count) is not int or count < 1:
                raise ValueError("Invalid filed medical count")
            records = plistlib.loads(checked_archive_bytes(page, "bytes", count=count))
            if not isinstance(records, list) or len(records) != count:
                raise ValueError("Invalid filed medical reports")
            injuries[player] = records
    if injuries:
        reports = career.setdefault("injuriesByPlayer", {})
        for player, records in injuries.items():
            reports[player] = records + reports.get(player, [])


def load_vault_blocks(vault):
    blocks = vault["blocks"]
    if not isinstance(blocks, list) or not 2 <= len(blocks) <= 32:
        raise ValueError("Invalid season vault block count")
    limit = 16 * 1024 * 1024
    payloads = []
    for ordinal, block in enumerate(blocks):
        payload = block.get("bytes")
        expanded = block.get("expandedSize")
        if not isinstance(payload, bytes) or not 0 < len(payload) <= limit:
            raise ValueError("Invalid season vault block bytes")
        if expanded is not None and (type(expanded) is not int
                                     or not len(payload) < expanded <= min(limit, len(payload) * 255)):
            raise ValueError("Invalid season vault block size")
        payloads.append((checked_archive_bytes(block, "bytes", count=ordinal), expanded))
    raw = bytearray()
    for payload, expanded in payloads:
        raw.extend(expand_archive_page(payload, expanded))
    return plistlib.loads(raw)


def read_career(path, *, include_history=True):
    with path.open("rb") as file:
        try:
            envelope = plistlib.load(file)
        except plistlib.InvalidFileException:
            file.seek(0)
            envelope = json.load(file)
    if "dynasty" in envelope:
        dynasty = envelope["dynasty"]
        career = plistlib.loads(dynasty["live"])
        version = envelope.get("version")
        chunked = "vaultBlocks" in dynasty
        if ((version == 10 and not chunked) or (chunked and version not in (10, 11))
                or (chunked and ("vault" in dynasty or "expandedVault" in dynasty))):
            raise ValueError("Invalid season vault layout")
        vault = {}
        if chunked:
            vault = load_vault_blocks(dynasty["vaultBlocks"])
        elif "vault" in dynasty:
            vault = load_archive_page(dynasty["vault"], dynasty.get("expandedVault"))
        if ("filedDraftClasses" in vault) != (version == 11):
            raise ValueError("Invalid filed prospect layout")
        if vault:
            restore_vault(career, vault)
        if not include_history:
            return career
        history = {}
        sizes = dynasty.get("expandedPages", {})
        for index, page in enumerate(dynasty["pages"]):
            history.update(load_archive_page(page, sizes.get(str(index))))
        if "retiredHistory" in dynasty:
            archive = dynasty["retiredHistory"]
            records = load_archive_page(checked_archive_bytes(archive, "payload"), archive.get("expandedSize"))
            if history.keys() & records.keys():
                raise ValueError("Player history appears in both the regular and retired archives")
            history.update({player: plistlib.loads(file["data"]) for player, file in records.items()})
        career["playerHistory"] = history
        return career
    return envelope["career"]


def distribution(values):
    values = sorted(values)
    if not values:
        return None
    return {"n": len(values), "min": values[0], "median": median(values),
            "p90": values[(9 * len(values) - 1) // 10], "max": values[-1]}


def sack_loss_distribution(losses):
    """Official yards lost per sack, including zero-yard sacks and goal-line limits."""
    if not losses:
        return {"n": 0}
    return {**distribution(losses), "mean": round(sum(losses) / len(losses), 2),
            "two_or_fewer_pct": round(100 * sum(yards <= 2 for yards in losses) / len(losses), 2),
            "ten_or_more_pct": round(100 * sum(yards >= 10 for yards in losses) / len(losses), 2)}


def gather_seasons(career):
    seasons = defaultdict(dict)
    for player, history in career.get("playerHistory", {}).items():
        for row in history:
            seasons[row["year"]][str(player)] = row["line"]
    # A reviewed season can already be filed while it is still the current year.
    for player, line in career.get("statistics", {}).items():
        seasons[career["year"]].setdefault(str(player), line)
    return seasons


def season_games(career, year):
    archive = career.get("leagueGameSeasons", {}).get(str(year))
    games = []
    if archive:
        if "indexedChecksum" in archive:
            count = archive["count"]
            if type(count) is not int or count < 1:
                raise ValueError("Invalid indexed game count")
            raw = checked_archive_bytes(archive, "data", count=count, checksum_field="indexedChecksum")
            page = plistlib.loads(raw)
            names = page["statNames"]
            if len(page["games"]) != count or len(set(names)) != len(names):
                raise ValueError("Invalid indexed game page")
            games = [{**game, "indexedStatNames": names} for game in page["games"]]
        else:
            games = plistlib.loads(archive["data"])
    games.extend(row for row in career.get("leagueGameStats", []) if row["year"] == year)
    return games


def game_log_counts(game):
    names = game.get("indexedStatNames")
    if names is None:
        return plistlib.loads(game["counts"])
    players = game["awayPlayers"] + game["homePlayers"]
    data = iter(game["counts"])

    def read_uint():
        value = 0
        for shift in range(0, 64, 7):
            byte = next(data, None)
            if byte is None or (byte & 127) > ((2**64 - 1) >> shift):
                raise ValueError("Invalid indexed game count")
            value |= (byte & 127) << shift
            if byte < 128:
                return value
        raise ValueError("Invalid indexed game count")

    stat_count = read_uint()
    if stat_count > len(names):
        raise ValueError("Invalid indexed game stat count")
    result = {}
    first_unused = 0
    for _ in range(stat_count):
        stat = read_uint()
        entries = read_uint()
        if not first_unused <= stat < len(names) or entries > len(players):
            raise ValueError("Invalid indexed game stat")
        first_unused = stat + 1
        line = {}
        player = 0
        for entry in range(entries):
            delta = read_uint()
            if delta >= len(players) - player or (entry and delta == 0):
                raise ValueError("Invalid indexed game player")
            player += delta
            value = read_uint()
            key = str(players[player])
            if key in line:
                raise ValueError("Duplicate indexed game player")
            line[key] = value // 2 if value & 1 == 0 else -1 - value // 2
        result[names[stat]] = line
    if next(data, None) is not None:
        raise ValueError("Trailing bytes in indexed game counts")
    return result


def career_leader_seasons(career, seasons, totals):
    """Keep the actual season lines behind career leaders, including partial current seasons."""
    history = career.get("playerHistory", {})
    current = {str(p["id"]): p for club in career.get("clubs", []) for p in club["players"]}
    current.update((str(p["id"]), p) for p in (career.get("market") or {}).get("freeAgents", []))
    results = {}
    for stat in LEADERS:
        leaders = []
        ordered = sorted(totals, key=lambda player: (-totals[player][stat], player))
        for player in ordered[:5]:
            total = totals[player][stat]
            if total <= 0:
                break
            identity = next((row for row in reversed(history.get(player, [])) if row.get("name")),
                            current.get(player, {}))
            rows = [{"year": year, "value": lines[player].get(STATS[stat], 0)}
                    for year, lines in sorted(seasons.items()) if player in lines]
            leaders.append({"id": player, "name": identity.get("name"), "position": identity.get("position"),
                            "total": total, "seasons": rows})
        results[stat] = leaders
    return results


def receiving_leaders(lines):
    """Follow receiving yardage and reception leaders, ties, and other 2,000-yard seasons."""
    high = max((line.get("receivingYards", 0) for line in lines.values()), default=0)
    most_catches = max((line.get("catches", 0) for line in lines.values()), default=0)
    leaders = {}
    for player, line in lines.items():
        yards = line.get("receivingYards", 0)
        targets, catches = line.get("targets", 0), line.get("catches", 0)
        leads_yards = yards == high and high > 0
        leads_catches = catches == most_catches and most_catches > 0
        if not (leads_yards or leads_catches or yards >= 2_000):
            continue
        leaders[player] = {"yards": yards, "season_leader": leads_yards, "receptions_leader": leads_catches,
                           "targets": targets, "catches": catches,
                           "yards_per_target": round(yards / targets, 2) if targets else None,
                           "yards_per_catch": round(yards / catches, 2) if catches else None,
                           "catch_pct": round(100 * catches / targets, 1) if targets else None}
        film = line.get("film") or {}
        if "firstReads" in film and "wonWindow" in film:
            leaders[player]["first_read_opportunities"] = film["firstReads"]
            leaders[player]["first_read_windows_won"] = film["wonWindow"]
        if second := (film.get("assignments") or {}).get("secondRoutes"):
            leaders[player]["second_read_opportunities"] = second["reads"]
            leaders[player]["second_read_windows_won"] = second["openings"]
            leaders[player]["second_read_targets"] = second["targets"]
            leaders[player]["second_read_catches"] = second["catches"]
        if outlets := film.get("outletTargets"):
            leaders[player]["targets_charted_for_outlets"] = outlets["chartedTargets"]
            leaders[player]["outlet_targets"] = outlets["outlets"]
            leaders[player]["outlet_catches"] = outlets["catches"]
        if "catchableTargets" in film and "drops" in film:
            leaders[player]["catchable_targets"] = film["catchableTargets"]
            leaders[player]["drops"] = film["drops"]
        depth = film.get("receivingDepth")
        if depth:
            leaders[player]["charted_targets"] = depth["targets"]
            leaders[player]["targets_20_plus_air_yards"] = depth["deepTargets"]
            leaders[player]["catches_20_plus_air_yards"] = depth["deepCatches"]
    return leaders


def quarterback_read_history(seasons, completed, identities):
    """Track each regular passer across years, preserving which attempts actually have film."""
    history = defaultdict(list)
    for year in sorted(completed):
        for player, line in seasons.get(year, {}).items():
            name, position = identities.get((year, player), (None, None))
            attempts = line.get("attempts", 0)
            if attempts < 200 or position not in ("QB", None):
                continue
            row = {"year": year, "name": name, "attempts": attempts, "sacks": line.get("sacksTaken", 0)}
            spikes = line.get("spikes", 0)
            route_attempts = attempts - spikes
            if spikes:
                row.update(spikes=spikes, route_attempts=route_attempts)
            film = line.get("film") or {}
            reads = film.get("quarterbackReads")
            if "deepAttempts" in film:
                row["recorded_downfield_route_throws"] = film["deepAttempts"]
            if reads is not None:
                row.update(charted_attempts=reads["attempts"], downfield_first_reads=reads["deep"],
                           short_first_reads=reads["short"], pressured_downfield_first_reads=reads["deepPressures"],
                           pressured_short_first_reads=reads["shortPressures"])
                if route_attempts > 0 and reads["attempts"] == route_attempts and "deepAttempts" in film:
                    row["downfield_route_throw_pct"] = round(100 * film["deepAttempts"] / route_attempts, 1)
            history[player].append(row)
    return dict(history)


def quarterback_pressure_by_experience(career, seasons, completed, identities):
    """Count a sack against a pressure only when the full season's dropbacks have film."""
    groups = defaultdict(Counter)
    archive = career.get("draftArchive", {})
    for year in sorted(completed):
        for player, line in seasons.get(year, {}).items():
            attempts = line.get("attempts", 0)
            if attempts < 200 or identities.get((year, player), (None, None))[1] != "QB":
                continue
            draft_year = (archive.get(player) or {}).get("collegeClassYear")
            if draft_year is None or year < draft_year:
                experience = "entry year unknown"
            elif year == draft_year:
                experience = "rookies"
            elif year == draft_year + 1:
                experience = "second season"
            else:
                experience = "third season or later"
            group = groups[experience]
            group["qualified_player_seasons"] += 1
            group["official_attempts"] += attempts
            sacks = line.get("sacksTaken", 0)
            group["official_sacks_taken"] += sacks
            film = (line.get("film") or {}).get("quarterbackReads")
            if film is None or film["attempts"] != attempts - line.get("spikes", 0):
                continue
            usage = line.get("rushUsage") or {}
            runs = usage.get("runs", [])
            carries = dict(zip(runs[::2], runs[1::2]))
            # The save keeps sneaks outside its older dictionary of rushing types.
            if "sneaks" in usage:
                carries["QB sneaks"] = usage["sneaks"]
            if sum(row.get("carries", 0) for row in carries.values()) != line.get("rushes", 0):
                continue
            scrambles = carries.get("Scrambles", {}).get("carries", 0)
            dropbacks = film["deep"] + film["short"]
            pressures = film["deepPressures"] + film["shortPressures"]
            if dropbacks != film["attempts"] + sacks + scrambles or not sacks <= pressures <= dropbacks:
                continue
            group["fully_charted_player_seasons"] += 1
            group["charted_dropbacks"] += dropbacks
            group["charted_pressures"] += pressures
            group["charted_sacks_taken"] += sacks
    for group in groups.values():
        if group["charted_dropbacks"]:
            group["pressure_pct"] = round(100 * group["charted_pressures"] / group["charted_dropbacks"], 1)
        if group["charted_pressures"]:
            group["pressures_ending_in_sacks_pct"] = round(100 * group["charted_sacks_taken"] / group["charted_pressures"], 1)
    return dict(groups)


def record_yardage_opportunities(weekly, players, box, year, identities):
    for position, opportunities, yardage in (("RB", "carries", "rushing"), ("WR", "targets", "receiving"),
                                             ("TE", "targets", "receiving")):
        chances, yards = box.get(opportunities, {}), box.get(yardage, {})
        for player in players.intersection(chances.keys() | yards.keys()):
            if identities.get((year, player), (None, None))[1] == position:
                weekly[position][player].append((chances.get(player, 0), yards.get(player, 0)))


def yardage_by_position(weekly_years):
    results = {}
    last_thousand = {}
    for year, weekly in sorted(weekly_years.items()):
        annual = {}
        for position, players in sorted(weekly.items()):
            appearances = [entry for games in players.values() for entry in games]
            lower_bounds = (1, 10, 15, 20, 25) if position == "RB" else (1, 5, 8, 10, 13)
            by_workload = {}
            for index, low in enumerate(lower_bounds):
                high = lower_bounds[index + 1] if index + 1 < len(lower_bounds) else None
                label = f"{low}-{high - 1}" if high is not None else f"{low}+"
                games = [(uses, yards) for uses, yards in appearances if uses >= low and (high is None or uses < high)]
                by_workload[label] = {"games": len(games), "opportunities": sum(uses for uses, _ in games),
                                      "yards": sum(yards for _, yards in games),
                                      "100_yard_games": sum(yards >= 100 for _, yards in games)}
            totals = {player: sum(yards for _, yards in games) for player, games in players.items()}
            thousand = {player for player, yards in totals.items() if yards >= 1000}
            star_games = [(uses, yards) for player in thousand for uses, yards in players[player] if uses > 0]
            row = {
                "100_yard_games": sum(yards >= 100 for _, yards in appearances),
                "150_yard_games": sum(yards >= 150 for _, yards in appearances),
                ("by_carries" if position == "RB" else "by_targets"): by_workload,
                "1000_yard_players": len(thousand),
                "1500_yard_players": sum(yards >= 1500 for yards in totals.values()),
                "1000_yard_players_games_with_a_carry_or_target": len(star_games),
                "under_40_yards_in_those_games": sum(yards < 40 for _, yards in star_games),
                "100_plus_yards_in_those_games": sum(yards >= 100 for _, yards in star_games),
            }
            previous = last_thousand.get((year - 1, position))
            if previous is not None:
                row["previous_1000_yard_players"] = len(previous)
                row["consecutive_1000_yard_players"] = len(thousand & previous)
            last_thousand[year, position] = thousand
            annual[position] = row
        if annual:
            results[year] = annual
    return results


def passing_work_by_final_margin(appearances):
    """Count each passer's own throws in complete regular seasons, including games after a trade."""
    cohorts = {}
    for games in appearances.values():
        if sum(attempts for _, attempts, _ in games) < 200:
            continue
        season_yards = sum(yards for _, _, yards in games)
        band = "4500+ passing yards" if season_yards >= 4500 else "under 4500 passing yards"
        cohort = cohorts.setdefault(band, {"passers": 0, "by_final_margin": {}})
        cohort["passers"] += 1
        for margin, attempts, yards in games:
            if margin == 0:
                result = "tie"
            else:
                outcome = "win" if margin > 0 else "loss"
                result = outcome + (" by 9+" if abs(margin) > 8 else " by 1–8")
            counts = cohort["by_final_margin"].setdefault(result, Counter())
            counts["appearances"] += 1
            counts["attempts"] += attempts
            counts["passing_yards"] += yards
            counts["40_attempt_games"] += attempts >= 40
    for cohort in cohorts.values():
        for counts in cohort["by_final_margin"].values():
            counts["mean_attempts"] = round(counts["attempts"] / counts["appearances"], 2)
    return cohorts


def record_lead_passer(volume, big_games, year, game, club, participants, box, identities):
    attempts = box.get("passAttempts", {})
    passers = [player for player in participants if attempts.get(player, 0) > 0]
    if not passers:
        return
    yards = box.get("passing", {})
    player = max(passers, key=lambda key: (attempts[key], yards.get(key, 0), int(key)))
    throws, gain = attempts[player], yards.get(player, 0)
    if throws < 30:
        band = "under 30"
    elif throws < 40:
        band = "30–39"
    elif throws < 50:
        band = "40–49"
    else:
        band = "50+"
    group = volume[year][band]
    group["team_games"] += 1
    group["attempts"] += throws
    group["passing_yards"] += gain
    group["300_yard_games"] += gain >= 300
    group["400_yard_games"] += gain >= 400
    if gain >= 400:
        big_games.append({"year": year, "week": game["week"], "fixture": game["fixture"], "club": club,
                          "player": player, "name": identities.get((year, player), (None, None))[0],
                          "attempts": throws, "passing_yards": gain})


def drafted_receiver_careers(career, weekly_years):
    """Follow a draft class through its first six complete regular seasons, including years with zero targets."""
    players = {}
    groups = defaultdict(list)
    for player, file in (career.get("draftArchive") or {}).items():
        athlete = file.get("athlete") or {}
        position = athlete.get("position")
        year, pick = file.get("collegeClassYear"), file.get("draftSlot")
        if position not in ("WR", "TE") or year is None or not pick:
            continue
        years = range(year, year + 6)
        if any(season not in weekly_years for season in years):
            continue
        rookie_to_sixth = [weekly_years[season].get(str(player), (0, 0)) for season in years]
        targets, yards = map(list, zip(*rookie_to_sixth))
        players[str(player)] = {"name": athlete.get("name"), "position_at_draft": position,
                                "draft_year": year, "pick": pick, "targets": targets, "receiving_yards": yards}
        band = "1–32" if pick <= 32 else "33–96" if pick <= 96 else "97+"
        groups[position + " picks " + band].append((targets, yards))
    bands = {}
    for band, careers in sorted(groups.items()):
        # Three targets per scheduled game in the game's 17-game regular season.
        roles = [[target >= 51 for target in targets] for targets, _ in careers]
        bands[band] = {"picks": len(careers), "targets_per_season_threshold": 51,
                       "players_at_threshold_by_year": [sum(row) for row in zip(*roles)],
                       "lost_threshold_from_year_four_to_five": sum(row[3] and not row[4] for row in roles),
                       "first_reached_threshold_after_year_two": sum(not any(row[:2]) and any(row[2:]) for row in roles),
                       "1000_yards_in_any_season": sum(max(yards) >= 1000 for _, yards in careers)}
    return {"by_position_and_pick": bands, "players": players}


def drafted_retirements(career):
    drafts = career.get("draftArchive") or {}
    result = {}
    for record in career.get("retirees") or []:
        athlete = record["athlete"]
        player = str(athlete["id"])
        draft = drafts.get(player) or {}
        first, last = draft.get("collegeClassYear"), record.get("year")
        if draft.get("draftSlot") and first is not None and last is not None and first <= last:
            result[player] = (athlete, first, last)
    return result


def completed_retired_careers(retirements, seasons, verified_years):
    """Follow identified draft picks through their filed retirement, including seasons spent out of football."""
    players = {}
    for player, (athlete, first, last) in retirements.items():
        years = range(first, last + 1)
        if any(year not in verified_years or player in verified_years[year] for year in years):
            continue
        history = [seasons.get(year, {}).get(player, {}) for year in years]
        last_snap = max((year for year, line in zip(years, history) if line.get("snaps", 0) > 0), default=None)
        totals = {key: sum(line.get(field, 0) for line in history) for key, field in STATS.items()}
        players[player] = {"name": athlete.get("name"), "position_at_retirement": athlete.get("position"),
                           "draft_year": first, "retirement_year": last, "last_recorded_snap_year": last_snap,
                           "seasons_with_recorded_snaps": sum(line.get("snaps", 0) > 0 for line in history),
                           "regular_season_totals": totals}
    return {"players": players, "verified_player_seasons": sum(p["retirement_year"] - p["draft_year"] + 1 for p in players.values())}


def drafted_workloads(career, weekly_years):
    """Follow all known drafted QBs and backs, including zero-work years, through four complete seasons."""
    players = {}
    groups = defaultdict(list)
    for player, file in (career.get("draftArchive") or {}).items():
        year, pick = file.get("collegeClassYear"), file.get("draftSlot")
        athlete = file.get("athlete") or {}
        position = athlete.get("position")
        if position not in ("QB", "RB") or not pick or year is None:
            continue
        if any(year + offset not in weekly_years for offset in range(4)):
            continue
        rows = [weekly_years[year + offset].get(str(player), (0, 0, 0, 0)) for offset in range(4)]
        is_qb = position == "QB"
        work = [row[0 if is_qb else 1] for row in rows]
        yards = [row[2 if is_qb else 3] for row in rows]
        band = "1–32" if pick <= 32 else "33–96" if pick <= 96 else "97+"
        threshold = 200 if is_qb else 150
        first = next((season for season, value in enumerate(work, 1) if value >= threshold), None)
        players[str(player)] = {"name": athlete.get("name"), "draft_year": year, "pick": pick, "position": position,
                                "attempts" if is_qb else "carries": work,
                                "passing_yards" if is_qb else "rushing_yards": yards,
                                "first_season_reaching_threshold": first}
        groups[position, band].append(work)
    bands = {}
    for (position, band), workloads in sorted(groups.items()):
        threshold = 200 if position == "QB" else 150
        bands[position + " picks " + band] = {
            "picks": len(workloads), "season_workload_threshold": threshold,
            "players_at_threshold_by_year": [sum(work[i] >= threshold for work in workloads) for i in range(4)],
            "never_reached_threshold": sum(max(work) < threshold for work in workloads),
            "four_year_workload": distribution([sum(work) for work in workloads]),
        }
    return {"by_position_and_pick": bands, "players": players}


def verified_post_rookie_players(career, seasons, weekly, position, minimum_yards):
    """Follow three complete, independently reconciled seasons, including zero-work years."""
    work_index, yard_index, work_field, yard_field = (
        (0, 2, "attempts", "passYards") if position == "QB" else (1, 3, "rushes", "rushYards"))
    covered = {year for year, lines in weekly.items() if any(row[work_index] for row in lines.values())}
    for player, file in (career.get("draftArchive") or {}).items():
        athlete = file.get("athlete") or {}
        first, pick = file.get("collegeClassYear"), file.get("draftSlot")
        if athlete.get("position") != position or not first or not pick:
            continue
        years = range(first + 3, first + 6)
        if not all(year in covered for year in years):
            continue
        boxes = [weekly[y].get(str(player), (0, 0, 0, 0)) for y in years]
        if boxes[0][yard_index] < minimum_yards:
            continue
        lines = [seasons.get(y, {}).get(str(player), {}) for y in years]
        if any((box[work_index], box[yard_index]) != (line.get(work_field, 0), line.get(yard_field, 0))
               for box, line in zip(boxes, lines)):
            continue
        identity = {"name": athlete.get("name"), "draft_year": first, "pick": pick,
                    "year_five_recorded_snaps": lines[1].get("snaps", 0)}
        yield str(player), identity, [box[work_index] for box in boxes], [box[yard_index] for box in boxes]


def productive_backs_after_year_four(career, seasons, weekly):
    """Measure fifth- and sixth-year opportunities after a 1,000-yard fourth season."""
    players = {player: {**identity, "carries_years_4_to_6": work, "rushing_yards_years_4_to_6": yards}
               for player, identity, work, yards in verified_post_rookie_players(career, seasons, weekly, "RB", 1000)}
    workloads = [p["carries_years_4_to_6"] for p in players.values()]
    return {"players": players, "eligible_backs": len(workloads),
            "no_carries_in_year_five": sum(not work[1] for work in workloads),
            "no_carries_in_either_following_season": sum(not any(work[1:]) for work in workloads),
            "year_five_carry_distribution": distribution([work[1] for work in workloads])}


def productive_quarterbacks_after_year_four(career, seasons, weekly):
    players = {player: {**identity, "attempts_years_4_to_6": work, "passing_yards_years_4_to_6": yards}
               for player, identity, work, yards in verified_post_rookie_players(career, seasons, weekly, "QB", 4000)}
    workloads = [p["attempts_years_4_to_6"] for p in players.values()]
    return {"players": players, "eligible_quarterbacks": len(workloads),
            "no_attempts_in_year_five": sum(not work[1] for work in workloads),
            "no_attempts_in_either_following_season": sum(not any(work[1:]) for work in workloads),
            "year_five_attempt_distribution": distribution([work[1] for work in workloads])}


def passer_schedule_context(year, by_defense, identities):
    """Compare regular passers with other QBs facing those defenses, weighted by their own attempts."""
    rows = defaultdict(Counter)
    for passers in by_defense.values():
        all_attempts = sum(line["attempts"] for line in passers.values())
        all_yards = sum(line["yards"] for line in passers.values())
        for player, line in passers.items():
            row = rows[player]
            row["attempts"] += line["attempts"]
            row["yards"] += line["yards"]
            others = all_attempts - line["attempts"]
            if others:
                other_rate = (all_yards - line["yards"]) / others
                row["expected_yards"] += line["attempts"] * other_rate
                row["matched_attempts"] += line["attempts"]
    result = {}
    for player, row in rows.items():
        attempts = row["attempts"]
        if attempts < 200:
            continue
        rate = row["yards"] / attempts
        complete = row["matched_attempts"] == attempts
        reference = row["expected_yards"] / attempts if complete else None
        result[player] = {"name": identities.get((year, player), (None, None))[0], "attempts": attempts,
                          "yards": row["yards"], "yards_per_attempt": round(rate, 2),
                          "attempts_with_opponent_comparison": row["matched_attempts"],
                          "other_passers_yards_per_attempt": round(reference, 2) if complete else None,
                          "yards_per_attempt_above_opponents_average": round(rate - reference, 2) if complete else None}
    return result


def passer_year_changes(weekly_years, identities):
    """Find the largest passing-yard gain and loss among returning regular passers each year."""
    seasons = {}
    for year, current in sorted(weekly_years.items()):
        if year - 1 not in weekly_years:
            continue
        previous = weekly_years[year - 1]
        changes = []
        for player in sorted(current.keys() & previous.keys()):
            old_attempts, _, old_yards, _ = previous[player]
            attempts, _, yards, _ = current[player]
            if min(old_attempts, attempts) < 200:
                continue
            old_rate, rate = old_yards / old_attempts, yards / attempts
            difference = yards - old_yards
            # Price the change in attempts at the previous year's yards per attempt.
            # The remaining yards reflect the efficiency change across this year's attempts.
            volume_yards = round((attempts - old_attempts) * old_rate, 1)
            changes.append({
                "player": player, "name": identities.get((year, player), (None, None))[0],
                "previous": {"attempts": old_attempts, "yards": old_yards, "yards_per_attempt": round(old_rate, 2)},
                "current": {"attempts": attempts, "yards": yards, "yards_per_attempt": round(rate, 2)},
                "yard_change": difference, "yards_from_attempt_change_at_previous_rate": volume_yards,
                "yards_from_rate_change_at_current_attempts": round(difference - volume_yards, 1),
            })
        gains = (row for row in changes if row["yard_change"] > 0)
        losses = (row for row in changes if row["yard_change"] < 0)
        seasons[year] = {
            "passers_with_200_attempts_in_both_seasons": len(changes),
            "largest_gain": max(gains, key=lambda row: row["yard_change"], default=None),
            "largest_loss": min(losses, key=lambda row: row["yard_change"], default=None),
        }
    return seasons


def high_passing_seasons(weekly_years, identities):
    """Separate passing volume from efficiency in complete seasons and follow repeated 5,000-yard years."""
    by_year = {}
    runs = defaultdict(list)
    for year, totals in sorted(weekly_years.items()):
        above_4500 = 0
        above_5000 = []
        for player, (attempts, _, yards, _) in totals.items():
            if yards >= 4500:
                above_4500 += 1
            if yards < 5000:
                continue
            above_5000.append({"player": player, "name": identities.get((year, player), (None, None))[0],
                               "passing_yards": yards, "attempts": attempts,
                               "yards_per_attempt": round(yards / attempts, 2) if attempts else None})
            if not runs[player] or runs[player][-1][-1] != year - 1:
                runs[player].append([])
            runs[player][-1].append(year)
        by_year[year] = {"players_with_4500_yards": above_4500,
                         "five_thousand_yard_passers": sorted(above_5000, key=lambda row: (-row["passing_yards"], row["player"]))}
    streaks = [{"player": player, "name": identities.get((years[-1], player), (None, None))[0], "years": years}
               for player, sequences in sorted(runs.items()) for years in sequences if len(years) >= 2]
    return {"by_year": by_year, "consecutive_five_thousand_yard_seasons": streaks}


def defensive_sack_seasons(seasons, completed):
    rows = {}
    for year in sorted(completed):
        lines = seasons.get(year, {})
        if not lines:
            continue
        sacks = [line.get("defensiveSacks", 0) for line in lines.values()]
        rows[year] = {"total_credited": sum(sacks), "leader": max(sacks),
                      "players_with_10_plus": sum(n >= 10 for n in sacks),
                      "players_with_15_plus": sum(n >= 15 for n in sacks),
                      "players_with_20_plus": sum(n >= 20 for n in sacks)}
    return rows


def season_sack_leaders(year, lines, identities):
    high = max((line.get("defensiveSacks", 0) for line in lines.values()), default=0)
    if high <= 0:
        return {}
    leaders = {}
    for player, line in sorted(lines.items()):
        if line.get("defensiveSacks", 0) == high:
            name, position = identities.get((year, player), (None, None))
            leaders[player] = {"name": name, "position": position, "sacks": high,
                               "pressures": line.get("pressures"), "named_rushes": (line.get("film") or {}).get("rushOpportunities"),
                               "game_log": []}
    return leaders


def leading_pass_rushers(seasons, completed):
    totals = Counter()
    for year in completed:
        for player, line in seasons.get(year, {}).items():
            if line.get("defensiveSacks", 0) > 0:
                totals[player] += line["defensiveSacks"]
    ordered = sorted(totals, key=lambda player: (-totals[player], player))
    if len(ordered) <= 5:
        return ordered
    return [player for player in ordered if totals[player] >= totals[ordered[4]]]


def record_rusher_games(records, leaders, participants, sacks):
    active = leaders & participants
    if not active:
        return
    team_sacks = sum(sacks.get(player, 0) for player in participants)
    for player in active:
        own = sacks.get(player, 0)
        row = records[player]
        row["games_with_snaps"] += 1
        row["credited_sacks"] += own
        row["club_sacks_in_games_played"] += team_sacks
        row["games_without_a_sack"] += own == 0
        row["games_with_two_or_more_sacks"] += own >= 2
        row["most_sacks_in_one_game"] = max(row["most_sacks_in_one_game"], own)


def pass_rusher_careers(leaders, seasons, completed, game_years, identities):
    report = []
    for player in leaders:
        years = []
        career_games = Counter()
        for year in sorted(completed):
            line = seasons.get(year, {}).get(player)
            if line is None:
                continue
            film = line.get("film") or {}
            sacks, pressures = line.get("defensiveSacks", 0), line.get("pressures", 0)
            duels = film.get("rushOpportunities")
            recorded = (film.get("rushPressureSample") or {}).get("rushes")
            joined = (film.get("rushPressureSample") or {}).get("joined", 0)
            all_duels_charted = duels is not None and duels > 0 and recorded == duels
            row = {"year": year, "sacks": sacks, "pressures": pressures, "named_rushes": duels,
                   "rushes_charted_for_additional_pressure": recorded,
                   "additional_pressures": joined if recorded is not None else None,
                   "sacks_per_100_recorded_pressures": round(100 * sacks / pressures, 1) if all_duels_charted and pressures else None}
            games = game_years.get(year, {}).get(player)
            row["game_books"] = dict(games) if games else None
            if games:
                for field, value in games.items():
                    if field == "most_sacks_in_one_game":
                        career_games[field] = max(career_games[field], value)
                    else:
                        career_games[field] += value
            years.append(row)
        identity = next((identities[year, player] for year in sorted(completed, reverse=True)
                         if (year, player) in identities), (None, None))
        denominator = career_games["club_sacks_in_games_played"]
        report.append({"id": player, "name": identity[0], "position": identity[1], "seasons": years,
                       "credited_sacks": sum(row["sacks"] for row in years),
                       "game_books_in_fully_archived_seasons": dict(career_games),
                       "share_of_club_sacks_in_games_played": round(career_games["credited_sacks"] / denominator, 4) if denominator else None})
    return report


def season_profiles(career, seasons, completed):
    """Keep production by opportunity and position, including low-output regulars."""
    positions = {(row["year"], str(player)): row["position"]
                 for player, history in career.get("playerHistory", {}).items()
                 for row in history if row.get("position")}
    cohorts = defaultdict(lambda: defaultdict(list))
    rates = {}
    quarterback_lines = []
    for year in sorted(completed):
        lines = seasons.get(year, {})
        totals = Counter()
        targets = Counter()
        rushing = Counter()
        for player, line in lines.items():
            pos = positions.get((year, player), "Unknown")
            for field in ("attempts", "completions", "passYards", "passTD", "interceptions", "sacksTaken"):
                totals[field] += line.get(field, 0)
            targets[pos] += line.get("targets", 0)
            rushing[pos] += line.get("rushes", 0)
            if pos == "QB" and line.get("attempts", 0) + line.get("sacksTaken", 0) >= 200:
                group = cohorts["QB, 200+ attempts and sacks combined"]
                for field in ("passYards", "passTD", "interceptions", "sacksTaken", "rushYards"):
                    group[field].append(line.get(field, 0))
            usage = line.get("rushUsage")
            if pos == "QB" and usage is not None:
                # Swift stores enum-keyed dictionaries as alternating keys and values.
                runs = usage.get("runs", [])
                scrambled = dict(zip(runs[::2], runs[1::2])).get("Scrambles", {})
                carries = scrambled.get("carries", 0)
                sacks = line.get("sacksTaken", 0)
                dropbacks = line.get("attempts", 0) - (line.get("spikes") or 0) + sacks + carries
                if dropbacks >= 250:
                    quarterback_lines.append((dropbacks, sacks, carries, scrambled.get("yards", 0)))
            if pos in ("RB", "TE", "WR") and line.get("targets", 0) >= 60:
                group = cohorts[pos + ", 60+ targets"]
                for field in ("targets", "catches", "receivingYards", "receivingTD"):
                    group[field].append(line.get(field, 0))
            if pos == "WR" and line.get("targets", 0) >= 140:
                group = cohorts["WR, 140+ targets"]
                group["catch_pct"].append(round(100 * line.get("catches", 0) / line["targets"], 2))
                film = line.get("film") or {}
                if film.get("firstReads", 0) > 0 and "wonWindow" in film:
                    group["first_read_open_pct"].append(round(100 * film["wonWindow"] / film["firstReads"], 2))
                depth = film.get("receivingDepth") or {}
                if depth.get("targets", 0) > 0:
                    group["targets_20_plus_air_yards_pct"].append(round(100 * depth["deepTargets"] / depth["targets"], 2))
            if pos == "RB" and line.get("rushes", 0) >= 100:
                group = cohorts["RB, 100+ carries"]
                for field in ("rushes", "rushYards", "rushTD"):
                    group[field].append(line.get(field, 0))
            protection = (line.get("film") or {}).get("sackProtection") or {}
            sets = protection.get("sets", 0)
            if pos in ("OT", "OG", "C") and sets >= 100:
                group = cohorts[pos + ", 100+ charted pass blocks"]
                sacks = protection["sacksAllowed"]
                group["charted_pass_blocks"].append(sets)
                group["sacks_allowed"].append(sacks)
                group["sacks_per_100_charted_blocks"].append(round(100 * sacks / sets, 2))
        attempts = totals["attempts"]
        if attempts:
            rates[year] = {
                "attempts": attempts,
                "completion_pct": round(100 * totals["completions"] / attempts, 2),
                "yards_per_attempt": round(totals["passYards"] / attempts, 2),
                "passing_td_pct": round(100 * totals["passTD"] / attempts, 2),
                "interception_pct": round(100 * totals["interceptions"] / attempts, 2),
                "sack_pct_of_attempts_plus_sacks": round(100 * totals["sacksTaken"] / (attempts + totals["sacksTaken"]), 2),
                "targets_by_position": {k: v for k, v in targets.items() if v},
                "carries_by_position": {k: v for k, v in rushing.items() if v},
            }
    profiles = {group: {stat: distribution(values) for stat, values in stats.items()}
                for group, stats in cohorts.items()}
    return rates, profiles, scramble_profiles(quarterback_lines)


def scramble_profiles(lines):
    """Compare heavily used quarterbacks by how often they left the pocket on a called pass."""
    ordered = sorted(lines, key=lambda row: row[2] / row[0])
    cut = len(ordered) // 4
    if not cut:
        return {}
    report = {}
    for label, group in (("least often", ordered[:cut]), ("middle half", ordered[cut:-cut]), ("most often", ordered[-cut:])):
        dropbacks, sacks, carries, yards = map(sum, zip(*group))
        report[label] = {"player_seasons": len(group), "dropbacks": dropbacks,
                         "sack_pct": round(100 * sacks / dropbacks, 2),
                         "scramble_pct": round(100 * carries / dropbacks, 2),
                         "yards_per_scramble": round(yards / carries, 2) if carries else None}
    return report


def running_back_age_report(career, seasons, completed):
    # The engine advances ages at retention. A retiree's stored age is the age reached that offseason.
    market = career.get("market") or {}
    offseason = market.get("phase") in ("Retention", "Free agency", "Draft", "Training camp")
    personnel_year = career["year"] + int(offseason)
    reserves = market.get("reserves") or {}
    active = [p for club in career.get("clubs", []) for p in club["players"]]
    active.extend(market.get("freeAgents", []))
    for list_name in ("injured", "practice"):
        for players in (reserves.get(list_name) or {}).values():
            active.extend(players)
    active.extend(w["athlete"] for w in reserves.get("waivers", []))
    birth_year = {str(p["id"]): personnel_year - p["age"] for p in active if "age" in p}
    for retired in career.get("retirees") or []:
        player = retired["athlete"]
        birth_year[str(player["id"])] = retired["year"] + 1 - player["age"]

    identities = {(row["year"], str(player)): row for player, history in career.get("playerHistory", {}).items()
                  for row in history if row.get("position") == "RB"}
    result = {}
    veteran_seasons = []
    for year in sorted(completed):
        groups = defaultdict(Counter)
        for player, line in seasons.get(year, {}).items():
            row = identities.get((year, player))
            carries = line.get("rushes", 0)
            if row is None or not carries:
                continue
            age = year - birth_year[player] if player in birth_year else None
            if age is None:
                band = "Age unavailable"
            elif age <= 25:
                band = "25 and younger"
            elif age <= 29:
                band = "26–29"
            elif age <= 32:
                band = "30–32"
            else:
                band = "33 and older"
            stats = groups[band]
            yards = line.get("rushYards", 0)
            stats["backs_with_carries"] += 1
            stats["carries"] += carries
            stats["rushing_yards"] += yards
            stats["1000_yard_seasons"] += int(yards >= 1000)
            if age is not None and age >= 33 and yards >= 1000:
                veteran_seasons.append({"year": year, "player_id": player, "name": row.get("name"),
                                        "age": age, "carries": carries, "rushing_yards": yards})
        total = sum(group["carries"] for group in groups.values())
        for group in groups.values():
            group["share_of_rb_carries_pct"] = round(100 * group["carries"] / total, 2)
            group["yards_per_carry"] = round(group["rushing_yards"] / group["carries"], 2)
        if groups:
            result[year] = {"rb_carries": total, "age_bands": dict(groups)}
    veteran_seasons.sort(key=lambda row: (row["year"], -row["rushing_yards"], row["player_id"]))
    return {"seasons": result, "1000_yard_seasons_at_33_or_older": veteran_seasons}


def offensive_return_workloads(seasons, completed, identities):
    """Follow offensive touches alongside kickoff and punt returns for the same player-season."""
    report = {}
    for year in sorted(completed):
        lines = seasons.get(year, {})
        charted_year = any(line.get("returnBreakdown") is not None for line in lines.values())
        heavy_rushers, dual_roles = [], []
        for player, line in lines.items():
            carries, catches = line.get("rushes", 0), line.get("catches", 0)
            if not (carries or catches):
                continue
            splits = line.get("returnBreakdown") or {}
            kickoffs, punts = splits.get("kickoffs", {}), splits.get("punts", {})
            charted = sum(part.get("attempts", 0) for part in splits.values())
            unknown = max(0, (line.get("returns") or 0) - charted)
            kr, pr = kickoffs.get("attempts", 0), punts.get("attempts", 0)
            known_roles = bool(splits) or (charted_year and unknown == 0)
            if carries < 300 and not (kr or pr):
                continue
            name, position = identities.get((year, player), (None, None))
            row = {"player_id": player, "name": name, "position": position, "carries": carries, "catches": catches,
                   "scrimmage_touches": carries + catches, "unclassified_returns": unknown,
                   "charted_kickoff_returns": kr if known_roles else None,
                   "charted_punt_returns": pr if known_roles else None,
                   "charted_kickoff_yards": kickoffs.get("yards", 0) if known_roles else None,
                   "charted_punt_yards": punts.get("yards", 0) if known_roles else None}
            if carries >= 300:
                heavy_rushers.append(row)
            if kr or pr:
                dual_roles.append(row)
        heavy_rushers.sort(key=lambda row: (-row["carries"], row["player_id"]))
        dual_roles.sort(key=lambda row: (-row["scrimmage_touches"],
                                        -row["charted_kickoff_returns"] - row["charted_punt_returns"], row["player_id"]))
        report[year] = {"has_charted_returns": charted_year, "300_carry_players": heavy_rushers,
                        "busiest_offensive_players_with_charted_returns": dual_roles[:5]}
    return report


def team_sack_history(seasons):
    """Track offensive sacks taken, including sacks without an individual blocker charge."""
    changes = []
    for (year, club), count in seasons.items():
        if (year - 1, club) in seasons:
            previous = seasons[year - 1, club]
            changes.append({"club": club, "year": year, "previous_sacks": previous, "sacks": count,
                            "change": count - previous})
    changes.sort(key=lambda row: (-abs(row["change"]), row["club"], row["year"]))
    return {"stat": "sacks_taken", "sacks_per_team_season": distribution(seasons.values()),
            "consecutive_team_seasons": len(changes), "largest_year_to_year_changes": changes[:5]}


def club_sack_leaders(games, names):
    """Keep the opponents, passing volume and credited blockers behind both kinds of season leader."""
    totals = {club: {stat: sum(game[stat] for game in log)
                     for stat in ("sacks_made", "sacks_taken", "pass_attempts", "opponent_attempts")}
              for club, log in games.items()}
    result = {}
    for stat in ("sacks_made", "sacks_taken"):
        high = max((row[stat] for row in totals.values()), default=0)
        leaders = []
        for club, row in sorted(totals.items()):
            if not high or row[stat] != high:
                continue
            attempts = row["opponent_attempts" if stat == "sacks_made" else "pass_attempts"]
            leaders.append({"club": club, "name": names.get(club), **row,
                            "sack_pct": round(100 * high / (attempts + high), 2),
                            "games": sorted(games[club], key=lambda game: (game["week"], game["fixture"]))})
        result[stat] = leaders
    return result


def field_goal_block_problem(play):
    """A blocked field goal names a rusher and protector on the field and settles its loose ball once."""
    block = play.get("fieldGoalBlock")
    if block is None:
        return None
    team = play["offenseID"]
    if play["kind"] != "missedKick":
        return "a blocked field goal is filed as a make"
    if block["blockerID"] not in play.get("defensiveUnit", []):
        return "the blocker was not on the rush unit"
    if block["protectorID"] not in play.get("offensiveUnit", []):
        return "the beaten protector was not on the kick unit"
    recoverer, returned = block.get("recovererID"), block.get("returnYards", 0)
    defense_scored = play.get("scoringTeam") is not None and play["scoringTeam"] != team and play.get("points", 0) >= 6
    if block["crossedLine"]:
        if recoverer is not None or returned:
            return "a kick that fell past the line was recovered and returned"
        return "a kick that fell past the line scored" if play.get("points") else None
    unit = play.get("offensiveUnit", []) if block["recoveringClubID"] == team else play.get("defensiveUnit", [])
    if recoverer not in unit:
        return "the recoverer was not on his club's unit"
    if returned and block["recoveringClubID"] == team:
        return "the kicking team returned its own blocked kick"
    if not 0 <= returned <= block["looseSpot"]:
        return "the return ran past the goal line"
    if defense_scored != (returned == block["looseSpot"]):
        return "the return and the touchdown disagree"
    if play.get("points") and not defense_scored:
        return "the kicking team scored on a blocked kick"
    return None


def scoring_credits(play, club_field):
    """A touchdown and a return on its try can award points to opposing clubs."""
    if play.get(club_field) is not None and play["points"]:
        yield play[club_field], play["points"]
    if returned := play.get("defensiveTryReturn"):
        yield returned["clubID"], 2


def archived_quarter_scores(summary):
    scoreboard = Counter()
    for play in summary["plays"]:
        for club, points in scoring_credits(play, "clubID"):
            scoreboard[club, play["quarter"]] += points
    return scoreboard


def audit(career):
    errors = Counter()
    examples = {}

    def check(category, actual, expected, location):
        if actual != expected:
            errors[category] += 1
            examples.setdefault(category, {"at": location, "game_records": actual, "official_line": expected})

    seasons = gather_seasons(career)
    completed = {row["year"] for row in career["history"]}
    current = career["year"]
    team_games = defaultdict(list)
    single_game_highs = defaultdict(list)
    season_highs = defaultdict(list)
    career_totals = defaultdict(Counter)
    receiver_seasons = {}
    sack_leader_seasons = {}
    identities = {(row["year"], str(player)): (row.get("name"), row.get("position"))
                  for player, rows in career.get("playerHistory", {}).items() for row in rows}
    rusher_leaders = leading_pass_rushers(seasons, completed)
    rusher_ids = set(rusher_leaders)
    rusher_game_years = {}
    sack_positions = Counter()
    coverage = Counter()
    team_sack_totals = {}
    team_sack_leaders = {}
    club_names = {club["id"]: club.get("name") for club in career.get("clubs", []) if "id" in club}
    weekly_workloads = {}
    weekly_receiving = {}
    retirements = drafted_retirements(career)
    retirement_checks = {}
    passer_opponents = {}
    passer_work_by_result = {}
    position_game_years = {}
    passer_volume = defaultdict(lambda: defaultdict(Counter))
    big_passing_games = []
    regular_fixtures = {row["id"]: row for row in career["schedule"] if 1 <= row["week"] <= 18}
    for year, lines in sorted(seasons.items()):
        for player, line in lines.items():
            film = line.get("film") or {}
            reads = film.get("quarterbackReads")
            if reads is not None:
                for read in ("deep", "short"):
                    pressures = reads[read + "Pressures"]
                    check("pressures within " + read + " reads", 0 <= pressures <= reads[read], True, [year, player])
                check("charted QB attempts within official attempts", 0 <= reads["attempts"] <= line.get("attempts", 0),
                      True, [year, player])
                check("charted QB attempts within reads", reads["attempts"] <= reads["deep"] + reads["short"],
                      True, [year, player])
            for stat in LEADERS:
                career_totals[player][stat] += line.get(STATS[stat], 0)
        if year in completed:
            for stat in LEADERS:
                season_highs[stat].append(max((line.get(STATS[stat], 0) for line in lines.values()), default=0))
        games = season_games(career, year)
        yearly_rushers = season_sack_leaders(year, lines, identities) if year in completed else {}
        if yearly_rushers:
            sack_leader_seasons[year] = yearly_rushers
        leaders = receiving_leaders(lines) if year in completed else {}
        if leaders:
            receiver_seasons[year] = leaders
        for player, row in leaders.items():
            row["name"], row["position"] = identities.get((year, player), (None, None))
        receiver_games = defaultdict(list)
        club_attempts = Counter()
        passing_by_defense = defaultdict(lambda: defaultdict(Counter))
        passer_appearances = defaultdict(list)
        position_games = defaultdict(lambda: defaultdict(list))
        player_targets = defaultdict(Counter)
        by_player = defaultdict(Counter)
        club_sack_games = defaultdict(list)
        rusher_games = defaultdict(Counter)
        seen = set()
        for game in games:
            key = (year, game["fixture"])
            if key in seen or not 1 <= game["week"] <= 18:
                errors["duplicate or non-regular fixture"] += 1
                continue
            seen.add(key)
            where = list(key)
            box = game_log_counts(game)
            for defender, units in box.pop("halfSackUnits", {}).items():
                box.setdefault("sacks", {})[defender] = units / 2
            sets = box.get("chartedPassBlocks", {})
            for player, snaps in box.get("linePassSnaps", {}).items():
                by_player[str(player)]["linePassSnaps"] += snaps
            sacks = box.get("sacksAllowed", {})
            for player in sets.keys() | sacks.keys():
                count = sets.get(player, 0)
                allowed = sacks.get(player, 0)
                check("game sacks allowed within charted blocks", 0 <= allowed <= count, True, where + [player])
                by_player[str(player)]["chartedPassBlocks"] += count
                by_player[str(player)]["sacksAllowed"] += allowed
            for player, value in box.get("passesDefended", {}).items():
                by_player[str(player)]["passesDefended"] += value
            for stat in STATS:
                counts = box.get(stat, {})
                for player, value in counts.items():
                    by_player[str(player)][stat] += value
                if stat in LEADERS:
                    single_game_highs[stat].append(max(counts.values(), default=0))
            sides = [set(map(str, game[side + "Players"])) for side in ["home", "away"]]
            check("player on both teams", len(sides[0] & sides[1]), 0, where)
            for index, (side, players) in enumerate(zip(["home", "away"], sides)):
                def total(stat):
                    return sum(value for player, value in box.get(stat, {}).items() if str(player) in players)
                points = game[side + "Points"]
                team_games["points"].append(points)
                attempts = total("passAttempts")
                team_games["pass_attempts"].append(attempts)
                club = game[side]
                other_side = "away" if side == "home" else "home"
                opponent = game[other_side]
                opponents = sides[1 - index]
                if year in completed:
                    margin = points - game[other_side + "Points"]
                    record_yardage_opportunities(position_games, players, box, year, identities)
                    for player in players.intersection(box.get("passAttempts", {})):
                        throws = box["passAttempts"][player]
                        yards = box.get("passing", {}).get(player, 0)
                        line = passing_by_defense[opponent][player]
                        line["attempts"] += throws
                        line["yards"] += yards
                        if throws > 0:
                            passer_appearances[player].append((margin, throws, yards))
                    log = {"week": game["week"], "fixture": game["fixture"], "opponent": opponent,
                           "pass_attempts": attempts, "sacks_made": total("sacks"),
                           "opponent_attempts": sum(box.get("passAttempts", {}).get(p, 0) for p in opponents),
                           "sacks_taken": sum(box.get("sacks", {}).get(p, 0) for p in opponents)}
                    if players.intersection(box.get("chartedPassBlocks", {})):
                        log["blocker_sacks_charged"] = {p: n for p, n in box.get("sacksAllowed", {}).items()
                                                        if p in players and n}
                    club_sack_games[club].append(log)
                record_lead_passer(passer_volume, big_passing_games, year, game, club, players, box, identities)
                if year in completed:
                    record_rusher_games(rusher_games, rusher_ids, players, box.get("sacks", {}))
                for player in yearly_rushers.keys() & players:
                    yearly_rushers[player]["game_log"].append({
                        "week": game["week"], "fixture": game["fixture"], "club": club, "opponent": opponent,
                        "sacks": box.get("sacks", {}).get(player, 0), "club_sacks": total("sacks"),
                    })
                club_attempts[club] += attempts
                for player in leaders.keys() & players:
                    targets = box.get("targets", {}).get(player, 0)
                    receiver_games[player].append({
                        "week": game["week"], "fixture": game["fixture"], "club": club,
                        "opponent": game["away"] if side == "home" else game["home"],
                        "targets": targets, "catches": box.get("catches", {}).get(player, 0),
                        "yards": box.get("receiving", {}).get(player, 0), "club_attempts": attempts,
                    })
                    player_targets[player][club] += targets
                team_games["carries"].append(total("carries"))
                team_games["defensive_sacks"].append(total("sacks"))
                check("pass yards / receiving yards", total("passing"), total("receiving"), where + [side])
                check("completions / receptions", total("completions"), total("catches"), where + [side])
                if year == current and game["fixture"] in regular_fixtures:
                    check("saved score / schedule", points, regular_fixtures[game["fixture"]].get(side + "Score"), where + [side])
            coverage["league_games"] += 1
        for row in yearly_rushers.values():
            row["game_log"].sort(key=lambda entry: (entry["week"], entry["fixture"]))
        expected = 272 if year in completed else sum(row.get("homeScore") is not None for row in regular_fixtures.values())
        if len(seen) != expected or not expected:
            coverage["seasons_without_complete_weekly_records"] += 1
            continue
        coverage["seasons_with_all_weekly_records"] += 1
        if year in completed:
            # A duplicate or stripped game log cannot establish a zero-work season.
            if len(games) == len(seen) and any(row["passAttempts"] for row in by_player.values()):
                retirement_checks[year] = {
                    player for player, (_, first, last) in retirements.items() if first <= year <= last
                    and any(by_player.get(player, {}).get(key, 0) != lines.get(player, {}).get(field, 0)
                            for key, field in STATS.items())
                }
            rusher_game_years[year] = rusher_games
            position_game_years[year] = position_games
            passer_opponents[year] = passer_schedule_context(year, passing_by_defense, identities)
            passer_work_by_result[year] = passing_work_by_final_margin(passer_appearances)
            team_sack_totals.update({(year, club): sum(game["sacks_taken"] for game in log)
                                     for club, log in club_sack_games.items()})
            team_sack_leaders[year] = club_sack_leaders(club_sack_games, club_names)
            weekly_workloads[year] = {player: (row["passAttempts"], row["carries"], row["passing"], row["rushing"])
                                      for player, row in by_player.items() if row["passAttempts"] or row["carries"]}
            target_lines = {player: (row["targets"], row["receiving"]) for player, row in by_player.items()
                            if row["targets"] or row["receiving"]}
            season_target_lines = {player: (line.get("targets", 0), line.get("receivingYards", 0))
                                   for player, line in lines.items() if line.get("targets") or line.get("receivingYards")}
            if target_lines and target_lines == season_target_lines:
                weekly_receiving[year] = target_lines
            for player, row in leaders.items():
                log = sorted(receiver_games[player], key=lambda game: (game["week"], game["fixture"]))
                row["game_log"] = log
                row["highest_game_yards"] = max((game["yards"] for game in log), default=None)
                row["games_with_100_yards"] = sum(game["yards"] >= 100 for game in log)
                row["games_with_10_catches"] = sum(game["catches"] >= 10 for game in log)
                row["by_club"] = {club: {"targets": targets, "full_season_team_attempts": club_attempts[club],
                                         "pct_of_team_attempts": round(100 * targets / club_attempts[club], 1)
                                         if club_attempts[club] else None}
                                  for club, targets in player_targets[player].items()}
        for player in lines.keys() | by_player.keys():
            line = lines.get(player, {})
            for stat, field in STATS.items():
                check("weekly / season " + stat, by_player[player][stat], line.get(field, 0), [year, player])
            check("weekly / season passesDefended", by_player[player]["passesDefended"],
                  line.get("passBreakups", 0) + line.get("interceptionsMade", 0), [year, player])
            sample = (line.get("film") or {}).get("sackProtection") or {}
            check("weekly / season offensive-line pass snaps", by_player[player]["linePassSnaps"],
                  line.get("linePassSnaps", 0), [year, player])
            for weekly, seasonal in (("chartedPassBlocks", "sets"), ("sacksAllowed", "sacksAllowed")):
                check("weekly / season " + weekly, by_player[player][weekly], sample.get(seasonal, 0), [year, player])

    for history in career.get("playerHistory", {}).values():
        for row in history:
            if row["year"] in completed:
                sack_positions[row.get("position", "Unknown")] += row["line"].get("defensiveSacks", 0)

    quarters = defaultdict(list)
    for game in career.get("filmArchive", []):
        if not 1 <= game["week"] <= 18 or "scoringSummary" not in game:
            continue
        scoreboard = archived_quarter_scores(game["scoringSummary"])
        for side in ["home", "away"]:
            team = game[side]
            for period in range(1, 5):
                quarters[period].append(scoreboard[team, period])
            total = sum(points for (club, period), points in scoreboard.items() if club == team)
            check("scoring plays / final score", total, game[side + "Points"], [game["year"], game["fixture"], side])
        coverage["featured_games_with_scoring_sequence"] += 1

    rates, cohorts, scrambling = season_profiles(career, seasons, completed)
    return {
        "completed_seasons": len(completed), "coverage": dict(coverage),
        "team_game": {k: distribution(v) for k, v in team_games.items()},
        "running_back_usage_by_age": running_back_age_report(career, seasons, completed),
        "offensive_and_return_workloads": offensive_return_workloads(seasons, completed, identities),
        "points_per_team_by_quarter_featured_games": {k: distribution(v) for k, v in quarters.items()},
        "single_game_individual_leader": {k: distribution(v) for k, v in single_game_highs.items()},
        "regular_season_leader": {k: distribution(v) for k, v in season_highs.items()},
        "receiving_leaders_and_2000_yard_seasons": receiver_seasons,
        "completed_season_passing_and_usage": rates, "individual_player_seasons_by_opportunity": cohorts,
        "quarterbacks_by_scramble_frequency_250_dropbacks": scrambling,
        "quarterback_read_history_200_attempts": quarterback_read_history(seasons, completed, identities),
        "quarterback_pressure_by_experience_200_attempts": quarterback_pressure_by_experience(career, seasons, completed, identities),
        "individual_sack_totals_by_year": defensive_sack_seasons(seasons, completed),
        "sack_leaders_by_season": sack_leader_seasons,
        "leading_pass_rushers_in_completed_seasons": pass_rusher_careers(rusher_leaders, seasons, completed, rusher_game_years, identities),
        "first_four_seasons_of_drafted_quarterbacks_and_backs": drafted_workloads(career, weekly_workloads),
        "running_backs_after_a_1000_yard_fourth_season": productive_backs_after_year_four(career, seasons, weekly_workloads),
        "quarterbacks_after_a_4000_yard_fourth_season": productive_quarterbacks_after_year_four(career, seasons, weekly_workloads),
        "first_six_seasons_of_drafted_receivers": drafted_receiver_careers(career, weekly_receiving),
        "drafted_players_through_filed_retirement": completed_retired_careers(retirements, seasons, retirement_checks),
        "high_passing_seasons": high_passing_seasons(weekly_workloads, identities),
        "passer_work_by_final_margin_200_attempts": passer_work_by_result,
        "rushing_and_receiving_yardage_by_position": yardage_by_position(position_game_years),
        "returning_passer_year_changes": passer_year_changes(weekly_workloads, identities),
        "regular_passers_against_their_opponents": passer_opponents,
        "lead_passer_games_by_official_attempts": dict(passer_volume),
        "lead_passer_400_yard_games": big_passing_games,
        "team_sack_history": team_sack_history(team_sack_totals),
        "team_sack_leaders_by_season": team_sack_leaders,
        "career_highs_in_observed_seasons": {stat: max((line[stat] for line in career_totals.values()), default=0) for stat in LEADERS},
        "season_lines_of_career_leaders": career_leader_seasons(career, seasons, career_totals),
        "credited_regular_season_sacks_by_position": {k: v for k, v in sack_positions.items() if v},
        "accounting_errors": dict(errors), "first_error_examples": examples,
    }


def rushing_call(play):
    kind = play["kind"]
    if kind == "scramble":
        return "Scrambles"
    if kind == "kneel":
        return "Kneels"
    if kind in ("run", "fumble"):
        if play.get("sneak") is not None:
            return "QB sneaks"
        if play.get("readOption") is not None:
            return "Designed keeps" if play["readOption"]["kept"] else "Option handoffs"
        return "Other handoffs" if play.get("chartedHandoff") else "Uncharted carries"
    return None


def rushing_gain_report(carries):
    """Report gains and the room available at the snap from featured-game film."""
    report = {}
    for call, samples in sorted(carries.items()):
        gains = [yards for yards, room in samples]
        row = distribution(gains)
        row["yards_per_carry"] = round(sum(gains) / len(gains), 2)
        row["no_gain_or_loss"] = sum(yards <= 0 for yards in gains)
        for depth in (10, 20):
            row[f"gains_{depth}_plus"] = sum(yards >= depth for yards in gains)
            row[f"carries_with_{depth}_yards_available"] = sum(room >= depth for _, room in samples)
        report[call] = row
    return report


def record_conversion_downs(ledger, game):
    """Keep conversion opportunities, target depth, and fourth-down decisions in their original situations."""
    scores = Counter()
    for play in game["events"]:
        kind = play["kind"]
        team = play["offenseID"]
        other = game["awayID"] if team == game["homeID"] else game["homeID"]
        margin = scores[team] - scores[other]
        for club, points in scoring_credits(play, "scoringTeam"):
            scores[club] += points
        down, distance = play.get("down"), play.get("toGo")
        if down not in (3, 4) or distance is None or play.get("spike"):
            continue
        if kind in ("offensivePenalty", "defensivePenalty", "kneel", "kickoff"):
            continue
        band = "1–2" if distance <= 2 else "3–6" if distance <= 6 else "7–10" if distance <= 10 else "11+"
        converted = play.get("firstDown", False) or (play.get("scoringTeam") == team and play.get("points", 0) >= 6)
        kicks = ("punt", "fieldGoal", "missedKick")
        if down == 4:
            spot = play["spot"]
            area = "Own 1–39" if spot < 40 else "Own 40 to opponent 35" if spot <= 65 else "Opponent 34 or closer"
            phase = "Q1–3 within 10" if play["quarter"] <= 3 and abs(margin) <= 10 else "Other"
            row = ledger["fourth_down"].setdefault(phase, {}).setdefault(area, {}).setdefault(band, Counter())
            if kind == "punt":
                row["punts"] += 1
            elif kind in kicks:
                row["field_goal_attempts"] += 1
            else:
                row["attempted_conversions"] += 1
                row["converted"] += int(converted)
        elif kind not in kicks:
            row = ledger["third_down"].setdefault(band, Counter())
            row["plays"] += 1
            row["converted"] += int(converted)
            if kind in ("completion", "incompletion", "interception") and play.get("targetID") is not None:
                air = (play.get("pass") or {}).get("targetAirYards")
                if air is None:
                    row["targets_without_depth"] += 1
                else:
                    row["targets_with_depth"] += 1
                    row["targets_at_sticks_or_beyond"] += int(air >= distance)
                    row["converted_on_target_short_of_sticks"] += int(converted and air < distance)


def late_game_possessions(game):
    """Follow one-score fourth-quarter possessions from the first snap at or below 2:00."""
    scores = Counter()
    results = []
    possession = active = None
    fixture = (game.get("playedFixture") or {}).get("scheduled") or {}

    def finish(reason):
        nonlocal active, possession
        if active is not None:
            club = active["club"]
            other = game["awayID"] if club == game["homeID"] else game["homeID"]
            active["end"] = reason
            active["ending_margin"] = scores[club] - scores[other]
            results.append(active)
        active = possession = None

    for play in game["events"]:
        team, kind, period = play["offenseID"], play["kind"], play["quarter"]
        other = game["awayID"] if team == game["homeID"] else game["homeID"]
        deficit = scores[other] - scores[team]
        if period != 4 or kind == "kickoff":
            finish("Clock expired" if period != 4 else "Change of possession")
        else:
            if possession is not None and possession != team:
                finish("Turnover on downs")
            if active is None and play["seconds"] <= 120 and 1 <= deficit <= 8:
                active = {"year": fixture.get("year"), "fixture": fixture.get("fixture"), "club": team,
                          "start_clock": play["seconds"], "start_spot": play["spot"], "start_down": play["down"],
                          "deficit": deficit, "already_in_possession": possession == team, "passers": {},
                          "snaps": 0, "final_margin": (game["homePoints"] - game["awayPoints"]) *
                          (1 if team == game["homeID"] else -1)}
            possession = team
            if active is not None and kind not in ("offensivePenalty", "defensivePenalty"):
                active["snaps"] += 1
                if (qb := play.get("passerID")) is not None and kind in ("completion", "incompletion", "interception", "sack", "scramble"):
                    line = active["passers"].setdefault(str(qb), Counter())
                    line["dropbacks"] += int(not play.get("spike"))
                    if play.get("spike"):
                        line["spikes"] += 1
                    line["attempts"] += int(kind in ("completion", "incompletion", "interception"))
                    line["completions"] += int(kind == "completion")
                    line["yards"] += play["yards"] if kind == "completion" else 0
                    line["sacks"] += int(kind == "sack")
        for club, points in scoring_credits(play, "scoringTeam"):
            scores[club] += points
        if period == 4 and kind != "kickoff":
            if play.get("scoringTeam") == team and play.get("points", 0) >= 6:
                finish("Touchdown")
            elif kind in ("fieldGoal", "missedKick", "punt", "interception", "fumble"):
                finish({"fieldGoal": "Field goal", "missedKick": "Missed field goal", "punt": "Punt",
                        "interception": "Interception", "fumble": "Fumble"}[kind])
            elif (play.get("contactFumble") or {}).get("lost"):
                # A lost strip keeps its catch, sack or scramble as the play kind.
                finish("Fumble")
            elif play.get("scoringTeam") is not None:
                finish("Defensive score")
            elif play.get("down") == 4 and "Turnover on downs" in play.get("detail", ""):
                finish("Turnover on downs")
    finish("Clock expired")
    return results


def after_two_minute_warning(quarter, seconds, playoff):
    """The second and fourth quarters, regular-season overtime and every second postseason overtime period end like a half."""
    ends_half = quarter in (2, 4) or (quarter > 4 and (not playoff or quarter % 2 == 0))
    return ends_half and seconds <= 120


def check_stopped_catch_credit(game):
    """A receiver who beat the first defender and was stopped short of the goal, in bounds, names the defender who
    stopped him. Plays charted before every stop was credited may name nobody; this checks new film only."""
    for play in game["events"]:
        pursuit = (play.get("pass") or {}).get("catchPursuit") or {}
        if (play["kind"] != "completion" or pursuit.get("beatenDefenderID") is None or play.get("points")
                or play.get("ranOutOfBounds") or play.get("contactFumble")):
            continue
        if play.get("tackle") is None:
            raise ValueError(f"A stopped catch names no tackler at play {play['id']}")


RUN_BLOCK_KINDS = {"edge", "combo", "climb", "pull", "cutoff", "chip"}


def check_run_blocks(game):
    """A handoff's box assignments name blockers on the offense and defenders on the field. A blocker has one job; a
    defender has one blocker, or two when they double him or one chips him; a second-level target is taken once; and the
    defenders the call leaves alone are not blocked."""
    for play in game["events"]:
        blocks = play.get("runBlocks")
        unblocked = play.get("runUnblocked") or []
        if not blocks:
            if unblocked:
                raise ValueError(f"Unblocked defenders charted without blocks on play {play['id']}")
            continue
        if play.get("handoffConcept") is None or play.get("sneak") or (play.get("readOption") or {}).get("kept"):
            raise ValueError(f"Run blocks charted on a play that was not a handoff, play {play['id']}")
        blockers, targets, on_defender = set(), set(), defaultdict(list)
        for block in blocks:
            blocker, defender, kind = block["blockerID"], block["defenderID"], block["kind"]
            climbs = block.get("climbsTo")
            if kind not in RUN_BLOCK_KINDS:
                raise ValueError(f"Unknown run block {kind} on play {play['id']}")
            if blocker not in play["offensiveUnit"] or defender not in play["defensiveUnit"] or (
                    climbs is not None and climbs not in play["defensiveUnit"]):
                raise ValueError(f"Run block outside the participating units on play {play['id']}")
            if blocker == play.get("carrierID") or blocker == play.get("passerID"):
                raise ValueError(f"The ball carrier or passer charted as a blocker on play {play['id']}")
            if blocker in blockers or (climbs is not None and climbs in targets):
                raise ValueError(f"A player charted in two run blocks on play {play['id']}")
            if climbs is not None and kind not in ("combo", "chip"):
                raise ValueError(f"Only a double team or a chip leaves for a second-level defender, play {play['id']}")
            contact, shed, leaves = block.get("contactTenths"), block.get("shedTenths"), block.get("climbTenths")
            if leaves is not None and (climbs is None or contact is None or contact < leaves):
                raise ValueError(f"A climb timed without a second-level target on play {play['id']}")
            if (contact is not None and contact < 0) or (shed is not None and (contact is None or shed < contact or shed > 60)):
                raise ValueError(f"A run block shed before it was engaged on play {play['id']}")
            blockers.add(blocker)
            if climbs is not None:
                targets.add(climbs)
            on_defender[defender].append(kind)
        for defender, kinds in on_defender.items():
            if len(kinds) > 2 or (len(kinds) == 2 and not {"combo", "chip"} & set(kinds)):
                raise ValueError(f"A player charted in two run blocks on play {play['id']}")
        if (set(on_defender) | targets) & set(unblocked) or not set(unblocked) <= set(play["defensiveUnit"]):
            raise ValueError(f"A defender left unblocked by the call was also blocked on play {play['id']}")
        if set(on_defender) & targets:
            raise ValueError(f"A player charted in two run blocks on play {play['id']}")
        # A defender who helps finish the run has got off any block on him. A climber's times are with his
        # second-level target. Blocks charted before they were timed say nothing about this.
        helper = (play.get("tackle") or {}).get("assistID")
        if helper is not None:
            on_helper = [b for b in blocks if b.get("contactTenths") is not None
                         and (b.get("climbsTo") if b.get("climbTenths") is not None else b["defenderID"]) == helper]
            if any(b.get("shedTenths") is None for b in on_helper):
                raise ValueError(f"A defender still blocked helped finish the run on play {play['id']}")


def record_scrimmage_fumbles(ledger, game):
    """Keep the original opportunity and count only recoveries that the game actually credited."""
    expected = defaultdict(Counter)
    cohorts = {"completion": "catch", "sack": "sack", "scramble": "scramble",
               "run": "designed_run", "fumble": "designed_run", "interception": "interception_return", "punt": "punt_return"}
    for play in game["events"]:
        kind = play["kind"]
        if kind not in cohorts:
            continue
        if kind == "punt" and (play.get("returnYards") is None or (play.get("puntChart") or {}).get("muff")):
            # Only a punt the returner fielded and ran with is a chance to fumble at the tackle.
            continue
        row = ledger.setdefault(cohorts[kind], Counter())
        row["opportunities"] += 1
        if kind == "fumble":
            # Earlier gamebooks stored a lost rushing fumble and the defender who recovered.
            row["fumbles"] += 1
            row["opponent_recovery"] += 1
        elif chart := play.get("contactFumble"):
            lost = chart["lost"]
            carrier, forcer, recoverer = (chart.get(k) for k in ("carrierID", "forcedBy", "recoveredBy"))
            # On an interception or punt return the returner carries for the defense and the other club forces.
            own, other = ("defensiveUnit", "offensiveUnit") if kind in ("interception", "punt") else ("offensiveUnit", "defensiveUnit")
            # A designed runner with no recorded tackler can lose the ball on his own.
            if carrier not in play[own] or (forcer is None and kind != "run") or (
                    forcer is not None and forcer not in play[other]):
                raise ValueError(f"Fumble assigned outside the participating units on play {play['id']}")
            if recoverer is None and not chart.get("outOfBounds"):
                # Only a ball that left the field has no recoverer.
                raise ValueError(f"Loose ball without a recoverer on play {play['id']}")
            if recoverer is not None and recoverer not in play[other if lost else own]:
                raise ValueError(f"Recovery credited to the wrong club on play {play['id']}")
            row["fumbles"] += 1
            expected[str(carrier)]["fumbles"] += 1
            expected[str(carrier)]["lost"] += int(lost)
            if forcer is not None:
                row["named_force"] += 1
                expected[str(forcer)]["forced"] += 1
            if recoverer is None:
                row["out_of_bounds"] += 1
            else:
                row["opponent_recovery" if lost else "own_recovery"] += 1
                expected[str(recoverer)]["opponentRecoveries" if lost else "ownRecoveries"] += 1
                # The fumbling team's advances are counted apart from the other club's returns.
                prefix = "" if lost else "own_"
                if chart.get("advance"):
                    if not lost and recoverer != carrier and kind not in ("interception", "punt") and (
                            play.get("down") == 4 or after_two_minute_warning(play.get("quarter", 1), play.get("seconds", 900),
                                                                             ((game.get("playedFixture") or {}).get("scheduled") or {}).get("week", 1) > 18)):
                        raise ValueError(f"A fumbler's teammate advanced on fourth down or after the two-minute warning on play {play['id']}")
                    row[prefix + "recovery_yards"] += chart["advance"]
                    expected[str(recoverer)]["recoveryYards"] += chart["advance"]
                if play.get("points", 0) >= 6:
                    row[prefix + "recovery_touchdowns"] += 1
                    expected[str(recoverer)]["recoveryTouchdowns"] += 1
    for player in set(expected) | {str(p) for p, line in game["players"].items() if line.get("contactFumbles")}:
        actual = game["players"].get(player, {}).get("contactFumbles") or {}
        for field in ("fumbles", "lost", "forced", "ownRecoveries", "opponentRecoveries", "recoveryYards", "recoveryTouchdowns"):
            if expected[player][field] != (actual.get(field) or 0):
                raise ValueError(f"Fumble accounting mismatch for player {player}, {field}")


def record_passing_depth(ledger, year, game):
    """Chart named targets by actual air yards. Official attempts also include spikes and throwaways."""
    for play in game["events"]:
        if play["kind"] not in ("completion", "incompletion", "interception") or play.get("passerID") is None:
            continue
        qb = str(play["passerID"])
        series = ledger.setdefault(year, {}).setdefault(qb, {"attempts": 0, "untargeted": 0, "depths": {}})
        series["attempts"] += 1
        if play.get("targetID") is None:
            series["untargeted"] += 1
            continue
        film = play.get("pass") or {}
        air = film.get("targetAirYards")
        if air is None:
            band = "Uncharted"
        elif air < 0:
            band = "Behind line"
        elif air < 5:
            band = "0–4"
        elif air < 10:
            band = "5–9"
        elif air < 20:
            band = "10–19"
        else:
            band = "20+"
        line = series["depths"].setdefault(band, Counter())
        line["targets"] += 1
        line["completions"] += int(play["kind"] == "completion")
        line["interceptions"] += int(play["kind"] == "interception")
        if "pressured" in film:
            line["targets_with_pressure_chart"] += 1
            line["pressured_targets"] += int(charted_pressure(film))
        if play["kind"] == "completion":
            line["passing_yards"] += play["yards"]
            if air is not None and "spot" in play:
                line["catches_with_yac"] += 1
                line["yards_after_catch"] += play["yards"] - min(air, 100 - play["spot"])


def chart_end(film):
    """A scramble after the first rusher came free ends at that threat; other plays at the action time."""
    return film.get("pressureTime") if film.get("result") == "scrambled" and film.get("pressured") else film.get("actionTime")


def charted_pressure(film):
    """From #446 the charts count a free rusher who forced the sack, scramble, throwaway or a throw under
    pressure. Tape filed between #242 and #446 counts a rusher within reach of the passer before the play
    ends; older tape counts the first rusher to come free."""
    if film.get("forcedPressure") is not None:
        return bool(film["forcedPressure"])
    proximity = film.get("proximity")
    if proximity is None:
        return bool(film.get("pressured"))
    end = chart_end(film)
    if end is None:
        raise ValueError("Proximity charted without an end to the play")
    return proximity["time"] <= end


def charted_onset(film):
    if film.get("forcedPressure") is not None:
        return film.get("pressureTime")
    proximity = film.get("proximity")
    return proximity["time"] if proximity is not None else film.get("pressureTime")


def charted_first_rusher(play):
    if (play.get("pass") or {}).get("forcedPressure") is not None:
        return play.get("rusherID")
    proximity = (play.get("pass") or {}).get("proximity")
    return proximity["rusherID"] if proximity is not None else play.get("rusherID")


def joining_pressures(play):
    film = play.get("pass") or {}
    extras = film.get("additionalPressures") or []
    if not extras:
        return []
    onset = charted_onset(film)
    end = chart_end(film)
    first = charted_first_rusher(play)
    defense = play.get("defensiveUnit", [])
    if not charted_pressure(film) or first not in defense or onset is None or end is None:
        raise ValueError(f"Additional rush without a charted first pressure at play {play['id']}")
    blitz = film.get("blitz") or {}
    duels = [film.get("otherRush") or {}, film.get("oppositeEdge") or {}, film.get("oppositeInterior") or {}, blitz, blitz.get("displaced") or {}]
    assignments = {duel["rusherID"] for duel in duels if "rusherID" in duel}
    if film.get("forcedPressure") is None and film.get("proximity") is not None and play.get("rusherID") is not None:
        # The first rusher to come free can join a pressure another rusher began.
        assignments.add(play["rusherID"])
    seen = {first}
    for extra in extras:
        defender, arrival = extra.get("rusherID"), extra.get("arrival")
        if defender not in defense or defender not in assignments or defender in seen:
            raise ValueError(f"Invalid additional rusher at play {play['id']}")
        finish = film.get("sackFinish") or {}
        cutoff = finish.get("sharedContact", end) if defender == finish.get("sharedID") else end
        if (not isinstance(cutoff, (int, float)) or not math.isfinite(cutoff) or
                arrival is None or not math.isfinite(arrival) or not onset <= arrival <= cutoff):
            raise ValueError(f"Additional rusher arrived outside the play at {play['id']}")
        seen.add(defender)
    return extras


def sack_credits(play):
    film = play.get("pass") or {}
    finish = film.get("sackFinish")
    first = play.get("defenderID")
    if finish is None:
        return {first: 1} if first is not None else {}
    defense = play.get("defensiveUnit", [])
    if first != finish.get("firstID") or first not in defense:
        raise ValueError(f"Invalid first sack defender at play {play['id']}")
    threat, contact, secured = film.get("pressureTime"), finish.get("firstContact"), finish.get("securedAt")
    if not all(isinstance(t, (float, int)) and math.isfinite(t) for t in (threat, contact, secured)) or not (
            threat <= contact < secured and film.get("actionTime") == contact):
        raise ValueError(f"Invalid sack timing at play {play['id']}")
    partner = finish.get("sharedID")
    involved = {charted_first_rusher(play)} | {r["rusherID"] for r in joining_pressures(play)}
    if first not in involved:
        raise ValueError(f"Sack finisher did not pressure the passer at play {play['id']}")
    if partner is None:
        if finish.get("sharedContact") is not None:
            raise ValueError(f"Sack contact without a partner at play {play['id']}")
        return {first: 1}
    joined = finish.get("sharedContact")
    if (partner == first or partner not in defense or partner not in involved or
            not isinstance(joined, (float, int)) or not contact <= joined < secured):
        raise ValueError(f"Invalid shared sack at play {play['id']}")
    return {first: 0.5, partner: 0.5}


def record_catch_point(groups, play):
    film = play.get("pass") or {}
    if play.get("targetID") is None or play["kind"] not in ("completion", "incompletion", "interception"):
        return
    read = film.get("secondRead") or {}
    if film.get("target") == "outlet":
        assigned = (film.get("outletCoverage") or {}).get("defenderID")
    else:
        assigned = read.get("defenderID") if read.get("targeted") else play.get("coverID")
    nearest, breakup = film.get("catchPointDefenderID"), film.get("breakupByID")
    defense = play.get("defensiveUnit", [])
    if any(who is not None and who not in defense for who in (assigned, nearest, breakup)):
        raise ValueError(f"Off-field coverage participant at play {play['id']}")
    if breakup is not None and (play["kind"] != "incompletion" or nearest is not None and nearest != breakup):
        raise ValueError(f"Invalid breakup credit at play {play['id']}")
    if play["kind"] == "interception" and nearest is not None and nearest != play.get("defenderID"):
        raise ValueError(f"Wrong interceptor at the catch point at play {play['id']}")
    # A ball batted at the line never reaches the catch point. It falls dead or a defender secures it.
    tip = film.get("lineDeflection")
    if tip is not None:
        catcher = tip.get("catcherID")
        if (tip["batterID"] not in defense or nearest is not None
                or play["kind"] == "interception" and catcher != play.get("defenderID")
                or play["kind"] == "incompletion" and (catcher is not None or breakup != tip["batterID"])
                or play["kind"] == "completion"):
            raise ValueError(f"Invalid batted pass at play {play['id']}")
    # A receiver comes back only for an underthrown deep route. It ends in a catch, a drop or his marker's breakup.
    back, air = film.get("cameBackYards"), film.get("targetAirYards")
    if back is not None and (back < 1 or air is None or air + back < 20 or film.get("target") != "downfield"
                             or play["kind"] == "interception"
                             or play["kind"] == "incompletion" and not film.get("drop") and breakup != assigned):
        raise ValueError(f"Invalid underthrown adjustment at play {play['id']}")
    if groups is not None:
        if nearest is None:
            group = "No nearest defender recorded"
        elif assigned is None:
            group = "Assignment unknown"
        else:
            group = "Primary defender" if nearest == assigned else "Help defender"
        line = groups[group]
        line["targets"] += 1
        line["catches"] += int(play["kind"] == "completion")
        line["breakups"] += int(breakup is not None)
        line["interceptions"] += int(play["kind"] == "interception")
        if back is not None:
            line["came_back_for_underthrown_ball"] += 1


TACKLE_STATS = ("solo", "withAssist", "assists", "puntReturnStops", "puntTacklesAtTenOrMore")


def record_bracket(totals, play):
    film = play.get("pass") or {}
    assignment = film.get("bracket")
    if assignment is None:
        return
    safety, receiver = assignment["safetyID"], assignment["receiverID"]
    target = play.get("targetID")
    if (safety not in play.get("defensiveUnit", []) or receiver not in play.get("offensiveUnit", [])
            or safety == (film.get("blitz") or {}).get("rusherID")):
        raise ValueError(f"Unavailable double-team participant at play {play['id']}")
    at_ball = safety == film.get("catchPointDefenderID")
    broke_up = safety == film.get("breakupByID")
    picked = play["kind"] == "interception" and play.get("defenderID") == safety
    if (at_ball and target != receiver) or ((broke_up or picked) and not at_ball):
        raise ValueError(f"Safety credited away from his double-team target at play {play['id']}")
    declined = assignment.get("declinedOutlet", False)
    if declined and (film.get("result") != "thrownAway" or target is not None):
        raise ValueError(f"Declined outlet has a recorded target at play {play['id']}")
    if totals is not None:
        totals["assigned_dropbacks"] += 1
        if play.get("firstReadID") == receiver:
            totals["bracketed_first_reads"] += 1
            if target is not None and target != receiver:
                totals["bracketed_first_read_threw_elsewhere"] += 1
        if target == receiver:
            totals["targets_to_bracketed_receiver"] += 1
            totals["catches_by_bracketed_receiver"] += int(play["kind"] == "completion")
            totals["help_defender_at_ball"] += int(at_ball)
            totals["help_defender_breakups"] += int(broke_up)
            totals["help_defender_interceptions"] += int(picked)
        totals["checkdowns_declined"] += int(declined)


def record_scramble_arrival(totals, play):
    """A safety reaching a scrambling quarterback is charted apart from who finished the run."""
    film = play.get("pass") or {}
    arrival = film.get("scrambleArrival")
    if arrival is None:
        return
    safety, reached, held = arrival["safetyID"], arrival["yards"], arrival.get("underneathYards")
    finisher = film.get("scrambleTacklerID")
    if (film.get("result") != "scrambled" or safety not in play.get("defensiveUnit", []) or reached < 1
            or reached > film.get("yards", reached) or (held is not None and held < reached)
            or (finisher == safety and (held is not None or film.get("yards") != reached))):
        raise ValueError(f"Safety arrival disagrees with the scramble at play {play['id']}")
    if totals is None:
        return
    order = "beat the underneath defender" if held is None else "first" if reached < held else "with the underneath defender"
    tackle = (play.get("tackle") or {}).get("playerID")
    if film.get("scrambleSlide"):
        result = "slid"
    elif play.get("ranOutOfBounds"):
        result = "left the field"
    elif play.get("points"):
        result = "scored"
    elif tackle == safety:
        result = "safety tackle"
    elif tackle is not None:
        result = "other finisher"
    else:
        result = "no finisher"
    totals[f"{order} · {result}"] += 1


def pushed_out(play):
    """Recognize the recorded solo stop in film from before the completion boundary chart."""
    chart, passing = play.get("tackle") or {}, play.get("pass")
    return (play["kind"] == "completion" and play.get("ranOutOfBounds") and passing is not None
            and not passing.get("catchPursuit") and chart.get("assistID") is None and chart.get("shared") is None)


def recorded_tackle_credits(play):
    chart = play.get("tackle")
    kind = play["kind"]
    stop = (play.get("runRead") or {}).get("openStop")
    boundary = play.get("completionBoundary")
    if boundary is not None:
        defender = boundary.get("forcedBy")
        distance = boundary.get("catchDistanceTenths")
        if (kind != "completion" or not play.get("ranOutOfBounds") or play.get("points") or play.get("contactFumble")
                or type(distance) is not int or distance < 0 or (defender is None) != (chart is None)
                or (chart and (chart.get("playerID") != defender or chart.get("assistID") is not None
                               or chart.get("shared") is not None))):
            raise ValueError(f"Sideline catch disagrees with its recorded finish at play {play['id']}")
    if stop is not None:
        unit = play.get("defensiveUnit", [])
        defender, steering = stop.get("defenderID"), stop.get("redirectedBy")
        if (kind != "run" or (play.get("points") and not play.get("contactFumble")) or play.get("carrierID") is None
                or any(play.get(key) is not None for key in ("sneak", "shortYardage", "readOption"))
                or chart is None or chart.get("playerID") != defender
                # A runner stopped in the field can have a second defender in at the whistle (#355), never one forced out.
                or (chart.get("assistID") is not None and (stop["forcedOut"] or chart.get("shared") is None))
                or defender not in unit or (steering is not None and (steering not in unit or steering == defender))
                or stop["forcedOut"] != bool(play.get("ranOutOfBounds"))):
            raise ValueError(f"Open-field finish disagrees with the recorded run at play {play['id']}")
    pick = play.get("interceptionRun")
    if kind == "interception" and pick:
        who = pick.get("pursuerID")
        if (who is None) != (chart is None) or (chart and (
                pick["finish"] not in {"tackled", "touchback", "momentum"} or who != chart["playerID"] or chart.get("assistID") is not None)):
            raise ValueError(f"Return tackle disagrees with the interception at play {play['id']}")
    if chart is None:
        return ()
    # A loose ball can still be carried into an end zone after the forcer's tackle.
    if (kind not in {"run", "scramble", "completion", "sack", "punt", "interception"}
            or (play.get("points") and not play.get("contactFumble"))
            or (kind == "interception" and pick is None)
            or (play.get("ranOutOfBounds") and stop is None and boundary is None and not pushed_out(play))
            or (play.get("readOption") or {}).get("slid")):
        raise ValueError(f"Tackle on a play that ended without a stop at play {play['id']}")
    first, helper = chart["playerID"], chart.get("assistID")
    unit = play.get("offensiveUnit" if kind in {"punt", "interception"} else "defensiveUnit", [])
    if first not in unit or (helper is not None and (helper not in unit or helper == first)):
        raise ValueError(f"Invalid tackle participants at play {play['id']}")
    if kind == "punt":
        # A stop under ten yards is the play's puntStopID. A longer return names its tackler in the punt chart.
        short, longer = play.get("puntStopID"), (play.get("puntChart") or {}).get("returnTacklerID")
        if ((short is None) == (longer is None) or first != (short if short is not None else longer)
                or helper is not None or play.get("returnerID") is None or play.get("puntFairCatch")):
            raise ValueError(f"Invalid punt return stop at play {play['id']}")
        return ((first, "puntReturnStops" if short is not None else "puntTacklesAtTenOrMore"),)
    finish = (play.get("pass") or {}).get("sackFinish") or {}
    if kind == "sack" and finish:
        expected = finish.get("tackleAssistID")
        if expected is None:
            expected = finish.get("sharedID")
        if first != finish["firstID"] or helper != expected:
            raise ValueError(f"Tackle disagrees with the sack finish at play {play['id']}")
    # An equal run or reception tackle is two assists. Older film has no flag and keeps a primary tackle.
    shared = chart.get("shared")
    if shared is not None and (helper is None or kind not in {"run", "completion"}):
        raise ValueError(f"Shared tackle without two defenders on a run or catch at play {play['id']}")
    if helper is None:
        return ((first, "solo"),)
    equal = (kind == "sack" and finish.get("sharedID") == helper) or shared is True
    first_stat = "assists" if equal else "withAssist"
    return ((first, first_stat), (helper, "assists"))


def audit_plays(game, by_period, by_score, throw_clock=None, passing_splits=None, rush_clock=None, carries=None,
                *, require_read_charts=False, passer_periods=None, touch_periods=None, catch_points=None,
                tackle_periods=None, bracket_totals=None, sack_losses=None, scramble_arrivals=None):
    """Rebuild player lines and the score from the plays in one complete game."""
    scores = Counter()
    players = defaultdict(lambda: defaultdict(Counter))
    passer_clubs = {}
    touch_clubs = {}
    for play in game["events"]:
        quarter, team, kind = play["quarter"], play["offenseID"], play["kind"]
        record_bracket(bracket_totals, play)
        record_scramble_arrival(scramble_arrivals, play)
        for tackler, stat in recorded_tackle_credits(play):
            players[str(tackler)][quarter][stat] += 1
            if tackle_periods is not None:
                tackle_periods[quarter][stat] += 1
        opponent = game["awayID"] if team == game["homeID"] else game["homeID"]
        margin = scores[team] - scores[opponent]
        passing = kind in ("completion", "incompletion", "interception", "sack", "scramble") and not play.get("spike")
        if game.get("chartsLinePassSnaps") and passing and play.get("pass") and len(play["offensiveUnit"]) == 11:
            for lineman in play["offensiveUnit"][2:7]:
                players[str(lineman)][quarter]["linePassSnaps"] += 1
        if passing or (kind in ("run", "fumble") and play.get("carrierID") is not None):
            call = "pass" if passing else "run"
            by_period[quarter][call] += 1
            if quarter in (3, 4):
                state = "trailing" if margin < 0 else "leading" if margin > 0 else "tied"
                size = "multi" if abs(margin) > 8 else "one" if margin else "tie"
                clock = play["seconds"]
                window = "0-2" if clock <= 120 else "2-5" if clock <= 300 else "5-10" if clock <= 600 else "10-15"
                by_score[f"Q{quarter} {state}"][call] += 1
                by_score[f"Q{quarter} {window} {state} {size}"][call] += 1

        def credit(role, stat, amount=1):
            if play.get(role) is not None:
                players[str(play[role])][quarter][stat] += amount

        def count_units(first, second, special):
            if not first and not second:
                return
            if len(first) != 11 or len(second) != 11 or len(set(first + second)) != 22:
                raise ValueError(f"Invalid on-field personnel at play {play['id']}")
            for participant in first + second:
                line = players[str(participant)][quarter]
                line["snaps"] += 1
                if special:
                    line["specialSnaps"] += 1

        count_units(play.get("offensiveUnit", []), play.get("defensiveUnit", []),
                    kind in ("kickoff", "punt", "fieldGoal", "missedKick"))
        try_unit = play.get("extraPointPersonnel")
        if try_unit is not None:
            if play.get("extraPointKickerID") not in try_unit["kicking"]:
                raise ValueError(f"Extra-point kicker missing from his unit at play {play['id']}")
            count_units(try_unit["kicking"], try_unit["rushing"], True)
        two_point = play.get("scrimmageTry")
        if two_point is not None:
            chart = two_point.get("passWindow") or {}
            untargeted = chart.get("result") in ("Sacked", "Thrown away")
            finisher = two_point.get("finisherID")
            if untargeted and finisher is not None:
                raise ValueError(f"Sack or throwaway credits a receiver at play {play['id']}")
            if not untargeted and finisher not in two_point["offense"]:
                raise ValueError(f"Two-point target or runner missing at play {play['id']}")
            count_units(two_point["offense"], two_point["defense"], False)

        if passer_periods is not None and play.get("passerID") is not None and kind in ("completion", "incompletion", "interception", "sack"):
            passer_clubs[str(play["passerID"])] = team
        if kind in ("completion", "incompletion", "interception"):
            credit("passerID", "attempts")
            if play.get("spike"):
                credit("passerID", "spikes")
            credit("targetID", "targets")
            if touch_periods is not None and play.get("targetID") is not None:
                touch_clubs[str(play["targetID"])] = team
        if kind == "interception":
            credit("passerID", "interceptions")
        if kind == "completion":
            credit("passerID", "completions")
            credit("passerID", "passYards", play["yards"])
            credit("targetID", "catches")
            credit("targetID", "receivingYards", play["yards"])
            if play.get("scoringTeam") == team and play["points"] >= 6 and not play.get("contactFumble"):
                credit("passerID", "passTD")
                credit("targetID", "receivingTD")
        passing_film = play.get("pass", {})
        if game.get("chartsPassBreakups"):
            record_catch_point(catch_points, play)
            if kind == "interception":
                credit("defenderID", "interceptionsMade")
            if kind == "incompletion" and passing_film.get("breakupByID") is not None:
                players[str(passing_film["breakupByID"])][quarter]["passBreakups"] += 1
            tip = passing_film.get("lineDeflection")
            if kind == "interception" and tip and tip["batterID"] != play.get("defenderID"):
                players[str(tip["batterID"])][quarter]["passBreakups"] += 1
        if require_read_charts and passing and ("lookedDeep" not in passing_film or "pressured" not in passing_film):
            raise ValueError(f"First-read film missing at play {play['id']}")
        if passing and "lookedDeep" in passing_film:
            read = "deep" if passing_film["lookedDeep"] else "short"
            credit("passerID", read)
            if charted_pressure(passing_film):
                credit("passerID", read + "Pressures")
            if kind in ("completion", "incompletion", "interception"):
                credit("passerID", "chartedAttempts")
        if passing_splits is not None and passing:
            state = "leading" if margin > 0 else "trailing" if margin < 0 else "tied"
            groups = ["all", f"Q{quarter}", f"Q{quarter} {state}"]
            if quarter == 4 and play["seconds"] <= 120:
                groups.append(f"Q4 final two minutes {state}")
            if passing_film.get("screen") is not None:
                groups.extend(("designed screen", passing_film["screen"]))
            for group in groups:
                totals = passing_splits[group]
                totals["dropbacks"] += 1
                if "pressured" in passing_film:
                    totals["charted_dropbacks"] += 1
                    totals["pressured_dropbacks"] += int(charted_pressure(passing_film))
                if kind == "scramble":
                    totals["scrambles"] += 1
                elif kind == "sack":
                    totals["sacks"] += 1
                else:
                    totals["attempts"] += 1
                    if "pressured" in passing_film:
                        totals["charted_attempts"] += 1
                        totals["pressured_attempts"] += int(charted_pressure(passing_film))
                    if kind == "completion":
                        totals["completions"] += 1
                        totals["yards"] += play["yards"]
                    if kind == "interception":
                        totals["interceptions"] += 1
                    air = passing_film.get("targetAirYards")
                    if play.get("targetID") is not None and air is not None:
                        totals["charted_targets"] += 1
                        totals["intended_air_yards"] += air
                        totals["targets_behind_line"] += int(air < 0)
                        totals["targets_20_plus_yards"] += int(air >= 20)
                        if kind == "completion" and play["yards"] < 0:
                            totals["completions_for_loss"] += 1
        if throw_clock is not None and kind in ("completion", "incompletion", "interception") and "actionTime" in passing_film:
            seconds = passing_film["actionTime"]
            if not math.isfinite(seconds) or seconds < 0:
                raise ValueError(f"Invalid release time at play {play['id']}: {seconds}")
            air = passing_film.get("targetAirYards")
            if passing_film.get("result") == "thrownAway":
                depth = "throwaway"
            elif air is None:
                depth = "target depth uncharted"
            elif air < 0:
                depth = "behind the line"
            elif air <= 5:
                depth = "0-5 air yards"
            elif air <= 12:
                depth = "6-12 air yards"
            elif air <= 19:
                depth = "13-19 air yards"
            else:
                depth = "20+ air yards"
            for group in ("all charted attempts", "pressured" if charted_pressure(passing_film) else "clean pocket", depth):
                throw_clock[group].append(seconds)
        additional = joining_pressures(play)
        if passing and charted_pressure(passing_film):
            first_rusher = charted_first_rusher(play)
            if first_rusher is not None:
                players[str(first_rusher)][quarter]["pressures"] += 1
            for threat in additional:
                players[str(threat["rusherID"])][quarter]["pressures"] += 1
                if rush_clock is not None:
                    rush_clock["first_to_additional_pressure"].append(threat["arrival"] - charted_onset(passing_film))
            if rush_clock is not None and charted_onset(passing_film) is not None:
                onset = charted_onset(passing_film)
                if not math.isfinite(onset) or onset < 0:
                    raise ValueError(f"Invalid pressure time at play {play['id']}: {onset}")
                rush_clock["snap_to_pressure"].append(onset)
                if kind in ("completion", "incompletion", "interception") and "actionTime" in passing_film:
                    elapsed = passing_film["actionTime"] - onset
                    if not math.isfinite(elapsed) or elapsed < 0:
                        raise ValueError(f"Release precedes charted pressure at play {play['id']}")
                    rush_clock["pressure_to_release"].append(elapsed)
                    if passing_film.get("result") == "thrownAway":
                        rush_clock["pressure_to_throwaway"].append(elapsed)
                    elif passing_film.get("target") == "outlet":
                        rush_clock["pressure_to_outlet"].append(elapsed)
                if kind == "sack" and "actionTime" in passing_film:
                    finish = passing_film["actionTime"]
                    if not math.isfinite(finish) or finish < onset:
                        raise ValueError(f"Invalid sack time at play {play['id']}: {finish} after pressure at {onset}")
                    rush_clock["snap_to_sack"].append(finish)
                    rush_clock["pressure_to_sack"].append(finish - onset)
        if kind == "sack":
            credit("passerID", "sacksTaken")
            if play.get("yards") is not None:
                loss = -play["yards"]
                if loss < 0:
                    raise ValueError(f"A sack advanced the ball at play {play['id']}")
                credit("passerID", "sacksWithYardage")
                credit("passerID", "sackYardsLost", loss)
                if sack_losses is not None and not any(play.get(field) for field in ("contactFumble", "fumble", "penalty")):
                    sack_losses.append(loss)
            for defender, value in sack_credits(play).items():
                players[str(defender)][quarter]["defensiveSacks"] += value
            if game.get("chartsSackProtection") and passing_film.get("sackTiming") == "beforeFirstRelease":
                # Only charge the recorded blocker if this defender beat his assignment on the field.
                blocker, rusher = play.get("blockerID"), play.get("rusherID")
                finisher = play.get("defenderID")
                if (finisher is not None and passing_film.get("rushLane") and blocker in play.get("offensiveUnit", [])
                        and rusher in play.get("defensiveUnit", []) and (rusher == finisher
                        or (passing_film.get("sackFinish") or {}).get("firstID") == finisher)):
                    credit("blockerID", "sacksAllowed")
        if kind in ("fieldGoal", "missedKick"):
            credit("carrierID", "fieldGoalAttempts")
            credit("carrierID", "fieldGoals", int(kind == "fieldGoal"))
            if (block := play.get("fieldGoalBlock")) is not None:
                if problem := field_goal_block_problem(play):
                    raise ValueError(f"Blocked field goal at play {play['id']}: {problem}")
                credit("carrierID", "blockedFieldGoals")
                players[str(block["blockerID"])][quarter]["kickBlocks"] += 1
                if block.get("recovererID") is not None and block["recoveringClubID"] != team:
                    line = players[str(block["recovererID"])][quarter]
                    line["kickBlockRecoveries"] += 1
                    line["kickBlockReturnYards"] += block.get("returnYards", 0)
                    line["kickBlockTD"] += int(play.get("scoringTeam") == block["recoveringClubID"])
        if kind in ("run", "fumble", "scramble", "kneel"):
            credit("carrierID", "rushes")
            credit("carrierID", "rushYards", play["yards"])
            if play.get("scoringTeam") == team and play["points"] >= 6 and not play.get("contactFumble"):
                credit("carrierID", "rushTD")
            if touch_periods is not None and play.get("carrierID") is not None:
                touch_clubs[str(play["carrierID"])] = team
            if carries is not None and play.get("carrierID") is not None:
                carries[rushing_call(play)].append((play["yards"], 100 - play["spot"]))
        for scoring_club, points in scoring_credits(play, "scoringTeam"):
            scores[scoring_club] += points

    fixture = game["playedFixture"]["scheduled"]
    for side in ("home", "away"):
        if scores[game[side + "ID"]] != game[side + "Points"]:
            raise ValueError(f"Scoring plays disagree with the final score for {side} in {fixture}")
    stats = ("attempts", "spikes", "completions", "passYards", "passTD", "interceptions", "sacksTaken",
             "rushes", "rushYards", "rushTD", "targets", "catches", "receivingYards", "receivingTD",
             "defensiveSacks", "pressures", "sacksAllowed", "snaps", "specialSnaps", "fieldGoals", "fieldGoalAttempts")
    if game.get("chartsPassBreakups"):
        stats += ("interceptionsMade", "passBreakups")
    if game.get("chartsLinePassSnaps"):
        stats += ("linePassSnaps",)
    for player in players.keys() | game["players"].keys():
        quarters = players[player]
        official = game["players"].get(player, {})
        loss_line = official.get("sackLoss")
        if loss_line is not None:
            # Games resumed from an older build can contain sacks whose yardage was never filed.
            total = sum(row["sacksTaken"] for row in quarters.values())
            lost = sum(row["sackYardsLost"] for row in quarters.values())
            measured = sum(row["sacksWithYardage"] for row in quarters.values())
            if not 0 <= loss_line["count"] <= total or loss_line["yards"] < 0 or (measured == total and loss_line["yards"] > lost):
                raise ValueError(f"{fixture}, player {player}: invalid measured sack totals")
            if loss_line["count"] == 0 and loss_line["yards"] != 0:
                raise ValueError(f"{fixture}, player {player}: yardage filed without a measured sack")
            if loss_line["count"] == total and (loss_line["yards"] < lost or (measured == total and loss_line["yards"] != lost)):
                raise ValueError(f"{fixture}, player {player}: sacks lost {lost} yards, box shows {loss_line['yards']}")
        tackle_line = official.get("recordedTackles") or {}
        for stat in TACKLE_STATS:
            actual = sum(row[stat] for row in quarters.values())
            if actual != tackle_line.get(stat, 0):
                raise ValueError(f"{fixture}, player {player}, tackles {stat}: plays add to {actual}, box shows {tackle_line.get(stat, 0)}")
        reads = (official.get("film") or {}).get("quarterbackReads")
        if require_read_charts and reads is None and any(row["deep"] + row["short"] for row in quarters.values()):
            raise ValueError(f"{fixture}, player {player}: missing first-read totals")
        if reads is not None:
            for stat in ("deep", "short", "deepPressures", "shortPressures", "attempts"):
                key = "chartedAttempts" if stat == "attempts" else stat
                actual = sum(row[key] for row in quarters.values())
                if actual != reads[stat]:
                    raise ValueError(f"{fixture}, player {player}, first-read {stat}: plays add to {actual}, film shows {reads[stat]}")
        blocks = official.get("kickBlocks") or {}
        block_lines = {"kickBlocks": blocks.get("blocks", 0), "kickBlockRecoveries": blocks.get("recoveries", 0),
                       "kickBlockReturnYards": blocks.get("returnYards", 0), "kickBlockTD": blocks.get("touchdowns", 0),
                       "blockedFieldGoals": (official.get("kickScoring") or {}).get("blockedFieldGoals", 0)}
        for stat, expected in block_lines.items():
            actual = sum(row[stat] for row in quarters.values())
            if actual != expected:
                raise ValueError(f"{fixture}, player {player}, {stat}: plays add to {actual}, game box shows {expected}")
        for stat in stats:
            actual = sum(row[stat] for row in quarters.values())
            expected = official.get(stat, 0)
            if stat == "sacksAllowed":
                expected = official.get("film", {}).get("sackProtection", {}).get(stat, 0)
            if actual != expected:
                raise ValueError(f"{fixture}, player {player}, {stat}: plays add to {actual}, game box shows {expected}")
    if passer_periods is not None or touch_periods is not None:
        last_period = max(4, max((play["quarter"] for play in game["events"]), default=4))
        reports = (
            (passer_periods, passer_clubs, ("attempts", "completions", "passYards", "passTD", "interceptions", "sacksTaken", "sacksWithYardage", "sackYardsLost")),
            (touch_periods, touch_clubs, ("rushes", "rushYards", "rushTD", "targets", "catches", "receivingYards", "receivingTD")),
        )
        for output, clubs, fields in reports:
            for player, club in clubs.items():
                periods = []
                for quarter in range(1, last_period + 1):
                    source = players[player][quarter]
                    line = {stat: source[stat] for stat in fields}
                    if "sackYardsLost" in line and line["sacksWithYardage"] < line["sacksTaken"]:
                        line["sackYardsLost"] = None
                    periods.append(line)
                output[player] = {"club": club, "quarters": periods}
    return len(game["players"])


# Starting jobs and a full position group for the GM autopilot. An unattended GM club keeps
# no expiring players and signs nobody, which produces seasons no staff would allow.
GM_STARTERS = {"QB": 1, "RB": 1, "WR": 3, "TE": 1, "OT": 2, "OG": 2, "C": 1, "DT": 2, "EDGE": 2, "LB": 2, "CB": 3, "S": 2, "K": 1, "P": 1}
GM_GROUP = {"QB": 3, "RB": 4, "WR": 6, "TE": 3, "OT": 4, "OG": 4, "C": 2, "DT": 4, "EDGE": 4, "LB": 5, "CB": 5, "S": 4, "K": 1, "P": 1}


def _gm_position(row):
    return re.match(r"[A-Z]+", row["cells"][1]).group(0)


def _gm_rank(row):
    return int(row["cells"][1][len(_gm_position(row)):])


def _gm_grade(row):
    numbers = [int(n) for n in re.findall(r"\d+", str(row["cells"][2]))]
    return sum(numbers) / len(numbers) if numbers else 0


def _gm_try(play, action, **fields):
    try:
        return play(action, **fields)
    except ValueError:
        return None


def manage_gm_depth(play):
    """Order every position by the staff's displayed grade, as a GM would before Week 1."""
    rows = play("view", screen="Roster")["rows"]
    for position in sorted({_gm_position(r) for r in rows}):
        group = [r for r in rows if _gm_position(r) == position]
        wanted = sorted(group, key=lambda r: (-_gm_grade(r), _gm_rank(r)))
        for target, player in enumerate(wanted):
            current = next(_gm_rank(r) - 1 for r in rows if r["key"] == player["key"])
            for _ in range(current - target):
                page = _gm_try(play, "raise", screen="Roster", key=player["key"])
                if page is None:
                    break
                rows = page["rows"]


def manage_gm_retention(play):
    """Extend the expiring players the staff grades among the starters at their position."""
    rows = play("view", screen="Roster")["rows"]
    for position, starters in GM_STARTERS.items():
        group = sorted((r for r in rows if _gm_position(r) == position), key=lambda r: -_gm_grade(r))
        for row in group[:starters]:
            offer = next((a for a in row["actions"] if a["code"] == "extend"), None)
            if offer is None:
                continue
            annual = offer["annual"]
            if _gm_try(play, "extend", screen="Roster", key=row["key"], annual=annual, years=2, guaranteed=annual, option="Even") is None:
                _gm_try(play, "counter", screen="Roster", key=row["key"])


def manage_gm_signings(play):
    """Before each bidding round, bid the club estimate on the best free agent for every short position group."""
    roster = play("view", screen="Roster")["rows"]
    counts = Counter(_gm_position(r) for r in roster)
    agents = play("view", screen="Free agents")["rows"]
    pending = {r["key"] for r in agents if any(a["code"] == "withdraw" for a in r["actions"])}
    for position, size in GM_GROUP.items():
        short = size - counts[position] - sum(1 for r in agents if r["key"] in pending and r["cells"][1] == position)
        candidates = sorted((r for r in agents if r["cells"][1] == position and r["key"] not in pending), key=lambda r: -_gm_grade(r))
        for row in candidates[:max(0, short)]:
            offer = next((a for a in row["actions"] if a["code"] == "offer"), None)
            if offer is None:
                continue
            annual = offer["annual"]
            terms = {"annual": annual, "years": offer.get("years") or 2, "guaranteed": offer.get("guaranteed") or annual, "option": "Even"}
            if offer.get("releasing") is not None:
                terms["releasing"] = offer["releasing"]
            _gm_try(play, "offer", screen="Free agents", key=row["key"], **terms)


def advance_offseason(play, career_id, year, manage_gm=False):
    office = play("retention")
    if not office.get("phase"):
        play("job", key=office["rows"][0]["key"])
    if manage_gm:
        manage_gm_retention(play)
    play("freeAgency")
    for _ in range(6):
        if manage_gm:
            manage_gm_signings(play)
        play("resolve")
    board = play("draft")
    while board["phase"] == "Draft":
        prospect = board["rows"][0]
        board = play("pick", screen="Scouting", key=prospect["key"])
    play("finishPreseason")
    play("camp")
    play("next")
    if manage_gm:
        manage_gm_depth(play)
    restored = play("load", key=career_id)
    if (restored.get("year"), restored.get("phase"), restored.get("title")) != (year + 1, "Season", "Week 1"):
        raise ValueError(f"Failed to reopen the {year + 1} regular season after camp")


def audit_fresh_season(executable, seed, play_by_play=False, seasons=1, keep_careers=None, manage_gm=False):
    with TemporaryDirectory(prefix="sunday-personnel-audit-") as directory:
        with subprocess.Popen([str(executable.resolve())], env={**os.environ, "SUNDAY_PERSONNEL_SAVES": directory},
                              stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding="utf-8") as process:
            def play(action, **fields):
                process.stdin.write(json.dumps({"action": action, **fields}) + "\n")
                process.stdin.flush()
                response = json.loads(process.stdout.readline())
                if response.get("error"):
                    raise ValueError(response["error"])
                return response
            try:
                jobs = play("new", seed=seed)
                office = play("job", key=jobs["rows"][0]["key"])
                career_id = jobs["careerID"]
                start_year = office["year"]
                if manage_gm:
                    manage_gm_depth(play)
                save = Path(directory) / (career_id + ".career")
                opening = read_career(save, include_history=False)
                inherited = sorted(row["year"] for row in opening["history"] if row.get("beforeFirstAppointment"))
                del opening
                if play_by_play:
                    by_period, by_score = defaultdict(Counter), defaultdict(Counter)
                    throw_clock = defaultdict(list)
                    catch_points = defaultdict(Counter)
                    tackle_periods = defaultdict(Counter)
                    bracket_totals = Counter()
                    scramble_arrivals = Counter()
                    rush_clock = defaultdict(list)
                    carries = defaultdict(list)
                    passing_splits = defaultdict(Counter)
                    passer_depths = {}
                    passer_games = []
                    sack_losses = defaultdict(list)
                    fumbles_by_year = defaultdict(dict)
                    touch_games = []
                    player_lines = 0
                    featured_games = 0
                    late_drives = []
                    conversion_downs = {}
                for index in range(seasons):
                    year = start_year + index
                    if play_by_play:
                        seen = set()
                        for week in range(1, 19):
                            play("week")
                            game = read_career(save, include_history=False).get("latestGame") or {}
                            fixture = (game.get("playedFixture") or {}).get("scheduled", {})
                            if fixture.get("week") == week and fixture["fixture"] not in seen:
                                passers, touches = {}, {}
                                player_lines += audit_plays(game, by_period, by_score, throw_clock, passing_splits,
                                                           rush_clock, carries, require_read_charts=True, passer_periods=passers, touch_periods=touches,
                                                           catch_points=catch_points, tackle_periods=tackle_periods,
                                                           bracket_totals=bracket_totals, sack_losses=sack_losses[year],
                                                           scramble_arrivals=scramble_arrivals)
                                passer_games.append({"year": year, "week": week, "fixture": fixture["fixture"], "passers": passers})
                                touch_games.append({"year": year, "week": week, "fixture": fixture["fixture"], "players": touches})
                                late_drives.extend(late_game_possessions(game))
                                ledger = conversion_downs.setdefault(year, {"third_down": {}, "fourth_down": {}})
                                record_conversion_downs(ledger, game)
                                record_passing_depth(passer_depths, year, game)
                                record_scrimmage_fumbles(fumbles_by_year[year], game)
                                check_run_blocks(game)
                                check_stopped_catch_credit(game)
                                seen.add(fixture["fixture"])
                        if len(seen) != 17:
                            raise ValueError(f"Found {len(seen)} featured regular-season games in {year}")
                        featured_games += len(seen)
                    play("seasonEnd")
                    if index + 1 < seasons:
                        advance_offseason(play, career_id, year, manage_gm)
            finally:
                process.stdin.close()
        if process.returncode:
            raise RuntimeError(f"Game engine exited with status {process.returncode}")
        career = read_career(save)
        result = audit(career)
        coverage = result["coverage"]
        expected_seasons = seasons + len(inherited)
        if (coverage.get("league_games") != 272 * expected_seasons
                or coverage.get("seasons_with_all_weekly_records") != expected_seasons
                or result["completed_seasons"] != expected_seasons):
            raise ValueError(f"The league did not record every weekly result across {expected_seasons} seasons.")
        result["inherited_seasons"] = inherited
        result["seasons_played_in_audit"] = list(range(start_year, start_year + seasons))
        if keep_careers is not None:
            keep_careers.mkdir(parents=True, exist_ok=True)
            output = keep_careers / f"seed-{seed}-{seasons}-seasons.career"
            with save.open("rb") as source, output.open("xb") as destination:
                shutil.copyfileobj(source, destination)
            result["exported_career"] = str(output)
        if play_by_play:
            result["featured_play_by_play"] = {"games": featured_games, "player_box_scores": player_lines,
                                               "calls_by_quarter": by_period, "calls_by_score_and_time": by_score}
            result["featured_play_by_play"]["snap_to_throw"] = {
                group: {"attempts": len(times), "mean_seconds": round(sum(times) / len(times), 3),
                        "under_2_5_seconds_pct": round(100 * sum(time < 2.5 for time in times) / len(times), 2)}
                for group, times in sorted(throw_clock.items())
            }
            result["featured_play_by_play"]["passing_by_quarter_and_score"] = dict(sorted(passing_splits.items()))
            result["featured_play_by_play"]["coverage_at_the_catch_point"] = dict(sorted(catch_points.items()))
            result["featured_play_by_play"]["recorded_tackle_credits_by_quarter"] = dict(sorted(tackle_periods.items()))
            result["featured_play_by_play"]["charted_receiver_double_teams"] = dict(bracket_totals)
            result["featured_play_by_play"]["safety_arrivals_on_scrambles"] = dict(sorted(scramble_arrivals.items()))
            history = career.get("playerHistory") or {}
            for year, quarterbacks in passer_depths.items():
                for player, row in quarterbacks.items():
                    row["name"] = next((s.get("name") for s in history.get(player, []) if s["year"] == year), None)
            result["featured_play_by_play"]["passer_target_depth_by_year"] = passer_depths
            for games, key in ((passer_games, "passers"), (touch_games, "players")):
                for game in games:
                    for player, row in game[key].items():
                        row["name"] = next((s.get("name") for s in history.get(player, []) if s["year"] == game["year"]), None)
            result["featured_play_by_play"]["individual_passing_by_game_and_quarter"] = passer_games
            result["featured_play_by_play"]["scrimmage_fumbles_by_year"] = dict(fumbles_by_year)
            result["featured_play_by_play"]["sack_yards_lost_per_play_by_year"] = {
                year: sack_loss_distribution(losses) for year, losses in sorted(sack_losses.items())
            }
            result["featured_play_by_play"]["individual_rushing_and_receiving_by_game_and_quarter"] = touch_games
            result["featured_play_by_play"]["rushing_gains_by_call"] = rushing_gain_report(carries)
            result["featured_play_by_play"]["one_score_possessions_in_final_two_minutes"] = late_drives
            result["featured_play_by_play"]["conversion_downs_by_year"] = conversion_downs
            result["featured_play_by_play"]["pass_rush_timing"] = {
                group: {"plays": len(times), "mean_seconds": round(sum(times) / len(times), 3),
                        "median_seconds": round(median(times), 3),
                        "at_same_instant": sum(time == 0 for time in times),
                        "under_2_seconds": sum(time < 2 for time in times),
                        "under_2_5_seconds": sum(time < 2.5 for time in times)}
                for group, times in sorted(rush_clock.items())
            }
        return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("saves", nargs="*", type=Path, help="Exported .career files to read")
    parser.add_argument("--engine", type=Path, help="Play a fresh season with this Windows PersonnelEngine.exe")
    parser.add_argument("--seed", type=int, action="append", help="Fresh career seed. Repeat for a paired cohort.")
    parser.add_argument("--seasons", type=int, default=1, help="Consecutive regular seasons to play per fresh career")
    parser.add_argument("--keep-careers", type=Path, help="Directory for a new, portable copy of each tested career")
    parser.add_argument("--play-by-play", action="store_true", help="Rebuild each season’s 17 featured game boxes quarter by quarter")
    parser.add_argument("--manage-gm", action="store_true",
                        help="Let a simple GM autopilot set depth by staff grade, extend starters and fill short position groups")
    args = parser.parse_args()
    if args.seasons < 1:
        parser.error("--seasons must be positive.")
    if not (args.saves or args.engine) or ((args.seed or args.play_by_play or args.seasons != 1 or args.keep_careers or args.manage_gm) and not args.engine):
        parser.error("Supply career files, or use --engine for fresh career options.")
    failed = False
    for path in args.saves:
        result = audit(read_career(path))
        print(json.dumps({"save": path.name, **result}), flush=True)
        failed |= bool(result["accounting_errors"])
    if args.engine:
        for seed in args.seed or [64511]:
            result = audit_fresh_season(args.engine, seed, args.play_by_play, args.seasons, args.keep_careers, args.manage_gm)
            print(json.dumps({"seed": seed, **result}), flush=True)
            failed |= bool(result["accounting_errors"])
    raise SystemExit(int(failed))


if __name__ == "__main__":
    main()
