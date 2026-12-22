# Standard recipes (pdk spec, "Standard commands"). `just ci` runs exactly what CI runs.
# CI runs `just bootstrap` as its own step, then exactly `just ci`.

set shell := ["sh", "-eu", "-c"]

# List the recipes.
default:
    @just --list

# Install the pinned development tools (PyYAML for the YAML lint gate and workflow tests).
bootstrap:
    python3 -m pip install -r requirements-dev.txt

# Run the shell test suites.
test:
    sh tests/run.sh

# Run everything. There is no affected-only filter yet, so this is the same as `test`.
test-all: test

# Re-record snapshots. Never run in CI.
golden:
    @echo "golden: nothing to re-record yet (pdk-action has no snapshots)"

# Live sandbox and act smoke tests.
e2e:
    @echo "e2e: nothing to run yet (the composite action arrives in WP24)"

# Mutation testing.
mutants:
    @echo "mutants: nothing to run yet (cargo-mutants does not apply to pdk-action)"

# YAML, JSON and shell syntax gates. clippy, rustfmt and eslint do not apply (no Rust or TypeScript).
lint:
    sh scripts/lint.sh

# Exactly what CI runs, in the same order.
ci: lint test-all

# Vendor the pdk-spec release pinned in spec.lock into vendor/spec/.
sync-spec:
    @sh scripts/sync-spec.sh
