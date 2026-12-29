{ linkFarm, fetchFromGitHub }:

# The themes directory hugo.yaml's `theme` is looked up in, given to Hugo as
# HUGO_THEMESDIR by the ci devShell. Pinned here rather than as a flake input,
# so that flakes using jj-vet's do not lock a theme they never build.
linkFarm "jj-vet-hugo-themes" [
  {
    name = "hextra";
    path = fetchFromGitHub {
      owner = "imfing";
      repo = "hextra";
      rev = "v0.13.0";
      hash = "sha256-7wS2xUnpSkWfc0aJ9YBc7VasXZDS0m/xX3F0+cbZzeA=";
    };
  }
]
