# Defensive coordinator installation and hiring (#299)

The released #160 outlook uses the same weekly installation step for every coordinator. This replay measures the effect of the individual defensive installation step introduced by #74. Start with the #160 archive's season-opening rosters and actual 17-game fixtures. For each rival club, change one defensive coordinator input at a time and replay with the same game seeds, opponents, club rosters, coordinator identity, and base nickel rate. The teaching arms also hold adaptation and its play-calling effects fixed.

- New system starts at the engine's opening familiarity. Teachings 50, 70 and 90 get all three preseason practices and all regular-season weeks, including the bye.
- A fully installed system at teachings 50 and 90 is the control. The summarizer requires the two score lines to match exactly on every draw.
- Adaptation 50 and 90 on the fully installed system is a separate comparison with #160's adaptation estimate.

Use a worktree with #74's engine changes applied and build against the same source. Set `STUDY_DIR` to this directory. Supply the season-opening `open-YEAR.plist` snapshots from the #160 archive. The enclosing directory and the filename together identify each calendar.

```sh
swift build -c release -Xswiftc -enable-testing --scratch-path "$BUILD_DIR"
bin_dir=$(swift build -c release --scratch-path "$BUILD_DIR" --show-bin-path)
swiftc -O -I "$bin_dir/Modules" "$STUDY_DIR/main.swift" \
  "$bin_dir"/PersonnelCore.build/*.swift.o -o "$BUILD_DIR/coordinator-install"
SWIFT_DETERMINISTIC_HASHING=1 "$BUILD_DIR/coordinator-install" 4 \
  "$FIRST_OPENING" "$SECOND_OPENING" > run.csv
python3 "$STUDY_DIR/summarize.py" run.csv > report.json
```

The report gives the paired margin and points allowed per game and mean familiarity difference, by calendar and pooled. The replay fixes each club's opening roster and film, so its scores estimate this setup's football effect. A separate hiring comparison needs the real affordable slates and released policy at the decision checkpoint. Hold out whole career seeds in that comparison.

## Opening-fixture check

The first compiled replay used `week1-918-first` in the engine with the #74 source patch applied to `866308fb`. All 31 rival clubs and 17 fixtures completed, for 527 matched games in each arm. Teaching 90 increased mean defensive familiarity by 0.0446 versus teaching 50 on a new scheme. The same comparison allowed 0.19 fewer points per game and changed scoring margin by −0.01. Every score matched exactly between teaching grades on the fully installed defense. One draw on one calendar leaves the margin effect unresolved. [Paired fixture results](opening-fixture-results.json)

## Development calendars

Four draws on each of the 31 rivals' 17-game schedules in fixtures 31 and 650 produced 4,216 matched games per arm. Teaching 90 versus 50 improved mean familiarity by 0.0446 and margin by 0.033 points per game while installing a new scheme. Both grades produced identical scores once the scheme was fully installed. The installed-versus-new comparison at the standard teaching grade measured +0.096 points of margin for +0.0745 mean familiarity, or 1.29 points per unit of familiarity. That is close to the existing 1.30 familiarity coefficient. The two calendar estimates for the teaching effect on margin had different signs. Keep the existing coefficient and evaluate faster teaching through the install schedule. [Development results](development-results.json)

## Held-out calendars

The independent fixtures 72431 and 111428 supplied another 4,216 matched games per arm. Teaching 90 versus 50 improved mean familiarity by 0.0457, lowered points allowed by 0.075 per game and improved margin by 0.067. The two individual margin estimates were +0.001 and +0.132. Fully installed controls again matched exactly. The existing coefficient predicts a margin gain of about 0.059 points per game for the observed increase in familiarity. The proposed rival hiring forecast values the candidate's actual practice rate and the exhibitions still to play. Both starting a different system and inheriting a partly installed system can give the teaching grade value. [Held-out results](heldout-results.json)

## Forecast sensitivity to the bye

The hiring forecast advances familiarity once per game after the remaining exhibition practices. Actual clubs also practice during their bye. The table compares the forecast with the 17 kickoff familiarity values after omitting each possible bye week from weeks 5 through 14. It uses the engine's 40% starting familiarity for a new scheme, its teaching-dependent weekly gains, and its 1.30 points-per-game familiarity coefficient. [Hiring forecast](https://github.com/MPags02/sunday-personnel/commit/fba2ce82ad90dded84bdcf9e5a00dfeca6d4ce3d)

| Exhibitions remaining | Forecast margin gain, teaching 90 versus 50 | Range with a bye practice |
| ---: | ---: | ---: |
| 0 | 0.0672 | 0.0547 to 0.0672 |
| 1 | 0.0672 | 0.0547 to 0.0672 |
| 2 | 0.0654 | 0.0529 to 0.0654 |
| 3 | 0.0618 | 0.0493 to 0.0618 |

An earlier bye gives the extra practice more opportunity to affect games before installation reaches 100%. Faster teaching retained a positive margin estimate in every scenario. After all three exhibition practices, the held-out familiarity gain implies about 0.0594 points per game, within the modeled range. A fully installed scheme gives both teachers the same starting familiarity and the same forecast.
