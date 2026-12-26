# tests/ — installing the analog toolchain

This folder installs the open source tools and PDKs that the IPs in
`../ip` need. Everything goes through `Makefile`. This file tells an
agent (or a person) what to run, in which order, and how to tell that
it worked.

If you are asked to "install the tools", run the procedure below, every
step, from `make help` to `make check`. Leave out the optional section
unless it is asked for.

## Where things go

| What | Where | Owner |
|---|---|---|
| Tools (magic, xschem, ngspice, openroad, klayout, Xyce, ...) | `/opt/eda/bin`, `/opt/eda/lib` | root, or you |
| or-tools (Linux, only for building OpenROAD) | `/opt/eda/or-tools` | same |
| Trilinos (only for building Xyce) | `/opt/eda/trilinos` | same |
| Python venv (ciel, librelane, cicsim, ...) | `/opt/eda/python3` | you |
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
make librelane      # OpenROAD (built, the slow step), KLayout, LibreLane
make doctor         # versions found; anything MISSING is not installed
make check          # simulations and a LibreLane run; must end with PASS librelane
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

`make check` runs `sim_check/run.sh`, then `sim_check/librelane.sh`:

1. ngspice + sky130A: `sky130_fd_pr__nfet_01v8` drain current in range
2. ngspice + ihp-sg13g2: `sg13_lv_nmos` through the OSDI PSP103 model
3. Xyce + ihp-sg13g2: the same device through the ADMS PSP103 plugin
4. ngspice and Xyce agree on that current within 2 %
5. LibreLane: its `spm` example from RTL to GDS on sky130A, natively,
   a few minutes. `make check_librelane` runs only this one.

Checks 1 and 5 are required. Checks 2-4 belong to the optional install.
When it is absent they print `SKIP` and do not fail; when it is present
they must pass.

## LibreLane

LibreLane is a pip package in the venv; it runs yosys, OpenROAD and
OpenSTA (`openroad`, `sta`), magic, netgen, KLayout, verilator and
iverilog from `PATH`. Only OpenROAD is built here, at the commit that
LibreLane pins (`nix/openroad.nix` in the LibreLane repo). KLayout is
the Homebrew cask on macOS and apt on Linux. The venv must be on
`PATH` (as in the shell setup above): LibreLane runs `python3` for some
steps and expects its own.

yosys (`make tools`) is built with Python, because LibreLane runs its
synthesis as `yosys -y script.py`. yosys and openroad embed Python, and
an embedded Python does not see the venv, so `/opt/eda/bin/yosys` and
`/opt/eda/bin/openroad` are small wrappers that add the venv's
site-packages to `PYTHONPATH` and run the binaries in
`/opt/eda/libexec`.

The IP scripts (`../ip/*/rtl/compile.sh`) run

```sh
openlane --manual-pdk --overwrite --run-tag latest --pdk sky130A ./config.json
```

`openlane` is a link to `librelane`. Always pass `--manual-pdk`, so
LibreLane uses the `sky130A` in `$PDK_ROOT` instead of fetching and
linking its own. `CIEL_SKY130` is the build LibreLane pins, so the two
agree.

Tested on macOS and Ubuntu 26.04 (arm64): LibreLane's `spm` example
(`make check_librelane`, about a minute), and
`../ip/lelo_gr03_sky130a/rtl`. The latter fails at its configured
`FP_CORE_UTIL` of 80 (macOS: detailed placement, `DPL-0036`; Ubuntu:
global placement, `GPL-0301 Utilization 100.4 % exceeds 100%`), and
its own CI fails too. With `-c FP_CORE_UTIL=60` it goes RTL to GDS on
both, with 0 DRC (magic and KLayout), 0 LVS errors and positive setup
and hold slack. That is the design's configuration, not the install.

## Versions

All pinned at the top of `Makefile`, nowhere else. To update:

1. Find the newest release: `git ls-remote --tags --refs <repo>`, or for
   the PDKs `ciel ls-remote --pdk-family sky130` and
   `--pdk-family ihp-sg13g2`.
2. Change the `*_VER` / `CIEL_*` line, keeping the comment true.
3. The sky130 ciel build records the magic it was made with in
   `$PDK_ROOT/sky130A/.config/nodeinfo.json`; `MAGIC_VER` must be at
   least that.
4. `OPENROAD_VER` follows `LIBRELANE_VER`: take the `rev` in
   `nix/openroad.nix` of that LibreLane tag. `CIEL_SKY130` follows it
   too: the `sky130` hash in `librelane/pdk_hashes.yaml`. Newer sky130
   builds ship a `libs.tech/librelane` config without `LIB_SYNTH`, and
   LibreLane 3.0 then synthesizes with no liberty (`dfflibmap: Missing
   -liberty`).
5. Run the procedure on a clean Ubuntu 26.04 (below) and on macOS, then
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
- **OpenROAD `use of undeclared identifier 'PyString_AsString'`** in
  `odbPYTHON_wrap.cxx`: OpenROAD's `.i` files use a macro that SWIG 4.4
  and later dropped. `swig_compile` builds SWIG 4.3.0 (OpenROAD's own
  pin) into this folder for the OpenROAD build only. The Python
  bindings cannot be turned off: LibreLane runs `openroad -python`.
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
- **OpenROAD on Linux `'class std::allocator<...>' has no member named
  'construct'`** in `lemon/bits/array_map.h`: Ubuntu's `liblemon-dev`,
  written before C++20. `lemon_install` builds OpenROAD's fork into
  `/opt/eda` (dropping a CMake policy line CMake 4 rejects), and
  `liblemon-dev` is not installed.
- **OpenROAD on Linux `boost_iostreams ... version found is not
  compatible`**: or-tools installs the Boost it bundled (1.87) into
  `/opt/eda/or-tools`. OpenROAD looks in `/usr` first, for the system
  Boost.
- **or-tools on ARM Linux: `conflicting types for 'pthread_once_t'`**
  in SCIP's `tinycthread.h`: it `#define`s `once_flag` and
  `call_once`, and glibc 2.42's `stdlib.h`, read after them, declares
  both. `ortools_install` patches the fetched header to include
  `stdlib.h` before its macros. OpenROAD's partitioner uses SCIP, so it
  stays on.
- **`c++: fatal error: Killed signal terminated program cc1plus`** while
  building yosys or OpenROAD: out of memory. yosys's Python wrapper is
  one very large file; with 6 GB of RAM use `JOBS=3`.
- **LibreLane `yosys: Option 'y' does not exist`**: yosys was built
  without Python. Rebuild it with `make yosys_compile yosys_install`.
- **LibreLane `No module named 'click'`** from yosys or OpenROAD: the
  binary in `/opt/eda/bin` is not the `PYTHONPATH` wrapper. Rerun
  `make yosys_install` or `make openroad_install`.
- **LibreLane `Path provided for variable 'PAD_LIBS...' does not
  exist`**: the PDK lacks `sky130_fd_io`. `make pdk` installs it.
- **LibreLane `cannot import name 'text_encoding' from 'io'`**: `python3`
  on `PATH` is not the venv's. LibreLane passes its own `sys.path` in
  `PYTHONPATH`, which breaks any other Python version.
- **magic segfaults in `save`** (LibreLane's `Magic.StreamOut` writes
  no GDS; the backtrace ends in `strcmpbynum` and `strtoul`), or
  **`Symbol not found: _strstr` in libtcl8.6.dylib**: an old Tcl in
  `/opt/eda` (8.6.10 was seen) built its compat `strtoul`/`strstr`
  into `libtclstub8.6.a` and exported them. Tools linked against it
  call those. Run `make tt` (8.6.13 is fine), then rebuild magic,
  netgen, xschem and OpenROAD. `nm /opt/eda/lib/libtclstub8.6.a | grep
  strtoul` must print nothing.
- **OpenROAD on macOS**: needs Tcl 8.6 from `make tt` (Homebrew's
  `tcl-tk` is Tcl 9), `OpenMP_ROOT` pointed at Homebrew's libomp (Apple
  clang does not find it), `FLEX_INCLUDE_DIR` for OpenSTA, and
  `-DBOOST_STACKTRACE_GNU_SOURCE_NOT_REQUIRED` for Boost 1.92 (`Boost.
  Stacktrace requires _Unwind_Backtrace`). The GUI is off, so no Qt.
- **OpenROAD dependencies**: OpenROAD's `etc/DependencyInstaller.sh`
  is not used; it writes to `/usr/local` and builds Boost from source.
  CUDD (OpenROAD's fork) goes into `/opt/eda`; or-tools is Homebrew on
  macOS, Google's tarball on x86_64 Linux, and a source build on ARM
  Linux (long).
- **PDK already installed with open_pdks**: `make pdk` and `make ihp` never delete a
  `sky130A` or `ihp-sg13g2` that is not a ciel link. Remove it yourself
  to switch; ciel needs ~1 GB per PDK, open_pdks ~8 GB for sky130A.

## Legacy

`install_*.sh`, `clone_*.sh`, `compile_xyce.sh` and `install_ihp.sh`
are the old scripts. The Makefile replaces them; do not use them for a
new install.
