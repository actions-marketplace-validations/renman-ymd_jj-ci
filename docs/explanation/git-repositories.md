---
title: jj-vet in a git repository
weight: 3
---

jj-vet is built on jj: `jj run` makes the copies its checks run in, jj's
filesets decide which checks apply, and the cache is keyed by jj's commit ids.
Yet it checks plain git repositories, for people who have never used jj. This
page explains how, and what that costs.

## A jj repository of its own

The first time jj-vet runs checks in a git repository, it creates a jj
repository inside `.git`, at `.git/jj-vet/shadow`, backed by the git
repository's own object store:

```text
jj git init .git/jj-vet/shadow --git-repo .git
jj new 'root()'
```

From then on jj-vet runs exactly as it does in a jj repository, against that
one. Nothing about checks, filesets or the cache has a second implementation
for git.

The second command puts the shadow's working copy on an empty commit, so it
holds no files. Nothing ever reads them: checks run either in the copies
`jj run` makes or in your git working tree. The shadow is metadata only.

jj has another way to empty a working copy, `jj sparse set --clear`, and it
would be wrong here. Since jj 0.46, `jj run` gives the copies it makes the same
sparse patterns as the workspace, so every check would be handed an empty
tree. A check that looks for its inputs with a glob passes on an empty tree,
and the gate would report success having examined nothing.

Because the shadow lives inside `.git`, your working tree never shows it:
there is no `.jj` beside your files, nothing to add to `.gitignore`, and
`git status` does not change. It is not cloned or pushed, and it goes when the
repository goes. Every worktree of the repository shares the one shadow.

## Kept in step with git

jj sees git's branches only when it imports them, so every jj-vet command
starts with `jj git import` in the shadow. A commit made a second earlier is
there; the shadow never holds anything git does not.

Your git branches appear in the shadow as bookmarks, and your remote-tracking
branches as remote bookmarks. That is why the default revset in a git
repository, `(remote_bookmarks()..HEAD) ~ root()`, means "my commits that no
remote branch has", just as it reads.

## Checking the working tree

`jj-vet vet --here` checks the working tree as it is, without committing
anything. jj can only match a fileset against a commit, so jj-vet makes one
that no branch points to. It fills a separate index from the working tree,
with `git add`, which honours `.gitignore`, so the files in it are those a
commit would contain. It writes that index out as a tree and a commit, and
shows the commit to jj under a temporary branch, `jj-vet-worktree`, which it
deletes afterwards. Your own index, working tree and branches are not touched.

## What it leaves in your repository

jj keeps every commit it imports alive with a ref under `refs/jj/`. These refs
are real refs in your git repository: `git for-each-ref` lists them, and they
keep the objects they point to from being garbage-collected. They are never
pushed, and git otherwise ignores them.

They accumulate, roughly one per commit. Once there are a hundred, jj-vet
abandons the shadow's operation log, the undo history of a repository nobody
drives by hand, and runs `jj util gc`. It keeps jj's default expiry, so that the
clean-up never reaches the unreachable objects of your own repository.
`jj-vet doctor` reports how many refs there are.

## Why not git worktrees

The alternative was a second runner, built on `git worktree add --detach`,
which can make the same kind of private copy `jj run` does. What git has no
equivalent of is the rest: evaluating a revset, reusing a copy between
revisions, the fileset language that `paths` and `[format]` are written in.
Writing all of that a second time would leave two sets of behaviour to keep
consistent, and the git one would be the less tested.

The cost is that jj must be installed even where nobody uses it, and the refs
above. [Decision 0001](../adr/0001-native-everywhere-nix-optional.md) and
[the git hooks decision](../adr/0005-git-hooks-are-files-written-per-platform.md)
cover the parts of this that differ between platforms.
