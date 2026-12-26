# tests/

Installs the analog toolchain (magic, netgen, xschem, ngspice,
iverilog, yosys) and the LibreLane digital flow (OpenROAD, KLayout)
into `/opt/eda`, and the sky130 PDK into `/opt/pdk/share/pdk`, on
macOS, Ubuntu 24.04 and Ubuntu 26.04.
Optionally also the IHP sg13g2 PDK, OpenVAF and Xyce.

```sh
make help
```

prints the steps in order. [AGENTS.md](AGENTS.md) has the full
procedure, what each step needs, and the fixes for known failures.
