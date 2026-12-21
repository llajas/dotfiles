#!/usr/bin/env bash
set +x
set -euo pipefail
# The private item ID opts in; never prompt during an unattended apply.
[[ -n ${DOTFILES_AUTOMATION_ITEM:-} && $(hostname -s) == mt-silver ]] || exit 0
umask 077
fail() { echo "[chezmoi] $1" >&2; exit 1; }
base=$HOME/.config/op
dest=$base/automation
[[ -d $base && ! -L $base && -O $base && $(stat -c %a "$base") == 700 ]] || fail 'Expected private ~/.config/op (0700).'
if [[ -e $dest || -L $dest ]]; then
  [[ -d $dest && ! -L $dest && -O $dest && $(stat -c %a "$dest") == 700 ]] || fail 'Unsafe automation directory.'
  f=$dest/token
  [[ -f $f && ! -L $f && -O $f && -s $f && $(stat -c %a "$f") == 600 ]] || fail 'Incomplete or unsafe enrollment; repair manually.'
  exit 0
fi
[[ -z ${OP_CONNECT_HOST-}${OP_CONNECT_TOKEN-}${OP_SERVICE_ACCOUNT_TOKEN-} ]] || fail 'Use personal op without automation variables.'
[[ $DOTFILES_AUTOMATION_ITEM =~ ^[a-z2-7]{26}$ ]] || fail 'Expected a personal item ID.'
unset token
token=$(op item get "$DOTFILES_AUTOMATION_ITEM" --fields label=credential --reveal --cache=false 2>/dev/null) || fail 'Check personal op sign-in and the credential field.'
[[ $token == ops_?* && $token != *[[:space:]]* ]] || fail 'Invalid service account token.'
(
  unset OP_SESSION OP_ACCOUNT "${!OP_SESSION_@}"
  export OP_SERVICE_ACCOUNT_TOKEN="$token"
  op vault list --format=json --cache=false
) 2>/dev/null | jq -se 'length == 1 and (.[0] | type == "array" and (map(.name) | sort) == ["dotfiles","homelab"])' >/dev/null 2>&1 || fail 'Expected service access to only dotfiles and homelab.'
stage=$(mktemp -d "$base/.enroll.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
printf '%s' "$token" > "$stage/token"
mv -nT -- "$stage" "$dest"
[[ ! -d $stage ]] || fail 'Concurrent enrollment; nothing replaced.'
trap - EXIT
echo '[chezmoi] Enrolled mt-silver: dotfiles and homelab visible.'
