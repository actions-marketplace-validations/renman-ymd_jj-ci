#!/usr/bin/env bash
# Decide whether this runner needs Nix installed: only when the policy names a
# devShell, the runner has no Nix yet, and the workflow has not turned it off.
# Where Nix cannot be installed, checks use PATH whatever the policy says.
#
# Writes `install=true` or `install=false` to $GITHUB_OUTPUT.
set -euo pipefail

cd "${WORKDIR:-.}"

decide() {
  if [ "${INPUT_NIX:-true}" != true ]; then
    echo "the nix input is false: checks run from PATH" >&2
    return 1
  fi
  # Nix publishes no installer for Windows, nor any more for Intel macOS.
  case "${RUNNER_OS:-}/${RUNNER_ARCH:-}" in
    Windows/* | macOS/X64) return 1 ;;
  esac
  if command -v nix >/dev/null 2>&1; then
    return 1
  fi

  local toolchain
  # shellcheck disable=SC2016 # $in is Nushell's, not the shell's
  toolchain=$(nu --no-config-file "$JJ_VET_ENTRY" policy --vcs git --json |
    nu --no-config-file --stdin -c '$in | from json | get -o toolchain | default ""')
  if [ -z "$toolchain" ]; then
    return 1
  fi
  echo "the policy names the devShell $toolchain: installing Nix" >&2
}

if decide; then
  printf 'install=true\n' >>"$GITHUB_OUTPUT"
else
  printf 'install=false\n' >>"$GITHUB_OUTPUT"
fi
