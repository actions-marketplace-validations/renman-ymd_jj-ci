# The jj backend, which the git one was added beside: a plain jj repository,
# not colocated, gated by `jj push`.

const HERE = path self "."
use $"($HERE)/harness.nu" *

export def jj-backend-cases []: nothing -> list<record> {
  [
    {
      name: "a jj repository is driven with jj"
      run: {|ctx|
        let work = (jj-repo ($ctx.dir | path join "repo"))
        policy $work ((header) + (passing-check))
        jj-ok $work [describe -m "feat: policy"]

        let doctor = (jj-vet $work [doctor])
        assert-ok $doctor "doctor runs"
        assert-eq (doctor-field $doctor.out "driven with") "jj" "it reports the jj backend"
        (assert-eq (slashes (doctor-field $doctor.out "root")) (slashes $work)
          "and the repository it found")
        (assert-not-in "jj repository" $doctor.out
          "there is no second repository to report, as there would be under git")
        (assert-not-in "Warning:" $doctor.out
          "and jj's warning about a configuration with no aliases does not leak through")
      }
    }

    {
      name: "vet runs over the unpushed commits"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let work = (jj-repo ($ctx.dir | path join "repo"))
        policy $work ((header) + (recorder $log))
        jj-ok $work [describe -m "feat: policy"]
        jj-ok $work [new -m "feat: second"]
        write-files $work { "a.txt": "one\n" }

        let r = (jj-vet $work [vet])
        assert-ok $r "jj vet passes"
        assert-in "reachable(@, mutable())" $r.out "over the default revset"
        (assert-eq (recorded $log) ["feat: policy" "feat: second"]
          "which is every commit not yet published, oldest first")
      }
    }

    {
      name: "vet leaves out a working copy that is still empty and undescribed"
      run: {|ctx|
        let work = (jj-policy-repo ($ctx.dir | path join "repo") ((header) + (subject-gate)))
        jj-ok $work [new]

        assert-ok (jj-vet $work [vet]) "jj vet passes over the commit jj new left behind"

        write-files $work { "a.txt": "one\n" }
        assert-fails (jj-vet $work [vet]) "and checks it once it changes a file"
      }
    }

    {
      name: "vet --here checks the working copy alone"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let work = (jj-repo ($ctx.dir | path join "repo"))
        policy $work ((header) + (recorder $log))
        jj-ok $work [describe -m "feat: policy"]
        jj-ok $work [new -m "feat: second"]
        write-files $work { "a.txt": "one\n" }
        forget $log

        let r = (jj-vet $work [vet --here])
        assert-ok $r "vet --here passes"
        assert-eq (recorded $log) ["feat: second"] "only @ was checked"
      }
    }

    {
      name: "push runs the gate and publishes"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (tracked $ctx ((header) + (recorder $log)))
        jj-ok $r.work [new main -m "feat: new work"]
        write-files $r.work { "a.txt": "one\n" }
        forget $log

        let push = (jj-vet $r.work [push])
        assert-ok $push "jj push passes"
        assert-eq (recorded $log) ["feat: new work"] "it checked exactly the range it published"
        (assert-eq (remote-sha $r.remote "refs/heads/main") (bookmark-sha $r.work "main")
          "the remote moved to the pushed commit")
      }
    }

    {
      name: "a failing check stops the push"
      run: {|ctx|
        let r = (tracked $ctx ((header) + (failing-check)))
        jj-ok $r.work [new main -m "feat: work that will not land"]
        write-files $r.work { "a.txt": "one\n" }
        let before = (remote-sha $r.remote "refs/heads/main")

        let push = (jj-vet $r.work [push])
        assert-fails $push "jj push exits nonzero"
        assert-eq (remote-sha $r.remote "refs/heads/main") $before "nothing new reached the remote"
      }
    }

    {
      name: "push tugs the bookmark onto the last described commit"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (tracked $ctx ((header) + (recorder $log)))
        jj-ok $r.work [new main -m "feat: new work"]
        write-files $r.work { "a.txt": "one\n" }
        # Two of them, so that @- is undescribed as well: the commit a plain
        # tug would park the bookmark on, and jj git push would then refuse.
        jj-ok $r.work [new]
        jj-ok $r.work [new]
        let work_commit = (commit-of $r.work (described "feat: new work"))
        forget $log

        let push = (jj-vet $r.work [push])
        assert-ok $push "jj push passes"
        (assert-eq (bookmark-sha $r.work "main") $work_commit
          "main sits on the described commit, not on the empty ones above it")
        assert-eq (remote-sha $r.remote "refs/heads/main") $work_commit "and that is what was published"
        assert-eq (recorded $log) ["feat: new work"] "after being checked"
      }
    }

    {
      name: "--no-tug leaves the bookmark where it is"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (tracked $ctx ((header) + (recorder $log)))
        let before = (bookmark-sha $r.work "main")
        jj-ok $r.work [new main -m "feat: new work"]
        write-files $r.work { "a.txt": "one\n" }
        forget $log

        jj-vet $r.work [push --no-tug]
        assert-eq (bookmark-sha $r.work "main") $before "main did not move"
        assert-eq (remote-sha $r.remote "refs/heads/main") $before "so nothing was published"
        assert-eq (recorded $log) [] "and nothing was checked"

        let push = (jj-vet $r.work [push])
        assert-ok $push "the same push without the flag passes"
        (assert-eq (remote-sha $r.remote "refs/heads/main")
          (commit-of $r.work (described "feat: new work"))
          "and publishes the work, so the flag was what held it back")
      }
    }

    {
      name: "--no-verify publishes without running a check"
      run: {|ctx|
        let r = (tracked $ctx ((header) + (failing-check)))
        jj-ok $r.work [new main -m "feat: work that would not pass"]
        write-files $r.work { "a.txt": "one\n" }

        let push = (jj-vet $r.work [push --no-verify])
        assert-ok $push "jj push --no-verify passes over a failing check"
        assert-in "checks skipped (--no-verify)" $push.out "saying that it skipped them"
        assert-eq (verdict-of $push.out "broken") "" "the check never reported"
        (assert-eq (remote-sha $r.remote "refs/heads/main") (bookmark-sha $r.work "main")
          "and the work is on the remote")
      }
    }

    {
      name: "--dry-run asks jj and changes nothing"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (tracked $ctx ((header) + (recorder $log)))
        let before = (bookmark-sha $r.work "main")
        jj-ok $r.work [new main -m "feat: new work"]
        write-files $r.work { "a.txt": "one\n" }
        forget $log

        let push = (jj-vet $r.work [push --dry-run])
        assert-ok $push "jj push --dry-run passes"
        assert-eq (recorded $log) [] "no check ran"
        assert-eq (bookmark-sha $r.work "main") $before "the bookmark was not tugged"
        assert-eq (remote-sha $r.remote "refs/heads/main") $before "and nothing was published"
      }
    }

    {
      name: "under a merge the bookmark is not moved"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (tracked $ctx ((header) + (recorder $log)))
        let before = (bookmark-sha $r.work "main")
        jj-ok $r.work [new main -m "feat: left"]
        write-files $r.work { "left.txt": "one\n" }
        jj-ok $r.work [new main -m "feat: right"]
        write-files $r.work { "right.txt": "two\n" }
        jj-ok $r.work [new (described "feat: left") (described "feat: right")]
        forget $log

        let push = (jj-vet $r.work [push])
        (assert-in "bookmark not moved: several described commits sit under @" $push.out
          "jj-vet says why it moved nothing")
        assert-eq (bookmark-sha $r.work "main") $before "main is where it was"
        (assert-eq (remote-sha $r.remote "refs/heads/main") $before
          "and neither side was published under a name nobody gave it")
        assert-eq (recorded $log) [] "nothing was checked, there being nothing to publish"
      }
    }

    {
      name: "with no policy push is jj git push"
      run: {|ctx|
        let r = (tracked $ctx null)
        jj-ok $r.work [new main -m "feat: new work"]
        write-files $r.work { "a.txt": "one\n" }

        let push = (jj-vet $r.work [push])
        assert-ok $push "jj push passes"
        assert-not-in "stage push" $push.out "no stage ran"
        (assert-eq (remote-sha $r.remote "refs/heads/main")
          (commit-of $r.work (described "feat: new work"))
          "and the bookmark was still tugged and published")
      }
    }

    {
      name: "--fix formats the revisions before checking them"
      run: {|ctx|
        let work = (jj-policy-repo ($ctx.dir | path join "repo") ((header) + (upper-formatter) + r#'
[checks.shouted]
command = '''
if (open --raw a.txt | str trim) != "HELLO" { exit 1 }
'''
pass-files = false
cache = false
stages = ["ci"]
'#))
        write-files $work { "a.txt": "hello\n" }

        let plain = (jj-vet $work [vet --stage ci])
        assert-fails $plain "without --fix the check sees the file as it was written"

        let fixed = (jj-vet $work [vet --stage ci --fix])
        assert-ok $fixed "with --fix the same check passes"
        (assert-eq (open --raw ($work | path join "a.txt") | str replace --all "\r\n" "\n") "HELLO\n"
          "and the working copy holds the formatted file")
      }
    }

    {
      name: "the policy is rendered into the repo config and kept in step"
      run: {|ctx|
        let work = (jj-policy-repo ($ctx.dir | path join "repo") ((header) + (upper-formatter) + (passing-check)))

        let first = (jj-vet $work [vet --stage ci])
        assert-ok $first "vet passes"
        assert-in "installed jj-vet block" $first.out "the first run renders the policy"
        let rendered = (jj-ok $work [config list --repo])
        assert-in "fileset-aliases.TXT" $rendered "the fileset is one jj knows by name"
        assert-in "fix.tools.upper.command" $rendered "and the formatter is one jj fix will run"

        let again = (jj-vet $work [vet --stage ci])
        assert-not-in "jj-vet block" $again.out "an unchanged policy is not rendered twice"
        (assert-eq (doctor-field (jj-vet $work [doctor]).out "repo config") "in sync"
          "and doctor agrees")

        policy $work ((header) + (upper-formatter | str replace "TXT" "TEXT" --all) + (passing-check))
        let changed = (jj-vet $work [vet --stage ci])
        assert-in "refreshed jj-vet block" $changed.out "a changed policy is rendered again"
        let refreshed = (jj-ok $work [config list --repo])
        assert-in "fileset-aliases.TEXT" $refreshed "under its new name"
        assert-not-in "fileset-aliases.TXT" $refreshed "with nothing left of the old one"
      }
    }

    {
      name: "doctor reports the repo config without writing it"
      run: {|ctx|
        let work = (jj-policy-repo ($ctx.dir | path join "repo") ((header) + (upper-formatter) + (passing-check)))

        (assert-eq (doctor-field (jj-vet $work [doctor]).out "repo config")
          "not written yet — the next run writes it"
          "before any run, doctor says the policy has not been rendered")
        assert-not-in "fileset-aliases" (jj-ok $work [config list --repo]) "and leaves it unrendered"

        assert-ok (jj-vet $work [vet --stage ci]) "a run renders it"
        policy $work ((header) + (upper-formatter | str replace "TXT" "TEXT" --all) + (passing-check))
        (assert-eq (doctor-field (jj-vet $work [doctor]).out "repo config")
          "out of date — the next run rewrites it"
          "once the policy changes, doctor says the rendering is behind")
        let kept = (jj-ok $work [config list --repo])
        assert-in "fileset-aliases.TXT" $kept "and leaves the old rendering"
        assert-not-in "fileset-aliases.TEXT" $kept "for the next run to replace"
      }
    }

    {
      name: "a repo config with fix.tools of its own is left alone"
      run: {|ctx|
        let work = (jj-policy-repo ($ctx.dir | path join "repo") ((header) + (upper-formatter) + (passing-check)))
        let dest = (jj-ok $work [config path --repo])
        let own = "[fix.tools.mine]\ncommand = [\"tidy\"]\npatterns = [\"all()\"]\n"
        mkdir ($dest | path dirname)
        $own | save --force --raw $dest

        let r = (jj-vet $work [vet --stage ci])
        assert-fails $r "vet refuses to run"
        (assert-in "declares tables that jj-vet writes" ($r.out | unwrapped)
          "saying something collides")
        assert-in "[fix.tools.mine]" $r.out "and showing the line that does"
        assert-eq (open --raw $dest) $own "and the file is exactly as it was"
      }
    }
  ]
}

# Upper-cases every .txt file, named through a fileset so that both halves of
# what jj-vet renders are in play. `jj fix` runs the tool itself, as a program,
# so this one is the nu running the suite.
def upper-formatter []: nothing -> string {
  r#'
[filesets]
TXT = 'root-glob:"**/*.txt"'

[format.upper]
command = ['@NU@', "--no-config-file", "--stdin", "-c", '$in | str upcase | print --no-newline']
patterns = ["TXT"]
'#
  | str replace "@NU@" $nu.current-exe
}

# A jj repository whose `main` already exists on the remote and is tracked, so
# that the push under test is an ordinary one.
#
# Seeding it is the one step that has to care which jj this is: pushing a
# bookmark the remote has never seen needed --allow-new until that flag went
# away, and -b began tracking on its own.
#
# A null body is a repository with no policy at all.
def tracked [ctx: record, body: any]: nothing -> record {
  let work = (jj-repo ($ctx.dir | path join "repo"))
  let remote = (bare-remote ($ctx.dir | path join "remote.git"))
  if $body == null { write-files $work { "README": "no policy here\n" } } else { policy $work $body }
  jj-ok $work [describe -m "feat: first"]
  jj-ok $work [bookmark create main -r "@"]
  jj-ok $work [git remote add origin $remote]

  let seeded = (jj-run $work [git push --all])
  if (remote-sha $remote "refs/heads/main") == "" {
    jj-ok $work [git push --all --allow-new]
  }
  if (remote-sha $remote "refs/heads/main") == "" {
    error make --unspanned {
      msg: $"setup: could not seed the remote with main:\n($seeded.out)"
    }
  }
  { work: $work, remote: $remote }
}
