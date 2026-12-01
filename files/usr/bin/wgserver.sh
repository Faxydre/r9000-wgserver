#!/bin/sh
# wgserver.sh - Serveur WireGuard pour Netgear R9000 sous firmware Voxel
# Compatible avec le module complementaire de kamoj (interface wg1, separee
# du client WireGuard de kamoj qui utilise wg0).
#
# Usage : wgserver.sh start|stop|restart|status|fw|fw_del|init
#         wgserver.sh add <nom> [keepalive 0|1] [tunnel complet 0|1]
#         wgserver.sh del <nom>
#         wgserver.sh conf <nom>
#         wgserver.sh set <port> <endpoint> <reseau ex 10.21.36.0/24>

PATH=/bin:/sbin:/usr/bin:/usr/sbin
VERSION="5"
DEV="wg1"
DIR="/opt/wgserver"
PEERS="$DIR/peers"
SETTINGS="$DIR/settings"
LOG="/var/log/wgserver.log"

# Cle USB : premier support monte, sauvegarde dans <usb>/wgserver-backup.tar.gz
usb_dir() {
   for d in /tmp/mnt/sd*; do
      [ -d "$d" ] && [ -w "$d" ] && { echo "$d"; return 0; }
   done
   return 1
}

backup() {
   u="$(usb_dir)" || return 0
   [ -d "$DIR" ] || return 0
   tar czf "$u/wgserver-backup.tar.gz.tmp" -C /opt wgserver 2>/dev/null \
      && mv -f "$u/wgserver-backup.tar.gz.tmp" "$u/wgserver-backup.tar.gz" && sync
   logit "Sauvegarde : $u/wgserver-backup.tar.gz"
}

# Restaure /opt/wgserver depuis la cle USB s'il a disparu (apres un flash du firmware)
restore() {
   [ -s "$DIR/server.key" ] && return 0
   u="$(usb_dir)" || return 0
   [ -s "$u/wgserver-backup.tar.gz" ] || return 0
   mkdir -p /opt && tar xzf "$u/wgserver-backup.tar.gz" -C /opt && logit "Restauration depuis $u/wgserver-backup.tar.gz"
   [ -s "$DIR/server.key" ] && echo "OK: cles et clients restaures depuis la cle USB"
}

logit() {
   echo "$(date '+%F %T') $*" >>"$LOG" 2>/dev/null
}

# ---------------------------------------------------------------------------
# Reglages
# ---------------------------------------------------------------------------
load_settings() {
   PORT="51820"; NET="10.21.40.0/24"; ENDPOINT=""
   [ -f "$SETTINGS" ] && . "$SETTINGS"
   [ -z "$ENDPOINT" ] && ENDPOINT="$(config get sysDNSHost 2>/dev/null)"
   NETADDR="${NET%/*}"
   PREFIX="${NET#*/}"
   NETBASE="${NETADDR%.*}"
   SERVER_IP="$NETBASE.1"
}

valid_name()     { echo "$1" | grep -qE '^[A-Za-z0-9_-]{1,32}$'; }
valid_port()     { echo "$1" | grep -qE '^[0-9]{1,5}$' && [ "$1" -ge 1 ] && [ "$1" -le 65535 ]; }
valid_host()     { echo "$1" | grep -qE '^[A-Za-z0-9.-]{1,253}$'; }
valid_net24()    { echo "$1" | grep -qE '^(10|172|192)\.[0-9]{1,3}\.[0-9]{1,3}\.0/24$'; }

# Reseau deja utilise par une autre interface (ex. tun0 du serveur OpenVPN) ?
net_conflict() {
   ip route 2>/dev/null | grep "^$1 " | grep -v " dev $DEV " | awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}' | head -n1
}

# Premier reseau 10.x.y.0/24 libre, a partir de 10.21.40.0/24
free_net() {
   i=40
   while [ $i -le 250 ]; do
      c="10.21.$i.0/24"
      [ -z "$(net_conflict "$c")" ] && ! ip route 2>/dev/null | grep -q "^$c " && { echo "$c"; return; }
      i=$((i+1))
   done
   echo "10.99.0.0/24"
}

mask2prefix() {
   echo "$1" | awk -F. '{ n=0; for (i=1;i<=4;i++) { b=$i; while (b>0) { n+=b%2; b=int(b/2) } } print n }'
}

lan_net() {
   lan_ip="$(config get lan_ipaddr)"; lan_mask="$(config get lan_netmask)"
   echo "$lan_ip $lan_mask" | awk '{
      split($1,a,"."); split($2,m,".");
      printf "%d.%d.%d.%d", and(a[1],m[1]), and(a[2],m[2]), and(a[3],m[3]), and(a[4],m[4]) }' 2>/dev/null
}

lan_cidr() {
   net="$(lan_net)"
   if [ -z "$net" ]; then
      # awk sans and() : repli sur un /24 deduit de l'adresse du routeur
      lan_ip="$(config get lan_ipaddr)"; net="${lan_ip%.*}.0"; echo "$net/24"; return
   fi
   echo "$net/$(mask2prefix "$(config get lan_netmask)")"
}

wan_if() {
   if ifconfig ppp0 >/dev/null 2>&1; then echo "ppp0"; else nvram get wan_ifname 2>/dev/null || echo "brwan"; fi
}

# ---------------------------------------------------------------------------
# Initialisation (cles du serveur)
# ---------------------------------------------------------------------------
init() {
   umask 077
   restore
   mkdir -p "$PEERS"
   if [ ! -s "$DIR/server.key" ]; then
      wg genkey >"$DIR/server.key"
      wg pubkey <"$DIR/server.key" >"$DIR/server.pub"
      logit "Cles du serveur generees"
      newkeys=1
   fi
   [ -f "$SETTINGS" ] || printf 'PORT="51820"\nNET="%s"\nENDPOINT=""\n' "$(free_net)" >"$SETTINGS"
   [ "$newkeys" = "1" ] && backup
}

# ---------------------------------------------------------------------------
# Pare-feu (appele aussi par net-wall via /opt/scripts/firewall-start-wgserver.sh)
# ---------------------------------------------------------------------------
# rule <table> <chaine> <position|A> <regle...> : supprime les doublons puis ajoute
rule() {
   t="$1"; c="$2"; p="$3"; shift 3
   iptables -w -t "$t" -L "$c" -n >/dev/null 2>&1 || return 0
   while iptables -w -t "$t" -D "$c" "$@" 2>/dev/null; do :; done
   if [ "$p" = "A" ]; then iptables -w -t "$t" -A "$c" "$@"; else iptables -w -t "$t" -I "$c" "$p" "$@"; fi
}

unrule() {
   t="$1"; c="$2"; shift 2
   while iptables -w -t "$t" -D "$c" "$@" 2>/dev/null; do :; done
}

fw_rules() {
   # $1 = add|del
   W="$(wan_if)"
   if [ "$1" = "add" ]; then R="rule"; P1="1"; PA="A"; else R="unrule"; P1=""; PA=""; fi
   # Port UDP du serveur ouvert cote Internet
   $R filter INPUT $P1 -i "$W" -p udp --dport "$PORT" -j ACCEPT
   # wg1 traite comme le reseau local (meme modele que tun0 / OpenVPN serveur)
   $R filter INPUT $P1 -i "$DEV" -j br0_in
   $R filter OUTPUT $P1 -o "$DEV" -j fw2loc
   $R filter FORWARD $P1 -i "$DEV" -j br0_fwd
   $R filter br0_fwd $PA -o "$DEV" -j loc2loc
   $R filter "${W}_fwd" $PA -o "$DEV" -j net2loc
   $R filter loc2net $P1 -s "$NET" -j ACCEPT
   # Sortie Internet des clients en tunnel complet
   $R nat "${W}_masq" $PA -s "$NET" -j MASQUERADE
   # MSS adapte au tunnel
   $R mangle FORWARD $P1 -o "$DEV" -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
   $R mangle FORWARD $P1 -i "$DEV" -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
}

fw() {
   load_settings
   ip link show "$DEV" >/dev/null 2>&1 || return 0
   fw_rules add
   logit "Regles de pare-feu appliquees (port $PORT, reseau $NET, WAN $(wan_if))"
}

fw_del() {
   load_settings
   fw_rules del
}

# ---------------------------------------------------------------------------
# Interface
# ---------------------------------------------------------------------------
write_wgconf() {
   umask 077
   f="/tmp/wgserver_$DEV.conf"
   {
      echo "[Interface]"
      echo "PrivateKey = $(cat "$DIR/server.key")"
      echo "ListenPort = $PORT"
      for p in "$PEERS"/*.pub; do
         [ -f "$p" ] || continue
         n="$(basename "$p" .pub)"
         echo ""
         echo "[Peer]"
         echo "PublicKey = $(cat "$p")"
         [ -s "$PEERS/$n.psk" ] && echo "PresharedKey = $(cat "$PEERS/$n.psk")"
         echo "AllowedIPs = $(cat "$PEERS/$n.ip")/32"
      done
   } >"$f"
   echo "$f"
}

# Recharge toute la configuration des clients sans couper l'interface
resync() {
   ip link show "$DEV" >/dev/null 2>&1 || return 0
   conf="$(write_wgconf)"
   wg setconf "$DEV" "$conf"
   rm -f "$conf"
}

start() {
   init
   load_settings
   if ! lsmod | grep -q '^wireguard'; then
      ko="$(ls /lib/modules/*/wireguard.ko 2>/dev/null | head -n1)"
      [ -n "$ko" ] && insmod "$ko"
   fi
   cf="$(net_conflict "$NET")"
   if [ -n "$cf" ]; then
      logit "ERREUR : le reseau $NET est deja utilise par $cf. Choisis un autre reseau dans la page."
      echo "ERREUR: le reseau $NET est deja utilise par $cf (choisis un autre reseau)"
      return 1
   fi
   ip link show "$DEV" >/dev/null 2>&1 || ip link add dev "$DEV" type wireguard || { logit "ERREUR : creation de $DEV impossible"; return 1; }
   ip address flush dev "$DEV" 2>/dev/null
   ip address add "$SERVER_IP/$PREFIX" dev "$DEV"
   conf="$(write_wgconf)"
   wg setconf "$DEV" "$conf"; rc=$?
   rm -f "$conf"
   [ $rc -ne 0 ] && { logit "ERREUR : wg setconf a echoue"; return 1; }
   ip link set up dev "$DEV"
   fw
   logit "Serveur demarre sur le port UDP $PORT ($SERVER_IP/$PREFIX)"
}

stop() {
   load_settings
   fw_rules del 2>/dev/null
   ip link delete "$DEV" 2>/dev/null
   logit "Serveur arrete"
}

# ---------------------------------------------------------------------------
# Clients
# ---------------------------------------------------------------------------
next_ip() {
   load_settings
   i=2
   while [ $i -le 254 ]; do
      if ! cat "$PEERS"/*.ip 2>/dev/null | awk -v ip="$NETBASE.$i" '$0==ip {f=1} END {exit !f}'; then echo "$NETBASE.$i"; return 0; fi
      i=$((i+1))
   done
   return 1
}

make_client_conf() {
   n="$1"; keep="$2"; full="$3"
   load_settings
   allowed="$(lan_cidr), $NET"
   [ "$full" = "1" ] && allowed="0.0.0.0/0"
   {
      echo "# Client WireGuard : $n"
      echo "[Interface]"
      echo "PrivateKey = $(cat "$PEERS/$n.key")"
      echo "Address = $(cat "$PEERS/$n.ip")/32"
      [ "$full" = "1" ] && echo "DNS = $(config get lan_ipaddr)"
      echo ""
      echo "[Peer]"
      echo "PublicKey = $(cat "$DIR/server.pub")"
      echo "PresharedKey = $(cat "$PEERS/$n.psk")"
      echo "Endpoint = $ENDPOINT:$PORT"
      echo "AllowedIPs = $allowed"
      [ "$keep" = "1" ] && echo "PersistentKeepalive = 25"
   } >"$PEERS/$n.conf"
}

add() {
   n="$1"; keep="${2:-0}"; full="${3:-0}"
   valid_name "$n" || { echo "ERREUR: nom invalide (lettres, chiffres, - et _ ; 32 caracteres max)"; return 1; }
   [ -f "$PEERS/$n.pub" ] && { echo "ERREUR: le client $n existe deja"; return 1; }
   init
   load_settings
   [ -z "$ENDPOINT" ] && { echo "ERREUR: renseigne d'abord l'adresse publique (DNS dynamique) dans les reglages"; return 1; }
   ip="$(next_ip)" || { echo "ERREUR: plus d'adresse libre"; return 1; }
   umask 077
   wg genkey >"$PEERS/$n.key"
   wg pubkey <"$PEERS/$n.key" >"$PEERS/$n.pub"
   wg genpsk >"$PEERS/$n.psk"
   echo "$ip" >"$PEERS/$n.ip"
   echo "$keep $full" >"$PEERS/$n.opt"
   make_client_conf "$n" "$keep" "$full"
   resync
   logit "Client ajoute : $n ($ip)"
   backup
   echo "OK: client $n cree ($ip)"
}

del() {
   n="$1"
   valid_name "$n" || { echo "ERREUR: nom invalide"; return 1; }
   [ -f "$PEERS/$n.pub" ] || { echo "ERREUR: client $n introuvable"; return 1; }
   rm -f "$PEERS/$n".*
   load_settings
   resync
   logit "Client supprime : $n"
   backup
   echo "OK: client $n supprime"
}

conf() {
   n="$1"
   valid_name "$n" && [ -f "$PEERS/$n.conf" ] || { echo "ERREUR: client introuvable"; return 1; }
   cat "$PEERS/$n.conf"
}

set_settings() {
   p="$1"; e="$2"; nt="$3"
   valid_port "$p" || { echo "ERREUR: port invalide"; return 1; }
   valid_host "$e" || { echo "ERREUR: adresse publique invalide"; return 1; }
   valid_net24 "$nt" || { echo "ERREUR: reseau invalide (format attendu : 10.x.y.0/24)"; return 1; }
   cf="$(net_conflict "$nt")"
   [ -n "$cf" ] && { echo "ERREUR: le reseau $nt est deja utilise par $cf"; return 1; }
   load_settings
   running=0; ip link show "$DEV" >/dev/null 2>&1 && running=1
   [ $running -eq 1 ] && stop
   umask 077
   if [ "$nt" != "$NET" ]; then
      # Renumerotation des clients : meme dernier octet, nouveau reseau (cles conservees)
      nb="${nt%/*}"; nb="${nb%.*}"
      for f in "$PEERS"/*.ip; do
         [ -f "$f" ] || continue
         o="$(cat "$f")"; echo "$nb.${o##*.}" >"$f"
      done
      renum=" - adresses des clients changees : renvoie-leur leur fichier ou QR code"
   fi
   printf 'PORT="%s"\nNET="%s"\nENDPOINT="%s"\n' "$p" "$nt" "$e" >"$SETTINGS"
   # Regenerer les fichiers clients (port ou adresse publique modifies)
   for f in "$PEERS"/*.opt; do
      [ -f "$f" ] || continue
      n="$(basename "$f" .opt)"; set -- $(cat "$f")
      make_client_conf "$n" "$1" "$2"
   done
   [ $running -eq 1 ] && start
   backup
   echo "OK: reglages enregistres$renum"
}

# ---------------------------------------------------------------------------
# Etat (JSON pour la page web)
# ---------------------------------------------------------------------------
status() {
   load_settings
   running=false; ip link show "$DEV" >/dev/null 2>&1 && running=true
   dump="$( [ "$running" = "true" ] && wg show "$DEV" dump 2>/dev/null | tail -n +2)"
   bk=""
   if u="$(usb_dir)" && [ -s "$u/wgserver-backup.tar.gz" ]; then
      d="$(date -r "$u/wgserver-backup.tar.gz" '+%d/%m/%Y %H:%M' 2>/dev/null)"
      bk="$u/wgserver-backup.tar.gz${d:+ ($d)}"
   fi
   printf '{"backup":"%s","version":"%s","running":%s,"port":"%s","net":"%s","endpoint":"%s","server_ip":"%s","lan":"%s","now":%s,"server_pub":"%s","peers":[' \
      "$bk" "$VERSION" "$running" "$PORT" "$NET" "$ENDPOINT" "$SERVER_IP" "$(lan_cidr)" "$(date +%s)" "$(cat "$DIR/server.pub" 2>/dev/null)"
   first=1
   for p in "$PEERS"/*.pub; do
      [ -f "$p" ] || continue
      n="$(basename "$p" .pub)"; pub="$(cat "$p")"
      set -- $(cat "$PEERS/$n.opt" 2>/dev/null); keep="${1:-0}"; full="${2:-0}"
      line="$(echo "$dump" | grep -F "$pub")"
      ep="$(echo "$line" | awk '{print $3}')"; hs="$(echo "$line" | awk '{print $5}')"
      rx="$(echo "$line" | awk '{print $6}')"; tx="$(echo "$line" | awk '{print $7}')"
      [ "$ep" = "(none)" ] && ep=""
      [ $first -eq 0 ] && printf ','
      first=0
      printf '{"name":"%s","ip":"%s","keepalive":%s,"full":%s,"endpoint":"%s","handshake":%s,"rx":%s,"tx":%s}' \
         "$n" "$(cat "$PEERS/$n.ip")" "$keep" "$full" "$ep" "${hs:-0}" "${rx:-0}" "${tx:-0}"
   done
   printf ']}\n'
}

case "$1" in
   start)   start ;;
   stop)    stop ;;
   restart) stop; start ;;
   status)  status ;;
   fw)      fw ;;
   fw_del)  fw_del ;;
   init)    init ;;
   backup)  backup; echo "OK: sauvegarde faite" ;;
   restore) restore ;;
   add)     add "$2" "$3" "$4" ;;
   del)     del "$2" ;;
   conf)    conf "$2" ;;
   set)     set_settings "$2" "$3" "$4" ;;
   *) echo "Usage: $0 start|stop|restart|status|add|del|conf|set|fw"; exit 1 ;;
esac
