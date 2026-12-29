#!/usr/bin/env nu

# Every example policy loads through jj-vet's own reader, and every command or
# skip-if written as a string parses as Nushell. The examples are the first
# thing anyone copies, and a TOML parser alone accepts a policy jj-vet refuses.

def main []: nothing -> nothing {
  let files = (glob 'examples/*.jj-vet.toml')
  let problems = ($files | each { |f| check $f } | flatten)

  if ($problems | is-not-empty) {
    $problems | each { |p| print -e $p } | ignore
    print -e $"($problems | length) problem\(s) in the examples"
    exit 1
  }
  print $"($files | length) example policies load, and their Nushell parses"
}

def check [file: string]: nothing -> list<string> {
  let name = ($file | path basename)
  let loaded = (do { ^$nu.current-exe --no-config-file mod.nu policy $file --json } | complete)
  if $loaded.exit_code != 0 {
    return [$"($name): jj-vet refuses it: ($loaded.stderr | str trim)"]
  }

  $loaded.stdout
  | from json
  | get checks
  | each { |c|
    [command skip-if]
    | where { |key| ($c | get -o $key | describe) == "string" }
    | each { |key|
      let source = ($c | get $key)
      try { $source | nu-check --debug | ignore; null } catch { |e| $"($name): ($c.name).($key) does not parse: ($e.msg)" }
    }
  }
  | flatten
  | compact
}
