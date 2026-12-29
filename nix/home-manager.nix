{ version }:

{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.jj-vet;
  exe = lib.getExe cfg.package;

  # Both options are nullable upstream, for a jj or a git installed some other
  # way.
  orNixpkgs = name: package: if package == null then pkgs.${name} else package;

  aliasCompletions = pkgs.runCommand "jj-vet-completions.nu" { } ''
    ${exe} completions nushell > $out
  '';

  # The completions come first: they also declare `jj-vet` itself, as an
  # external command, and the module loaded after them is what should answer
  # to that name.
  nushellConfig =
    lib.optional (
      cfg.jujutsu.enable && cfg.jujutsu.enableNushellCompletions
    ) "source ${aliasCompletions}"
    ++ lib.optional cfg.enableNushellIntegration "use ${cfg.package}/share/jj-vet";
in
{
  options.programs.jj-vet = {
    enable = lib.mkEnableOption "jj-vet, a pre-push gate and CI runner for jj and git repositories";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix {
        inherit version;
        jujutsu = orNixpkgs "jujutsu" config.programs.jujutsu.package;
        git = orNixpkgs "git" config.programs.git.package;
      };
      defaultText = lib.literalMD ''
        jj-vet, running `programs.jujutsu.package` and `programs.git.package`
      '';
      description = ''
        The jj-vet package to install. The default runs the jj and the git this
        configuration already installs, so that jj-vet and you never drive one
        repository with two versions of jj.
      '';
    };

    jujutsu = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = config.programs.jujutsu.enable;
        defaultText = lib.literalExpression "config.programs.jujutsu.enable";
        example = false;
        description = ''
          Whether to wire jj-vet into jj, by adding the `vet` and `push` aliases
          to its configuration, which is what gates `jj push`.

          Driving git needs nothing from this module: the gate is then the
          `pre-push` and `commit-msg` hooks, which `jj-vet install` writes into
          each repository.
        '';
      };

      enableNushellCompletions = lib.mkOption {
        type = lib.types.bool;
        default = true;
        example = false;
        description = ''
          Whether to give Nushell completions for the `jj vet` and `jj push`
          aliases. jj generates its own completions and cannot know about
          aliases.
        '';
      };
    };

    enableNushellIntegration = lib.hm.shell.mkNushellIntegrationOption {
      inherit config;
      extraDescription = ''
        Loads jj-vet as a Nushell module, so that `jj-vet vet`, `jj-vet doctor` and
        the others are native commands, with their own help and completions.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    programs.jujutsu.settings.aliases = lib.mkIf cfg.jujutsu.enable (
      lib.genAttrs [ "vet" "push" ] (command: [
        "util"
        "exec"
        "--"
        exe
        command
      ])
    );

    programs.nushell.extraConfig = lib.mkIf (nushellConfig != [ ]) (
      lib.concatStringsSep "\n" nushellConfig
    );
  };
}
