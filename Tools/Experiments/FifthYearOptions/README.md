# Fifth-year options study

The observer records every first-round pick whose decision window passes, including players who have already left their rookie contract. The report measures exercise rates for the full draft class and for players who reached the window. It also breaks out results by draft slot, position and salary tier.

Each ten-season run gives seven draft classes time to reach the option window. A complete class has one row for each of the 32 draft slots. Summarize each valuation arm separately so a repeated file or repeated pick is rejected. Compare the arms on the same initial league seeds. Differences in contract decisions can change subsequent drafts and rosters.

The fixed $255M cap table derives from opening-day annual salaries in 88 settled league seasons, seasons 3 through 10 for the 11 existing cap rollover study seeds. Within each league, the four tiers average position salaries ranked 3 through 25, 3 through 20, 1 through 10 and 1 through 5. The published amounts average those league results and round to the nearest $50K. The charting rules use the three regular-season participation thresholds and the original Pro Bowl votes. [Cap rollover salary study](https://github.com/MPags02/sunday-personnel/tree/fb381e5485ae7a84202185993d884a441f976fb4/Tools/Experiments/CapRollover) · [NFL Football Operations contract language](https://operations.nfl.com/calendar-events/nfl-free-agency/contract-language)

## Development comparison

The revised rival decision prices a guaranteed one-year commitment with the same workload-based control premium used by the franchise tag. It retains the fixed option price, the fourth-year guarantee cost and a projected-role check. Across seeds `63101` through `63103`, the initial engine exercised 297 of 672 options (44.2%). The revised one exercised 417 of 672 (62.1%). The rates below include all first-round picks in those classes. [Counts by individual draft slot and position](development-rates.csv)

| Draft slots | Initial exercised | Revised exercised |
| --- | ---: | ---: |
| 1–8 | 108/168 | 140/168 |
| 9–16 | 79/168 | 113/168 |
| 17–24 | 61/168 | 96/168 |
| 25–32 | 49/168 | 68/168 |

## Held-out comparison

The three held-out ten-season careers produced 21 complete draft classes per arm. The revised rival decision exercised 428 of 672 options (63.7%), compared with 267 of 672 (39.7%) under the initial decision. Both arms use the same fixed salary tiers and recorded starting rules from `824a44b2`. [Held-out counts by individual draft slot and position](held-out-rates.csv)

| Seed | Initial exercised | Revised exercised |
| --- | ---: | ---: |
| 63111 | 80/224 | 145/224 |
| 63112 | 95/224 | 145/224 |
| 63113 | 92/224 | 138/224 |

## Reproduce

Use a scratch copy so all clubs can operate as rivals. Set `study` to the absolute path of this directory and `scratch` to an empty directory. Run the following from the repository.

```sh
mkdir -p "$scratch"
cp -R Sources "$scratch/Sources"
sed 's/^    private mutating func playWeek()/    mutating func playWeek()/' \
    Sources/PersonnelCore/League/Career.swift > "$scratch/Sources/PersonnelCore/League/Career.swift"
cat > "$scratch/Package.swift" <<'PACKAGE'
// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "OptionStudy", platforms: [.macOS(.v13)], targets: [.target(name: "PersonnelCore")])
PACKAGE
swift build --package-path "$scratch" -c release -Xswiftc -enable-testing
build=$(swift build --package-path "$scratch" -c release --show-bin-path)
swiftc -O -I "$build/Modules" "$study/main.swift" \
    "$build"/PersonnelCore.build/*.swift.o -o "$scratch/option-study"
for seed in 63101 63102 63103 63111 63112 63113; do
    SWIFT_DETERMINISTIC_HASHING=1 "$scratch/option-study" 10 "$seed" > "$scratch/$seed.jsonl"
done
python3 "$study/summarize.py" "$scratch"/63*.jsonl
```
