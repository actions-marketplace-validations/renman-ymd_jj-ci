---
title: "Git hooks are files written for the platform"
weight: 5
status: accepted
---

`jj-vet install` writes `pre-push` and `commit-msg` hook files whose content depends on the platform: a `#!/bin/sh` launcher on Linux and macOS, and on Windows a Nushell hook starting `#!/usr/bin/nu`. Git for Windows keeps only the last segment of a `#!` line and looks it up on PATH, so it starts `nu.exe` directly, with no `sh` involved. Hook files are never versioned, so nothing is lost by writing them differently per machine.

A spike on GitHub's `windows-latest` and `windows-11-arm` runners (Git 2.56.1.windows.1, Nushell 0.117.0) confirmed it on both: the hook's `nu.exe` was started by `git.exe` itself, `commit-msg` received its message file, and `pre-push` received its arguments and its ref lines through a child `nu` started with `--stdin`. The POSIX spelling, `#!/usr/bin/env nu`, also worked, but through Git for Windows' `env.exe`.

## Considered Options

- **Git's config-based hooks** (`hook.<name>.command` and `hook.<name>.event`), for one mechanism on every platform. Rejected: Git runs a configured hook through a shell whenever its command has arguments, as ours does, so on Windows it still depends on Git for Windows' `sh`. They also need Git 2.54.0 or later, which Apple's Git (2.50.1), Ubuntu 24.04 and 26.04, and Debian 12 and 13 do not ship.
- **`#!/bin/sh` hook files everywhere.** Rejected for Windows, where it relies on the `sh` bundled with Git for Windows.

## Consequences

- On Windows, `nu` must be on PATH for the hooks to run, since Git for Windows looks the interpreter up by name. Being able to run jj-vet does not prove it is, since jj-vet may have been started through an absolute path, and Git may run with another PATH than the user's terminal. So `jj-vet install` refuses to write the hooks when it is not, and `jj-vet doctor` checks it.
- jj-vet reads `pre-push`'s ref lines from `$in`, with `nu` started with `--stdin`, not from `/dev/stdin`. On Windows `/dev/stdin` does not exist, and reading it there fails with "File not found"; today's code catches that and reads nothing, so the gate would let every push through.
