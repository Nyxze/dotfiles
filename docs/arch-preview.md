# Tester le bureau Arch + Hyprland

`scripts/arch-preview` pilote une VM Arch persistante dans
`~/.local/share/dotfiles/arch-preview/` : l'image officielle
`Arch-Linux-x86_64-cloudimg.qcow2` (geo.mirror.pkgbuild.com, vérifiée avec son
`.SHA256`), un disque de travail de 24 Go et une graine cloud-init qui crée
l'utilisateur `linux` (mot de passe `linux`, sudo sans invite, clé SSH locale).

```bash
scripts/arch-preview run          # démarre la VM sans fenêtre
scripts/arch-preview ssh uname -r # commande dans l'invité
scripts/arch-preview sync         # copie le dépôt dans ~/dotfiles de l'invité
scripts/arch-preview shot /tmp/x  # captures x-0.png et x-1.png
scripts/arch-preview key meta_l d # touches QMP
scripts/arch-preview stop         # extinction propre
```

Dans l'invité : `./apply-config --profile arch-hyprland`, puis
`./scripts/install-system.sh` pour le greeter SDDM, et la session Hyprland
(uwsm) s'ouvre depuis SDDM. Le rendu est logiciel (llvmpipe) : les variables
de `~/.config/uwsm/env` ne sont pas dans le dépôt. Éteindre la VM après usage,
elle occupe du CPU de l'hôte.

Les commandes lancées par `ssh` qui laissent un démon (enregistrement, lumière
de nuit) gardent le tube ouvert : rediriger leur sortie vers un fichier.
