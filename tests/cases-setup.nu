# The commands that run no check: writing a policy, listing one, and wiring
# jj-vet into jj. What these assert is docs/how-to/jj-aliases.md and the
# sections of docs/reference/commands.md from `jj-vet checks` on.

const HERE = path self "."
use $"($HERE)/harness.nu" *

export def setup-cases []: nothing -> list<record> {
  [
    {
      name: "init writes a policy that loads, and will not replace one"
      run: {|ctx|
        let work = (jj-repo ($ctx.dir | path join "repo"))
        let dest = ($work | path join "jj-vet.toml")

        assert-ok (jj-vet $work [init]) "init passes"
        assert-exists $dest "and wrote the policy"
        (assert-eq (listed $work "push") ["build"]
          "which loads, and holds the one check the skeleton leaves uncommented")

        "# mine\n" + (header) | save --force --raw $dest
        let second = (jj-vet $work [init])
        assert-fails $second "a second init refuses"
        assert-in "already exists" ($second.out | unwrapped) "because there is a policy already"
        assert-in "Pass --force" ($second.out | unwrapped) "and how to replace it"
        assert-in "# mine" (open --raw $dest) "and leaves it as it was"

        assert-ok (jj-vet $work [init --force]) "--force replaces it"
        assert-not-in "# mine" (open --raw $dest) "with the skeleton"
      }
    }

    {
      name: "checks lists a stage without running it"
      run: {|ctx|
        let log = ($ctx.dir | path join "count.log")
        let work = (jj-policy-repo ($ctx.dir | path join "repo") ((header) + (counter "count" $log) + r#'
[checks.nightly]
command = "true"
doc = "the slow one"
requires = ["jj-vet-test-no-such-tool"]
stages = ["ci"]

[checks.retired]
command = "true"
enabled = false
stages = ["push", "ci"]
'#))

        assert-eq (listed $work "push") ["count"] "the push stage holds the one enabled check in it"
        (assert-eq (listed $work "ci") ["count" "nightly"]
          "and ci holds two, a missing tool being the business of whoever runs them")

        let table = (jj-vet $work [checks ci])
        assert-ok $table "without --json it passes too"
        assert-in "the slow one" $table.out "and shows what the policy says each check is for"

        let raw = (jj-vet $work [checks ci --json])
        (assert-eq ($raw.out | from json | where check == "nightly" | get doc) ["the slow one"]
          "the same is in the JSON")
        assert-eq ($raw.out | str trim | lines | length) 1 "which is one line"
        assert-eq (runs $log) 0 "no check ran"
      }
    }

    {
      name: "checks without a policy says how to get one"
      run: {|ctx|
        let work = (jj-repo ($ctx.dir | path join "repo"))

        let r = (jj-vet $work [checks])
        assert-fails $r "checks fails"
        assert-in "Run `jj-vet init`" $r.out "pointing at init"
      }
    }

    {
      name: "checks reads jj-vet.toml and no other location"
      run: {|ctx|
        let work = (jj-repo ($ctx.dir | path join "repo"))
        mkdir ($work | path join ".jj-ci")
        (header) + (passing-check) | save --force --raw ($work | path join ".jj-ci" "config.toml")
        (header) + (passing-check) | save --force --raw ($work | path join ".jj-ci.toml")

        let r = (jj-vet $work [checks])
        assert-fails $r "a policy at the old locations is not read"
        assert-in "No jj-vet.toml" $r.out "and the only name given is jj-vet.toml"

        policy $work ((header) + (passing-check))
        assert-eq (listed $work "push") ["fine"] "while jj-vet.toml at the root is"
      }
    }

    {
      name: "install prints the jj aliases and writes nothing"
      run: {|ctx|
        let work = (jj-repo ($ctx.dir | path join "repo"))
        let push = (["util" "exec" "--"] ++ (self-cmd) ++ ["push"])

        let both = (jj-vet $work [install])
        assert-ok $both "install passes"
        let quoted = ($push | each { |a| '"' + ($a | str replace --all '\' '\\') + '"' } | str join " ")
        (assert-in $"push = [ ($quoted) ];" $both.out
          "the home-manager block names nu and mod.nu by absolute path")

        let toml = (jj-vet $work [install --format toml])
        let aliases = ($toml.out | from toml | get aliases)
        (assert-eq $aliases.vet (["util" "exec" "--"] ++ (self-cmd) ++ ["vet"])
          "--format toml prints TOML whose vet alias runs nu on mod.nu")
        assert-eq $aliases.push $push "and so does its push alias"
        assert-not-in "home-manager" $toml.out "alone"

        let nix = (jj-vet $work [install --format nix])
        assert-in "programs.jujutsu.settings.aliases" $nix.out "--format nix prints the home-manager block"
        assert-not-in "[aliases]" $nix.out "alone"

        let bare = (jj-vet $work [install --format toml --on-path])
        (assert-eq ($bare.out | from toml | get aliases.vet) ["util" "exec" "--" "jj-vet" "vet"]
          "--on-path names it the way PATH would find it")

        let typo = (jj-vet $work [install --format yaml])
        assert-fails $typo "an unknown --format is refused"
        assert-in 'Unknown format "yaml"' $typo.out "by name"
        assert-in "Use toml, nix or both" $typo.out "with the ones it knows"

        (assert-in "not installed" (doctor-field (jj-vet $work [doctor]).out "alias jj vet")
          "and after all of that no alias exists")
      }
    }

    {
      name: "install --write sets aliases that run jj-vet"
      run: {|ctx|
        let work = (jj-policy-repo ($ctx.dir | path join "repo") ((header) + (passing-check)))

        # The suite's own jj config is shared by every case, so this one writes
        # to a copy.
        let config = ($ctx.dir | path join "jj-config.toml")
        cp $env.JJ_CONFIG $config

        with-env { JJ_CONFIG: $config } {
          let r = (jj-vet $work [install --write])
          assert-ok $r "install --write passes"
          assert-in "aliases vet and push written" $r.out "saying what it wrote"
          (assert-not-in "not installed" (doctor-field (jj-vet $work [doctor]).out "alias jj push")
            "doctor sees the alias")

          let ran = (jj-run $work [vet])
          assert-ok $ran "`jj vet` now runs the stage"
          assert ((verdict-of $ran.out "fine") != "") "and the check reported through it"
        }
      }
    }

    {
      name: "install --write --repo sets the aliases for one repository"
      run: {|ctx|
        let work = (jj-policy-repo ($ctx.dir | path join "repo") ((header) + (passing-check)))
        let other = (jj-repo ($ctx.dir | path join "other"))
        let config = ($ctx.dir | path join "jj-config.toml")
        cp $env.JJ_CONFIG $config

        with-env { JJ_CONFIG: $config } {
          let r = (jj-vet $work [install --write --repo])
          assert-ok $r "install --write --repo passes"
          assert-in "gates this repository" $r.out "saying where the aliases apply"
          assert-not-in "aliases" (open --raw $config) "and the user configuration is untouched"

          let ran = (jj-run $work [vet])
          assert-ok $ran "`jj vet` runs the stage in that repository"
          assert ((verdict-of $ran.out "fine") != "") "through the alias"
          assert-fails (jj-run $other [vet]) "while another repository has no such alias"
        }

        let bare = (jj-vet $work [install --repo])
        assert-fails $bare "--repo without --write is refused"
        assert-in "install --write --repo" ($bare.out | unwrapped) "naming the command meant"

        let plain = ($ctx.dir | path join "plain")
        mkdir $plain
        let outside = (jj-vet $plain [install --write --repo])
        assert-fails $outside "outside a repository, --write --repo refuses"
        assert-in "Run this from inside one" ($outside.out | unwrapped) "saying where to run it"
      }
    }

    {
      name: "install --write writes only what differs, and --quiet says nothing"
      skip: {|ctx| symlink-unsupported $ctx.dir }
      run: {|ctx|
        let work = (jj-repo ($ctx.dir | path join "repo"))
        let real = ($ctx.dir | path join "generated.toml")
        cp $env.JJ_CONFIG $real
        with-env { JJ_CONFIG: $real } {
          (assert-in "aliases vet and push written" (jj-vet $work [install --write]).out
            "the first run writes both aliases")
        }

        # What a dotfile manager that already sets the same aliases leaves.
        let link = ($ctx.dir | path join "jj-config.toml")
        make-symlink $link $real
        with-env { JJ_CONFIG: $link } {
          let again = (jj-vet $work [install --write])
          assert-ok $again "a second run passes, through a symlink it would not write through"
          assert-in "already set" $again.out "having found nothing to write"

          let quiet = (jj-vet $work [install --write --quiet])
          assert-ok $quiet "--quiet passes too"
          assert-eq ($quiet.out | str trim) "" "printing nothing"

          let scoped = (jj-vet $work [install --write --repo --quiet])
          assert-ok $scoped "--repo --quiet writes the repository's aliases"
          assert-eq ($scoped.out | str trim) "" "saying nothing either"
          (assert-in "already set" (jj-vet $work [install --write --repo]).out
            "and the next run finds them set")
        }
      }
    }

    {
      name: "doctor --strict fails until the aliases are in and the tools are here"
      run: {|ctx|
        let work = (jj-policy-repo ($ctx.dir | path join "repo") ((header) + (passing-check) + r#'
[checks.lint]
command = "true"
requires = ["jj-vet-test-no-such-tool"]
stages = ["push"]
'#))
        let config = ($ctx.dir | path join "jj-config.toml")
        cp $env.JJ_CONFIG $config

        with-env { JJ_CONFIG: $config } {
          assert-ok (jj-vet $work [doctor]) "doctor alone reports, and passes"
          let strict = (jj-vet $work [doctor --strict])
          assert-fails $strict "doctor --strict fails"
          (assert-in "3 problems: alias jj vet, alias jj push, missing tools" $strict.out
            "naming each problem by the line that reports it")

          policy $work ((header) + (passing-check))
          assert-ok (jj-vet $work [install --write]) "install --write sets the aliases"
          assert-ok (jj-vet $work [doctor --strict]) "after which --strict has nothing to fail on"

          let interpreter = (self-cmd | first)
          let gone = (
            ["util" "exec" "--" $interpreter "--no-config-file" "/nonexistent/mod.nu" "vet"] | to json --raw
          )
          jj-ok $work [config set --user aliases.vet $gone]
          let stale = (jj-vet $work [doctor --strict])
          assert-fails $stale "an alias naming a jj-vet that has gone fails it again"
          (assert-in "cannot find /nonexistent/mod.nu" (doctor-field $stale.out "alias jj vet")
            "and doctor says which path it cannot find")
        }
      }
    }

    {
      name: "doctor --strict fails outside a repository"
      run: {|ctx|
        let dir = ($ctx.dir | path join "plain")
        mkdir $dir
        assert-ok (jj-vet $dir [doctor]) "doctor alone passes there"
        let r = (jj-vet $dir [doctor --strict])
        assert-fails $r "with --strict it fails"
        assert-in "not inside a jj or git repository" $r.out "saying why"
      }
    }

    {
      name: "--version prints jj-vet's release, and doctor names it too"
      run: {|ctx|
        let dir = ($ctx.dir | path join "plain")
        mkdir $dir
        let r = (jj-vet $dir [--version])
        assert-ok $r "--version passes outside any repository"
        assert-eq ($r.out | str trim) $"jj-vet (release)" "printing the name and the release alone"
        (assert-in $"jj-vet (release) at " (doctor-field (jj-vet $dir [doctor]).out "jj-vet")
          "and doctor's jj-vet line gives the same release")
      }
    }

    {
      name: "install --write refuses a config a dotfile manager owns"
      skip: {|ctx| symlink-unsupported $ctx.dir }
      run: {|ctx|
        let work = (jj-repo ($ctx.dir | path join "repo"))
        let real = ($ctx.dir | path join "generated.toml")
        let link = ($ctx.dir | path join "jj-config.toml")
        cp $env.JJ_CONFIG $real
        make-symlink $link $real

        with-env { JJ_CONFIG: $link } {
          let r = (jj-vet $work [install --write])
          assert-fails $r "install --write refuses"
          assert-in "is a symlink" ($r.out | unwrapped) "saying the file is generated"
          assert-in "install --format nix" ($r.out | unwrapped) "and what to do instead"
          (assert-ok (jj-vet $work [install --write --repo])
            "while --write --repo writes into the repository's configuration, which is no link")
        }
        assert-not-in "aliases" (open --raw $real) "nothing was written through the link"
      }
    }

    {
      name: "completions declares the two aliases under the names given"
      run: {|ctx|
        let work = (jj-repo ($ctx.dir | path join "repo"))

        let default = (jj-vet $work [completions nushell])
        assert-ok $default "completions nushell passes"
        assert-in 'export extern "jj vet"' $default.out "it declares jj vet"
        assert-in 'export extern "jj push"' $default.out "and jj push"

        let renamed = (jj-vet $work [completions nushell --vet-alias check --push-alias publish])
        assert-in 'export extern "jj check"' $renamed.out "--vet-alias renames the first"
        assert-in 'export extern "jj publish"' $renamed.out "--push-alias the second"
        assert-not-in 'export extern "jj vet"' $renamed.out "and the default names are gone"

        let file = ($ctx.dir | path join "completions.nu")
        $default.out | save --force --raw $file
        let loaded = (^$nu.current-exe --no-config-file -c $"source '($file)'" | complete)
        assert-eq $loaded.exit_code 0 "what it prints is a file nushell will source"

        let other = (jj-vet $work [completions fish])
        assert-fails $other "another shell is refused"
        assert-in "jj-vet has no completions for fish" $other.out "naming it"
        assert-in "Only nushell is supported" $other.out "and the one that is"
      }
    }

    {
      name: "completion offers the stages and checks of the policy above the current directory"
      run: {|ctx|
        let work = (jj-policy-repo ($ctx.dir | path join "repo") ((header) + (passing-check) + (subject-gate)))
        let below = ($work | path join "deep" "below")
        mkdir $below

        let lib = ((entry) | path dirname | path join "lib" "complete.nu")
        let asked = ([
          $"use r#'($lib)'# *"
          "{"
          "  stages: (nu-complete jj-vet stage | get value)"
          "  checks: (nu-complete jj-vet check 'jj vet --only ' | get value)"
          "  rest: (nu-complete jj-vet check 'jj vet --only fine,' | get value)"
          "} | to json --raw"
        ] | str join "\n")
        cd $below
        let r = (^$nu.current-exe --no-config-file -c $asked | complete)
        assert-eq $r.exit_code 0 "the completers run with no repository command"
        let got = ($r.stdout | from json)
        assert-eq ($got.stages | sort) ["ci" "push"] "stages are those the policy names"
        assert-eq ($got.checks | sort) ["fine" "subject"] "checks are the policy's"
        assert-eq $got.rest ["fine,subject"] "and after a comma, the checks not yet named"

        let file = ($ctx.dir | path join "completions.nu")
        (jj-vet $work [completions nushell]).out | save --force --raw $file
        let attached = ([
          $"source r#'($file)'#"
          "scope commands | where name in ['jj vet' 'jj push' 'jj-vet vet']"
          "| each { |c| $c.signatures | values | first | where parameter_name in [stage only] | get completion }"
          "| flatten | uniq | sort | to json --raw"
        ] | str join "\n")
        let r = (^$nu.current-exe --no-config-file -c $attached | complete)
        (assert-eq ($r.stdout | from json) ["nu-complete jj-vet check" "nu-complete jj-vet stage"]
          "and the printed completions attach them to the aliases")
      }
    }

    {
      name: "run as a script, every command has the help it has in the module"
      run: {|ctx|
        let script = ([
          $"const ENTRY = r#'(entry)'#"
          "source $ENTRY"
          "use $ENTRY"
          "let module = (scope modules | where { |m| ($m.file | path expand) == ($ENTRY | path expand) } | first)"
          "let exported = ($module.commands | get name | where { |n| $n != $module.name })"
          "let wanted = ($exported ++ ($exported | each { |n| $'main ($n)' }))"
          "let found = (scope commands | where name in $wanted | each { |c| {"
          "  name: $c.name"
          "  description: $c.description"
          "  params: ($c.signatures | values | first | where parameter_type not-in [input output])"
          "} })"
          "{ exported: $exported, found: $found } | to json --raw"
        ] | str join "\n")
        let r = (^$nu.current-exe --no-config-file -c $script | complete)
        assert-eq $r.exit_code 0 "the module and the script load side by side"

        let got = ($r.stdout | from json)
        let by_name = ($got.found | reduce --fold {} { |c, acc| $acc | insert $c.name $c })
        for name in $got.exported {
          let command = ($by_name | get $name)
          let wrapper = ($by_name | get -o $"main ($name)")
          assert ($wrapper != null) $"($name) can be run as a script"
          assert ($command.description | is-not-empty) $"($name) has a description"
          assert-eq $wrapper.description $command.description $"main ($name) describes itself as ($name) does"
          assert-eq $wrapper.params $command.params $"main ($name) has the parameters of ($name)"
        }
      }
    }

    {
      name: "policy prints a file's policy with every default applied, with no repository"
      run: {|ctx|
        let dir = ($ctx.dir | path join "plain")
        mkdir $dir
        let file = ($dir | path join "jj-vet.toml")
        (header) + "[checks.message]\ncommand = \"true\"\ninput = \"description\"\n"
        | save --force --raw $file

        let r = (jj-vet $dir [policy $file --json])
        assert-ok $r "it needs no repository"
        let check = ($r.out | from json | get checks | first)
        assert-eq $check.stages ["push"] "a stage defaults to push"
        assert-eq $check.scope "each" "a description check visits every commit"
        assert-eq $check.workspace true "and needs no checkout"
        assert ($check.identity | is-not-empty) "each check carries its identity"

        assert-fails (jj-vet $dir [policy ($dir | path join "absent.toml")]) "a missing file is an error"
      }
    }

    {
      name: "doctor names what jj-ci left behind, and its rendered block stops a run"
      run: {|ctx|
        let work = (jj-policy-repo ($ctx.dir | path join "repo") ((header) + (passing-check)))
        (header) + (passing-check) | save --force --raw ($work | path join ".jj-ci.toml")
        mkdir ($work | path join ".jj" "jj-ci" "v1")

        let config = (jj-ok $work [config path --repo] | str trim)
        mkdir ($config | path dirname)
        ("# >>> jj-ci managed — generated from .jj-ci.toml >>>\n"
          + "fileset-aliases.OLD = \"all()\"\n# <<< jj-ci managed <<<\n")
        | save --force --raw $config

        let doctor = (jj-vet $work [doctor])
        assert-in ".jj-ci.toml" $doctor.out "doctor names the policy under its old name"
        assert-in ".jj/jj-ci" (slashes $doctor.out) "and the old state directory"
        assert-in "# <<< jj-ci managed <<<" $doctor.out "and which lines of the rendered block to delete"
        let strict = (jj-vet $work [doctor --strict])
        assert-fails $strict "doctor --strict fails on them"
        assert-in "jj-ci's policy under its old name" $strict.out "naming each"

        let r = (jj-vet $work [vet])
        assert-fails $r "a run refuses the old block rather than adding a colliding one"
        assert-in "jj-ci, jj-vet's former name" ($r.out | unwrapped) "and says whose block it is"
      }
    }

    {
      name: "an alias to a jj-vet kept in a folder named jj-ci is not jj-ci's"
      run: {|ctx|
        let copy = ($ctx.dir | path join "jj-ci")
        mkdir $copy
        for item in ["mod.nu" "commands" "lib"] { cp -r ((entry) | path dirname | path join $item) $copy }
        # The packaged tree comes out of the store read-only, and the case
        # directory has to be removable.
        if not (is-windows) { ^chmod -R u+w $copy }

        let work = (jj-repo ($ctx.dir | path join "repo"))
        let config = ($ctx.dir | path join "jj-config.toml")
        cp $env.JJ_CONFIG $config
        let run = {|args: list<string>|
          cd $work
          let r = (^$nu.current-exe --no-config-file ($copy | path join "mod.nu") ...$args | complete)
          { code: $r.exit_code, out: (($r.stdout + $r.stderr) | plain) }
        }

        with-env { JJ_CONFIG: $config } {
          assert-ok (do $run [install --write]) "the copy writes aliases naming its own folder"
          assert-in "jj-ci" (open --raw $config) "whose path holds jj-ci"
          let doctor = (do $run [doctor])
          assert-not-in "left by jj-ci" $doctor.out "and doctor does not take them for jj-ci's"
        }
      }
    }

    {
      name: "the package finds its own jj and git, with neither on PATH"
      skip: {|ctx| if (packaged) { null } else { "only the package names jj and git by store path" } }
      run: {|ctx|
        let work = (git-repo ($ctx.dir | path join "repo"))
        policy $work ((header) + (passing-check))
        git-commit $work "feat: policy"

        let nowhere = ($ctx.dir | path join "empty-path")
        mkdir $nowhere
        let r = (with-env { PATH: [$nowhere] } { jj-vet $work [vet] })
        assert-ok $r "a git repository is checked with nothing on PATH"
        assert ((verdict-of $r.out "fine") != "") "through jj-vet's own jj"
      }
    }

    {
      name: "the packaged Nushell module answers to jj-vet"
      skip: {|ctx| if (packaged) { null } else { "the source tree's directory is named for wherever it was cloned" } }
      run: {|ctx|
        let work = (jj-policy-repo ($ctx.dir | path join "repo") ((header) + (passing-check)))
        cd $work
        let module = (entry | path dirname)
        let r = (^$nu.current-exe --no-config-file -c $"use r#'($module)'#; jj-vet checks --json" | complete)
        assert-eq $r.exit_code 0 "`use` of the packaged directory loads"
        assert-eq ($r.stdout | from json | get check) ["fine"] "and its commands carry the jj-vet prefix"
        let v = (^$nu.current-exe --no-config-file -c $"use r#'($module)'#; jj-vet --version" | complete)
        assert-eq ($v.stdout | str trim) $"jj-vet (release)" "`jj-vet --version` answers from it too"
      }
    }
  ]
}

# The release in the lib/version.nu of the jj-vet under test.
def release []: nothing -> string {
  open --raw ((entry | path dirname) | path join "lib" "version.nu")
  | parse --regex 'export const VERSION = "(?<v>[^"]+)"'
  | get 0.v
}

def listed [work: string, stage: string]: nothing -> list<string> {
  let r = (jj-vet $work [checks $stage --json])
  if $r.code != 0 {
    error make --unspanned { msg: $"checks ($stage) --json failed:\n($r.out)" }
  }
  $r.out | from json | get check | sort
}
