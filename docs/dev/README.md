# Developer documentation

User guides (install, menu, controls, games, FAQ) are in [CPS1Hero-Release](https://github.com/terracide303/CPS1Hero-Release). Overview of the design: [../ARCHITECTURE.md](../ARCHITECTURE.md). Format and tools: [../CONTAINER.md](../CONTAINER.md), [../CONVERTING.md](../CONVERTING.md), [../INPUTS.md](../INPUTS.md).

The files below are technical notes written during the project, many of them by Claude (see [../../AI-DISCLOSURE.md](../../AI-DISCLOSURE.md)). Some mention local build paths of the author's machine; the scripts in `tools/` expect that layout (see the README, Build).

| File | What |
|---|---|
| [BUILD-NOTES.md](BUILD-NOTES.md) | Toolchain, timing and resource numbers, the problems that cost time, menu patching, the JTAG probe, simulation |
| [PLAN.md](PLAN.md) | Phase-1 study: upstream pins and licences, block list, resource numbers, SDRAM bandwidth, comparison with the Tang Nano 20K port, memory and clock strategy |
| [DIRECTLOAD.md](DIRECTLOAD.md) | Design, tests and firmware requirements of the direct-mode SD loader (beta6) |
| [LOAD-SPEED.md](LOAD-SPEED.md) | Why the old route loads at 80 KB/s; measurements |
| [OSD-LATE.md](OSD-LATE.md) | Why the menu used to open about 70 s after power-up |
| [FIRMWARE-QUIET.md](FIRMWARE-QUIET.md) | An FPGA-Companion firmware build without the per-chunk debug print (experiment, not flashed) |
| [RELEASE-HISTORY.md](RELEASE-HISTORY.md) | The old README with the release notes of beta2, beta4, beta6 |

Scripts of the developer flow are in `tools/`; each has a usage line at the top. `tools/run_tests.sh` runs the tests that need no board.
