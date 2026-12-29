---
title: Move from another hook manager
weight: 7
---

jj has no hooks, so a repository that runs its checks through pre-commit,
lefthook, hk, prek, husky or a `.githooks/` directory gets none of them when
someone drives it with jj. This guide moves those checks into `jj-vet.toml`,
one check per hook.

## Move the hooks into checks

As checks, the hooks run on the commits being published, in copies jj-vet
makes, and are remembered once they pass. Take each hook in turn. A pre-commit
configuration such as:

```yaml
repos:
  - repo: local
    hooks:
      - id: ruff
        name: ruff
        entry: ruff check
        language: system
        types: [python]
      - id: mypy
        name: mypy
        entry: mypy src
        language: system
        pass_filenames: false
        files: ^src/
      - id: commit-message
        name: commit message
        entry: scripts/check-message.sh
        language: script
        stages: [commit-msg]
```

becomes:

```toml
[filesets]
PYTHON = 'root-glob:"**/*.py"'
SRC = 'root-glob:"src/**"'

[checks.ruff]
command = ["ruff", "check"]
paths = ["PYTHON"]

[checks.mypy]
command = ["mypy", "src"]
paths = ["SRC"]
pass-files = false

[checks.message]
command = ["scripts/check-message.sh"]
input = "description"
```

A hook's keys translate like this:

| Hook manager | jj-vet |
| --- | --- |
| `files`, `types`, `glob` | a fileset in `[filesets]`, named in `paths` |
| `exclude` | `~` in the fileset: `'root-glob:"**/*.py" ~ root-glob:"vendor/**"'` |
| `pass_filenames: false` | `pass-files = false` |
| `always_run: true` | no `paths` |
| `stages: [commit-msg]` | `input = "description"`; the message arrives on standard input instead of as a file name |
| `stages: [pre-push]` | `stages = ["push"]`, the default |
| a tool installed by the hook manager | the tool on `PATH`, `requires`, or a devShell named as the policy's `toolchain` |

A hook script from husky or `.githooks/` is a list of commands. Each command
becomes a check, and the conditions the script tests for, such as which files
changed, become `paths`.

If the hook manager installed the tools, they now have to come from somewhere
else. List them in `requires`, so a missing one is reported as such, or name a
Nix devShell; see [Use Nix for tools and flake checks](nix.md).

## Switch the git hooks over

In a git repository, `jj-vet install` writes `pre-push` and `commit-msg`, but
refuses while hooks it did not write are there. Once the policy covers what
the old hooks did, remove them: `pre-commit uninstall`, `lefthook uninstall`,
or `git config --unset core.hooksPath` for a `.githooks/` directory. Then:

```text
jj-vet install
```

If you would rather keep the old hooks for a while, `jj-vet install` prints the
two scripts it would have written, for you to call from the hooks you have.

The old configuration can go once nobody uses it. The
[GitHub action](github-actions.md) runs the same `jj-vet.toml`, so a CI job
that ran the hook manager can go too.
