#!/usr/bin/env nu

# Reached through the bin/jj-vet symlink, a bare `path self` reports the
# symlink's own directory, and every `use` below would look for bin/lib.
const ROOT = (path self | path expand | path dirname)
const SELF = (path self | path expand)

use $"($ROOT)/commands"
use $"($ROOT)/lib/log.nu" [err]
use $"($ROOT)/lib/runner.nu"
use $"($ROOT)/lib/version.nu" [require-nushell require-jj VERSION]
use $"($ROOT)/lib/complete.nu" *

def self-cmd []: nothing -> list<string> {
  [$nu.current-exe "--no-config-file" $SELF]
}

# The code of an error that only ends a run: what failed has said why already.
const VERDICT = "jj-vet::verdict"

# Interactively, returning an exit code would print a stray `0`.
def raise [code: int, msg: string]: nothing -> nothing {
  if $code != 0 { error make --unspanned { msg: $msg, code: $VERDICT } }
}

# Run as a script, a raised error has nowhere to surface: nushell renders one
# only for the module commands. Without this, a refusal — or a git hook that
# could not read the repository — would be an exit code and nothing else.
# Printing nushell's own rendering keeps the code, the help and the lines of
# jj-vet.toml it points at, as the module shows them.
def fail [e: record]: nothing -> nothing {
  if ($e | get -o details.code) != $VERDICT {
    print -e ($e | get -o rendered | default ($e | get -o msg | default "jj-vet failed"))
  }
  exit 1
}

# Run a stage of this repository's checks over a set of revisions.
export def vet [
  --stage (-s): string@"nu-complete jj-vet stage" = "push" # the stage to run: push, ci, or another the policy names
  --revisions (-r): string # the revset to check (default: your unpushed work)
  --here # check the working copy as it is, instead of a copy of each revision
  --fix # run jj fix over the same revisions first; jj repositories only
  --no-cache # ignore remembered passes; new ones are still remembered
  --only: string@"nu-complete jj-vet check" = "" # run only these checks, comma-separated
  --jobs (-j): int = 1 # revisions checked in parallel; above 1, output is shown at the end
  --verbose # stream each check's output, instead of showing it only on failure
  --strict # fail on a check that cannot run here, an empty stage, or an empty revset
  --vcs: string@[jj git] = "" # treat the repository as jj or git, instead of detecting it
]: nothing -> nothing {
  require-nushell
  require-jj
  raise (
    commands vet invoke (self-cmd) $vcs $stage $revisions $here $fix $no_cache (
      $only | split row "," | where { |s| ($s | str trim) != "" }
    ) $verbose $jobs $strict
  ) "Checks failed."
}

# List the checks a stage would run here, without running them.
export def checks [
  stage: string@"nu-complete jj-vet stage" = "push" # the stage to list
  --json # print one line of JSON, for a CI matrix
  --vcs: string@[jj git] = "" # treat the repository as jj or git, instead of detecting it
]: nothing -> any {
  require-nushell
  let rows = (commands checks invoke $stage $vcs)
  if $json { $rows | to json --raw } else { $rows }
}

# Print the policy with every default applied, as jj-vet reads it.
export def policy [
  file?: string # a policy file to read on its own, with no repository (default: this repository's)
  --json # print one line of JSON
  --vcs: string@[jj git] = "" # treat the repository as jj or git, instead of detecting it
]: nothing -> any {
  require-nushell
  let read = (commands policy invoke $file $vcs)
  if $json { $read | to json --raw } else { $read }
}

# Run the push stage over what `jj git push` would publish, then publish it.
export def --wrapped push [
  ...rest: string # jj-vet's flags, listed by --help, and the arguments of jj git push
]: nothing -> nothing {
  if ("--help" in $rest) or ("-h" in $rest) {
    print (push-help)
    return
  }
  require-nushell
  require-jj
  raise (commands push invoke (self-cmd) $rest) "Push aborted."
}

# Write a commented jj-vet.toml at the root of this repository.
export def init [
  --force # replace an existing jj-vet.toml
  --vcs: string@[jj git] = "" # treat the repository as jj or git, instead of detecting it
]: nothing -> nothing {
  require-nushell
  raise (commands init invoke $force $vcs) "Nothing written."
}

# Print the jj aliases, or in a git repository write the pre-push and commit-msg hooks.
export def install [
  --format: string@[toml nix both] = "both" # print the aliases as toml, nix or both; jj only
  --on-path # make the aliases or the hooks run jj-vet from PATH
  --write # set the aliases with jj config set --user instead of printing them; jj only
  --repo # with --write, set them for this repository alone, with jj config set --repo; jj only
  --quiet # say nothing when it succeeds, whether or not it had anything to write
  --vcs: string@[jj git] = "" # treat the repository as jj or git, instead of detecting it
]: nothing -> nothing {
  require-nushell
  raise (
    commands install invoke (self-cmd) $format $on_path $write $repo $quiet $vcs
  ) "Not installed."
}

# Print Nushell completions for jj-vet and its two jj aliases.
export def completions [
  shell: string@[nushell] = "nushell" # the shell to complete in; only nushell is supported
  --vet-alias: string = "vet" # the name of your vet alias
  --push-alias: string = "push" # the name of your push alias
]: nothing -> string {
  require-nushell
  commands completions invoke $shell $vet_alias $push_alias
}

# Report what jj-vet can and cannot do in this repository.
export def doctor [
  --strict # fail on any problem reported, not only on a policy that cannot be read
  --vcs: string@[jj git] = "" # treat the repository as jj or git, instead of detecting it
]: nothing -> nothing {
  require-nushell
  raise (
    commands doctor invoke $SELF $vcs $strict
  ) "This repository has a problem."
}

# Run as git's pre-push hook: the push stage over the refs git is about to send.
export def "hook pre-push" [
  --refs: string # the lines git sent on stdin, from a hook that cannot start nu with --stdin
]: [nothing -> nothing, string -> nothing] {
  let piped = $in
  let given = (if $refs != null { $refs } else { $piped })
  require-nushell
  # git hands the refs over on stdin, which reaches a script only when nu was
  # started with --stdin. Reading nothing would let every push through.
  if $given == null {
    error make --unspanned {
      msg: "The pre-push hook cannot see what is being pushed."
      code: "jj-vet::hook::stdin"
      help: "It must start nu with --stdin, or pass git's lines with --refs. Run `jj-vet install` to write it again."
    }
  }
  require-jj
  raise (commands hook pre-push (self-cmd) $given) "Push aborted."
}

# Run as git's commit-msg hook: every description check over the proposed message.
export def "hook commit-msg" [
  file: string # the file holding the proposed message
]: nothing -> nothing {
  require-nushell
  raise (commands hook commit-msg $file) "Commit aborted."
}


# Print an overview of jj-vet's commands.
export def main [
  --version # print jj-vet's name and release instead
]: nothing -> nothing {
  if $version {
    print $"jj-vet ($VERSION)"
    return
  }
  print $"jj-vet — local checks for jj and git repositories

In a jj repository, through the aliases `jj-vet install` prints:
  (ansi cyan)jj vet(ansi reset) [-s STAGE] [-r REVSET] [--here] [--fix]   run a stage of checks
  (ansi cyan)jj push(ansi reset) [jj git push arguments…]                 run the push stage, then publish

In a git repository, `git push` runs the push stage through the pre-push hook,
and `jj-vet vet` runs a stage by hand.

  (ansi cyan)jj-vet checks(ansi reset) [STAGE] [--json]   list a stage's checks without running them
  (ansi cyan)jj-vet policy(ansi reset) [FILE] [--json]    print the policy with every default applied
  (ansi cyan)jj-vet init(ansi reset)                      write a commented jj-vet.toml
  (ansi cyan)jj-vet install(ansi reset)                   print the jj aliases, or write the git hooks
  (ansi cyan)jj-vet completions(ansi reset) nushell       print Nushell completions
  (ansi cyan)jj-vet doctor(ansi reset)                    report what works here and what does not

Add --help to any command for its flags. The policy is jj-vet.toml, at the
root of the repository, whether you drive it with jj or with git. In Nushell,
`use ($ROOT)` gives the same commands.

Documentation: https://renman-ymd.github.io/jj-vet/"
}

def push-help []: nothing -> string {
  "jj push [jj git push arguments…]

Runs the push stage over exactly what `jj git push` would publish, then
publishes it. Arguments jj-vet does not recognise go to jj unchanged.

  --no-verify     publish without running any check
  --no-tug        do not move the nearest bookmark forward
  --fix           run jj fix over your unpushed work first
  --stage S       run stage S instead of push
  --only NAME     run only this check; repeatable, and NAME may be comma-separated
  --no-cache      ignore remembered passes
  --jobs N        check N revisions in parallel
  --verbose       stream each check's output
  --dry-run       passed to jj: report what would be pushed, and run no checks"
}

# Unexported on purpose: exporting them would put `jj-vet main vet` in the
# module's namespace, and a script dispatches `main <sub>` either way. A
# script's --help reads only these, so each repeats the description of the
# command it wraps, and a case in tests/cases-setup.nu holds them to it.

# Run a stage of this repository's checks over a set of revisions.
def "main vet" [
  --stage (-s): string@"nu-complete jj-vet stage" = "push" # the stage to run: push, ci, or another the policy names
  --revisions (-r): string # the revset to check (default: your unpushed work)
  --here # check the working copy as it is, instead of a copy of each revision
  --fix # run jj fix over the same revisions first; jj repositories only
  --no-cache # ignore remembered passes; new ones are still remembered
  --only: string@"nu-complete jj-vet check" = "" # run only these checks, comma-separated
  --jobs (-j): int = 1 # revisions checked in parallel; above 1, output is shown at the end
  --verbose # stream each check's output, instead of showing it only on failure
  --strict # fail on a check that cannot run here, an empty stage, or an empty revset
  --vcs: string@[jj git] = "" # treat the repository as jj or git, instead of detecting it
]: nothing -> nothing {
  try {
    (vet --stage $stage --revisions $revisions --here=$here --fix=$fix
        --no-cache=$no_cache --only $only --jobs $jobs --verbose=$verbose
        --strict=$strict --vcs $vcs)
  } catch { |e| fail $e }
}

# List the checks a stage would run here, without running them.
def "main checks" [
  stage: string@"nu-complete jj-vet stage" = "push" # the stage to list
  --json # print one line of JSON, for a CI matrix
  --vcs: string@[jj git] = "" # treat the repository as jj or git, instead of detecting it
]: nothing -> nothing {
  try { print (checks $stage --json=$json --vcs $vcs) } catch { |e| fail $e }
}

# Print the policy with every default applied, as jj-vet reads it.
def "main policy" [
  file?: string # a policy file to read on its own, with no repository (default: this repository's)
  --json # print one line of JSON
  --vcs: string@[jj git] = "" # treat the repository as jj or git, instead of detecting it
]: nothing -> nothing {
  try { print (policy $file --json=$json --vcs $vcs) } catch { |e| fail $e }
}

# Run the push stage over what `jj git push` would publish, then publish it.
def --wrapped "main push" [
  ...rest: string # jj-vet's flags, listed by --help, and the arguments of jj git push
]: nothing -> nothing {
  try { push ...$rest } catch { |e| fail $e }
}

# Write a commented jj-vet.toml at the root of this repository.
def "main init" [
  --force # replace an existing jj-vet.toml
  --vcs: string@[jj git] = "" # treat the repository as jj or git, instead of detecting it
]: nothing -> nothing {
  try { init --force=$force --vcs $vcs } catch { |e| fail $e }
}

# Print the jj aliases, or in a git repository write the pre-push and commit-msg hooks.
def "main install" [
  --format: string@[toml nix both] = "both" # print the aliases as toml, nix or both; jj only
  --on-path # make the aliases or the hooks run jj-vet from PATH
  --write # set the aliases with jj config set --user instead of printing them; jj only
  --repo # with --write, set them for this repository alone, with jj config set --repo; jj only
  --quiet # say nothing when it succeeds, whether or not it had anything to write
  --vcs: string@[jj git] = "" # treat the repository as jj or git, instead of detecting it
]: nothing -> nothing {
  try {
    (install --format $format --on-path=$on_path --write=$write --repo=$repo --quiet=$quiet
      --vcs $vcs)
  } catch { |e| fail $e }
}

# Run as git's pre-push hook: the push stage over the refs git is about to send.
def "main hook pre-push" [
  --refs: string # the lines git sent on stdin, from a hook that cannot start nu with --stdin
]: [nothing -> nothing, string -> nothing] {
  let piped = $in
  try { $piped | hook pre-push --refs $refs } catch { |e| fail $e }
}

# Run as git's commit-msg hook: every description check over the proposed message.
def "main hook commit-msg" [
  file: string # the file holding the proposed message
]: nothing -> nothing {
  try { hook commit-msg $file } catch { |e| fail $e }
}

# Print Nushell completions for jj-vet and its two jj aliases.
def "main completions" [
  shell: string@[nushell] = "nushell" # the shell to complete in; only nushell is supported
  --vet-alias: string = "vet" # the name of your vet alias
  --push-alias: string = "push" # the name of your push alias
]: nothing -> nothing {
  try { completions $shell --vet-alias $vet_alias --push-alias $push_alias } catch { |e| fail $e }
}

# Report what jj-vet can and cannot do in this repository.
def "main doctor" [
  --strict # fail on any problem reported, not only on a policy that cannot be read
  --vcs: string@[jj git] = "" # treat the repository as jj or git, instead of detecting it
]: nothing -> nothing {
  try { doctor --strict=$strict --vcs $vcs } catch { |e| fail $e }
}

def "main __revision" []: nothing -> nothing {
  if ($env | get -o JJ_VET_PLAN) == null {
    err "__revision is run by jj-vet itself, inside jj run"
    exit 2
  }
  exit (runner revision)
}
