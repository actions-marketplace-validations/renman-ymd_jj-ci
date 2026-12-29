{ lib, package }:

{
  # A repository's source without its version control: `.jj/` changes with every
  # jj operation, and a source that changes rebuilds every check.
  source =
    path:
    lib.cleanSourceWith {
      src = path;
      filter =
        name: _type:
        !(builtins.elem (baseNameOf name) [
          ".jj"
          ".git"
        ]);
    };

  # One stage of a policy as flake checks: an attribute set of derivations, one
  # per check, each of which runs that check with jj-vet itself over the whole
  # source, as `jj-vet vet --here --strict` does in a working copy.
  #
  # The policy is read by jj-vet, through import from derivation, so its
  # defaults are jj-vet's own. Left out: description checks, since a build has
  # no commit message, and anything the caller excludes. A build has no parent
  # to compare its tree with, so `paths` is matched against every file in it;
  # a skip for any other reason fails the check, as under --strict.
  # `[bootstrap]` never runs, since a Linux build has no network: `setup` is
  # where the caller brings dependencies in instead.
  checks =
    {
      pkgs,
      src, # the repository, ideally through `source`
      stage ? "ci",
      policy ? "jj-vet.toml", # relative to src
      toolchain ? null, # the devShell the policy names; its packages are on PATH
      setup ? "", # shell run in the copy before the check
      exclude ? [ ], # check names to leave out
    }:
    let
      jj-vet = package pkgs;

      # The policy names its own file, a store path, which fromJSON refuses to
      # read; only names and stages are taken from it, so the reference can go.
      read = builtins.fromJSON (
        builtins.unsafeDiscardStringContext (
          builtins.readFile (
            pkgs.runCommand "jj-vet-policy.json" { nativeBuildInputs = [ jj-vet ]; } ''
              export HOME=$TMPDIR
              jj-vet policy ${src}/${policy} --json > $out
            ''
          )
        )
      );

      exported = builtins.filter (
        c:
        c.enabled && builtins.elem stage c.stages && c.input == "files" && !(builtins.elem c.name exclude)
      ) read.checks;

      tools =
        if toolchain == null then
          [ ]
        else
          (toolchain.nativeBuildInputs or [ ])
          ++ (toolchain.buildInputs or [ ])
          ++ (toolchain.propagatedBuildInputs or [ ]);

      check =
        c:
        pkgs.runCommand "jj-vet-${lib.strings.sanitizeDerivationName c.name}"
          {
            nativeBuildInputs = [
              jj-vet
              pkgs.jujutsu
            ]
            ++ tools;
          }
          ''
            export HOME=$TMPDIR/home
            export JJ_CONFIG=$TMPDIR/jj-config.toml
            mkdir -p "$HOME"
            printf '[user]\nname = "jj-vet"\nemail = "jj-vet@localhost"\n[git]\ncolocate = false\n' > "$JJ_CONFIG"

            cp -r ${src} work
            chmod -R u+w work
            cd work
            ${setup}
            jj git init --quiet

            jj-vet vet --vcs jj --stage ${lib.escapeShellArg stage} \
              --only ${lib.escapeShellArg c.name} --here --strict --no-cache
            touch $out
          '';
    in
    lib.listToAttrs (map (c: lib.nameValuePair c.name (check c)) exported);
}
