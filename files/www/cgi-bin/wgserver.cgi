#!/bin/sh
# wgserver.cgi - interface web du serveur WireGuard (page addon_wgserver.htm)
# GET  ?a=status            -> etat JSON
# GET  ?a=conf&n=NOM        -> fichier de configuration du client (telechargement)
# POST a=start|stop|restart|add|del|set  (refuse si la requete ne vient pas de la page du routeur)

W=/usr/bin/wgserver.sh

param() {
   # extrait un parametre de "$2" (format a=b&c=d), decode + et %XX simples
   echo "$2" | tr '&' '\n' | grep "^$1=" | head -n1 | cut -d= -f2- | sed 's/+/ /g; s/%2[Ff]/\//g; s/%3[Aa]/:/g; s/%2[Ee]/./g; s/%2[Dd]/-/g; s/%5[Ff]/_/g'
}

reply() {
   # $1 = type, reste = corps
   printf 'Content-Type: %s\r\nCache-Control: no-store\r\n\r\n' "$1"
}

json_msg() {
   msg="$(echo "$1" | tr '\n\r\t' '   ' | tr -d '"\\' | tr -cd ' -~\200-\377')"
   case "$1" in OK*) ok=true ;; *) ok=false ;; esac
   reply "application/json"
   printf '{"ok":%s,"msg":"%s"}\n' "$ok" "$msg"
}

if [ "$REQUEST_METHOD" = "POST" ]; then
   # Protection contre les requetes forgees depuis un autre site
   ref_host="$(echo "$HTTP_REFERER" | sed -n 's#^https\{0,1\}://\([^/]*\).*#\1#p')"
   if [ -z "$ref_host" ] || [ "$ref_host" != "$HTTP_HOST" ]; then
      json_msg "ERREUR: requete refusee (origine inconnue)"; exit 0
   fi
   len="${CONTENT_LENGTH:-0}"
   [ "$len" -gt 4096 ] 2>/dev/null && len=4096
   body="$(dd bs=1 count="$len" 2>/dev/null)"
   a="$(param a "$body")"
   case "$a" in
      start|stop|restart)
         if [ "$a" = "stop" ]; then touch /opt/wgserver/disabled 2>/dev/null; else rm -f /opt/wgserver/disabled; fi
         out="$($W "$a" 2>&1)"
         json_msg "OK: $a $out" ;;
      add)
         json_msg "$($W add "$(param n "$body")" "$(param k "$body")" "$(param f "$body")" 2>&1)" ;;
      del)
         json_msg "$($W del "$(param n "$body")" 2>&1)" ;;
      set)
         json_msg "$($W set "$(param p "$body")" "$(param e "$body")" "$(param net "$body")" 2>&1)" ;;
      *)
         json_msg "ERREUR: action inconnue" ;;
   esac
   exit 0
fi

a="$(param a "$QUERY_STRING")"
case "$a" in
   conf)
      n="$(param n "$QUERY_STRING")"
      out="$($W conf "$n" 2>&1)"
      case "$out" in
         ERREUR*) reply "text/plain; charset=utf-8"; echo "$out" ;;
         *) printf 'Content-Type: text/plain; charset=utf-8\r\nContent-Disposition: attachment; filename="%s.conf"\r\nCache-Control: no-store\r\n\r\n' "$n"
            echo "$out" ;;
      esac ;;
   *)
      reply "application/json"
      $W status ;;
esac
