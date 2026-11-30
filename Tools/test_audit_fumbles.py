import unittest

from audit_simulation import record_scrimmage_fumbles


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
