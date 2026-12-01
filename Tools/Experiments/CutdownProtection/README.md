# Checking a protected spot

Use the ordinary packaged Windows engine. Its containing directory supplies the Swift runtime. Two empty seed directories are generated under the destination.

    python Tools/replay_cutdown_contributors.py ENGINE.exe OUTPUT 90588
    python Tools/replay_cutdown_contributors.py ENGINE.exe OUTPUT 90588 --challenge
    python Tools/replay_cutdown_contributors.py ENGINE.exe OUTPUT 90588 --follow 3027027
    python Tools/replay_cutdown_contributors.py ENGINE.exe OUTPUT 90588 --follow 3027027 --protect

Repeat the first two commands with 90581. For the Sun Valley safety, use 3027145 with --follow and --protect. Newly generated careers receive different UUIDs. The two immutable sources are the original public game at 1f037bd and candidate fbbfc4d. Player choices use only each screen's public positions, offer terms and ranks.

    python Tools/Experiments/CutdownProtection/verify.py ORIGINAL.exe CANDIDATE.exe OUTPUT

At both seeds the proposed player rows, committed contracts and actual 53 matched the original engine. The two-player and four-player summaries survived closing the engine and reopening the saved career. Clearing the protection returned the exact staff projection.

The following Windows check uses a copy of the saved pre-cutdown career, a verified noninteractive private desktop, and a real native confirmation. Supply the generated career UUID and a new result path.

    powershell -ExecutionPolicy Bypass -File Tools/Experiments/CutdownProtection/private-cutdown.ps1 -Executable SundayPersonnel.exe -CareerFile OUTPUT/90588/challenge/before-cuts.career -CareerID UUID -Log qa.log -ResultSave confirmed.career

At 760 × 545, the heading showing both players and the updated cap total, Let staff decide, and Approve proposed 53 were fully within the window. Undo, re-protect, leave, reopen and confirm produced 53 Cypress City players including Coleman. Jordan was still a free agent. The two registered compatibility cases (including an authentic 2026 career) and 15 camp tests passed.

The replay's three-exhibition logs contain named individual play events. On the Sun Valley branch, Silas Joseph played 40 special-teams snaps in his first three regular-season weeks; the displaced Mateo Ortiz reached North Sound's practice squad. On the alternate Cypress City branch, Coleman cleared waivers and signed to his original club's practice squad in Week 2. The protected Coleman played one snap in three weeks.
