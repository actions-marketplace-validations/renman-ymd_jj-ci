#!/usr/bin/env bash
# Put jj and nushell on PATH for the steps that follow.
#
# Release archives rather than a package manager or another action: both
# projects publish static builds for every runner platform, Windows included,
# so this needs no toolchain, no cache warm-up and no third party.
set -euo pipefail

# jj run --ignore-changes and --passthrough, which the runner depends on.
JJ_MINIMUM=0.44.0

JJ_VERSION=${JJ_VERSION:-latest}
NU_VERSION=${NU_VERSION:-latest}
INSTALL_DIR=${INSTALL_DIR:-$RUNNER_TEMP/jj-vet-tools}

# Git Bash on a Windows runner takes C:\ paths in a file name but not in PATH,
# where the drive's colon reads as a separator, and GITHUB_PATH wants them back.
if command -v cygpath >/dev/null 2>&1; then
  INSTALL_DIR=$(cygpath -u "$INSTALL_DIR")
fi

die() {
  printf '::error::%s\n' "$*" >&2
  exit 1
}

native_path() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -w "$1"; else printf '%s' "$1"; fi
}

# Release assets for both projects are named by the Rust target triple. The
# runner's own variables come first: on an arm64 Windows runner, Git Bash may
# be an x64 build, and uname would then report the CPU it emulates.
target_triple() {
  local os arch
  os=${RUNNER_OS:-$(uname -s)}
  arch=${RUNNER_ARCH:-$(uname -m)}
  case "$os" in
    Linux)
      case "$arch" in
        X64 | x86_64 | amd64) printf 'x86_64-unknown-linux-musl' ;;
        ARM64 | aarch64 | arm64) printf 'aarch64-unknown-linux-musl' ;;
        *) die "unsupported CPU on this Linux runner: $arch" ;;
      esac
      ;;
    macOS | Darwin)
      case "$arch" in
        X64 | x86_64) printf 'x86_64-apple-darwin' ;;
        ARM64 | arm64) printf 'aarch64-apple-darwin' ;;
        *) die "unsupported CPU on this macOS runner: $arch" ;;
      esac
      ;;
    Windows | MINGW* | MSYS* | CYGWIN*)
      case "$arch" in
        X64 | x86_64 | amd64) printf 'x86_64-pc-windows-msvc' ;;
        ARM64 | aarch64 | arm64) printf 'aarch64-pc-windows-msvc' ;;
        *) die "unsupported CPU on this Windows runner: $arch" ;;
      esac
      ;;
    *)
      die "no jj and nushell builds for this runner: $os $arch"
      ;;
  esac
}

# Windows releases are zips of an .exe, every other one a tarball.
archive_ext() {
  case "$1" in *windows*) printf 'zip' ;; *) printf 'tar.gz' ;; esac
}

exe_suffix() {
  case "$1" in *windows*) printf '.exe' ;; *) printf '' ;; esac
}

# The binary is found by name, wherever in the archive it sits: nushell's
# unpacks into a directory of its own, jj's does not.
unpack_binary() {
  local archive=$1 name=$2 dest=$3 dir found
  dir=$(dirname "$archive")/unpacked
  mkdir -p "$dir"
  case "$archive" in
    *.zip)
      powershell -NoProfile -NonInteractive -Command \
        "Expand-Archive -LiteralPath '$(native_path "$archive")' -DestinationPath '$(native_path "$dir")' -Force"
      ;;
    *) tar -xzf "$archive" -C "$dir" ;;
  esac
  found=$(find "$dir" -type f -name "$name" | head -n 1)
  [ -n "$found" ] || die "no $name in $archive"
  install -m 0755 "$found" "$dest"
}

fetch() {
  local url=$1 dest=$2
  curl --fail --silent --show-error --location \
    --retry 3 --retry-delay 2 --output "$dest" "$url"
}

# The asset names carry the version, so the /releases/latest/download/ redirect
# cannot be used and the tag has to be read first.
latest_tag() {
  local repo=$1 url body
  url="https://api.github.com/repos/$repo/releases/latest"
  if [ -n "${GH_TOKEN:-}" ]; then
    body=$(curl --fail --silent --show-error --location --retry 3 --retry-delay 2 \
      --header "Authorization: Bearer $GH_TOKEN" "$url")
  else
    body=$(curl --fail --silent --show-error --location --retry 3 --retry-delay 2 "$url")
  fi
  printf '%s' "$body" |
    sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' |
    head -n 1
}

# Both projects tag as x.y.z, jj with a leading v and nushell without; the
# inputs accept either spelling.
resolve_version() {
  local repo=$1 want=$2 tag
  if [ "$want" = latest ]; then
    tag=$(latest_tag "$repo") || die "could not read the latest release of $repo"
    [ -n "$tag" ] || die "could not read the latest release of $repo"
  else
    tag=$want
  fi
  printf '%s' "${tag#v}"
}

install_jj() {
  local version=$1 triple=$2 tmp ext exe
  ext=$(archive_ext "$triple")
  exe=$(exe_suffix "$triple")
  tmp=$(mktemp -d)
  fetch "https://github.com/jj-vcs/jj/releases/download/v${version}/jj-v${version}-${triple}.${ext}" \
    "$tmp/jj.${ext}" || die "no jj $version build for $triple"
  unpack_binary "$tmp/jj.${ext}" "jj${exe}" "$INSTALL_DIR/jj${exe}"
  rm -rf "$tmp"
}

install_nu() {
  local version=$1 triple=$2 tmp ext exe
  ext=$(archive_ext "$triple")
  exe=$(exe_suffix "$triple")
  tmp=$(mktemp -d)
  fetch "https://github.com/nushell/nushell/releases/download/${version}/nu-${version}-${triple}.${ext}" \
    "$tmp/nu.${ext}" || die "no nushell $version build for $triple"
  unpack_binary "$tmp/nu.${ext}" "nu${exe}" "$INSTALL_DIR/nu${exe}"
  rm -rf "$tmp"
}

# True when $1 is older than $2.
older_than() {
  [ "$(printf '%s\n%s\n' "$1" "$2" | sort -t. -k1,1n -k2,2n -k3,3n | head -n 1)" = "$1" ] &&
    [ "$1" != "$2" ]
}

main() {
  local triple jj_version nu_version
  triple=$(target_triple)
  mkdir -p "$INSTALL_DIR"

  if [ "$JJ_VERSION" = preinstalled ]; then
    command -v jj >/dev/null || die "jj-version is 'preinstalled' but jj is not on PATH"
  else
    jj_version=$(resolve_version jj-vcs/jj "$JJ_VERSION")
    install_jj "$jj_version" "$triple"
  fi

  if [ "$NU_VERSION" = preinstalled ]; then
    command -v nu >/dev/null || die "nu-version is 'preinstalled' but nu is not on PATH"
  else
    nu_version=$(resolve_version nushell/nushell "$NU_VERSION")
    install_nu "$nu_version" "$triple"
  fi

  native_path "$INSTALL_DIR" >>"$GITHUB_PATH"
  printf '\n' >>"$GITHUB_PATH"
  export PATH="$INSTALL_DIR:$PATH"

  local have
  have=$(jj --version | awk '{ print $2 }')
  if older_than "$have" "$JJ_MINIMUM"; then
    die "jj $have is older than the $JJ_MINIMUM jj-vet needs (jj run --ignore-changes, --passthrough)"
  fi

  printf 'jj  %s\n' "$have"
  printf 'nu  %s\n' "$(nu --version)"
}

main "$@"
