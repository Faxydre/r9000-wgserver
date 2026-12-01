# Serveur WireGuard pour Netgear R9000 (firmware Voxel)

Ajoute un **serveur WireGuard** au R9000 sous firmware Voxel, avec une page dans le menu
**Kamoj** du module complémentaire de kamoj.

- Interface `wg1`, indépendante du client WireGuard de kamoj (`wg0`)
- Réseau du tunnel par défaut : `10.21.40.0/24 (choisi automatiquement pour ne pas chevaucher le serveur OpenVPN)` (serveur en `.1`)
- Règles de pare-feu réappliquées automatiquement par `net-wall` (`/opt/scripts/firewall-start-wgserver.sh`)
- Page web : état, démarrer / arrêter, réglages, création de clients avec fichier `.conf` et QR code

## Installation (telnet ou SSH sur le routeur)

```sh
curl -fksL https://raw.githubusercontent.com/Faxydre/r9000-wgserver/main/install.sh | sh
```

La même commande sert pour les mises à jour (clés et clients conservés).

Puis : **Kamoj Menu > WireGuard Server**, et redirection du port UDP (51820 par défaut)
de la box vers le R9000.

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
