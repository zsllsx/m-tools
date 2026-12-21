#!/usr/bin/env bash
# 构建并部署静态站点：本地打包 -> 上传 -> 服务器校验 -> 保留一份旧版并切换
# 用法：bash scripts/deploy.sh
set -Eeuo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

# ---------------- 可覆盖的部署配置 ----------------
DEPLOY_HOST="${DEPLOY_HOST:-100.72.240.1}"
DEPLOY_PORT="${DEPLOY_PORT:-22}"
DEPLOY_USER="${DEPLOY_USER:-root}"
DEPLOY_PATH="${DEPLOY_PATH:-/www/wwwroot/m-tools.catstail.cn}"
DEPLOY_BACKUP_PATH="${DEPLOY_BACKUP_PATH:-}"
DEPLOY_KEY="${DEPLOY_KEY:-}"
DEPLOY_RELOAD_CMD="${DEPLOY_RELOAD_CMD:-}"
# 设为空字符串可跳过访问检查：DEPLOY_HEALTHCHECK_URL='' bash scripts/deploy.sh
DEPLOY_HEALTHCHECK_URL="${DEPLOY_HEALTHCHECK_URL-https://m-tools.catstail.cn/}"

log() { printf '[deploy] %s\n' "$*"; }
warn() { printf '[deploy] 警告：%s\n' "$*" >&2; }
die() {
  printf '[deploy] 错误：%s\n' "$*" >&2
  exit 1
}

normalize_path() {
  local value="$1"
  while [[ "$value" == */ && "$value" != "/" ]]; do
    value="${value%/}"
  done
  printf '%s' "$value"
}

validate_abs_path() {
  local name="$1"
  local value="$2"
  [[ -n "$value" ]] || die "$name 不能为空"
  [[ "$value" == /* ]] || die "$name 必须是绝对路径：$value"
  [[ "$value" != "/" ]] || die "$name 不能是根目录 /"
  [[ "$value" =~ ^/[A-Za-z0-9._/-]+$ ]] || die "$name 仅支持字母、数字、点、下划线、连字符和斜杠：$value"
  [[ "$value" != *//* ]] || die "$name 不能包含连续斜杠：$value"
  [[ "/$value/" != *"/./"* && "/$value/" != *"/../"* ]] || die "$name 不能包含 . 或 .. 路径段：$value"
}

DEPLOY_PATH="$(normalize_path "$DEPLOY_PATH")"
DEPLOY_BACKUP_PATH="${DEPLOY_BACKUP_PATH:-${DEPLOY_PATH}.bak}"
DEPLOY_BACKUP_PATH="$(normalize_path "$DEPLOY_BACKUP_PATH")"
validate_abs_path "DEPLOY_PATH" "$DEPLOY_PATH"
validate_abs_path "DEPLOY_BACKUP_PATH" "$DEPLOY_BACKUP_PATH"

[[ -n "$DEPLOY_HOST" && "$DEPLOY_HOST" =~ ^[A-Za-z0-9._:-]+$ ]] || die "DEPLOY_HOST 不合法：$DEPLOY_HOST"
[[ -n "$DEPLOY_USER" && "$DEPLOY_USER" =~ ^[A-Za-z0-9._-]+$ ]] || die "DEPLOY_USER 不合法：$DEPLOY_USER"
[[ "$DEPLOY_PORT" =~ ^[0-9]+$ ]] && ((DEPLOY_PORT >= 1 && DEPLOY_PORT <= 65535)) || die "DEPLOY_PORT 必须是 1-65535 的端口号：$DEPLOY_PORT"

[[ "$DEPLOY_BACKUP_PATH" != "$DEPLOY_PATH" ]] || die "备份目录不能与站点目录相同：$DEPLOY_PATH"
[[ "$DEPLOY_BACKUP_PATH" != "$DEPLOY_PATH/"* ]] || die "备份目录不能位于站点目录内：$DEPLOY_BACKUP_PATH"
[[ "$DEPLOY_PATH" != "$DEPLOY_BACKUP_PATH/"* ]] || die "站点目录不能位于备份目录内：$DEPLOY_PATH"

if [[ -n "$DEPLOY_KEY" ]]; then
  if [[ "$DEPLOY_KEY" == "~/"* ]]; then
    DEPLOY_KEY="$HOME/${DEPLOY_KEY#\~/}"
  fi
  [[ -f "$DEPLOY_KEY" ]] || die "SSH 私钥文件不存在：$DEPLOY_KEY"
fi

# ---------------- 本地清理 ----------------
TMP_DIR=""
cleanup_local() {
  local rc=$?
  trap - EXIT
  if [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]]; then
    rm -rf -- "$TMP_DIR" || true
  fi
  exit "$rc"
}
trap cleanup_local EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# ---------------- 本地依赖检查 ----------------
for cmd in npm tar gzip ssh scp; do
  command -v "$cmd" >/dev/null 2>&1 || die "缺少本机命令：$cmd"
done
[[ -f "$REPO_ROOT/package.json" ]] || die "未找到 package.json：$REPO_ROOT/package.json"

if [[ -n "$DEPLOY_HEALTHCHECK_URL" ]] && ! command -v curl >/dev/null 2>&1; then
  warn "未找到 curl，后续将跳过访问检查：$DEPLOY_HEALTHCHECK_URL"
fi

# ---------------- 本地构建并打包 ----------------
log "本地构建：npm run build"
npm run build || die "构建失败，未连接服务器"

[[ -d "$REPO_ROOT/dist" && -s "$REPO_ROOT/dist/index.html" ]] || die "构建产物缺失或为空：dist/index.html"

TMP_DIR="$(mktemp -d /tmp/m-tools-deploy.XXXXXX)" || die "无法创建本地临时目录"
ARCHIVE="$TMP_DIR/release.tar.gz"

log "压缩 dist/ ..."
tar -czf "$ARCHIVE" --exclude='./__debug__' -C "$REPO_ROOT/dist" .
[[ -s "$ARCHIVE" ]] || die "压缩包生成失败或为空"

tar -tzf "$ARCHIVE" > "$TMP_DIR/entries.txt" || die "无法读取本地压缩包"
[[ -s "$TMP_DIR/entries.txt" ]] || die "压缩包内容为空"
if grep -Eq '(^/|(^|/)\.\.(/|$))' "$TMP_DIR/entries.txt"; then
  die "压缩包包含绝对路径或 .. 路径，已中止"
fi

# ---------------- 上传到服务器临时目录 ----------------
REMOTE="${DEPLOY_USER}@${DEPLOY_HOST}"
SSH_OPTS=(
  -p "$DEPLOY_PORT"
  -o BatchMode=yes
  -o ConnectTimeout=10
  -o ServerAliveInterval=15
  -o ServerAliveCountMax=3
  -o StrictHostKeyChecking=accept-new
)
SCP_OPTS=(
  -P "$DEPLOY_PORT"
  -q
  -o BatchMode=yes
  -o ConnectTimeout=10
  -o ServerAliveInterval=15
  -o ServerAliveCountMax=3
  -o StrictHostKeyChecking=accept-new
)
if [[ -n "$DEPLOY_KEY" ]]; then
  SSH_OPTS+=(-i "$DEPLOY_KEY" -o IdentitiesOnly=yes)
  SCP_OPTS+=(-i "$DEPLOY_KEY" -o IdentitiesOnly=yes)
fi

REMOTE_ARCHIVE="/tmp/m-tools-deploy-$(date +%Y%m%d-%H%M%S)-$$.tar.gz"

log "上传压缩包到 ${REMOTE}:${REMOTE_ARCHIVE} ..."
if ! scp "${SCP_OPTS[@]}" "$ARCHIVE" "${REMOTE}:${REMOTE_ARCHIVE}"; then
  ssh "${SSH_OPTS[@]}" "$REMOTE" "rm -f -- '$REMOTE_ARCHIVE'" >/dev/null 2>&1 || true
  die "上传失败，请检查网络、SSH 密钥和服务器登录权限"
fi

# ---------------- 服务器校验、备份并切换 ----------------
log "服务器校验并切换：$DEPLOY_PATH"
REMOTE_CMD="bash -s -- '$REMOTE_ARCHIVE' '$DEPLOY_PATH' '$DEPLOY_BACKUP_PATH'"
if ! ssh "${SSH_OPTS[@]}" "$REMOTE" "$REMOTE_CMD" <<'REMOTE_SCRIPT'
set -Eeuo pipefail

ARCHIVE=$1
TARGET=$2
BACKUP=$3
PARENT=$(dirname -- "$TARGET")

STAGING=""
MOVED_OLD=0
SWITCH_DONE=0

rlog() { printf '[remote] %s\n' "$*"; }
rdie() {
  printf '[remote] 错误：%s\n' "$*" >&2
  exit 1
}

cleanup_remote() {
  rc=$?
  trap - EXIT
  # 旧版本已移入备份但新版本尚未切换成功时，自动恢复旧版本
  if [ "$SWITCH_DONE" -eq 0 ] && [ "$MOVED_OLD" -eq 1 ] && [ -d "$BACKUP" ] && [ ! -e "$TARGET" ]; then
    if mv -- "$BACKUP" "$TARGET"; then
      printf '[remote] 已自动恢复旧版本：%s\n' "$TARGET" >&2
      MOVED_OLD=0
    else
      printf '[remote] 严重错误：自动恢复旧版本失败，旧版本仍在 %s\n' "$BACKUP" >&2
    fi
  fi
  if [ -n "$STAGING" ] && [ -d "$STAGING" ]; then
    rm -rf -- "$STAGING" || true
  fi
  if [ -n "$ARCHIVE" ]; then
    rm -f -- "$ARCHIVE" || true
  fi
  exit "$rc"
}
trap cleanup_remote EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

[ -n "$ARCHIVE" ] && [ -f "$ARCHIVE" ] || rdie "上传的压缩包不存在：$ARCHIVE"
case "$TARGET" in /*) ;; *) rdie "站点目录必须是绝对路径" ;; esac
case "$BACKUP" in /*) ;; *) rdie "备份目录必须是绝对路径" ;; esac
[ "$TARGET" != "/" ] && [ "$BACKUP" != "/" ] || rdie "站点目录和备份目录不能是根目录"
[ "$TARGET" != "$BACKUP" ] || rdie "站点目录和备份目录不能相同"
case "$BACKUP/" in "$TARGET"/*) rdie "备份目录不能位于站点目录内" ;; esac
case "$TARGET/" in "$BACKUP"/*) rdie "站点目录不能位于备份目录内" ;; esac

[ -d "$PARENT" ] || rdie "站点目录的上级目录不存在：$PARENT"
if [ -e "$TARGET" ] && [ ! -d "$TARGET" ]; then
  rdie "目标路径已存在但不是目录：$TARGET"
fi
if [ -e "$BACKUP" ] && [ ! -d "$BACKUP" ]; then
  rdie "备份路径已存在但不是目录：$BACKUP"
fi

tar -tzf "$ARCHIVE" >/dev/null || rdie "压缩包损坏或无法读取"
if tar -tzf "$ARCHIVE" | grep -E '(^/|(^|/)\.\.(/|$))' >/dev/null; then
  rdie "压缩包包含绝对路径或 .. 路径"
fi

STAGING=$(mktemp -d "${PARENT}/.m-tools-staging.XXXXXX") || rdie "无法在站点上级目录创建临时目录：$PARENT"
rlog "解压新版本到临时目录并校验 ..."
tar -xzf "$ARCHIVE" -C "$STAGING"
chmod -R u=rwX,go=rX -- "$STAGING"
[ -s "$STAGING/index.html" ] || rdie "新版本缺少 index.html"

if [ -e "$TARGET" ]; then
  rlog "沿用原站点目录的属主/属组 ..."
  chown -R --reference="$TARGET" -- "$STAGING"
  if [ -f "$TARGET/.user.ini" ]; then
    rlog "保留 .user.ini（忽略 __debug__ 等其他额外文件）"
    cp -p -- "$TARGET/.user.ini" "$STAGING/.user.ini"
  fi
fi

# 只保留一份旧备份：先删除上一次备份，再把当前版本移到备份位置
if [ -e "$BACKUP" ]; then
  rlog "清理上一份旧备份：$BACKUP"
  # 旧备份可能包含带 immutable 属性的 .user.ini，先去除该属性再删除
  if command -v chattr >/dev/null 2>&1; then
    chattr -R -i "$BACKUP" 2>/dev/null || true
  fi
  rm -rf -- "$BACKUP"
fi

if [ -e "$TARGET" ]; then
  rlog "备份当前版本：$TARGET -> $BACKUP"
  mv -- "$TARGET" "$BACKUP"
  MOVED_OLD=1
fi

rlog "启用新版本：$TARGET"
if ! mv -- "$STAGING" "$TARGET"; then
  if [ "$MOVED_OLD" -eq 1 ]; then
    if mv -- "$BACKUP" "$TARGET"; then
      MOVED_OLD=0
      rdie "无法启用新版本，已恢复旧版本"
    else
      rdie "无法启用新版本，且恢复旧版本失败，旧版本仍在：$BACKUP"
    fi
  fi
  rdie "无法启用新版本"
fi
STAGING=""
SWITCH_DONE=1

if [ "$MOVED_OLD" -eq 1 ]; then
  rlog "旧版本已保留在：$BACKUP"
else
  rlog "首次部署，当前没有旧版本备份"
fi
rlog "服务器端切换完成"
REMOTE_SCRIPT
then
  die "远端部署失败：请查看上方日志。若旧版本已移入备份且未能自动恢复，旧版本位于 $DEPLOY_BACKUP_PATH"
fi

# ---------------- 可选：Nginx / 服务重载 ----------------
if [[ -n "$DEPLOY_RELOAD_CMD" ]]; then
  log "执行重载命令：$DEPLOY_RELOAD_CMD"
  if ! ssh "${SSH_OPTS[@]}" "$REMOTE" "$DEPLOY_RELOAD_CMD"; then
    die "重载命令执行失败；静态文件已切换，但请登录服务器检查 Nginx"
  fi
fi

# ---------------- 可选：部署后访问检查 ----------------
if [[ -n "$DEPLOY_HEALTHCHECK_URL" ]]; then
  if command -v curl >/dev/null 2>&1; then
    log "访问检查：$DEPLOY_HEALTHCHECK_URL"
    healthy=0
    for attempt in 1 2 3; do
      if http_code="$(curl -fsSL --connect-timeout 5 --max-time 15 -o /dev/null -w '%{http_code}' "$DEPLOY_HEALTHCHECK_URL" 2>/dev/null)"; then
        if [[ "$http_code" =~ ^2[0-9][0-9]$ ]]; then
          log "访问检查通过（HTTP $http_code）"
          healthy=1
          break
        fi
      fi
      if ((attempt < 3)); then
        sleep 2
      fi
    done
    if ((healthy == 0)); then
      printf '[deploy] 错误：访问检查失败，但文件已切换；请检查 HTTPS、DNS 或 Nginx 配置，旧版本备份位于 %s\n' "$DEPLOY_BACKUP_PATH" >&2
      exit 1
    fi
  else
    warn "未找到 curl，已跳过访问检查"
  fi
fi

log "部署完成：$DEPLOY_PATH（备份：$DEPLOY_BACKUP_PATH）"
