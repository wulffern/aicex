#!/usr/bin/env bash
#- Check that LibreLane runs natively: the spm example that ships with
#- LibreLane, RTL to GDS on sky130A with sky130_fd_sc_hd, using the PDK
#- in $PDK_ROOT as it is (--manual-pdk, as the IP scripts do). Without
#- --manual-pdk LibreLane would fetch its own sky130 and re-point the
#- sky130A link.
#
#  Run with "make check_librelane" (or "make check") from tests/. Takes a
#  few minutes. Prints PASS/FAIL and exits non-zero on failure; the run
#  directory is kept and printed on failure.

set -u
PDK_ROOT=${PDK_ROOT:-/opt/pdk/share/pdk}

if ! command -v librelane >/dev/null; then
  echo "FAIL  librelane          not installed (run make librelane)"; exit 1
fi
PY=$(dirname "$(readlink -f "$(command -v librelane)")")/python3
EX=$("$PY" -c 'import librelane, os; print(os.path.join(os.path.dirname(librelane.__file__), "examples", "spm"))')

W=$(mktemp -d)
cp -r "$EX" "$W/spm"
cd "$W/spm"
if librelane --manual-pdk --pdk-root "$PDK_ROOT" --pdk sky130A \
     --run-tag check --overwrite config.yaml > "$W/librelane.log" 2>&1 \
   && ls runs/check/final/gds/*.gds >/dev/null 2>&1; then
  echo "PASS  librelane          spm RTL to GDS on sky130A ($(ls runs/check/final/gds/*.gds | xargs basename))"
  rm -rf "$W"
else
  echo "FAIL  librelane          spm flow failed, see $W/librelane.log"
  grep -E '\[ERROR|Error|error:' "$W/librelane.log" | tail -10
  exit 1
fi
