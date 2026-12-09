import plistlib
import tempfile
import unittest
from pathlib import Path

from audit_simulation import game_log_counts, read_career, season_games


def page_checksum(data):
    checksum = 14695981039346656037
    for byte in data:
        checksum = ((checksum ^ byte) * 1099511628211) % (1 << 64)
    return checksum


def compressed_plist(value):
    """Build a fixed LZ4 test page with an overlapping one-byte back-reference."""
    raw = plistlib.dumps(value, fmt=plistlib.FMT_BINARY)
    run = raw.index(b"x" * 520)
    prefix = raw[:run + 1]
    match = 519
    suffix = raw[run + 520:]

    def extra(length):
        groups, remainder = divmod(length - 15, 255)
        return b"\xff" * groups + bytes([remainder])

    first = bytes([0xff]) + extra(len(prefix)) + prefix + b"\x01\x00" + extra(match - 4)
    final = bytes([min(len(suffix), 15) << 4]) + (extra(len(suffix)) if len(suffix) >= 15 else b"")
    return first + final + suffix, len(raw)


class SaveVaultTests(unittest.TestCase):
    def test_blocked_vault_reads_in_order_and_rejects_invalid_blocks(self):
        vault = {"cutoff": 2027, "film": [{"year": 2025}], "padding": "x" * 520}
        # Build one independently compressed block and retain an uncompressed tail.
        whole = plistlib.dumps(vault, fmt=plistlib.FMT_BINARY)
        run = whole.index(b"x" * 520)
        end = run + 520
        prefix = whole[:run + 1]

        def extended_length(value):
            count, final = divmod(value - 15, 255)
            return b"\xff" * count + bytes([final])

        packed = (b"\xff" + extended_length(len(prefix)) + prefix
                  + b"\x01\x00" + extended_length(519 - 4) + b"\x00")
        blocks = [
            {"bytes": packed, "expandedSize": end, "checksum": (page_checksum(packed) * 1099511628211) % (1 << 64)},
            {"bytes": whole[end:], "checksum": ((page_checksum(whole[end:]) ^ 1) * 1099511628211) % (1 << 64)},
        ]
        live = {"year": 2027, "filmArchive": [{"year": 2027}]}
        dynasty = {"live": plistlib.dumps(live), "pages": [], "players": 0, "vaultBlocks": {"blocks": blocks}}
        envelope = {"version": 10, "dynasty": dynasty}
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "save.career"

            def write():
                path.write_bytes(plistlib.dumps(envelope, fmt=plistlib.FMT_BINARY))

            write()
            self.assertEqual(read_career(path)["filmArchive"], [{"year": 2025}, {"year": 2027}])
            blocks.reverse()
            write()
            with self.assertRaisesRegex(ValueError, "checksum"):
                read_career(path)
            blocks.reverse()
            blocks[0]["expandedSize"] = 16 * 1024 * 1024 + 1
            write()
            with self.assertRaisesRegex(ValueError, "block size"):
                read_career(path)
            blocks[0]["expandedSize"] = end
            dynasty["vault"] = whole
            write()
            with self.assertRaisesRegex(ValueError, "vault layout"):
                read_career(path)

    def test_filed_prospects_restore_original_draft_files_and_validate_their_keys(self):
        old = {"athlete": {"id": 10}, "school": "Ridge", "collegeStats": {"passYards": 120}}
        current = {"athlete": {"id": 11}, "school": "Valley"}
        page = plistlib.dumps(old, fmt=plistlib.FMT_BINARY)
        checksum = ((page_checksum(page) ^ 10) * 1099511628211) & 0xffffffffffffffff
        files = {"10": {"bytes": page, "checksum": checksum}}
        vault = {"cutoff": 2027, "filedDraftClasses": files}
        live = {"draftArchive": {"11": current}}
        dynasty = {"live": plistlib.dumps(live), "pages": [], "players": 0}
        envelope = {"version": 11, "dynasty": dynasty}
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "save.career"

            def write():
                dynasty["vault"] = plistlib.dumps(vault, fmt=plistlib.FMT_BINARY)
                path.write_bytes(plistlib.dumps(envelope, fmt=plistlib.FMT_BINARY))

            write()
            self.assertEqual(read_career(path)["draftArchive"], {"10": old, "11": current})
            envelope["version"] = 8
            write()
            with self.assertRaisesRegex(ValueError, "filed prospect layout"):
                read_career(path)
            envelope["version"] = 11
            files["10"]["checksum"] = 0
            write()
            with self.assertRaisesRegex(ValueError, "checksum"):
                read_career(path)


    def test_indexed_season_games_read_signed_and_unknown_counts(self):
        counts = bytes([3, 0, 1, 1, 132, 2, 2, 2, 0, 13, 2, 84, 3, 0])
        game = {"year": 2026, "fixture": 1, "awayPlayers": [10, 20], "homePlayers": [30], "counts": counts}
        names = ["passing", "rushTD", "rushing", "unknownFuture"]
        data = plistlib.dumps({"statNames": names, "games": [game]}, fmt=plistlib.FMT_BINARY)
        checksum = ((page_checksum(data) ^ 1) * 1099511628211) & 0xffffffffffffffff
        archive = {"count": 1, "data": data, "indexedChecksum": checksum}
        career = {"leagueGameSeasons": {"2026": archive}, "leagueGameStats": []}
        restored, = season_games(career, 2026)
        self.assertEqual(game_log_counts(restored),
                         {"passing": {"20": 130}, "rushing": {"10": -7, "30": 42}, "unknownFuture": {}})
        with self.assertRaisesRegex(ValueError, "Trailing bytes"):
            game_log_counts({**restored, "counts": counts + b"\x00"})
        archive["count"] = 2
        with self.assertRaisesRegex(ValueError, "checksum"):
            season_games(career, 2026)

    def test_version_three_save_puts_completed_seasons_back_in_front(self):
        live = {"year": 2027, "filmArchive": [{"year": 2027}], "otherPlayoffBooks": [],
                "leagueGameSeasons": {"2027": "live"}, "draftArchive": {"9": "live"},
                "injuriesByPlayer": {"1": [{"year": 2027}]}, "retirees": [{"id": 3}],
                "market": {"transactionSeasons": {"2027": ["live"]}}}
        vault = {"cutoff": 2027, "film": [{"year": 2026}], "playoffBooks": [{"year": 2026}],
                 "leagueGames": {"2026": "old"}, "transactions": {"2026": ["old"]},
                 "injuries": {"1": [{"year": 2026}], "2": [{"year": 2025}]}, "retirees": [{"id": 2}],
                 "draftClasses": {"8": "old"}}
        envelope = {"version": 3, "dynasty": {"live": plistlib.dumps(live), "pages": [plistlib.dumps({"5": []})],
                                              "players": 1, "vault": plistlib.dumps(vault)}}
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "save.career"
            path.write_bytes(plistlib.dumps(envelope))
            career = read_career(path)
            self.assertEqual(read_career(path, include_history=False)["filmArchive"], career["filmArchive"])
        self.assertEqual([e["year"] for e in career["filmArchive"]], [2026, 2027])
        self.assertEqual(career["otherPlayoffBooks"], [{"year": 2026}])
        self.assertEqual(career["leagueGameSeasons"], {"2026": "old", "2027": "live"})
        self.assertEqual(career["market"]["transactionSeasons"], {"2026": ["old"], "2027": ["live"]})
        self.assertEqual(career["injuriesByPlayer"], {"1": [{"year": 2026}, {"year": 2027}], "2": [{"year": 2025}]})
        self.assertEqual([r["id"] for r in career["retirees"]], [2, 3])
        self.assertEqual(career["draftArchive"], {"8": "old", "9": "live"})
        self.assertEqual(career["playerHistory"], {"5": []})


    def test_filed_medical_reports_precede_live_reports_and_check_their_count(self):
        closed = [{"year": 2026, "week": 5}, {"year": 2026, "week": 8}]
        pending = [{"year": 2027, "week": 2}]
        page = plistlib.dumps(closed, fmt=plistlib.FMT_BINARY)
        checksum = ((page_checksum(page) ^ len(closed)) * 1099511628211) & 0xffffffffffffffff
        medical = {"bytes": page, "count": len(closed), "checksum": checksum}
        vault = {"cutoff": 2027, "injuries": {"3": pending}, "filedMedical": {"2": medical}}
        live = {"injuriesByPlayer": {"2": pending}}
        dynasty = {"live": plistlib.dumps(live), "pages": [], "players": 0}
        envelope = {"version": 8, "dynasty": dynasty}

        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "save.career"
            dynasty["vault"] = plistlib.dumps(vault, fmt=plistlib.FMT_BINARY)
            path.write_bytes(plistlib.dumps(envelope, fmt=plistlib.FMT_BINARY))
            self.assertEqual(read_career(path)["injuriesByPlayer"], {"2": closed + pending, "3": pending})

            medical["count"] += 1
            dynasty["vault"] = plistlib.dumps(vault, fmt=plistlib.FMT_BINARY)
            path.write_bytes(plistlib.dumps(envelope, fmt=plistlib.FMT_BINARY))
            with self.assertRaisesRegex(ValueError, "checksum"):
                read_career(path)

    def test_filed_transaction_year_merges_with_live_and_checks_its_count(self):
        old = [{"phase": "Season", "week": 19, "summary": "The club made a waiver claim."}]
        page = plistlib.dumps(old, fmt=plistlib.FMT_BINARY)
        checksum = ((page_checksum(page) ^ len(old)) * 1099511628211) & 0xffffffffffffffff
        transaction = {"bytes": page, "count": len(old), "checksum": checksum}
        vault = {"cutoff": 2027, "filedTransactions": {"2026": transaction}}
        live = {"market": {"transactionSeasons": {"2027": ["live"]}}}
        dynasty = {"live": plistlib.dumps(live), "pages": [], "players": 0}
        envelope = {"version": 7, "dynasty": dynasty}

        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "save.career"
            dynasty["vault"] = plistlib.dumps(vault, fmt=plistlib.FMT_BINARY)
            path.write_bytes(plistlib.dumps(envelope, fmt=plistlib.FMT_BINARY))
            market = read_career(path)["market"]
            self.assertEqual(market["transactionSeasons"], {"2026": old, "2027": ["live"]})

            transaction["count"] += 1
            dynasty["vault"] = plistlib.dumps(vault, fmt=plistlib.FMT_BINARY)
            path.write_bytes(plistlib.dumps(envelope, fmt=plistlib.FMT_BINARY))
            with self.assertRaisesRegex(ValueError, "checksum"):
                read_career(path)

    def test_filed_archives_keep_compressed_film_and_retired_records(self):
        lines = [{"year": 2025, "line": {"passYards": 850}}]
        retired = plistlib.dumps({"17": {"data": plistlib.dumps(lines), "firstYear": 2025, "lastYear": 2025}})
        key_plays = plistlib.dumps([{"id": 91}, {"id": 121}])
        film = {"header": {"year": 2026, "plays": []},
                "keyPlays": {"bytes": key_plays, "checksum": page_checksum(key_plays)}}
        vault, vault_size = compressed_plist({"cutoff": 2027, "filedFilm": [film], "padding": "x" * 520})
        page, page_size = compressed_plist({"21": [{"year": 2027, "description": "x" * 520}]})
        live = {"year": 2027, "filmArchive": [{"year": 2027}]}
        dynasty = {"live": plistlib.dumps(live), "pages": [page], "players": 2,
                   "expandedPages": {"0": page_size}, "vault": vault, "expandedVault": vault_size,
                   "retiredHistory": {"payload": retired, "checksum": page_checksum(retired)}}
        envelope = {"version": 6, "dynasty": dynasty}

        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "save.career"
            path.write_bytes(plistlib.dumps(envelope, fmt=plistlib.FMT_BINARY))
            career = read_career(path)
            without_history = read_career(path, include_history=False)
            self.assertEqual(without_history["filmArchive"], career["filmArchive"])
            self.assertNotIn("playerHistory", without_history)
            dynasty["retiredHistory"]["checksum"] ^= 1
            path.write_bytes(plistlib.dumps(envelope, fmt=plistlib.FMT_BINARY))
            with self.assertRaisesRegex(ValueError, "checksum"):
                read_career(path)
            dynasty["expandedVault"] += 1
            path.write_bytes(plistlib.dumps(envelope, fmt=plistlib.FMT_BINARY))
            with self.assertRaisesRegex(ValueError, "stored size"):
                read_career(path, include_history=False)

        self.assertEqual(career["filmArchive"], [{"year": 2026, "plays": [{"id": 91}, {"id": 121}]}, {"year": 2027}])
        self.assertEqual(career["playerHistory"]["17"], lines)
        self.assertEqual(career["playerHistory"]["21"][0]["year"], 2027)


if __name__ == "__main__":
    unittest.main()
