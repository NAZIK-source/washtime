#!/usr/bin/env bash
# Автообновление: раз в 10 минут сервер проверяет GitHub и сам обновляет сайт и бота.
set -e
sed -i 's/git pull -q --no-rebase/git pull -q --no-edit --no-rebase/' /usr/local/bin/aquaprice-build
cat > /usr/local/bin/aquaprice-update <<'U'
#!/usr/bin/env bash
cd /opt/aquaprice || exit 1
git fetch -q origin main || exit 0
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] && exit 0
BOT_OLD=$(git rev-parse HEAD:bot 2>/dev/null)
/usr/local/bin/aquaprice-build
[ "$BOT_OLD" != "$(git rev-parse HEAD:bot 2>/dev/null)" ] && systemctl restart aquaprice-bot 2>/dev/null
exit 0
U
chmod +x /usr/local/bin/aquaprice-update
echo '*/10 * * * * root flock -n /tmp/aq-upd.lock /usr/local/bin/aquaprice-update >> /var/log/aquaprice-update.log 2>&1' > /etc/cron.d/aquaprice-update
/usr/local/bin/aquaprice-update
echo "ГОТОВО: сайт и бот теперь обновляются сами (проверка раз в 10 минут)"
