---
title: Run the checks in GitHub Actions
weight: 4
---

The jj-vet repository is also a GitHub action, which runs a stage of your
`jj-vet.toml` on the commits an event added. The checks a pull request must
pass are then the ones the push gate runs, declared once.

## Run the `ci` stage

Give the checks you want in CI the `ci` stage:

```toml
[checks.test]
command = ["cargo", "test"]
stages = ["push", "ci"]
```

and add a job that checks out the repository and runs the action:

```yaml
on: [push, pull_request]

jobs:
  checks:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
      - uses: renman-ymd/jj-vet@v2
```

The action downloads jj and Nushell, works out which commits to check, and runs
`jj-vet vet --stage ci --strict` over them. It does not add a `.jj` directory
to the checkout: jj-vet keeps its own jj repository inside `.git`, as it does
in any [git repository](git-repository.md).

The action runs the `ci` stage, not `push`, because what you want enforced on
every pull request is rarely the same list as what you want to wait for before
each push. Set `stage` to run another one.

## Make sure the runner has the tools

The action passes `--strict`, so a check skipped because a program is missing
or a `skip-if` matched fails the job. A green build has then run every check.
Install what your checks need in earlier steps, as for any job:

```yaml
    steps:
      - uses: actions/checkout@v5
      - uses: dtolnay/rust-toolchain@stable
      - uses: renman-ymd/jj-vet@v2
```

If a check is meant to be skipped on some runners, either leave it out of that
job with `only`, or set `strict: false` and accept that a skip passes.

If your policy names a Nix devShell as its `toolchain`, the action installs Nix
on a Linux or arm64 macOS runner that has none, and the checks run in that
devShell. Set `nix: false` to run them from `PATH` instead. See
[Use Nix for tools and flake checks](nix.md).

## Check every commit of a pull request

`actions/checkout` fetches one commit. With that, the action checks the
checked-out tree only, whatever the event, and says so. That is what checks
with the default `scope = "tip"` need, since they judge a tree.

Description checks, and `scope = "each"` checks, are about every commit. Give
them a job of their own with the full history:

```yaml
  history:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
        with:
          fetch-depth: 0
      - uses: renman-ymd/jj-vet@v2
        with:
          only: message
```

With the history available, the action checks a pull request's own commits,
from its base to its head, the range a push added, or the range a merge queue
built. The [action reference](../reference/github-action.md#which-revisions-are-checked)
lists the cases, and `revisions` overrides them with any revset.

## Run one job per check

One job runs the whole stage in one process. To get a separate job, and a
separate required status check, for each check, list the stage with the `plan`
action and run the main action once per entry:

```yaml
jobs:
  plan:
    runs-on: ubuntu-latest
    outputs:
      matrix: ${{ steps.plan.outputs.matrix }}
      count: ${{ steps.plan.outputs.count }}
      revisions: ${{ steps.plan.outputs.revisions }}
    steps:
      - uses: actions/checkout@v5
      - id: plan
        uses: renman-ymd/jj-vet/plan@v2

  check:
    needs: plan
    if: needs.plan.outputs.count != '0'
    name: ${{ matrix.check }}
    runs-on: ubuntu-latest
    strategy:
      fail-fast: false
      matrix:
        include: ${{ fromJson(needs.plan.outputs.matrix) }}
    steps:
      - uses: actions/checkout@v5
      - uses: renman-ymd/jj-vet@v2
        with:
          only: ${{ matrix.check }}
          revisions: ${{ needs.plan.outputs.revisions }}
```

Each matrix entry is `{check, doc}`, so `matrix.check` names both the job and
the check it runs. Passing `revisions` on keeps every job on the same commits.
The `if:` guard is needed because GitHub refuses a matrix with no entries.

Every job installs jj and Nushell again, so this costs more than one job until
the stage holds several slow checks.

## Install dependencies once

The copies jj-vet checks out have no `node_modules`, `target/` or virtual
environment. `[bootstrap]` installs them in each copy. A workflow step that
also installs them at the root of the checkout does the work twice: keep one.
Either let `[bootstrap]` do it, or install in the workflow and give the checks
that need it `workspace = true`, so they run in the checkout itself.

## What stays in the workflow

`jj-vet.toml` says what runs; the workflow says where. Runner choice, services,
permissions, concurrency, secrets, toolchain setup steps and caching stay in
the workflow. Deployments, releases and other jobs that act rather than check
are not checks and stay there too.
