---
title: Gate your first push
weight: 1
---

In this tutorial you set up jj-vet in a practice repository, write two checks,
watch them fail, fix what they find, and push through the gate. It takes about
fifteen minutes, and it changes nothing outside the practice repository.

## Before you start

You need:

- jj 0.44 or later, and Nushell 0.115 or later;
- jj-vet, [installed](../how-to/install.md) so that `jj-vet` runs in your
  shell. If you run it as a script instead, write `nu path/to/jj-vet/mod.nu`
  wherever this page writes `jj-vet`;
- git, only to create a stand-in remote to push to.

The commands work in any shell. Run them from an empty scratch directory.

## Make a practice repository

```text
git init --bare remote.git
jj git init practice
cd practice
jj git remote add origin ../remote.git
```

`remote.git` stands in for a server. `practice` is the jj repository you work
in from now on.

## Write the policy

Ask jj-vet for a starting point:

```text
jj-vet init
```

It writes `jj-vet.toml` at the root of the repository. Open it: the comments
describe each key. This tutorial uses a smaller file, so replace the whole
content with this:

```toml
[jj-vet]
version = 1

[filesets]
NOTES = 'root-glob:"**/*.md"'

[checks.todo]
command = '''
let found = $files | where { path exists } | each { |file|
  open --raw $file | lines | enumerate | where item =~ 'TODO'
  | each { |line| $"($file):($line.index + 1): ($line.item)" }
} | flatten
if ($found | is-not-empty) {
  error make --unspanned { msg: ($found | str join "\n") }
}
'''
paths = ["NOTES"]

[checks.message]
command = '''
let title = $in | lines | get 0? | default ""
if $title !~ '^[a-z-]+: ' {
  error make --unspanned { msg: "start the first line with an area, as in `readme: add a usage section`" }
}
'''
input = "description"
```

The policy has three parts.

`[filesets]` gives a name to a set of paths, written in
[jj's fileset language](https://docs.jj-vcs.dev/latest/filesets/). `NOTES` is
every Markdown file in the repository.

`todo` fails when a Markdown file has a line containing `TODO`. Its `command`
is a string, so it is Nushell code. Because of `paths = ["NOTES"]`, `$files`
holds the Markdown files the revision changed, and the check is skipped when
there are none. `where { path exists }` leaves out files the revision deleted,
which are listed too.

`message` checks the commit description, which the code receives as `$in`
because of `input = "description"`. It wants the first line to begin with an
area and a colon.

Neither check names a stage, so both belong to `push`, the stage the gate runs.

## Run the checks

Create `README.md` with this content:

```markdown
# Practice

TODO: say what this repository is for.
```

Describe the change, then run the `push` stage over your unpushed work:

```text
jj describe -m "Add a readme"
jj-vet vet
```

```text
  · installed jj-vet block in ~/.config/jj/repos/…/config.toml
push: 1 revision in reachable(@, mutable()) ~ (@ & empty() & description(exact:""))
  rqkotxxx  message          ✗  0.0s
Error: nu::shell::error

  x start the first line with an area, as in `readme: add a usage section`

failed — message
```

Your change id differs from `rqkotxxx`, and so does the path of the config
file.

The first line is printed once. jj-vet wrote the policy's filesets into the
repository's jj configuration, so `NOTES` now works in jj itself: try
`jj diff NOTES`.

The second line says what runs: the `push` stage, over one revision, chosen by
a revset that means your work that has not been pushed, leaving out a
working-copy commit that is still empty and has no description.

Then comes one line per check. `message` failed, and its output follows. The
`todo` check did not run at all: description checks run first, and when one
of them fails, jj-vet stops before checking any files.

## Fix what the checks find

Give the change a description in the expected form, and run the stage again:

```text
jj describe -m "readme: say what this repository is for"
jj-vet vet
```

```text
push: 1 revision in reachable(@, mutable()) ~ (@ & empty() & description(exact:""))
  rqkotxxx  message          ✓  0.0s
  rqkotxxx  todo             ✗  0.0s
Error: nu::shell::error

  x README.md:3: TODO: say what this repository is for.

failed — todo
```

`todo` ran this time, and found the line. It ran in a private copy of the
commit that `jj run` made under `.jj/run/`, not in your working copy, so you
could have gone on editing files while it ran.

Replace the `TODO` line of `README.md` with a sentence, such as
`A repository to try jj-vet in.`, and run the stage once more:

```text
jj-vet vet
```

```text
push: 1 revision in reachable(@, mutable()) ~ (@ & empty() & description(exact:""))
  rqkotxxx  message          ✓  0.0s
  rqkotxxx  todo             ✓  0.0s

ok — 2 passed
```

## Run it again

Run the same command a second time, without changing anything:

```text
jj-vet vet
```

```text
push: 1 revision in reachable(@, mutable()) ~ (@ & empty() & description(exact:""))
  rqkotxxx  todo             ✓  cached
  rqkotxxx  message          ✓  cached

ok — 2 passed
```

jj-vet remembers which commits passed which checks, by commit id. Editing
`README.md` earlier made a new commit, which is why `message` ran again then,
although its description had already passed. Now nothing has changed, so
nothing runs.

## Push through the gate

Create a bookmark to push, and push it through jj-vet:

```text
jj bookmark create main -r @
jj-vet push --bookmark main
```

```text
main — 1 revision, stage push
  rqkotxxx  todo             ✓  cached
  rqkotxxx  message          ✓  cached

ok — 2 passed

Changes to push to origin:
  bookmark: main [add to 9a8239106a2a]
Warning: The working-copy commit became immutable; a new commit has been created on top of it.
Working copy  (@) now at: ytktsmyv b334672e (empty) (no description set)
Parent commit (@-)      : rqkotxxx 9a823910 main | readme: say what this repository is for
```

`jj-vet push` takes the arguments of `jj git push`. It asks jj which commits
that push would send, runs the `push` stage over exactly those, and pushes only
if every check passes. Both checks had already passed on this commit, so the
push went straight through. The last three lines are jj's: the pushed commit
can no longer be edited, so jj started a new, empty one on top.

## Make a change the check ignores

In that new commit, create `greet.nu`, describe the change, and run the stage:

```nushell
def main [name: string] {
  print $"Hello, ($name)!"
}
```

```text
jj describe -m "greet: add a greeting script"
jj-vet vet
```

```text
push: 1 revision in reachable(@, mutable()) ~ (@ & empty() & description(exact:""))
  ytktsmyv  todo             ‒  no file matched NOTES
  ytktsmyv  message          ✓  0.0s

ok — 1 passed, 1 skipped
```

The commit changes no Markdown file, so `todo` had nothing to look at and was
skipped. A skip like this is never a failure.

## Next steps

You can delete the scratch directory now. To gate your own repositories:

- [Add the jj aliases](../how-to/jj-aliases.md), so that `jj push` and
  `jj vet` run jj-vet.
- [Run the same policy in GitHub Actions](../how-to/github-actions.md).
- [Write checks](../how-to/write-checks.md) for the tools your project uses.
- Every key of `jj-vet.toml` is in the [policy reference](../reference/policy.md).
