# Ada development tasks for tui-ping (Alire + GPRbuild).

# List recipes.
default:
    @just --list

# Build release binary bin/tui_ping.
build:
    alr build --release

# Build the validation profile (GNAT style checks, warnings clean).
validate:
    alr build --validation

# Headless AUnit tests, pty harness, orphan regression.
test:
    alr test

# Prove the Ping_Parse and Ping_Stats SPARK core (x86_64-linux / plex).
prove:
    nix shell nixpkgs#gnat15Packages.gnatprove nixpkgs#gnat15Packages.gnat nixpkgs#gnat15Packages.gprbuild nixpkgs#z3 nixpkgs#cvc5 -c gnatprove -P prove.gpr --level=2 -j8 --timeout=5

# Run bbt CLI scenarios (needs bbt: alr install bbt, or build from source).
bbt: build
    #!/bin/sh
    set -eu
    if command -v bbt >/dev/null 2>&1; then
        run_bbt=bbt
    elif [ -x "$HOME/.alire/bin/bbt" ]; then
        run_bbt="$HOME/.alire/bin/bbt"
    else
        echo "bbt not found; install it with: alr install bbt" >&2
        exit 1
    fi
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    "$run_bbt" --tmp_dir "$tmp" docs/cli-tests.md

# Run against a target (default 1.1.1.1).
run target="1.1.1.1":
    alr run -- {{target}}

# Fuzz pure-logic harnesses (Linux AFL++ QEMU; use `just fuzz --smoke` on macOS).
fuzz *args:
    sh tests/fuzz/run_fuzz.sh {{args}}

# Build the Nix flake package.
nix-build:
    nix build . --print-out-paths

# Build deb, rpm, Slackware tgz and tarball from the built binary.
packages version arch="amd64":
    #!/bin/sh
    set -eu
    for fmt in deb rpm slackware tarball; do
        sh packaging/package.sh "{{version}}" "{{arch}}" "$fmt"
    done

# Run the C shim security audit gate (analyzers, sanitizers, Valgrind, formal).
c-audit:
    #!/bin/sh
    set -eu
    if [ "$(uname -s)" = Darwin ]; then
        pkgs="nixpkgs#clang-tools nixpkgs#cppcheck nixpkgs#flawfinder nixpkgs#cbmc nixpkgs#gcc nixpkgs#python3"
    else
        pkgs="nixpkgs#clang nixpkgs#clang-tools nixpkgs#cppcheck nixpkgs#flawfinder nixpkgs#cbmc nixpkgs#gcc nixpkgs#valgrind nixpkgs#frama-c nixpkgs#python3"
    fi
    nix shell $pkgs -c sh tools/c_audit.sh

# Run strict Python gates: ruff, ruff format, mypy, bandit, tests and Hypothesis properties.
py-check:
    sh tools/py_check.sh check

# Format Python sources with ruff.
py-fmt:
    sh tools/py_check.sh fmt

# Run Python unit checks and Hypothesis property tests.
py-test:
    sh tools/py_check.sh test

# Lint and format-check Markdown (rumdl + prettier, same as nixos-config).
lint-md:
    nix shell nixpkgs#prettier nixpkgs#rumdl -c sh -c 'prettier --check "**/*.md" && rumdl check .'

# Auto-fix Markdown formatting and lint issues.
fmt-md:
    nix shell nixpkgs#prettier nixpkgs#rumdl -c sh -c 'prettier --write "**/*.md" && rumdl check -f .'

# Remove build artifacts.
clean:
    alr clean
    alr -C tests clean
    alr -C tests/interactive clean
