{
  lib,
  stdenvNoCC,
  makeWrapper,
  nushell,
  jujutsu,
  git,
  version,
}:

let
  # The oldest jj and Nushell jj-vet accepts when it runs, read from the file
  # it reads them from.
  floor =
    name:
    lib.concatStringsSep "." (
      builtins.match ''.*export const ${name} = \[([0-9]+) ([0-9]+) ([0-9]+)].*'' (
        builtins.readFile ../lib/version.nu
      )
    );
in

assert lib.assertMsg (lib.versionAtLeast jujutsu.version (floor "JJ_FLOOR"))
  "jj-vet needs jj ${floor "JJ_FLOOR"} or later for `jj run`, and was given ${jujutsu.version}";
assert lib.assertMsg (lib.versionAtLeast nushell.version (floor "NUSHELL_FLOOR"))
  "jj-vet needs Nushell ${floor "NUSHELL_FLOOR"} or later, and was given ${nushell.version}";

let
  jj = lib.getExe' jujutsu "jj";
  gitExe = lib.getExe' git "git";
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "jj-vet";
  inherit version;

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../mod.nu
      ../bin
      ../commands
      ../lib
    ];
  };

  strictDeps = true;
  nativeBuildInputs = [ makeWrapper ];
  buildInputs = [ nushell ];

  # jj-vet is reached three ways, and only the executable goes through a
  # wrapper: a git hook and the nushell module both run mod.nu directly, in
  # whatever PATH they are handed. Someone driving git has no jj on theirs, so
  # lib/tools.nu, which every call goes through, names the store paths.
  postPatch = ''
    substituteInPlace lib/tools.nu \
      --replace-fail 'export const JJ = "jj"' 'export const JJ = "${jj}"' \
      --replace-fail 'export const GIT = "git"' 'export const GIT = "${gitExe}"'

    if grep --recursive --line-number --extended-regexp '\^(jj|git)\b' mod.nu lib commands; then
      echo "jj-vet: the calls above bypass lib/tools.nu and would be looked up on PATH" >&2
      exit 1
    fi
  '';

  dontConfigure = true;
  dontBuild = true;

  # The directory is the nushell module, and its basename is the prefix of
  # every command in it.
  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/jj-vet
    cp -R mod.nu bin commands lib $out/share/jj-vet/

    makeWrapper $out/share/jj-vet/bin/jj-vet $out/bin/jj-vet \
      --prefix PATH : ${
        lib.makeBinPath [
          jujutsu
          git
        ]
      }

    runHook postInstall
  '';

  # A devShell's `shellHook`. Every time the shell starts, it points the jj
  # aliases of the repository, or its git hooks, at this jj-vet. A failure is
  # printed, and the shell starts all the same.
  passthru.shellHook = ''
    ${lib.getExe finalAttrs.finalPackage} install --write --repo --quiet || true
  '';

  meta = {
    description = "Pre-push gate and on-demand CI runner for jj and git repositories";
    homepage = "https://github.com/renman-ymd/jj-vet";
    license = lib.licenses.mit;
    mainProgram = "jj-vet";
    platforms = lib.platforms.linux ++ [ "aarch64-darwin" ];
  };
})
