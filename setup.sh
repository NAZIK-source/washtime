#!/usr/bin/env bash
# Установка сайта AquaPrice на чистый Ubuntu 24.04. Запускать от root. Можно запускать повторно.
set -euo pipefail
DOMAIN="aquaprice.kz"
REPO="https://github.com/NAZIK-source/washtime.git"
APP=/opt/aquaprice
WEB=/var/www/aquaprice

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y nginx git python3 certbot python3-certbot-nginx ufw curl

if [ -d "$APP/.git" ]; then git -C "$APP" pull -q; else git clone -q "$REPO" "$APP"; fi
mkdir -p "$WEB"

cat > /usr/local/bin/aquaprice-build <<B
#!/usr/bin/env bash
set -e
git -C $APP pull -q || true
cd $APP
SITE_URL=https://$DOMAIN LEAD_URL=https://$DOMAIN/lead PHONE="+7 775 181 05 95" WHATSAPP=https://wa.me/77751810595 \
  OUT_DIR=$WEB.new python3 build.py
rm -rf $WEB.old; [ -d $WEB ] && mv $WEB $WEB.old; mv $WEB.new $WEB; rm -rf $WEB.old
B
chmod +x /usr/local/bin/aquaprice-build
rm -rf "$WEB"
/usr/local/bin/aquaprice-build

cat > /etc/nginx/sites-available/aquaprice <<N
server {
  listen 80;
  server_name $DOMAIN www.$DOMAIN;
  root $WEB;
  index index.html;
  gzip on;
  gzip_types text/css application/javascript application/json image/svg+xml;
  location / { try_files \$uri \$uri/ \$uri/index.html =404; }
  location ~* \.(jpg|jpeg|png|webp|css|js|svg)$ { expires 7d; add_header Cache-Control "public"; }
  error_page 404 /404.html;
}
N
ln -sf /etc/nginx/sites-available/aquaprice /etc/nginx/sites-enabled/aquaprice
rm -f /etc/nginx/sites-enabled/default
nginx -t
systemctl enable --now nginx
systemctl reload nginx

ufw allow OpenSSH >/dev/null; ufw allow 'Nginx Full' >/dev/null; ufw --force enable >/dev/null

# ночная пересборка из GitHub (подтягивает новые товары и фото)
echo "17 3 * * * root /usr/local/bin/aquaprice-build >/var/log/aquaprice-build.log 2>&1" > /etc/cron.d/aquaprice

# HTTPS: нужен домен, уже смотрящий на этот сервер
IP=$(curl -4 -s https://ifconfig.me || true)
DNS=$(getent ahostsv4 "$DOMAIN" | awk '{print $1; exit}' || true)
if [ -n "$IP" ] && [ "$IP" = "$DNS" ]; then
  certbot --nginx -d "$DOMAIN" -d "www.$DOMAIN" --non-interactive --agree-tos --register-unsafely-without-email --redirect
  echo "ГОТОВО: https://$DOMAIN"
else
  echo "Сайт запущен по http://$IP, но домен $DOMAIN ещё указывает на $DNS. Когда DNS обновится, запустите эту команду ещё раз для HTTPS."
fi
