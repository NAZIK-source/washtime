#!/usr/bin/env bash
# Установка админки на сервер, где уже стоит сайт (setup.sh). Запускать от root. Можно повторно.
set -euo pipefail
DOMAIN="aquaprice.kz"; APP=/opt/aquaprice; WEB=/var/www/aquaprice; ENVF=/etc/aquaprice-admin.env

apt-get install -y python3-aiohttp >/dev/null
git -C "$APP" pull -q || true

if [ ! -f "$ENVF" ]; then
  read -rsp "Придумайте пароль для админки (длинный, не показывается): " PW < /dev/tty; echo
  [ ${#PW} -ge 10 ] || { echo "Пароль короче 10 символов, запустите заново."; exit 1; }
  umask 077
  cat > "$ENVF" <<ENV
ADMIN_PASSWORD=$PW
ADMIN_PORT=8090
OUT_DIR=$WEB
SITE_URL=https://$DOMAIN
LEAD_URL=https://$DOMAIN/lead
PHONE="+7 775 181 05 95"
WHATSAPP=https://wa.me/77751810595
ENV
  umask 022
fi

cat > /etc/systemd/system/aquaprice-admin.service <<S
[Unit]
Description=AquaPrice admin
After=network.target
[Service]
WorkingDirectory=$APP
EnvironmentFile=$ENVF
ExecStart=/usr/bin/python3 $APP/admin.py
Restart=always
[Install]
WantedBy=multi-user.target
S
systemctl daemon-reload
systemctl enable --now aquaprice-admin
systemctl restart aquaprice-admin

# ночная пересборка: правки из админки не теряются, обновления из GitHub подтягиваются (при споре побеждают правки админки)
cat > /usr/local/bin/aquaprice-build <<B
#!/usr/bin/env bash
set -e
cd $APP
git add -A; git -c user.email=a@a -c user.name=server commit -qm "autosave admin" || true
git pull -q --no-edit --no-rebase -X ours || git merge --abort || true
OUT_DIR=$WEB SITE_URL=https://$DOMAIN LEAD_URL=https://$DOMAIN/lead PHONE="+7 775 181 05 95" WHATSAPP=https://wa.me/77751810595 python3 build.py
B
chmod +x /usr/local/bin/aquaprice-build

cat > /etc/nginx/snippets/aquaprice-admin.conf <<N
location ^~ /admin/ {
  proxy_pass http://127.0.0.1:8090/;
  proxy_set_header Host \$host;
  proxy_set_header X-Forwarded-For \$remote_addr;
  client_max_body_size 64m;
  proxy_read_timeout 300s;
}
N
grep -q aquaprice-admin /etc/nginx/sites-available/aquaprice || sed -i '/root \/var\/www\/aquaprice;/a\  include snippets/aquaprice-admin.conf;' /etc/nginx/sites-available/aquaprice
nginx -t && systemctl reload nginx
echo "ГОТОВО: админка https://$DOMAIN/admin/  (логин любой, пароль — тот, что вы задали)"
