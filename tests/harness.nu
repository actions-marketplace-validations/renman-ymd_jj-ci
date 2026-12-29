# What every case is built out of: a sandbox that keeps the machine's real
# repositories and configuration out of reach, builders for the two kinds of
# repository under test, and assertions that name themselves.
#
# Nothing here knows what is being asserted. The cases do.

const ENTRY = path self "../mod.nu"

const NAME = "jj-vet tests"
const EMAIL = "tests@jj-vet.invalid"

# --- the sandbox ------------------------------------------------------------

# One directory per run, holding a HOME nothing else writes to, the jj and git
# configuration every child process will read, and a work/ under which each
# case gets a directory of its own.
export def sandbox []: nothing -> record {
  let root = (
    $nu.temp-dir | path expand | path join $"jvt-(random chars --length 6)"
  )
  let home = ($root | path join "home")
  let config = ($root | path join "jj-config.toml")

  mkdir ($home | path join ".config")
  mkdir ($home | path join "AppData" "Roaming")
  mkdir ($home | path join "AppData" "Local")
  mkdir ($root | path join "work")

  # git.colocate is jj 0.45's doing: `jj git init` colocates by default there
  # and did not before, so the shape of a plain `jj git init` has to be asked
  # for rather than assumed. Older jj ignores the key and already behaves this
  # way; jj-repo below asserts the outcome either way.
  ([
    "[user]"
    $'name = "($NAME)"'
    $'email = "($EMAIL)"'
    ""
    "[git]"
    "colocate = false"
  ] | str join "\n") | save --force --raw $config

  ([
    "[user]"
    $"\tname = ($NAME)"
    $"\temail = ($EMAIL)"
    "[init]"
    "\tdefaultBranch = main"
    "[core]"
    "\tautocrlf = false"
  ] | str join "\n") | save --force --raw ($home | path join ".gitconfig")

  { root: $root, home: $home, config: $config, work: ($root | path join "work") }
}

# Every child process in the suite inherits this, so nothing reaches the
# user's own HOME, jj configuration or git configuration.
export def sandbox-env [box: record]: nothing -> record {
  {
    HOME: $box.home
    USERPROFILE: $box.home
    APPDATA: ($box.home | path join "AppData" "Roaming")
    LOCALAPPDATA: ($box.home | path join "AppData" "Local")
    XDG_CONFIG_HOME: ($box.home | path join ".config")
    XDG_CACHE_HOME: ($box.home | path join ".cache")
    XDG_DATA_HOME: ($box.home | path join ".local" "share")
    XDG_STATE_HOME: ($box.home | path join ".local" "state")

    JJ_CONFIG: $box.config
    JJ_USER: $NAME
    JJ_EMAIL: $EMAIL

    GIT_CONFIG_GLOBAL: ($box.home | path join ".gitconfig")
    GIT_CONFIG_NOSYSTEM: "1"
    GIT_AUTHOR_NAME: $NAME
    GIT_AUTHOR_EMAIL: $EMAIL
    GIT_COMMITTER_NAME: $NAME
    GIT_COMMITTER_EMAIL: $EMAIL
    GIT_TERMINAL_PROMPT: "0"

    JJ_VET_VCS: ""
  }
}

# --- running jj-vet ----------------------------------------------------------

# The interpreter running the suite, by absolute path: the same spelling
# `jj-vet install` writes into a hook, so the suite and the hooks exercise one
# entry point.
export def self-cmd []: nothing -> list<string> {
  [$nu.current-exe "--no-config-file" (entry)]
}

# The source tree beside this file, or the packaged copy the flake's checks
# name in JJ_VET_TEST_ENTRY: the same cases, run against what ships.
export def entry []: nothing -> string {
  $env | get -o JJ_VET_TEST_ENTRY | default ($ENTRY | path expand)
}

export def packaged []: nothing -> bool {
  ($env | get -o JJ_VET_TEST_ENTRY) != null
}

export def jj-vet [dir: string, args: list<string>]: nothing -> record {
  cd $dir
  let cmd = (self-cmd)
  let r = (^($cmd | first) ...($cmd | skip 1) ...$args | complete)
  { code: $r.exit_code, out: (($r.stdout + $r.stderr) | plain) }
}

# jj-vet colours its output whether or not anything is watching, so every
# assertion against its text reads the uncoloured form.
export def plain []: string -> string {
  $in | ansi strip
}

# Nushell wraps an error it renders to the terminal's width, or to 80 columns
# with none, so a phrase can straddle two lines, and a message that starts with
# a path breaks wherever that path's length puts it. A continuation line starts
# with the error's gutter, and a break can fall just after a hyphen or a slash.
export def unwrapped []: string -> string {
  $in
  | str replace --all --regex '([-/])\n[ \t]*(?:[|│][ \t]*)?' '$1'
  | str replace --all --regex '\n[ \t]*(?:[|│][ \t]*)?' ' '
}

# --- git ---------------------------------------------------------------------

# Named away from `git` so that nothing in a case file can reach the external
# command by accident, and so that nothing shadows it either.
export def git-run [dir: string, args: list<string>]: nothing -> record {
  let r = (^git -C $dir ...$args | complete)
  { code: $r.exit_code, out: (($r.stdout + $r.stderr) | plain), stdout: ($r.stdout | str trim) }
}

# For the setup steps, where a git command failing means the case never got as
# far as what it meant to test.
export def git-ok [dir: string, args: list<string>]: nothing -> string {
  let r = (git-run $dir $args)
  if $r.code != 0 {
    error make --unspanned { msg: $"setup: git ($args | str join ' ') failed in ($dir):\n($r.out)" }
  }
  $r.stdout
}

export def git-repo [dir: string]: nothing -> string {
  mkdir $dir
  git-ok $dir [init --quiet -b main .]
  $dir
}

export def bare-remote [path: string]: nothing -> string {
  mkdir ($path | path dirname)
  git-ok ($path | path dirname) [init --quiet --bare -b main $path]
  $path
}

# --no-verify throughout: a commit made while building a case is scaffolding,
# and the hooks under test would otherwise judge it.
export def git-commit [dir: string, message: string, files: record = {}]: nothing -> string {
  write-files $dir $files
  git-ok $dir [add --all]
  git-ok $dir [commit --no-verify --quiet --allow-empty -m $message]
  git-ok $dir [rev-parse HEAD]
}

export def write-files [dir: string, files: record]: nothing -> nothing {
  for name in ($files | columns) {
    let target = ($dir | path join $name)
    mkdir ($target | path dirname)
    ($files | get $name) | save --force --raw $target
  }
}

export def is-windows []: nothing -> bool {
  $nu.os-info.name == "windows"
}

# Executable bits are a POSIX idea; Windows decides by extension.
export def make-executable [dir: string, name: string]: nothing -> nothing {
  if not (is-windows) { ^chmod +x ($dir | path join $name) }
}

# git records a symlink as a mode and a target rather than as a file, and what
# a check is handed on the far side of a copy is a different question for a
# symlink than for anything else. jj-vet's own `bin/jj-vet` is one.
export def write-symlink [dir: string, link: string, target: string]: nothing -> nothing {
  let at = ($dir | path join $link)
  mkdir ($at | path dirname)
  if ($at | path exists) { rm --force $at }
  make-symlink $at $target
}

# Nushell has no symlink command. `target` is as `ln -s` takes it: relative to
# the directory holding the link, unless absolute.
export def make-symlink [link: string, target: string]: nothing -> nothing {
  if not (is-windows) {
    ^ln -s $target $link
    return
  }

  let resolved = ($link | path dirname | path join $target)
  let flags = (if ($resolved | path type) == "dir" { ["/D"] } else { [] })
  let r = (
    ^cmd /c mklink ...$flags ($link | str replace --all "/" "\\") ($target | str replace --all "/" "\\")
    | complete
  )
  if $r.exit_code != 0 {
    error make --unspanned { msg: $"mklink failed for ($link):\n(($r.stdout + $r.stderr) | str trim)" }
  }
}

# The reason a symlink cannot be made here, or null when one can. On Windows
# that takes Developer Mode or an administrator; elsewhere it always can.
export def symlink-unsupported [dir: string]: nothing -> any {
  let target = ($dir | path join "symlink-probe-target")
  let link = ($dir | path join "symlink-probe-link")
  mkdir $dir
  "" | save --force --raw $target
  let reason = (try { make-symlink $link "symlink-probe-target"; null } catch { |e| $e.msg })
  rm --force $link $target
  if $reason == null { null } else { $"cannot create symlinks here: ($reason | str trim)" }
}

# What git accepts for `file://`, which on Windows wants a third slash before
# the drive letter and no backslashes.
export def file-url [path: string]: nothing -> string {
  let p = (slashes $path)
  if ($p | str starts-with "/") { $"file://($p)" } else { $"file:///($p)" }
}

# Paths printed by jj, git and jj-vet may use either separator on Windows.
export def slashes [path: string]: nothing -> string {
  $path | str replace --all '\' "/"
}

export def remote-sha [remote: string, ref: string]: nothing -> string {
  let r = (git-run $remote [rev-parse --verify --quiet $ref])
  if $r.code != 0 { "" } else { $r.stdout }
}

# --- jj ----------------------------------------------------------------------

export def jj-run [dir: string, args: list<string>]: nothing -> record {
  cd $dir
  let r = (^jj ...$args | complete)
  { code: $r.exit_code, out: (($r.stdout + $r.stderr) | plain), stdout: ($r.stdout | str trim) }
}

export def jj-ok [dir: string, args: list<string>]: nothing -> string {
  let r = (jj-run $dir $args)
  if $r.code != 0 {
    error make --unspanned { msg: $"setup: jj ($args | str join ' ') failed in ($dir):\n($r.out)" }
  }
  $r.stdout
}

# `jj git init` creates the repository but not the directory above it.
export def jj-repo [dir: string]: nothing -> string {
  mkdir $dir
  jj-ok $dir [git init]
  if (($dir | path join ".git") | path exists) {
    error make --unspanned {
      msg: ("setup: `jj git init` produced a colocated repository, and these cases are about "
        + "the plain one. The sandbox sets git.colocate = false; this jj did not honour it.")
    }
  }
  $dir
}

export def jj-colocated [dir: string]: nothing -> string {
  mkdir $dir
  jj-ok $dir [git init --colocate]
  if not (($dir | path join ".git") | path exists) {
    error make --unspanned { msg: "setup: `jj git init --colocate` left no .git behind" }
  }
  $dir
}

export def commit-of [dir: string, revset: string]: nothing -> string {
  jj-ok $dir [log --no-pager --no-graph --ignore-working-copy -r $revset -T "commit_id"]
}

# Concatenated because `(` opens an interpolation in $"…".
export def bookmark-sha [dir: string, name: string]: nothing -> string {
  commit-of $dir ('bookmarks(exact:"' + $name + '")')
}

export def described [text: string]: nothing -> string {
  'description(substring:"' + $text + '")'
}

# A jj repository whose first commit holds the policy and already has its
# description, which is where a case about the policy itself starts.
export def jj-policy-repo [dir: string, body: string]: nothing -> string {
  let work = (jj-repo $dir)
  policy $work $body
  jj-ok $work [describe -m "feat: policy"]
  $work
}

# --- policies ---------------------------------------------------------------

export def policy [dir: string, body: string]: nothing -> nothing {
  (($body | str trim) + "\n") | save --force --raw ($dir | path join "jj-vet.toml")
}

export def header []: nothing -> string {
  "[jj-vet]\nversion = 1\n"
}

# Appends every description it is handed, so a case can assert exactly which
# revisions were examined. Never cached: a cache hit would record nothing, and
# the absence of a line is what most of these cases are reading.
export def recorder [log: string]: nothing -> string {
  r#'
[checks.record]
command = '''
($in | default "") + "\n" | save --append --raw @LOG@
'''
input = "description"
cache = false
stages = ["push", "ci"]
'#
  | str replace --all "@LOG@" (raw-path $log)
}

# A path as Nushell code for a check's command, which sits in a TOML literal
# string: neither layer touches the backslashes of a Windows path.
def raw-path [path: string]: nothing -> string {
  "r#'" + $path + "'#"
}

export def recorded [log: string]: nothing -> list<string> {
  if not ($log | path exists) { return [] }
  open --raw $log | lines | each { |l| $l | str trim --right --char "\r" } | where { |l| ($l | str trim) != "" }
}

# The same, for a log of file paths.
export def recorded-paths [log: string]: nothing -> list<string> {
  recorded $log | each { |l| slashes $l }
}

# Between the steps of a case: what was recorded up to here was setup, and the
# next step is the one being read.
export def forget [log: string]: nothing -> nothing {
  if ($log | path exists) { rm --force $log }
}

# Keeps one message verbatim, newlines and all, for the case that asks what the
# commit-msg hook handed the check.
export def capture [log: string]: nothing -> string {
  r#'
[checks.capture]
command = '''
$in | default "" | save --force --raw @LOG@
'''
input = "description"
cache = false
stages = ["push"]
'#
  | str replace --all "@LOG@" (raw-path $log)
}

export def captured [log: string]: nothing -> string {
  if not ($log | path exists) { "" } else {
    open --raw $log | str replace --all "\r\n" "\n" | str trim --right --char "\n"
  }
}

# A conventional-commits subject, near enough for a test. An empty message
# fails rather than never running.
export def subject-gate []: nothing -> string {
  r#'
[checks.subject]
command = '''
let subject = ($in | default "" | lines | get -o 0 | default "")
if not ($subject =~ "^feat: .") { exit 1 }
'''
input = "description"
cache = false
stages = ["push"]
'#
}

export def passing-check []: nothing -> string {
  r#'
[checks.fine]
command = "true"
cache = false
stages = ["push", "ci"]
'#
}

export def failing-check []: nothing -> string {
  r#'
[checks.broken]
command = "exit 1"
cache = false
stages = ["push", "ci"]
'#
}

# Leaves one line per run, and reads nothing: an ordinary check over files, so
# it goes through the isolated copy and the cache the way a real one does.
# `extra` is whatever keys the case is about.
export def counter [name: string, log: string, extra: string = ""]: nothing -> string {
  r#'
[checks.@NAME@]
command = '''
"ran\n" | save --append --raw @LOG@
'''
stages = ["push", "ci"]
@EXTRA@
'#
  | str replace --all "@NAME@" $name
  | str replace --all "@LOG@" (raw-path $log)
  | str replace --all "@EXTRA@" $extra
}

export def runs [log: string]: nothing -> int {
  recorded $log | length
}

# Enough of a [format.*] section for the commands that only ask whether one is
# declared. Nothing here ever runs it: `jj fix` replaces a file with what the
# tool writes, and a tool that writes nothing empties it.
export def formatter []: nothing -> string {
  r#'
[format.tidy]
command = ["tidy"]
patterns = ["glob:'**/*.txt'"]
'#
}

# Lists the files of the copy it runs in. An isolated check that globs for its
# inputs passes on an empty tree without examining anything, so what this
# records is the difference between a gate and the appearance of one.
export def tree-check [log: string]: nothing -> string {
  r#'
[checks.tree]
command = '''
let found = (
  glob **/*.txt
  | each { |p| $p | path relative-to $env.PWD | path split | str join "/" }
  | sort
)
($found | each { |p| $p + "\n" } | str join) | save --append --raw @LOG@
'''
pass-files = false
cache = false
stages = ["push"]
'#
  | str replace --all "@LOG@" (raw-path $log)
}

# Counts its inputs before using them, which is the difference between a gate
# and the appearance of one: handed an empty tree, a check that globs for its
# inputs finds nothing, does nothing and exits 0.
export def inputs-check []: nothing -> string {
  r#'
[checks.inputs]
command = '''
if (glob **/*.txt | length) == 0 { exit 1 }
'''
pass-files = false
cache = false
stages = ["push"]
'#
}

# Names its inputs instead of globbing for them, including a symlink that has
# to arrive as a symlink and still be executable.
export def concrete-check []: nothing -> string {
  r#'
[checks.concrete]
command = '''
if ("tool.sh" | path type) != "file" { exit 1 }
if ("bin/tool" | path type) != "symlink" { exit 1 }
if $nu.os-info.name != "windows" {
  for f in ["tool.sh" ("bin/tool" | path expand)] {
    if not ((ls --long $f | get 0.mode) | str contains "x") { exit 1 }
  }
}
'''
pass-files = false
cache = false
stages = ["push"]
'#
}

# Records where it ran. With workspace = true that has to be the real working
# tree, which under git is a git repository with an index — the whole reason a
# hook runner can be driven from there.
export def workspace-check [log: string]: nothing -> string {
  r#'
[checks.inside]
command = '''
let top = (^git rev-parse --show-toplevel)
$top + "\n" | save --append --raw @LOG@
'''
workspace = true
pass-files = false
cache = false
stages = ["push"]
'#
  | str replace --all "@LOG@" (raw-path $log)
}

# Records the file list it was handed, one per line, so a case can assert what
# a fileset matched.
export def files-check [log: string, fileset: string]: nothing -> string {
  r#'
[filesets]
WATCHED = '@FILESET@'

[checks.files]
command = '''
$files | each { |f| $f + "\n" } | str join | save --append --raw @LOG@
'''
paths = ["WATCHED"]
cache = false
stages = ["ci"]
'#
  | str replace --all "@LOG@" (raw-path $log)
  | str replace --all "@FILESET@" $fileset
}

# --- the hooks on disk ------------------------------------------------------

export def hook-path [work: string, name: string]: nothing -> string {
  $work | path join ".git" "hooks" $name
}

export def hook-is-nu [hook: string]: nothing -> bool {
  (open --raw $hook | lines | first) == "#!/usr/bin/nu"
}

# Runs a hook the way git would on this platform: a Nushell hook by nu, which
# is all Git for Windows does with its `#!/usr/bin/nu` line, and any other by
# sh. `--bare-path` leaves nothing on PATH for the hook to fall back to.
export def run-hook [
  dir: string
  hook: string
  args: list<string>
  --stdin: string = ""
  --bare-path
]: nothing -> record {
  cd $dir
  let run = {
    let r = (if (hook-is-nu $hook) {
      $stdin | ^$nu.current-exe $hook ...$args | complete
    } else {
      $stdin | ^/bin/sh $hook ...$args | complete
    })
    { code: $r.exit_code, out: (($r.stdout + $r.stderr) | plain) }
  }
  if $bare_path {
    with-env { PATH: [($nu.temp-dir | path join "jj-vet-tests-no-such-dir")] } $run
  } else {
    do $run
  }
}

# What a Nix update does to a hook: the interpreter it was installed with is no
# longer where it was. Raises if there is no such line to break, so that a
# change to the hook's shape fails here rather than passing vacuously.
export def stale-interpreter [hook: string]: nothing -> nothing {
  strand-hook $hook "interpreter" "nu"
}

# The same for the jj-vet the hook was installed with. A Nushell hook falls
# back to the nu running it, so this is the only way to leave one with nothing.
export def stale-entry [hook: string]: nothing -> nothing {
  strand-hook $hook "entry" "entry"
}

# `sh_name` is the variable a POSIX hook assigns, `nu_name` the one a Nushell
# hook binds with a raw string.
def strand-hook [hook: string, nu_name: string, sh_name: string]: nothing -> nothing {
  let lines = (open --raw $hook | lines)
  let sh_prefix = $"($sh_name)='"
  let nu_prefix = $"let ($nu_name) = r#'"
  let gone = (if $nu_name == "interpreter" { "/nonexistent/bin/nu" } else { "/nonexistent/mod.nu" })
  let broken = (
    $lines | each { |l|
      if ($l | str starts-with $sh_prefix) {
        $"($sh_prefix)($gone)'"
      } else if ($l | str trim | str starts-with $nu_prefix) {
        $"  ($nu_prefix)($gone)'#"
      } else {
        $l
      }
    }
  )
  if $broken == $lines {
    error make --unspanned {
      msg: $"setup: found no ($nu_name) line to break in ($hook):\n($lines | str join (char newline))"
    }
  }
  ($broken | str join "\n") + "\n" | save --force --raw $hook
}

# --- reading what jj-vet reported --------------------------------------------

# `jj-vet doctor` lays its report out as a padded key and a value. Read by key
# rather than matched as text, so the padding is free to change.
export def doctor-field [out: string, key: string]: nothing -> string {
  $out
  | lines
  | each { |l| $l | str trim }
  | where { |l| $l | str starts-with ($key + " ") }
  | get -o 0
  | default ""
  | str replace $key ""
  | str trim
}

# The line jj-vet printed about one check: a change id, the check's name, a mark
# and how long it took. Empty when the check never reported at all.
export def verdict-of [out: string, check: string]: nothing -> string {
  $out
  | lines
  | each { |l| $l | str trim }
  | where { |l| ($l | split row --regex '\s+' | get -o 1) == $check }
  | get -o 0
  | default ""
}

# --- assertions -------------------------------------------------------------

export def assert [ok: bool, what: string]: nothing -> nothing {
  if $ok { noted $what } else { broke $what "" }
}

export def assert-eq [actual: any, expected: any, what: string]: nothing -> nothing {
  if $actual == $expected {
    noted $what
  } else {
    broke $what $"expected: ($expected | to nuon)\n  actual:   ($actual | to nuon)"
  }
}

export def assert-in [needle: string, haystack: string, what: string]: nothing -> nothing {
  if ($haystack | str contains $needle) {
    noted $what
  } else {
    broke $what $"expected to find: ($needle)\nin:\n($haystack | indent)"
  }
}

export def assert-not-in [needle: string, haystack: string, what: string]: nothing -> nothing {
  if not ($haystack | str contains $needle) {
    noted $what
  } else {
    broke $what $"expected not to find: ($needle)\nin:\n($haystack | indent)"
  }
}

export def assert-ok [r: record, what: string]: nothing -> nothing {
  if $r.code == 0 { noted $what } else { broke $what $"exit ($r.code):\n($r.out | indent)" }
}

export def assert-fails [r: record, what: string]: nothing -> nothing {
  if $r.code != 0 { noted $what } else { broke $what $"expected a nonzero exit, got 0:\n($r.out | indent)" }
}

export def assert-exists [p: string, what: string]: nothing -> nothing {
  assert ($p | path exists) $what
}

export def assert-absent [p: string, what: string]: nothing -> nothing {
  assert (not ($p | path exists)) $what
}

def noted [what: string]: nothing -> nothing {
  if ($env | get -o JJ_VET_TEST_VERBOSE) == "1" {
    print $"      (ansi dark_gray)· ($what)(ansi reset)"
  }
}

def broke [what: string, detail: string] {
  error make --unspanned {
    msg: ($what + (if ($detail | is-empty) { "" } else { "\n" + $detail }))
  }
}

def indent []: string -> string {
  $in | lines | each { |l| "  " + $l } | str join "\n"
}
