# Where the two backends meet: which one a repository gets, and the one thing
# the git side refuses outright.
#
# A colocated repository is the only place the question is interesting, since
# it is the only one where both answers are available.

const HERE = path self "."
use $"($HERE)/harness.nu" *

export def shared-cases []: nothing -> list<record> {
  [
    {
      name: "a colocated repository is driven with jj unless told otherwise"
      run: {|ctx|
        let work = (colocated $ctx)

        let found = (jj-vet $work [doctor])
        assert-ok $found "doctor runs"
        assert-eq (doctor-field $found.out "driven with") "jj" "detection picks jj"
        assert-eq (doctor-field $found.out "colocated") "yes" "and knows it is colocated"

        let forced = (jj-vet $work [doctor --vcs jj])
        assert-eq (doctor-field $forced.out "driven with") "jj" "--vcs jj says the same"
        (assert-absent ($work | path join ".git" "jj-vet")
          "and neither of them built the repository the git path needs")
      }
    }

    {
      name: "--vcs git drives a colocated repository through the git path"
      run: {|ctx|
        let work = (colocated $ctx)

        let doctor = (jj-vet $work [doctor --vcs git])
        assert-ok $doctor "doctor runs with --vcs git"
        assert-eq (doctor-field $doctor.out "driven with") "git" "it reports the git backend"
        (assert-in (slashes ($work | path join ".git" "jj-vet" "shadow"))
          (slashes (doctor-field $doctor.out "jj repository"))
          "and the shadow it keeps inside .git")
        assert-absent ($work | path join ".git" "jj-vet") "which it leaves for a run to make"
        (assert-not-in "Warning:" $doctor.out
          "with no warning from jj about a configuration that has no aliases")

        # --here is the half that cannot be faked: under jj it is the revision
        # @, and under git a commit built out of the working tree.
        let here = (jj-vet $work [vet --here --stage ci --vcs git])
        assert-ok $here "vet --here --vcs git passes"
        assert-in "the working tree" $here.out "and read the working tree, the way git does"

        let native = (jj-vet $work [vet --here --stage ci])
        assert-ok $native "vet --here passes on the jj side too"
        assert-in "in @" $native.out "where the same flag means the revision @"
      }
    }

    {
      name: "JJ_VET_VCS forces the backend too"
      run: {|ctx|
        let work = (colocated $ctx)

        let as_git = (with-env { JJ_VET_VCS: "git" } { jj-vet $work [doctor] })
        assert-eq (doctor-field $as_git.out "driven with") "git" "JJ_VET_VCS=git picks git"

        let as_jj = (with-env { JJ_VET_VCS: "jj" } { jj-vet $work [doctor] })
        assert-eq (doctor-field $as_jj.out "driven with") "jj" "JJ_VET_VCS=jj picks jj"

        let nonsense = (with-env { JJ_VET_VCS: "banana" } { jj-vet $work [vet --stage ci] })
        assert-fails $nonsense "an unknown name is refused"
        assert-in 'Unknown VCS "banana"' $nonsense.out "by name"
      }
    }

    {
      name: "--fix is refused under git"
      run: {|ctx|
        let work = (git-repo ($ctx.dir | path join "repo"))
        policy $work ((header) + (passing-check) + (formatter))
        git-commit $work "feat: policy" { "a.txt": "one\n" }

        let r = (jj-vet $work [vet --fix])
        assert-fails $r "vet --fix exits nonzero"
        assert-in "--fix cannot run in a git repository" $r.out "saying it cannot run here"
        (assert-in "no branch would move and the work would be lost" ($r.out | unwrapped)
          "and why")
        (assert-in "drive this repository with jj" ($r.out | unwrapped)
          "and what to do instead")

        policy $work ((header) + (passing-check))
        git-commit $work "feat: no formatter" {}
        assert-fails (jj-vet $work [vet --fix]) "and with no formatter to run, too"
      }
    }

    {
      name: "a jj older than 0.44 is refused before anything runs"
      skip: {|ctx|
        if (is-windows) {
          "the stand-in jj is a shell script"
        } else if (packaged) {
          "the package runs jj by store path, never from PATH"
        }
      }
      run: {|ctx|
        let bin = ($ctx.dir | path join "old-jj")
        write-files $bin { jj: "#!/bin/sh\necho 'jj 0.43.0'\n" }
        make-executable $bin "jj"

        with-env { PATH: ($env.PATH | prepend $bin) } {
          let r = (jj-vet $ctx.dir [vet])
          assert-fails $r "vet refuses"
          assert-in "needs jj 0.44.0 or later, and this is jj 0.43.0" $r.out "naming both versions"

          cd $ctx.dir
          let hook = ("" | ^$nu.current-exe --no-config-file --stdin (entry) hook pre-push | complete)
          assert-eq $hook.exit_code 1 "and so does the pre-push hook"
          assert-in "needs jj 0.44.0" ($hook.stderr | plain) "for the same reason"
        }
      }
    }
  ]
}

# A colocated repository with a commit either backend can see: made with git,
# because jj exports its bookmarks to git refs but a jj repository with no
# bookmark leaves git with no HEAD at all.
def colocated [ctx: record]: nothing -> string {
  let work = (jj-colocated ($ctx.dir | path join "repo"))
  policy $work ((header) + (passing-check))
  git-commit $work "feat: policy" { "a.txt": "one\n" }
  $work
}
