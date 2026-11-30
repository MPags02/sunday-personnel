import unittest

from audit_simulation import drafted_workloads


class DraftWorkloadTests(unittest.TestCase):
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
