"""Make experiment-only engine copies with individual linebacker awareness paths disabled."""

from pathlib import Path
import sys


def replace_once(path, original, revised):
    source = path.read_text(encoding="utf-8")
    if source.count(original) != 1:
        raise ValueError(f"Expected one matching code block in {path.name}")
    path.write_text(source.replace(original, revised), encoding="utf-8")


def main():
    source, arm = Path(sys.argv[1]), sys.argv[2]
    allowed = {
        "released", "without-depth", "without-arrival", "without-both",
        "without-pursuit", "without-pursuit-depth-arrival", "without-handoff",
    }
    if arm not in allowed:
        raise ValueError(f"Unknown study arm: {arm}")

    if arm in {"without-arrival", "without-both", "without-pursuit-depth-arrival"}:
        replace_once(
            source / "RunFitArrival.swift",
            "            let reaction = 0.22 + (75 - player.skills.awareness) * 0.006 + draw.unit() * 0.22",
            "            let awareness = player.position == .lb ? 75 : player.skills.awareness\n"
            "            let reaction = 0.22 + (75 - awareness) * 0.006 + draw.unit() * 0.22",
        )

    if arm in {"without-depth", "without-both", "without-pursuit-depth-arrival"}:
        replace_once(
            source / "FootballGame.swift",
            "            var contactDepth = fit.contactDepth(space: space, stride: stride, timingGain: timingGain, neutralCarry: wrap.neutral)",
            "            var depthSkills = defender.skills\n"
            "            if defender.position == .lb { depthSkills.awareness = 75 }\n"
            "            let depthFit = LinebackerRunFit(runnerAwareness: back.skills.awareness, runnerPower: back.skills.power,\n"
            "                                            defender: depthSkills)\n"
            "            var contactDepth = depthFit.contactDepth(space: space, stride: stride, timingGain: timingGain, neutralCarry: wrap.neutral)",
        )

    if arm in {"without-pursuit", "without-pursuit-depth-arrival"}:
        replace_once(
            source / "PersonnelGroup.swift",
            "        pursuit = (insideRush + defense[4].skills.awareness + defense[5].skills.speed) / 3",
            "        let insideRead = defense[4].position == .lb ? 75 : defense[4].skills.awareness\n"
            "        pursuit = (insideRush + insideRead + defense[5].skills.speed) / 3",
        )

    if arm == "without-handoff":
        replace_once(
            source / "ClimbingRunBlock.swift",
            "        max(0.30, 0.48 + (70 - defender.skills.awareness) * 0.012 + unit * 0.88)",
            "        let awareness = defender.position == .lb ? 75 : defender.skills.awareness\n"
            "        return max(0.30, 0.48 + (70 - awareness) * 0.012 + unit * 0.88)",
        )


if __name__ == "__main__":
    main()
