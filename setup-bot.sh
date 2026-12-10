#!/usr/bin/env bash
# Установка Telegram-бота AquaPrice на сервер. Запускать от root после setup.sh. Можно повторно.
set -euo pipefail
DOMAIN="aquaprice.kz"; APP=/opt/aquaprice; VENV=/opt/aquaprice-venv; ENVF=/etc/aquaprice-bot.env

apt-get install -y python3-venv python3-pip curl >/dev/null
git -C "$APP" pull -q || true
python3 -m venv "$VENV"
"$VENV/bin/pip" install -q -r "$APP/requirements.txt"

if [ ! -f "$ENVF" ]; then
  read -rsp "Вставьте токен бота от BotFather (не показывается): " TOKEN < /dev/tty; echo
  ME=$(curl -s "https://api.telegram.org/bot$TOKEN/getMe")
  echo "$ME" | grep -q '"ok":true' || { echo "Токен не подошёл. Проверьте и запустите заново."; exit 1; }
  UNAME=$(echo "$ME" | python3 -c "import sys,json;print(json.load(sys.stdin)['result']['username'])")
  echo "Бот найден: @$UNAME"
  echo "Откройте этого бота в Telegram, нажмите «Старт» и напишите ему любое слово. Потом нажмите Enter здесь."
  read -r _ < /dev/tty
  CHAT=$(curl -s "https://api.telegram.org/bot$TOKEN/getUpdates" | python3 -c "
import sys,json
r=json.load(sys.stdin).get('result',[])
ids=[(u.get('message') or {}).get('chat',{}).get('id') for u in r]
ids=[i for i in ids if i]
print(ids[-1] if ids else '')")
  [ -n "$CHAT" ] || { echo "Бот не получил сообщений. Нажмите Старт в боте и запустите скрипт заново."; exit 1; }
  umask 077
  cat > "$ENVF" <<ENV
BOT_TOKEN=$TOKEN
ADMIN_CHAT_ID=$CHAT
NOTIFY_SECRET=$(tr -dc A-Za-z0-9 </dev/urandom | head -c 32)
WEBHOOK_PORT=8080
SITE_URL=https://$DOMAIN
SITE_ORIGINS=https://www.$DOMAIN
WHATSAPP_URL=https://wa.me/77751810595
ENV
  umask 022
fi

cat > /etc/systemd/system/aquaprice-bot.service <<S
[Unit]
Description=AquaPrice Telegram bot
After=network.target
[Service]
WorkingDirectory=$APP/bot
EnvironmentFile=$ENVF
ExecStart=$VENV/bin/python $APP/bot/main.py
Restart=always
RestartSec=5
[Install]
WantedBy=multi-user.target
S
systemctl daemon-reload
systemctl enable --now aquaprice-bot
systemctl restart aquaprice-bot

cat > /etc/nginx/snippets/aquaprice-bot.conf <<N
location ^~ /lead {
  proxy_pass http://127.0.0.1:8080;
  proxy_set_header Host \$host;
  proxy_set_header X-Forwarded-For \$remote_addr;
}
N
grep -q aquaprice-bot /etc/nginx/sites-available/aquaprice || sed -i '/root \/var\/www\/aquaprice;/a\  include snippets/aquaprice-bot.conf;' /etc/nginx/sites-available/aquaprice
nginx -t && systemctl reload nginx

sleep 3
set -a; . "$ENVF"; set +a
curl -s -o /dev/null "https://api.telegram.org/bot$BOT_TOKEN/sendMessage" --data-urlencode "chat_id=$ADMIN_CHAT_ID" --data-urlencode "text=Бот AquaPrice подключён. Заявки с сайта будут приходить сюда."
echo "ГОТОВО: бот работает. Вам в Telegram должно прийти сообщение."
