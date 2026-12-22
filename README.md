# pdk-action

The GitHub Action that installs a pinned, checksum-verified `pdk` CLI binary and runs `check`, `synth-check`, `deploy` or `upgrade`. The action lives at the repository root, as the Marketplace requires.

> Status: not started. Implementation follows the [pdk specification](https://github.com/pipeline-development-kit/pdk-spec/blob/main/docs/spec.md).

Part of the [pipeline-development-kit](https://github.com/pipeline-development-kit) project. The specification, architecture decisions and shared schemas live in [`pdk-spec`](https://github.com/pipeline-development-kit/pdk-spec).

## Work packages owned here

24

## Relevant spec sections

- Spec: pdk-action and MCP server

## Toolchain

Composite action; tested live against a sandbox repository nightly.

## Development

`just` is the entry point. Run `just bootstrap` once to install the pinned development tools (`requirements-dev.txt`), then `just ci` to run exactly what CI runs: the lint gates (YAML, JSON and POSIX shell syntax) and the shell test suites under `tests/`.

## Shared specification

Schemas and conformance fixtures come from a pinned `pdk-spec` release: `spec.lock` records its version and SHA-256, and `just sync-spec` vendors it into `vendor/spec/` (pdk-spec ADR 015). `spec.lock` stays unpinned until pdk-spec v0.1.0 is tagged.

Supported `pdk-spec` versions: none yet; `spec.lock` is unpinned until v0.1.0.

`scripts/sync-spec.sh` is a byte-identical copy of pdk-cli's; change it there first.

## Licence

Apache-2.0 (pdk-spec ADR 011). See [`LICENSE`](LICENSE).
