---
title: Example policies
weight: 5
---

Complete policies for real kinds of project, each written from the CI and the
hooks such a project had before. The comment at the top of each file says what
it replaced, and what stayed in the workflow. The files are in the
[`examples/`](https://github.com/renman-ymd/jj-vet/tree/main/examples)
directory of the repository, and jj-vet's own policy is
[`jj-vet.toml`](https://github.com/renman-ymd/jj-vet/blob/main/jj-vet.toml) at
its root.

| Example | Shows |
| --- | --- |
| [Rust workspace](#rust-workspace) | message checks, `[format]` with nightly rustfmt, a third stage for coverage |
| [Bun monorepo](#bun-monorepo) | filesets per app, `[bootstrap]`, `skip-if` on Docker and on the operating system |
| [C with make](#c-with-make) | a style checker in a container, checks that share the build |
| [Zig, Linux and Windows](#zig-linux-and-windows) | a devShell toolchain, one policy on two operating systems |
| [Haskell with Cabal](#haskell-with-cabal) | a devShell toolchain, a bootstrap fingerprint |
| [Nix-packaged tool](#nix-packaged-tool) | `nix flake check` as a check, a test that must fail |
| [Python, hooks in Nix](#python-hooks-in-nix) | hooks moved out of a devShell into the policy |
| [Actions repository](#actions-repository) | linters from a devShell, YAML and JSON validated in Nushell |

## Rust workspace

{{< example "rust-workspace" >}}

## Bun monorepo

{{< example "bun-monorepo" >}}

## C with make

{{< example "c-makefile" >}}

## Zig, Linux and Windows

{{< example "zig-cross-platform" >}}

## Haskell with Cabal

{{< example "haskell-cabal" >}}

## Nix-packaged tool

{{< example "nix-packaged-tool" >}}

## Python, hooks in Nix

{{< example "python-nix-hooks" >}}

## Actions repository

{{< example "actions-repository" >}}
