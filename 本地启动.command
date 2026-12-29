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
    if [[ "$(curl -s --max-time 2 -o /dev/null -w '%{http_code}' "http://127.0.0.1:$1$2")" == "${3:-200}" ]]; then return; fi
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
  appJar="$root/alico-chat-app-api/build/libs/alico-chat-app-api-0.0.1.jar"
  if [[ "$(mysql --defaults-file="$state/my.cnf" -N -B soul -e "SHOW TABLES WHERE Tables_in_soul IN ('local_ad_plan','local_ad_view')" | wc -l | tr -d ' ')" != 2 ]]; then
    echo '请按本地接口.md 完成 local-ads.sql 和 local-ad-plans.sql 初始化。' >&2
    exit 1
  fi
  configured=$(mysql --defaults-file="$state/my.cnf" --default-character-set=utf8mb4 -N -B soul -e "SELECT COUNT(*) FROM local_feature WHERE feature IN ('heart','favorite','签到','购买','送礼','模拟认证','主播申请','公会入驻','红娘牵线','相亲预约','history','ledger','pin','mute','visit','signoff','adult','wechat','alipay','legacy','profile','avatar','follow','sms','online','feed','publish','postImage','likePost','comment','textChat','chatImage','recall','receipt','push','callHistory','match','randomMatch','newUsers','filters','city','hot','share','userSearch','postSearch','sessionSearch','chatSearch','copyText','emoji','notices','splash','banner','stream','popup','floating')")
  if [[ "$configured" != 55 ]]; then
    echo '请先按本地接口.md 导入 local-service-features.sql 、local-account-chat.sql 、local-economy.sql 、local-controls.sql 、local-ads.sql 和 local-ad-placements.sql。' >&2
    exit 1
  fi
  if [[ ! -f "$appJar" ]]; then
    echo '缺少本地 App 服务，请按本地接口.md 构建 bootJar。' >&2
    exit 1
  fi
  localJwt="${APP_JWT_SECRET:-$(openssl rand -hex 48)}"
  APP_JWT_SECRET="$localJwt" nohup "$JAVA_HOME/bin/java" -jar "$appJar" --spring.servlet.multipart.max-file-size=5MB --spring.servlet.multipart.max-request-size=6MB --spring.profiles.active=local --spring.config.additional-location=file:./app.properties >>s2.log 2>&1 </dev/null &
fi
adminJar="$root/alico-chat-admin/smart-admin-api/sa-admin/target/sa-admin-dev-3.0.0.jar"
if ! nc -z 127.0.0.1 11024 || ! nc -z 127.0.0.1 18081; then
  if [[ ! -f "$adminJar" ]]; then
    echo '缺少本地管理服务，请按本地接口.md 构建管理端。' >&2
    exit 1
  fi
  if [[ -z "${ADMIN_SM4_KEY:-}" ]] && { nc -z 127.0.0.1 11024 || nc -z 127.0.0.1 18081; }; then
    echo '本地管理服务和网页需成对启动，请先退出仍运行的一端。' >&2
    exit 1
  fi
  localKey="${ADMIN_SM4_KEY:-$(openssl rand -hex 16)}"
fi
if ! nc -z 127.0.0.1 11024; then
  ADMIN_SM4_KEY="$localKey" nohup "$JAVA_HOME/bin/java" -jar "$adminJar" --spring.profiles.active=dev --local.shop.enabled=true --spring.config.additional-location=file:./admin.properties >>admin.log 2>&1 </dev/null &
fi
if ! nc -z 127.0.0.1 18081; then
  cd "$root/alico-chat-admin/smart-admin-web/javascript-ant-design-vue3"
  VITE_ADMIN_SM4_KEY="$localKey" VITE_APP_API_URL=http://127.0.0.1:11024 nohup ./node_modules/.bin/vite --mode localhost --host 127.0.0.1 --port 18081 --strictPort >>"$state/web.log" 2>&1 </dev/null &
fi
waitForLocalService 14201 /local/home 401
waitForLocalService 11024 /login/getCaptcha
waitForLocalService 18081 /
echo '本地管理后台 http://127.0.0.1:18081/'
echo "登录文件 $state/后台登录.txt"
