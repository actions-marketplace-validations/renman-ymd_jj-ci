{
  lib,
  runCommand,
  jj-vet,
  jujutsu,
  git,
  nushell,
  group,
}:

# One group of the regression suite, run against the package: jj, git and nu
# on PATH build the throwaway repositories, and every run of jj-vet is the
# packaged mod.nu, whose jj and git are named by store path.
runCommand "jj-vet-tests-${group}"
  {
    nativeBuildInputs = [
      jujutsu
      git
      nushell
    ];
    src = lib.fileset.toSource {
      root = ../.;
      fileset = ../tests;
    };
  }
  ''
    export HOME=$TMPDIR/home
    mkdir -p "$HOME"
    export JJ_VET_TEST_ENTRY=${jj-vet}/share/jj-vet/mod.nu
    nu --no-config-file "$src/tests/run.nu" "${group}/"
    touch $out
  ''
