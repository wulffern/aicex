# tests/ — installing the analog toolchain

This folder installs the open source tools and PDKs that the IPs in
`../ip` need. Everything goes through `Makefile`. This file tells an
agent (or a person) what to run, in which order, and how to tell that
it worked.

## Where things go

| What | Where | Owner |
|---|---|---|
| Tools (magic, xschem, ngspice, Xyce, ...) | `/opt/eda/bin`, `/opt/eda/lib` | root, or you |
| Trilinos (only for building Xyce) | `/opt/eda/trilinos` | same |
| Python venv (ciel, cicsim, ...) | `/opt/eda/python3` | you |
| PDKs (`sky130A`, `ihp-sg13g2`) | `/opt/pdk/share/pdk` (`$PDK_ROOT`) | you |
| Source checkouts and builds | this folder | you |

The shell needs:

```sh
export PDK_ROOT=/opt/pdk/share/pdk
export LD_LIBRARY_PATH=/opt/eda/lib
export PATH=/opt/eda/bin:/opt/eda/python3/bin:$HOME/.local/bin:$PATH
```

## The procedure

Run from this folder. Each line must succeed before the next. A failure
stops make with a non-zero exit; nothing is ignored.

```sh
make help           # what this machine is (OS, VER, ARCH) and the targets
make requirements   # brew (macOS) or apt (Ubuntu 24.04 / 26.04), needs sudo
make tt             # macOS and Ubuntu 24.04 only: tcl/tk into /opt/eda
make tools          # magic netgen xschem ngspice iverilog yosys
make pdk            # sky130A through ciel, ~1 GB, under a minute
make doctor         # versions found; anything MISSING is not installed
make check          # simulations; must end with "All simulation checks passed"
```

That is everything the course (TFE4188) needs. The IHP sg13g2 PDK,
OpenVAF and Xyce are optional; install them only when asked to:

```sh
make simulators     # openvaf-r, adms, Trilinos + Xyce (~20 min on 5 cores)
make ihp            # ihp-sg13g2 through ciel, then compile its models
make check          # now also runs the IHP checks in ngspice and Xyce
```

`make ihp` compiles the IHP Verilog-A models to OSDI for ngspice (needs
`openvaf-r`), and to plugins for Xyce if Xyce is installed.

Long steps can be split: every tool has `<tool>_compile` (as you, in
this folder) and `<tool>_install` (writes `/opt/eda`). Add `JOBS=n` to
limit parallel compiles; Trilinos needs about 1.5 GB of RAM per job.

`sudo` is used only for installing, and only if `/opt/eda` is not
writable. On a machine you own, `sudo chown -R $USER /opt/eda` once
removes every password prompt after `make requirements`.

## What "it works" means

`make check` (script: `sim_check/run.sh`) runs:

1. ngspice + sky130A: `sky130_fd_pr__nfet_01v8` drain current in range
2. ngspice + ihp-sg13g2: `sg13_lv_nmos` through the OSDI PSP103 model
3. Xyce + ihp-sg13g2: the same device through the ADMS PSP103 plugin
4. ngspice and Xyce agree on that current within 2 %

Check 1 is required: no sky130A is a failure. Checks 2-4 belong to the
optional install. When it is absent they print `SKIP` and do not fail;
when it is present they must pass.

## Versions

All pinned at the top of `Makefile`, nowhere else. To update:

1. Find the newest release: `git ls-remote --tags --refs <repo>`, or for
   the PDKs `ciel ls-remote --pdk-family sky130` and
   `--pdk-family ihp-sg13g2`.
2. Change the `*_VER` / `CIEL_*` line, keeping the comment true.
3. The sky130 ciel build records the magic it was made with in
   `$PDK_ROOT/sky130A/.config/nodeinfo.json`; `MAGIC_VER` must be at
   least that.
4. Run the procedure on a clean Ubuntu 26.04 (below) and on macOS, then
   `make check`.

## Testing on a clean Ubuntu 26.04

```sh
cd ..   # repository root
docker build -f docker/Dockerfile_26.04_install --build-arg JOBS=4 tests
```

The Dockerfile runs the procedure above as a normal user with sudo, one
layer per step, and ends with `make doctor` and `make check`. The
context is `tests/`; `tests/.dockerignore` keeps the build folders out.
A full run took 29 minutes on 5 arm64 cores: tools 11, Trilinos 12,
Xyce 5, the rest under a minute each.

To iterate on one failing step instead, start `ubuntu:resolute` with
`sleep infinity`, `docker cp` this folder in, and `docker exec` the
targets one at a time; the build folders persist between runs.

## Platform notes and known fixes

These are already handled in `Makefile`; they are listed so a failure
that looks like one of them is recognised.

- **No sudo password available** (agents): run the `_compile` targets,
  then ask the user to run the `_install` targets, or to make
  `/opt/eda` writable.
- **macOS bison/flex**: the system bison is 2.3. The Makefile puts
  Homebrew's bison and flex first on `PATH`. A `syntax error` from a
  `.y` file means that did not happen.
- **macOS gcc**: `GCC_VER` is the newest `gcc-N` in Homebrew's `bin`.
  Homebrew moves on (15, then 16); do not hard-code it.
- **ngspice `required file ./ltmain.sh not found`**: autoconf found
  `install.sh` in this folder and used it as the aux dir. The Makefile
  adds `AC_CONFIG_AUX_DIR([.])` to ngspice's `configure.ac`.
- **yosys has no Makefile**: from v0.6x yosys builds with CMake, with
  `YOSYS_USE_BUNDLED_LIBS=ON`.
- **Trilinos `no member named 'sort_option'`**: two unused accessors in
  kokkos-kernels 4.0; the Makefile deletes them before building.
- **OpenVAF on ARM Linux**: there is no prebuilt `openvaf-r`, so it is
  built from source with the repo's `./configure && ./build.sh`, which
  picks the system LLVM (21 on 26.04). Plain `cargo build` fails with
  `unresolved crate llvm_sys`, because no LLVM feature is selected. On
  x86_64 Linux and macOS the release binary is used.
- **OpenVAF on macOS `Killed: 9`**: the v24.0.2mob dylibs were changed
  after signing. The Makefile re-signs them ad hoc (`codesign -s -`).
  The release is a `bin/` + `lib/` tree, installed whole to
  `/opt/eda/lib/openvaf-r` with a link in `/opt/eda/bin`.
- **macOS Xyce configure: `Unable to compile against Trilinos`**, with
  `clang++: error: unknown argument: '-framework Accelerate'` in
  `xyce-build/CMakeFiles/CMakeConfigureLog.yaml`. Trilinos must get
  BLAS/LAPACK as the framework path, not the flag string; the Makefile
  does that. An old Trilinos install needs `trilinos_compile
  trilinos_install` again, then `rm -rf xyce-build`.
- **macOS netgen/magic `Library not loaded:
  /opt/eda/lib:/usr/X11/lib/libtk8.6.dylib`**: a bogus install name.
  `magic_install` and `netgen_install` rewrite it to
  `/opt/eda/lib/libtk8.6.dylib`. `make doctor` shows it for netgen;
  magic only fails when it opens a window.
- **Old IHP scripts call `openvaf`**: `openvaf_install` also links
  `openvaf` to `openvaf-r`. `make ihp` skips models an older IHP
  release does not have (mosvar before 2026).
- **IHP as a git clone with local edits**: `make ihp` and `ihp_git` do
  not move it. Commit or stash your edits first.
- **Ubuntu 26.04 and pip**: system Python refuses `pip install`
  (PEP 668). ciel goes into the `/opt/eda/python3` venv.
- **PDK already installed with open_pdks**: `make pdk` and `make ihp` never delete a
  `sky130A` or `ihp-sg13g2` that is not a ciel link. Remove it yourself
  to switch; ciel needs ~1 GB per PDK, open_pdks ~8 GB for sky130A.

## Legacy

`install_*.sh`, `clone_*.sh`, `compile_xyce.sh` and `install_ihp.sh`
are the old scripts. The Makefile replaces them; do not use them for a
new install.
