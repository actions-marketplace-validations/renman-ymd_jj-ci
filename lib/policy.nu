# The one module that knows the shape of jj-vet.toml: where it lives, which
# keys it accepts, what each defaults to, and what a key implies for the others.
# Everything else reads the normalised record `read` returns.

use log.nu [warn]
use version.nu [VERSION]

export const FILE = "jj-vet.toml"
export const FORMAT_KEYS = [command patterns enabled line-range-arg run-tool-if-zero-line-ranges]

const TOP_KEYS = [jj-vet filesets bootstrap format checks]
const META_KEYS = [version toolchain]
const CHECK_KEYS = [
  command stages scope input paths pass-files requires skip-if skip-reason enabled cache doc
  workspace
]

export def find [root: string]: nothing -> any {
  let file = ($root | path join $FILE)
  if ($file | path exists) { $file } else { null }
}

export def load [root: string]: nothing -> record {
  let file = (find $root)
  if $file == null { missing $root "" }
  read $file
}

# `hint` is what to add when the policy may be there under its former name.
export def missing [root: string, hint: string] {
  error make --unspanned {
    msg: $"No ($FILE) in ($root)."
    code: "jj-vet::policy::not_found"
    help: (if ($hint | is-empty) { "Run `jj-vet init` to create one." } else { ($hint | str trim) + "." })
  }
}

# A policy file anywhere, with no repository around it.
export def read [file: string]: nothing -> record {
  let raw = (open --raw $file)
  let src = { file: $file, text: $raw }
  let doc = (try { $raw | from toml } catch { |e| syntax-error $src $e })

  reject-unknown ($doc | columns) $TOP_KEYS $src ""

  let meta = ($doc | get -o jj-vet | default {})
  reject-unknown ($meta | columns) $META_KEYS $src "jj-vet"
  let version = ($meta | get -o version | default 1)
  if $version > 1 {
    warn $"($file) declares version ($version); this jj-vet understands 1"
  }
  let toolchain = ($meta | get -o toolchain)
  if $toolchain != null and (($toolchain | describe) != "string" or ($toolchain | str trim | is-empty)) {
    refuse $src {
      msg: "[jj-vet] toolchain is not a flake reference."
      code: "jj-vet::policy::invalid"
      help: "Name the devShell the checks run in, such as \"./nix#ci\"."
    } "jj-vet" ["toolchain"] "expected a flake reference"
  }

  let filesets = ($doc | get -o filesets | default {})
  let bootstrap = (normalize-bootstrap ($doc | get -o bootstrap) $src)
  {
    path: $file
    hash: ($raw | hash sha256 | str substring 0..15)
    version: $version
    toolchain: $toolchain
    filesets: $filesets
    bootstrap: $bootstrap
    format: (normalize-format ($doc | get -o format | default {}) $src)
    checks: (
      normalize-checks ($doc | get -o checks | default {}) $src
      | each { |c| $c | insert identity (identity $c $filesets $bootstrap) }
    )
  }
}

# Whether a command runs under the nu running jj-vet.
export def runs-nu [command: any]: nothing -> bool {
  if ($command | describe) == "string" { return true }
  $command | first | str ends-with ".nu"
}

# What a cached pass depends on, apart from the commit: whatever would change
# the verdict if it changed. `doc`, `stages`, `enabled`, `requires` and the skip
# rules decide whether a check runs, never what it finds, so they are left out,
# and so is every fileset the check does not name.
def identity [c: record, filesets: record, bootstrap: any]: nothing -> string {
  {
    command: $c.command
    scope: $c.scope
    input: $c.input
    workspace: $c.workspace
    paths: $c.paths
    pass-files: $c.pass-files
    filesets: (referenced $c.paths $filesets)
    bootstrap: (if $c.workspace { null } else { $bootstrap })
    jj-vet: $VERSION
    nushell: (if (runs-nu $c.command) { version | get version } else { null })
  }
  | to json --raw
  | hash sha256
  | str substring 0..15
}

# The aliases some fileset expressions name, and those they name in turn.
# Matched by word, which can only include too many, never too few.
def referenced [paths: list<string>, filesets: record]: nothing -> record {
  mut found = {}
  mut todo = $paths
  while ($todo | is-not-empty) {
    let text = ($todo | str join " ")
    $todo = []
    for name in ($filesets | columns) {
      if ($name not-in $found) and ($text =~ ('\b' + $name + '\b')) {
        let body = ($filesets | get $name)
        $found = ($found | insert $name $body)
        $todo = ($todo | append $body)
      }
    }
  }
  $found
}

def normalize-bootstrap [table: any, src: record]: nothing -> any {
  if $table == null { return null }
  reject-unknown ($table | columns) [command fingerprint] $src "bootstrap"
  {
    command: (expect-command ($table | get -o command) $src "bootstrap" "command")
    fingerprint: ($table | get -o fingerprint | default [])
  }
}

# Every key of FORMAT_KEYS is present, null where the policy leaves it out, so
# that rendering it into jj's config needs no list of its own.
def normalize-format [table: record, src: record]: nothing -> record {
  $table
  | columns
  | reduce --fold {} { |name, acc|
      let tool = ($table | get $name)
      reject-unknown ($tool | columns) $FORMAT_KEYS $src $"format.($name)"
      let patterns = ($tool | get -o patterns | default [])
      if ($patterns | is-empty) {
        refuse $src {
          msg: $"[format.($name)] has no patterns, so jj fix would never run it."
          code: "jj-vet::policy::invalid"
          help: "List the filesets it formats, such as patterns = [\"PYTHON\"]."
        } $"format.($name)" [] "no patterns"
      }
      $acc | insert $name {
        command: (expect-command ($tool | get -o command) $src $"format.($name)" "command" --list-only)
        patterns: $patterns
        enabled: ($tool | get -o enabled | default true)
        line-range-arg: ($tool | get -o line-range-arg)
        run-tool-if-zero-line-ranges: ($tool | get -o run-tool-if-zero-line-ranges)
      }
    }
}

def normalize-checks [table: record, src: record]: nothing -> table {
  # reduce, not each: an error raised inside `each` reaches the caller as
  # "Eval block failed with pipeline input", with the reason buried under it.
  $table
  | columns
  | reduce --fold [] { |name, acc|
      let c = ($table | get $name)
      reject-unknown ($c | columns) $CHECK_KEYS $src $"checks.($name)"

      let input = ($c | get -o input | default "files")
      if $input not-in ["files" "description"] {
        refuse $src {
          msg: $"[checks.($name)] input is ($input | to nuon), which jj-vet does not know."
          code: "jj-vet::policy::invalid"
          help: "Use \"files\", the default, or \"description\"."
        } $"checks.($name)" ["input"] "neither files nor description"
      }

      # A description belongs to one commit, so the tip alone is not enough.
      let scope = ($c | get -o scope | default (if $input == "description" { "each" } else { "tip" }))
      if $scope not-in ["tip" "each"] {
        refuse $src {
          msg: $"[checks.($name)] scope is ($scope | to nuon), which jj-vet does not know."
          code: "jj-vet::policy::invalid"
          help: "Use \"tip\", to run once on the newest commit, or \"each\", to run on every commit."
        } $"checks.($name)" ["scope"] "neither tip nor each"
      }

      let skip_if = ($c | get -o skip-if)
      $acc | append {
        name: $name
        command: (expect-command ($c | get -o command) $src $"checks.($name)" "command")
        stages: ($c | get -o stages | default ["push"])
        scope: $scope
        input: $input
        # Reading a description needs no checkout.
        workspace: ($c | get -o workspace | default ($input == "description"))
        paths: ($c | get -o paths | default [])
        pass-files: ($c | get -o pass-files | default true)
        requires: ($c | get -o requires | default [])
        skip-if: (if ($skip_if | is-empty) { null } else {
          expect-command $skip_if $src $"checks.($name)" "skip-if"
        })
        skip-reason: ($c | get -o skip-reason | default "skip-if matched")
        enabled: ($c | get -o enabled | default true)
        cache: ($c | get -o cache | default true)
        doc: ($c | get -o doc | default "")
      }
    }
}

# A string is Nushell code; a list is a program and its arguments. A formatter
# is jj's own `fix.tools` entry, which jj runs itself, so it stays a list.
def expect-command [
  value: any
  src: record
  table: string
  key: string # command, or skip-if
  --list-only
]: nothing -> any {
  let help = (if $list_only {
    "Give a program and its arguments as a list, such as [\"prettier\", \"--stdin-filepath=$path\"]."
  } else {
    "Give Nushell code as a string, or a program and its arguments as a list."
  })
  if $value == null {
    refuse $src {
      msg: $"[($table)] has no ($key)."
      code: "jj-vet::policy::invalid"
      help: $help
    } $table [] $"no ($key)"
  }
  let kind = ($value | describe)
  let empty = {
    msg: $"[($table)] ($key) is empty."
    code: "jj-vet::policy::invalid"
    help: $help
  }
  if $kind == "string" and not $list_only {
    if ($value | str trim | is-empty) { refuse $src $empty $table [$key] "empty" }
    return $value
  }
  if not ($kind | str starts-with "list") {
    refuse $src {
      msg: $"[($table)] ($key) is (if $list_only { 'not a list' } else { 'neither a string nor a list' })."
      code: "jj-vet::policy::invalid"
      help: $help
    } $table [$key] $"found ($kind | split row '<' | first)"
  }
  if ($value | is-empty) { refuse $src $empty $table [$key] "empty" }
  $value | each { |a| $a | into string }
}

def reject-unknown [got: list<string>, known: list<string>, src: record, table: string]: nothing -> nothing {
  let unknown = ($got | where { |k| $k not-in $known })
  if ($unknown | is-empty) { return }
  let where = (if $table == "" { "The top level" } else { $"[($table)]" })
  let keys = (if ($unknown | length) == 1 { "a key" } else { "keys" })
  refuse $src {
    msg: $"($where) of ($src.file | path basename) has ($keys) jj-vet does not know: ($unknown | str join ', ')."
    code: "jj-vet::policy::unknown_key"
    help: $"Known keys: ($known | str join ', ')."
  } $table $unknown "unknown key"
}

# Raise `error`, pointing into the policy at each of `keys` in `table`, or at
# the table's header when no key is given. What cannot be found is left out.
def refuse [
  src: record
  error: record
  table: string # "" for the top level
  keys: list<string>
  label: string
] {
  let spans = (
    if ($keys | is-empty) { [(locate $src.text $table null)] } else {
      $keys | each { |k| locate $src.text $table $k }
    }
    | compact
  )
  let inner = (if ($spans | is-empty) { [] } else {
    [{
      msg: (if $table == "" { "At the top level" } else { $"In [($table)]" })
      labels: ($spans | each { |s| { text: $label, span: $s } })
      src: { name: $src.file, text: $src.text }
    }]
  })
  error make --unspanned ($error | insert inner $inner)
}

# The byte span of the line declaring `key` in `table`, or of the table's
# header when `key` is null. Only `[table]` headers and `key = …` lines are
# recognised: a dotted key or an inline table is not found, and nothing is.
def locate [text: string, table: string, key: any]: nothing -> any {
  mut offset = 0
  mut current = ""
  mut quote = ""
  for line in ($text | split row "\n") {
    let size = ($line | str length --utf-8-bytes)
    let body = ($line | str trim --left)
    let start = ($offset + $size - ($body | str length --utf-8-bytes))
    let span = { start: $start, end: ($offset + ($line | str trim --right | str length --utf-8-bytes)) }

    if $quote != "" {
      # Inside a multi-line string, a line that looks like a header is code.
      if ($line | str contains $quote) { $quote = "" }
    } else if ($body | str starts-with "[") {
      let header = ($body | parse --regex '^\[\s*([^\[\]]+?)\s*\]' | get -o 0.capture0)
      if $header != null {
        $current = ($header | split row "." | each { |p| $p | str trim | str trim --char '"' | str trim --char "'" } | str join ".")
        if $key == null and $current == $table { return $span }
        # A key whose value is a table: `[nonsense]` at the top level.
        let path = (if $table == "" { $key } else { $"($table).($key)" })
        if $key != null and ($current == $path or ($current | str starts-with $"($path).")) { return $span }
      }
    } else {
      let name = ($body | parse --regex '^(["'']?)([A-Za-z0-9_-]+)\1\s*=' | get -o 0.capture1)
      if $key != null and $current == $table and $name == $key { return $span }
      for q in ["'''" '"""'] {
        if (($line | split row $q | length) mod 2) == 0 { $quote = $q }
      }
    }
    $offset += $size + 1
  }
  null
}

# `from toml` puts the position and the reason in its help, after a drawing of
# the line; both are taken back out so that the error points at the line in
# the file itself. Help worded otherwise is shown as it is.
def syntax-error [src: record, e: record] {
  let help = ($e | get -o details.help | default "" | str trim)
  let at = ($help | parse --regex 'line (\d+), column (\d+)' | get -o 0)
  let msg = $"($src.file | path basename) is not valid TOML."
  if $at == null {
    error make --unspanned { msg: $msg, code: "jj-vet::policy::syntax", help: $help }
  }

  let lines = ($help | lines)
  let drawn = ($lines | enumerate | where { |l| $l.item =~ '^\s*\d*\s*\|' } | get index)
  let reason = (
    $lines | skip (if ($drawn | is-empty) { 1 } else { ($drawn | last) + 1 })
    | str trim | where { |l| $l != "" } | str join " "
  )
  let before = ($src.text | split row "\n" | first (($at.capture0 | into int) - 1))
  let size = ($src.text | str length --utf-8-bytes)
  let start = (
    ($before | reduce --fold 0 { |l, total| $total + ($l | str length --utf-8-bytes) + 1 })
    + ($at.capture1 | into int) - 1
    | [$in ($size - 1)] | math min | [$in 0] | math max
  )
  error make --unspanned {
    msg: $msg
    code: "jj-vet::policy::syntax"
    inner: [{
      msg: (if $reason == "" { "Here" } else { $reason | str capitalize })
      labels: [{ text: "here", span: { start: $start, end: ($start + 1) } }]
      src: { name: $src.file, text: $src.text }
    }]
  }
}
