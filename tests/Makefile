######################################################################
##        Copyright (c) 2022 Carsten Wulff Software, Norway
## ###################################################################
## Created       : wulff at 2022-12-28
## ###################################################################
##  The MIT License (MIT)
##
##  Permission is hereby granted, free of charge, to any person obtaining a copy
##  of this software and associated documentation files (the "Software"), to deal
##  in the Software without restriction, including without limitation the rights
##  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
##  copies of the Software, and to permit persons to whom the Software is
##  furnished to do so, subject to the following conditions:
##
##  The above copyright notice and this permission notice shall be included in all
##  copies or substantial portions of the Software.
##
##  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
##  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
##  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
##  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
##  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
##  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
##  SOFTWARE.
##
######################################################################
#
# Installs the open source analog toolchain into /opt/eda and the PDKs
# into /opt/pdk/share/pdk. Supported: macOS (Homebrew), Ubuntu 24.04 and
# Ubuntu 26.04. See AGENTS.md next to this file for the full procedure.
#
# Quick start, in this order. Every step stops on the first error.
#
#   make help          list the targets
#   make requirements  OS packages (brew or apt)
#   make tt            tcl/tk from source (only macOS and Ubuntu 24.04)
#   make tools         magic netgen xschem ngspice iverilog yosys
#   make pdk           sky130A through ciel (prebuilt)
#   make doctor        print what is installed, and what is missing
#   make check         run the simulation checks
#
# Optional, for the IHP sg13g2 PDK with ngspice and Xyce:
#
#   make simulators    openvaf adms xyce (Xyce needs Trilinos)
#   make ihp           ihp-sg13g2 through ciel, then compile its models
#
# Each tool also has <tool>_compile and <tool>_install targets. Compile
# runs as you, install writes to /opt/eda with sudo unless /opt/eda is
# already writable.
######################################################################

SHELL := /bin/bash
.SHELLFLAGS := -eo pipefail -c
.DEFAULT_GOAL := help

#---------------------------------------------------------------------
#- Versions. Bump here, nowhere else. Checked 2026-12-11.
#---------------------------------------------------------------------
MAGIC_VER=8.3.714
NETGEN_VER=1.5.336
#- 3.4.7 is from May 2025; IHP sg13g2 is tested against 3.4.8RC (master)
XSCHEM_VER=master
NGSPICE_VER=ngspice-47
IVERILOG_VER=v13_0
YOSYS_VER=v0.71
GTKWAVE_VER=3.3.116
#- LibreLane (pip). OpenROAD at the commit LibreLane pins in nix/openroad.nix;
#- OpenSTA comes with it as a submodule. Bump them together.
LIBRELANE_VER=3.0.19
OPENROAD_VER=dcf36133a369abc8f3c5e5738cd4d82e4903c0e0
CUDD_VER=3.0.0
#- OpenROAD's lemon-graph fork (Linux; Homebrew's tap on macOS)
LEMON_VER=1.3.1
#- OpenROAD's .i files use PyString_AsString, gone from SWIG 4.4 / 4.5
SWIG_VER=4.3.0
ORTOOLS_VER=9.14
ORTOOLS_VER_FULL=9.14.6206
#- OpenVAF-Reloaded: prebuilt for linux-x86_64 and macOS, source otherwise
OPENVAF_VER=v24.0.2mob
ADMS_VER=2.3.7
XYCE_VER=Release-7.10.0
#- Xyce documents 14.4 as the tested Trilinos; CMake Xyce needs >= 13.5
TRILINOS_VER=trilinos-release-14-4-0
#- ciel builds, keyed by open_pdks / IHP-Open-PDK commit (ciel ls-remote)
#- sky130 is the build LibreLane pins (librelane/pdk_hashes.yaml): newer
#- builds ship a libs.tech/librelane config that LibreLane 3.0 cannot read
#- (no LIB_SYNTH, so synthesis gets no liberty). Bump with LIBRELANE_VER.
#- It was made with magic 8.3.525; MAGIC_VER must be >= it.
CIEL_SKY130=8afc8346a57fe1ab7934ba5a6056ea8b43078e71
CIEL_IHP=e73adb4045731ddec21634146d536380057f6a26
#- macOS: newest gcc-N in Homebrew's bin (for OpenMP in ngspice, magic)
GCC_VER ?= $(shell ls /opt/homebrew/bin/gcc-[0-9]* /usr/local/bin/gcc-[0-9]* 2>/dev/null | sed 's/.*gcc-//' | sort -n | tail -1)

#---------------------------------------------------------------------
#- Variables
#---------------------------------------------------------------------
TK_PREFIX=/opt/eda
EDA_PREFIX=/opt/eda
PDK_ROOT ?= /opt/pdk/share/pdk
PYTHON ?= python3
ORTOOLS_PREFIX=${EDA_PREFIX}/or-tools

#- Number of parallel compile jobs. Trilinos wants ~1.5 GB per job.
JOBS ?= $(shell (nproc || sysctl -n hw.ncpu) 2>/dev/null | head -1)

#- Use sudo only when the prefix is not writable by you
SUDO ?= $(shell test -w ${EDA_PREFIX} && echo "" || echo sudo)

#-Check OS
UNAME_S := $(shell uname -s)
UNAME_M := $(shell uname -m)
OS = linux
ifeq ($(UNAME_S),Darwin)
OS = mac
endif

ifeq (${OS},mac)
CC_GCC=gcc-${GCC_VER}
CC_GPP=g++-${GCC_VER}
else
CC_GCC=gcc
CC_GPP=g++
VER=$(shell lsb_release -sr 2>/dev/null)
endif

ifneq ($(wildcard /opt/homebrew),)
   BREW_DIR=/opt/homebrew
else
   BREW_DIR=/usr/local
endif

#- macOS ships bison 2.3 and an old flex; xschem, iverilog, ngspice and
#- Xyce need the Homebrew ones first on PATH.
ifeq (${OS},mac)
export PATH := ${BREW_DIR}/opt/bison/bin:${BREW_DIR}/opt/flex/bin:${PATH}
endif

ifeq (${OS},mac)
	X11_LIB = /usr/X11/lib
	X11_INC = /usr/X11/include
else
	X11_LIB = /usr/lib/X11
	X11_INC = /usr/include/X11
endif

#- $(call git_get,dir,url,ref): clone if missing, then check out ref.
#- A branch is fast-forwarded, a tag or commit is left as is.
define git_get
	test -d $1 || git clone $2 $1
	cd $1 && git fetch -q --tags --force origin && git checkout -q $3 && \
	  if git symbolic-ref -q HEAD >/dev/null; then git pull -q --ff-only; fi
endef

.PHONY: help venv requirements tools librelane check_librelane librelane_install klayout_install \
	openroad_compile openroad_install swig_compile cudd_compile cudd_install lemon_install ortools_install simulators pdk pdk_root ihp ihp_git ihp_models check doctor tt \
	eda_compile eda_install clean

help: ## List the targets
	@echo "OS=${OS} VER=${VER} ARCH=${UNAME_M} EDA_PREFIX=${EDA_PREFIX} PDK_ROOT=${PDK_ROOT} JOBS=${JOBS}"
	@echo
	@echo "Run in this order (see AGENTS.md):"
	@for t in requirements tt tools pdk librelane doctor check; do \
	  grep -E "^$$t:.*## " $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-18s %s\n", $$1, $$2}'; done
	@echo
	@echo "Optional, not needed for the course (IHP sg13g2 with ngspice and Xyce):"
	@for t in simulators ihp; do \
	  grep -E "^$$t:.*## " $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-18s %s\n", $$1, $$2}'; done
	@echo
	@echo "One tool at a time: make <tool>_compile <tool>_install, for"
	@echo "  magic netgen xschem ngspice iverilog yosys openroad adms trilinos xyce"
	@echo "  (openvaf, klayout and librelane have only _install). Versions are at the top."

#---------------------------------------------------------------------
#- Entry points
#---------------------------------------------------------------------
tools: ## Build and install magic netgen xschem ngspice iverilog yosys
	${MAKE} magic_compile magic_install
	${MAKE} netgen_compile netgen_install
	${MAKE} xschem_compile xschem_install
	${MAKE} ngspice_compile ngspice_install
	${MAKE} iverilog_compile iverilog_install
	${MAKE} yosys_compile yosys_install

simulators: ## Optional: openvaf, adms, trilinos and xyce
	${MAKE} openvaf_install
	${MAKE} adms_compile adms_install
	${MAKE} trilinos_compile trilinos_install
	${MAKE} xyce_compile xyce_install

#- Kept for scripts that still call the old names
eda_compile:
	${MAKE} magic_compile xschem_compile netgen_compile iverilog_compile yosys_compile ngspice_compile

eda_install:
	${MAKE} magic_install xschem_install netgen_install ngspice_install iverilog_install yosys_install

clean: ## Remove the build directories in this folder
	rm -rf ${tclver}* ${tkver}* ngspice magic xschem netgen gtkwave* iverilog yosys \
	  openvaf adms-${ADMS_VER}* trilinos trilinos-build xyce xyce-build \
	  openroad openroad-build cudd lemon-graph or-tools or-tools-build swig-${SWIG_VER}* 

#---------------------------------------------------------------------
#- Requirements
#---------------------------------------------------------------------
#- Packages shared by both Ubuntu releases: build tools for Xyce,
#- Trilinos, ADMS and OpenVAF (LLVM + cargo, for building from source on
#- arm64, and libllvm18 for the prebuilt x86_64 binary).
#- bc: buildxyceplugin.sh does its argument arithmetic with it.
APT_SIM = cmake gfortran pkg-config wget ca-certificates bc \
	libsuitesparse-dev libfftw3-dev liblapack-dev libblas-dev adms \
	libffi-dev llvm-dev libclang-dev clang cargo rustc libllvm18 \
	${APT_OPENROAD}

#- OpenROAD (make librelane), and KLayout and ruby that LibreLane runs
APT_OPENROAD = libboost-all-dev libeigen3-dev libspdlog-dev libfmt-dev \
	libyaml-cpp-dev libomp-dev libpcre2-dev libgtest-dev \
	libbz2-dev libzstd-dev python3-dev ruby klayout

requirements: ## Install OS packages (brew on macOS, apt on Ubuntu)
ifeq (${OS},mac)
	brew install wget git libxpm bison readline libomp automake glib cairo \
	  libxaw flex fftw tcl-tk gcc gtk+ gtk-mac-integration libxft libtool \
	  rust gnu-sed cmake suite-sparse python@3.13 verilator
#- OpenROAD (make librelane)
	brew install boost eigen fmt spdlog yaml-cpp or-tools pcre2 \
	  The-OpenROAD-Project/lemon-graph/lemon-graph
	brew install --cask xquartz
else
	sudo apt update
	sudo test -d /opt || sudo mkdir /opt

ifeq (${VER},24.04)
	sudo apt -y install python3-pip python3-venv libxft2 libxft-dev libxss1 \
	libxaw7 libcairo2 \
	tcsh flex bison pandoc \
	git vim curl  libx11-dev libxt-dev libxrender1 libxrender-dev \
	libxcb1 libx11-xcb-dev libcairo2 libcairo2-dev \
	libgl-dev libglu1-mesa-dev zlib1g-dev autoconf \
	tcl8.6 tcl8.6-dev tk8.6 tk8.6-dev libxpm4  \
	xterm vim-gtk3 gawk tcl-tclreadline libxpm-dev automake	libtool libxaw7-dev libreadline-dev gperf \
	xz-utils liblzma-dev libgtk2.0-dev python3-pil.imagetk verilator \
	${APT_SIM}

else
ifeq (${VER},26.04)
#- 26.04 builds magic, netgen and xschem against the system tcl/tk, so
#- there is no need to run "make tt" first. libgl1-mesa-glx is gone from
#- 24.04 onwards, use the mesa dev packages instead.
	sudo apt -y install python3-pip python3-dev python3-venv libxft2 libxft-dev libxss1 \
	libxaw7 libxaw7-dev libcairo2 libcairo2-dev \
	mesa-common-dev libgl-dev libglu1-mesa-dev \
	tcsh flex bison pandoc m4 \
	git vim curl  libx11-dev libxt-dev libxrender1 libxrender-dev \
	libxcb1 libx11-xcb-dev \
	tcl-dev tk-dev tcl-tclreadline libxpm4 libxpm-dev \
	xterm vim-gtk3 gawk autoconf automake	libtool libreadline-dev gperf \
	zlib1g-dev libncurses-dev libqhull-dev \
	xz-utils liblzma-dev libgtk2.0-dev python3-pil.imagetk verilator \
	${APT_SIM}

else
	@echo "Unsupported Linux release '${VER}'. Use Ubuntu 24.04 or 26.04, or adapt this target."
	@exit 1
endif
endif
endif

#--------------------------------------------------------------------
# TCL/TK
#--------------------------------------------------------------------
ttver=8.6.13
tclver=tcl${ttver}
tkver=tk${ttver}

#- Builds tcl/tk from source into ${TK_PREFIX}. Needed on macOS and 24.04,
#- where magic_compile points --with-tcl at ${TK_PREFIX}/lib. On 26.04 the
#- tools pick up the system tcl/tk, so "make requirements" is enough.
tt: ## Build tcl/tk into /opt/eda (macOS and Ubuntu 24.04 only)
	${MAKE} tcl_compile
	${MAKE} tcl_install
	${MAKE} tk_compile
	${MAKE} tk_install

${tclver}:
	test -f ${tclver}-src.tar.gz ||wget https://downloads.sourceforge.net/project/tcl/Tcl/${ttver}/${tclver}-src.tar.gz
	tar zxf ${tclver}-src.tar.gz

tcl_compile: ${tclver}
	cd ${tclver}/unix && \
	./configure --prefix=${TK_PREFIX} CFLAGS="${CFLAGS}" && \
	make

tcl_install:
	cd ${tclver}/unix; ${SUDO} make install

${tkver}:
	test -f ${tkver}-src.tar.gz || wget https://downloads.sourceforge.net/project/tcl/Tcl/${ttver}/${tkver}-src.tar.gz
	tar zxf ${tkver}-src.tar.gz

tk_compile: ${tkver}
	cd ${tkver}/unix && \
	./configure --prefix=${TK_PREFIX} \
	--with-tcl=${TK_PREFIX}/lib \
	--with-x --x-includes=${X11_INC} --x-libraries=${X11_LIB} CFLAGS="${CFLAGS}" && \
	make

tk_install:
	cd ${tkver}/unix; ${SUDO} make install
ifeq (${OS},mac)
	-test -f ${TK_PREFIX}/bin/wish${ttver} &&  \
	${SUDO} install_name_tool -change ${TK_PREFIX}/lib:${X11_LIB}/libtk${ttver}.dylib \
	${TK_PREFIX}/lib/libtk${ttver}.dylib ${TK_PREFIX}/bin/wish${ttver}
	-test -f ${TK_PREFIX}/bin/wish8.6 && \
	${SUDO} install_name_tool -change ${TK_PREFIX}/lib:${X11_LIB}/libtk8.6.dylib \
	${TK_PREFIX}/lib/libtk8.6.dylib ${TK_PREFIX}/bin/wish8.6
endif

#--------------------------------------------------------------------
# MAGIC
#--------------------------------------------------------------------
magic_compile:
	$(call git_get,magic,https://github.com/RTimothyEdwards/magic,${MAGIC_VER})
ifeq (${VER},26.04)
	cd magic && python3 ../patch_legacy_c.py --apply .
	cd magic &&  ./configure CC=${CC_GCC} CXX=${CC_GPP}  --prefix=${TK_PREFIX} --with-tcl \
	--with-tk --with-opengl  \
	--with-cairo  CFLAGS="${CFLAGS} -std=gnu11"&& \
	make
else
	perl -pe "s/-g/-g -Wno-error=implicit-function-declaration/ig" -i magic/configure
	cd magic && ./configure CC=${CC_GCC} CXX=${CC_GPP}  --prefix=${TK_PREFIX} --with-tcl=${TK_PREFIX}/lib \
	--with-tk=${TK_PREFIX}/lib --x-includes=${X11_INC} --x-libraries=${X11_LIB} \
	--with-cairo=${X11_INC}/cairo  --with-opengl=${X11_LIB} CFLAGS="${CFLAGS}" && \
	make
endif

magic_install:
	cd magic && ${SUDO} make install
ifeq (${OS},mac)
#- tk installs as libtk8.6.dylib (not libtk8.6.13), and magic records it
#- with a bogus "/opt/eda/lib:/usr/X11/lib/" prefix; point it at the real one
	${SUDO} install_name_tool -change ${TK_PREFIX}/lib:${X11_LIB}/libtk8.6.dylib ${TK_PREFIX}/lib/libtk8.6.dylib ${TK_PREFIX}/lib/magic/tcl/magicexec
endif

#--------------------------------------------------------------------
# XSchem
#--------------------------------------------------------------------
xschem_compile:
	$(call git_get,xschem,https://github.com/StefanSchippers/xschem.git,${XSCHEM_VER})
	cd xschem && ./configure --prefix=${EDA_PREFIX}
ifeq (${OS},mac)
	perl -ibak -pe "s/CFLAGS/#CFLAGS/ig;s/LDFLAGS/#LDFLAGS/ig" xschem/Makefile.conf
	echo -e "CFLAGS=-I${X11_INC} -I${X11_INC}/cairo -I${TK_PREFIX}/include -I${BREW_DIR}/opt/jpeg-turbo/include  -O2\n LDFLAGS= -L${TK_PREFIX}/lib -L${X11_LIB} -L${BREW_DIR}/opt/jpeg-turbo/lib -lm -ljpeg -lcairo  -lX11 -lXrender -lxcb -lxcb-render -lX11-xcb -lXpm -ltcl8.6 -ltk8.6" >> xschem/Makefile.conf
endif
	cd xschem && make

xschem_install:
	cd xschem && ${SUDO} make install
ifeq (${OS},mac)
	${SUDO} install_name_tool -change ${TK_PREFIX}/lib:${X11_LIB}/libtk8.6.dylib \
	${TK_PREFIX}/lib/libtk8.6.dylib ${EDA_PREFIX}/bin/xschem
endif

#--------------------------------------------------------------------
# Netgen
#--------------------------------------------------------------------
netgen_compile:
	$(call git_get,netgen,https://github.com/RTimothyEdwards/netgen.git,${NETGEN_VER})
ifeq (${OS},mac)
	perl -pe "s/-g/-g -Wno-error=implicit-function-declaration/ig" -i netgen/configure
	cd netgen && ./configure --prefix ${EDA_PREFIX}/ --with-tclincls=${TK_PREFIX}/include --with-tkincls=${TK_PREFIX}/include --with-tcl=${TK_PREFIX}/lib \
	--with-tk=${TK_PREFIX}/lib --x-includes=${X11_INC} --x-libraries=${X11_LIB}&& \
	make
else
ifeq (${VER},26.04)
	cd netgen &&  ./configure CC=${CC_GCC} CXX=${CC_GPP}  --prefix=${EDA_PREFIX} CFLAGS="${CFLAGS} -std=gnu17"&& \
	make
else
	cd netgen && ./configure --prefix ${EDA_PREFIX}/ && make
endif
endif

netgen_install:
	cd netgen && ${SUDO} make install
ifeq (${OS},mac)
	${SUDO} install_name_tool -change ${TK_PREFIX}/lib:${X11_LIB}/libtk8.6.dylib \
	${TK_PREFIX}/lib/libtk8.6.dylib ${EDA_PREFIX}/lib/netgen/tcl/netgenexec
endif

#--------------------------------------------------------------------
# ngspice
#--------------------------------------------------------------------
#- Built out of tree in ngspice/release. OSDI and KLU are on by default
#- from ngspice 39, and OSDI is what loads the IHP models (see openvaf).
#- On macOS, OpenMP needs gcc from Homebrew; Apple clang has none.
ifeq (${OS},mac)
NGSPICE_CONF = CC=${CC_GCC} CXX=${CC_GPP} \
	--x-includes=${X11_INC} --x-libraries=${X11_LIB} \
	--with-readline=${BREW_DIR}/opt/readline \
	CFLAGS="-O2 -I${X11_INC}/freetype2 -I${BREW_DIR}/include -I${BREW_DIR}/opt/libomp/include -I${BREW_DIR}/opt/readline/include" \
	LDFLAGS="-L${BREW_DIR}/opt/readline/lib -L${BREW_DIR}/opt/libomp/lib -L${BREW_DIR}/lib -fopenmp"
else
NGSPICE_CONF = --x-includes=/usr/include/X11 --x-libraries=/usr/lib/X11 \
	--with-readline=yes CFLAGS="-O2"
endif

ngspice_compile:
	$(call git_get,ngspice,https://git.code.sf.net/p/ngspice/ngspice,${NGSPICE_VER})
#- autoconf looks for its aux dir in ., .. and ../.., and this folder has
#- an install.sh, so libtoolize puts ltmain.sh here instead of in ngspice/
#- ("required file ./ltmain.sh not found"). Pin the aux dir to ngspice/.
	cd ngspice && git checkout -q configure.ac && \
	  perl -pi -e 's/^AM_INIT_AUTOMAKE/AC_CONFIG_AUX_DIR([.])\n$$&/' configure.ac && \
	  ./autogen.sh
	mkdir -p ngspice/release
	cd ngspice/release && ../configure --prefix ${EDA_PREFIX}/ \
	  --with-x --enable-xspice --enable-openmp --enable-pss --enable-cider \
	  --enable-osdi --disable-debug ${NGSPICE_CONF}
	cd ngspice/release && make -j${JOBS}

ngspice_install:
	cd ngspice/release && ${SUDO} make install

#- Old names, the lecture notes still mention them
ngspice2_compile: ngspice_compile
ngspice2_install: ngspice_install

#--------------------------------------------------------------------
# icarus verilog
#--------------------------------------------------------------------
iverilog_compile:
	$(call git_get,iverilog,https://github.com/steveicarus/iverilog.git,${IVERILOG_VER})
ifeq (${OS},mac)
	cd iverilog && sh autoconf.sh && CC=clang CXX=clang++ CFLAGS="-include mach-o/dyld.h" \
	  ./configure --prefix ${EDA_PREFIX} LDFLAGS="-L${BREW_DIR}/opt/bison/lib" --enable-libvvp && make -j${JOBS}
else
	cd iverilog && sh autoconf.sh && ./configure --prefix ${EDA_PREFIX} --enable-libvvp && make -j${JOBS}
endif

iverilog_install:
	cd iverilog && ${SUDO} make install
ifeq (${OS},mac)
	${SUDO} install_name_tool -change libvvp.so ${EDA_PREFIX}/lib/libvvp.so ${EDA_PREFIX}/bin/vvp
endif

#--------------------------------------------------------------------
# yosys
#--------------------------------------------------------------------
#- yosys is a CMake project from v0.6x; there is no top-level Makefile.
#- The bundled submodules (fmt, cxxopts, slang, ...) avoid system copies.
ifeq (${OS},mac)
YOSYS_CMAKE_OS = -D CMAKE_PREFIX_PATH="${BREW_DIR};${BREW_DIR}/opt/libffi;${BREW_DIR}/opt/readline;${BREW_DIR}/opt/tcl-tk"
endif

#- With Python (pyosys): LibreLane runs its synthesis as "yosys -y
#- script.py". Built against the venv, which has pybind11 and the
#- packages those scripts import (click, from librelane). The generated
#- wrapper (pyosys/wrappers.cc) takes several GB to compile, so it is
#- built alone first; in parallel with the rest it ran a 6 GB machine
#- out of memory.
yosys_compile: venv
	${VENV}/bin/python3 -m pip install -q 'pybind11>3,<4' 'cxxheaderparser>=1.4' click
	$(call git_get,yosys,https://github.com/YosysHQ/yosys.git,${YOSYS_VER})
	cd yosys && git submodule update --init --recursive
	cmake -S yosys -B yosys/build -D CMAKE_INSTALL_PREFIX=${EDA_PREFIX} \
	  -D CMAKE_BUILD_TYPE=Release -D YOSYS_USE_BUNDLED_LIBS=ON \
	  -D YOSYS_ENABLE_UNIT_TESTS=OFF \
	  -D YOSYS_WITH_PYTHON=ON -D Python3_EXECUTABLE=${VENV}/bin/python3 \
	  ${YOSYS_CMAKE_OS}
	cmake --build yosys/build -j 1 --target pyosys
	cmake --build yosys/build -j ${JOBS}

#- yosys and openroad embed Python, and an embedded Python does not see
#- the venv: LibreLane's scripts then fail with "No module named
#- 'click'". $(call py_wrap,name) moves bin/name to libexec/ and puts a
#- wrapper in bin/ that adds the venv's site-packages to PYTHONPATH
#- (LibreLane's own Nix package does the same).
VENV_SITE = $(shell ${VENV}/bin/python3 -c 'import site; print(site.getsitepackages()[0])' 2>/dev/null)
define py_wrap
	${SUDO} mkdir -p ${EDA_PREFIX}/libexec
	if ! head -c2 ${EDA_PREFIX}/bin/$1 | grep -q '#!'; then ${SUDO} mv -f ${EDA_PREFIX}/bin/$1 ${EDA_PREFIX}/libexec/$1; fi
	printf '#!/bin/sh\nPYTHONPATH="%s$${PYTHONPATH:+:$$PYTHONPATH}" exec %s "$$@"\n' \
	  "${VENV_SITE}" "${EDA_PREFIX}/libexec/$1" | ${SUDO} tee ${EDA_PREFIX}/bin/$1 > /dev/null
	${SUDO} chmod 755 ${EDA_PREFIX}/bin/$1
endef

#- From libexec/ yosys still finds ../share/yosys; yosys-abc via a link.
yosys_install:
	${SUDO} cmake --install yosys/build
	$(call py_wrap,yosys)
	${SUDO} ln -sf ../bin/yosys-abc ${EDA_PREFIX}/libexec/yosys-abc
	${EDA_PREFIX}/bin/yosys -V

#--------------------------------------------------------------------
# OpenVAF-Reloaded: Verilog-A to OSDI, for the IHP models in ngspice
#--------------------------------------------------------------------
#- The release binary is called openvaf-r, which is the name the IHP
#- scripts look for. There is no linux-aarch64 release, so on ARM Linux
#- it is built from source with cargo against the system LLVM.
OPENVAF_URL=https://github.com/OpenVAF/OpenVAF-Reloaded/releases/download/${OPENVAF_VER}
ifeq (${OS},mac)
ifeq (${UNAME_M},arm64)
OPENVAF_TAR=openvaf-r-${OPENVAF_VER}-macos-aarch64.tar.gz
else
OPENVAF_TAR=openvaf-r-${OPENVAF_VER}-macos-x86_64.tar.gz
endif
else
ifeq (${UNAME_M},x86_64)
OPENVAF_TAR=openvaf-r-${OPENVAF_VER}-linux-x86_64.tar.gz
endif
endif

openvaf_install: ## Install openvaf-r (release binary, or cargo build on ARM Linux)
#- The release is a bin/ + lib/ tree (it ships its own libLLVM), so the
#- whole tree goes to lib/openvaf-r and bin/openvaf-r links to it. The
#- macOS v24.0.2mob dylibs were changed after signing and are killed on
#- load ("Killed: 9"); re-signing them ad hoc fixes that.
ifneq (${OPENVAF_TAR},)
	rm -rf openvaf && mkdir -p openvaf
	cd openvaf && curl -fsSL -o ${OPENVAF_TAR} ${OPENVAF_URL}/${OPENVAF_TAR} && tar xzf ${OPENVAF_TAR}
ifeq (${OS},mac)
	cd openvaf/openvaf-r-*/ && codesign --force --sign - lib/*.dylib
endif
	${SUDO} rm -rf ${EDA_PREFIX}/lib/openvaf-r
	${SUDO} mkdir -p ${EDA_PREFIX}/lib/openvaf-r
	${SUDO} cp -R openvaf/openvaf-r-*/. ${EDA_PREFIX}/lib/openvaf-r/
	${SUDO} ln -sf ${EDA_PREFIX}/lib/openvaf-r/bin/openvaf-r ${EDA_PREFIX}/bin/openvaf-r
else
	$(call git_get,openvaf,https://github.com/OpenVAF/OpenVAF-Reloaded.git,${OPENVAF_VER})
	cd openvaf && ./configure && ./build.sh --release --bin openvaf-r
	${SUDO} install -m 755 openvaf/target/release/openvaf-r ${EDA_PREFIX}/bin/openvaf-r
endif
#- Older IHP releases and other scripts call it openvaf
	${SUDO} ln -sf openvaf-r ${EDA_PREFIX}/bin/openvaf
	${EDA_PREFIX}/bin/openvaf-r --version

#--------------------------------------------------------------------
# ADMS: Verilog-A to C++, for the IHP models in Xyce (buildxyceplugin)
#--------------------------------------------------------------------
#- Ubuntu ships adms in apt (see requirements); Homebrew does not, so on
#- macOS it is built from the release tarball, which needs no perl XML.
adms_compile:
ifeq (${OS},mac)
	test -f adms-${ADMS_VER}.tar.gz || wget -q https://github.com/Qucs/ADMS/releases/download/release-${ADMS_VER}/adms-${ADMS_VER}.tar.gz
	rm -rf adms-${ADMS_VER} && tar xzf adms-${ADMS_VER}.tar.gz
	cd adms-${ADMS_VER} && PATH=${BREW_DIR}/opt/bison/bin:${BREW_DIR}/opt/flex/bin:$$PATH \
	  ./configure --prefix=${EDA_PREFIX} CFLAGS="-O2 -Wno-error=implicit-function-declaration" && make -j${JOBS}
else
	admsXml --version
endif

adms_install:
ifeq (${OS},mac)
	cd adms-${ADMS_VER} && ${SUDO} make install
endif

#--------------------------------------------------------------------
# Trilinos + Xyce
#--------------------------------------------------------------------
#- Serial build with the option set Xyce ships (trilinos-base.cmake).
#- Trilinos goes in its own prefix, Xyce into /opt/eda/bin.
TRILINOS_PREFIX=${EDA_PREFIX}/trilinos
ifeq (${OS},mac)
#- BLAS/LAPACK from Accelerate, given as the framework path. The string
#- "-framework Accelerate" ends up quoted as one argument in the exported
#- Trilinos config, and clang then rejects Xyce's link line.
ACCELERATE := $(shell xcrun --show-sdk-path)/System/Library/Frameworks/Accelerate.framework
XYCE_CMAKE_OS = -D CMAKE_C_COMPILER=clang -D CMAKE_CXX_COMPILER=clang++ \
	-D CMAKE_PREFIX_PATH="${BREW_DIR};${BREW_DIR}/opt/suite-sparse;${BREW_DIR}/opt/fftw" \
	-D BISON_EXECUTABLE=${BREW_DIR}/opt/bison/bin/bison \
	-D FLEX_EXECUTABLE=${BREW_DIR}/opt/flex/bin/flex \
	-D FLEX_INCLUDE_DIR=${BREW_DIR}/opt/flex/include
TRILINOS_CMAKE_OS = -D CMAKE_C_COMPILER=clang -D CMAKE_CXX_COMPILER=clang++ \
	-D Trilinos_ENABLE_Fortran=OFF \
	-D CMAKE_C_FLAGS="-Wno-error=implicit-function-declaration" \
	-D TPL_BLAS_LIBRARIES=${ACCELERATE} \
	-D TPL_LAPACK_LIBRARIES=${ACCELERATE} \
	-D AMD_INCLUDE_DIRS=${BREW_DIR}/opt/suite-sparse/include/suitesparse \
	-D AMD_LIBRARY_DIRS=${BREW_DIR}/opt/suite-sparse/lib
else
XYCE_CMAKE_OS =
TRILINOS_CMAKE_OS = -D AMD_INCLUDE_DIRS=/usr/include/suitesparse
endif

trilinos_compile:
	$(call git_get,xyce,https://github.com/Xyce/Xyce.git,${XYCE_VER})
	test -d trilinos || git clone --depth 1 --branch ${TRILINOS_VER} https://github.com/trilinos/Trilinos.git trilinos
#- Two unused accessors in kokkos-kernels 4.0 name a member that does not
#- exist; Apple clang 17 rejects them ("no member named 'sort_option'").
	perl -ni -e 'print unless /this->sort_option/' \
	  trilinos/packages/kokkos-kernels/sparse/src/KokkosSparse_spadd_handle.hpp
	cmake -S trilinos -B trilinos-build \
	  -C xyce/cmake/trilinos/trilinos-base.cmake \
	  -D CMAKE_INSTALL_PREFIX=${TRILINOS_PREFIX} \
	  -D CMAKE_BUILD_TYPE=Release \
	  -D CMAKE_POLICY_VERSION_MINIMUM=3.5 \
	  ${TRILINOS_CMAKE_OS}
	cmake --build trilinos-build -j ${JOBS}

trilinos_install:
	${SUDO} cmake --install trilinos-build

xyce_compile:
	$(call git_get,xyce,https://github.com/Xyce/Xyce.git,${XYCE_VER})
	cmake -S xyce -B xyce-build \
	  -D CMAKE_INSTALL_PREFIX=${EDA_PREFIX} \
	  -D CMAKE_BUILD_TYPE=Release \
	  -D Trilinos_ROOT=${TRILINOS_PREFIX} \
	  -D Xyce_PLUGIN_SUPPORT=ON \
	  -D CMAKE_POLICY_VERSION_MINIMUM=3.5 \
	  ${XYCE_CMAKE_OS}
	cmake --build xyce-build -j ${JOBS}

xyce_install:
	${SUDO} cmake --install xyce-build
#- CMake installs buildxyceplugin.sh; the IHP scripts call buildxyceplugin
	${SUDO} ln -sf buildxyceplugin.sh ${EDA_PREFIX}/bin/buildxyceplugin
	${EDA_PREFIX}/bin/Xyce -v

#--------------------------------------------------------------------
# PDKs through ciel
#--------------------------------------------------------------------
#- ciel downloads prebuilt open_pdks output instead of building it: about
#- 1 GB and seconds per PDK, against ~8 GB and hours for open_pdks. It
#- puts each version in ${PDK_ROOT}/ciel/ and links sky130A, ihp-sg13g2
#- and friends to it. An existing directory that is not a ciel link is
#- left alone, so an old open_pdks install is never deleted by this.
#- System python on 26.04 refuses pip (PEP 668), so ciel goes into the
#- same venv the lecture notes use, ${EDA_PREFIX}/python3.
VENV = ${EDA_PREFIX}/python3
CIEL ?= $(shell command -v ciel 2>/dev/null || echo ${VENV}/bin/ciel)
SKY130_LIBS = -l sky130_fd_pr -l sky130_fd_sc_hd -l sky130_fd_io

#- The python venv everything python goes into (PEP 668 forbids the
#- system one on 26.04): ciel, librelane, and pybind11 for yosys.
venv:
	if ! test -x ${VENV}/bin/python3; then \
	  ${SUDO} mkdir -p ${VENV} && ${SUDO} chown $$(id -u):$$(id -g) ${VENV} && ${PYTHON} -m venv ${VENV}; \
	fi

ciel_install: venv
	test -x ${CIEL} || ${VENV}/bin/python3 -m pip install -q --upgrade ciel
	${CIEL} --version | head -1

pdk_root:
	test -d ${PDK_ROOT} || (${SUDO} mkdir -p ${PDK_ROOT} && ${SUDO} chown -R $$(id -u):$$(id -g) ${PDK_ROOT})

pdk: ciel_install pdk_root ## Install the sky130A PDK into PDK_ROOT through ciel
	if [ -e ${PDK_ROOT}/sky130A ] && ! readlink ${PDK_ROOT}/sky130A | grep -q ciel/; then \
	  echo "pdk: ${PDK_ROOT}/sky130A is not from ciel, leaving it alone (remove it to switch)"; \
	else \
	  ${CIEL} enable --pdk-family sky130 --pdk-root ${PDK_ROOT} ${SKY130_LIBS} ${CIEL_SKY130}; \
	fi

#- Optional. Needs openvaf (and Xyce for the plugins) from "make simulators".
ihp: ciel_install pdk_root ## Optional: IHP sg13g2 PDK through ciel, then ihp_models
	if [ -e ${PDK_ROOT}/ihp-sg13g2 ] && ! readlink ${PDK_ROOT}/ihp-sg13g2 | grep -q ciel/; then \
	  echo "ihp: ${PDK_ROOT}/ihp-sg13g2 is not from ciel, updating it with git instead"; \
	  ${MAKE} ihp_git; \
	else \
	  ${CIEL} enable --pdk-family ihp-sg13g2 --pdk-root ${PDK_ROOT} ${CIEL_IHP}; \
	fi
	${MAKE} ihp_models

#- For an IHP install that is a git clone (the old install_ihp.sh way)
#- Refuses to move a clone with local edits, so nothing of yours is lost.
ihp_git:
	cd $$(cd ${PDK_ROOT}/ihp-sg13g2/.. && pwd -P) && \
	if [ -n "$$(git status --porcelain --untracked-files=no)" ]; then \
	  echo "ihp_git: $$(pwd) has local changes, not updating it. Commit or stash them, or remove the ihp-sg13g2 link to switch to ciel."; \
	else \
	  git fetch -q origin && git checkout -q ${CIEL_IHP} && echo "ihp_git: $$(pwd) at ${CIEL_IHP}"; \
	fi

#- Compile the IHP Verilog-A models: OSDI for ngspice, plugins for Xyce.
#- The OSDI files land in libs.tech/ngspice/osdi, which the IHP
#- .spiceinit loads; the plugins in libs.tech/xyce/plugins, which the
#- IHP Xyce testbenches pass to Xyce -plugin.
IHP_VA = ${PDK_ROOT}/ihp-sg13g2/libs.tech/verilog-a
IHP_PLUGINS = ${PDK_ROOT}/ihp-sg13g2/libs.tech/xyce/plugins
ihp_models:
	cd ${IHP_VA} && PATH=${EDA_PREFIX}/bin:$$PATH bash openvaf-compile-va.sh
	ls ${PDK_ROOT}/ihp-sg13g2/libs.tech/ngspice/osdi/*.osdi
	mkdir -p ${IHP_PLUGINS}
#- buildxyceplugin.sh cd's to its destination before running ADMS, and
#- ADMS resolves `include files from there. So each model is built in a
#- copy of its own folder, and the library copied out afterwards under
#- the name the IHP testbenches use: Xyce_Plugin_<NAME>.so (also on
#- macOS, where CMake names it libXyce_Plugin_<NAME>.dylib). mosvar ships
#- a discipline.h that ADMS cannot parse; without it ADMS uses its own.
	if ! test -x ${EDA_PREFIX}/bin/buildxyceplugin.sh; then \
	  echo "ihp_models: no Xyce in ${EDA_PREFIX}, skipping the Xyce plugins"; exit 0; fi; \
	set -e; for m in psp103:PSP103_VA r3_cmc:R3_CMC_VA mosvar:MOSVAR_VA; do \
	  d=$${m%%:*}; n=Xyce_Plugin_$${m##*:}; \
	  if [ ! -d ${IHP_VA}/$$d ]; then echo "skip $$d: not in this IHP version"; continue; fi; \
	  tmp=$$(mktemp -d); cp ${IHP_VA}/$$d/* $$tmp/; rm -f $$tmp/discipline.h; \
	  (cd $$tmp && PATH=${EDA_PREFIX}/bin:$$PATH buildxyceplugin.sh -o $$n $$tmp/$$d.va $$tmp > build.out 2>&1) \
	    || { tail -20 $$tmp/build.out; tail -20 $$tmp/buildxyceplugin.log; exit 1; }; \
	  cp $$tmp/lib$$n.* ${IHP_PLUGINS}/; \
	  ln -sf $$(cd ${IHP_PLUGINS} && ls lib$$n.* | head -1) ${IHP_PLUGINS}/$$n.so; \
	  echo "built ${IHP_PLUGINS}/$$n.so"; \
	  rm -rf $$tmp; \
	done; \
	ls -l ${IHP_PLUGINS}

#--------------------------------------------------------------------
# Digital flow: LibreLane, natively (no Nix, no Docker)
#--------------------------------------------------------------------
#- LibreLane is a python package; the work is done by the tools it
#- calls: yosys, OpenROAD (with OpenSTA), magic, netgen, KLayout,
#- verilator and iverilog. OpenROAD is the only one that is not packaged
#- for macOS or Ubuntu, so it is built here, at the commit LibreLane pins
#- in its nix/openroad.nix. The IP scripts call "openlane --manual-pdk",
#- the LibreLane 2 name, so openlane links to librelane.
librelane: ## Install LibreLane and what it runs: OpenROAD, KLayout
	${MAKE} openroad_compile openroad_install
	${MAKE} klayout_install
	${MAKE} librelane_install

#- OpenROAD's own DependencyInstaller.sh writes to /usr/local and builds
#- Boost and friends from source. Here the libraries come from apt or
#- Homebrew (see requirements); only CUDD, and or-tools and lemon on
#- Linux, are not packaged, and they go into ${EDA_PREFIX}.
#-
#- lemon: Ubuntu's liblemon-dev 1.3.1 uses std::allocator::construct,
#- which C++20 removed ("has no member named 'construct'"). OpenROAD's
#- fork fixes that; Homebrew's lemon-graph tap is the same fork.
lemon_install:
ifeq (${OS},mac)
	@echo "lemon comes from Homebrew (make requirements)"
else
	$(call git_get,lemon-graph,https://github.com/The-OpenROAD-Project/lemon-graph.git,${LEMON_VER})
	perl -ni -e 'print unless /CMAKE_POLICY\(SET CMP0048 OLD\)/' lemon-graph/CMakeLists.txt
	cmake -S lemon-graph -B lemon-graph/build -D CMAKE_INSTALL_PREFIX=${EDA_PREFIX} -D CMAKE_POLICY_VERSION_MINIMUM=3.5
	cmake --build lemon-graph/build -j ${JOBS}
	${SUDO} cmake --install lemon-graph/build
endif

cudd_compile:
	$(call git_get,cudd,https://github.com/The-OpenROAD-Project/cudd.git,${CUDD_VER})
	cd cudd && autoreconf -fi && ./configure --prefix=${EDA_PREFIX} && make -j ${JOBS}

cudd_install:
	cd cudd && ${SUDO} make install

#- or-tools: Homebrew on macOS. Google's prebuilt tarball on x86_64
#- Linux (the ubuntu-24.04 one, which OpenROAD also uses on 25.04 and
#- later). On ARM Linux there is no tarball, so it is built from source.
#- SCIP's bundled tinycthread.h #defines once_flag and call_once; when
#- glibc 2.42's stdlib.h (which declares both) comes after, they clash
#- ("conflicting types for 'pthread_once_t'"). The fetched header is
#- patched to include stdlib.h before its macros.
TINYCTHREAD = or-tools-build/_deps/scip-src/src/tinycthread/tinycthread.h
ortools_install:
ifeq (${OS},mac)
	@echo "or-tools comes from Homebrew (make requirements)"
else ifeq (${UNAME_M},x86_64)
	test -f ${ORTOOLS_PREFIX}/lib/libortools.so || ( \
	  wget -q -O ortools.tar.gz https://github.com/google/or-tools/releases/download/v${ORTOOLS_VER}/or-tools_amd64_ubuntu-24.04_cpp_v${ORTOOLS_VER_FULL}.tar.gz && \
	  ${SUDO} mkdir -p ${ORTOOLS_PREFIX} && ${SUDO} tar --strip 1 -C ${ORTOOLS_PREFIX} -xzf ortools.tar.gz && rm ortools.tar.gz )
else
	if ! test -f ${ORTOOLS_PREFIX}/lib/libortools.so; then \
	  test -d or-tools || git clone -q --depth 1 -b v${ORTOOLS_VER} https://github.com/google/or-tools.git; \
	  cmake -S or-tools -B or-tools-build -DBUILD_DEPS=ON -DBUILD_EXAMPLES=OFF -DBUILD_SAMPLES=OFF \
	    -DBUILD_TESTING=OFF -DCMAKE_INSTALL_PREFIX=${ORTOOLS_PREFIX} -DCMAKE_CXX_FLAGS=-w -DCMAKE_C_FLAGS=-w; \
	  perl -0pi -e 's/(\n  #define once_flag pthread_once_t)/\n  #include <stdlib.h> \/* aicex: before the macros, for glibc 2.42 *\/$$1/ unless /aicex: before the macros/' ${TINYCTHREAD}; \
	  cmake --build or-tools-build -j ${JOBS}; \
	  ${SUDO} cmake --install or-tools-build; \
	fi
endif

#- macOS: Tcl 8.6 from "make tt" (Homebrew's tcl-tk is Tcl 9), libomp
#- passed by hand because Apple clang does not find it, and Boost 1.92's
#- stacktrace needs to be told _Unwind_Backtrace exists, and the link
#- needs Homebrew's lib for or-tools' zstd. No GUI, so no Qt.
ifeq (${OS},mac)
OPENROAD_CMAKE_OS = -D TCL_LIBRARY=${TK_PREFIX}/lib/libtcl8.6.dylib \
	-D TCL_HEADER=${TK_PREFIX}/include/tcl.h \
	-D OpenMP_ROOT=${BREW_DIR}/opt/libomp \
	-D FLEX_INCLUDE_DIR=${BREW_DIR}/opt/flex/include \
	-D CMAKE_CXX_FLAGS=-DBOOST_STACKTRACE_GNU_SOURCE_NOT_REQUIRED \
	-D CMAKE_EXE_LINKER_FLAGS=-L${BREW_DIR}/lib \
	-D "CMAKE_PREFIX_PATH=${EDA_PREFIX};${BREW_DIR}/opt/or-tools;${BREW_DIR}/opt/lemon-graph;${BREW_DIR}/opt/libomp;${BREW_DIR}"
else
#- /usr first: or-tools installs the Boost it bundled (1.87) in its prefix,
#- and OpenROAD must take the system one, like everything else here.
OPENROAD_CMAKE_OS = -D "CMAKE_PREFIX_PATH=/usr;${EDA_PREFIX};${ORTOOLS_PREFIX}" \
	-D LEMON_DIR=${EDA_PREFIX}/share/lemon/cmake
endif

#- SWIG for the OpenROAD build only: built in this folder, not installed
SWIG_LOCAL = $(CURDIR)/swig-${SWIG_VER}-install
swig_compile:
	test -x ${SWIG_LOCAL}/bin/swig || ( \
	  wget -q -O swig-${SWIG_VER}.tar.gz https://github.com/swig/swig/archive/refs/tags/v${SWIG_VER}.tar.gz && \
	  tar xzf swig-${SWIG_VER}.tar.gz && cd swig-${SWIG_VER} && ./autogen.sh && \
	  ./configure --prefix=${SWIG_LOCAL} --without-alllang --with-python3 && \
	  make -j ${JOBS} && make install )

openroad_compile:
	${MAKE} swig_compile cudd_compile cudd_install lemon_install ortools_install
	$(call git_get,openroad,https://github.com/The-OpenROAD-Project/OpenROAD.git,${OPENROAD_VER})
	cd openroad && git submodule update --init --recursive
	cmake -S openroad -B openroad-build \
	  -D CMAKE_BUILD_TYPE=Release \
	  -D CMAKE_INSTALL_PREFIX=${EDA_PREFIX} \
	  -D BUILD_GUI=OFF -D ENABLE_TESTS=OFF \
	  -D SWIG_EXECUTABLE=${SWIG_LOCAL}/bin/swig -D SWIG_DIR=${SWIG_LOCAL}/share/swig/${SWIG_VER} \
	  ${OPENROAD_CMAKE_OS}
	cmake --build openroad-build -j ${JOBS} --target openroad sta

#- Only the two programs LibreLane runs are built: "all" also builds the
#- unit-test fixtures, which need googletest. OpenROAD carries its Tcl
#- scripts inside the binary, so installing is copying two files.
openroad_install:
	${SUDO} install -m 755 openroad-build/bin/openroad openroad-build/src/sta/sta ${EDA_PREFIX}/bin/
	$(call py_wrap,openroad)
	${EDA_PREFIX}/bin/openroad -version

#- The KLayout program: Homebrew cask on macOS (linked into bin), apt on
#- Linux. The klayout python module comes with LibreLane from pip.
klayout_install:
ifeq (${OS},mac)
	test -d /Applications/KLayout/klayout.app || brew install --cask klayout
	${SUDO} ln -sf /Applications/KLayout/klayout.app/Contents/MacOS/klayout ${EDA_PREFIX}/bin/klayout
else
	command -v klayout || sudo apt -y install klayout
endif

librelane_install: ciel_install
	${VENV}/bin/python3 -m pip install -q librelane==${LIBRELANE_VER}
	${SUDO} ln -sf ${VENV}/bin/librelane ${EDA_PREFIX}/bin/librelane
	${SUDO} ln -sf ${VENV}/bin/librelane ${EDA_PREFIX}/bin/openlane
	${VENV}/bin/librelane --version | head -1

#--------------------------------------------------------------------
# Checks
#--------------------------------------------------------------------
check: ## sky130 in ngspice, a LibreLane run; IHP and Xyce too if installed
	PATH=${EDA_PREFIX}/bin:$$PATH PDK_ROOT=${PDK_ROOT} bash sim_check/run.sh
	${MAKE} check_librelane

check_librelane: ## Only the LibreLane run (spm example, RTL to GDS)
	PATH=${EDA_PREFIX}/bin:${VENV}/bin:$$PATH PDK_ROOT=${PDK_ROOT} bash sim_check/librelane.sh

doctor: ## Print installed tool versions and the PDKs found
	@set +e +o pipefail; PATH=${EDA_PREFIX}/bin:$$PATH; \
	v(){ printf "  %-10s " "$$1"; shift; \
	     if ! command -v "$$1" >/dev/null; then echo "MISSING"; return; fi; \
	     out=$$("$$@" 2>&1 | grep -m1 -E '[0-9]' ); echo "$${out:-installed, no version printed}"; }; \
	echo "Tools in ${EDA_PREFIX}/bin (want: magic ${MAGIC_VER}, netgen ${NETGEN_VER}, ${NGSPICE_VER}, librelane ${LIBRELANE_VER}, Xyce ${XYCE_VER}, openvaf ${OPENVAF_VER})"; \
	v magic    magic -dnull -noconsole </dev/null; \
	v netgen   netgen -batch quit </dev/null; \
	v xschem   xschem -v; \
	v ngspice  ngspice -v; \
	v iverilog iverilog -V; \
	v yosys    yosys -V; \
	v openroad openroad -version -no_init -exit; \
	v sta      sta -version -no_init -exit; \
	v klayout  klayout -v; \
	v verilator verilator --version; \
	v librelane librelane --version; \
	v openvaf  openvaf-r --version; \
	v adms     admsXml --version; \
	v Xyce     Xyce -v; \
	printf "  %-10s %s\n" plugin "$$(command -v buildxyceplugin.sh || echo MISSING)"; \
	echo "PDKs in ${PDK_ROOT}"; \
	for p in sky130A ihp-sg13g2; do \
	  if [ -d ${PDK_ROOT}/$$p ]; then echo "  $$p -> $$(readlink ${PDK_ROOT}/$$p || echo directory)"; else echo "  $$p MISSING"; fi; \
	done; \
	printf "  IHP OSDI   "; ls ${PDK_ROOT}/ihp-sg13g2/libs.tech/ngspice/osdi/*.osdi 2>/dev/null | wc -l | tr -d ' '; \
	printf "  IHP Xyce   "; ls ${IHP_PLUGINS}/Xyce_Plugin_* 2>/dev/null | wc -l | tr -d ' '; true

#--------------------------------------------------------------------
# Not part of the default flow
#--------------------------------------------------------------------
gtkwave:
	wget https://github.com/gtkwave/gtkwave/archive/refs/tags/v${GTKWAVE_VER}.tar.gz -O gtkwave-${GTKWAVE_VER}.tar.gz
	tar zxf gtkwave-${GTKWAVE_VER}.tar.gz
	ln -sfn gtkwave-${GTKWAVE_VER}/gtkwave3-gtk3 gtkwave

gtkwave_compile: gtkwave
ifeq (${OS},mac)
	cd gtkwave && export PKG_CONFIG_PATH=/usr/local/lib/pkgconfig/ &&./configure --prefix ${EDA_PREFIX} --disable-tcl --disable-xy && make
else
	cd gtkwave && ./configure --prefix ${EDA_PREFIX} --disable-tcl --disable-xy && make
endif

gtkwave_install:
	cd gtkwave && ${SUDO} make install

openems:
	git clone --recursive https://github.com/thliebig/openEMS-Project.git
