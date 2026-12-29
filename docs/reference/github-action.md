---
title: GitHub actions
weight: 3
---

The repository ships two composite actions. `renman-ymd/jj-vet` runs a stage;
`renman-ymd/jj-vet/plan` lists a stage's checks as a job matrix. For how to use
them together, see [Run the checks in GitHub
Actions](../how-to/github-actions.md).

Both run on every GitHub-hosted runner: Linux, macOS and Windows, on x64 and
arm64. On Windows their steps run in the Git Bash the runner image ships.

## `renman-ymd/jj-vet`

```yaml
- uses: actions/checkout@v5
- uses: renman-ymd/jj-vet@v2
```

### Inputs

| Input | Default | Meaning |
| --- | --- | --- |
| `stage` | `ci` | The stage to run. |
| `revisions` | derived from the event | A revset to check, passed to jj unchanged. |
| `only` | all checks | Comma-separated check names. |
| `strict` | `true` | Run with `--strict`. Only the exact value `true` enables it. |
| `no-cache` | `false` | Ignore remembered passes. |
| `jobs` | `1` | Revisions checked in parallel. |
| `verbose` | `false` | Stream each check's output. |
| `working-directory` | `.` | The directory holding the checkout. |
| `jj-version` | `latest` | A jj release (`0.46.0` or `v0.46.0`), `latest`, or `preinstalled` to use the `jj` already on `PATH`. Older than 0.44.0 is refused. |
| `nu-version` | `latest` | The same, for Nushell. |
| `token` | `github.token` | Used to look up release tags, which avoids the anonymous API rate limit. |
| `nix` | `true` | Install Nix when the policy names a `toolchain` and the runner has none. Only on Linux and on arm64 macOS; Windows and Intel macOS runners run checks from `PATH`. |

### Outputs

| Output | Meaning |
| --- | --- |
| `revisions` | The revset that was checked. |

### Steps

1. Download jj and Nushell from their release archives into
   `$RUNNER_TEMP/jj-vet-tools`, and add that directory to `PATH`.
2. Work out the revisions to check (below). The checkout is left as
   `actions/checkout` made it; jj-vet keeps its own jj repository inside
   `.git`.
3. If the policy names a `toolchain`, the runner can run Nix and has none, and
   `nix` is `true`: install Nix with `cachix/install-nix-action`, pinned to a
   commit.
4. Run `jj-vet vet --vcs git --stage <stage> --revisions <revisions>`, with
   `--strict` unless `strict` is `false`.

The step also sets `JJ_VET_ENTRY`, the path of the action's `mod.nu`, for the
rest of the job.

### Which revisions are checked

With `revisions` empty, the event decides:

| Event | Revisions |
| --- | --- |
| `pull_request`, `pull_request_target` | the pull request's own commits, base to head. The merge commit GitHub checks out is not itself checked. |
| `push` | the pushed range, `before..after` |
| `merge_group` | `base_sha..head_sha` |
| anything else, such as `workflow_dispatch` or `schedule` | the checked-out commit |

A new branch, a force push, or a range the checkout cannot resolve falls back
to the checked-out commit, with a warning.

`actions/checkout` fetches one commit by default. In a shallow checkout the
action checks the checked-out commit only and says so, whatever the event,
unless `revisions` is given. That is enough for checks with the default
`scope = "tip"`, which judge a tree. Description checks, and `scope = "each"`
checks you want run on every commit, need `fetch-depth: 0`.

## `renman-ymd/jj-vet/plan`

```yaml
- id: plan
  uses: renman-ymd/jj-vet/plan@v2
```

Reads the policy and lists the checks of a stage, for a matrix with one job
per check. It installs jj and Nushell, but not Nix, and runs nothing.

### Inputs

| Input | Default | Meaning |
| --- | --- | --- |
| `stage` | `ci` | The stage to list. |
| `working-directory` | `.` | The directory holding the checkout. |
| `jj-version` | `latest` | As for the main action. |
| `nu-version` | `latest` | As for the main action. |
| `token` | `github.token` | As for the main action. |

### Outputs

| Output | Meaning |
| --- | --- |
| `matrix` | A JSON list of `{"check": …, "doc": …}`, for `strategy.matrix.include`. |
| `count` | How many checks the stage holds. A matrix with no entries is an error in GitHub Actions, so guard the job that uses it with `if: needs.plan.outputs.count != '0'`. |
| `revisions` | The revset derived from the event, for every check job to pass on, so they all check the same commits. |
