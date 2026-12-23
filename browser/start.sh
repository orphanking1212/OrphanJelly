#!/bin/sh
# Runs inside the helper: writes its settings from docker-compose.yml, then starts it.
fix() { # adds http:// and drops the last slash
  a=$(printf %s "$1" | tr -d ' \r\n'); [ -z "$a" ] && return
  case "$a" in http://*|https://*) ;; *) a="http://$a" ;; esac
  printf %s "${a%/}"
}
JF=$(fix "$JELLYFIN_URL"); SEERR=$(fix "$SEERR_URL")
case "$JF$SEERR" in *[\"\'\;{}\$\\]*) echo "An address in docker-compose.yml has a character that does not belong there."; exit 1 ;; esac
case "$JF$SEERR" in *//localhost*|*//127.*) echo "WARNING: localhost means the helper itself here. Use your computer's address, like 192.168.1.10." ;; esac
yes=false; [ -n "$SEERR" ] && yes=true
{
  echo "server {
  listen 80;
  root /orphanjelly;
  absolute_redirect off;
  gzip on; gzip_types application/javascript application/wasm application/json;
  add_header Cache-Control no-cache;
  location = /helper.json { default_type application/json; return 200 '{\"jellyfin\":\"$JF\",\"seerr\":$yes}'; }"
  [ -n "$SEERR" ] && echo "  location /seerr/ {
    proxy_pass $SEERR/;
    proxy_set_header Host \$proxy_host;
    proxy_set_header Origin \"\";
    proxy_ssl_server_name on;
    proxy_cookie_flags ~ nosecure samesite=lax;
    proxy_cookie_path ~^/.* /seerr/;
  }"
  echo "}"
} > /etc/nginx/conf.d/default.conf
echo "Jellyfin: ${JF:-people type it in}   Seerr: ${SEERR:-not used}"
exec nginx -g 'daemon off;'
