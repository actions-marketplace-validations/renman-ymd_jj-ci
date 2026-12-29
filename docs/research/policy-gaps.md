# Where real CI does not fit a policy

Research note, December 2026. It records what happened when the CI of real
repositories was translated into `jj-vet.toml`: what moved across unchanged,
what belongs in a workflow for good, and what jj-vet cannot express yet.

## Sources

65 repositories: projects in C, C++, Python and Haskell, a few open-source
tools, a game, web applications, and a repository of shared GitHub
automation. 36 had at least one workflow, and those workflows came to 29
distinct setups, since several repositories share copies. The other 29 had no
GitHub workflow, and only one of those had CI elsewhere.

Most workflows did not check code. Of the 36 repositories with CI:

| Workflow purpose | Repositories |
| --- | --- |
| Push a copy of the repository to another remote | 22 |
| Labels, issue links, project boards | 8 |
| Coverage upload to a hosted service | 6 |
| Release, version bump, package publication | 6 |
| GitHub Pages deployment | 4 |

The checks themselves, where there were any, were builds, tests, formatters,
linters, a coding-style checker, commit-message rules, and smoke tests of a
built binary.

## What moved across unchanged

| In the workflow or hook | In the policy |
| --- | --- |
| `run: make`, `cargo clippy`, `zig build test`, `bun run lint` | a check with a list `command` |
| a job that runs only when certain files changed | `paths`, with filesets |
| `bun install --frozen-lockfile` before every job | `[bootstrap]` with a `fingerprint` |
| a formatter run with `--check` in CI and `--write` in a hook | a check, plus `[format.*]` for `jj fix` |
| commitlint, or a script reading `.git/COMMIT_EDITMSG` | a check with `input = "description"` |
| a step that must fail on bad input (`if ./tool bad.c; then exit 1`) | Nushell: `do { … } \| complete`, then test `exit_code` |
| a job whose output is uploaded as an artifact | `workspace = true`, `cache = false` |
| a job that needs a Docker daemon | `requires = ["docker"]` and a `skip-if` on `docker info` |
| a matrix of `bun run <task>` entries | one check per task; the plan action rebuilds the matrix |
| `apt-get install` of build headers, a pinned `setup-*` action | `toolchain`, naming a devShell the repository already had |
| a Windows job that repeated the Linux job's commands by hand | the same action on a Windows runner |

Two behaviours the translated CI relied on are not in the documentation yet,
and should be:

- Every check selected for one revision runs in the same isolated copy, one
  after another, in the order the policy declares them
  (`lib/runner.nu`, `revision`). A check that builds leaves its output for the
  next one, which is what a chain of CI jobs (`needs: build`) was there for.
  Unlike that chain, a failure does not stop the later checks of the same
  revision; it stops the run before the next revision.
- A check in an isolated copy runs with `JJ_COMMIT_ID`, `JJ_CHANGE_ID` and
  `JJ_WORKSPACE_ROOT` in its environment, set by `jj run`
  (`lib/runner.nu`, `revision`). A `workspace = true` check gets none of them.

## What stays in the workflow

These are not checks, and the policy should not try to hold them:

| Job | Why it stays in the workflow |
| --- | --- |
| Mirroring to another remote | a side effect, needing a deploy key, run after the checks pass |
| Labels, issue links, project boards, a `/merge` command | they react to GitHub events and have no revision to judge |
| Releases, version bumps, publication | they write to the repository or to a registry |
| Coverage upload | sending the report needs a token and says nothing about the commit |
| Deploying a site or a package | the build is a check, the deployment is not |
| Benchmarks needing root | they measure, and do not pass or fail |
| Runner and event selection: matrices, draft skips, `concurrency` | the policy says what is checked, the workflow where and when |

Coverage splits in two. Running the tests with coverage is a check: put it in a
stage of its own with `workspace = true` and `cache = false`, so the report
lands in the checkout, and let the next workflow step upload it.

## Gaps

Ordered by how many of the repositories ran into each.

### 1. Picking checks per runner under `--strict`

A Linux-only build under `unshare --net`, a Windows job able to run only some
of a project's checks, and tools built on both an Ubuntu and a macOS runner
all needed a check that applies to some runners and not others.

A check skipped by `requires` or `skip-if` fails the run under `--strict`
(`lib/runner.nu`, where each entry of `$p.skipped` becomes `fail`), and the
action passes `--strict` by default. A `skip-if` on `$nu.os-info.name` can
therefore not say "Linux only" in CI. The only per-runner selection is the
action's `only` input, so the list of checks each runner can take ends up in
the workflow. jj-vet's own `ci.yml` does exactly that for its Windows and Intel
macOS runners.

The proposal is a check key naming the operating systems a check applies to,
such as `os = ["linux"]`. On any other system the check would be skipped the
way a `paths` skip is, which `--strict` leaves alone, since a check that does
not apply there leaves nothing uncovered. `jj-vet checks --json` would carry
the key, so the plan action could leave the check out of a runner's matrix.

### 2. One toolchain for the whole policy

A Rust workspace needed nightly rustfmt for its formatting configuration and
stable Rust for clippy and the build. Its commit-message check needed Node. A
graphical client needed X11 headers that the rest of its build did not.

`toolchain` exists only in the `[jj-vet]` table. A check that carries it is
refused, and the error lists the keys a check accepts. Every check runs in the
one devShell, or every check runs from `PATH`.

The workaround is rustup's `+nightly` selector in the command, with both
toolchains on `PATH`, or one devShell holding everything every check needs.

The proposal is to accept `toolchain` on a check, overriding the policy's. ADR
0006 already puts the devShell in a check's identity, so a per-check value
would invalidate that check's passes and no others. The cost is one devShell
evaluation per distinct reference, where today there is one per run.

### 3. Container images as a toolchain

Some C projects took their style checker and their test environment from
container images, and each workflow job ran inside one (`container:`).

jj-vet has nothing for this: ADR 0006 made Nix devShells the only toolchain it
provisions.

The workaround is `docker run` in the command, with `requires = ["docker"]`
and a `skip-if` on `docker info`, as in `examples/c-makefile.jj-vet.toml`. The
image should be named by digest (`image@sha256:…`). The command is part of the
check's identity, so a new digest forgets the old passes, while a tag that
moves underneath the command would not.

No change is proposed. Once the image is pinned, the cache stays correct, and
the friction is not enough to reopen ADR 0006. The documentation should show
the pattern.

### 4. One check over many directories

A Rust workspace ran clippy and coverage only for the crates a pull request
touched, found by a purpose-built tool comparing against the base branch.
Another repository built each program under `demos/` on its own, and the
automation repository ran each composite action's tests separately.

A check has one command and one `paths`. With the default `scope = "tip"`,
`$files` (or the arguments appended to a list command) holds every path that
the range being published changed and that matches `paths`; with
`scope = "each"`, the revision's own changes (`lib/plan.nu`, `build`). Deleted
paths are included, and a rename lists only the new path.

The workaround is a Nushell command that groups `$files` by directory and runs
the tool once per group:

```nushell
$files
| each { |f| $f | path split | take 2 | path join }  # crates/<name>
| uniq
| each { |crate| ^cargo clippy --manifest-path ($crate | path join Cargo.toml) -- -D warnings }
```

That runs only what changed without comparing against a base, since jj-vet
has already worked out the range. A directory removed in the range would still
appear, so a real version should drop groups whose manifest is gone. What the
pattern loses is a verdict per directory: the group passes or fails as one
check.

The proposal is to document the pattern first. A key that expands one check
into one per matching directory, each with its own name, verdict and cache
entry, is possible, but check names would then depend on the tree, and the
plan action and `--only` would have to follow them.

### 5. Hooks with no configuration file to read

Three repositories declared hooks outside a hook manager's usual file: husky
with lint-staged in a JavaScript monorepo; a `.githooks/` directory with setup
scripts that point `core.hooksPath` at it; and git-hooks.nix in a flake, which
writes `.pre-commit-config.yaml` when someone enters the devShell, so the file
is never committed.

jj-vet reads no hook manager's configuration, so these are translated by hand
like any other: each hook, or each command of a hook script, becomes a check
(`docs/how-to/migrate-from-hooks.md`). The guide covers husky and
`.githooks/`, and does not mention git-hooks.nix.

The proposal is for the guide to cover git-hooks.nix, whose hooks can be read
from the generated `.pre-commit-config.yaml` once the devShell has been
entered.

### 6. A description check meant for the push only

One repository's commit-message hook let `fixup!` subjects through, and its
pre-push hook refused them, so work in progress could be committed but not
published.

Under git, the `commit-msg` hook runs every description check, whatever its
stages (`commands/hook.nu`). A check that refuses `fixup!` would also refuse to
create the commit. Under jj nothing checks at commit time, so the question does
not arise there.

The proposal is to tell a check which moment runs it, through an environment
variable such as `JJ_VET_MOMENT` (`commit-msg`, `push`, `vet`), so a `skip-if`
can tell the commit-msg hook from the gate. Changing which checks `commit-msg`
selects would be cleaner, but it would change what existing policies do.

### 7. Several bootstraps

A repository with a Python backend and a JavaScript frontend had a lockfile
for each.

A policy has one `[bootstrap]`, run before any check in an isolated copy. The
workaround is one bootstrap command that installs both, with both lockfiles in
its `fingerprint`, so a change to either reinstalls both.

No change is proposed yet: the cost of the workaround is a reinstall, never a
wrong verdict.

## Not gaps

Hooks skipped on `dev/*` branches have no equivalent, on purpose. The gate
judges commits, and a check is not told which bookmark is being pushed;
`--no-verify` exists for the rest.

CI that commits fixes back, such as license headers inserted and pushed by a
job, becomes a formatter in `[format.*]`, applied locally with `jj fix` or
`--fix`, plus a check that fails in CI when a file lacks the header.

28 of the 65 repositories had no CI, and several more ran only a mirror. Some
had linter configuration (`ruff.toml`, `mypy.ini`) or a `tests/` directory that
nothing ran. The tool does not stand in their way; `jj-vet init` and the
examples are the way in.
