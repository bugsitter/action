#!/bin/sh
# Installs the Bugsitter command line and its browser on a GitHub Actions runner (Linux or macOS).
#   BUGSITTER_VERSION: 2 (the newest 2.x), 2.6 (the newest 2.6.x), 2.6.2 (exactly), or latest
#   BUGSITTER_BROWSER: true to also download the browser checks use (and Chromium's libraries on Linux)
#   GITHUB_TOKEN: optional, so looking up releases isn't rate limited
set -eu
REPO="danielwanja/bugsitter-releases"
DIR="${RUNNER_TOOL_CACHE:-$HOME/.local}/bugsitter/bin"
fail() { echo "::error title=Bugsitter::$*"; exit 1; }

case "$(uname -s)" in
  Linux | Darwin) ;;
  *) fail "Bugsitter runs on Linux and macOS runners (this one is $(uname -s))." ;;
esac

want="${BUGSITTER_VERSION:-2}"
case "$want" in
  [0-9]*.[0-9]*.[0-9]*) version="$want" ;;
  latest | "" | [0-9]* | [0-9]*.[0-9]*)
    if [ "$want" = latest ] || [ -z "$want" ]; then prefix=""; else prefix="$want."; fi
    if [ -n "${GITHUB_TOKEN:-}" ]; then auth="Authorization: Bearer $GITHUB_TOKEN"; else auth="X-No-Auth: 1"; fi
    # Releases come newest first; command-line releases are tagged cli-v<version>.
    version=$(curl -fsSL -H "$auth" -H "Accept: application/vnd.github+json" \
      "https://api.github.com/repos/$REPO/releases?per_page=50" |
      sed -n 's/.*"tag_name": *"cli-v\([0-9][0-9.]*\)".*/\1/p' |
      awk -v p="$prefix" 'index($0, p) == 1 { print; exit }')
    [ -n "$version" ] || fail "No Bugsitter release matches version '$want' (github.com/$REPO/releases)."
    ;;
  *) fail "version '$want' isn't a version: use 2, 2.6, 2.6.2 or latest." ;;
esac

if [ -x "$DIR/bugsitter" ] && [ "$("$DIR/bugsitter" --version 2>/dev/null)" = "$version" ]; then
  echo "Bugsitter $version is already installed."
else
  case "$(uname -s)" in Darwin) os=apple-darwin ;; *) os=unknown-linux-gnu ;; esac
  case "$(uname -m)" in arm64 | aarch64) arch=aarch64 ;; x86_64 | amd64) arch=x86_64 ;; *) fail "unsupported processor $(uname -m)" ;; esac
  name="bugsitter-${version}-${arch}-${os}"
  url="https://github.com/$REPO/releases/download/cli-v${version}/${name}.tar.gz"
  tmp=$(mktemp -d)
  echo "Downloading Bugsitter ${version} (${arch}-${os})"
  curl -fsSL "$url" -o "$tmp/$name.tar.gz" || fail "Download failed: $url"
  if curl -fsSL "$url.sha256" -o "$tmp/sum" 2>/dev/null; then
    want=$(cut -d' ' -f1 "$tmp/sum")
    if command -v sha256sum >/dev/null; then got=$(sha256sum "$tmp/$name.tar.gz" | cut -d' ' -f1); else got=$(shasum -a 256 "$tmp/$name.tar.gz" | cut -d' ' -f1); fi
    [ "$want" = "$got" ] || fail "Checksum mismatch for $name.tar.gz"
  fi
  tar -xzf "$tmp/$name.tar.gz" -C "$tmp"
  mkdir -p "$DIR"
  for f in bugsitter bugsitter-engine bugsitter-tui; do install -m 755 "$tmp/$name/$f" "$DIR/$f"; done
  rm -rf "$tmp"
  echo "Installed Bugsitter $("$DIR/bugsitter" --version) in $DIR."
fi
echo "$DIR" >> "$GITHUB_PATH"
echo "version=$version" >> "$GITHUB_OUTPUT"

if [ "${BUGSITTER_BROWSER:-true}" = true ]; then
  "$DIR/bugsitter" setup --with-deps
fi
