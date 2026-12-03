import plistlib
import unittest
from collections import Counter, defaultdict

from audit_simulation import audit, record_bracket, record_catch_point


class CoverageAccountingTests(unittest.TestCase):
    def test_assignment_and_intervention_have_separate_counts(self):
        chart = {"receiverID": 83, "safetyID": 24}
        play = {"id": 12, "offensiveUnit": [7, 83, 11], "defensiveUnit": [22, 24], "firstReadID": 83,
                "kind": "incompletion", "targetID": 83, "pass": {"bracket": chart, "catchPointDefenderID": 24, "breakupByID": 24}}
        totals = Counter()
        record_bracket(totals, play)
        record_bracket(totals, {**play, "targetID": 11, "kind": "completion", "pass": {"bracket": chart}})
        record_bracket(totals, {**play, "targetID": None, "pass": {"bracket": {**chart, "declinedOutlet": True}, "result": "thrownAway"}})
        record_bracket(totals, {**play, "pass": {}})
        self.assertEqual((totals["assigned_dropbacks"], totals["bracketed_first_read_threw_elsewhere"],
                          totals["targets_to_bracketed_receiver"], totals["help_defender_breakups"], totals["checkdowns_declined"]),
                         (3, 1, 1, 1, 1))
        for broken in ({**play, "targetID": 11}, {**play, "defensiveUnit": [22]}, {**play, "offensiveUnit": [7]},
                       {**play, "pass": {"bracket": chart, "blitz": {"rusherID": 24}}},
                       {**play, "pass": {"bracket": chart, "breakupByID": 24}},
                       {**play, "pass": {"bracket": {**chart, "declinedOutlet": True}, "result": "thrownAway"}}):
            with self.subTest(broken=broken), self.assertRaises(ValueError):
                record_bracket(None, broken)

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

    def test_a_pass_batted_at_the_line_credits_the_batter_and_the_actual_catcher(self):
        rows = defaultdict(Counter)
        play = {"id": 31, "kind": "incompletion", "coverID": 6, "targetID": 4, "defensiveUnit": [2, 3, 6]}
        tip = {"batterID": 2, "lane": "Interior", "spot": -0.6, "width": 1.1}
        record_catch_point(rows, {**play, "pass": {"lineDeflection": tip, "breakupByID": 2, "breakupContact": "At the line"}})
        record_catch_point(rows, {**play, "kind": "interception", "defenderID": 3, "pass": {"lineDeflection": {**tip, "catcherID": 3}}})
        record_catch_point(rows, {**play, "kind": "interception", "defenderID": 2, "pass": {"lineDeflection": {**tip, "catcherID": 2}}})
        self.assertEqual(rows["No nearest defender recorded"]["targets"], 3)
        for wrong in ({**play, "pass": {"lineDeflection": tip, "breakupByID": 6}},
                      {**play, "pass": {"lineDeflection": {**tip, "catcherID": 3}, "breakupByID": 2}},
                      {**play, "kind": "interception", "defenderID": 6, "pass": {"lineDeflection": {**tip, "catcherID": 3}}},
                      {**play, "kind": "completion", "pass": {"lineDeflection": tip}},
                      {**play, "pass": {"lineDeflection": {**tip, "batterID": 99}, "breakupByID": 99}},
                      {**play, "pass": {"lineDeflection": tip, "breakupByID": 2, "catchPointDefenderID": 6}}):
            with self.subTest(play=wrong), self.assertRaises(ValueError):
                record_catch_point(rows, wrong)

    def test_an_underthrown_adjustment_is_an_open_deep_route_caught_dropped_or_knocked_away(self):
        rows = defaultdict(Counter)
        play = {"id": 21, "kind": "completion", "coverID": 6, "targetID": 4, "defensiveUnit": [6, 7]}
        film = {"target": "downfield", "targetAirYards": 19, "cameBackYards": 3, "catchPointDefenderID": 6}
        record_catch_point(rows, {**play, "pass": film})
        record_catch_point(rows, {**play, "kind": "incompletion", "pass": {**film, "drop": True}})
        record_catch_point(rows, {**play, "kind": "incompletion", "pass": {**film, "breakupByID": 6}})
        self.assertEqual(rows["Primary defender"]["came_back_for_underthrown_ball"], 3)
        for wrong in ({**film, "cameBackYards": 0}, {**film, "targetAirYards": 15}, {**film, "target": "underneath"},
                      {k: v for k, v in film.items() if k != "targetAirYards"}):
            with self.subTest(film=wrong), self.assertRaises(ValueError):
                record_catch_point(rows, {**play, "pass": wrong})
        for kind in ("interception", "incompletion"):
            with self.subTest(kind=kind), self.assertRaises(ValueError):
                record_catch_point(rows, {**play, "kind": kind, "defenderID": 6, "pass": film})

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
