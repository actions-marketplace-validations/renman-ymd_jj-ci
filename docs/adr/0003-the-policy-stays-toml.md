---
title: "The policy stays TOML"
weight: 3
---

The policy is written in TOML and in nothing else: not Nix, not Nushell. A Nix policy could not be read on Windows (ADR 0001); a Nushell policy would turn a declaration into a program that must run before anything can be known about it. TOML is read by people, by jj-vet, and by Nix itself (`builtins.fromTOML`); code has its place in a check's command (ADR 0002), not in the policy's shape.

## Considered Options

- **A Nix policy**, for functions, imports and shared lists. Rejected: Windows cannot evaluate it, a policy that touches nixpkgs costs about a second per evaluation on every push, and every reader of the policy (hooks, the GitHub Action) would need Nix.
- **A Nushell policy**, a `.nu` file evaluating to the policy record. Rejected: Nushell cannot evaluate code in-process, so every reader would spawn `nu`, and Nix could no longer read the policy.
