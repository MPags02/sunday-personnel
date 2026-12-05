# Cap rollover market study

The study runs all 32 clubs under rival management in both arms. Each year goes through the regular season, postseason, retention, six free-agency rounds, the draft and camp. Payroll and active contracts are measured at the next opening day. Dollar figures in the JSON use the ledger's units of $1,000.

The baseline is `7f38b721`. The development seeds are 63101–63103 and the held-out seeds are 63111–63118, the same seed groups used in prior market studies. The summary matches the seeds that reach each opening day on both engines and reports any run that stops early.

## Results

All 11 paired leagues reached their tenth rollover. The table covers the 256 clubs from the eight held-out leagues at each opening day.

| Rollover | Mean payroll, baseline | Mean payroll, with rollover | Median carry | Largest carry | Clubs carrying over $20M |
| --- | ---: | ---: | ---: | ---: | ---: |
| First | $250.39M | $256.85M | $35.43M | $76.76M | 192 |
| Fifth | $254.32M | $254.29M | $0 | $563K | 0 |
| Tenth | $254.28M | $254.34M | $0 | $250K | 0 |

At the fifth opening day, 241 clubs had zero carry and 15 had a positive balance of $563K or less. At the tenth, 247 had zero and nine had a positive balance of $250K or less. One club spent above the fixed cap at each of those openings. All clubs stayed within their adjusted cap at the measured openings in both study groups. The measured carry declined sharply after the first year.

[Full results](results.json) include the mean and top active annual salary at each position, with payroll and carry by prior win group. The revised runs used engine commit `30aab02c`.

## Reproduce

Build a scratch module for each revision. Expose the private weekly driver in this copy so the experiment can play games with every club under rival management. The production engine keeps that entry point private. Set `study` to the absolute path of this directory. Run the following from each source checkout, with a separate empty scratch directory for each arm.

```sh
mkdir -p "$scratch"
cp -R Sources "$scratch/Sources"
sed 's/^    private mutating func playWeek()/    mutating func playWeek()/' \
    Sources/PersonnelCore/League/Career.swift > "$scratch/Sources/PersonnelCore/League/Career.swift"
cat > "$scratch/Package.swift" <<'PACKAGE'
// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "CapStudy", platforms: [.macOS(.v13)],
    targets: [.target(name: "PersonnelCore")]
)
PACKAGE
swift build --package-path "$scratch" -c release -Xswiftc -enable-testing
study_build=$(swift build --package-path "$scratch" -c release --show-bin-path)
# Set rollover_flag to -DROLLOVER for the revised source and leave it empty for the baseline.
swiftc -O ${rollover_flag:-} -I "$study_build/Modules" "$study/main.swift" \
    "$study_build"/PersonnelCore.build/*.swift.o -o "$scratch/cap-study"
mkdir -p "$scratch/runs"
for seed in 63101 63102 63103 63111 63112 63113 63114 63115 63116 63117 63118; do
    "$scratch/cap-study" 10 "$seed" > "$scratch/runs/$seed.jsonl"
done
python3 "$study/summarize.py" "$baseline_scratch/runs" "$rollover_scratch/runs"
```

## Restructure comparison

Use the rollover engine at `30aab02c` as the control. For the restructure revision, set `rollover_flag="-DROLLOVER -DRESTRUCTURES"` so the observer includes posted restructures. Run the same 11 seeds through ten years. Pass `--all-years` to the summarizer and use the rollover runs as its first input. This reports restructures and opening payroll for matched schedules in each year.

The restructure engine at `e7966c00` and the control completed all ten years in all 11 leagues. The table uses the eight held-out leagues. Payroll is the mean per club. The restructure count covers all eight leagues.

| Rollover | Control payroll | Restructure payroll | Restructures |
| --- | ---: | ---: | ---: |
| 1 | $256.845M | $256.761M | 8 |
| 2 | $279.729M | $279.425M | 216 |
| 3 | $260.553M | $261.156M | 840 |
| 4 | $254.398M | $254.543M | 912 |
| 5 | $254.288M | $254.280M | 1,048 |
| 6 | $254.089M | $254.139M | 910 |
| 7 | $254.264M | $254.166M | 960 |
| 8 | $254.010M | $254.248M | 860 |
| 9 | $254.216M | $254.192M | 854 |
| 10 | $254.344M | $254.055M | 754 |

Held-out clubs averaged about 2.9 restructures per club-year. Mean opening payroll was $23K higher across all ten held-out years and $289K lower at the tenth opening. The largest annual increase was $603K at the third opening. Development payroll averaged $8K lower. Every measured club stayed within its adjusted cap in both arms.

In two supplemental development leagues, 59 of 64 clubs restructured at the fifth opening. Across those clubs and the five that passed, the restructures created gross cap room equal to 5.90% of the fixed cap on average. This measures the room created at signing.
