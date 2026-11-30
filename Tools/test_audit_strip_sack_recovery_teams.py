import unittest

from compare_nfl_strip_sack_recoverers import recovery


class StripSackRecoveryTeamsTests(unittest.TestCase):
    def test_displacement_and_return_yards_are_separate(self):
        play = dict(fumble_recovery_1_player_id="G", fumble_recovery_1_team="BUF",
                    posteam="BUF", fumbled_1_player_id="QB", fumble_recovery_1_yards="0.0")
        after, direction, counts = recovery(play, -2, {"G": "OL"})
        self.assertEqual((after, direction), ("zero", "backward"))
        self.assertEqual(counts["own/OL"], 1)
        self.assertEqual(counts["fumbler_recovers"], 0)
        play.update(fumble_recovery_1_player_id="DB", fumble_recovery_1_team="NYJ",
                    forced_fumble_player_1_player_id="DB", fumble_recovery_1_yards="11")
        after, direction, counts = recovery(play, 0, {"DB": "DB"})
        self.assertEqual((after, direction), ("moved", "same"))
        self.assertEqual((counts["opponent/DB"], counts["forcer_recovers"]), (1, 1))

    def test_preserves_unknown_position_and_return_yards(self):
        play = dict(fumble_recovery_1_player_id="QB", fumble_recovery_1_team="BUF",
                    posteam="BUF", fumbled_1_player_id="QB", fumble_recovery_1_yards="NA")
        after, direction, counts = recovery(play, 3, {})
        self.assertEqual((after, direction), ("unknown", "forward"))
        self.assertEqual((counts["own/unknown"], counts["fumbler_recovers"]), (1, 1))
