import unittest

from audit_simulation import late_game_possessions, record_conversion_downs


class ConversionDownTests(unittest.TestCase):
    def test_target_depth_conversion_and_fourth_down_choices_follow_the_actual_snap(self):
        def snap(down, distance, kind, **fields):
            return {"quarter": 2, "offenseID": 1, "down": down, "toGo": distance,
                    "spot": 50, "kind": kind, **fields}
        game = {"homeID": 1, "awayID": 2, "events": [
            snap(3, 7, "completion", targetID=9, firstDown=True, **{"pass": {"targetAirYards": 3}}),
            snap(3, 10, "incompletion", targetID=9, **{"pass": {"targetAirYards": 10}}),
            snap(3, 7, "incompletion", targetID=9), snap(3, 7, "incompletion"),
            snap(3, 7, "incompletion", spike=True), snap(3, 7, "defensivePenalty", firstDown=True),
            snap(3, 7, "run", firstDown=True, personalFoul={"gaveFirstDown": True}),
            snap(4, 3, "completion", points=7, scoringTeam=1), snap(4, 3, "punt"),
            snap(4, 3, "missedKick"), snap(4, 3, "fieldGoal", scoringTeam=1, points=3),
            snap(4, 3, "run", quarter=4, spot=30)]}
        ledger = {"third_down": {}, "fourth_down": {}}
        record_conversion_downs(ledger, game)
        self.assertEqual(ledger["third_down"]["7–10"], {"plays": 5, "converted": 1, "targets_with_depth": 2,
                         "targets_at_sticks_or_beyond": 1, "converted_on_target_short_of_sticks": 1,
                         "targets_without_depth": 1})
        self.assertEqual(ledger["fourth_down"]["Q1–3 within 10"]["Own 40 to opponent 35"]["3–6"],
                         {"attempted_conversions": 1, "converted": 1, "punts": 1, "field_goal_attempts": 2})
        self.assertEqual(ledger["fourth_down"]["Other"]["Own 1–39"]["3–6"]["converted"], 0)


class LatePossessionTests(unittest.TestCase):
    def test_final_drive_keeps_its_passer_field_position_and_overtime_result(self):
        game = {"homeID": 1, "awayID": 2, "homePoints": 6, "awayPoints": 3,
                "playedFixture": {"scheduled": {"year": 2032, "fixture": 41}}, "events": [
                    {"quarter": 1, "offenseID": 2, "kind": "fieldGoal", "points": 3, "scoringTeam": 2},
                    {"quarter": 4, "offenseID": 1, "kind": "run", "seconds": 136, "down": 1, "spot": 42},
                    {"quarter": 4, "offenseID": 1, "kind": "completion", "seconds": 120, "down": 2, "spot": 45,
                     "passerID": 91, "yards": 18},
                    {"quarter": 4, "offenseID": 1, "kind": "sack", "seconds": 57, "down": 1, "spot": 63,
                     "passerID": 91, "yards": -5},
                    {"quarter": 4, "offenseID": 1, "kind": "fieldGoal", "seconds": 3, "down": 2, "spot": 58,
                     "points": 3, "scoringTeam": 1},
                    {"quarter": 5, "offenseID": 1, "kind": "fieldGoal", "points": 3, "scoringTeam": 1}]}
        drive, = late_game_possessions(game)
        self.assertTrue(drive["already_in_possession"])
        self.assertEqual((drive["start_clock"], drive["start_spot"], drive["start_down"]), (120, 45, 2))
        self.assertEqual((drive["deficit"], drive["end"], drive["ending_margin"], drive["final_margin"]),
                         (3, "Field goal", 0, 3))
        self.assertEqual(drive["passers"]["91"], {"dropbacks": 2, "attempts": 1, "completions": 1,
                                                   "sacks": 1, "yards": 18})

    def test_insufficient_field_goal_and_onside_recovery_start_separate_drives(self):
        game = {"homeID": 1, "awayID": 2, "homePoints": 3, "awayPoints": 7, "events": [
            {"quarter": 2, "offenseID": 2, "kind": "run", "points": 7, "scoringTeam": 2},
            {"quarter": 4, "offenseID": 1, "kind": "fieldGoal", "seconds": 96, "down": 4, "spot": 72,
             "points": 3, "scoringTeam": 1},
            {"quarter": 4, "offenseID": 2, "kind": "kickoff", "seconds": 90},
            {"quarter": 4, "offenseID": 1, "kind": "offensivePenalty", "seconds": 86, "down": 1, "spot": 47},
            {"quarter": 4, "offenseID": 1, "kind": "incompletion", "seconds": 1, "down": 4, "spot": 60,
             "passerID": 32, "detail": "Pass incomplete. Turnover on downs."}]}
        first, second = late_game_possessions(game)
        self.assertEqual((first["end"], first["ending_margin"]), ("Field goal", -4))
        self.assertFalse(second["already_in_possession"])
        self.assertEqual((second["end"], second["snaps"], second["deficit"]), ("Turnover on downs", 1, 4))

    def test_a_lost_strip_ends_the_drive_and_a_retained_one_continues_it(self):
        def snap(team, kind, seconds, down, **fields):
            return {"quarter": 4, "offenseID": team, "kind": kind, "seconds": seconds, "down": down, "spot": 50,
                    "yards": 0, **fields}
        lead = {"quarter": 1, "offenseID": 2, "kind": "fieldGoal", "points": 3, "scoringTeam": 2}
        takeover = snap(2, "kneel", 40, 1)
        for kind in ("completion", "sack", "scramble"):
            for down in (2, 4):
                for following in ([takeover], []):
                    with self.subTest(kind=kind, down=down, following=bool(following)):
                        strip = snap(1, kind, 70, down, contactFumble={"lost": True})
                        game = {"homeID": 1, "awayID": 2, "homePoints": 0, "awayPoints": 3,
                                "events": [lead, strip] + following}
                        drive, = late_game_possessions(game)
                        self.assertEqual((drive["club"], drive["end"], drive["snaps"]), (1, "Fumble", 1))
            with self.subTest(kind=kind, retained=True):
                strip = snap(1, kind, 70, 2, contactFumble={"lost": False})
                game = {"homeID": 1, "awayID": 2, "homePoints": 3, "awayPoints": 3, "events": [
                    lead, strip, snap(1, "fieldGoal", 20, 3, points=3, scoringTeam=1)]}
                drive, = late_game_possessions(game)
                self.assertEqual((drive["end"], drive["snaps"]), ("Field goal", 2))
