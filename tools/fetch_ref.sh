#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Fetch the upstream sources CPS1Hero is built from into ref/ (git-ignored; nothing from upstream is stored in this repository).
# Each repository is cloned shallow at the exact commit this port was built and tested with (see NOTICE and docs/dev/PLAN.md, section 1).
# tools/prep_ref.sh then builds ref/patched/ from them (small sed-style patches, kept in prep_ref.sh).
# usage: tools/fetch_ref.sh [target folder]      (default: ref/ next to tools/; an existing, correct checkout is left alone)
set -e
R=${1:-$(cd "$(dirname "$0")/.." && pwd)/ref}; mkdir -p "$R"
get() { # name url commit
  if [ -d "$R/$1/.git" ] && [ "$(git -C "$R/$1" rev-parse HEAD)" = "$3" ]; then echo "ok     $1 @ ${3:0:7}"; return; fi
  [ -e "$R/$1" ] && { echo "refusing to overwrite $R/$1 (exists, other commit): move it away first"; exit 1; }
  git init -q "$R/$1"; git -C "$R/$1" remote add origin "$2"
  git -C "$R/$1" fetch -q --depth 1 origin "$3"; git -C "$R/$1" checkout -q FETCH_HEAD
  echo "fetched $1 @ ${3:0:7}"
}
# name        upstream                                  commit (GPL-3.0 / GPL-3.0-or-later, see NOTICE)
get jtcores   https://github.com/jotego/jtcores         63c51647b6c9c150503cbe74c6146d954e0d502c   # cores/cps1 + modules/jtframe (about 50 MB)
get jt51      https://github.com/jotego/jt51            2ca6601e6e69e1a3a529920506ee0657ccd30513   # YM2151
get jt6295    https://github.com/jotego/jt6295          f55e8e2eb9be2323a85e2adda6a926835f845021   # OKI MSM6295
get jteeprom  https://github.com/jotego/jteeprom        72a28e36e3b4ea737e861eef662287f769fd1dc9   # 93C46 EEPROM
get fx68k     https://github.com/ijor/fx68k             0602ee4627b10f301298f2673d826cdd6baa9327   # cycle-accurate MC68000
echo "Done. Next: tools/prep_ref.sh (patched copies), then tools/build_b.sh (see README, section Build)."
echo "Not needed for the build (reference only, optional): jotego/jtcps 7d43855, retrodojo-co/TANGFPGA (comparison only)."
