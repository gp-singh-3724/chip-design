# Toolchain setup on macOS (Apple Silicon)

**What you will learn**
- How to install every tool this curriculum uses on a Mac with an M-series chip, in the right order, with Homebrew.
- What each tool is for, so you know why you are installing it.
- How to verify the installation with one script.
- The problems people hit on macOS and the fix for each.
- How to run the tools in Docker or a Linux virtual machine when a native install will not work, and the equivalent Ubuntu commands for when you get a Linux machine.

**Prerequisites**
- A Mac with Apple Silicon (M1 or later) running a recent macOS.
- About 20 GB of free disk space (the RISC-V toolchain and the PDK are large).
- Comfort with the Terminal application. You will type commands and read their output.
- Read `../00-overview/02-learning-path.md` so you know which lessons need which tools; you do not need everything on day one.

---

## 1. Why so many tools

Commercial chip design uses a handful of very expensive integrated suites.
The open-source world does the same jobs with many small tools, each
doing one thing. Here is the map. Install the "Lesson 01" rows first and
the rest when the lesson that needs them arrives.

| Tool | Job | First needed | Install method |
|---|---|---|---|
| Xcode command line tools | C compiler and build tools everything else depends on | Lesson 01 | `xcode-select` |
| Homebrew | Package manager for macOS | Lesson 01 | Install script |
| Icarus Verilog (`iverilog`, `vvp`) | Verilog simulator, simple and forgiving | Lesson 01 | Homebrew |
| GTKWave or Surfer | Waveform viewer | Lesson 01 | Homebrew or download |
| Verilator | Fast Verilog simulator and linter | Lesson 03 | Homebrew |
| Yosys | Logic synthesis | Lesson 02 | Homebrew |
| Python 3 and a virtual environment | For cocotb and scripts | Lesson 02 | Homebrew |
| cocotb | Python testbench framework | Lesson 10 (useful earlier) | pip in venv |
| RISC-V GNU toolchain | Compile C and assembly for your CPU | Lesson 08 | Homebrew tap, formula, or xPack |
| OpenSTA | Static timing analysis | Lesson 09 | Source build, or via OpenLane |
| KLayout | Layout viewer and editor | Lesson 11 | Homebrew cask |
| Magic | Layout tool and DRC for SKY130 | Lesson 11 | Source build, Docker, or via OpenLane's Nix shell |
| Nix | Package manager used to install OpenLane 2 | Lesson 11 | Installer script |
| OpenLane 2 (LibreLane) | RTL to GDS flow | Lesson 11 | Nix |
| Docker Desktop | Fallback for anything that will not build natively | Lesson 11 | Homebrew cask |
| VS Code, Verible | Editor, formatter and linter | Lesson 01 | Homebrew cask, download |

Two alternatives exist that give you many of these in one step; see
section 16 (OSS CAD Suite) and section 17 (Docker). Read the whole
document once before typing anything.

---

## 2. Xcode command line tools

Apple's compilers and build tools. Homebrew and every source build need
them.

```
xcode-select --install
```

A dialog appears; click Install. It takes 5 to 15 minutes. Verify:

```
xcode-select -p
# expected: /Library/Developer/CommandLineTools
clang --version
# expected: Apple clang version 15 or later
```

If you have the full Xcode application installed (from the App Store),
you must also accept its licence once, or builds fail with a message
about the licence agreement:

```
sudo xcodebuild -license accept
```

If you only have the command line tools and not the full Xcode
application, this command errors with "xcode-select: error: tool
'xcodebuild' requires Xcode". That error is harmless; skip the step.

After every major macOS upgrade, run `xcode-select --install` again. The
upgrade often removes the tools silently and the first symptom is
`xcrun: error: invalid active developer path`.

---

## 3. Homebrew

The package manager. Install with the official script:

```
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

On Apple Silicon, Homebrew lives in `/opt/homebrew` (on Intel Macs it was
`/usr/local`). The installer prints two lines to add to your shell
profile; do it now, then open a new terminal:

```
echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> ~/.zprofile
eval "$(/opt/homebrew/bin/brew shellenv)"
```

Verify:

```
brew --version
brew doctor
# "Your system is ready to brew." or a list of warnings, most of which are harmless
which brew
# expected: /opt/homebrew/bin/brew
```

Keep Homebrew current. Run this weekly:

```
brew update && brew upgrade
```

---

## 4. Icarus Verilog

The simulator used in lessons 01 to 09. It compiles Verilog to a byte code
(`iverilog`) and runs it (`vvp`). It is slow but accepts almost anything
and gives helpful errors.

```
brew install icarus-verilog
```

Verify:

```
iverilog -V | head -1
# expected: Icarus Verilog version 12.0 (stable) or later
vvp -V | head -1
```

Smoke test with the lesson 01 files:

```
cd ~/dev/chip-design/lessons/01-gates
iverilog -g2012 -Wall -o sim.out gates.v gates_tb.v
vvp sim.out
```

You should see the truth table printed. The `-g2012` flag enables
SystemVerilog-2012 syntax, which these docs use throughout; put it in
every Makefile.

---

## 5. Waveform viewer: GTKWave, and Surfer as an alternative

A waveform viewer opens the `.vcd` file a simulation writes and shows
every signal against time. You will spend a large fraction of your life in
one.

### 5.1 GTKWave

GTKWave is the traditional tool, and the one the lesson Makefiles call. On
Apple Silicon its history has been messy: for years the Homebrew cask
shipped an old Intel-only build that needed a deprecated Tcl/Tk and did
not launch on new macOS versions. As of 2025 there is a proper Homebrew
formula that builds the current GTK3 version from source. Try that first:

```
brew install gtkwave
```

Verify:

```
gtkwave --version
# expected: GTKWave Analyzer v3.3.x or v3.4.x
```

Then open a waveform:

```
cd ~/dev/chip-design/lessons/01-gates
make wave
```

If the formula is not available or the window does not open, the two
common fallbacks are:

1. The community cask, which packages a prebuilt macOS app:
   ```
   brew install --cask --no-quarantine randomplum/gtkwave/gtkwave
   ```
   The `--no-quarantine` flag stops macOS Gatekeeper from blocking the
   unsigned app. If macOS still refuses to open it, go to System Settings,
   Privacy and Security, and click "Open Anyway".
2. Use Surfer instead (next section) and keep GTKWave for later.

### 5.2 Surfer (recommended alternative)

Surfer is a newer waveform viewer written in Rust. It is fast, has a
modern interface, runs natively on Apple Silicon, reads VCD and FST, and
has a VS Code extension so you can view waves inside the editor. Many
people now use it as their only viewer.

Install: download the macOS build from the Surfer project website
(surfer-project.org) and drag it to Applications, or if you have Rust
installed:

```
cargo install surfer
```

Or the VS Code extension: search "Surfer" in the Extensions view and
install the one published by the Surfer project. Then open any `.vcd`
file in VS Code and it renders.

Verify:

```
surfer --version
```

To make the lesson Makefiles open Surfer instead of GTKWave, change the
`wave` target:

```
wave: run
	surfer gates.vcd &
```

Everything this curriculum says about waveforms applies to either tool;
the concepts are identical.

---

## 6. Verilator

A different kind of simulator: it compiles your Verilog into C++ and then
into a native executable, which runs 10 to 100 times faster than Icarus.
It is also the best free Verilog linter; `verilator --lint-only -Wall` is
the check every lesson's acceptance criteria requires. Verilator only
supports synthesisable code plus a subset of testbench constructs, which
is a feature: if Verilator rejects your design, synthesis probably will
too.

```
brew install verilator
```

Verify:

```
verilator --version
# expected: Verilator 5.0xx
```

Lint the lesson 01 design:

```
cd ~/dev/chip-design/lessons/01-gates
verilator --lint-only -Wall gates.v
```

No output means clean. Verilator's own C++ build needs `make` and a C++
compiler, both of which came with the Xcode command line tools.

---

## 7. Yosys

Logic synthesis: turns Verilog into a netlist of gates. Used from lesson
02 to count cells and see what your code became, and inside OpenLane in
lesson 11.

```
brew install yosys
```

Verify:

```
yosys -V
# expected: Yosys 0.4x or later
```

Smoke test:

```
cd ~/dev/chip-design/lessons/01-gates
yosys -p "read_verilog gates.v; synth -top gates; stat"
```

The `stat` output lists the cells: you should see a few `$_AND_`,
`$_OR_`, `$_XOR_` and `$_NOT_` cells.

---

## 8. Python 3, virtual environments and cocotb

macOS ships a Python, but do not use it; it is old and you cannot install
packages into it. Use Homebrew's:

```
brew install python@3.12
python3 --version
# expected: Python 3.12.x
```

Modern Homebrew Python refuses `pip install` outside a virtual environment
(the error mentions "externally-managed-environment"). This is correct
behaviour: always use a venv. Create one for this repository:

```
cd ~/dev/chip-design
python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install cocotb cocotb-test pytest
```

Add `.venv/` to `.gitignore`. Every time you open a new terminal to work
on the repository, run `source .venv/bin/activate` first; your prompt will
show `(.venv)`.

Verify:

```
cocotb-config --version
# expected: 1.9.x or 2.x
cocotb-config --libpython
# should print the path to Homebrew's libpython, not /usr/bin
```

cocotb drives a simulator (Icarus or Verilator) through the simulator's
VPI or VPI-like interface. It needs the simulator it will use to be on
your `PATH`. Lesson 10 covers the Makefile.

Note on cocotb 2.0: the API changed in some places compared with the 1.x
series (for example `cocotb.start_soon` and the `Clock` module). The
snippets in `../04-verification/02-cocotb.md` say which version they
target. Pin the version in a `requirements.txt` so your regressions do not
break on an upgrade:

```
cocotb==2.0.0
cocotb-test
pytest
```

---

## 9. RISC-V GNU toolchain

From lesson 08 you need a C compiler and assembler that produce RISC-V
machine code for your CPU: `riscv64-unknown-elf-gcc`, `as`, `ld`, `objcopy`
and `objdump`. Three ways to get it, from easiest to hardest.

### 9.1 Option A: Homebrew formulas (easiest)

Homebrew has prebuilt `riscv64-elf-gcc` and `riscv64-elf-binutils`:

```
brew install riscv64-elf-gcc riscv64-elf-binutils riscv64-elf-gdb
```

Verify and check that it can target 32-bit:

```
riscv64-elf-gcc --version
riscv64-elf-gcc -print-multi-lib
```

If the multi-lib list includes an `rv32i` or `rv32im` entry, you can
compile with `-march=rv32i -mabi=ilp32`. If it only shows 64-bit libraries,
you can still assemble and link bare-metal programs that do not use the C
library (which is what lesson 08 does), using `-nostdlib`. For programs
that need `libc`, use option B or C.

### 9.2 Option B: the xPack prebuilt toolchain

The xPack project distributes prebuilt GCC toolchains for macOS arm64 with
full multi-lib support. Download the latest `riscv-none-elf-gcc`
`darwin-arm64` archive from the xpack-dev-tools GitHub releases page,
then:

```
mkdir -p ~/opt
tar xf ~/Downloads/xpack-riscv-none-elf-gcc-*-darwin-arm64.tar.gz -C ~/opt
echo 'export PATH="$HOME/opt/xpack-riscv-none-elf-gcc-14.2.0-3/bin:$PATH"' >> ~/.zprofile
```

Adjust the directory name to the version you downloaded. Note the prefix
is `riscv-none-elf-` rather than `riscv64-unknown-elf-`. The lesson
Makefiles use a `CROSS` variable so you can set `CROSS=riscv-none-elf-`.

macOS may quarantine the downloaded binaries. If you see "cannot be
opened because the developer cannot be verified", run:

```
xattr -dr com.apple.quarantine ~/opt/xpack-riscv-none-elf-gcc-*
```

Alternatively install it with the xpm package manager (needs Node.js):

```
brew install node
npm install --global xpm
xpm install --global @xpack-dev-tools/riscv-none-elf-gcc@latest
```

### 9.3 Option C: build from source with the riscv-software-src tap

This gives you the canonical `riscv64-unknown-elf-` toolchain with any
configuration you like, at the cost of a build that takes one to three
hours and about 10 GB of disk.

```
brew tap riscv-software-src/riscv
brew install riscv-tools
```

This installs `riscv-gnu-toolchain`, `riscv-isa-sim` (Spike, the reference
simulator, very useful for comparing your CPU's behaviour), and `riscv-pk`.
The default build is 64-bit with multilib for rv32. If you need a
specific configuration, clone `riscv-gnu-toolchain` and configure it with
`--with-arch=rv32i --with-abi=ilp32`, per its README.

Verify any option:

```
riscv64-unknown-elf-gcc --version    # or riscv-none-elf-gcc, or riscv64-elf-gcc
```

And compile a test program to check the 32-bit target works:

```
cat > /tmp/t.c <<'EOF'
int add(int a, int b) { return a + b; }
EOF
riscv64-unknown-elf-gcc -march=rv32i -mabi=ilp32 -O2 -c /tmp/t.c -o /tmp/t.o
riscv64-unknown-elf-objdump -d /tmp/t.o
```

You should see `add a0,a0,a1` and `ret` in the disassembly. If you see
64-bit instructions or an error about the ABI, the toolchain lacks rv32
support; use option B.

---

## 10. OpenSTA

Static timing analysis: given a netlist, a cell library and constraints,
it reports the slack on every path. Used from lesson 09 to compare clock
frequencies and in lesson 11 inside OpenLane. There is no Homebrew formula
at the time of writing. Two options:

### 10.1 Use the copy inside OpenLane

OpenLane's Nix environment (section 13) includes `sta` (OpenSTA's
executable). Once OpenLane is installed, run `nix-shell` in its directory
and `sta` is on the path. This is the least effort and gets you the
version OpenLane was tested with.

### 10.2 Build from source

```
brew install cmake swig bison flex eigen tcl-tk zlib
git clone --recursive https://github.com/parallaxsw/OpenSTA.git ~/src/OpenSTA
cd ~/src/OpenSTA
mkdir build && cd build
cmake .. -DCMAKE_PREFIX_PATH="$(brew --prefix tcl-tk)" -DCMAKE_BUILD_TYPE=Release
make -j"$(sysctl -n hw.ncpu)"
sudo make install
```

The CUDD library (for binary decision diagrams) is fetched by the
`--recursive` clone in recent versions; older versions needed it built
separately. If cmake complains about Tcl, make sure `tcl-tk` from Homebrew
is used and not the macOS system Tcl, by passing the prefix as above.

Verify:

```
sta -version
```

---

## 11. KLayout

The layout viewer and editor. Opens GDS and OASIS files, runs DRC scripts,
and is what you use to look at the chip you hardened in lesson 11 and the
Tiny Tapeout GDS in lesson 12.

```
brew install --cask klayout
```

Verify: open KLayout from Applications, or from the terminal:

```
/Applications/klayout.app/Contents/MacOS/klayout -v
```

For command-line convenience, add an alias:

```
echo 'alias klayout="/Applications/klayout.app/Contents/MacOS/klayout"' >> ~/.zshrc
```

KLayout can read the SKY130 layer properties file from the PDK so that
the layers display in the standard colours; lesson 11 explains where that
file is.

---

## 12. Magic

Magic is the layout tool that OpenLane uses for DRC, extraction and
LVS-related tasks on SKY130. It is old, X11-based and awkward on macOS.
You rarely need to run it directly in this curriculum; OpenLane runs it
for you. Three ways to get it, in order of preference:

1. **Through OpenLane's Nix shell (section 13).** Magic is included. Do
   this unless you have a reason not to.
2. **Docker.** The OpenLane and OpenROAD images include Magic. See section 17.
3. **Build from source.** Requires XQuartz for the graphical interface:
   ```
   brew install --cask xquartz
   brew install tcl-tk cairo
   git clone https://github.com/RTimothyEdwards/magic.git ~/src/magic
   cd ~/src/magic
   ./configure --with-tcl="$(brew --prefix tcl-tk)/lib" --with-tk="$(brew --prefix tcl-tk)/lib" \
               --x-includes=/opt/X11/include --x-libraries=/opt/X11/lib
   make -j"$(sysctl -n hw.ncpu)"
   sudo make install
   ```
   Log out and in after installing XQuartz so `DISPLAY` is set. Expect
   trouble: Tcl version mismatches and X11 problems are common, which is
   why options 1 and 2 exist.

Verify (any option):

```
magic -dnull -noconsole --version
```

---

## 13. OpenLane 2 via Nix

OpenLane 2 is the RTL-to-GDS flow used in lesson 11 and by Tiny Tapeout.
It is a Python program that orchestrates Yosys, OpenROAD, Magic, Netgen
and KLayout. Since 2025 the project continues under the name LibreLane
after Efabless ceased operations; the commands are the same and the
documentation site says which name and repository are current. This
section uses "OpenLane" throughout.

The recommended installation is with Nix, a package manager that
installs every dependency in exact, tested versions without touching the
rest of your system. On macOS it works natively on Apple Silicon.

### 13.1 Install Nix

Use the Determinate Systems installer, which handles macOS specifics
(creating the `/nix` volume, surviving OS upgrades) better than the
upstream installer:

```
curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install
```

Open a new terminal, then:

```
nix --version
```

### 13.2 Enable the binary cache

Without this, Nix will compile OpenROAD and friends from source, which
takes many hours. The cache provides prebuilt binaries.

```
nix profile install nixpkgs#cachix
cachix use openlane
```

Recent OpenLane releases configure their cache automatically when you
use the flake; the `cachix use` command is harmless if so. The OpenLane
documentation's "Nix-based installation" page has the current cache name;
follow it if this differs.

### 13.3 Get OpenLane and enter its shell

```
git clone https://github.com/efabless/openlane2.git ~/src/openlane2
cd ~/src/openlane2
nix-shell
```

(If the repository has moved to the LibreLane organisation, clone from
there; the documentation site links the current location.)

The first `nix-shell` downloads several gigabytes. Later invocations
take seconds. Inside the shell your prompt changes and `openlane`,
`yosys`, `openroad`, `sta`, `magic`, `netgen` and `klayout` are all on
the path.

### 13.4 Install the PDK and run the smoke test

The SKY130 PDK is fetched by `ciel` (formerly `volare`), which OpenLane
calls automatically the first time. Run the built-in test:

```
openlane --smoke-test
```

It downloads the PDK (about 4 GB, into `~/.ciel` or `~/.volare`) and
hardens a small design. Success looks like a final line saying the flow
completed and a `runs/` directory with a GDS in it. This takes 5 to 15
minutes the first time.

### 13.5 Alternative: pip plus Docker

If Nix will not work for you, OpenLane can also be installed as a pip
package that runs the tools inside Docker:

```
source ~/dev/chip-design/.venv/bin/activate
python -m pip install openlane
openlane --dockerized --smoke-test
```

This needs Docker Desktop (section 14). On Apple Silicon the Docker image
may be x86-64 and run under emulation, which is several times slower;
check the documentation for an arm64 image.

---

## 14. Docker Desktop

A fallback environment for any tool that will not build on macOS, and the
way the `--dockerized` OpenLane flow runs.

```
brew install --cask docker
```

Open Docker from Applications once to finish setup and accept its terms.
Then:

```
docker --version
docker run --rm hello-world
```

In Docker Desktop's settings, allocate at least 4 CPUs and 8 GB of memory,
and enable "Use Rosetta for x86_64/amd64 emulation" so that Intel-only
images run acceptably. Rosetta itself installs with:

```
softwareupdate --install-rosetta --agree-to-license
```

---

## 15. VS Code, Verilog extensions and Verible

### 15.1 VS Code

```
brew install --cask visual-studio-code
```

Then install the `code` command in the terminal: open VS Code, press
Cmd-Shift-P, type "Shell Command: Install 'code' command in PATH".

### 15.2 Extensions

Install from the Extensions view (Cmd-Shift-X), searching by name:

| Extension | Publisher | Purpose |
|---|---|---|
| Verilog-HDL/SystemVerilog/Bluespec SystemVerilog | mshr-h | Syntax highlighting, and linting by calling `iverilog` or `verilator` on save |
| Verible | CHIPS Alliance | Language server: formatting, lint, go-to-definition, using Verible (next section) |
| Surfer | Surfer project | Waveforms inside VS Code |
| Python | Microsoft | For cocotb tests |
| Makefile Tools | Microsoft | Run Makefile targets from the editor |
| GitLens | GitKraken | Git history in the editor (optional) |

Configure the mshr-h extension to use Verilator for lint: in settings,
set `verilog.linting.linter` to `verilator` and add `-Wall` to
`verilog.linting.verilator.arguments`. Now every save shows lint warnings
inline.

### 15.3 Verible

Verible is a SystemVerilog parser with a formatter (`verible-verilog-format`)
and a style linter (`verible-verilog-lint`). It is what large projects
(Ibex, OpenTitan) use to keep code consistent, and `../06-tools/02-tool-reference.md`
covers its usage. There is no Homebrew formula; download the prebuilt
macOS binaries from the chipsalliance/verible GitHub releases page:

```
mkdir -p ~/opt ~/.local/bin
tar xf ~/Downloads/verible-v0.0-*-macOS.tar.gz -C ~/opt
ln -sf ~/opt/verible-v0.0-*/bin/* ~/.local/bin/
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zprofile
```

If macOS blocks the binaries (unsigned), clear the quarantine attribute:

```
xattr -dr com.apple.quarantine ~/opt/verible-v0.0-*
```

Verify:

```
verible-verilog-format --version
verible-verilog-lint --version
```

Point the VS Code Verible extension at the binaries if it does not find
them automatically (setting `verible.path`).

---

## 16. One-shot alternative: the OSS CAD Suite

YosysHQ publishes nightly bundles of the open-source EDA tools (Yosys,
nextpnr, Icarus Verilog, Verilator, GTKWave, OpenSTA, cocotb-ready Python,
and more) for macOS arm64. If you want everything in one download and do
not mind a large `~/opt` directory:

1. Download `oss-cad-suite-darwin-arm64-<date>.tgz` from the
   YosysHQ/oss-cad-suite-build GitHub releases page.
2. Extract into `~/opt` and activate:
   ```
   tar xf ~/Downloads/oss-cad-suite-darwin-arm64-*.tgz -C ~/opt
   xattr -dr com.apple.quarantine ~/opt/oss-cad-suite
   source ~/opt/oss-cad-suite/environment
   ```
3. Each terminal session needs the `source` line, or add it to
   `~/.zprofile`.

The disadvantage is that it bundles its own Python, which can confuse
cocotb venvs; either use the suite's Python for cocotb, or do not put the
suite on your `PATH` when doing cocotb work. Do not mix the suite's tools
with the Homebrew ones in the same session; pick one.

---

## 17. Running everything in Docker or a Linux VM (the fallback)

Every tool in this document is at its most tested on Linux. If a native
install fights you for more than an evening, stop and use Linux inside
your Mac. Two ways.

### 17.1 A Docker container as your workshop

Use a prebuilt image with the tools, mount your repository into it, and
work inside:

```
docker run -it --rm \
  -v ~/dev/chip-design:/work \
  -w /work \
  hpretl/iic-osic-tools:latest
```

The `iic-osic-tools` image (from Johannes Kepler University's Institute
for Integrated Circuits) contains Yosys, OpenROAD, OpenLane, Magic,
KLayout, Netgen, ngspice, Icarus, Verilator, cocotb, GTKWave, and the
SKY130 and IHP PDKs, and has an arm64 build. It can also start a web
desktop (noVNC) so graphical tools like Magic work in a browser tab; see
its README for the `-p 80:80` variant.

Files you edit on the Mac appear inside the container immediately because
of the `-v` mount. Edit in VS Code on macOS, run tools in the container.
VS Code's "Dev Containers" extension automates this.

### 17.2 A Linux virtual machine

For a full desktop Linux:

- **UTM** (free, `brew install --cask utm`) runs an arm64 Ubuntu virtual
  machine at near-native speed using Apple's virtualisation framework.
- **Parallels Desktop** (paid) is more polished.
- **Lima** (`brew install lima`) gives a lightweight Ubuntu with your home
  directory shared, from the command line: `limactl start` then
  `lima` to enter.

Install Ubuntu 24.04 arm64, give it 4 CPUs, 8 GB RAM and 60 GB disk, then
follow section 18 inside it.

---

## 18. Linux (Ubuntu) equivalents

For the day you get a Linux machine, or inside the VM above. Ubuntu's
packaged versions are often years old, so the advice is: apt for the
build dependencies, then either OSS CAD Suite or Nix for the tools.

```
sudo apt update
sudo apt install -y build-essential git curl wget python3 python3-venv python3-pip \
    make autoconf flex bison gperf libfl-dev zlib1g-dev libreadline-dev \
    tcl-dev tk-dev libcairo2-dev libx11-dev libxpm-dev libxaw7-dev \
    cmake swig libeigen3-dev libffi-dev pkg-config help2man perl perl-doc \
    ccache libgoogle-perftools-dev numactl
```

Then the quick, old versions from apt (acceptable for lessons 01 to 07):

```
sudo apt install -y iverilog verilator gtkwave yosys
```

Or the current versions in one bundle:

```
wget https://github.com/YosysHQ/oss-cad-suite-build/releases/download/<date>/oss-cad-suite-linux-x64-<date>.tgz
tar xf oss-cad-suite-linux-x64-*.tgz -C ~/opt
source ~/opt/oss-cad-suite/environment
```

(Use `linux-arm64` in a VM on the Mac.) RISC-V toolchain:

```
sudo apt install -y gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf
```

Ubuntu's package is 64-bit-only without rv32 multilib in some releases;
the xPack tarball (section 9.2, `linux-x64` variant) is the reliable
choice. OpenLane via Nix is identical to section 13; the Determinate
installer works on Linux. KLayout has `.deb` packages on its website.
Docker on Ubuntu: follow the Docker Engine installation page, then add
your user to the `docker` group.

---

## 19. The verification script

Save this as `tools/check-tools.sh` in the repository, make it executable
with `chmod +x`, and run it after installation and after every macOS
upgrade. It reports each tool's version or `MISSING`, and does not stop
on the first failure.

```bash
#!/usr/bin/env bash
# check-tools.sh: report the version of every tool the curriculum uses.
# Usage: tools/check-tools.sh
# Exit code is the number of missing required tools.

missing=0

check() {
    # $1 = label, $2 = required (yes/no), rest = command to run
    local label="$1"; local required="$2"; shift 2
    if command -v "$1" >/dev/null 2>&1; then
        local out
        out=$("$@" 2>&1 | head -n 1)
        printf "%-28s OK       %s\n" "$label" "$out"
    else
        if [ "$required" = "yes" ]; then
            printf "%-28s MISSING  (required)\n" "$label"
            missing=$((missing + 1))
        else
            printf "%-28s missing  (optional for now)\n" "$label"
        fi
    fi
}

echo "== Base =="
check "clang"                yes clang --version
check "brew"                 yes brew --version
check "git"                  yes git --version
check "make"                 yes make --version
check "python3"              yes python3 --version

echo "== Simulation =="
check "iverilog"             yes iverilog -V
check "vvp"                  yes vvp -V
check "verilator"            yes verilator --version
check "gtkwave"              no  gtkwave --version
check "surfer"               no  surfer --version

echo "== Synthesis and timing =="
check "yosys"                yes yosys -V
check "sta (OpenSTA)"        no  sta -version

echo "== Verification =="
check "cocotb-config"        no  cocotb-config --version
check "pytest"               no  pytest --version

echo "== Software toolchain =="
check "riscv64-unknown-elf-gcc" no riscv64-unknown-elf-gcc --version
check "riscv-none-elf-gcc"   no  riscv-none-elf-gcc --version
check "riscv64-elf-gcc"      no  riscv64-elf-gcc --version

echo "== Physical design =="
check "nix"                  no  nix --version
check "openlane"             no  openlane --version
check "magic"                no  magic --version
check "klayout"              no  klayout -v
check "docker"               no  docker --version

echo "== Code quality =="
check "verible-verilog-lint" no  verible-verilog-lint --version
check "verible-verilog-format" no verible-verilog-format --version

echo
if [ "$missing" -eq 0 ]; then
    echo "All required tools present."
else
    echo "$missing required tool(s) missing."
fi
exit "$missing"
```

Expected output after the lesson 01 install, with the optional tools
still missing, is a list where every `yes` row says `OK`. The
`riscv-*-gcc` rows are alternatives; only one needs to be present by
lesson 08.

For `cocotb-config` and `pytest` to be found, activate the venv before
running the script.

---

## 20. Common install problems and fixes

| Symptom | Cause | Fix |
|---|---|---|
| `xcrun: error: invalid active developer path` | Command line tools missing, often after a macOS upgrade | `xcode-select --install` |
| `command not found: brew` in a new terminal | Homebrew not on `PATH` | Add the `eval "$(/opt/homebrew/bin/brew shellenv)"` line to `~/.zprofile` and open a new terminal |
| `brew install` says "Error: Cannot install under Rosetta 2 in ARM default prefix" | Terminal is running under Rosetta | In Finder, Get Info on Terminal, untick "Open using Rosetta"; or use a fresh terminal |
| `iverilog: syntax error` on `logic`, `always_ff`, or `int` | Missing `-g2012` | Add `-g2012` to every `iverilog` command |
| `vvp: sim.out: No such file` | The compile step failed silently in a Makefile chain | Run `iverilog` alone and read its errors |
| GTKWave opens then crashes, or "Tcl/Tk not found" | Old cask build | Use the `brew install gtkwave` formula, the `randomplum` cask, or Surfer |
| GTKWave "cannot be opened because Apple cannot check it" | Gatekeeper | System Settings, Privacy and Security, "Open Anyway"; or `xattr -dr com.apple.quarantine` on the app |
| `pip install` fails with "externally-managed-environment" | Installing into Homebrew's Python directly | Create and activate a venv (section 8) |
| cocotb: "libpython not found" or a crash at start | The venv's Python and the Python cocotb was built for differ, or the simulator was built against another Python | Recreate the venv with the Homebrew `python3`; `pip install --force-reinstall cocotb`; make sure only one Python is on `PATH` |
| cocotb with Verilator: "Verilator version too old" | Homebrew Verilator older than cocotb requires | `brew upgrade verilator`; cocotb 2.x needs Verilator 5.036 or later |
| `riscv64-elf-gcc -march=rv32i` fails with an ABI or library error | Toolchain lacks rv32 multilib | Use the xPack toolchain (section 9.2) or the `riscv-tools` tap |
| xPack binaries "killed" on launch or "developer cannot be verified" | Quarantine attribute on downloaded files | `xattr -dr com.apple.quarantine <directory>` |
| `nix: command not found` after installation | New shell needed, or the `/nix` volume did not mount | Open a new terminal; if still missing after a macOS upgrade, re-run the Determinate installer, which repairs the volume |
| `nix-shell` builds OpenROAD from source for hours | Binary cache not configured | Stop it (Ctrl-C), `cachix use openlane` (or the cache the docs name), retry |
| OpenLane smoke test fails downloading the PDK | Network or disk | Check free space (needs about 10 GB); retry; set `PDK_ROOT` to a directory with space |
| OpenLane in Docker is extremely slow | x86-64 image running under emulation | Use Nix; or enable Rosetta in Docker settings; or use an arm64 image (`iic-osic-tools`) |
| Docker: "Cannot connect to the Docker daemon" | Docker Desktop not running | Start Docker from Applications and wait for the whale icon to settle |
| Magic build: "Can't find Tcl" | System Tcl picked up instead of Homebrew's | Pass `--with-tcl` and `--with-tk` pointing at `$(brew --prefix tcl-tk)/lib` |
| Magic runs but no window | XQuartz not started or `DISPLAY` unset | Log out and in after installing XQuartz; or run `magic -dnull -noconsole` for batch use |
| KLayout opens but layers are all one colour | No layer properties file loaded | File, Load Layer Properties, pick the SKY130 `.lyp` from the PDK |
| Verilator: "C++ compiler not found" or `make` errors during `--binary` | Command line tools missing or `make` not found | Section 2; `brew install make` if needed |
| VS Code lint shows nothing | Extension not configured or tool not on VS Code's `PATH` | Launch VS Code from the terminal with `code .` so it inherits `PATH`; set the linter to `verilator` in settings |
| Everything worked yesterday and nothing works today | macOS upgrade | Run `tools/check-tools.sh`; usually section 2 fixes it |

---

## 21. Pitfalls

- **Installing everything on day one.** You need four tools for lesson
  01. The OpenLane and RISC-V installs are large and error-prone; do them
  when their lessons arrive, in a session you have set aside for it.
- **Mixing installation methods.** Homebrew tools plus OSS CAD Suite plus
  Nix on the same `PATH` leads to the wrong `yosys` being found. Pick one
  source per tool and know which one it is (`which yosys`).
- **Using the system Python.** Always a venv.
- **Ignoring `brew doctor` warnings about the `PATH`.** They are the cause
  of most "command not found" problems.
- **Skipping the verification script.** Run it after installation and
  keep its output in the repository (`tools/check-tools.log`), so that
  when something breaks you know what changed.

---

## 22. Exercises

**Easy**
1. Run `tools/check-tools.sh` and paste the output into your repository's
   README under a "Toolchain" heading.
2. Simulate lesson 01 with Icarus and open the waveform in both GTKWave
   and Surfer. Which do you prefer, and why?

**Medium**
3. Write a Makefile target `lint` for lesson 01 that runs both
   `verilator --lint-only -Wall` and `verible-verilog-lint`. Make `make`
   fail if either reports a problem.
4. Compile the test C program in section 9.3 and confirm you get RV32
   instructions. Then compile it with `-march=rv32im` and find the `mul`
   instruction in a program that multiplies.

**Hard**
5. Get the OpenLane smoke test to pass. Record how long the first run took,
   how much disk it used (`du -sh ~/.ciel ~/src/openlane2`), and where the
   GDS file ended up.
6. Set up the `iic-osic-tools` Docker container and run the lesson 01
   simulation inside it, editing the files from VS Code on macOS.

---

## Where this shows up in a real chip

At a company, all of this is done for you by the CAD team (see
`../00-overview/01-the-field.md` section 4.9): a Linux compute farm with
every tool pre-installed, a module system that selects versions, and a
license server. Your first week is spent learning which `module load`
commands to type. The reason to do the installation yourself once is that
you learn what each tool is, what it depends on, and what breaks; engineers
who understand their flow debug problems that stop everyone else. And the
open-source tools you install here are the same ones (Yosys, OpenROAD,
Verilator) that a growing number of companies, including Google and
several startups, now use in production alongside the commercial suites.
