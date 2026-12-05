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
    if arm not in {"released", "without-depth", "without-arrival", "without-both"}:
        raise ValueError(f"Unknown study arm: {arm}")

    if arm in {"without-arrival", "without-both"}:
        replace_once(
            source / "RunFitArrival.swift",
            "            let reaction = 0.22 + (75 - player.skills.awareness) * 0.006 + draw.unit() * 0.22",
            "            let awareness = player.position == .lb ? 75 : player.skills.awareness\n"
            "            let reaction = 0.22 + (75 - awareness) * 0.006 + draw.unit() * 0.22",
        )

    if arm in {"without-depth", "without-both"}:
        replace_once(
            source / "FootballGame.swift",
            "            var contactDepth = fit.contactDepth(space: space, stride: stride, timingGain: timingGain, neutralCarry: wrap.neutral)",
            "            var depthSkills = defender.skills\n"
            "            if defender.position == .lb { depthSkills.awareness = 75 }\n"
            "            let depthFit = LinebackerRunFit(runnerAwareness: back.skills.awareness, runnerPower: back.skills.power,\n"
            "                                            defender: depthSkills)\n"
            "            var contactDepth = depthFit.contactDepth(space: space, stride: stride, timingGain: timingGain, neutralCarry: wrap.neutral)",
        )


if __name__ == "__main__":
    main()
