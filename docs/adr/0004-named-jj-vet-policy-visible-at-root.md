---
title: "Named jj-vet, with a visible jj-vet.toml at the root"
weight: 4
---

The tool is jj-vet, formerly jj-ci. It keeps "jj" because jj is required as a program on every platform, even in plain git repositories, and drops "ci" because CI is only one of the three moments it serves: the push gate, the on-demand run, and CI. The on-demand alias is `jj vet`, not `jj ci`, because jj ships `ci` as its own alias for `jj commit`. The policy is a visible `jj-vet.toml` at the repository root, in exactly one location, with jj-vet's own settings under a `[jj-vet]` table: it is part of the project and reviewed with the code, not tool configuration to tuck away.

## Considered Options

- **Stay hidden** (`.jj-ci.toml`, or `.jj-ci/config.toml`), like `.pre-commit-config.yaml` or `.github/workflows/`. Rejected: hiding the checks a project must pass is counterintuitive, and two accepted locations raise the question of which one wins.
- **Other names.** `jj-check`, `jj-checks`, `jj-guard` and `jj-sentinel` were already taken. `jj-gate` would make "gate" mean both the tool and the moment of publication. `jj-preflight` is clear but long to type as an alias.

## Consequences

- The rename is a clean break: nothing migrates. `jj-vet doctor` reports what is left under the old name (`.jj/jj-ci/`, `.git/jj-ci/`, installed hooks, the rendered block in jj's config, the aliases) and how to remove it.
- The repository is renamed in place, and the first release under the new name is v2.0.0.
