#!/usr/bin/env bash
# install.sh - downloads and installs the icarus-mod-cli (imc) Linux binary from GitHub releases.
#
# One-liner:
#   curl -fsSL https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/main/install.sh | bash
#
# Options (with the one-liner: ... | bash -s -- <options>):
#   --dir <path>      Install folder (skips the location prompt; or set IMC_INSTALL_DIR)
#   --version <ver>   Install a specific release, e.g. 0.2.199 ("v" prefix optional)
#   --stable          Newest stable release instead of newest (incl. pre-release)
#   -h, --help        Show help
#
# Default release: newest published release (pre-releases included).
# Install folder prompt: 1) app folder (~/.local/bin)  2) current folder  3) custom path

set -euo pipefail

REPO="BananaAcid/icarus-mod-cli"
RELEASES_URL="https://github.com/${REPO}/releases"
API_BASE="https://api.github.com/repos/${REPO}"
UA="imc-installer"

VERSION=""
INSTALL_DIR="${IMC_INSTALL_DIR:-}"
STABLE=0

die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<EOF
Installs icarus-mod-cli (imc) for Linux (x64 / arm64) from GitHub releases.

Usage:
  curl -fsSL https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/main/install.sh | bash

Options:
  --dir <path>      Install folder (skips the location prompt; or set IMC_INSTALL_DIR)
  --version <ver>   Install a specific release, e.g. 0.2.199 ("v" prefix optional)
  --stable          Newest stable release instead of newest (incl. pre-release)
  -h, --help        Show this help

Pass options through the one-liner with:  ... | bash -s -- --dir ~/.local/bin

Install folder prompt choices:
  1) App folder: ~/.local/bin   (recommended)
  2) Current folder
  3) Custom path

Releases: ${RELEASES_URL}
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dir)
      [ $# -ge 2 ] || die "--dir needs a path"
      INSTALL_DIR="$2"
      shift 2
      ;;
    --dir=*)
      INSTALL_DIR="${1#*=}"
      shift
      ;;
    --version)
      [ $# -ge 2 ] || die "--version needs a value"
      VERSION="$2"
      shift 2
      ;;
    --version=*)
      VERSION="${1#*=}"
      shift
      ;;
    --stable)
      STABLE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown option: $1 (try --help)"
      ;;
  esac
done

# --- platform -------------------------------------------------------------------
os="$(uname -s 2>/dev/null || echo unknown)"
case "$os" in
  Linux) ;;
  Darwin) die "macOS is not supported (no macOS release is published)." ;;
  *) die "Unsupported OS: $os (releases: Linux x64, Linux arm64, Windows x64)" ;;
esac

machine="$(uname -m 2>/dev/null || echo unknown)"
case "$machine" in
  x86_64|amd64) arch_key="x64" ;;
  aarch64|arm64) arch_key="arm64" ;;
  *) die "Unsupported architecture: $machine (releases: Linux x64, Linux arm64)" ;;
esac

command -v curl >/dev/null 2>&1 || die "curl is required but was not found."
command -v awk >/dev/null 2>&1 || die "awk is required but was not found."

[ -n "${HOME:-}" ] || die "HOME is not set; pass --dir <path>."

APP_DIR="${HOME}/.local/bin"
ASSET_ZIP="imc-linux-${arch_key}.zip"
ASSET_BIN="imc-linux-${arch_key}"

# --- interactive helpers ------------------------------------------------------------
tty_available() {
  (exec < /dev/tty) 2>/dev/null && (exec > /dev/tty) 2>/dev/null
}

# prints the prompt to the terminal and echoes the typed line
read_tty() {
  local __ans=""
  printf '%s' "$1" > /dev/tty
  IFS= read -r __ans < /dev/tty || true
  __ans="${__ans%$'\r'}"
  printf '%s' "$__ans"
}

trim() {
  printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'
}

resolve_path() {
  local p="$1"
  p="$(trim "$p")"
  p="${p%\"}"; p="${p#\"}"
  p="${p%\'}"; p="${p#\'}"
  p="$(trim "$p")"
  case "$p" in
    "~") p="$HOME" ;;
    "~/"*) p="${HOME}/${p#\~/}" ;;
  esac
  case "$p" in
    /*) ;;
    *) p="${PWD}/${p}" ;;
  esac
  printf '%s' "$p"
}

choose_dir() {
  if [ -n "$INSTALL_DIR" ]; then
    resolve_path "$INSTALL_DIR"
    return 0
  fi
  if ! tty_available; then
    die "No terminal available to ask where to install. Pass --dir <path> (or set IMC_INSTALL_DIR)."
  fi
  local choice custom
  while :; do
    {
      printf '\nWhere should imc be installed?\n'
      printf '  1) App folder (recommended): %s\n' "$APP_DIR"
      printf '  2) Current folder:           %s\n' "$PWD"
      printf '  3) Custom path\n'
    } > /dev/tty
    choice="$(read_tty 'Choose 1-3 [1]: ')"
    choice="$(trim "$choice")"
    case "$choice" in
      ''|1)
        printf '%s' "$APP_DIR"
        return 0
        ;;
      2)
        printf '%s' "$PWD"
        return 0
        ;;
      3)
        custom="$(read_tty 'Enter install folder: ')"
        if [ -z "$(trim "$custom")" ]; then
          printf 'No path entered, please try again.\n' > /dev/tty
          continue
        fi
        resolve_path "$custom"
        return 0
        ;;
      *)
        printf 'Please enter 1, 2 or 3.\n' > /dev/tty
        ;;
    esac
  done
}

TARGET_DIR="$(choose_dir)"
[ -n "$TARGET_DIR" ] || die "No install folder selected."
if [ -e "$TARGET_DIR" ] && [ ! -d "$TARGET_DIR" ]; then
  die "Install path is a file, not a folder: $TARGET_DIR"
fi

# --- GitHub API / JSON helpers ------------------------------------------------------
api_get() {
  curl -fsSL -H "User-Agent: ${UA}" -H "Accept: application/vnd.github+json" "$1"
}

# Extract a string/number field value from compact JSON (first match).
json_field() {
  # $1 = json, $2 = key name
  printf '%s' "$1" | awk -v key="$2" '
    function field(s, k,   re, start, rest, q) {
      re = "\"" k "\"[ \t]*:[ \t]*\""
      if (!match(s, re)) return ""
      start = RSTART + RLENGTH
      rest = substr(s, start)
      q = index(rest, "\"")
      if (q == 0) return ""
      return substr(rest, 1, q - 1)
    }
    { print field($0, key); exit }
  '
}

# Extract the asset object fields (download URL + digest) for one asset name.
# Prints two lines: url=<...> and digest=<...>.
asset_fields() {
  # $1 = release json, $2 = asset name
  printf '%s' "$1" | awk -v want="$2" '
    function field(s, k,   re, start, rest, q) {
      re = "\"" k "\"[ \t]*:[ \t]*\""
      if (!match(s, re)) return ""
      start = RSTART + RLENGTH
      rest = substr(s, start)
      q = index(rest, "\"")
      if (q == 0) return ""
      return substr(rest, 1, q - 1)
    }
    {
      s = $0
      pat = "\"name\"[ \t]*:[ \t]*\"" want "\""
      if (!match(s, pat)) exit 2
      rest = substr(s, RSTART + RLENGTH)
      # limit to this asset object: next asset starts with another "name" field
      if (match(rest, "\"name\"[ \t]*:[ \t]*\"")) rest = substr(rest, 1, RSTART - 1)
      print "url=" field(rest, "browser_download_url")
      print "digest=" field(rest, "digest")
      exit 0
    }
  '
}

# --- resolve release ----------------------------------------------------------------
release_json=""
tag=""

if [ -n "$VERSION" ]; then
  ver="${VERSION#v}"
  ver="${ver#V}"
  [ -n "$ver" ] || die "Version is empty."
  for cand in "v${ver}" "${ver}"; do
    if release_json="$(api_get "${API_BASE}/releases/tags/${cand}" 2>/dev/null)"; then
      tag="$cand"
      break
    fi
  done
  [ -n "$release_json" ] || die "Release '${VERSION}' was not found (or GitHub API unreachable). See ${RELEASES_URL}"
elif [ "$STABLE" -eq 1 ]; then
  release_json="$(api_get "${API_BASE}/releases/latest" 2>/dev/null)" || die "No stable release has been published yet. Remove --stable to install the newest release (pre-releases included): ${RELEASES_URL}"
  tag="$(json_field "$release_json" "tag_name")"
else
  list_json="$(api_get "${API_BASE}/releases?per_page=5")" || die "Could not query GitHub releases (network error or API rate limit). See ${RELEASES_URL}"
  tag="$(json_field "$list_json" "tag_name")"
  [ -n "$tag" ] || die "No published release found: ${RELEASES_URL}"
  release_json="$(api_get "${API_BASE}/releases/tags/${tag}")" || die "Could not fetch release ${tag}. See ${RELEASES_URL}"
fi
tag="$(json_field "$release_json" "tag_name")"
[ -n "$tag" ] || die "Could not read the release tag from the GitHub API response."

asset_name=""
asset_meta=""
for cand in "$ASSET_ZIP" "$ASSET_BIN"; do
  if asset_meta="$(asset_fields "$release_json" "$cand" 2>/dev/null)"; then
    asset_name="$cand"
    break
  fi
done
if [ -z "$asset_name" ]; then
  die "Release ${tag} has no asset for Linux ${arch_key} (expected ${ASSET_ZIP} or ${ASSET_BIN})."
fi

asset_url="$(printf '%s\n' "$asset_meta" | awk -F= '$1=="url"{sub(/^url=/,""); print; exit}')"
asset_digest="$(printf '%s\n' "$asset_meta" | awk -F= '$1=="digest"{sub(/^digest=/,""); print; exit}')"
[ -n "$asset_url" ] || die "Could not find a download URL for ${asset_name} in release ${tag}."

mkdir -p "$TARGET_DIR" 2>/dev/null || die "Cannot create install folder: $TARGET_DIR"
TARGET_DIR="$(cd "$TARGET_DIR" && pwd -P)"
if [ ! -w "$TARGET_DIR" ]; then
  die "Install folder is not writable: $TARGET_DIR (choose another folder or fix permissions)."
fi

printf '\nRelease:  %s\nAsset:    %s\nInstall:  %s\n' "$tag" "$asset_name" "$TARGET_DIR"

# --- download / verify / extract ------------------------------------------------------
work="$(mktemp -d 2>/dev/null || mktemp -d -t imc-install)" || die "Could not create a temporary directory."
cleanup() { rm -rf "$work" 2>/dev/null || true; }
trap cleanup EXIT

archive="${work}/${asset_name}"
printf 'Downloading...\n'
curl -fsSL -H "User-Agent: ${UA}" -o "$archive" "$asset_url" || die "Download failed: ${asset_url}"

if [ -n "$asset_digest" ]; then
  case "$asset_digest" in
    sha256:*)
      want="$(printf '%s' "${asset_digest#sha256:}" | tr '[:upper:]' '[:lower:]')"
      got=""
      if command -v sha256sum >/dev/null 2>&1; then
        got="$(sha256sum "$archive" | awk '{print $1}')"
      elif command -v shasum >/dev/null 2>&1; then
        got="$(shasum -a 256 "$archive" | awk '{print $1}')"
      elif command -v openssl >/dev/null 2>&1; then
        got="$(openssl dgst -sha256 "$archive" | awk '{print $NF}')"
      fi
      if [ -z "$got" ]; then
        printf 'Warning: no SHA-256 tool found (sha256sum/shasum/openssl); skipping checksum verification.\n' >&2
      else
        got="$(printf '%s' "$got" | tr '[:upper:]' '[:lower:]')"
        [ "$got" = "$want" ] || die "SHA-256 mismatch for ${asset_name} (expected ${want}, got ${got}). Nothing was installed."
        printf 'Checksum OK (SHA-256).\n'
      fi
      ;;
    *)
      printf 'Warning: unknown digest format (%s); skipping checksum verification.\n' "$asset_digest" >&2
      ;;
  esac
else
  printf 'No SHA-256 digest published for this asset; skipping checksum verification.\n'
fi

extract_dir="${work}/extract"
mkdir -p "$extract_dir"
src_bin=""
case "$asset_name" in
  *.zip)
    if command -v unzip >/dev/null 2>&1; then
      unzip -q -o "$archive" -d "$extract_dir" || die "Failed to extract ${asset_name} with unzip."
    elif command -v python3 >/dev/null 2>&1; then
      python3 -m zipfile -e "$archive" "$extract_dir" || die "Failed to extract ${asset_name} with python3."
    elif command -v busybox >/dev/null 2>&1; then
      busybox unzip -q -o "$archive" -d "$extract_dir" || die "Failed to extract ${asset_name} with busybox."
    elif command -v bsdtar >/dev/null 2>&1; then
      bsdtar -xf "$archive" -C "$extract_dir" || die "Failed to extract ${asset_name} with bsdtar."
    else
      die "No ZIP extractor found (need unzip, python3, busybox or bsdtar)."
    fi
    for cand in "$extract_dir/imc" "$extract_dir/$ASSET_BIN"; do
      if [ -f "$cand" ]; then src_bin="$cand"; break; fi
    done
    if [ -z "$src_bin" ]; then
      for f in "$extract_dir"/*; do
        [ -f "$f" ] || continue
        if [ "$(head -c 4 "$f" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = "7f454c46" ]; then
          src_bin="$f"
          break
        fi
      done
    fi
    ;;
  *)
    cp "$archive" "$extract_dir/$asset_name"
    src_bin="$extract_dir/$asset_name"
    ;;
esac
[ -n "$src_bin" ] && [ -f "$src_bin" ] || die "No imc binary found inside ${asset_name}."

magic="$(head -c 4 "$src_bin" 2>/dev/null | od -An -tx1 | tr -d ' \n')"
[ "$magic" = "7f454c46" ] || die "Downloaded file is not a Linux executable (no ELF header). Nothing was installed."

# --- install ----------------------------------------------------------------------------
target_bin="${TARGET_DIR}/imc"
staged="${TARGET_DIR}/imc.new.$$"
cp "$src_bin" "$staged" || die "Could not write to ${TARGET_DIR}."
chmod 0755 "$staged" || { rm -f "$staged"; die "Could not mark ${staged} executable."; }
mv -f "$staged" "$target_bin" || { rm -f "$staged"; die "Could not replace ${target_bin}."; }

for lic in LICENSE THIRD-PARTY-NOTICES.md; do
  if [ -f "${extract_dir}/${lic}" ]; then
    cp -f "${extract_dir}/${lic}" "${TARGET_DIR}/${lic}" 2>/dev/null || true
  fi
done

# --- PATH / summary -----------------------------------------------------------------------
ver_out="$("$target_bin" -v 2>/dev/null | head -n 1 || true)"
printf '\nInstalled imc %s to %s\n' "$ver_out" "$target_bin"

case ":${PATH}:" in
  *":${TARGET_DIR}:"*) ;;
  *)
    if [ "$TARGET_DIR" = "$APP_DIR" ]; then
      printf 'Note: %s is not on your PATH. Add it to your shell profile:\n' "$APP_DIR"
      printf '  export PATH="%s:$PATH"\n' "$APP_DIR"
    else
      printf 'Note: %s is not on your PATH. Run imc with its full path, or add the folder to PATH yourself.\n' "$TARGET_DIR"
    fi
    ;;
esac

printf '\nNext steps:\n'
printf '  1. Open a new terminal (if the folder was added to PATH) and run: imc setup all\n'
printf '  2. Update later with: imc update latest --pre-release\n'
printf '     or re-run this installer. Releases: %s\n' "$RELEASES_URL"
