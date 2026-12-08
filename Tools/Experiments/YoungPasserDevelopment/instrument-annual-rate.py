"""Insert a process-local young passer rate switch into a scratch engine."""

from pathlib import Path
import sys


RATE_ARM = """    private static let studyHalvesAnnualPassingGrowth =
        ProcessInfo.processInfo.environment["SUNDAY_STUDY_HALF_PASSING_GAINS"] == "1"

"""
OFFICIAL = """            player.skills[keyPath: skill.key] = min(99, max(min(before[keyPath: skill.key], floor), next))
"""
TRIAL = """            let currentSkill = before[keyPath: skill.key]
            let trained = min(99, max(min(currentSkill, floor), next))
            if studyHalvesAnnualPassingGrowth, pos == .qb, (22...24).contains(player.age),
               trained > currentSkill, skill == .power || skill == .technique || skill == .awareness {
                player.skills[keyPath: skill.key] = currentSkill + (trained - currentSkill) / 2
            } else {
                player.skills[keyPath: skill.key] = trained
            }
"""
DEVELOPMENT = "enum DevelopmentWork {\n"


def instrument(development: str) -> str:
    if development.count(DEVELOPMENT) != 1 or development.count(OFFICIAL) != 1:
        raise ValueError("The expected annual development entry and final assignment must appear once")
    changed = development.replace(DEVELOPMENT, DEVELOPMENT + RATE_ARM).replace(OFFICIAL, TRIAL)
    restored = changed.replace(RATE_ARM, "").replace(TRIAL, OFFICIAL)
    if restored != development:
        raise ValueError("The trial must restore to the exact control source")
    return changed


if __name__ == "__main__":
    path = Path(sys.argv[1])
    path.write_text(instrument(path.read_text()))
