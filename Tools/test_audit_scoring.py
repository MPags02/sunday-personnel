import unittest

from audit_simulation import archived_quarter_scores


class ArchivedScoringTests(unittest.TestCase):
    def test_touchdown_and_opposing_try_return_credit_both_clubs_in_the_same_quarter(self):
        # Laurel City at Cascade Ridge. The fourth-quarter TD tied it and Barker's return won it.
        home, away = 18, 27
        plays = [
            {"quarter": quarter, "clubID": club, "points": points}
            for quarter, club, points in [
                (1, away, 7), (1, away, 7), (2, home, 7), (2, away, 3), (2, home, 7),
                (3, home, 7), (4, away, 7), (4, away, 3), (4, home, 6),
            ]
        ]
        plays[-1]["defensiveTryReturn"] = {"clubID": away, "returnerID": 2736, "source": "blockedKick"}
        scores = archived_quarter_scores({"plays": plays})
        self.assertEqual([scores[home, q] for q in range(1, 5)], [0, 14, 7, 6])
        self.assertEqual([scores[away, q] for q in range(1, 5)], [14, 3, 0, 12])
        self.assertEqual(sum(scores[home, q] for q in range(1, 5)), 27)
        self.assertEqual(sum(scores[away, q] for q in range(1, 5)), 29)

        del plays[-1]["defensiveTryReturn"]
        legacy = archived_quarter_scores({"plays": plays})
        self.assertEqual(legacy[home, 4], 6)
        self.assertEqual(legacy[away, 4], 10)


if __name__ == "__main__":
    unittest.main()
