import unittest

from compare_nfl_strip_sack_spots import chart


def play(description, **changes):
    row = dict(season_type="REG", play_type="pass", sack="1", fumble="1",
               passer_player_id="qb", fumbled_1_player_id="qb", fumbled_1_team="BUF",
               fumbled_2_player_id="", posteam="BUF", defteam="ARI",
               fumble_recovery_1_team="ARI", fumble_recovery_1_player_id="def",
               desc=description)
    row.update(changes)
    return row


class StripSackSpotsTests(unittest.TestCase):
    def test_tracks_the_first_recovery_in_the_offenses_direction(self):
        self.assertEqual(chart(play("J.Allen sacked at ARI 30. FUMBLES, RECOVERED by ARI-D.Robinson at ARI 29. Return to BUF 47.")), 1)
        self.assertEqual(chart(play("J.Allen sacked at BUF 49. FUMBLES, and recovers at 50.")), 1)
        self.assertEqual(chart(play("J.Allen sacked at 50. FUMBLES, RECOVERED by BUF-C.McGovern at BUF 48.")), -2)
        self.assertEqual(chart(play("J.Allen sacked at ARI 30. FUMBLES, and recovers at ARI 30.")), 0)

    def test_does_not_invent_a_recovery_mark(self):
        desc = "J.Allen sacked at ARI 30. FUMBLES, RECOVERED by ARI-D.Robinson at ARI 29."
        for changes in [dict(penalty="1"), dict(fumbled_2_player_id="another"),
                        dict(fumble_recovery_1_player_id=""), dict(fumbled_1_player_id="another")]:
            self.assertIsNone(chart(play(desc, **changes)))
        for text in [desc.replace("at ARI 29", "in end zone"), desc + " Ruling reversed.",
                     desc.replace("at ARI 29", "at KC 29"), desc.replace(" at ARI 29", "")]:
            self.assertIsNone(chart(play(text)))


if __name__ == "__main__":
    unittest.main()
