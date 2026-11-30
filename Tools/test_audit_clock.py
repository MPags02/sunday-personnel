import unittest

from audit_simulation import late_game_possessions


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
