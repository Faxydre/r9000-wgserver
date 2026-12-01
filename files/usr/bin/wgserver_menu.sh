#!/bin/sh
# Ajoute "WireGuard Server" au menu Kamoj s'il n'y est pas (une mise a jour
# du module de kamoj remplace adv_index.htm et efface la ligne).
F=/www/adv_index.htm
[ -f "$F" ] || exit 0
grep -q 'addon_wgserver.htm' "$F" && exit 0
grep -q 'id="addon_wgclient.htm"' "$F" || exit 0
LINE='		<dt id="addon_wgserver.htm" class="sub_back"><a href="#" onclick="kamoj_menu(this);"><b><span>WireGuard Server</span></b></a></dt><dd></dd>'
awk -v l="$LINE" '{print} /id="addon_wgclient.htm"/ {print l}' "$F" >/tmp/adv_index.htm.wgs && cat /tmp/adv_index.htm.wgs >"$F"
rm -f /tmp/adv_index.htm.wgs
