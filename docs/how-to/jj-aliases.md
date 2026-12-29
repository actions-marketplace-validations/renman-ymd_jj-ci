---
title: Add the jj aliases
weight: 2
---

Two jj aliases make jj-vet part of jj: `jj vet` runs a stage on demand, and
`jj push` runs the `push` stage over what `jj git push` would send, then
sends it. This guide sets them up, and Nushell completions for them.

## Print the aliases

From anywhere:

```text
jj-vet install
```

In a jj repository, or outside any repository, `install` writes nothing. It
prints the aliases twice, as TOML for jj's user configuration and as
home-manager configuration, followed by a home-manager snippet for the
completions:

```text
# ~/.config/jj/config.toml
[aliases]
vet = ["util","exec","--","/path/to/nu","--no-config-file","/path/to/jj-vet/mod.nu","vet"]
push = ["util","exec","--","/path/to/nu","--no-config-file","/path/to/jj-vet/mod.nu","push"]
```

Each alias runs Nushell, by absolute path, on jj-vet's `mod.nu`. That works the
same on every system, and does not depend on the `PATH` jj was started with.

The aliases have to live in a configuration file. jj does not load command
aliases given with `--config`, `--config-file` or `-R`.

## Add them to your configuration

If you edit jj's configuration by hand, copy the TOML block into the file
`jj config path --user` names, or let jj-vet do it with
`jj-vet install --write`, which runs `jj config set --user` for both aliases.
`--write` refuses when that file is a symlink, as it is when a dotfile manager
generates it.

If home-manager generates it, copy the `programs.jujutsu.settings.aliases`
block, or let jj-vet's home-manager module set the aliases with
`programs.jj-vet.jujutsu.enable`, which is on by default when
`programs.jujutsu.enable` is. See [Install jj-vet](install.md#with-home-manager).

To set them for one repository alone, run this from inside it:

```text
jj-vet install --write --repo
```

It runs `jj config set --repo` for both aliases, which works even when a
dotfile manager owns your user configuration. jj then uses them in that
repository only, ahead of any aliases of the same name in your user
configuration.

If a `jj-vet` command is on your `PATH`, as it is with the Nix package, add
`--on-path` to make the aliases run `jj-vet` instead of naming both paths.
Without it, rerun `jj-vet install` whenever the path of `nu` or of jj-vet
changes, which under Nix is every Nushell update.

Check the result:

```text
jj vet --help
```

## Use `jj push` in place of `jj git push`

`jj push` takes the arguments of `jj git push`, and its own flags:

```text
jj push --bookmark main
jj push --no-verify        # publish without running the checks
jj push --stage ci         # run another stage at the gate
```

Before it asks what would be pushed, `jj push` moves the nearest bookmark
below `@` forward to your newest described commit, so that the work you just
finished goes out with it. Pass `--no-tug` to leave bookmarks where they are.
The [commands reference](../reference/commands.md#jj-vet-push) lists every
flag, and the steps `jj push` takes.

## Add Nushell completions

Nushell sees `jj` as one external command, so `jj vet --<TAB>` completes
nothing, and `jj vet --help` is answered by jj. An `extern` declaration for
each alias fixes both: it completes the flags, the stages and check names of
the `jj-vet.toml` above the current directory for `--stage` and `--only`, and
the flags of `jj git push` for `jj push`. Generate them into a file:

```nushell
jj-vet completions nushell | save -f ~/.config/nushell/completions/jj-vet.nu
```

and source that file from your Nushell configuration, beside jj's own
completions:

```nushell
source ~/.config/nushell/completions/jj-vet.nu
```

If you named the aliases differently, say so with `--vet-alias` and
`--push-alias`. The home-manager module, and the snippet `jj-vet install`
prints, regenerate the file on every switch.

Only Nushell completions are shipped. The flags are listed in the
[commands reference](../reference/commands.md).

The same file declares `jj-vet` and its commands, for when you run jj-vet from
`PATH`. Loaded with `use` instead, jj-vet completes the same values without
it.
