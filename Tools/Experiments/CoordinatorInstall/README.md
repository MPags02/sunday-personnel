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
