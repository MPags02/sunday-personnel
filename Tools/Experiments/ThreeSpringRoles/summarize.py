"""Keep the decision, on-field sample, six skill changes and private spring finding for each tracked player."""

import argparse
import json
from pathlib import Path


def read(file):
    return json.loads(file.read_text(encoding="utf-8-sig"))


def spring_player(year, opening, player):
    line = player["line"]
    review = player["review"]
    film = line.get("film", {})
    history = player["cardHistory"] or []
    notes = [note for note in history if note.startswith(str(year) + " · ") and review["coach"] in note]
    assert notes or player["screen"] != "Roster", (player["name"], player["screen"], history)
    return {
        "name": player["name"],
        "startingAge": opening["age"],
        "club": player["club"],
        "openingRank": opening["depth"],
        "totalSnaps": line["snaps"],
        "defensiveSnaps": review["clubReps"],
        "specialSnaps": line.get("specialSnaps", 0),
        "coveredFirstReads": film.get("coverageReads", 0),
        "coach": review["coach"],
        "role": review["role"],
        "healthyPractice": review.get("fieldPractice"),
        "firstContact": line.get("runContacts"),
        "springSkills": player["skills"],
        "movement": {
            key: round(value - opening["skills"][key], 3) for key, value in player["skills"].items()
        },
        "springScreen": player["screen"],
        "observed": [
            part
            for part in notes[0].splitlines()
            if part.startswith(("Improved", "Declined", "No clear change"))
        ]
        if notes
        else [],
    }


def observations(directory):
    result = {"seed": 83751, "opening": read(directory / "opening.json")}
    result["opening"].pop("cid")
    for priority in ["rookie", "veteran"]:
        seasons = read(directory / (priority + ".json"))
        assert [season["year"] for season in seasons] == [2027, 2028, 2029]
        result[priority] = [
            {
                "year": s["year"],
                "scheme": s["scheme"],
                "players": [
                    spring_player(s["year"], s["opening"][role], s["spring"][role])
                    for role in ("rookie", "veteran")
                ],
            }
            for s in seasons
        ]
    return result


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("directory", type=Path)
    p.add_argument("output", type=Path)
    args = p.parse_args()
    args.output.write_text(json.dumps(observations(args.directory), indent=2), encoding="utf-8")
