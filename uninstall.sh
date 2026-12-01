#!/bin/sh
# Desinstallation du serveur WireGuard. Ajoute --purge pour effacer aussi
# les cles et les clients (/opt/wgserver).
say() { echo "[wgserver] $*"; }
[ -x /usr/bin/wgserver.sh ] && /usr/bin/wgserver.sh stop
rm -f /etc/rc.d/S99wg-server /etc/rc.d/K10wg-server /etc/init.d/wg-server
rm -f /opt/scripts/firewall-start-wgserver.sh
rm -f /www/addon_wgserver.htm /www/wgserver_qrcode.js /www/cgi-bin/wgserver.cgi
rm -f /usr/bin/wgserver.sh /usr/bin/wgserver_menu.sh /opt/wgserver.version
if [ -f /www/adv_index.htm ] && grep -q 'addon_wgserver.htm' /www/adv_index.htm; then
   grep -v 'addon_wgserver.htm' /www/adv_index.htm >/tmp/adv_index.htm.wgs && cat /tmp/adv_index.htm.wgs >/www/adv_index.htm
   rm -f /tmp/adv_index.htm.wgs
fi
if [ "$1" = "--purge" ]; then rm -rf /opt/wgserver; say "Cles et clients effaces."; else say "Cles et clients conserves dans /opt/wgserver."; fi
say "Desinstalle."
