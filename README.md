# Dotfile configuration

This repository contains my personal dotfiles, managed with [chezmoi](https://www.chezmoi.io/what-does-chezmoi-do). It automates the setup of my development environment across Linux and macOS, handling everything from shell configuration to CLI tools and editor plugins.

## Overview & Flow

There is a major split in how software is installed and managed in this repo:

- **Prebuilt binaries** are installed via the `.chezmoiexternal.yaml` file. This file defines all tools that can be downloaded as prebuilt binaries for your OS and architecture (e.g., fastfetch, cpufetch, gh, fzf, etc.). Most are extracted to `~/.local/bin` and made executable automatically. If a binary is not available for your platform, chezmoi will simply skip it—no errors will be thrown.
- **Packaged software** (anything not available as a prebuilt binary) is installed via an Ansible playbook. The list of such packages is defined in `.chezmoitemplates/packaged-software`, which is rendered into the playbook's variables. The playbook makes a best-effort attempt to install the correct package for your OS and package manager (e.g., apt, dnf, pacman, brew).

**chezmoi** is used to manage and apply all dotfiles, templates, and scripts. It ensures reproducibility and easy migration between machines.
**Templates** are used for files that require system-specific values (e.g., architecture, OS, usernames). These are rendered at apply-time.
**Quality of life tools** like oh-my-zsh, tmux, and neovim plugins are included and set up automatically.
**Ansible** is used for more complex provisioning, such as installing packages that are not available as a binary release as well as configuring system-wide settings. The playbook is triggered via a `run_onchange` script.

## 1Password Integration

Shell startup does not sign in or download secrets. `op` is the native personal CLI. Run `opLogin` in a private terminal when needed, then `op signout` when done. Never set global automation variables or use a personal session in an agent pane. `opFind` uses your personal session.

Keep non-secret NAS_ADDRESS, DOCKER_HOST and LIBVIRT_DEFAULT_URI in ~/.config/dotfiles/endpoints (one literal NAME=value per line, no quotes or export, directory 0700, file 0600). Never commit the file. Verify Docker and libvirt targets before writes.

### Enroll a new Linux machine (optional)

Shell startup needs no credentials. Use a separate service account per machine so it can be revoked independently. No hostname registration or global variables are needed.

1. Create `<machine>-automation` with **read only** on `dotfiles` and no other vaults, sharing or vault creation. Check grants in 1Password: vault listing verifies names, **not** permissions. Any process running as you can use this token, including from a browser shell.
2. Save the token in a concealed `credential` field on a new Personal item. Copy its **item ID**, not the token. Use a trusted private terminal with the personal CLI configured, Bash, GNU coreutils, `hostname`, jq and the updated Zsh helper. Review the local chezmoi source before signing in.
3. Run `opLogin && opEnroll`. Enter the item ID at the hidden prompt, then `op signout`. Check `opAuto vault list` after sign-out. Do not set `OP_SERVICE_ACCOUNT_TOKEN` or Connect variables globally.

Enrollment never replaces a token. For rotation move the old automation directory aside privately, enroll and verify before revoking the old credential. Keep `~/.config/op/automation-required` in place: it prevents tool lookups falling back to Personal if the token directory disappears. To retire, revoke the credential first; only remove the marker if you intend to restore personal lookups. Personal-only helpers like `kubeSetup` and `atuinSetup` still require a separate personal session.

### Existing mt-silver exception

Create `mt-silver-automation` with **read** on `dotfiles` and **read/write** on `homelab` only. Disable sharing and vault creation. Save the token in a concealed `credential` field in Personal. Any process running as your user can read the installed token and change homelab secrets. Keep the Kubernetes operator's Connect credentials separate.

In a private terminal run `opLogin`, then run just the hook (replace the ID, never supply a token):

```sh
DOTFILES_AUTOMATION_ITEM='<personal-item-id>' bash "$(chezmoi source-path)/run_after_04_enroll_automation.sh"
```

The same variable opts in during `chezmoi apply`. This environment opt-in skips other hosts. Explicit `opEnroll` on mt-silver uses the same two-vault check. Complete installs are skipped. It checks the two visible vault names, not write grants, before atomically installing `~/.config/op/automation/token` (0600 in a 0700 directory). Partial installs fail closed. On rotation move the old directory aside privately, re-enroll and verify before revoking the old token.

Apply only `~/.dotfiles/functions/opAll.zsh` for this migration. In a fresh pane check `opAuto vault list` and `opAuto read op://dotfiles/df-opencode/username >/dev/null`. Always pass `--vault homelab` for homelab item operations. Only `opAuto` supplies the token, in a subshell. On mt-silver, missing access never falls back to personal sign-in. Unenrolled workstations keep personal lookups. Keep the original Connect files for rollback until verified; never copy the service token into them.

Use opencode-remote under ~/ghq; the cluster owns MCP configuration. Set the built-in primary Website to the HTTPS base URL on each item. No duplicate URL field is needed. The client reads df-opencode (username, password). Other on-demand items: df-argocd and df-gitea (username, password), df-woodpecker (token), df-plex (Tautulli apiKey). Provision only separately approved client credentials. Never copy whole application items.

After personal login, kubeSetup installs a missing default kubeconfig. miscFetch stages ~/.dotfiles/misc.zsh.review for private review. Only after approval, install it with `ln ~/.dotfiles/misc.zsh.review ~/.dotfiles/misc.zsh` if the destination is absent. Run `atuinSetup` manually for initial history setup. Run `bash tests/check` from the source tree for offline tests.
Before switching, save private endpoints and keep your old shell open. Use a clean worktree at the reviewed revision. Preview only the affected files (Bash):

```bash
bash tests/check
mkdir -p "$HOME"/.config/opencode "$HOME"/.dotfiles/{exports,functions}
files=("$HOME"/.config/opencode/opencode.json "$HOME"/.dotfiles/exports/{genericExports,libvirt,kubeContext,opencodeRemote}.zsh "$HOME"/.dotfiles/functions/{opAll,opencodeRemote,argoLogin,newGiteaRepo,plex,woodpeckerCi}.zsh)
chezmoi --source "$PWD" apply --dry-run --exclude=scripts,externals "${files[@]}"
```

Back up those files privately, then repeat without `--dry-run`. Start a fresh pane. Verify `whence -w op opLogin opAuto opencode-remote` and check Docker and libvirt destinations before use. To roll back, restore the saved files and previous source revision before the next apply. Revoke only the new host token if retiring enrollment. On mt-silver, restore the previous helper to use the old Connect enrollment.

The host user can read the token. A read-only vault can contain write-capable service credentials. Check service permissions first. Argo login still passes its password as an argument and stores a CLI session. Do not provision it on an untrusted shared host.

## Atuin synchronization

Chezmoi installs Atuin, manages `~/.config/atuin/config.toml`, and initializes it
from `.zshrc`. Atuin requires TOML for this file; YAML is not supported.

The first Atuin account must be registered interactively:

```bash
atuin account register -u <username> -e <email>
atuin key --base64
```

The client 1Password item is referenced by UUID `yglyrfhshqaxip7k5lialv2m5u`.
Before registration, populate its `username`, `password`, and `email` fields.
Registration generates the encryption key; store the output of
`atuin key --base64` in that item's `key` field afterward. The encryption key is
required to decrypt history on every additional machine and cannot be recovered
from the server. Do not add these fields to the server database item because the
1Password operator synchronizes that entire item into Kubernetes.

After registration, run `opLogin` privately and then run the following command
for initial login, one-time import and synchronization:

```bash
atuinSetup
```

Atuin creates and migrates its local SQLite database automatically under
`~/.local/share/atuin`; the PostgreSQL database remains managed by Kubernetes.

## CloudKey temporary storage

On CloudKey devices whose kernel release contains `ui-qcom`, new interactive
Zsh sessions use `~/.cache/tmp` for `TMPDIR`, `TMP`, and `TEMP`. Chezmoi renders
this behavior only on those devices, so other Linux systems and macOS retain
their existing temporary-directory behavior. An explicitly supplied, nonempty
`TMPDIR` is preserved along with the existing `TMP` and `TEMP` values.

The directory is stored on the persistent `/home` filesystem, is owned by the
current user, and has mode `0700`. Interactive shells and child processes that
honor the standard temporary-directory variables use it; system services,
`sudo`, package caches, noninteractive Zsh invocations, and programs that use
`/tmp` explicitly are unchanged. No automatic cleanup is configured because
long-running sessions may still need temporary package installations.

After applying the dotfiles, start a fresh interactive Zsh session and verify
the configuration:

```bash
chezmoi apply
exec zsh
printf 'TMPDIR=%s\nTMP=%s\nTEMP=%s\n' "$TMPDIR" "$TMP" "$TEMP"
df -h "$TMPDIR"
stat -c 'owner=%U mode=%a path=%n' "$TMPDIR"
mktemp
node -e 'console.log(require("node:os").tmpdir())'
python3 -c 'import tempfile; print(tempfile.gettempdir())'
```

Check the installed Bun version before testing a new package invocation, then
confirm that its temporary installation appears below `$TMPDIR` rather than
`/tmp`:

```bash
bun --version
bunx cowsay temp-storage-check
find "$TMPDIR" -maxdepth 3 -print
```

The currently installed CloudKey build, `1.4.2+744846f84`, was verified to
keep `bunx` installations under `/tmp` even when `TMPDIR`, `TMP`, `TEMP`,
`BUN_TMPDIR`, `BUN_INSTALL`, and `BUN_INSTALL_CACHE_DIR` point into `/home`.
This build therefore falls under the explicit-`/tmp` exception above and must
be upgraded or replaced before `bunx` benefits from this setting.

Do not move or delete existing `/tmp` content automatically. Before manually
removing `/tmp/bunx-1000-oh-my-openagent@latest`, close all affected OpenCode
and OpenAgent sessions. The new `~/.cache/tmp` directory persists across
reboots; likewise, keep its stored files until sessions using them have
stopped.

To roll back, remove `dot_dotfiles/exports/temp.zsh.tmpl` through chezmoi,
apply the change, and start a fresh shell. Removing the export does not remove
stored temporary files.

## CloudKey remote OpenCode workspace

CloudKey devices whose kernel release contains `ui-qcom` mount the shared
OpenCode workspace from
`pkmn-box.johto.lajas.tech:/mnt/user/ghq` at `/home/red/ghq` using NFSv4. The
mount is declared persistently with systemd network-online ordering and an
`_netdev,nofail` policy, so boot does not fail when the NAS is unavailable.
Other hosts do not include the `ghq_nfs_mount` role in the rendered bootstrap
playbook.

The role deliberately refuses to mount over a non-empty unmounted directory,
a symlink, a non-directory, or an unexpected existing mount. It never runs
`rsync`, migrates files, or deletes local data. The one-time local-to-Unraid
sync must be completed and verified separately before this automation can
safely activate the mount.

If the role reports that `/home/red/ghq` is non-empty, stop affected OpenCode
sessions, finish and verify the separate sync, then preserve the local data by
renaming the directory manually. Create a new empty mountpoint before applying
chezmoi again. For example, choose a backup name appropriate to the migration:

```bash
mv /home/red/ghq /home/red/ghq.pre-nfs-backup
mkdir -m 0755 /home/red/ghq
sudo chown red:red /home/red/ghq
chezmoi apply
```

Do not remove the backup until the NFS copy and all active sessions have been
verified. After applying, require the exact source and filesystem type:

```bash
findmnt --mountpoint /home/red/ghq --noheadings --output SOURCE,FSTYPE
```

The expected output is:

```text
pkmn-box.johto.lajas.tech:/mnt/user/ghq nfs4
```

The CloudKey-specific upgrade repository remains responsible for destructive
device provisioning such as preparing `/dev/sda` and mounting `/home`. This
post-bootstrap NFS mount stays in dotfiles because it is applied after chezmoi
is installed, is independently reversible, and must be guarded against the
current contents of the user's workspace.

## Exceptions & Special Cases

- Some binaries are only available for certain architectures or OSes. The templates in `.chezmoiexternal.yaml` handle these cases, so unsupported binaries are skipped.
- Some files (like `onefetch`) are only installed on `amd64` systems, as upstream does not provide arm64 builds.
- The repo uses both direct file downloads and archive extraction, depending on how upstream distributes releases.
- Some scripts and templates use Go templating and chezmoi variables to adapt to your environment.

## Installation

1. [Install chezmoi](https://www.chezmoi.io/install/):

```bash
GITHUB_USERNAME=llajas
sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply $GITHUB_USERNAME
```

This will clone the repo, apply all dotfiles, download binaries, and run any provisioning scripts. You can re-apply at any time with `chezmoi apply`.

## Low RAM Hosts

Some hosts in my environment have very limited RAM (CloudKey-class devices, tiny ARM SBCs, lightweight VMs, etc).
When using chezmoi externals, certain large tools (e.g., argocd, opencode, helm, terraform, etc.) are downloaded during `chezmoi apply` / `chezmoi update`.

ChezMoi’s external downloader does not stream downloads — it performs a full `io.ReadAll(response.Body)`. This means:

- The entire file is loaded into RAM as a giant byte slice before it is written to disk.
- Large binaries (100–300MB+) can exceed available memory on small hosts.

When that happens, Go’s runtime triggers a hard failure: `fatal error: runtime: out of memory`. This is not a disk-space problem — it is pure RAM exhaustion caused by externally-managed binaries.

### 🧠 Why enabling swap fixes the issue

Linux uses swap as overflow space for RAM. Unlike a tmpfs or ramdisk (which consume RAM), swap extends virtual memory, allowing large allocations like ChezMoi’s `io.ReadAll` to succeed.

Adding a one-time, temporary 2GB swap file is enough to let ChezMoi complete even large external downloads.

#### Temporary swap creation (safe, fast, and non-persistent)

```bash
sudo fallocate -l 2G /home/swapfile
sudo chmod 600 /home/swapfile
sudo mkswap /home/swapfile
sudo swapon /home/swapfile
```

This:
- Allocates a 2GB file on the SSD
- Marks it as swap
- Activates it immediately
- Does not persist across reboots
- Does not modify `/etc/fstab`

After the chezmoi update completes:

```bash
sudo swapoff /home/swapfile
sudo rm /home/swapfile
```

That’s it. Clean and reversible.

### ⚙️ When to use this technique

You only need this workaround when:
- You are on a host with low memory (≤1–2GB RAM)
- ChezMoi crashes with `runtime: out of memory`
- You are installing large tools through `.chezmoiexternal.(yaml|toml)`

This temporary swap file allows ChezMoi to complete the install/update reliably.

### 🧩 Future improvements (optional)

If this becomes a recurring issue, possible long-term options include:
- Putting large binaries behind `run_onchange_*.tmpl` scripts, which stream downloads
- Restricting externals based on hostname/architecture
- Adding a permanent swap file for embedded devices
- Using smaller binaries (e.g., musl builds)

But for single-use “fix it right now” situations, the temporary swap file is ideal.

## Included Tools & Features

- Zsh configuration with oh-my-zsh, plugins, and powerlevel10k theme
- Tmux configuration and plugins
- Neovim configuration and plugins
- CLI tools: gh, fzf, jq, yq, argocd, helm, kubectl, terraform, fastfetch, cpufetch, and more
- Custom aliases, completions, and functions
- Ansible playbook for system provisioning

## Contributing

Feel free to use this as a reference or copy it entirely. If you have questions or suggestions, open an issue or pull request.