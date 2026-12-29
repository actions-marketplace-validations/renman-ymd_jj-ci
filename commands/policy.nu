const LIB = path self "../lib"
use $"($LIB)/vcs.nu"
use $"($LIB)/policy.nu"
use $"($LIB)/legacy.nu"

# A file given is read on its own, with no repository needed; otherwise the
# policy of the repository this is run in.
export def invoke [file: any, backend: string]: nothing -> record {
  if $file != null {
    if not ($file | path exists) {
      error make --unspanned {
        msg: $"($file) does not exist."
        code: "jj-vet::io::not_found"
        help: "Give the path of a policy file, or no path to read this repository's jj-vet.toml."
      }
    }
    return (policy read ($file | path expand))
  }

  let root = (vcs workspace-root $backend)
  let found = (policy find $root)
  if $found == null { policy missing $root (legacy policy-hint $root) }
  policy read $found
}
