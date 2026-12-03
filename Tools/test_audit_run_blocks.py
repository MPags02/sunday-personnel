import unittest

from audit_simulation import check_run_blocks


class RunBlockAuditTests(unittest.TestCase):
    def handoff(self, blocks, **play):
        return {"events": [{"id": 4, "kind": "run", "handoffConcept": "Wide zone", "carrierID": 28, "passerID": 11, "offensiveUnit": [11, 28, 70, 71, 72, 88],
                            "defensiveUnit": [91, 92, 52, 54], "runBlocks": blocks, **play}]}

    def test_each_player_is_charted_once_inside_his_unit(self):
        good = [{"blockerID": 70, "defenderID": 91, "kind": "edge"}, {"blockerID": 71, "defenderID": 92, "kind": "combo"},
                {"blockerID": 72, "defenderID": 52, "kind": "climb"}, {"blockerID": 88, "defenderID": 54, "kind": "climb"}]
        check_run_blocks(self.handoff(good))
        check_run_blocks({"events": [{"id": 1, "kind": "completion"}]})
        bad = {
            "two blocks": good[:1] + [{"blockerID": 70, "defenderID": 52, "kind": "climb"}],
            "two blocks ": good[:1] + [{"blockerID": 71, "defenderID": 91, "kind": "combo"}],
            "outside": [{"blockerID": 70, "defenderID": 99, "kind": "edge"}],
            "carrier": [{"blockerID": 28, "defenderID": 91, "kind": "edge"}],
            "unknown": [{"blockerID": 70, "defenderID": 91, "kind": "trap"}],
        }
        messages = {"two blocks": "two run blocks", "two blocks ": "two run blocks", "outside": "outside the participating",
                    "carrier": "carrier or passer", "unknown": "Unknown run block"}
        for name, blocks in bad.items():
            with self.assertRaisesRegex(ValueError, messages[name]):
                check_run_blocks(self.handoff(blocks))
        with self.assertRaisesRegex(ValueError, "not a handoff"):
            check_run_blocks(self.handoff(good, sneak={"x": 1}))
        with self.assertRaisesRegex(ValueError, "not a handoff"):
            check_run_blocks(self.handoff(good, handoffConcept=None))


if __name__ == "__main__":
    unittest.main()
