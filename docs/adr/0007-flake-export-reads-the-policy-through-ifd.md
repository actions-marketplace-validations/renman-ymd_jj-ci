---
title: "The flake export reads jj-vet's own policy through IFD"
weight: 7
---

jj-vet's flake can turn one stage of a policy into flake checks. Nix gets the policy with its defaults applied by building jj-vet's own reading of it and importing the result during evaluation (import from derivation), so the defaults have a single implementation instead of a second one in Nix. The cost is IFD's, and it is documented: evaluation has to build that step first, evaluating another system's checks needs a builder for that system, and setups that set `allow-import-from-derivation = false` cannot use the export.

## Considered Options

- **Re-implement the defaults in Nix**, guarded by a test that both sides agree. Rejected in favour of one implementation.
- **A data file of defaults read by both sides.** Rejected: defaults that depend on other keys (`scope` on `input`) are not plain data.

## Consequences

- Only checks of the chosen stage (default `ci`) with `input = "files"` are exported: a build has no commit message. A build sees one tree with no parent to compare it with, so `paths` is matched against every file in it: each check runs with jj-vet itself, `--here --strict`, in a fresh jj repository made from the source.
- `requires` and `skip-if` are evaluated inside the build, and a skip fails the check, as under `--strict`.
- `[bootstrap]` never runs, since Linux builds have no network; the caller may pass a setup step that brings dependencies in.
- The build's programs come from the devShell the policy names (ADR 0006), and the caller passes the source tree, with a filter from jj-vet that drops `.jj/` and `.git/` so that jj operations do not rebuild every check.
