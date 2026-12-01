#!/bin/sh
# Installation du serveur WireGuard pour R9000 / Voxel (+ module kamoj)
# Usage : sh install.sh [adresse.publique.exemple]
#   ou, sans fichiers locaux : curl -fksL <URL>/install.sh | sh
REPO_TGZ="https://raw.githubusercontent.com/Faxydre/r9000-wgserver/main/wgserver.tar.gz"

say() { echo "[wgserver] $*"; }

HERE="$(cd "$(dirname "$0")" 2>/dev/null && pwd)"
if [ ! -d "$HERE/files" ]; then
   say "Telechargement du paquet..."
   cd /tmp && rm -rf /tmp/wgserver /tmp/wgserver.tar.gz
   curl -fksL -o /tmp/wgserver.tar.gz "$REPO_TGZ?t=$(date +%s)" || { say "ERREUR : telechargement impossible"; exit 1; }
   tar xzf /tmp/wgserver.tar.gz -C /tmp || { say "ERREUR : archive illisible"; exit 1; }
   exec sh /tmp/wgserver/install.sh "$@"
fi

# Verifications
[ -n "$(ls /lib/modules/*/wireguard.ko 2>/dev/null)" ] || { say "ERREUR : module wireguard.ko absent (firmware Voxel requis)"; exit 1; }
which wg >/dev/null 2>&1 || { say "ERREUR : outil wg absent"; exit 1; }
[ -x /usr/sbin/net-wall ] && grep -q 'firewall-start' /usr/sbin/net-wall 2>/dev/null \
   || say "ATTENTION : net-wall n'appelle pas /opt/scripts/firewall-start*.sh ; les regles seront appliquees au demarrage du serveur seulement."

say "Copie des fichiers..."
cp -f "$HERE/files/usr/bin/wgserver.sh" "$HERE/files/usr/bin/wgserver_menu.sh" /usr/bin/
cp -f "$HERE/files/etc/init.d/wg-server" /etc/init.d/
mkdir -p /opt/scripts /www/cgi-bin
cp -f "$HERE/files/opt/scripts/firewall-start-wgserver.sh" /opt/scripts/
cp -f "$HERE/files/www/addon_wgserver.htm" "$HERE/files/www/wgserver_qrcode.js" /www/
cp -f "$HERE/files/www/cgi-bin/wgserver.cgi" /www/cgi-bin/
chmod 755 /usr/bin/wgserver.sh /usr/bin/wgserver_menu.sh /etc/init.d/wg-server \
          /opt/scripts/firewall-start-wgserver.sh /www/cgi-bin/wgserver.cgi
chmod 644 /www/addon_wgserver.htm /www/wgserver_qrcode.js
cp -f "$HERE/VERSION" /opt/wgserver.version 2>/dev/null

# Demarrage automatique
ln -sf ../init.d/wg-server /etc/rc.d/S99wg-server
ln -sf ../init.d/wg-server /etc/rc.d/K10wg-server

/usr/bin/wgserver.sh init
if [ -n "$1" ]; then
   . /opt/wgserver/settings
   /usr/bin/wgserver.sh set "$PORT" "$1" "$NET"
fi
/usr/bin/wgserver_menu.sh
rm -f /opt/wgserver/disabled
/usr/bin/wgserver.sh restart

say "Version installee : $(cat /opt/wgserver.version 2>/dev/null)"
say "Termine. Menu Kamoj > WireGuard Server (ou http://$(config get lan_ipaddr)/addon_wgserver.htm)."
say "Pense a rediriger le port UDP $(. /opt/wgserver/settings; echo "$PORT") de la Livebox vers le R9000."
