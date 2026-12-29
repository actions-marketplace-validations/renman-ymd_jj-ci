# For the jj aliases, and for jj-vet run from PATH: nushell sees both as
# external programs and cannot see their flags. `jj util completion nushell`
# overwrites its own file and knows nothing of aliases, hence a second one.

const LIB = path self "../lib"

# Returns the module rather than printing it, so that as a nushell command it
# can be piped: `jj-vet completions nushell | save ~/.config/nushell/…`. Run as a
# script, nushell prints the return value, so a shell redirect still works.
export def invoke [shell: string, vet_alias: string, push_alias: string]: nothing -> string {
  if $shell not-in ["nushell" "nu"] {
    error make --unspanned {
      msg: $"jj-vet has no completions for ($shell)."
      code: "jj-vet::args::invalid"
      help: "Only nushell is supported. Every command and flag is listed at https://renman-ymd.github.io/jj-vet/reference/commands/"
    }
  }
  (template)
  | str replace --all "@COMPLETERS@" (completers)
  | str replace --all "@VET_FLAGS@" (vet-flags)
  | str replace --all "@PUSH_FLAGS@" (push-flags)
  | str replace --all "@VCS_FLAG@" (vcs-flag)
  | str replace --all "@VET@" $vet_alias
  | str replace --all "@PUSH@" $push_alias
}

# The module's own completers, private to the printed module.
def completers []: nothing -> string {
  open --raw ($LIB | path join "complete.nu")
  | str replace --all 'export def "nu-complete' 'def "nu-complete'
  | lines
  | each { |l| if ($l | is-empty) { "" } else { "  " + $l } }
  | str join "\n"
}

# Defs rather than consts: nushell resolves consts in source order, and these
# are more readable below `invoke` than above it.

def vet-flags []: nothing -> string {
  r#'    --stage(-s): string@"nu-complete jj-vet stage" # the stage to run (default: push)
    --revisions(-r): string # the revset to check (default: your unpushed work)
    --here # check the working copy as it is, instead of a copy of each revision
    --fix # run jj fix over the same revisions first; jj repositories only
    --no-cache # ignore remembered passes; new ones are still remembered
    --only: string@"nu-complete jj-vet check" # run only these checks, comma-separated
    --jobs(-j): int # revisions checked in parallel; above 1, output is shown at the end
    --verbose # stream each check's output, instead of showing it only on failure
    --strict # fail on a check that cannot run here, an empty stage, or an empty revset'#
}

def push-flags []: nothing -> string {
  r#'    --bookmark(-b): string # push this bookmark
    --tag(-t): string # push this tag
    --change(-c): string # push a bookmark for this change
    --revision(-r): string # push the bookmarks pointing at these revisions
    --named: string # create bookmark NAME at REVISION and push it, as NAME=REVISION
    --remote: string # the remote to push to
    --all # push every bookmark
    --tracked # push every tracked bookmark
    --deleted # push every deleted bookmark
    --allow-empty-description # allow commits with no description
    --allow-private # allow commits that git.private-commits names
    --allow-conflicts # allow commits with conflicts
    --option(-o): string # a git push option
    --dry-run # report what would be pushed, and run no checks
    --no-verify # publish without running any check
    --no-tug # do not move the nearest bookmark forward
    --fix # run jj fix over your unpushed work first
    --stage: string@"nu-complete jj-vet stage" # run this stage instead of push
    --only: string@"nu-complete jj-vet check" # run only this check; repeatable, and comma-separated names work
    --no-cache # ignore remembered passes
    --jobs: int # check this many revisions in parallel
    --verbose # stream each check's output'#
}

def vcs-flag []: nothing -> string {
  '    --vcs: string@[jj git] # treat the repository as jj or git, instead of detecting it'
}

def template []: nothing -> string {
  r#'module jj_vet_completions {
@COMPLETERS@

  # Run a stage of this repository's checks over a set of revisions
  export extern "jj @VET@" [
@VET_FLAGS@
    --help(-h) # show the flags
  ]

  # Run the push stage over what jj git push would publish, then publish it
  export extern "jj @PUSH@" [
@PUSH_FLAGS@
    --help(-h) # show the flags
  ]

  # Print an overview of jj-vet's commands
  export extern "jj-vet" [
    --help(-h) # show the overview
    --version # print jj-vet's name and release instead
  ]

  # Run a stage of this repository's checks over a set of revisions
  export extern "jj-vet vet" [
@VET_FLAGS@
@VCS_FLAG@
    --help(-h) # show the flags
  ]

  # Run the push stage over what jj git push would publish, then publish it
  export extern "jj-vet push" [
@PUSH_FLAGS@
    --help(-h) # show the flags
  ]

  # List the checks a stage would run here, without running them
  export extern "jj-vet checks" [
    stage?: string@"nu-complete jj-vet stage" # the stage to list (default: push)
    --json # print one line of JSON, for a CI matrix
@VCS_FLAG@
    --help(-h) # show the flags
  ]

  # Print the policy with every default applied, as jj-vet reads it
  export extern "jj-vet policy" [
    file?: path # a policy file to read on its own, with no repository (default: this repository's)
    --json # print one line of JSON
@VCS_FLAG@
    --help(-h) # show the flags
  ]

  # Write a commented jj-vet.toml at the root of this repository
  export extern "jj-vet init" [
    --force # replace an existing jj-vet.toml
@VCS_FLAG@
    --help(-h) # show the flags
  ]

  # Print the jj aliases, or in a git repository write the pre-push and commit-msg hooks
  export extern "jj-vet install" [
    --format: string@[toml nix both] # print the aliases as toml, nix or both; jj only (default: both)
    --on-path # make the aliases or the hooks run jj-vet from PATH
    --write # set the aliases with jj config set --user instead of printing them; jj only
    --repo # with --write, set them for this repository alone, with jj config set --repo; jj only
    --quiet # say nothing when it succeeds, whether or not it had anything to write
@VCS_FLAG@
    --help(-h) # show the flags
  ]

  # Report what jj-vet can and cannot do in this repository
  export extern "jj-vet doctor" [
    --strict # fail on any problem reported, not only on a policy that cannot be read
@VCS_FLAG@
    --help(-h) # show the flags
  ]

  # Print Nushell completions for jj-vet and its two jj aliases
  export extern "jj-vet completions" [
    shell?: string@[nushell] # the shell to complete in; only nushell is supported
    --vet-alias: string # the name of your vet alias (default: vet)
    --push-alias: string # the name of your push alias (default: push)
    --help(-h) # show the flags
  ]
}

export use jj_vet_completions *'#
}
