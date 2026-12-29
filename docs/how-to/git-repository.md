---
title: Gate a git repository
weight: 3
---

jj-vet works in a plain git repository, where nobody uses jj. The gate is
git's `pre-push` hook, and the policy is the same `jj-vet.toml` a jj user
would write. jj still has to be installed, as a program jj-vet runs; you never
use it yourself.

## Set it up

From the root of the repository:

```text
jj-vet init
```

This writes a commented `jj-vet.toml`. Edit it to declare your checks; the
[tutorial](../tutorials/first-gate.md) and [Write checks](write-checks.md)
show how. Then try the `push` stage on your unpushed commits:

```text
jj-vet vet
```

When it does what you expect, write the hooks:

```text
jj-vet install
```

From now on, `git push` runs the `push` stage over the commits it is about to
send, and refuses to push if a check fails. `git push --no-verify` pushes
anyway.

## What the two hooks do

`pre-push` is the gate. git tells it which refs it is about to update, and
jj-vet checks the commits each one would add to the remote. A new branch is
checked from where it leaves the remote's branches. Deleting a branch adds no
commit and is not checked. An annotated tag is followed to its commit.

`commit-msg` runs your description checks, those with
`input = "description"`, on the message you just wrote, so that a bad message
is caught while `git commit --amend` still fixes it. It runs them whatever
stage they belong to. A squash during `git rebase -i`, a cherry-pick, and a
commit from someone without the hooks never pass through `commit-msg`, so
description checks in the `push` stage run again at the push.

## When the repository already has hooks

`jj-vet install` replaces hooks it wrote itself, and never touches one it did
not. If `pre-push` or `commit-msg` already exists and is not jj-vet's, neither
hook is written: jj-vet prints the hook scripts it would have written instead,
for you to merge into the ones you have, whether they come from husky,
lefthook, or a `.githooks/` directory.

To run an existing hook manager from jj-vet instead, see
[Move from another hook manager](migrate-from-hooks.md).

## After you upgrade Nushell or move jj-vet

Each hook names the Nushell interpreter and jj-vet's `mod.nu` by absolute
path, because git hooks run with whatever environment started git, and a
graphical git client usually has none of your `PATH`. When either path
changes, run `jj-vet install` again: it rewrites the paths in place. Under Nix,
the path of `nu` changes with every Nushell update.

Until you do, a hook whose `nu` has moved uses the `nu` on `PATH` instead, if
there is one. A hook whose `mod.nu` is gone, after a Nix garbage collection for
example, runs the `jj-vet` on `PATH` instead. With neither, it refuses the push
and tells you to run `jj-vet install` again. `jj-vet doctor` reports a
hook whose paths have moved.

## Run jj-vet from `PATH`

If `jj-vet` is always on the `PATH` git runs hooks with, as it is in a terminal
inside a Nix devShell that provides it, the hooks can name nothing else:

```text
jj-vet install --on-path
```

Such a hook never goes stale, and suits a `core.hooksPath` directory you
commit, which cannot hold the paths of one machine. A graphical git client that
does not start with that `PATH` cannot run it, and the hook refuses the push
there, saying `jj-vet` is not on `PATH`. On Windows, `install --on-path`
refuses, since nothing named `jj-vet` runs from `PATH` there.

## On Windows

The hooks are Nushell scripts there, and Git for Windows starts them with the
`nu.exe` it finds on its own `PATH`. Put `nu` on `PATH` before running
`jj-vet install`, which refuses to write the hooks otherwise.
[Decision 0005](../adr/0005-git-hooks-are-files-written-per-platform.md)
explains why the hooks are written this way.

## What works differently under git

`jj push` and `jj vet --fix` are jj features. In a git repository, `git push`
is the publication and the hook gates it. `--fix` is refused, because the
commits `jj fix` rewrote would exist only in jj-vet's own repository, and no
branch of yours would move.

`jj-vet vet` checks `(remote_bookmarks()..HEAD) ~ root()` by default: your
commits that no remote branch contains. `jj-vet vet --here` checks the working
tree as it is, uncommitted and untracked files included.

`workspace = true` runs a check in your working tree, which under git is a
real git working tree with an index. Hook managers that need git, such as
pre-commit, lefthook and hk, work there.

[jj-vet in a git repository](../explanation/git-repositories.md) explains how
jj-vet runs jj over a git repository, and what it leaves inside `.git`.

## In a team where some use jj

Nothing in `jj-vet.toml` depends on which of the two a person uses. Someone
who drives the repository with jj gets `jj push`; someone who uses git gets the
hooks; CI runs the same file through the GitHub action.

jj-vet uses jj when `jj root` finds a jj repository, which includes a
colocated one, and git otherwise. To choose yourself, pass `--vcs git` or
`--vcs jj`, or set `JJ_VET_VCS`.
