import unittest

from audit_simulation import record_scrimmage_fumbles, recorded_tackle_credits


class FumbleAuditTests(unittest.TestCase):
    def test_caught_strip_preserves_its_opportunity_and_reconciles_recovery_separately(self):
        play = {"id": 1, "kind": "completion", "offensiveUnit": [11, 82], "defensiveUnit": [52, 91],
                "contactFumble": {"carrierID": 82, "forcedBy": 91, "recoveredBy": 52, "lost": True}}
        box = {"82": {"contactFumbles": {"fumbles": 1, "lost": 1}},
               "91": {"contactFumbles": {"forced": 1}}, "52": {"contactFumbles": {"opponentRecoveries": 1}}}
        game = {"players": box, "events": [play, {"id": 2, "kind": "sack"}, {"id": 3, "kind": "fumble"}]}
        ledger = {}
        record_scrimmage_fumbles(ledger, game)
        self.assertEqual(ledger["catch"], {"opportunities": 1, "fumbles": 1, "opponent_recovery": 1, "named_force": 1})
        self.assertEqual(ledger["sack"], {"opportunities": 1})
        self.assertEqual(ledger["designed_run"], {"opportunities": 1, "fumbles": 1, "opponent_recovery": 1})
        box["52"]["contactFumbles"]["opponentRecoveries"] = 0
        with self.assertRaisesRegex(ValueError, "52, opponentRecoveries"):
            record_scrimmage_fumbles({}, game)
        play["contactFumble"]["recoveredBy"] = 82
        with self.assertRaisesRegex(ValueError, "wrong club"):
            record_scrimmage_fumbles({}, game)

    def test_loose_ball_out_of_bounds_and_return_score_reconcile(self):
        out = {"id": 4, "kind": "sack", "offensiveUnit": [11, 70], "defensiveUnit": [91, 52],
               "contactFumble": {"carrierID": 11, "forcedBy": 91, "lost": False, "travel": -3, "outOfBounds": True}}
        scored = {"id": 5, "kind": "completion", "offensiveUnit": [11, 82], "defensiveUnit": [91, 52], "points": 6,
                  "scoringTeam": 3, "offenseID": 8,
                  "contactFumble": {"carrierID": 82, "forcedBy": 91, "recoveredBy": 52, "lost": True, "travel": 2, "advance": 41}}
        box = {"11": {"contactFumbles": {"fumbles": 1}}, "82": {"contactFumbles": {"fumbles": 1, "lost": 1}},
               "91": {"contactFumbles": {"forced": 2}},
               "52": {"contactFumbles": {"opponentRecoveries": 1, "recoveryYards": 41, "recoveryTouchdowns": 1}}}
        game = {"players": box, "events": [out, scored]}
        ledger = {}
        record_scrimmage_fumbles(ledger, game)
        self.assertEqual(ledger["sack"]["out_of_bounds"], 1)
        self.assertEqual((ledger["catch"]["recovery_yards"], ledger["catch"]["recovery_touchdowns"]), (41, 1))
        box["52"]["contactFumbles"]["recoveryTouchdowns"] = 0
        with self.assertRaisesRegex(ValueError, "52, recoveryTouchdowns"):
            record_scrimmage_fumbles({}, game)
        box["52"]["contactFumbles"]["recoveryTouchdowns"] = 1
        del out["contactFumble"]["outOfBounds"]
        with self.assertRaisesRegex(ValueError, "without a recoverer"):
            record_scrimmage_fumbles({}, game)

    def test_forcing_tackle_stands_when_the_loose_ball_is_returned_for_a_score(self):
        play = {"id": 6, "kind": "completion", "points": 6, "offensiveUnit": [82], "defensiveUnit": [91, 52],
                "tackle": {"playerID": 91},
                "contactFumble": {"carrierID": 82, "forcedBy": 91, "recoveredBy": 52, "lost": True, "advance": 30}}
        self.assertEqual(recorded_tackle_credits(play), ((91, "solo"),))
        del play["contactFumble"]
        with self.assertRaisesRegex(ValueError, "without a stop"):
            recorded_tackle_credits(play)

    def test_a_designed_runner_can_lose_the_ball_without_a_forcer(self):
        run = {"id": 7, "kind": "run", "offensiveUnit": [11, 28], "defensiveUnit": [91, 52],
               "contactFumble": {"carrierID": 28, "recoveredBy": 11, "lost": False, "travel": 1}}
        box = {"28": {"contactFumbles": {"fumbles": 1}}, "11": {"contactFumbles": {"ownRecoveries": 1}}}
        ledger = {}
        record_scrimmage_fumbles(ledger, {"players": box, "events": [run]})
        self.assertEqual(ledger["designed_run"], {"opportunities": 1, "fumbles": 1, "own_recovery": 1})
        run["kind"] = "completion"
        with self.assertRaisesRegex(ValueError, "outside the participating units"):
            record_scrimmage_fumbles({}, {"players": box, "events": [run]})
