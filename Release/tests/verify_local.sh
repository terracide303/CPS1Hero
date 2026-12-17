#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Local proof that the converters make the same bytes as the reference containers (made earlier with tools/make_cps1.py).
#
#   tests/verify_local.sh  <folder with your MAME zips>  <folder with the reference .cps1 files>
#
# Needs your own romset; it is never part of the repository and nothing is copied into it: the results go to a temporary folder
# (set TMPDIR to put it on a big disk) that is deleted at the end. Runs the Python tool and, if node is installed, the browser
# converter core, and compares both with the references (file names there: <zipname>.cps1).
set -u
if [ $# -ne 2 ]; then echo "usage: $0 <romdir> <refdir>" >&2; exit 2; fi
ROMDIR=$1; REFDIR=$2
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(dirname "$HERE")
WORK=$(mktemp -d "${TMPDIR:-/tmp}/cps1verify.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
rc=0
echo "== Python: cps1convert.py"
python3 -I "$ROOT/cps1convert.py" "$ROMDIR" -o "$WORK/py" --names set --lang en --report "$WORK/py.json" > "$WORK/py.log" 2>&1
tail -n 3 "$WORK/py.log"
python3 -I "$HERE/compare_local.py" "$WORK/py.json" "$WORK/py" "$REFDIR" python || rc=1
if command -v node >/dev/null 2>&1; then
  echo "== Browser core in node: docs/convert/cps1core.js"
  node "$HERE/node_convert.js" "$ROMDIR" "$WORK/js" --names set --report "$WORK/js.json" || rc=1
  python3 -I "$HERE/compare_local.py" "$WORK/js.json" "$WORK/js" "$REFDIR" browser-core || rc=1
else
  echo "node not found: browser core not checked"
fi
[ $rc -eq 0 ] && echo "RESULT: identical to the references" || echo "RESULT: DIFFERENCES FOUND"
exit $rc
