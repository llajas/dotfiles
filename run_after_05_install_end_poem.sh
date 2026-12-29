#!/bin/sh
set -eu

case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) arch=amd64; sha=f824121878c638e9cfe8b91b52745e09eb5010ddffaeed2654ecee9dacb64cd9 ;;
  Linux-aarch64) arch=arm64; sha=059df9aecca33484bc54e0b2b9ec1b75172dc724775ef77b815e4bd9e26e7127 ;;
  *) exit 0 ;;
esac

bin=$HOME/.local/bin/end-poem-tui
verified() { printf '%s  %s\n' "$sha" "$1" | sha256sum --check --status; }
if [ -x "$bin" ] && verified "$bin"; then exit 0; fi

mkdir -p "$HOME/.local/bin"
tmp=$(mktemp "$bin.XXXXXX")
trap 'rm -f "$tmp"' EXIT
url=https://git.lajas.tech/ops/end-poem-tui/releases/download/v0.1.0
if ! curl -qfsSL --proto '=https' --connect-timeout 5 --max-time 30 "$url/end-poem-tui-linux-$arch" -o "$tmp"; then
  echo 'end-poem-tui unavailable; retrying on next chezmoi apply' >&2
  exit 0
fi
verified "$tmp" || { echo 'end-poem-tui checksum mismatch' >&2; exit 1; }
chmod 755 "$tmp"
mv -fT "$tmp" "$bin"
