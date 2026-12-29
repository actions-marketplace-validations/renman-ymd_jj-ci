#!/usr/bin/env nu

# jj-vet's regression suite: throwaway repositories under a temp directory, one
# per case, driving the real entry point and asserting what comes back out.
#
#   nu --no-config-file tests/run.nu              every case
#   nu --no-config-file tests/run.nu git/tag      the cases whose label matches
#   nu --no-config-file tests/run.nu --list       what there is
#   nu --no-config-file tests/run.nu --verbose    every assertion as it passes
#
# It runs against whichever jj, nu and git are on PATH, and prints all three.
# The supported range is covered by running it again under each, which is what
# the version matrix in .github/workflows/ci.yml does — and what putting
# another jj first does here:
#
#   PATH=/path/to/jj-0.46.0:$PATH nu --no-config-file tests/run.nu
#
# Nothing fetches a toolchain; a release tarball unpacked anywhere is enough.
# Run it from somewhere else, as an absolute path, if that jj is newer than the
# one this repository is driven with: every repository the suite touches is its
# own throwaway, but a newer jj writes an operation log an older one cannot
# read, and the checkout you are standing in is not one of the throwaways.
#
# A case may carry `skip: {|ctx| … }`, returning the reason it cannot run on
# this machine or null. It is evaluated first; a skipped case is reported with
# its reason and counted apart from the passes, and does not fail the run.
#
# The first failing case stops the run and keeps its directory, so that what
# went wrong can be looked at rather than reconstructed.

const HERE = path self "."

use $"($HERE)/harness.nu"
use $"($HERE)/cases-git.nu" [git-backend-cases]
use $"($HERE)/cases-jj.nu" [jj-backend-cases]
use $"($HERE)/cases-shared.nu" [shared-cases]
use $"($HERE)/cases-policy.nu" [policy-cases]
use $"($HERE)/cases-setup.nu" [setup-cases]

def groups []: nothing -> list<record> {
  [
    { name: "git", cases: (git-backend-cases) }
    { name: "jj", cases: (jj-backend-cases) }
    { name: "both", cases: (shared-cases) }
    { name: "policy", cases: (policy-cases) }
    { name: "setup", cases: (setup-cases) }
  ]
}

def main [
  filter?: string # run only the cases whose <group>/<name> contains this
  --list # print the cases and run none of them
  --keep # keep every case directory, not only a failing one
  --verbose # print each assertion as it passes
]: nothing -> nothing {
  let selected = (
    groups
    | each { |g|
        $g | update cases (
          $g.cases | where { |c| $filter == null or (label $g $c | str contains $filter) }
        )
      }
    | where { |g| ($g.cases | is-not-empty) }
  )

  if $list {
    for g in $selected { for c in $g.cases { print (label $g $c) } }
    return
  }

  if ($selected | is-empty) {
    print -e $"(ansi red_bold)no case matches ($filter)(ansi reset)"
    exit 1
  }

  for tool in ["jj" "nu" "git"] {
    if (which $tool | is-empty) {
      print -e $"(ansi red_bold)error:(ansi reset) ($tool) is not on PATH, and every case needs it"
      exit 2
    }
  }

  # An inherited one of these would point a child at a repository the suite did
  # not build. Hidden rather than set: git reads an empty GIT_DIR as a
  # directory named "".
  hide-env --ignore-errors GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR

  let box = (harness sandbox)
  let tools = [
    (^jj --version | str trim)
    $"nu (version | get version)"
    (^git --version | str trim | str replace "git version" "git")
  ]
  print $"(ansi cyan_bold)jj-vet tests(ansi reset) — ($tools | str join ', ')"
  print $"  (ansi dark_gray)· ($box.root)(ansi reset)"

  let outcome = (
    with-env ((harness sandbox-env $box) | merge { JJ_VET_TEST_VERBOSE: (if $verbose { "1" } else { "0" }) }) {
      run-groups $selected $box $keep
    }
  )

  print ""
  if $outcome.failed == null {
    let skipped = (if $outcome.skipped > 0 { $", ($outcome.skipped) skipped" } else { "" })
    print $"(ansi green_bold)ok(ansi reset) — (cases $outcome.passed)($skipped) in (fmt $outcome.seconds)"
    if not $keep { rm -rf $box.root }
    return
  }

  print $"(ansi red_bold)failed(ansi reset) — ($outcome.failed)"
  print $"  (ansi dark_gray)the repository it left behind: ($outcome.dir)(ansi reset)"
  exit 1
}

def run-groups [selected: list<record>, box: record, keep: bool]: nothing -> record {
  let started = (date now)
  mut passed = 0
  mut skipped = 0

  for g in $selected {
    print ""
    print $"(ansi cyan_bold)($g.name)(ansi reset)"

    for item in ($g.cases | enumerate) {
      let c = $item.item
      # Short on purpose: Windows refuses paths over 260 characters, and a git
      # case nests jj-vet's own repository, then jj's 128-character index
      # segment names, under this directory.
      let dir = ($box.work | path join $"($g.name)-($item.index + 1)")
      mkdir $dir
      let at = (date now)
      let ctx = { dir: $dir, name: $c.name }
      let outcome = (try {
        let reason = (if ($c | get -o skip) == null { null } else { do $c.skip $ctx })
        if $reason == null { do $c.run $ctx }
        { failure: null, reason: $reason }
      } catch { |e| { failure: $e, reason: null } })
      let failure = $outcome.failure
      let took = (fmt (((date now) - $at) / 1sec))

      if $outcome.reason != null {
        print $"  (ansi yellow)-(ansi reset) ($c.name | fill -a l -w 52) (ansi yellow)skipped: ($outcome.reason)(ansi reset)"
        if not $keep { rm -rf $dir }
        $skipped = $skipped + 1
        continue
      }

      if $failure == null {
        print $"  (ansi green)✓(ansi reset) ($c.name | fill -a l -w 52) (ansi dark_gray)($took)(ansi reset)"
        if not $keep { rm -rf $dir }
        $passed = $passed + 1
        continue
      }

      print $"  (ansi red)✗(ansi reset) ($c.name | fill -a l -w 52) (ansi dark_gray)($took)(ansi reset)"
      print ""
      print ($failure | get -o msg | default "the case raised an error with no message" | indent)
      return {
        passed: $passed
        skipped: $skipped
        failed: (label $g $c)
        dir: $dir
        seconds: (((date now) - $started) / 1sec)
      }
    }
  }

  { passed: $passed, skipped: $skipped, failed: null, dir: null, seconds: (((date now) - $started) / 1sec) }
}

def label [g: record, c: record]: nothing -> string {
  $"($g.name)/($c.name)"
}

def cases [n: int]: nothing -> string {
  if $n == 1 { "1 case" } else { $"($n) cases" }
}

def fmt [seconds: float]: nothing -> string {
  if $seconds < 10 { $"($seconds | math round --precision 1)s" } else { $"($seconds | math round)s" }
}

def indent []: string -> string {
  $in | lines | each { |l| "    " + $l } | str join "\n"
}
