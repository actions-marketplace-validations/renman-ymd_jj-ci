# What jj-ci, jj-vet's former name, may have left in a repository. The rename
# was a clean break: nothing here migrates anything, it only finds it and says
# how to remove it.

use jj.nu
use tools.nu [JJ]

export const BLOCK_BEGIN = "# >>> jj-ci managed"
const BLOCK_END = "# <<< jj-ci managed <<<"
export const HOOK_MARKER = "# jj-ci — written by `jj-ci install`."
const HOOKS = ["pre-push" "commit-msg"]

# jj-vet's own directory, which a clone made before the rename still calls
# jj-ci.
const ROOT = (path self ".." | path expand)

export def policy-file [root: string]: nothing -> any {
  [".jj-ci.toml" ".jj-ci/config.toml"]
  | each { |f| $root | path join $f }
  | where { |f| $f | path exists }
  | get -o 0
}

# What to add to "there is no policy here", if the reason is the old name.
export def policy-hint [root: string]: nothing -> string {
  let old = (policy-file $root)
  if $old == null { return "" }
  $"\n($old) is the policy under jj-ci's name: rename it to jj-vet.toml, and its [jj-ci] table to [jj-vet]"
}

export def block-error [file: string]: nothing -> record {
  {
    msg: $"($file) still holds the block that jj-ci, jj-vet's former name, rendered there."
    code: "jj-vet::config::conflict"
    help: $"Its keys collide with jj-vet's. Delete the lines from `($BLOCK_BEGIN)` to `($BLOCK_END)`, then run again."
  }
}

# Every leftover, as { what, where, fix }. Expects to run from the root of the
# jj repository, as the commands that hold a repo record do, unless that
# repository is jj-vet's own and has not been made yet.
export def find [repo: record, hooks_dir: any]: nothing -> list<record> {
  mut found = []

  let old_policy = (policy-file $repo.root)
  if $old_policy != null {
    $found = ($found | append {
      what: "policy under its old name", where: $old_policy,
      fix: "rename it to jj-vet.toml at the repository root, and its [jj-ci] table to [jj-vet]"
    })
  }

  let state = (if $repo.backend == "jj" {
    $repo.jj_root | path join ".jj" "jj-ci"
  } else {
    $repo.git_dir | path join "jj-ci"
  })
  if ($state | path exists) {
    $found = ($found | append { what: "cache and state", where: $state, fix: "delete it" })
  }

  let config = (if (($repo.jj_root | path join ".jj") | path exists) {
    try { jj repo-config-path } catch { null }
  } else { null })
  if $config != null and ($config | path exists) and (open --raw $config | str contains $BLOCK_BEGIN) {
    $found = ($found | append {
      what: "rendered block", where: $config,
      fix: $"delete the lines from `($BLOCK_BEGIN)` to `($BLOCK_END)`"
    })
  }

  if $hooks_dir != null {
    for name in $HOOKS {
      let hook = ($hooks_dir | path join $name)
      if ($hook | path exists) and (open --raw $hook | str contains $HOOK_MARKER) {
        $found = ($found | append {
          what: $"($name) hook", where: $hook, fix: "run `jj-vet install`, which replaces it"
        })
      }
    }
  }

  # jj warns on stderr when the user configuration has no aliases at all.
  let listed = (^$JJ config list --user aliases | complete)
  # A TOML string doubles a Windows path's backslashes.
  let ours = [$ROOT ($ROOT | str replace --all '\' '\\')]
  let aliases = ($listed.stdout | lines | where { |l|
    ($ours | reduce --fold $l { |root, rest| $rest | str replace --all $root "" }) =~ 'jj-ci'
  })
  for a in $aliases {
    $found = ($found | append {
      what: "jj alias", where: ($a | str replace --regex '\s*=.*$' ''),
      fix: "remove it from your jj config; `jj-vet install` prints the new ones"
    })
  }

  $found
}
