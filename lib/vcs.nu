# Which version control system the user drives, and the two roots that follow
# from it.
#
# Under jj the two are one path. Under git they differ: `jj-vet.toml` and
# anything running with `workspace = true` belong to the git working tree,
# while every jj command runs in the repository jj-vet keeps inside .git. Once a
# command holds this record, nothing below it has to know which is which.

use jj.nu
use git.nu

export def detect [override: string = ""]: nothing -> record {
  if (choose $override) == "jj" { jj-repo } else { git-repo }
}

# The same record, for a command that only reports and so must create nothing:
# under git, jj_root is where jj-vet's repository goes, whether or not it is
# there yet.
export def locate [override: string = ""]: nothing -> record {
  if (choose $override) == "jj" { jj-repo } else { git-repo --no-create }
}

# Where jj-vet.toml lives, for the commands that only read it. Deliberately
# stops short of preparing the git-side repository: listing a policy, or
# writing one, should not create anything else.
export def workspace-root [override: string = ""]: nothing -> string {
  if (choose $override) == "jj" { jj root } else { git root }
}

export def backend [override: string = ""]: nothing -> string {
  choose $override
}

# What a command has to do before it can trust what jj reports.
export def sync [repo: record]: nothing -> nothing {
  if $repo.backend == "git" {
    git import $repo.jj_root $repo.root
    git maybe-gc $repo.jj_root $repo.root
  } else {
    jj snapshot
  }
}

# Unpushed work, in both cases. Under jj that leaves out the empty, undescribed
# working copy that `jj new` and every push leave behind, which a description
# check would otherwise refuse.
export def default-revset [repo: record]: nothing -> string {
  if $repo.backend == "jj" { return 'reachable(@, mutable()) ~ (@ & empty() & description(exact:""))' }

  let head = (git head $repo.root)
  if ($head | is-empty) {
    error make --unspanned {
      msg: "This git repository has no commits yet."
      code: "jj-vet::repo::empty"
      help: "jj-vet checks commits, and builds even --here onto HEAD: commit something first."
    }
  }
  "(remote_bookmarks().." + $head + ") ~ root()"
}

# `jj fix` rewrites the commits it formats. Under git the rewritten ones would
# exist only in jj-vet's own repository: no branch would move, the working tree
# would not change, and the next run would format the originals over again.
export def require-fix [repo: record]: nothing -> nothing {
  if $repo.backend == "git" {
    error make --unspanned {
      msg: "--fix cannot run in a git repository."
      code: "jj-vet::repo::unsupported"
      help: ("jj fix would rewrite the commits only in jj-vet's own repository, so no branch would move "
        + "and the work would be lost. Run your formatters yourself, or drive this repository with jj.")
    }
  }
}

# The revision standing for the working copy, which git alone cannot name.
export def here-revset [repo: record]: nothing -> string {
  if $repo.backend == "jj" {
    "@"
  } else {
    git worktree-commit $repo.jj_root $repo.root $repo.git_dir
  }
}

# What the remote is about to receive, per ref git named on the hook's stdin. A
# ref the remote does not have yet carries no `before` to subtract, and neither
# does one whose `before` this repository has never fetched, so in both cases
# everything already published stands in for it.
export def push-revset [targets: table]: nothing -> string {
  let parts = ($targets | each { |t|
    if (git is-zero $t.remote) or ((jj resolve $t.remote) | is-empty) {
      "remote_bookmarks().." + $t.local
    } else {
      $t.remote + ".." + $t.local
    }
  })
  "(" + ($parts | str join " | ") + ") ~ root()"
}

def choose [override: string]: nothing -> string {
  let want = (
    if ($override | is-not-empty) { $override } else { $env | get -o JJ_VET_VCS | default "" }
  )
  if $want not-in ["" "jj" "git"] {
    error make --unspanned {
      msg: $"Unknown VCS ($want | to nuon)."
      code: "jj-vet::args::invalid"
      help: "Use jj or git, with --vcs or JJ_VET_VCS."
    }
  }
  if $want != "" { return $want }

  let found = (try { jj root } catch { null })
  if $found != null and not (inside-git-dir $found) { return "jj" }
  if not (try { git root | ignore; true } catch { false }) {
    error make --unspanned {
      msg: "Not inside a jj or git repository."
      code: "jj-vet::repo::not_found"
      help: "Run this from the repository's root, or from any directory below it."
    }
  }
  "git"
}

def jj-repo []: nothing -> record {
  let root = (jj root)
  { backend: "jj", root: $root, jj_root: $root, git_dir: "" }
}

def git-repo [--no-create]: nothing -> record {
  let root = (git root)
  let git_dir = (git common-dir)
  let shadow = (if $no_create { git shadow-path $git_dir } else { git ensure-shadow $git_dir $root })
  { backend: "git", root: $root, git_dir: $git_dir, jj_root: $shadow }
}

# jj-vet's own repository lives under .git, so standing inside it must not look
# like a jj repository the user asked about.
def inside-git-dir [p: string]: nothing -> bool {
  ".git" in ($p | path split)
}
