---
title: "A check's toolchain is a devShell the policy names"
weight: 6
---

`docs/github-actions.md` kept toolchains out of the policy: the policy says what runs, the workflow says where. We reverse that for Nix alone. The policy may name one devShell of a flake, and every check then runs in that devShell's whole environment, read once per run with `nix print-dev-env --json` and reused until the flake or its lock changes. This is not a workflow DSL inside the policy, since the policy names an environment that is defined in Nix rather than listing setup steps, and it closes the cache's blind spot: a check run with the Nix toolchain carries the devShell's store path in its identity, so a lock bump invalidates exactly the passes it should. Where Nix is absent, on Windows or anywhere it is not installed, checks run from PATH as before (ADR 0001).

## Consequences

- The devShell may live in a flake in a subdirectory. In a jj repository without `.git`, evaluating the root flake copies the whole folder into the store, `.jj/` included, so jj-vet warns when a reference would do that.
- The GitHub Action installs Nix itself on Linux and macOS runners when the policy names a devShell and the runner has no Nix, with an input to turn that off, so the Action still needs no install step. It uses `cachix/install-nix-action`, pinned to a commit: that action runs upstream Nix's own installer and adds the settings a runner needs (flakes enabled, the job's token for fetches from GitHub), which jj-vet would otherwise have to reimplement.
- If the devShell cannot be used, checks fall back to PATH and the summary says so, even under `--strict`; a program missing from PATH still fails a strict run.
- The policy names the devShell with a flake reference, `toolchain = "./nix#ci"` in the `[jj-vet]` table, resolved from the repository root.
