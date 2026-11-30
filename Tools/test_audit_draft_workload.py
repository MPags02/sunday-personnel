import unittest

from audit_simulation import (drafted_receiver_careers, drafted_workloads, productive_backs_after_year_four,
                              productive_quarterbacks_after_year_four)


class DraftWorkloadTests(unittest.TestCase):
    def test_a_four_thousand_yard_quarterback_can_miss_a_season_and_return(self):
        career = {"draftArchive": {"7": {"collegeClassYear": 2027, "draftSlot": 47,
                                         "athlete": {"position": "QB", "name": "Passer"}}}}
        seasonal = {2030: {"7": {"attempts": 589, "passYards": 4215}},
                    2031: {"7": {"snaps": 4}}, 2032: {"7": {"attempts": 31, "passYards": 202}}}
        weekly = {2030: {"7": (589, 31, 4215, 118)}, 2031: {"8": (450, 0, 3212, 0)},
                  2032: {"7": (31, 0, 202, 0)}}
        report = productive_quarterbacks_after_year_four(career, seasonal, weekly)
        self.assertEqual(report["players"]["7"]["attempts_years_4_to_6"], [589, 0, 31])
        self.assertEqual(report["players"]["7"]["year_five_recorded_snaps"], 4)
        self.assertEqual(report["no_attempts_in_year_five"], 1)
        self.assertEqual(report["no_attempts_in_either_following_season"], 0)
        weekly[2032]["7"] = (31, 0, 201, 0)
        self.assertEqual(productive_quarterbacks_after_year_four(career, seasonal, weekly)["eligible_quarterbacks"], 0)
        weekly[2032] = {"8": (0, 77, 0, 395)}
        seasonal[2032] = {}
        self.assertEqual(productive_quarterbacks_after_year_four(career, seasonal, weekly)["eligible_quarterbacks"], 0)

    def test_running_backs_can_lose_a_job_return_or_stay_on_special_teams(self):
        def draft(name, slot, position="RB"):
            return {"collegeClassYear": 2027, "draftSlot": slot, "athlete": {"position": position, "name": name}}
        career = {"draftArchive": {"1": draft("Returned", 115), "2": draft("No more carries", 18),
                                   "3": draft("Unsigned rookie", None), "4": draft("Quarterback", 3, "QB")}}
        seasonal = {2030: {str(i): {"rushes": 230, "rushYards": 1010} for i in range(1, 5)},
                    2031: {"1": {"snaps": 42}}, 2032: {"1": {"rushes": 90, "rushYards": 411}}}
        weekly = {2030: {str(i): (0, 230, 0, 1010) for i in range(1, 5)},
                  2031: {"6": (0, 2, 0, 4)}, 2032: {"1": (0, 90, 0, 411)}}
        report = productive_backs_after_year_four(career, seasonal, weekly)
        self.assertEqual(set(report["players"]), {"1", "2"})
        self.assertEqual(report["players"]["1"]["year_five_recorded_snaps"], 42)
        self.assertEqual(report["players"]["1"]["carries_years_4_to_6"], [230, 0, 90])
        self.assertEqual(report["no_carries_in_year_five"], 2)
        self.assertEqual(report["no_carries_in_either_following_season"], 1)
        seasonal[2031]["1"]["rushYards"] = -2
        self.assertEqual(set(productive_backs_after_year_four(career, seasonal, weekly)["players"]), {"2"})
        weekly[2031] = {}
        self.assertEqual(productive_backs_after_year_four(career, seasonal, weekly)["eligible_backs"], 0)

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
