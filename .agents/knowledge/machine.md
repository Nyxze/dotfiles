# Managed machine configuration

This procedure applies in every project and session when changing OS, desktop,
shell, lock screen, or other personal machine configuration. The source of truth
is the repository containing the canonical `.agents/AGENTS.md` that
links to this page; files under the home directory are deployed copies. Resolve
the provider's global instruction symlink to find that repository, then work
there even when the request arrives elsewhere. For example, the default home
entrypoint can be resolved with
`git -C "$(dirname "$(readlink -f "$HOME/.agents/AGENTS.md")")" rev-parse --show-toplevel`.
Run the commands below from that repository root. If it is unavailable, ask the
user to open or restore it instead of editing live configuration.

## Required sequence

1. Identify the active profile and the owning file in `home/common/` or its
   profile overlay (`home/arch-hyprland/` or `home/mint-xfce/`). Inspect the
   source, live copy, and `$XDG_STATE_HOME/dotfiles/deployed-files/PROFILE`
   before changing anything. Preserve unrelated working-tree and live changes.
2. Reconcile preexisting drift. When the live file contains the desired change
   and the repository file still matches the last synchronized checksum, use
   `./capture-config --profile PROFILE .config/path/to/file`. If both sides
   changed, merge the intended state into the owning repository file. Do not
   discard either version silently.
3. Edit the owning repository file. Create new files there. Never edit a managed
   live path directly, even for a temporary test or an urgent fix.
4. Preview and apply the intended paths using the commands below. Resolve
   any reported divergence before applying. Use `--force` only when the user
   explicitly chooses to discard the conflicting version.
5. Confirm the source and deployed files match. Check the dependent service and
   behavior; a successful copy alone is insufficient. Follow the
   [interactive operations rules](operations.md) for input and UI checks.
   Restart a running desktop component only when needed,
   through its persistent service or a detached launch, and confirm it remains
   running after the command session ends.
6. Finish through the [Git workflow](git.md). The change is complete when
   the source is synchronized and the current machine runs that source.

## Preview and apply

```bash
./apply-config --profile mint-xfce --dry-run .config/i3/config .local/scripts/i3-wallpaper
./apply-config --profile mint-xfce .config/i3/config .local/scripts/i3-wallpaper
```

Paths are relative to the target user's home directory. Use exact paths when
deploying part of a component. A component name such as `i3` selects the full
component. Omitting all paths selects the whole profile.

A dry run checks the same conflicts as deployment and lists the proposed copies
and removals. Both the home directory and the deployment manifest are read-only
during the preview. The commands return a nonzero status if a selected file
conflicts with the last synchronized copy.

Before changing a work machine's desktop or lock screen, back up the selected
live files, generated assets that will be replaced, and the profile manifest
under `${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/deployed-files/`.
Record which selected paths are absent so rollback can remove the files the
deployment creates. Verify that the backup can be read before applying.

Shared instructions and personal skills are exceptions to the copied `home/`
layers. Edit their sources under `.agents/`; link them to each agent and check the links
with `managents setup` and `managents check` (see the [managents skill](../skills/managents/SKILL.md)).
