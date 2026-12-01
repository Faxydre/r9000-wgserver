#!/bin/sh
# Appele par net-wall (module kamoj) a chaque reconstruction du pare-feu
[ -x /usr/bin/wgserver.sh ] && /usr/bin/wgserver.sh fw
