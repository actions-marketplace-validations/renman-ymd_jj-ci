---
title: jj-vet
---

jj-vet runs a repository's checks when its work is published: before
`jj push` in a [jujutsu](https://docs.jj-vcs.dev) repository, before
`git push` in a git one, and in GitHub Actions. The checks are declared once,
in a `jj-vet.toml` committed with the code.

jj-vet knows nothing about languages, formatters or test runners. A check is a
command. jj-vet decides which revisions it applies to, checks each one out
without touching your working copy, runs the command there, and remembers
which commits passed.

```toml
[jj-vet]
version = 1

[filesets]
SRC = 'root-glob:"src/**/*.ts"'

[checks.typecheck]
command = ["bun", "run", "typecheck"]
paths = ["SRC"]
stages = ["push", "ci"]

[checks.message]
command = ["bunx", "commitlint"]
input = "description"
```

With that file, `jj push` type-checks what it is about to publish, when that
touches TypeScript, and checks the message of every commit it would send. The
GitHub action runs the `ci` stage, `typecheck` here, on every pull request.

## Where to go next

- New to jj-vet: [gate your first push](tutorials/first-gate.md).
- A task in mind: the [how-to guides](how-to/) cover installing, git
  repositories, GitHub Actions, moving from other hook tools, and common
  checks.
- Looking up a key, a flag or an input: the [reference](reference/).
- Wondering why it works the way it does: the [explanation](explanation/)
  pages, and the design decisions behind them.

## Requirements

jj 0.44 or later and Nushell 0.115 or later, on Linux, macOS or Windows, on
x64 or arm64. jj is needed as a program even in a git repository, where jj-vet
keeps a jj repository of its own inside `.git`. Nix is never required.
