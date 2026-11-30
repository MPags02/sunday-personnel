import unittest

from audit_simulation import drafted_receiver_careers, drafted_workloads


class DraftWorkloadTests(unittest.TestCase):
    def test_receivers_followed_through_year_six_include_unused_picks_and_lost_roles(self):
        def pick(name, slot, year=2027):
            return {"athlete": {"name": name, "position": "WR"}, "collegeClassYear": year, "draftSlot": slot}
        career = {"draftArchive": {"1": pick("Starter", 9), "2": pick("Late starter", 30),
                                  "3": pick("Unused", 97), "4": pick("Current rookie", 12, 2032),
                                  "5": pick("Undrafted", None)}}
        weekly = {year: {} for year in range(2027, 2033)}
        weekly[2030] = {"1": (125, 1002)}
        weekly[2031] = {"2": (51, 672)}
        weekly[2032] = {"1": (1, -2)}
        result = drafted_receiver_careers(career, weekly)
        self.assertEqual(result["players"].keys(), {"1", "2", "3"})
        self.assertEqual(result["players"]["1"]["receiving_yards"], [0, 0, 0, 1002, 0, -2])
        self.assertEqual(result["players"]["3"]["targets"], [0] * 6)
        band = result["by_position_and_pick"]["WR picks 1–32"]
        self.assertEqual(band["players_at_threshold_by_year"], [0, 0, 0, 1, 1, 0])
        self.assertEqual(band["lost_threshold_from_year_four_to_five"], 1)
        self.assertEqual(band["first_reached_threshold_after_year_two"], 2)
        self.assertEqual(band["1000_yards_in_any_season"], 1)
        del weekly[2029]
        self.assertFalse(drafted_receiver_careers(career, weekly)["players"])

    def test_complete_rookie_windows_include_unused_picks_and_keep_season_order(self):
        def pick(position, year, slot):
            return {"athlete": {"position": position, "name": position + str(slot)},
                    "collegeClassYear": year, "draftSlot": slot}
        career = {"draftArchive": {"1": pick("QB", 2030, 33), "2": pick("QB", 2030, 96),
                                  "3": pick("RB", 2030, 97), "4": pick("QB", 2031, 1),
                                  "5": pick("RB", 2030, None), "6": pick("WR", 2030, 20)}}
        weekly = {2030: {"3": (0, 150, 0, 610)}, 2031: {"1": (200, 12, 1403, 59)},
                  2032: {"1": (198, 11, 1244, 47)}, 2033: {}}
        report = drafted_workloads(career, weekly)
        self.assertEqual(set(report["players"]), {"1", "2", "3"})
        self.assertEqual(report["players"]["1"]["passing_yards"], [0, 1403, 1244, 0])
        self.assertEqual(report["players"]["1"]["first_season_reaching_threshold"], 2)
        self.assertEqual(report["players"]["3"]["carries"], [150, 0, 0, 0])
        band = report["by_position_and_pick"]["QB picks 33–96"]
        self.assertEqual((band["picks"], band["never_reached_threshold"]), (2, 1))
        self.assertEqual(band["players_at_threshold_by_year"], [0, 1, 0, 0])
        del weekly[2031]
        self.assertFalse(drafted_workloads(career, weekly)["players"])
