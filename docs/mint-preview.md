# Tester le bureau Mint

La VM locale démarre depuis l’ISO Mint 22.3 Xfce. Son disque de travail
persistant est `~/.local/share/dotfiles/mint-preview/writable.img`.
QEMU présente un écran de portable de 1280 × 800 et un écran externe de
1440 × 900. Le profil de test est préinstallé dans le disque virtuel.

Depuis la racine des dotfiles, lance la VM avec cette commande.

```sh
./scripts/mint-preview run
```

QEMU affiche les deux écrans dans des onglets. Dans le menu **View**,
**Detach Tab** permet d’ouvrir un écran dans sa propre fenêtre. Active
**Grab Input** dans QEMU pour envoyer les raccourcis Super à Mint.

Dans un deuxième terminal sur l’hôte, ces commandes changent la disposition
RANDR présentée à i3 et à Xfce.

```sh
./scripts/mint-preview screen laptop
./scripts/mint-preview screen extended
./scripts/mint-preview screen external
```

- **Super+0** ouvre le workspace du portable avec le panneau Xfce complet.
- **Super+1 à 5** ouvre un workspace sur l’écran principal. Chaque bouton de la
  rangée change aussi de workspace. Le tray Xfce reste à droite.
- **Super+Entrée** ouvre le terminal Croissant. Ouvre trois terminaux, puis utilise
  **Super+F4** pour fermer la tuile active.
- **Super+F** ouvre le menu Rofi sur l’écran du workspace actif. **Super+F4**
  ferme le menu.
- **Super+D** ouvre le panneau de réglages Croissant. Le réseau reste piloté par
  NetworkManager et Xfce.
- **Super+Maj+1 à 5** envoie la fenêtre sur le workspace et t'y suit.
  **Super+Maj+←/→** l'envoie sur l'écran voisin, toujours en la suivant.
- **Super+1 à 5** sur le workspace déjà actif passe à la fenêtre suivante.
- **Super+G** met la fenêtre en onglets, **Super+Espace** change l'orientation de la coupe.
- **Super+Ctrl+C** ouvre le panneau de réglages, **Super+Ctrl+V** son historique du presse-papiers.

Pour enregistrer les deux écrans ou rejouer les contrôles, utilise un terminal
sur l’hôte pendant que la VM tourne. Laisse le workspace 5 vide avant le test.

```sh
./scripts/mint-preview capture /tmp/mint-captures
./scripts/mint-preview check /tmp/mint-check
./scripts/mint-preview stop
```

Le test ouvre et ferme les fenêtres avec les raccourcis, contrôle la géométrie
i3 et les pixels du contour, débranche puis rebranche l’écran externe, et
enregistre une paire de PNG à chaque étape. Le fichier `mint-session.json`
contient le détail des workspaces, des panneaux et des fenêtres mesurés.

## Appliquer le profil sur un Mint existant

Dans une session Mint avec i3 et les outils du profil installés, récupère les
dotfiles et lance d’abord l’aperçu. Vérifie les chemins annoncés, puis applique
les fichiers depuis le même dépôt.

```sh
./scripts/apply-mint-desktop
./scripts/apply-mint-desktop --apply
```

La commande vérifie l’ensemble des fichiers concernés avant de copier. Elle
s’arrête si un fichier à remplacer contient une modification locale. Sa liste
couvre i3, Croissant, le fond d’écran et les thèmes lancés par i3. Tes clés SSH,
fichiers de travail, profils réseau et réglages par défaut des applications
restent dans ton compte.

Ouvre une nouvelle session Xfce après la copie. i3 démarre la gestion des écrans
et du panneau pendant l’ouverture de session.
Le découpage du bloc de workspaces utilise le paquet `python3-gi-cairo`.
