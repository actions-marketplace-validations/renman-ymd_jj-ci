const LIB = path self "../lib"
use $"($LIB)/log.nu" *
use $"($LIB)/jj.nu"
use $"($LIB)/git.nu"
use $"($LIB)/vcs.nu"
use $"($LIB)/policy.nu"
use $"($LIB)/render.nu"
use $"($LIB)/legacy.nu"
use $"($LIB)/toolchain.nu"
use $"($LIB)/tools.nu" [JJ]
use $"($LIB)/version.nu" [VERSION]

const HOOKS = ["pre-push" "commit-msg"]

export def invoke [
  entry: string
  backend: string
  strict: bool # exit 1 on any problem, not only on a policy that cannot be read
]: nothing -> int {
  title "environment"
  line "jj" (jj version)
  line "nushell" $"nu (version | get version) at ($nu.current-exe)"
  line "jj-vet" $"jj-vet ($VERSION) at ($entry)"
  line "on PATH" (if (which jj-vet | is-not-empty) { "yes" } else { "no — aliases and hooks name nu and mod.nu instead" })

  let repo = (try { vcs locate $backend } catch { null })
  if $repo == null {
    print ""
    warn "not inside a jj or git repository — run this again from one to check its policy"
    return (if $strict { 1 } else { 0 })
  }

  print ""
  title "repository"
  line "root" $repo.root
  line "driven with" $repo.backend

  mut problems = []
  if $repo.backend == "jj" {
    $problems = ($problems ++ (report "alias jj vet" (alias-state "vet")))
    $problems = ($problems ++ (report "alias jj push" (alias-state "push")))
    line "colocated" (
      if (($repo.root | path join ".git") | path exists) { "yes" } else {
        "no — a git-based hook runner (pre-commit, lefthook, hk) cannot run here"
      }
    )
  } else {
    line "jj repository" (
      if (made $repo) { $repo.jj_root } else { $"($repo.jj_root) — not made yet, the first run makes it" }
    )
    line "refs left" (refs-note $repo.root)
    for name in $HOOKS {
      $problems = ($problems ++ (report $"hook ($name)" (hook-state $repo $name)))
    }
  }

  let found = (policy-report $repo)
  $problems = ($problems ++ $found.problems ++ (leftovers $repo))

  if $strict and ($problems | is-not-empty) {
    print ""
    err $"(plural ($problems | length) 'problem'): ($problems | str join ', ')"
    return 1
  }
  $found.code
}

def policy-report [repo: record]: nothing -> record {
  let file = (policy find $repo.root)
  if $file == null {
    line "policy" (
      if $repo.backend == "jj" {
        "none — `jj push` here behaves exactly like `jj git push`"
      } else {
        "none — the hooks let every push and every message through"
      }
    )
    return { code: 0, problems: [] }
  }

  let cfg = (try { policy load $repo.root } catch { |e|
    line "policy" $"($file) — (ansi red)invalid(ansi reset)"
    print ($e | get -o rendered | default $e.msg)
    return { code: 1, problems: ["policy"] }
  })

  line "policy" $file
  line "checks" (
    $cfg.checks
    | group-by { |c| $c.stages | str join "+" }
    | transpose stage items
    | each { |r| $"($r.stage): ($r.items | get name | str join ', ')" }
    | str join "; "
  )
  line "formatters" (
    if ($cfg.format | columns | is-empty) {
      "none"
    } else if $repo.backend == "git" {
      ($cfg.format | columns | str join ", ") + " — declared, but --fix needs jj"
    } else {
      $cfg.format | columns | str join ", "
    }
  )
  line "bootstrap" (
    if $cfg.bootstrap == null { "none" } else { command-text $cfg.bootstrap.command }
  )

  # Only a rendering a run would refuse is a problem: one that is missing or
  # out of date, the next run writes.
  let config = (
    if not (made $repo) { fine "not written yet — the first run writes it" } else {
      cd $repo.jj_root
      try {
        match (render status $cfg) {
          "absent" => (fine "not written yet — the next run writes it")
          "stale" => (fine "out of date — the next run rewrites it")
          _ => (fine "in sync")
        }
      } catch { |e| problem $e.msg }
    }
  )
  let config_problems = (report "repo config" $config)

  let state = ($repo.jj_root | path join ".jj" "jj-vet")
  let tc = (toolchain resolve $cfg $repo.root $state false --read-only)
  line "toolchain" (
    if $tc.kind == "nix" { $"the devShell ($tc.ref)" } else if ($tc.note | is-empty) { "PATH" } else {
      $"PATH — ($tc.note)"
    }
  )
  let missing = ($cfg.checks | each { |c| toolchain missing $c $tc } | flatten | uniq)
  let tools_problems = (report "missing tools" (
    if ($missing | is-empty) { fine "none" } else { problem ($missing | str join ", ") }
  ))
  { code: 0, problems: ($config_problems ++ $tools_problems) }
}

def hook-state [repo: record, name: string]: nothing -> record {
  let path = (git hooks-dir $repo.root $repo.git_dir | path join $name)
  if not ($path | path exists) { return (problem "not installed — run `jj-vet install`") }

  let body = (open --raw $path)
  if not ($body | str contains "jj-vet") { return (problem $"($path) — written by something else") }

  # The hook holds the absolute paths it was installed with, and a nix rebuild
  # moves them. It falls back to PATH, so a stale one still works in a
  # terminal and fails in a GUI client, which is the confusing half. An sh hook
  # spells them nu='…', a Nushell one `let … = r#'…'#`.
  let named = (
    $body
    | lines
    | parse --regex "^\\s*(?:nu=|entry=|let interpreter = r#|let entry = r#)'(?<path>[^']*)'#?$"
    | get path
  )
  # Written with --on-path, it names nothing and runs whatever jj-vet is on PATH.
  if ($named | is-empty) {
    return (if (which jj-vet | is-empty) {
      problem $"($path) — runs jj-vet from PATH, and there is none on it"
    } else {
      fine $"($path) — runs jj-vet from PATH"
    })
  }
  let stale = ($named | where { |p| not ($p | path exists) })
  if ($stale | is-empty) {
    fine $path
  } else {
    problem $"($path) — points at ($stale | str join ', '), which has moved; run `jj-vet install`"
  }
}

def command-text [command: any]: nothing -> string {
  if ($command | describe) == "string" { $command | str trim } else { $command | str join " " }
}

def leftovers [repo: record]: nothing -> list<string> {
  if (made $repo) { cd $repo.jj_root }
  let hooks = (if $repo.backend == "git" { git hooks-dir $repo.root $repo.git_dir } else { null })
  let found = (legacy find $repo $hooks)
  if ($found | is-empty) { return [] }

  print ""
  title "left by jj-ci, jj-vet's former name"
  for f in $found {
    line $f.what $f.where
    info $f.fix
  }
  $found | each { |f| $"jj-ci's ($f.what)" }
}

# Under git, whether a run has made jj-vet's own repository yet. Under jj it is
# the user's, and always there.
def made [repo: record]: nothing -> bool {
  ($repo.jj_root | path join ".jj") | path exists
}

def refs-note [root: string]: nothing -> string {
  $"(git keep-refs $root) under refs/jj/ — jj pins what it imports, and jj-vet tidies them as they build up"
}

# An alias names its program, and nu and mod.nu by absolute path unless it was
# printed with --on-path. Either way, what it names may since have gone, as a
# Nix update or a garbage collection takes it.
def alias-state [name: string]: nothing -> record {
  let r = (^$JJ config list $"aliases.($name)" | complete)
  if $r.exit_code != 0 or ($r.stdout | str trim | is-empty) {
    return (problem "not installed — run `jj-vet install`")
  }
  let value = ($r.stdout | str trim | str replace --regex '^[^=]*=\s*' '')
  let argv = (try { $"v = ($value)" | from toml | get v } catch { [] })
  let program = ($argv | skip until { |a| $a == "--" } | skip 1)
  let gone = (
    $program
    | enumerate
    | where { |a|
        if ($a.item =~ '^(/|[A-Za-z]:[\\/])') {
          not ($a.item | path exists)
        } else {
          $a.index == 0 and (which $a.item | is-empty)
        }
      }
    | get item
  )
  if ($gone | is-empty) {
    fine $value
  } else {
    problem $"($value) — cannot find ($gone | str join ', '); run `jj-vet install`"
  }
}

def fine [text: string]: nothing -> record {
  { text: $text, problem: false }
}

def problem [text: string]: nothing -> record {
  { text: $text, problem: true }
}

# Prints one line of the report, and returns its key when it is a problem.
def report [key: string, state: record]: nothing -> list<string> {
  line $key (if $state.problem { $"(ansi red)($state.text)(ansi reset)" } else { $state.text })
  if $state.problem { [$key] } else { [] }
}

def line [key: string, value: string] {
  print $"  ($key | fill -a l -w 15) ($value)"
}
