#!/bin/zsh
# eftool 本机测试服务一键启动(前台运行,Ctrl-C 全部停止)
#   18088 ef-axios-java 后端(登录等演示)
#   18089 tools/mock-server   rcp/axios/crypto/P3 回归
#   18091 tools/ai-mock       ef_ai / sse 回归与演示(本地模拟模式)
#   18092 tools/ws-mock       ef_socket 回归与演示
#   18093 tools/ef-secure-java ef_secure 回归与演示
# 用法: zsh tools/dev-services.sh      日志在 tools/.logs/
ROOT=${0:A:h:h}
NODE=/Applications/DevEco-Studio.app/Contents/tools/node/bin/node
JAVA=/Library/Java/JavaVirtualMachines/jdk-11.jdk/Contents/Home/bin/java
AXIOS_JAR=${AXIOS_JAR:-/Users/csx/Study/ef-axios-java/target/ef-axios-java-1.0.0.jar}
SECURE_JAR=$ROOT/tools/ef-secure-java/target/ef-secure-java-1.0.0.jar
LOG=$ROOT/tools/.logs
mkdir -p $LOG

if [ ! -f $SECURE_JAR ]; then
  echo "先构建 ef-secure-java: cd tools/ef-secure-java && mvn -q package -DskipTests"
  exit 1
fi

pids=()
start() { # 名称 端口 命令...
  local name=$1 port=$2; shift 2
  if lsof -iTCP:$port -sTCP:LISTEN -t >/dev/null; then
    echo "[$name] 端口 $port 已在运行,跳过"
    return
  fi
  "$@" > $LOG/$name.log 2>&1 &
  pids+=($!)
  echo "[$name] 已启动 端口 $port 日志 $LOG/$name.log"
}

start axios-java 18088 $JAVA -Dfile.encoding=UTF-8 -jar $AXIOS_JAR
start mock 18089 $NODE $ROOT/tools/mock-server/server.mjs --port 18089
start ai-mock 18091 $NODE $ROOT/tools/ai-mock/server.mjs --port 18091
start ws-mock 18092 $NODE $ROOT/tools/ws-mock/server.mjs --port 18092
start secure-java 18093 $JAVA -Dfile.encoding=UTF-8 -jar $SECURE_JAR

trap 'echo "正在停止..."; kill $pids 2>/dev/null; exit 0' INT TERM
echo "全部启动完成,按 Ctrl-C 停止"
wait
