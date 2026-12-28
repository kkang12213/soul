#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
root="$PWD"
export PATH="/opt/homebrew/bin:$PATH"
export JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home"
state="$HOME/.local/share/soul-dev"
cd "$state"
if ! mysqladmin --defaults-file="$state/my.cnf" ping --silent; then
  mysqld --no-defaults --datadir="$state/mysql" --port=13361 --bind-address=127.0.0.1 --mysqlx=OFF --socket="$state/mysql.sock" --secure-file-priv=NULL --log-error="$state/mysql.log" --daemonize
fi
if ! redis-cli -p 16381 ping 2>/dev/null | grep -q PONG; then
  redis-server --bind 127.0.0.1 --port 16381 --dir "$state" --daemonize yes --logfile "$state/redis.log" --pidfile "$state/redis.pid"
fi
function waitForLocalService(){
  for attempt in {1..60}; do
    if curl -s --max-time 2 -o /dev/null "http://127.0.0.1:$1$2"; then return; fi
    sleep 1
  done
  echo "端口 $1 未就绪，请查看 $state 下的服务日志" >&2
  return 1
}
if ! nc -z 127.0.0.1 18388; then
  nohup "$state/ntfy/ntfy-server" serve --listen-http 127.0.0.1:18388 --base-url http://127.0.0.1:18388 --cache-file "$state/ntfy/notify.db" --web-root disable >>"$state/ntfy/notify.log" 2>&1 </dev/null &
fi
waitForLocalService 18388 /v1/health
if ! nc -z 127.0.0.1 14201; then
  nohup "$JAVA_HOME/bin/java" -jar features.jar --spring.servlet.multipart.max-file-size=5MB --spring.servlet.multipart.max-request-size=6MB --spring.profiles.active=local --spring.config.additional-location=file:./app.properties >>s2.log 2>&1 </dev/null &
fi
if ! nc -z 127.0.0.1 11024; then
  nohup "$JAVA_HOME/bin/java" -jar admin-features/sa-admin/target/sa-admin-dev-3.0.0.jar --spring.profiles.active=dev --local.shop.enabled=true --spring.config.additional-location=file:./admin.properties >>admin.log 2>&1 </dev/null &
fi
if ! nc -z 127.0.0.1 18081; then
  cd "$root/alico-chat-admin/smart-admin-web/javascript-ant-design-vue3"
  VITE_APP_API_URL=http://127.0.0.1:11024 nohup ./node_modules/.bin/vite --mode localhost --host 127.0.0.1 --port 18081 --strictPort >>"$state/web.log" 2>&1 </dev/null &
fi
waitForLocalService 14201 /local/home
waitForLocalService 11024 /login/getCaptcha
waitForLocalService 18081 /
echo '本地管理后台 http://127.0.0.1:18081/'
echo "登录文件 $state/后台登录.txt"
