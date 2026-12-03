import unittest

from audit_simulation import audit_plays, field_goal_block_problem


KICKING, RUSHING = 1, 2
PROTECTION = list(range(100, 111))
RUSH = list(range(200, 211))


def blocked_kick(**block):
    chart = {"blockerID": 203, "protectorID": 109, "lane": "Off the edge", "crossedLine": False,
             "looseSpot": 62, "recovererID": 203, "recoveringClubID": RUSHING, "returnYards": 0}
    chart.update(block)
    return {"id": 0, "quarter": 2, "seconds": 400, "offenseID": KICKING, "down": 4, "toGo": 6, "spot": 70,
            "kind": "missedKick", "yards": 0, "carrierID": 100, "offensiveUnit": PROTECTION,
            "defensiveUnit": RUSH, "points": 0, "fieldGoalBlock": chart}


class BlockedFieldGoalTests(unittest.TestCase):
    def test_a_charted_block_and_fall_on_recovery_is_consistent(self):
        self.assertIsNone(field_goal_block_problem(blocked_kick()))

    def test_a_return_to_the_goal_line_must_score_for_the_defense(self):
        returned = blocked_kick(returnYards=62)
        self.assertEqual(field_goal_block_problem(returned), "the return and the touchdown disagree")
        returned.update(points=6, scoringTeam=RUSHING)
        self.assertIsNone(field_goal_block_problem(returned))

    def test_the_blocker_must_be_on_the_rush_and_the_kick_must_count_as_a_miss(self):
        self.assertEqual(field_goal_block_problem(blocked_kick(blockerID=105)), "the blocker was not on the rush unit")
        made = blocked_kick()
        made["kind"] = "fieldGoal"
        self.assertEqual(field_goal_block_problem(made), "a blocked field goal is filed as a make")

    def test_a_ball_that_fell_past_the_line_has_no_recovery_or_return(self):
        crossed = blocked_kick(crossedLine=True, recovererID=None, looseSpot=80)
        self.assertIsNone(field_goal_block_problem(crossed))
        crossed["fieldGoalBlock"]["returnYards"] = 4
        self.assertEqual(field_goal_block_problem(crossed), "a kick that fell past the line was recovered and returned")

    def test_the_kicking_team_cannot_return_its_own_block(self):
        kept = blocked_kick(recovererID=101, recoveringClubID=KICKING, returnYards=3)
        self.assertEqual(field_goal_block_problem(kept), "the kicking team returned its own blocked kick")

    def test_box_lines_reconcile_with_the_block_and_the_kicker_keeps_his_attempt(self):
        play = blocked_kick(returnYards=62)
        play.update(points=6, scoringTeam=RUSHING)
        box = {str(player): {"snaps": 1, "specialSnaps": 1} for player in PROTECTION + RUSH}
        box["100"].update(fieldGoalAttempts=1, kickScoring={"blockedFieldGoals": 1})
        box["203"]["kickBlocks"] = {"blocks": 1, "recoveries": 1, "returnYards": 62, "touchdowns": 1}
        game = {"homeID": KICKING, "awayID": RUSHING, "homePoints": 0, "awayPoints": 6, "events": [play],
                "players": box, "playedFixture": {"scheduled": {"id": 0}}}
        audit_plays(game, {q: {"pass": 0, "run": 0} for q in range(1, 6)}, {})
        box["203"]["kickBlocks"]["touchdowns"] = 0
        with self.assertRaisesRegex(ValueError, "kickBlockTD"):
            audit_plays(game, {q: {"pass": 0, "run": 0} for q in range(1, 6)}, {})


if __name__ == "__main__":
    unittest.main()
