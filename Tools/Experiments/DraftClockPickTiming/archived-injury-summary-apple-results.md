# Archived injury summaries in draft veteran quotes

[Hosted Apple Silicon run](https://github.com/MPags02/sunday-personnel/actions/runs/48017986066/job/147315630260) compared [the after-spring baseline](https://github.com/MPags02/sunday-personnel/commit/2e15bf89098c330db648fb87b5c920d7f034d98c) with [the summary-reuse candidate](https://github.com/MPags02/sunday-personnel/commit/ebe96f58ff22c5698db6c763f107431ba9d48a63). It required identical complete drafts and veteran alternative grades across all ten pairs. Both draft checkpoints came from the same generated career.

| Career age | Action | Baseline median | Candidate median | Paired median change | Faster pairs | Pair change range |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | Combined GM actions | 0.605 s | 0.675 s | +0.057 s | 2/4 | -0.073 to +0.138 s |
| 1 | Eight veteran scans | 0.034 s | 0.034 s | +0.001 s | 2/4 | -0.003 to +0.016 s |
| 30 | Combined GM actions | 3.304 s | 3.084 s | -0.141 s | 4/6 | -1.326 to +0.329 s |
| 30 | Eight veteran scans | 1.131 s | 0.805 s | -0.266 s | 6/6 | -0.886 to -0.070 s |

In the age-30 checkpoint the veteran phase improved in all six pairs, with a paired median saving of 266 ms. Combined GM actions had a 141 ms paired median saving across the twelve turns and improved in four of six pairs. The early-career time varied, with a 57 ms increase at the paired median across eight turns.

The six age-30 pairs measure repeat executions of the same draft. A separate late-career fixture can establish whether the end-to-end improvement extends beyond this career. Keep this as an optional follow-up to the measured after-spring draft changes.

## Reproduction

The [matched harness](https://github.com/MPags02/sunday-personnel/commit/485c4713e8f12e69ac7e2b003e960b60b8cd3e6d) reproduces the archived summary byte for byte. Artifact 16152730618 was 7,031 bytes with SHA-256 `414980d3bda60aebe49d7a802b5a6896a2b68d4bde99e9e0f37771750b59c580`.

| Career age | Checkpoint SHA-256 | Settled career SHA-256 | Veteran alternatives SHA-256 |
| ---: | --- | --- | --- |
| 1 | `c02298411e5d2131d1c96a7b07c305fd82c50158ab44f1c99369efa0cc18bcc1` | `0c569114e8f2806692d4729f72e1ab85ddd4dc68b654dee45870a05d5234e686` | `ef4591eb7357e78db4d5765657beaf44ab96675a9d0daf57f94b8a0ea585943e` |
| 30 | `da1e57e53e4be1beee5afed28c4edbf86074f4f3cdade8bffaf0a6c8ab9e1def` | `d1d700948d482c74af6aa8e77308d0683b4e78607bf9f5128f55e1f7ff694faa` | `5c1bb535f6d3fda39f4faaab8458a4fbe71ffaada8c0102010e8462c9e3ad44a` |
