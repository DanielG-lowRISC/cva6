#!/usr/bin/env bash
# Regenerate the lock data of the specification toolchain (Ruby gems and npm
# packages) from the dependencies of the riscv-isa-manual submodule.
#
# Needs network access (rubygems.org, registry.npmjs.org). Run it after
# the submodule is updated, then commit the changed files of nix/docs/.
# The submodule tracks only the Gemfile and package.json, no lock files:
# the versions locked here are the latest ones at the time of the run, and
# stay fixed until the next run.
#
# Produces: Gemfile (the submodule one plus a pin), Gemfile.lock, gemset.nix, package.json,
#           package-lock.json, npm-deps-hash
set -euo pipefail

cd "$(dirname "$0")"

src=../../docs/riscv-isa/riscv-isa-manual/dependencies

# Real copies: a symlink into the submodule dangles inside the Nix store
rm -f Gemfile package.json Gemfile.lock gemset.nix package-lock.json npm-deps-hash
cp "$src/Gemfile" "$src/package.json" .

# Pin applied on top of the Gemfile of the submodule. asciidoctor-bibtex 0.9.0
# calls LaTeX::Decode::Maths.decode!, which latex-decode 0.5.0 removed, and it
# only requires "~> 0.2". Drop this once asciidoctor-bibtex supports 0.5.
echo "gem 'latex-decode', '< 0.5'" >> Gemfile

# base64 is no longer a default gem since Ruby 3.4; mathematical 1.6.20 (the
# newest source gem: 1.7 ships only as precompiled platform gems) requires it
# without declaring it.
echo "gem 'base64'" >> Gemfile

# Gems. Lock the generic "ruby" platform, not the precompiled variants of
# nokogiri, ffi and mathematical: Nix builds them from source, on every
# architecture.
nix shell nixpkgs#ruby nixpkgs#bundler nixpkgs#bundix -c bash -ec '
    export BUNDLE_FORCE_RUBY_PLATFORM=1
    bundle lock --add-platform ruby
    bundle lock
    bundix
'

# npm packages
nix shell nixpkgs#nodejs_22 nixpkgs#prefetch-npm-deps -c bash -ec '
    npm install --package-lock-only --ignore-scripts
    prefetch-npm-deps package-lock.json > npm-deps-hash
'

# Nix only sees files known to git
git add -N Gemfile Gemfile.lock gemset.nix package.json package-lock.json npm-deps-hash
