#!/usr/bin/env bash
#- Simulation checks for the toolchain installed by tests/Makefile.
#
#  1. ngspice + sky130A:      nfet_01v8 drain current is plausible
#  2. ngspice + ihp-sg13g2:   sg13_lv_nmos through the OSDI PSP103 model
#  3. Xyce    + ihp-sg13g2:   the same device through the ADMS plugin
#  4. ngspice and Xyce agree on the IHP current within 2 %
#
#  Check 1 is required. Checks 2-4 are for the optional IHP/Xyce install
#  ("make simulators ihp"): if it is not there they print SKIP and do not
#  fail; if it is there they must pass.
#
#  Run with "make check" from tests/. Prints PASS/FAIL/SKIP per check and
#  exits non-zero if any failed. Work files go to a temporary directory,
#  kept and printed on failure.

set -uo pipefail

PDK_ROOT=${PDK_ROOT:-/opt/pdk/share/pdk}
SKY=$PDK_ROOT/sky130A
IHP=$PDK_ROOT/ihp-sg13g2
WORK=$(mktemp -d)
FAIL=0

pass(){ echo "PASS  $*"; }
fail(){ echo "FAIL  $*"; FAIL=1; }
skip(){ echo "SKIP  $*"; }

#- Pull "RESULT <number>" out of a simulator log
result(){ grep -m1 -E '^RESULT' "$1" | awk '{print $2}'; }

#- a <= x <= b, for floats
between(){ awk -v x="$1" -v a="$2" -v b="$3" 'BEGIN{exit !(x>=a && x<=b)}'; }

#--------------------------------------------------------------------
#- 1. ngspice + sky130A
#--------------------------------------------------------------------
if [ -f "$SKY/libs.tech/ngspice/sky130.lib.spice" ]; then
  d=$WORK/sky130_ngspice; mkdir -p "$d"
  printf 'set ngbehavior=hsa\nset ng_nomodcheck\n' > "$d/.spiceinit"
  cat > "$d/tb.spi" <<EOF
* sky130 nfet_01v8, VGS = VDS = 1.8 V
.lib "$SKY/libs.tech/ngspice/sky130.lib.spice" tt
Vd d 0 1.8
Vg g 0 1.8
X1 d g 0 0 sky130_fd_pr__nfet_01v8 w=1 l=0.15
.control
op
let id = -i(vd)
echo RESULT \$&id
.endc
.end
EOF
  (cd "$d" && ngspice -b tb.spi > log.txt 2>&1)
  id=$(result "$d/log.txt")
  if [ -n "$id" ] && between "$id" 1e-4 1e-3; then
    pass "ngspice sky130A     nfet_01v8 Id = $id A"
  else
    fail "ngspice sky130A     Id='$id' (see $d/log.txt)"
  fi
else
  fail "ngspice sky130A     no $SKY (run make pdk)"
fi

#--------------------------------------------------------------------
#- 2. ngspice + ihp-sg13g2 (OSDI)
#--------------------------------------------------------------------
OSDI=$IHP/libs.tech/ngspice/osdi
ID_NG=
if [ -f "$OSDI/psp103.osdi" ]; then
  d=$WORK/ihp_ngspice; mkdir -p "$d"
  for f in "$OSDI"/*.osdi; do echo "osdi '$f'"; done > "$d/.spiceinit"
  cat > "$d/tb.spi" <<EOF
* IHP sg13_lv_nmos, VGS = VDS = 1.2 V
.lib "$IHP/libs.tech/ngspice/models/cornerMOSlv.lib" mos_tt
Vd d 0 1.2
Vg g 0 1.2
X1 d g 0 0 sg13_lv_nmos w=1u l=0.13u ng=1 m=1
.control
op
let id = -i(vd)
echo RESULT \$&id
.endc
.end
EOF
  (cd "$d" && ngspice -b tb.spi > log.txt 2>&1)
  ID_NG=$(result "$d/log.txt")
  if [ -n "$ID_NG" ] && between "$ID_NG" 1e-4 2e-3; then
    pass "ngspice ihp-sg13g2  sg13_lv_nmos Id = $ID_NG A"
  else
    fail "ngspice ihp-sg13g2  Id='$ID_NG' (see $d/log.txt)"
  fi
else
  skip "ngspice ihp-sg13g2  optional, not installed (make simulators ihp)"
fi

#--------------------------------------------------------------------
#- 3. Xyce + ihp-sg13g2 (ADMS plugin)
#--------------------------------------------------------------------
PLUGIN=$(ls "$IHP"/libs.tech/xyce/plugins/Xyce_Plugin_PSP103_VA.so 2>/dev/null | head -1)
ID_XY=
if ! command -v Xyce >/dev/null; then
  skip "Xyce    ihp-sg13g2  optional, Xyce not installed (make simulators)"
elif [ -z "$PLUGIN" ]; then
  skip "Xyce    ihp-sg13g2  optional, no IHP plugin (make ihp)"
else
  d=$WORK/ihp_xyce; mkdir -p "$d"
  cat > "$d/tb.cir" <<EOF
* IHP sg13_lv_nmos, VGS = VDS = 1.2 V
.lib "$IHP/libs.tech/xyce/models/cornerMOSlv.lib" mos_tt
Vd d 0 1.2
Vg g 0 1.2
X1 d g 0 0 sg13_lv_nmos w=1u l=0.13u ng=1 m=1
.dc Vd 1.2 1.2 1
.print dc format=noindex {-I(Vd)}
.end
EOF
  (cd "$d" && Xyce -plugin "$PLUGIN" tb.cir > log.txt 2>&1)
  #- last numeric line; the file ends with "End of Xyce(TM) Simulation"
  ID_XY=$(awk '$NF ~ /^[-+]?[0-9.]+([eE][-+]?[0-9]+)?$/ {v=$NF} END{print v}' "$d/tb.cir.prn" 2>/dev/null)
  if [ -n "$ID_XY" ] && between "$ID_XY" 1e-4 2e-3; then
    pass "Xyce    ihp-sg13g2  sg13_lv_nmos Id = $ID_XY A"
  else
    fail "Xyce    ihp-sg13g2  Id='$ID_XY' (see $d/log.txt)"
  fi
fi

#--------------------------------------------------------------------
#- 4. Cross-check
#--------------------------------------------------------------------
if [ -n "$ID_NG" ] && [ -n "$ID_XY" ]; then
  err=$(awk -v a="$ID_NG" -v b="$ID_XY" 'BEGIN{e=(a-b)/a; if(e<0)e=-e; printf "%.4f", 100*e}')
  if between "$err" 0 2; then
    pass "ngspice vs Xyce     differ by $err %"
  else
    fail "ngspice vs Xyce     differ by $err %"
  fi
fi

if [ $FAIL -eq 0 ]; then
  rm -rf "$WORK"
  echo "All simulation checks passed"
else
  echo "Work files kept in $WORK"
  exit 1
fi
