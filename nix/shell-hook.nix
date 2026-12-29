{
  runCommand,
  jj-vet,
  jujutsu,
  git,
}:

# The package's shellHook, run as a devShell would run it on starting: in a git
# repository it writes the hooks, in a jj one it sets the aliases for that
# repository alone, and the second start of either says nothing.
runCommand "jj-vet-shell-hook"
  {
    nativeBuildInputs = [
      jujutsu
      git
    ];
  }
  ''
    export HOME=$TMPDIR/home
    export XDG_CONFIG_HOME=$HOME/.config
    export JJ_USER=tests JJ_EMAIL=tests@jj-vet.invalid
    mkdir -p "$XDG_CONFIG_HOME"

    git init --quiet "$TMPDIR/git-repo"
    cd "$TMPDIR/git-repo"
    ${jj-vet.shellHook}
    test -x .git/hooks/pre-push
    test -x .git/hooks/commit-msg
    grep -q '${jj-vet}/share/jj-vet/mod.nu' .git/hooks/pre-push
    again=$(${jj-vet.shellHook} 2>&1)
    test -z "$again"

    jj git init "$TMPDIR/jj-repo"
    cd "$TMPDIR/jj-repo"
    ${jj-vet.shellHook}
    jj config list --repo aliases.vet | grep -q '${jj-vet}/share/jj-vet/mod.nu'
    jj config list --repo aliases.push | grep -q '${jj-vet}/share/jj-vet/mod.nu'
    again=$(${jj-vet.shellHook} 2>&1)
    test -z "$again"

    touch $out
  ''
