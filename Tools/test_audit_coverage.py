import plistlib
import unittest
from collections import Counter, defaultdict

from audit_simulation import audit, record_catch_point


class CoverageAccountingTests(unittest.TestCase):
    def test_nearest_and_assigned_defenders_follow_the_actual_target(self):
        rows = defaultdict(Counter)
        play = {"id": 11, "kind": "incompletion", "coverID": 6, "targetID": 4, "defensiveUnit": [6, 7, 8]}
        film = {"catchPointDefenderID": 7, "breakupByID": 7}
        record_catch_point(rows, {**play, "pass": film})
        record_catch_point(rows, {**play, "pass": {**film, "secondRead": {"targeted": True, "defenderID": 7}}})
        record_catch_point(rows, {**play, "kind": "completion", "pass": {"target": "outlet", "catchPointDefenderID": 8,
                                                                         "outletCoverage": {"defenderID": 8}}})
        record_catch_point(rows, {**play, "kind": "interception", "defenderID": 8, "pass": {"catchPointDefenderID": 8}})
        record_catch_point(rows, {**play, "pass": {}})
        self.assertEqual(rows["Help defender"], {"targets": 2, "catches": 0, "interceptions": 1, "breakups": 1})
        self.assertEqual(rows["Primary defender"], {"targets": 2, "catches": 1, "interceptions": 0, "breakups": 1})
        self.assertEqual(rows["No nearest defender recorded"]["targets"], 1)
        for wrong in ({**play, "kind": "completion", "pass": film}, {**play, "pass": {**film, "breakupByID": 6}},
                      {**play, "kind": "interception", "defenderID": 6, "pass": {"catchPointDefenderID": 7}},
                      {**play, "pass": {"catchPointDefenderID": 99}}):
            with self.subTest(play=wrong), self.assertRaises(ValueError):
                record_catch_point(rows, wrong)

    def test_an_interception_counts_once_in_passes_defended(self):
        box = {"defensiveInterceptions": {"7": 1}, "passesDefended": {"7": 3, "8": 1}}
        game = {"year": 2026, "week": 1, "fixture": 3, "home": 0, "away": 1, "homePlayers": [7], "awayPlayers": [8],
                "homePoints": 0, "awayPoints": 0, "counts": plistlib.dumps(box)}
        career = {"year": 2026, "history": [], "schedule": [{"id": 3, "week": 1, "homeScore": 0, "awayScore": 0}],
                  "leagueGameStats": [game], "statistics": {"7": {"interceptionsMade": 1, "passBreakups": 2},
                                                            "8": {"passBreakups": 1}}}
        self.assertEqual(audit(career)["accounting_errors"], {})
        career["statistics"]["7"]["passBreakups"] += 1
        self.assertEqual(audit(career)["accounting_errors"], {"weekly / season passesDefended": 1})
