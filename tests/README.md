# tests/

Installs the analog toolchain (magic, netgen, xschem, ngspice, Xyce,
OpenVAF, iverilog, yosys) into `/opt/eda` and the sky130 and IHP
sg13g2 PDKs into `/opt/pdk/share/pdk`, on macOS, Ubuntu 24.04 and
Ubuntu 26.04.

```sh
make help
```

prints the steps in order. [AGENTS.md](AGENTS.md) has the full
procedure, what each step needs, and the fixes for known failures.
