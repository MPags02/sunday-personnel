import unittest

from audit_simulation import audit_plays, punt_block_problem


KICKING, RETURNING = 1, 2
PUNT_UNIT = list(range(100, 111))
RETURN_UNIT = list(range(200, 211))


def blocked_punt(**block):
    chart = {"blockerID": 207, "protectorID": 105, "rushers": 8, "crossedLine": False, "looseSpot": 22,
             "recovererID": 207, "recoveringClubID": RETURNING, "returnYards": 0, "kickingClubID": KICKING}
    chart.update(block)
    return {"id": 0, "quarter": 2, "seconds": 400, "offenseID": KICKING, "down": 4, "toGo": 6, "spot": 32,
            "kind": "punt", "yards": 0, "carrierID": 100, "offensiveUnit": PUNT_UNIT,
            "defensiveUnit": RETURN_UNIT, "points": 0, "puntBlock": chart}


class BlockedPuntTests(unittest.TestCase):
    def test_a_block_and_fall_on_recovery_is_consistent(self):
        self.assertIsNone(punt_block_problem(blocked_punt()))

    def test_a_return_to_the_goal_line_must_score_for_the_return_team(self):
        returned = blocked_punt(returnYards=22)
        self.assertEqual(punt_block_problem(returned), "the return and the touchdown disagree")
        returned.update(points=6, scoringTeam=RETURNING)
        self.assertIsNone(punt_block_problem(returned))

    def test_a_ball_dead_in_the_kicking_teams_end_zone_is_a_safety(self):
        out = blocked_punt(looseSpot=0, recovererID=None, recoveringClubID=KICKING)
        self.assertEqual(punt_block_problem(out), "the end zone and the safety disagree")
        out.update(points=2, scoringTeam=RETURNING)
        self.assertIsNone(punt_block_problem(out))
        recovered = blocked_punt(looseSpot=0, recovererID=207)
        recovered.update(points=6, scoringTeam=RETURNING)
        self.assertIsNone(punt_block_problem(recovered))

    def test_the_blocker_must_be_on_the_return_unit_and_the_kick_not_fielded(self):
        self.assertEqual(punt_block_problem(blocked_punt(blockerID=105)), "the blocker was not on the return unit")
        fielded = blocked_punt()
        fielded["returnerID"] = 200
        self.assertEqual(punt_block_problem(fielded), "a blocked punt was also fielded")

    def test_a_ball_that_fell_past_the_line_has_no_recovery_or_return(self):
        crossed = blocked_punt(crossedLine=True, recovererID=None, looseSpot=40)
        self.assertIsNone(punt_block_problem(crossed))
        crossed["puntBlock"]["returnYards"] = 4
        self.assertEqual(punt_block_problem(crossed), "a punt that fell past the line was recovered and returned")

    def test_box_lines_reconcile_with_the_block(self):
        play = blocked_punt(returnYards=22)
        play.update(points=6, scoringTeam=RETURNING)
        box = {str(player): {"snaps": 1, "specialSnaps": 1} for player in PUNT_UNIT + RETURN_UNIT}
        box["207"]["kickBlocks"] = {"blocks": 1, "recoveries": 1, "returnYards": 22, "touchdowns": 1, "punts": 1}
        game = {"homeID": KICKING, "awayID": RETURNING, "homePoints": 0, "awayPoints": 6, "events": [play],
                "players": box, "playedFixture": {"scheduled": {"id": 0}}}
        audit_plays(game, {q: {"pass": 0, "run": 0} for q in range(1, 6)}, {})
        box["207"]["kickBlocks"]["punts"] = 0
        with self.assertRaisesRegex(ValueError, "kickBlockPunts"):
            audit_plays(game, {q: {"pass": 0, "run": 0} for q in range(1, 6)}, {})


if __name__ == "__main__":
    unittest.main()
