#!/usr/bin/env nu

# The documentation site builds without a warning, and every page of it came
# out whole. Hextra's link hook leaves a relative `.md` link it cannot resolve
# as it was written, so one left in the output works on GitHub and is broken on
# the site; scripts/check-links.nu cannot see that. A page with no title in its
# front matter comes out titled after the site alone.

def main []: nothing -> nothing {
  let out = (mktemp --directory --tmpdir jj-vet-site.XXXXXX)
  let built = (do { ^hugo --quiet --panicOnWarning --destination $out } | complete)
  if $built.exit_code != 0 {
    rm -rf $out
    print -e ($built.stdout + $built.stderr | str trim)
    exit 1
  }

  let pages = (glob $"($out)/**/index.html" | where { |f| ($f | path dirname) != $out })
  let problems = ($pages | each { |f| check $f ($f | path relative-to $out) } | flatten)
  rm -rf $out

  if ($problems | is-not-empty) {
    $problems | each { |p| print -e $p } | ignore
    exit 1
  }
  print $"the site builds, ($pages | length) pages, every link resolved"
}

def check [file: string, page: string]: nothing -> list<string> {
  let html = (open --raw $file)
  let unresolved = ($html | parse --regex 'href="(?<href>[^"]*\.md(?:#[^"]*)?)"' | get href | uniq)
  let untitled = ($html | str contains "<title>jj-vet</title>")
  ($unresolved | each { |h| $"($page): ($h) is not a page of the site" })
  | append (if $untitled { [$"($page): no title in its front matter"] } else { [] })
}
