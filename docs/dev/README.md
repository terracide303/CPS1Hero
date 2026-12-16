# Developer documentation

User guides (install, menu, controls, games, FAQ) are in [CPS1Hero-Release](https://github.com/terracide303/CPS1Hero-Release). Overview of the design: [../ARCHITECTURE.md](../ARCHITECTURE.md). Format and tools: [../CONTAINER.md](../CONTAINER.md), [../CONVERTING.md](../CONVERTING.md), [../INPUTS.md](../INPUTS.md).

The files below are **working notes written during the project** (many by Claude, as session logs, see [../../AI-DISCLOSURE.md](../../AI-DISCLOSURE.md)). They were moved here with `git mv`; their text is unchanged except for updated links. They mention the author by first name, and some contain local paths and bitstream locations of the author's machine. "Public?" says what I recommend for a public repository: **yes** = fine as it is; **yes, with remarks** = fine, but see the remark; **internal** = a working note addressed to the author or to an agent, kept for the record, review before making public.

## Notes about the project

| File | What | Public? |
|---|---|---|
| [PLAN.md](PLAN.md) | Phase-1 study: upstream pins and licences, block list, resource numbers, SDRAM bandwidth, comparison with the Tang Nano 20K port, memory and clock strategy, verdict | yes, with remarks (first name, a few local paths; section 6 discusses a third-party port) |
| [STATUS.md](STATUS.md) | Build-by-build history: seeds, timing, bitstream names, what was seen on the board, lessons | yes, with remarks (first name, local bitstream paths) |
| [DIRECTLOAD.md](DIRECTLOAD.md) | Design, tests and firmware requirements of the beta6 direct-mode SD loader | yes, with remarks (local paths) |
| [LOAD-SPEED.md](LOAD-SPEED.md) | Why the old route loads at 80 KB/s; measurements | yes |
| [OSD-LATE.md](OSD-LATE.md) | Why the menu used to open about 70 s after power-up | yes |
| [FIRMWARE-QUIET.md](FIRMWARE-QUIET.md) | An FPGA-Companion firmware build without the per-chunk debug print (experiment, not flashed) | yes, with remarks (local toolchain paths) |
| [RELEASE-HISTORY.md](RELEASE-HISTORY.md) | The old README with the release notes of beta2, beta4, beta6 | yes |
| [MISTLE-DEV.md](MISTLE-DEV.md) | What MiSTle-Dev expects, what to change, draft message | internal (a plan for the owner; contains a draft message) |
| [PUBLISH-AUDIT.md](PUBLISH-AUDIT.md) | The pre-publication audit, licence table, checklist, open questions | internal (delete or keep as the owner decides; it is a checklist for him) |

## notes/ (internal working notes)

| File | What | Public? |
|---|---|---|
| [notes/MORNING.md](notes/MORNING.md) | Test checklist written for the author's first board day (beta1) | internal; superseded by the Status section of the README |
| [notes/TEST-REQUEST.md](notes/TEST-REQUEST.md) | JTAG probe word maps and test steps of the diagnostic bitstreams (v5..v9, b72) | internal (useful as a probe reference; local paths) |
| [notes/MISTLE-PORT-PLAN.md](notes/MISTLE-PORT-PLAN.md) | Research and staged plan for a Tang Nano 20K port; section 9 records that the work moved to a separate private repository | internal (planning; refers to a separate repository and to the author's decisions) |
| [notes/LOAD-SPEED-AMIGA.md](notes/LOAD-SPEED-AMIGA.md) | How MiniMig/NanoMig load files and what CPS1 can take from them | yes, with remarks (local paths); reads other people's source, no code taken |

Scripts of the developer flow are in `tools/`; each has a usage line at the top. `tools/run_tests.sh` runs the tests that need no board.
