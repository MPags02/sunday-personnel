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

    def test_the_fumbling_teams_advance_reconciles_apart_and_only_the_fumbler_can_advance_late(self):
        def run(recoverer, **play):
            return {"id": 12, "kind": "run", "offensiveUnit": [11, 28, 70], "defensiveUnit": [91, 52], "down": 2,
                    "quarter": 1, "seconds": 600, **play,
                    "contactFumble": {"carrierID": 28, "forcedBy": 91, "recoveredBy": recoverer, "lost": False, "travel": 1,
                                      "advance": 6}}
        box = {"28": {"contactFumbles": {"fumbles": 1}}, "91": {"contactFumbles": {"forced": 1}},
               "70": {"contactFumbles": {"ownRecoveries": 1, "recoveryYards": 6}}}
        ledger = {}
        record_scrimmage_fumbles(ledger, {"players": box, "events": [run(70)]})
        self.assertEqual(ledger["designed_run"], {"opportunities": 1, "fumbles": 1, "named_force": 1, "own_recovery": 1,
                                                  "own_recovery_yards": 6})
        for late in ({"down": 4}, {"quarter": 2, "seconds": 120}, {"quarter": 4, "seconds": 45}, {"quarter": 5, "seconds": 90}):
            with self.assertRaisesRegex(ValueError, "teammate advanced"):
                record_scrimmage_fumbles({}, {"players": box, "events": [run(70, **late)]})
        # Postseason overtime has its two-minute warning only in every second period.
        with self.assertRaisesRegex(ValueError, "teammate advanced"):
            record_scrimmage_fumbles({}, {"playedFixture": {"scheduled": {"week": 19}}, "players": box, "events": [run(70, quarter=6, seconds=90)]})
        record_scrimmage_fumbles({}, {"playedFixture": {"scheduled": {"week": 19}}, "players": box, "events": [run(70, quarter=5, seconds=90)]})
        # The fumbler himself can always advance it.
        own = {"28": {"contactFumbles": {"fumbles": 1, "ownRecoveries": 1, "recoveryYards": 6}}, "91": {"contactFumbles": {"forced": 1}}}
        record_scrimmage_fumbles({}, {"players": own, "events": [run(28, down=4)]})

    def test_interception_return_fumble_swaps_the_carrying_and_forcing_units(self):
        # The interceptor carries for the defense; the passing team's tackler forces and its chaser recovers.
        pick = {"id": 8, "kind": "interception", "offensiveUnit": [11, 82], "defensiveUnit": [24, 52],
                "contactFumble": {"carrierID": 24, "forcedBy": 82, "recoveredBy": 11, "lost": True}}
        box = {"24": {"contactFumbles": {"fumbles": 1, "lost": 1}}, "82": {"contactFumbles": {"forced": 1}},
               "11": {"contactFumbles": {"opponentRecoveries": 1}}}
        game = {"players": box, "events": [pick, {"id": 9, "kind": "interception"}]}
        ledger = {}
        record_scrimmage_fumbles(ledger, game)
        self.assertEqual(ledger["interception_return"],
                         {"opportunities": 2, "fumbles": 1, "opponent_recovery": 1, "named_force": 1})
        box["82"]["contactFumbles"]["forced"] = 0
        with self.assertRaisesRegex(ValueError, "82, forced"):
            record_scrimmage_fumbles({}, game)
        box["82"]["contactFumbles"]["forced"] = 1
        pick["contactFumble"]["recoveredBy"] = 52
        with self.assertRaisesRegex(ValueError, "wrong club"):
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

    def test_a_quarterback_who_loses_the_snap_fumbles_unforced(self):
        snap = {"id": 8, "kind": "abortedSnap", "offensiveUnit": [11, 28], "defensiveUnit": [91, 52],
                "contactFumble": {"carrierID": 11, "recoveredBy": 52, "lost": True, "travel": 0, "advance": 0}}
        box = {"11": {"contactFumbles": {"fumbles": 1, "lost": 1}}, "52": {"contactFumbles": {"opponentRecoveries": 1}}}
        ledger = {}
        record_scrimmage_fumbles(ledger, {"players": box, "events": [snap]})
        self.assertEqual(ledger["aborted_snap"], {"opportunities": 1, "fumbles": 1, "opponent_recovery": 1})
        snap["contactFumble"]["forcedBy"] = 91
        box["91"] = {"contactFumbles": {"forced": 1}}
        with self.assertRaisesRegex(ValueError, "outside the participating units"):
            record_scrimmage_fumbles({}, {"players": box, "events": [snap]})

    def test_an_interceptors_fumble_reconciles_with_the_clubs_swapped(self):
        pick = {"id": 8, "kind": "interception", "offensiveUnit": [11, 82, 70], "defensiveUnit": [24, 52], "points": 6,
                "contactFumble": {"carrierID": 24, "forcedBy": 70, "recoveredBy": 82, "lost": True, "travel": -1, "advance": 40}}
        kept = {"id": 9, "kind": "interception", "offensiveUnit": [11, 82, 70], "defensiveUnit": [24, 52],
                "contactFumble": {"carrierID": 24, "forcedBy": 82, "recoveredBy": 52, "lost": False, "travel": 2}}
        box = {"24": {"contactFumbles": {"fumbles": 2, "lost": 1}}, "70": {"contactFumbles": {"forced": 1}},
               "82": {"contactFumbles": {"forced": 1, "opponentRecoveries": 1, "recoveryYards": 40, "recoveryTouchdowns": 1}},
               "52": {"contactFumbles": {"ownRecoveries": 1}}}
        ledger = {}
        record_scrimmage_fumbles(ledger, {"players": box, "events": [pick, kept]})
        self.assertEqual(ledger["interception_return"],
                         {"opportunities": 2, "fumbles": 2, "named_force": 2, "opponent_recovery": 1, "own_recovery": 1,
                          "recovery_yards": 40, "recovery_touchdowns": 1})
        kept["contactFumble"]["recoveredBy"] = 11
        with self.assertRaisesRegex(ValueError, "wrong club"):
            record_scrimmage_fumbles({}, {"players": box, "events": [pick, kept]})
        kept["contactFumble"]["recoveredBy"] = 52
        kept["contactFumble"]["forcedBy"] = 52
        with self.assertRaisesRegex(ValueError, "outside the participating units"):
            record_scrimmage_fumbles({}, {"players": box, "events": [pick, kept]})

    def test_a_punt_returners_fumble_counts_only_returned_punts(self):
        returned = {"id": 10, "kind": "punt", "offensiveUnit": [5, 40], "defensiveUnit": [22, 30], "returnerID": 22,
                    "returnYards": 7, "contactFumble": {"carrierID": 22, "forcedBy": 40, "recoveredBy": 5, "lost": True, "travel": 1}}
        fair = {"id": 11, "kind": "punt", "offensiveUnit": [5, 40], "defensiveUnit": [22, 30], "puntFairCatch": {"receiverID": 22}}
        muffed = {"id": 12, "kind": "punt", "offensiveUnit": [5, 40], "defensiveUnit": [22, 30], "returnerID": 22,
                  "returnYards": 0, "puntChart": {"muff": {"finish": "coverage", "recovererID": 40}}}
        box = {"22": {"contactFumbles": {"fumbles": 1, "lost": 1}}, "40": {"contactFumbles": {"forced": 1}},
               "5": {"contactFumbles": {"opponentRecoveries": 1}}}
        ledger = {}
        record_scrimmage_fumbles(ledger, {"players": box, "events": [returned, fair, muffed]})
        self.assertEqual(ledger["punt_return"], {"opportunities": 1, "fumbles": 1, "named_force": 1, "opponent_recovery": 1})
        returned["contactFumble"]["recoveredBy"] = 30
        with self.assertRaisesRegex(ValueError, "wrong club"):
            record_scrimmage_fumbles({}, {"players": box, "events": [returned]})
