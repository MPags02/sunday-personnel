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
            "two blocks ": good[:1] + [{"blockerID": 71, "defenderID": 91, "kind": "cutoff"}],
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

    def test_double_teams_chips_and_defenders_left_alone_by_the_call(self):
        combo = [{"blockerID": 71, "defenderID": 92, "kind": "combo"},
                 {"blockerID": 72, "defenderID": 92, "kind": "combo", "climbsTo": 52},
                 {"blockerID": 70, "defenderID": 91, "kind": "edge"},
                 {"blockerID": 88, "defenderID": 91, "kind": "chip", "climbsTo": 54}]
        check_run_blocks(self.handoff(combo))
        check_run_blocks(self.handoff(combo[:3], runUnblocked=[54]))
        cases = {
            "two run blocks": [combo[:2] + combo[3:] + [{"blockerID": 70, "defenderID": 92, "kind": "combo"}],  # three on one
                               combo[:3] + [{"blockerID": 88, "defenderID": 54, "kind": "chip", "climbsTo": 52}],
                               combo[:3] + [{"blockerID": 88, "defenderID": 52, "kind": "climb"}]],
            "Only a double team": [combo[:2] + [{"blockerID": 70, "defenderID": 91, "kind": "edge", "climbsTo": 54}]],
            "left unblocked": [combo],
        }
        for message, plays in cases.items():
            for blocks in plays:
                with self.assertRaisesRegex(ValueError, message):
                    check_run_blocks(self.handoff(blocks, runUnblocked=[54] if message == "left unblocked" else []))
        with self.assertRaisesRegex(ValueError, "without blocks"):
            check_run_blocks(self.handoff([], runUnblocked=[54]))

    def test_a_timed_block_is_engaged_before_it_is_shed(self):
        timed = [{"blockerID": 70, "defenderID": 91, "kind": "edge", "contactTenths": 3, "shedTenths": 21},
                 {"blockerID": 72, "defenderID": 52, "kind": "climb", "contactTenths": 9}]
        check_run_blocks(self.handoff(timed))
        check_run_blocks(self.handoff([{"blockerID": 71, "defenderID": 92, "kind": "combo", "contactTenths": 3},
                                       {"blockerID": 72, "defenderID": 92, "kind": "combo", "climbsTo": 52, "climbTenths": 8,
                                        "contactTenths": 12, "shedTenths": 25}]))
        for block in ({"climbTenths": 8, "contactTenths": 12}, {"climbsTo": 52, "climbTenths": 13, "contactTenths": 12, "kind": "combo"}):
            with self.assertRaisesRegex(ValueError, "climb timed"):
                check_run_blocks(self.handoff([{"blockerID": 70, "defenderID": 91, "kind": "edge", **block}]))
        for block in ({"contactTenths": 9, "shedTenths": 8}, {"shedTenths": 8}, {"contactTenths": -1},
                      {"contactTenths": 3, "shedTenths": 61}):
            with self.assertRaisesRegex(ValueError, "shed before it was engaged"):
                check_run_blocks(self.handoff([{"blockerID": 70, "defenderID": 91, "kind": "edge", **block}]))


if __name__ == "__main__":
    unittest.main()

    def test_a_helper_on_the_tackle_has_got_off_his_block(self):
        blocks = [{"blockerID": 70, "defenderID": 91, "kind": "edge", "contactTenths": 3, "shedTenths": 21},
                  {"blockerID": 71, "defenderID": 92, "kind": "combo", "contactTenths": 3},
                  {"blockerID": 72, "defenderID": 92, "kind": "combo", "climbsTo": 52, "climbTenths": 8, "contactTenths": 12}]
        check_run_blocks(self.handoff(blocks, tackle={"playerID": 54, "assistID": 91}))
        check_run_blocks(self.handoff(blocks, tackle={"playerID": 54}))
        # Untimed film says nothing about who was still blocked.
        check_run_blocks(self.handoff([{"blockerID": 71, "defenderID": 92, "kind": "edge"}], tackle={"playerID": 54, "assistID": 92}))
        for helper in (92, 52):
            with self.assertRaisesRegex(ValueError, "still blocked helped"):
                check_run_blocks(self.handoff(blocks, tackle={"playerID": 54, "assistID": helper}))
