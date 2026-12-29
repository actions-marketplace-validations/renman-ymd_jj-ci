---
title: "A command written as a string is Nushell code"
weight: 2
---

A command in the policy (a check's `command`, `skip-if`, and `[bootstrap]`'s `command`) is either a list, run as a program with its arguments as before, or a string, run as Nushell code. The obvious choice for a string would be `sh -c`, as in Docker's shell form or a CI `run:` step; we chose Nushell because jj-ci runs natively on Windows (ADR 0001), where `sh`, `awk` and their kin are not there, while Nushell is, since jj-ci itself is written in it.

The code runs under the same `nu` that runs jj-vet, never one looked up on PATH, so one run has one Nushell version and a Nushell check needs no `requires`. A list whose program is a `.nu` file runs under that `nu` too, which is how a script works on Windows without a shebang.

## Consequences

- Nushell makes no promise of stability between minor versions, so a policy's Nushell code can break when the Nushell that runs it is upgraded. jj-vet therefore declares and enforces a Nushell floor, and a check's cache identity includes the Nushell version.
- Nushell cannot evaluate a string inside a running process, so every string command costs a `nu` process of its own.
