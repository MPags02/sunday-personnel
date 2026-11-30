import unittest

from audit_simulation import sack_credits


class SackFinishAuditTests(unittest.TestCase):
    def test_first_pressure_solo_and_shared_finishes(self):
        film = {"result": "sacked", "pressured": True, "pressureTime": 2.2, "actionTime": 2.5,
                "otherRush": {"rusherID": 9}, "additionalPressures": [{"rusherID": 9, "arrival": 2.52}],
                "sackFinish": {"firstID": 7, "firstContact": 2.5, "sharedID": 9,
                               "sharedContact": 2.59, "securedAt": 2.67}}
        play = {"id": 23, "defenderID": 7, "rusherID": 7, "defensiveUnit": [7, 8, 9], "pass": film}
        self.assertEqual(sack_credits(play), {7: 0.5, 9: 0.5})
        self.assertEqual(sack_credits({"id": 24, "defenderID": 7}), {7: 1})
        solo = {**film, "additionalPressures": [], "sackFinish": {"firstID": 7, "firstContact": 2.5, "securedAt": 2.67}}
        self.assertEqual(sack_credits({**play, "pass": solo}), {7: 1})
        for patch in ({"firstID": 8}, {"sharedID": 7}, {"sharedID": 12}, {"sharedContact": 2.67},
                      {"firstContact": 2.1}, {"securedAt": 2.4}):
            with self.subTest(patch=patch), self.assertRaises(ValueError):
                sack_credits({**play, "pass": {**film, "sackFinish": {**film["sackFinish"], **patch}}})
        with self.assertRaises(ValueError):
            sack_credits({**play, "pass": {**film, "additionalPressures": []}})
