---
title: What jj-vet does not do
weight: 4
---

jj-vet leaves several things out on purpose, because each would make the tool
worse at its one job: telling you whether what you are about to publish passes
your checks.

## No pre-commit hook

A commit in jj is not a decision; [Why the gate is the push](why-push.md)
explains this at length. `jj vet --here` checks the working copy whenever you
ask, which is as close to a pre-commit hook as jj-vet comes. In a git
repository, the `commit-msg` hook checks the message as you write it, because
that is the one check that is cheapest at commit time.

## No changes behind your back

The gate reports. It never formats or fixes anything unless you pass `--fix`.
`jj fix` rewrites the commits it formats and every commit above them, and a
push that changed the commits it was about to publish, without being asked,
would be a surprise even though jj can undo it.

## No knowledge of languages or tools

jj-vet does not know what Cargo, Bun or Docker are. `requires` checks only
that a program is on `PATH`; it does not know that `docker` on `PATH` can
still mean no daemon running. A check that needs more than a program says so
in `skip-if`, in a line of Nushell.

## No reading of CI workflows

jj-vet does not turn a GitHub workflow into checks. A workflow is a program:
matrices to expand, setup steps to leave out, steps that change the runner
before they run anything. Guessing at one would produce checks that run the
wrong thing, with nothing to show that they do. The workflow reads the policy
instead, through the GitHub action.

## No settings for where a check runs

The policy says what to check. It has no key for a runner, an operating
system, a container image or a per-check environment: the workflow says where
things run, and a devShell named as the `toolchain` says which tools they run
with. [Decision 0006](../adr/0006-toolchain-is-a-devshell-the-policy-names.md)
explains why a Nix devShell is the one exception.

## No reading of hook managers

jj-vet does not look for a pre-commit, lefthook or hk configuration. Those
tools are built on git and want a repository and an index, while the copies
jj-vet checks are plain directories, so the most jj-vet could do is run one in
the working copy, which is not what is being published. A repository's checks
are what its policy says, written one per hook as
[Move from another hook manager](../how-to/migrate-from-hooks.md) shows.

## Prior art

jj-vet borrows from these:

- [`jj run`](https://docs.jj-vcs.dev/latest/design/run/), the jj command it is
  built on.
- [jj discussion #403](https://github.com/jj-vcs/jj/discussions/403), where the
  jj maintainers discuss why git's hooks do not map onto jj, and what hooks in
  jj might look like.
- [jj-hooks](https://github.com/mattwilkinsonn/jj-hooks), which runs
  pre-commit, lefthook or hk in temporary git worktrees, for colocated
  repositories.
- [jj-pre-push](https://github.com/acarapetis/jj-pre-push), which runs
  pre-commit before `jj git push`, for colocated repositories.
- [Automating pre-push checks with jujutsu](https://www.aazuspan.dev/blog/automating-pre-push-checks-with-jujutsu/),
  which gates pushes with a `jj util exec` alias, and argues that the push is
  the right moment for checks.
