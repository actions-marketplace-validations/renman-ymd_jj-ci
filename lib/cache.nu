# A pass is remembered per check, under that check's identity (policy.nu), so
# that changing one check, or a comment, forgets nothing about the others.

const LAYOUT = "v2"

export def dir [jj_root: string]: nothing -> string {
  $jj_root | path join ".jj" "jj-vet" "cache" $LAYOUT
}

export def hit [cache_dir: string, check: record, commit: string]: nothing -> bool {
  (entry $cache_dir $check $commit) | path exists
}

export def store [cache_dir: string, check: record, commit: string]: nothing -> nothing {
  let f = (entry $cache_dir $check $commit)
  mkdir ($f | path dirname)
  "" | save --force --raw $f
}

# Drops every identity a check no longer has, and every check the policy no
# longer declares.
export def prune [cache_dir: string, checks: list<record>]: nothing -> nothing {
  if not ($cache_dir | path exists) { return }
  let current = ($checks | reduce --fold {} { |c, acc| $acc | upsert (safe $c.name) $c.identity })
  for d in (ls $cache_dir | where type == dir) {
    let keep = ($current | get -o ($d.name | path basename))
    if $keep == null {
      rm -rf $d.name
    } else {
      ls $d.name
      | where type == dir
      | where { |e| ($e.name | path basename) != $keep }
      | each { |e| rm -rf $e.name }
      | ignore
    }
  }
}

def entry [cache_dir: string, check: record, commit: string]: nothing -> string {
  $cache_dir | path join (safe $check.name) $check.identity $commit
}

def safe [name: string]: nothing -> string {
  $name | str replace --all --regex '[^A-Za-z0-9._-]' "_"
}
