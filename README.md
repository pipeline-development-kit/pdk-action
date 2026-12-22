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

## Licence

Apache-2.0. The `LICENSE` file is added in work package 01.
