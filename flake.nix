{
  description = "Local checks for jj and git repositories: a pre-push gate and an on-demand CI runner";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;

      # The release this tree follows, from the one place jj-vet itself reads
      # it; main is ahead of the tag.
      release = builtins.head (
        builtins.match ''.*export const VERSION = "([^"]+)".*'' (builtins.readFile ./lib/version.nu)
      );
      date = builtins.match "(.{4})(.{2})(.{2}).*" self.lastModifiedDate;
      version = "${release}-unstable-${lib.concatStringsSep "-" date}";

      forAllSystems = lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      package = pkgs: pkgs.callPackage ./nix/package.nix { inherit version; };
    in
    {
      overlays.default = final: _prev: { jj-vet = package final; };

      packages = forAllSystems (system: {
        default = package nixpkgs.legacyPackages.${system};
      });

      apps = forAllSystems (system: {
        default = {
          type = "app";
          program = lib.getExe self.packages.${system}.default;
          meta.description = "Run jj-vet";
        };
      });

      # What jj-vet.toml's own checks need beyond jj, git and the nu running
      # them: its `toolchain`, so that shellcheck and Hugo come from here
      # wherever Nix does, and from PATH on Windows.
      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          ci = pkgs.mkShellNoCC {
            packages = [
              pkgs.shellcheck
              pkgs.hugo
            ];
            HUGO_THEMESDIR = pkgs.callPackage ./nix/hugo-themes.nix { };
          };
        }
      );

      # The regression suite against the package, one check per group of
      # tests/run.nu, so that they build in parallel and fail by name. A group
      # added there is run by CI's checks job either way, and belongs here too.
      checks = forAllSystems (
        system:
        {
          package = self.packages.${system}.default;
          shell-hook = nixpkgs.legacyPackages.${system}.callPackage ./nix/shell-hook.nix {
            jj-vet = self.packages.${system}.default;
          };
        }
        // lib.genAttrs' [ "git" "jj" "both" "policy" "setup" ] (
          group:
          lib.nameValuePair "tests-${group}" (
            nixpkgs.legacyPackages.${system}.callPackage ./nix/tests.nix {
              inherit group;
              jj-vet = self.packages.${system}.default;
            }
          )
        )
        # jj-vet.toml's own ci stage, through the export it offers everyone
        # else. Its `tests` check is the suite, already a check per group above.
        # `site` is left out because Hextra downloads its search library while
        # Hugo builds, and a sandboxed build has no network.
        // lib.mapAttrs' (name: lib.nameValuePair "vet-${name}") (
          self.lib.checks {
            pkgs = nixpkgs.legacyPackages.${system};
            src = self.lib.source ./.;
            toolchain = self.devShells.${system}.ci;
            exclude = [
              "tests"
              "site"
            ];
          }
        )
      );

      # lib.checks turns one stage of a policy into flake checks; lib.source is
      # the source to hand it. See docs/how-to/nix.md.
      lib = import ./nix/lib.nix { inherit lib package; };

      homeModules.default = import ./nix/home-manager.nix { inherit version; };
    };
}
