---
title: Why the gate is the push
weight: 1
---

Most hook tools check work when it is committed. jj-vet checks it when it is
published, and this page explains why.

## Commits in jj are not decisions

In git, `git commit` is the moment a change is recorded, and a pre-commit hook
sits at that moment. jj has no such moment. The working copy is itself a
commit, rewritten every time a file is saved. `jj describe`, `jj squash` and
`jj split` rewrite commits after the fact, and a stack of commits is often
broken halfway up while it is being shaped. That freedom is much of the reason
to use jj.

A check at commit time would run on states nobody asked to be final, over and
over. jj has no hooks anyway, and adding them at that point would fight the
tool.

## Check when the work is published

The point where work becomes other people's concern is when it reaches a
remote: `jj git push`. That is where a broken commit starts to cost someone
else time, and it is the last point where fixing it is still private. So the
gate is `jj push`, an alias that runs the `push` stage over exactly what
`jj git push` is about to send and only then sends it.

To find those commits, jj-vet asks `jj git push --dry-run`, with your own
arguments, which commits it would publish, so every combination of `-b`,
`--all`, `--remote` and the rest is checked as jj would act on it. If jj ever
changes the wording of that output, jj-vet checks everything unpushed instead
of nothing, and says so.

The jj maintainers reached the same conclusion about where checks belong
([discussion #403](https://github.com/jj-vcs/jj/discussions/403)), as did
[jj-hooks](https://github.com/mattwilkinsonn/jj-hooks),
[jj-pre-push](https://github.com/acarapetis/jj-pre-push) and
[aazuspan's write-up](https://www.aazuspan.dev/blog/automating-pre-push-checks-with-jujutsu/).
Those three run the checks in git worktrees, so they need a colocated
repository. jj-vet builds on
[`jj run`](https://docs.jj-vcs.dev/latest/design/run/) instead, which checks
revisions out without git.

## The same argument under git

In a plain git repository, publication is `git push`, and git already has a
hook there: `pre-push`. jj-vet installs it as the gate, and it checks the
commits git is about to send.

It also installs `commit-msg`, because a bad message is cheapest to fix while
`git commit --amend` is still one command away. That hook is feedback, not the
gate: a squash during an interactive rebase, a cherry-pick, a commit from a
colleague without the hooks, or `--no-verify` all produce messages
`commit-msg` never saw. Description checks therefore run again at the push.
[jj-vet in a git repository](git-repositories.md) covers the rest.

## One policy for three moments

The checks a project must pass are the same whether they run at the gate, on
demand, or in CI. jj-vet keeps them in one versioned file, `jj-vet.toml`, so
that they are reviewed with the code and cannot drift apart:

- the gate runs the `push` stage;
- `jj vet` runs any stage on demand, over your unpushed work by default;
- the GitHub action runs the `ci` stage on what an event added.

Stages let the three differ where they should. The gate can skip a check that
needs a Docker daemon on a laptop without one, while CI, which runs with
`--strict`, treats the same skip as a failure.
