import unittest
from collections import Counter
from audit_simulation import record_scrimmage_fumbles, recorded_tackle_credits


class CarryFumbleCredits(unittest.TestCase):
    def test_offensive_recovery_on_an_unforced_run(self):
        event = {"kind": "run", "id": 8, "offensiveUnit": [22, 70],
                 "defensiveUnit": [91], "contactFumble":
                 {"carrierID": 22, "recoveredBy": 70, "lost": False}}
        players = {"22": {"contactFumbles": {"fumbles": 1}},
                   "70": {"contactFumbles": {"ownRecoveries": 1}}}
        ledger = {}
        record_scrimmage_fumbles(ledger, {"events": [event], "players": players})
        self.assertEqual(ledger["designed_run"], Counter(opportunities=1, fumbles=1, own_recovery=1))
        self.assertEqual(recorded_tackle_credits(event), ())
        event["tackle"] = {"playerID": 91}
        with self.assertRaisesRegex(ValueError, "forcing defender"):
            recorded_tackle_credits(event)

    def test_forcing_defender_can_assist_another_tackler(self):
        event = {"kind": "run", "id": 6, "defensiveUnit": [91, 52, 93],
                 "contactFumble": {"carrierID": 22, "forcedBy": 52, "recoveredBy": 93,
                                   "lost": True}, "tackle": {"playerID": 91, "assistID": 52}}
        self.assertEqual(recorded_tackle_credits(event), ((91, "withAssist"), (52, "assists")))
        event["tackle"] = {"playerID": 93}
        with self.assertRaisesRegex(ValueError, "forcing defender"):
            recorded_tackle_credits(event)
