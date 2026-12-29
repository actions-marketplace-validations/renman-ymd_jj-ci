---
title: Install jj-vet
weight: 1
---

jj-vet is a Nushell module that also runs as a script. There is nothing to
compile, and nothing to put on `PATH` unless you want to.

## Requirements

- jj 0.44 or later, for `jj run --ignore-changes` and `--passthrough`. jj is
  needed as a program even in a git repository. `vet`, `push` and the
  `pre-push` hook refuse an older one before running anything.
- Nushell 0.115 or later. jj-vet refuses an older one as it starts. The floor
  follows the three latest minor releases of Nushell, so it rises as Nushell
  releases.
- Linux, macOS or Windows, on x64 or arm64.

CI runs the test suite on each operating system against every jj minor release
from 0.44 and every Nushell minor release from 0.115, up to the latest.

## From a clone

Clone the repository into a directory called `jj-vet`:

```text
git clone https://github.com/renman-ymd/jj-vet ~/jj-vet
```

The directory name matters when you load jj-vet as a module, below: Nushell
names the commands after it.

You can then run jj-vet in three ways. All three take the same commands.

As a script, with Nushell, which works everywhere:

```text
nu ~/jj-vet/mod.nu doctor
```

Through the `bin/jj-vet` symlink, on Linux and macOS. Add `~/jj-vet/bin` to
your `PATH`, then:

```text
jj-vet doctor
```

As a Nushell module, which gives each command its help text and completion.
Add this line to your Nushell configuration:

```nushell
use ~/jj-vet
```

The commands are then `jj-vet vet`, `jj-vet push`, and so on. `use ~/jj-vet as
something-else` does not rename them, because `as` renames an export, not a
module. One consequence of loading jj-vet at startup: a syntax error in jj-vet
becomes an error in your shell's startup.

## On Windows

There is no package for Windows. Clone or download the repository, and run
`mod.nu` with Nushell:

```nushell
nu ~\jj-vet\mod.nu doctor
```

Everything jj-vet writes, the jj aliases and the git hooks included, starts it
this way, so nothing needs `sh`, a symlink or an executable bit. The git hooks
need `nu` on `PATH`, because Git for Windows looks it up there; see
[Gate a git repository](git-repository.md).

jj creates real symlinks on Windows only when Developer Mode is on. Without
it, `bin/jj-vet` is a small text file holding `../mod.nu`, and `jj st` still
shows it as unchanged. Nothing uses `bin/jj-vet`, so this does not matter for
jj-vet itself. The same happens to symlinks in your own repositories, in your
working copy and in the copies jj-vet checks.

## With Nix

The repository is a flake for `x86_64-linux`, `aarch64-linux` and
`aarch64-darwin`. To try it without installing anything:

```text
nix run github:renman-ymd/jj-vet -- doctor
```

To install it, add the flake as an input, `github:renman-ymd/jj-vet`, and
apply its overlay, which builds jj-vet against the jj and git of your own
nixpkgs:

```nix
nixpkgs.overlays = [ inputs.jj-vet.overlays.default ];
```

`pkgs.jj-vet` can then go in `environment.systemPackages` or `home.packages`.

`packages.<system>.default` works too, but it brings the jj that jj-vet's own
lock file names. A jj newer than the one you drive yourself can write an
operation log that yours cannot read, so prefer the overlay, or override the
package with your jj:

```nix
inputs.jj-vet.packages.${system}.default.override { jujutsu = pkgs.jujutsu; }
```

The package also holds the Nushell module, in `share/jj-vet`:

```nix
programs.nushell.extraConfig = "use ${pkgs.jj-vet}/share/jj-vet";
```

### With home-manager

The flake has a home-manager module that installs the package and sets up the
jj aliases and the Nushell integration:

```nix
{
  imports = [ inputs.jj-vet.homeModules.default ];
  programs.jj-vet.enable = true;
}
```

It builds jj-vet against `programs.jujutsu.package` and `programs.git.package`.
The [Nix reference](../reference/nix.md#the-home-manager-module) lists its
options.

## Check the installation

In any repository:

```text
jj-vet doctor
```

It prints its own release, the jj and Nushell versions it found, which version
control system drives the repository, and what it makes of the policy, if
there is one. `jj-vet --version` prints the release alone.

## Next

- In a jj repository: [add the jj aliases](jj-aliases.md), so that `jj push`
  runs the gate.
- In a git repository: [install the hooks](git-repository.md).
