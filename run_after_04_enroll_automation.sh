#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077
fail() { echo "[chezmoi] $1" >&2; exit 1; }
# Never prompt from chezmoi. Preserve the original unattended bastion opt-in.
if (( $# == 0 )); then
  [[ -n ${DOTFILES_AUTOMATION_ITEM:-} ]] || exit 0
elif [[ $# != 1 || $1 != --enroll ]]; then
  fail 'Usage: bash run_after_04_enroll_automation.sh --enroll'
fi
machine=$(hostname -s) || fail 'Cannot determine hostname.'
[[ -n $machine ]] || fail 'Empty hostname.'
expected='["dotfiles"]'
if [[ $machine == mt-silver ]]; then
  expected='["dotfiles","homelab"]'
elif (( $# == 0 )); then
  exit 0
fi
base=$HOME/.config/op
dest=$base/automation
[[ -d $base && ! -L $base && -O $base && $(stat -c %a "$base") == 700 ]] || fail 'Expected private ~/.config/op (0700).'
if [[ -e $dest || -L $dest ]]; then
  [[ -d $dest && ! -L $dest && -O $dest && $(stat -c %a "$dest") == 700 ]] || fail 'Unsafe automation directory.'
  f=$dest/token
  [[ -f $f && ! -L $f && -O $f && -s $f && $(stat -c %a "$f") == 600 ]] || fail 'Incomplete or unsafe enrollment; repair manually.'
  echo "[chezmoi] Already enrolled; no changes."
  exit 0
fi
[[ -z ${OP_CONNECT_HOST-}${OP_CONNECT_TOKEN-}${OP_SERVICE_ACCOUNT_TOKEN-} ]] || fail 'Use personal op without automation variables.'
if (( $# )); then
  printf 'Expected vaults: %s. Personal item ID (not token): ' "$expected" >&2
  IFS= read -rs DOTFILES_AUTOMATION_ITEM || fail 'Missing item ID.'
  printf '\n' >&2
fi
[[ $DOTFILES_AUTOMATION_ITEM =~ ^[a-z2-7]{26}$ ]] || fail 'Expected a personal item ID.'
unset token
token=$(op item get "$DOTFILES_AUTOMATION_ITEM" --fields label=credential --reveal --cache=false 2>/dev/null) || fail 'Check personal op sign-in and the credential field.'
[[ $token == ops_?* && $token != *[[:space:]]* ]] || fail 'Invalid service account token.'
(
  unset OP_SESSION OP_ACCOUNT "${!OP_SESSION_@}"
  export OP_SERVICE_ACCOUNT_TOKEN="$token"
  op vault list --format=json --cache=false
) 2>/dev/null | jq -se --argjson expected "$expected" 'length == 1 and (.[0] | type == "array" and (map(.name) | sort) == $expected)' >/dev/null 2>&1 || fail "Expected service vaults: $expected."
stage=$(mktemp -d "$base/.enroll.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
printf '%s' "$token" > "$stage/token"
# Keep the no-personal-fallback policy even if the token directory is lost.
marker=$base/automation-required
if [[ ! -e $marker && ! -L $marker ]]; then
  (set -C; : > "$marker")
fi
[[ -f $marker && ! -L $marker && -O $marker ]] || fail 'Unsafe automation marker.'
mv -nT -- "$stage" "$dest"
[[ ! -d $stage ]] || fail 'Concurrent enrollment; nothing replaced.'
trap - EXIT
echo "[chezmoi] Enrolled. Visible vaults: $expected."
