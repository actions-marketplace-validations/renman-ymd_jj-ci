---
title: "Native on every jj platform; Nix is optional"
weight: 1
---

jj-ci runs natively on every platform both jj and Nushell ship binaries for (macOS, Windows and Linux, on x64 and arm64), through every entry point: the CLI, the jj aliases, the git hooks, the Nushell module and the GitHub Action. Neither Nix nor Lix runs natively on Windows, so Nix is never required: it is an adapter that can provision tools, package jj-ci and test it, and nothing in jj-ci depends on it.

## Considered Options

- **Nix mandatory, Windows through WSL only.** Rejected: it breaks the native-Windows promise for every user to give Nix users nothing they cannot already have as an option. Users can still run jj-ci with Nix inside WSL (NixOS-WSL works); that path counts as Linux.
- **Nix mandatory on Linux and macOS, optional on Windows.** Rejected: it splits the features into two classes, and Windows users get the smaller one.

## Consequences

- A policy written in Nix can never be the only format, since Windows could not read it.
- Flake checks and a flake-provided toolchain are extras for Nix users, not the engine.
- Intel macOS is supported without Nix only. jj and Nushell still ship binaries for it and GitHub still has Intel runners, but nixpkgs dropped x86_64-darwin after 26.05, so the flake leaves it out.
