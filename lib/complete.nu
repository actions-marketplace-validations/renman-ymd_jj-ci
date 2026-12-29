# Completers for the stages and checks of the policy nearest the current
# directory. The module's commands use them, and `jj-vet completions` copies
# this file into what it prints, so they read jj-vet.toml directly and need
# neither jj nor the rest of jj-vet.

def nearest-policy []: nothing -> record {
  let parts = ($env.PWD | path split)
  let file = (
    ($parts | length)..1
    | each { |n| $parts | first $n | path join | path join "jj-vet.toml" }
    | where { path exists }
    | get -o 0
  )
  if $file == null { return {} }
  try { open --raw $file | from toml } catch { {} }
}

def declared-checks []: nothing -> table {
  nearest-policy | get -o checks | default {} | transpose name check
  | each { |r| { name: $r.name, stages: ($r.check | get -o stages | default ["push"]), doc: ($r.check | get -o doc | default "") } }
}

export def "nu-complete jj-vet stage" []: nothing -> list<record> {
  let checks = (declared-checks)
  $checks | get stages | flatten | prepend "push" | uniq | each { |stage|
    { value: $stage, description: ($checks | where { |c| $stage in $c.stages } | get name | str join ", ") }
  }
}

# Nushell hands a completer the command line up to the cursor. Names already
# typed before a comma are kept, so that `--only a,b` completes its second name.
export def "nu-complete jj-vet check" [buffer: string]: nothing -> list<record> {
  let given = ($buffer | split row " " | last | split row "," | drop 1)
  let prefix = ($given | each { |name| $name + "," } | str join "")
  declared-checks | where name not-in $given | each { |c|
    { value: ($prefix + $c.name), description: $c.doc }
  }
}
