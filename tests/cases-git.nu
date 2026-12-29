# The git backend: a plain git repository, no .jj anywhere, gated by the two
# hooks `jj-vet install` writes.
#
# Almost every case here drives git itself — `git push`, `git commit` — rather
# than calling the hook by hand, because the hook's contract is git's and the
# interesting half of it is what git puts on the hook's stdin.
#
# What these assert is docs/how-to/git-repository.md and
# docs/explanation/git-repositories.md.

const HERE = path self "."
use $"($HERE)/harness.nu" *

export def git-backend-cases []: nothing -> list<record> {
  [
    {
      name: "the pre-push hook refuses to run without the refs git sends it"
      run: {|ctx|
        let work = (git-repo ($ctx.dir | path join "repo"))
        policy $work ((header) + (passing-check))
        git-commit $work "feat: policy"

        let r = (jj-vet $work [hook pre-push])
        assert-fails $r "pre-push without --stdin fails rather than checking nothing"
        assert-in "--stdin" $r.out "and says what it was started without"
      }
    }

    {
      name: "a Nushell hook, as written on Windows, runs when nu alone starts it"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (with-env { JJ_VET_HOOK_STYLE: "nu" } { gated $ctx ((header) + (recorder $log)) })
        let hook = (hook-path $r.work "pre-push")
        (assert-eq (open --raw $hook | lines | first) "#!/usr/bin/nu"
          "the hook names nu, the one word Git for Windows reads from that line")

        git-commit $r.work "feat: one" { "a.txt": "one\n" }
        let zero = ("" | fill --character "0" --width 40)
        let refs = $"refs/heads/main (git-ok $r.work [rev-parse HEAD]) refs/heads/main ($zero)\n"
        let push = (run-hook $r.work $hook [origin $r.remote] --stdin $refs)
        assert-eq $push.code 0 "started the way Git for Windows starts it, with no --stdin, it passes"
        (assert-eq (recorded $log) ["feat: policy" "feat: one"]
          "having seen the refs git would send it")
      }
    }

    {
      name: "a push that passes publishes what it checked"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (gated $ctx ((header) + (recorder $log) + (passing-check)))
        git-commit $r.work "feat: one" { "a.txt": "one\n" }
        git-commit $r.work "feat: two" { "b.txt": "two\n" }
        let head = (git-ok $r.work [rev-parse HEAD])

        let push = (git-run $r.work [push origin main])
        assert-ok $push "git push succeeds"
        assert-in "stage push" $push.out "the hook ran the push stage"
        (assert-eq (recorded $log) ["feat: policy" "feat: one" "feat: two"]
          "every unpublished commit was checked, oldest first")
        assert-eq (remote-sha $r.remote "refs/heads/main") $head "the remote holds what was pushed"
      }
    }

    {
      name: "a failing check stops the push"
      run: {|ctx|
        let r = (gated $ctx ((header) + (failing-check)))
        git-commit $r.work "feat: work" { "a.txt": "one\n" }
        let head = (git-ok $r.work [rev-parse HEAD])

        let push = (git-run $r.work [push origin main])
        assert-fails $push "git push exits nonzero"
        assert-in "push aborted" $push.out "the hook says how to publish anyway"
        assert-eq (remote-sha $r.remote "refs/heads/main") "" "nothing reached the remote"

        let forced = (git-run $r.work [push --no-verify origin main])
        assert-ok $forced "--no-verify publishes without running anything"
        assert-not-in "stage push" $forced.out "and ran no stage"
        assert-eq (remote-sha $r.remote "refs/heads/main") $head "the remote has it now"
      }
    }

    {
      name: "a new branch checks only its own commits"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (gated $ctx ((header) + (recorder $log)))
        git-commit $r.work "feat: published" { "a.txt": "one\n" }
        git-ok $r.work [push --quiet origin main]

        # The remote has no `feature` at all, so git hands the hook an
        # all-zeroes remote sha and everything already published stands in for
        # it.
        git-ok $r.work [checkout --quiet -b feature]
        git-commit $r.work "feat: branch one" { "b.txt": "two\n" }
        git-commit $r.work "feat: branch two" { "c.txt": "three\n" }
        forget $log

        let push = (git-run $r.work [push origin feature])
        assert-ok $push "pushing a brand-new branch succeeds"
        (assert-eq (recorded $log) ["feat: branch one" "feat: branch two"]
          "only the commits the branch adds were checked")
        assert-in "feature — 2 revisions" $push.out "and the hook said so"
      }
    }

    {
      name: "deleting a branch checks nothing"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (gated $ctx ((header) + (recorder $log)))
        git-commit $r.work "feat: published" { "a.txt": "one\n" }
        git-ok $r.work [push --quiet origin main]
        git-ok $r.work [branch doomed]
        git-ok $r.work [push --quiet origin doomed]
        forget $log

        let deleted = (git-run $r.work [push origin --delete doomed])
        assert-ok $deleted "the deletion goes through"
        assert-eq (recorded $log) [] "no check ran"
        assert-in "nothing to check: deleting doomed" $deleted.out "the hook said why"
        assert-eq (remote-sha $r.remote "refs/heads/doomed") "" "the branch is gone from the remote"
      }
    }

    {
      name: "an annotated tag is followed to the commit underneath"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (gated $ctx ((header) + (recorder $log)))
        git-commit $r.work "feat: published" { "a.txt": "one\n" }
        git-ok $r.work [push --quiet origin main]
        git-commit $r.work "feat: tagged" { "b.txt": "two\n" }

        # `git push` names the tag object, which is not a revision jj can be
        # asked about: unpeeled, this is the case that fails.
        git-ok $r.work [tag -a v1 -m "release one"]
        forget $log
        let push = (git-run $r.work [push origin v1])
        assert-ok $push "pushing an annotated tag succeeds"
        assert-eq (recorded $log) ["feat: tagged"] "the commit under the tag was checked"
        (assert-eq (remote-sha $r.remote "refs/tags/v1") (git-ok $r.work [rev-parse refs/tags/v1])
          "the tag object itself reached the remote")

        git-ok $r.work [push --quiet origin main]
        git-ok $r.work [tag -a v2 -m "release two"]
        forget $log
        let second = (git-run $r.work [push origin v2])
        assert-ok $second "pushing a tag on a published commit succeeds"
        assert-eq (recorded $log) [] "and has nothing left to check"
        assert-not-in "stage push" $second.out "so no stage ran"
      }
    }

    {
      name: "a lightweight tag is checked like a branch"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (gated $ctx ((header) + (recorder $log)))
        git-commit $r.work "feat: published" { "a.txt": "one\n" }
        git-ok $r.work [push --quiet origin main]
        git-commit $r.work "feat: tagged" { "b.txt": "two\n" }
        git-ok $r.work [tag v1]
        forget $log

        let push = (git-run $r.work [push origin v1])
        assert-ok $push "pushing a lightweight tag succeeds"
        assert-eq (recorded $log) ["feat: tagged"] "the commit it names was checked"
      }
    }

    {
      name: "no policy means both hooks cost nothing"
      run: {|ctx|
        let work = (git-repo ($ctx.dir | path join "repo"))
        git-commit $work "nothing conventional about this" { "a.txt": "one\n" }
        let remote = (bare-remote ($ctx.dir | path join "remote.git"))
        git-ok $work [remote add origin $remote]
        let installed = (jj-vet $work [install])
        assert-ok $installed "install works in a repository with no jj-vet.toml"

        # install prepares the jj side; the hooks must not need it, so it goes
        # away again and its absence afterwards is the assertion.
        rm -rf ($work | path join ".git" "jj-vet")

        let commit = (git-run $work [commit --allow-empty -m "still nothing conventional"])
        assert-ok $commit "the commit-msg hook lets any message through"
        assert-not-in "commit message" $commit.out "without reporting on anything"

        let push = (git-run $work [push origin main])
        assert-ok $push "the pre-push hook lets the push through"
        assert-not-in "stage push" $push.out "without running a stage"
        (assert-absent ($work | path join ".git" "jj-vet")
          "and neither hook built a jj repository to do it")
      }
    }

    {
      skip: {|ctx| symlink-unsupported $ctx.dir }
      # The one case that would have caught the shadow being emptied with
      # `jj sparse set --clear`: since jj 0.46 `jj run` copies the workspace's
      # sparse patterns into the copies it checks out, so an emptied workspace
      # handed every check an empty tree. Nothing else noticed, because a
      # check that globs for its inputs finds none, does nothing and exits 0.
      #
      # So none of this asks whether the checks passed. It asks what they
      # found.
      name: "an isolated check sees the revision's whole tree"
      run: {|ctx|
        let seen = ($ctx.dir | path join "tree.log")
        let r = (gated $ctx ((header) + (tree-check $seen) + (inputs-check) + (concrete-check)))
        write-files $r.work {
          "a.txt": "one\n"
          "deep/b.txt": "two\n"
          "tool.sh": "#!/bin/sh\necho hello\n"
        }
        make-executable $r.work "tool.sh"
        write-symlink $r.work "bin/tool" "../tool.sh"
        git-commit $r.work "feat: one" {}

        let push = (git-run $r.work [push origin main])
        assert-ok $push "the push goes through"
        (assert-eq (recorded-paths $seen | sort) ["a.txt" "deep/b.txt"]
          "the copy jj run checked out held the revision's files, not an empty tree")
        (assert-in "✓" (verdict-of $push.out "inputs")
          "a check that counts what it globbed found something to do")
        (assert-in "✓" (verdict-of $push.out "concrete")
          "and one naming a file and an executable symlink found both")
      }
    }

    {
      # The other half of that fix: a shadow built by an older jj-vet has the
      # wrong shape inside, and no amount of looking at it would say so, so
      # jj-vet stamps what it built and rebuilds when the stamp is not its own.
      name: "a shadow of an older shape is rebuilt, and its own is reused"
      run: {|ctx|
        let seen = ($ctx.dir | path join "tree.log")
        let r = (gated $ctx ((header) + (tree-check $seen) + (inputs-check)))
        git-commit $r.work "feat: one" { "a.txt": "one\n" }
        assert-ok (jj-vet $r.work [vet --revisions "none()"]) "a run over nothing makes the shadow"

        let stamp = ($r.work | path join ".git" "jj-vet" "layout")
        let shape = (open --raw $stamp | str trim)
        let sentinel = ($r.work | path join ".git" "jj-vet" "shadow" "sentinel")
        "" | save --force --raw $sentinel

        let kept = (git-run $r.work [push origin main])
        assert-ok $kept "a push with the stamp jj-vet wrote goes through"
        assert-exists $sentinel "and the shadow it already had was reused"

        # Any value that is not the current one: what the shapes are called is
        # jj-vet's business, and a case that knew would have to be edited every
        # time one is added.
        "a shape from an older jj-vet" | save --force --raw $stamp
        forget $seen

        git-commit $r.work "feat: two" { "b.txt": "two\n" }
        let rebuilt = (git-run $r.work [push origin main])
        assert-ok $rebuilt "a push with a stamp it does not recognise goes through too"
        assert-absent $sentinel "having thrown the old shadow away"
        assert-eq (open --raw $stamp | str trim) $shape "and stamped the shape it built instead"
        (assert-eq (recorded-paths $seen | sort) ["a.txt" "b.txt"]
          "the rebuilt shadow hands checks the revision's files")
      }
    }

    {
      name: "a workspace check runs in the real git working tree"
      run: {|ctx|
        let seen = ($ctx.dir | path join "where.log")
        let r = (gated $ctx ((header) + (workspace-check $seen)))
        git-commit $r.work "feat: one" { "a.txt": "one\n" }

        let push = (git-run $r.work [push origin main])
        assert-ok $push "the push goes through"
        (assert-eq (recorded-paths $seen) [(slashes $r.work)]
          "the check ran where git itself would, which is what lets a hook runner work here")
      }
    }

    {
      name: "the commit-msg hook accepts and rejects a message"
      run: {|ctx|
        let r = (gated $ctx ((header) + (subject-gate)))
        let before = (git-ok $r.work [rev-parse HEAD])
        write-files $r.work { "a.txt": "one\n" }
        git-ok $r.work [add --all]

        let bad = (git-run $r.work [commit -m "nope, nothing conventional"])
        assert-fails $bad "a message the check rejects stops the commit"
        assert-in "commit aborted" $bad.out "the hook says how to commit anyway"
        assert-eq (git-ok $r.work [rev-parse HEAD]) $before "HEAD did not move"

        let good = (git-run $r.work [commit -m "feat: a subject it accepts"])
        assert-ok $good "a message it accepts commits"
        assert ((git-ok $r.work [rev-parse HEAD]) != $before) "HEAD moved"
      }
    }

    {
      name: "the commit-msg hook strips comments and the scissors section"
      run: {|ctx|
        let seen = ($ctx.dir | path join "message.txt")
        let r = (gated $ctx ((header) + (capture $seen)))

        let file = ($ctx.dir | path join "COMMIT_EDITMSG")
        ([
          "feat: a subject"
          ""
          "A body line."
          "# Please enter the commit message for your changes."
          "# ------------------------ >8 ------------------------"
          "# Do not modify or remove the line above."
          "Everything here is a diff, and one of these lines looks like a subject."
          "diff --git a/a.txt b/a.txt"
          ""
        ] | str join "\n") | save --force --raw $file

        let hook = (jj-vet $r.work [hook commit-msg $file])
        assert-ok $hook "the hook passes on the message it was given"
        (assert-eq (captured $seen) "feat: a subject\n\nA body line."
          "the check saw exactly what git will record")
      }
    }

    {
      name: "--here sees the working tree and disturbs nothing"
      run: {|ctx|
        let seen = ($ctx.dir | path join "files.log")
        let work = (git-repo ($ctx.dir | path join "repo"))
        policy $work ((header) + (files-check $seen 'root-glob:"**/*.txt"'))
        git-commit $work "feat: base" { "tracked.txt": "one\n", ".gitignore": "ignored.txt\n" }

        write-files $work {
          "tracked.txt": "one, modified\n"
          "fresh.txt": "never committed\n"
          "ignored.txt": "junk\n"
        }
        let status = (git-ok $work [status --porcelain])
        let staged = (git-ok $work [diff --cached --name-only])
        let branches = (git-ok $work [branch --format "%(refname)"])
        let head = (git-ok $work [rev-parse HEAD])

        let r = (jj-vet $work [vet --here --stage ci])
        assert-ok $r "vet --here passes"
        assert-in "the working tree" $r.out "it says that is what it looked at"
        (assert-eq (recorded-paths $seen | sort) ["fresh.txt" "tracked.txt"]
          "the uncommitted change and the untracked file matched, the ignored one did not")

        assert-eq (git-ok $work [status --porcelain]) $status "the working tree is as it was"
        assert-eq (git-ok $work [diff --cached --name-only]) $staged "the index is as it was"
        assert-eq (git-ok $work [branch --format "%(refname)"]) $branches "no branch was added or moved"
        assert-eq (git-ok $work [rev-parse HEAD]) $head "HEAD did not move"
        (assert ((git-run $work [rev-parse --verify --quiet refs/heads/jj-vet-worktree]).code != 0)
          "the branch it imported through is gone")
      }
    }

    {
      name: "install refuses to overwrite a hook it did not write"
      run: {|ctx|
        let work = (git-repo ($ctx.dir | path join "repo"))
        git-commit $work "feat: base" { "a.txt": "one\n" }

        let hooks = ($work | path join ".git" "hooks")
        mkdir $hooks
        let theirs = ($hooks | path join "pre-push")
        "#!/bin/sh\necho someone else got here first\n" | save --force --raw $theirs
        make-executable $hooks "pre-push"
        let body = (open --raw $theirs)

        let r = (jj-vet $work [install])
        assert-fails $r "install refuses"
        assert-in "pre-push hook that jj-vet did not write" $r.out "it names the hook in the way"
        assert-in "hook pre-push" $r.out "and prints the lines to add by hand instead"
        assert-eq (open --raw $theirs) $body "the hook that was there is untouched"
        (assert-absent ($hooks | path join "commit-msg")
          "and the other hook was not written either — it is all or nothing")
      }
    }

    {
      name: "a hook whose interpreter has moved still gates the push"
      run: {|ctx|
        let r = (gated $ctx ((header) + (failing-check)))
        git-commit $r.work "feat: work" { "a.txt": "one\n" }
        stale-interpreter (hook-path $r.work "pre-push")

        let push = (git-run $r.work [push origin main])
        assert-fails $push "the push is still blocked"
        (assert-in "✗" (verdict-of $push.out "broken")
          "because the check ran and failed, not because the hook gave up")
        assert-not-in "cannot run the pre-push gate" $push.out "so nothing was skipped"
        assert-eq (remote-sha $r.remote "refs/heads/main") "" "nothing reached the remote"
      }
    }

    {
      name: "a hook with no interpreter left refuses rather than passing"
      run: {|ctx|
        let r = (gated $ctx ((header) + (passing-check)))
        let hook = (hook-path $r.work "pre-push")
        stale-interpreter $hook
        # A Nushell hook falls back to the nu that runs it, which always
        # exists, so only a jj-vet that has moved leaves it nothing.
        if (hook-is-nu $hook) { stale-entry $hook }

        # The hook itself, with nothing on PATH to fall back to. `command -v`
        # is a shell builtin, so an sh hook still reaches its own fallback and
        # finds nothing there.
        let ran = (run-hook $r.work $hook [origin $r.remote] --bare-path)
        assert ($ran.code != 0) "the hook exits nonzero"
        let said = $ran.out
        assert-in "cannot run the pre-push gate" $said "it says the gate could not run"
        assert-in "jj-vet install" $said "and what would put it back"
      }
    }

    {
      name: "a hook whose jj-vet has gone falls back to the one on PATH"
      skip: {|ctx| if (is-windows) { "a Nushell hook has no jj-vet on PATH to fall back to" } else { null } }
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (gated $ctx ((header) + (recorder $log)))
        git-commit $r.work "feat: work" { "a.txt": "one\n" }
        stale-entry (hook-path $r.work "pre-push")
        let bin = (path-jj-vet $ctx.dir)

        forget $log
        let push = (with-env { PATH: ([$bin] ++ $env.PATH) } { git-run $r.work [push origin main] })
        assert-ok $push "the push goes through"
        (assert-eq (recorded $log) ["feat: policy" "feat: work"]
          "once the jj-vet on PATH has checked the refs git sent")
      }
    }

    {
      name: "install --on-path writes hooks that run jj-vet from PATH"
      skip: {|ctx| if (is-windows) { "only an sh hook can run jj-vet from PATH" } else { null } }
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let work = (git-repo ($ctx.dir | path join "repo"))
        let remote = (bare-remote ($ctx.dir | path join "remote.git"))
        policy $work ((header) + (recorder $log))
        git-commit $work "feat: policy" {}
        git-ok $work [remote add origin $remote]

        assert-ok (jj-vet $work [install --on-path]) "install --on-path writes the hooks"
        let hook = (hook-path $work "pre-push")
        assert-not-in (entry) (open --raw $hook) "naming no path of jj-vet's"
        (assert-in "runs jj-vet from PATH" (doctor-field (jj-vet $work [doctor]).out "hook pre-push")
          "as doctor reports")

        let bin = (path-jj-vet $ctx.dir)
        with-env { PATH: ([$bin] ++ $env.PATH) } {
          forget $log
          git-ok $work [commit --quiet --allow-empty -m "feat: checked"]
          assert-eq (recorded $log) ["feat: checked"] "the commit-msg hook ran the description check"

          forget $log
          let push = (git-run $work [push origin main])
          assert-ok $push "a push runs the jj-vet on PATH"
          (assert-eq (recorded $log) ["feat: policy" "feat: checked"]
            "over the refs git sent it")
        }

        let none = (run-hook $work $hook [origin $remote] --bare-path)
        assert ($none.code != 0) "with no jj-vet on PATH, the hook refuses"
        assert-in "jj-vet is not on PATH" $none.out "saying so"
      }
    }

    {
      name: "install rewrites only the hooks that differ, and --quiet says nothing"
      run: {|ctx|
        let r = (gated $ctx ((header) + (passing-check)))
        let hook = (hook-path $r.work "pre-push")
        assert-absent ($r.work | path join ".git" "jj-vet") "writing hooks made no shadow"

        let again = (jj-vet $r.work [install])
        assert-ok $again "a second install passes"
        assert-in "are up to date" $again.out "finding nothing to write"
        assert-eq ((jj-vet $r.work [install --quiet]).out | str trim) "" "and with --quiet says nothing"

        stale-interpreter $hook
        let repaired = (jj-vet $r.work [install --quiet])
        assert-ok $repaired "--quiet still repairs a hook whose paths have moved"
        assert-eq ($repaired.out | str trim) "" "silently"
        assert-not-in "/nonexistent" (open --raw $hook) "leaving nothing of the moved path"

        "#!/bin/sh\nexit 0\n" | save --force --raw (hook-path $r.work "commit-msg")
        let blocked = (jj-vet $r.work [install --quiet])
        assert-fails $blocked "a hook something else wrote still stops it"
        assert-in "did not write" ($blocked.out | unwrapped) "saying so"
        assert-not-in "exec" $blocked.out "without the scripts it prints otherwise"
      }
    }

    {
      name: "install --on-path refuses to write Nushell hooks"
      run: {|ctx|
        let work = (git-repo ($ctx.dir | path join "repo"))
        let r = (with-env { JJ_VET_HOOK_STYLE: "nu" } { jj-vet $work [install --on-path] })
        assert-fails $r "it refuses"
        assert-in "cannot run jj-vet from PATH" ($r.out | unwrapped) "saying why"
        assert-absent (hook-path $work "pre-push") "and writes nothing"
      }
    }

    {
      name: "install repairs a hook whose paths have moved"
      run: {|ctx|
        let r = (gated $ctx ((header) + (passing-check)))
        let hook = (hook-path $r.work "pre-push")
        stale-interpreter $hook

        let doctor = (jj-vet $r.work [doctor])
        (assert-in "has moved" (doctor-field $doctor.out "hook pre-push")
          "doctor names the hook that points at something gone")
        assert-fails (jj-vet $r.work [doctor --strict]) "and with --strict, fails on it"

        let again = (jj-vet $r.work [install])
        assert-ok $again "install runs again over its own hooks"
        assert-in "refreshed" $again.out "and says it replaced them rather than writing them"
        assert-not-in "/nonexistent" (open --raw $hook) "the path that moved is gone from the hook"

        git-commit $r.work "feat: work" { "a.txt": "one\n" }
        let push = (git-run $r.work [push origin main])
        assert-ok $push "the repaired hook runs the gate"
        assert-in "stage push" $push.out "over the push stage"
      }
    }

    {
      name: "a relative core.hooksPath is honoured"
      run: {|ctx|
        let work = (git-repo ($ctx.dir | path join "repo"))
        let remote = (bare-remote ($ctx.dir | path join "remote.git"))
        policy $work ((header) + (passing-check))
        git-commit $work "feat: policy" {}
        git-ok $work [remote add origin $remote]
        git-ok $work [config core.hooksPath .githooks]

        let installed = (jj-vet $work [install])
        assert-ok $installed "install succeeds"
        (assert-exists ($work | path join ".githooks" "pre-push")
          "the hooks land where core.hooksPath points, resolved against the working tree")
        assert-exists ($work | path join ".githooks" "commit-msg") "both of them"
        (assert-absent ($work | path join ".git" "hooks" "pre-push")
          "and not in .git/hooks")

        let push = (git-run $work [push origin main])
        assert-ok $push "the push goes through"
        assert-in "stage push" $push.out "and the hook git found there ran the stage"
      }
    }

    {
      name: "a shallow clone checks only the commits it has"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let up = (git-repo ($ctx.dir | path join "upstream"))
        let remote = (bare-remote ($ctx.dir | path join "remote.git"))
        policy $up ((header) + (recorder $log))
        git-commit $up "feat: policy" {}
        git-commit $up "feat: history one" { "a.txt": "one\n" }
        git-commit $up "feat: history two" { "b.txt": "two\n" }
        git-ok $up [remote add origin $remote]
        git-ok $up [push --quiet origin main]

        let shallow = ($ctx.dir | path join "shallow")
        git-ok $ctx.dir [clone --quiet --depth 1 (file-url $remote) $shallow]
        (assert-eq (git-ok $shallow [rev-parse --is-shallow-repository]) "true"
          "the clone really is shallow")
        assert-ok (jj-vet $shallow [install]) "install works in it"

        git-commit $shallow "feat: made in the shallow clone" { "c.txt": "three\n" }
        forget $log
        let push = (git-run $shallow [push origin main])
        assert-ok $push "the push goes through"
        (assert-eq (recorded $log) ["feat: made in the shallow clone"]
          "only the commit the clone itself holds was checked")
      }
    }

    {
      name: "a git worktree shares the main repository's one shadow"
      run: {|ctx|
        let log = ($ctx.dir | path join "record.log")
        let r = (gated $ctx ((header) + (recorder $log)))
        git-commit $r.work "feat: published" { "a.txt": "one\n" }
        git-ok $r.work [push --quiet origin main]

        let wt = ($ctx.dir | path join "worktree")
        git-ok $r.work [worktree add --quiet -b side $wt]

        let doctor = (jj-vet $wt [doctor])
        assert-ok $doctor "doctor runs inside the worktree"
        (assert-eq (slashes (doctor-field $doctor.out "jj repository"))
          (slashes ($r.work | path join ".git" "jj-vet" "shadow"))
          "it reports the main repository's shadow, not one of its own")
        let gitdir = (git-ok $wt [rev-parse --path-format=absolute --git-dir])
        assert-absent ($gitdir | path join "jj-vet") "the worktree's own gitdir holds no second shadow"

        git-commit $wt "feat: made in the worktree" { "w.txt": "w\n" }
        forget $log
        let push = (git-run $wt [push origin side])
        assert-ok $push "a push from the worktree runs the gate"
        (assert-eq (recorded $log) ["feat: made in the worktree"]
          "over the worktree's own commit")
      }
    }

    {
      name: "doctor --strict fails until both hooks are jj-vet's own"
      run: {|ctx|
        let work = (git-repo ($ctx.dir | path join "repo"))
        policy $work ((header) + (passing-check))
        git-commit $work "feat: policy"

        let missing = (jj-vet $work [doctor --strict])
        assert-fails $missing "with no hooks, doctor --strict fails"
        assert-in "2 problems: hook pre-push, hook commit-msg" $missing.out "naming both"

        assert-ok (jj-vet $work [install]) "install writes them"
        assert-ok (jj-vet $work [doctor --strict]) "after which it passes"

        "#!/bin/sh\nexit 0\n" | save --force --raw (hook-path $work "commit-msg")
        let foreign = (jj-vet $work [doctor --strict])
        assert-fails $foreign "a hook something else wrote fails it again"
        assert-in "1 problem: hook commit-msg" $foreign.out "naming that hook"
      }
    }

    {
      name: "doctor makes nothing in a git repository"
      run: {|ctx|
        let work = (git-repo ($ctx.dir | path join "repo"))
        policy $work ((header) + (passing-check))
        git-commit $work "feat: policy"

        let first = (jj-vet $work [doctor])
        assert-ok $first "doctor runs before jj-vet has run here"
        (assert-in "not made yet" (doctor-field $first.out "jj repository")
          "it says jj-vet's own repository is still to be made")
        (assert-eq (doctor-field $first.out "repo config") "not written yet — the first run writes it"
          "and the policy still to be rendered")
        assert-absent ($work | path join ".git" "jj-vet") "it makes neither"
        assert-eq (git-ok $work [for-each-ref refs/jj]) "" "and leaves no ref of jj's in the repository"

        assert-ok (jj-vet $work [vet]) "a run makes them"
        let after = (jj-vet $work [doctor])
        (assert-eq (slashes (doctor-field $after.out "jj repository"))
          (slashes ($work | path join ".git" "jj-vet" "shadow"))
          "after which doctor names that repository")
        assert-eq (doctor-field $after.out "repo config") "in sync" "and finds the policy rendered"
      }
    }
  ]
}

# What most of these cases start from: a git repository holding the policy as
# its first commit, a bare remote with nothing in it yet, and the hooks in
# place.
def gated [ctx: record, body: string]: nothing -> record {
  let work = (git-repo ($ctx.dir | path join "repo"))
  let remote = (bare-remote ($ctx.dir | path join "remote.git"))
  policy $work $body
  git-commit $work "feat: policy" {}
  git-ok $work [remote add origin $remote]
  assert-ok (jj-vet $work [install]) "jj-vet install writes the hooks"
  { work: $work, remote: $remote }
}

# A `jj-vet` on PATH that starts nu without --stdin, as the Nix package's
# wrapper and a symlink to mod.nu both do. Returns the directory holding it.
def path-jj-vet [dir: string]: nothing -> string {
  let bin = ($dir | path join "path-bin")
  mkdir $bin
  let quoted = ((self-cmd) | each { |a| "'" + ($a | str replace --all "'" "'\\''") + "'" } | str join " ")
  ("#!/bin/sh\nexec " + $quoted + " \"$@\"\n") | save --force --raw ($bin | path join "jj-vet")
  make-executable $bin "jj-vet"
  $bin
}
