# The skeleton starts on the line after its opening delimiter: a nushell raw
# string cannot begin with `#` directly after `r#'`. The leading newline is
# trimmed before the file is written.

const LIB = path self "../lib"
use $"($LIB)/log.nu" *
use $"($LIB)/vcs.nu"

const SKELETON = r#'
# jj-vet policy for this repository.
#
# Checks run when you publish: `jj push` runs the "push" stage over what would
# reach the remote, and `jj vet` runs the same stage on demand, over your
# unpushed work. The GitHub action runs the "ci" stage. A check is just a
# command; jj-vet decides which revisions to run it on and gets out of the way.
#
# Every key: https://renman-ymd.github.io/jj-vet/reference/policy/

[jj-vet]
version = 1

# Named filesets, rendered into jj so that `jj fix`, the checks below, and
# anything you type yourself (`jj diff -r @ SOURCES`) all mean the same thing.
# Prefer root-glob: over glob:, which is relative to the directory you happen
# to be standing in.
[filesets]
SOURCES = 'root-glob:"src/**/*" ~ root-glob:"**/node_modules/**"'

# The copy jj run checks out has no gitignored state: no node_modules, no
# target/, no .venv. It is reused between runs, so this is paid once per
# fingerprint change rather than once per check.
# [bootstrap]
# command = ["make", "deps"]
# fingerprint = ["lockfile"]

# The write half, rendered into jj fix.tools: `jj fix` then formats every
# mutable revision with it.
# [format.myformatter]
# command = ["myformatter", "--stdin", "--path=$path"]
# patterns = ["SOURCES"]

[checks.build]
command = ["make", "build"]
# stages = ["push"]        # push (the gate) | ci (the GitHub action) | your own
# scope = "tip"            # tip: the commit being published | each: every one
# paths = ["SOURCES"]      # skip the check when nothing matching changed…
# pass-files = true        # …and append the matching paths to the command
# requires = ["make"]      # skip when a tool is not on PATH
# skip-if = 'if ($env.CI? | is-not-empty) { exit 1 }'   # skip when this exits 0…
# skip-reason = "runs in CI only"                        # …and say why
# cache = true             # remember that this commit passed this check
# workspace = true         # run in the real working copy, not an isolated one

# A description belongs to one commit, so this runs on every published one.
# [checks.message]
# command = ["my-commit-lint"]
# input = "description"    # the description arrives on stdin, no checkout
'#

export def invoke [force: bool, backend: string]: nothing -> int {
  let root = (vcs workspace-root $backend)
  let dest = ($root | path join "jj-vet.toml")

  if ($dest | path exists) and (not $force) {
    error make --unspanned {
      msg: $"($dest) already exists."
      code: "jj-vet::io::conflict"
      help: "Pass --force to replace it with the commented template."
    }
  }

  ($SKELETON | str trim --left) + "\n" | save --force --raw $dest

  print $"(ansi green)✓(ansi reset) wrote ($dest)"
  if (vcs backend $backend) == "jj" {
    info "edit it, then run `jj vet` to try it, or `jj push` to gate a publish"
  } else {
    info "edit it, then run `jj-vet vet` to try it, and `jj-vet install` to gate `git push`"
  }
  0
}
