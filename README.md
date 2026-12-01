# Serveur WireGuard pour Netgear R9000 (firmware Voxel)

Ajoute un **serveur WireGuard** au R9000 sous firmware Voxel, avec une page dans le menu
**Kamoj** du module complémentaire de kamoj.

- Interface `wg1`, indépendante du client WireGuard de kamoj (`wg0`)
- Réseau du tunnel par défaut : `10.21.40.0/24 (choisi automatiquement pour ne pas chevaucher le serveur OpenVPN)` (serveur en `.1`)
- Règles de pare-feu réappliquées automatiquement par `net-wall` (`/opt/scripts/firewall-start-wgserver.sh`)
- Page web : état, démarrer / arrêter, réglages, création de clients avec fichier `.conf` et QR code

## Installation (telnet ou SSH sur le routeur)

```sh
curl -fksL https://raw.githubusercontent.com/Faxydre/r9000-wgserver/main/install.sh?t=$(date +%s) | sh
```

La même commande sert pour les mises à jour (clés et clients conservés).

Puis : **Kamoj Menu > WireGuard Server**, et redirection du port UDP (51820 par défaut)
de la box vers le R9000.

## Après une mise à jour du firmware Voxel

Le flash efface les fichiers ajoutés (comme pour le module de kamoj). Réinstaller d'abord
le module de kamoj, puis relancer la commande d'installation ci-dessus.

Si une clé USB est branchée, les clés et les clients sont sauvegardés automatiquement dans
`wgserver-backup.tar.gz` à la racine de la clé, et restaurés à la réinstallation : les
appareils n'ont rien à reconfigurer. Cette sauvegarde contient des clés privées ; si la clé
USB est partagée sur le réseau (ReadyShare), elle est lisible par les appareils du réseau local.

## Désinstallation

```sh
curl -fksL https://raw.githubusercontent.com/Faxydre/r9000-wgserver/main/uninstall.sh | sh
```

Ajouter `-s -- --purge` après `sh` pour effacer aussi les clés et les clients (`/opt/wgserver`).

## Fichiers installés

| Fichier | Rôle |
|---|---|
| `/usr/bin/wgserver.sh` | démarrage, arrêt, clients, pare-feu, état |
| `/etc/init.d/wg-server` | démarrage automatique (`S99wg-server`) |
| `/opt/scripts/firewall-start-wgserver.sh` | appelé par `net-wall` à chaque reconstruction du pare-feu |
| `/www/addon_wgserver.htm`, `/www/cgi-bin/wgserver.cgi` | page web |
| `/www/wgserver_qrcode.js` | génération du QR code (qrcode-generator, Kazuhiko Arase, licence MIT) |
| `/opt/wgserver/` | clés du serveur, clients, réglages |

Journal : `/var/log/wgserver.log`
