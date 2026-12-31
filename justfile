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

# Run against a target (default 1.1.1.1).
run target="1.1.1.1":
    alr run -- {{target}}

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
