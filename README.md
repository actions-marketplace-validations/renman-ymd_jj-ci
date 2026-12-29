# jj-vet

Checks for [jujutsu](https://docs.jj-vcs.dev) and git repositories, declared
once in a versioned `jj-vet.toml` and run when work is published: before
`jj push`, before `git push`, and in GitHub Actions.

jj-vet knows nothing about any language, formatter or test runner. A check is
a command; jj-vet decides which revisions to run it on, checks each one out
without touching your working copy, and reports what happened.

**Documentation: <https://renman-ymd.github.io/jj-vet/>**

## Quick start

In a jj repository, with the [jj aliases](https://renman-ymd.github.io/jj-vet/how-to/jj-aliases/)
installed:

```text
jj-vet init       # write a commented jj-vet.toml
jj vet            # run the push stage over your unpushed work
jj push           # run it over what jj git push would send, then send it
```

In a git repository, where nobody needs to use jj:

```text
jj-vet init
jj-vet install    # write the pre-push and commit-msg hooks
git push          # runs the push stage, then publishes
```

## A policy

```toml
[jj-vet]
version = 1

[filesets]
SRC = 'root-glob:"src/**/*.ts" ~ root-glob:"**/node_modules/**"'

[checks.typecheck]
command = ["bun", "run", "typecheck"]
paths = ["SRC"]
stages = ["push", "ci"]

[checks.message]
command = ["bunx", "commitlint"]
input = "description"
```

The same file runs in CI:

```yaml
- uses: actions/checkout@v5
- uses: renman-ymd/jj-vet@v2
```

## Requirements

jj 0.44 or later and Nushell 0.115 or later, on Linux, macOS or Windows, on
x64 or arm64. jj is needed as a program even in a git repository. Nix is never
required, though jj-vet can use it.

## Documentation

- [Tutorial](https://renman-ymd.github.io/jj-vet/tutorials/first-gate/): gate
  your first push.
- [How-to guides](https://renman-ymd.github.io/jj-vet/how-to/): install, git
  repositories, GitHub Actions, Nix, writing checks.
- [Reference](https://renman-ymd.github.io/jj-vet/reference/): every key,
  command, flag and action input, and example policies.
- [Explanation](https://renman-ymd.github.io/jj-vet/explanation/): why the gate
  is the push, and how a run works.

The same pages are in [`docs/`](docs/), as Markdown.

## License

MIT. See [LICENSE](LICENSE).
