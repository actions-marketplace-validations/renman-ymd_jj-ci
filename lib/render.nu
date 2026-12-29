use log.nu [info, warn]
use jj.nu
use legacy.nu
use policy.nu [FORMAT_KEYS]
use tools.nu [JJ]

const BEGIN = "# >>> jj-vet managed — generated from jj-vet.toml >>>"
const END = "# <<< jj-vet managed <<<"

export def block [cfg: record]: nothing -> string {
  let aliases = (
    $cfg.filesets
    | columns
    | each { |name| $"fileset-aliases.($name) = (toml-str ($cfg.filesets | get $name))" }
  )
  let tools = (
    $cfg.format
    | columns
    | each { |name|
        let t = ($cfg.format | get $name)
        $FORMAT_KEYS
        | where { |key| ($t | get $key) != null }
        | each { |key| $"fix.tools.($name).($key) = (toml-value ($t | get $key))" }
      }
    | flatten
  )

  ([
    $BEGIN
    $"# source hash: ($cfg.hash) — edit ($cfg.path | path basename), not this file."
    ...$aliases
    ...$tools
    $END
  ] | str join "\n")
}

export def ensure [cfg: record]: nothing -> bool {
  let found = (inspect $cfg)
  if $found.existing == $found.wanted { return false }
  let dest = $found.dest
  let outside = (strip $found.current)

  # The block goes first: a dotted key belongs to whatever [table] header
  # precedes it, so after someone's `[revset-aliases]` these would be read as
  # `revset-aliases.fix.tools.…` — valid TOML, silently the wrong setting.
  let body = (if ($outside | str trim | is-empty) { "" } else { "\n" + ($outside | str trim) + "\n" })
  let next = $found.wanted + "\n" + $body

  if ($dest | path exists) { cp $dest $"($dest).jj-vet.bak" }
  mkdir ($dest | path dirname)
  $next | save --force --raw $dest

  # A config jj cannot parse would break every later command.
  let probe = (^$JJ --ignore-working-copy config list --repo | complete)
  if $probe.exit_code != 0 {
    if ($"($dest).jj-vet.bak" | path exists) { cp $"($dest).jj-vet.bak" $dest } else { rm -f $dest }
    error make --unspanned {
      msg: "jj refused the configuration rendered from jj-vet.toml, so the previous one is back in place."
      code: "jj-vet::config::rejected"
      help: $"jj said: ($probe.stderr | str trim)"
    }
  }

  if $found.existing == null {
    info $"installed jj-vet block in ($dest)"
  } else {
    info $"refreshed jj-vet block in ($dest) \(jj-vet.toml changed)"
  }
  true
}

# What `ensure` would find, writing nothing: "in sync", "absent" or "stale".
# It refuses whatever `ensure` would refuse.
export def status [cfg: record]: nothing -> string {
  let found = (inspect $cfg)
  if $found.existing == $found.wanted {
    "in sync"
  } else if $found.existing == null {
    "absent"
  } else {
    "stale"
  }
}

def inspect [cfg: record]: nothing -> record {
  let wanted = (block $cfg)
  let dest = (jj repo-config-path)
  let current = (if ($dest | path exists) { open --raw $dest } else { "" })
  if ($current | str contains $legacy.BLOCK_BEGIN) {
    error make --unspanned (legacy block-error $dest)
  }

  let existing = (extract $current)
  if $existing == $wanted { return { dest: $dest, current: $current, existing: $existing, wanted: $wanted } }

  # A table header outside our block would collide with the keys we write.
  let colliding = '^\s*\[\s*(fix\.tools|fileset-aliases)'
  if ((strip $current) =~ $"\(?m)($colliding)") {
    error make --unspanned {
      msg: "jj's configuration for this repository declares tables that jj-vet writes."
      code: "jj-vet::config::conflict"
      help: $"Move these declarations into ($cfg.path | path basename), or delete them, then run again."
      inner: [{
        msg: "Declared outside the jj-vet block"
        labels: (line-spans $current $colliding | each { |s| { text: "jj-vet writes this table", span: $s } })
        src: { name: $dest, text: $current }
      }]
    }
  }
  { dest: $dest, current: $current, existing: $existing, wanted: $wanted }
}

export def remove []: nothing -> bool {
  let dest = (jj repo-config-path)
  if not ($dest | path exists) { return false }
  let current = (open --raw $dest)
  if (extract $current) == null { return false }
  cp $dest $"($dest).jj-vet.bak"
  (strip $current | str trim) + "\n" | save --force --raw $dest
  true
}

def extract [text: string]: nothing -> any {
  let start = ($text | str index-of $BEGIN)
  if $start < 0 { return null }
  let end = ($text | str index-of $END)
  if $end < 0 { return null }
  $text | str substring $start..($end + ($END | str length) - 1)
}

def strip [text: string]: nothing -> string {
  let found = (extract $text)
  if $found == null { return $text }
  $text | str replace $found ""
}

# The byte span of each line of `text` that `pattern` matches.
def line-spans [text: string, pattern: string]: nothing -> list<record> {
  $text
  | split row "\n"
  | reduce --fold { offset: 0, spans: [] } { |line, acc|
      let size = ($line | str length --utf-8-bytes)
      let spans = (if ($line =~ $pattern) {
        $acc.spans | append { start: $acc.offset, end: ($acc.offset + $size) }
      } else { $acc.spans })
      { offset: ($acc.offset + $size + 1), spans: $spans }
    }
  | get spans
}

def toml-str [value: string]: nothing -> string {
  let escaped = (
    $value
    | str replace --all "\\" "\\\\"
    | str replace --all '"' '\"'
    | str replace --all "\n" "\\n"
    | str replace --all "\t" "\\t"
  )
  $'"($escaped)"'
}

def toml-value [value: any]: nothing -> string {
  match ($value | describe) {
    "bool" => (if $value { "true" } else { "false" })
    "string" => (toml-str $value)
    _ => $"[($value | each { |v| toml-str $v } | str join ', ')]"
  }
}
