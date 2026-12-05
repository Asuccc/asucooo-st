#!/usr/bin/env bash
# ============================================================
#  Termux 一键安装 / 管理 SillyTavern
#
#  用法:
#    bash st.sh              # 交互式管理菜单（未安装时自动一键安装）
#    bash st.sh install      # 一键安装
#    bash st.sh start        # 启动 SillyTavern
#    bash st.sh update       # 更新到最新版
#    bash st.sh uninstall    # 卸载（删除全部数据）
#    bash st.sh status       # 查看状态信息
#    bash st.sh autostart    # 设置打开 Termux 自启动
#    bash st.sh switch       # 切换 SillyTavern 版本
#    bash st.sh memory       # 设置 Node.js 内存上限（防内存不足闪退）
#
#  仓库: https://github.com/Asuccc/asucooo-st
# ============================================================

GITHUB_USER="Asuccc"
REPO_NAME="asucooo-st"

# ---------- 常量 ----------
ST_DIR="$HOME/SillyTavern"                          # SillyTavern 安装目录
ST_REPO="https://github.com/SillyTavern/SillyTavern.git"
BASE_URL="https://raw.githubusercontent.com/${GITHUB_USER}/${REPO_NAME}/main"
TOOLS_REPO="https://github.com/${GITHUB_USER}/${REPO_NAME}.git"
PORT=8000
MEM_LIMIT_FILE="$HOME/.st-memory-limit"             # Node.js 内存上限配置（单位 MB，不存在则使用默认）

# 自启动管理（写入 ~/.bashrc 的标记，用于定位和删除配置块）
AUTOSTART_BEGIN="# >>> ST-AUTOSTART-BEGIN >>>"
AUTOSTART_END="# <<< ST-AUTOSTART-END <<<"

# ---------- 颜色与提示 ----------
BOLD='\033[1m'; NC='\033[0m'
# 256 色精致深色主题（与晶蓝徽标配色呼应，Termux 原生支持）
C_BORDER='\033[38;5;239m'   # 低饱和度深灰边框
C_MUTED='\033[38;5;244m'    # 辅助说明 / 弱化文字
C_LABEL='\033[38;5;248m'    # 状态标签灰白
C_TEXT='\033[38;5;254m'     # 主文字柔白
C_ACCENT='\033[38;5;75m'    # 晶钻宝蓝（主标题与品牌色）
C_KEY='\033[38;5;117m'      # 冰川浅蓝（编号键位与地址）
C_OK='\033[38;5;114m'       # 翡翠柔绿（运行/已开启/主操作）
C_WARN='\033[38;5;214m'     # 暖琥珀黄（提示与内存高亮）
C_DANGER='\033[38;5;203m'   # 珊瑚柔红（卸载/危险操作）

info()  { echo -e "${C_OK}●${NC} $*"; }
warn()  { echo -e "${C_WARN}▲${NC} $*"; }
error() { echo -e "${C_DANGER}✖${NC} $*"; }

# ---------- 环境检测 ----------
# 通过管道执行（curl xxx | bash）时 stdin 不是终端，交互提示会失效，
# 此时自动进入非交互模式，全部使用默认选项。
NONINTERACTIVE=0
if [ ! -t 0 ]; then
  NONINTERACTIVE=1
fi

# 确认函数：非交互模式下默认回答 No
confirm() {
  if [ "$NONINTERACTIVE" = "1" ]; then
    return 1
  fi
  local ans
  read -r -p "$1 [y/N]: " ans
  case "$ans" in
    y|Y) return 0 ;;
    *)   return 1 ;;
  esac
}

# 等待按回车返回首页（非交互/管道模式下自动跳过，避免卡住）
press_enter() {
  if [ "$NONINTERACTIVE" = "1" ] || [ ! -t 0 ]; then
    return
  fi
  echo
  read -r -p "  按回车返回首页" _
}

is_installed() {
  [ -d "$ST_DIR" ] && [ -f "$ST_DIR/server.js" ]
}

# 读取 ~/SillyTavern/config.yaml 中的顶层 port 配置，读取失败则回退到默认端口 8000
get_st_port() {
  local cfg="$ST_DIR/config.yaml" line
  if [ -f "$cfg" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      if [[ "$line" =~ ^port:[[:space:]]*([0-9]+) ]]; then
        echo "${BASH_REMATCH[1]}"
        return
      fi
    done < "$cfg"
  fi
  echo "$PORT"
}

# 获取简短的当前 SillyTavern 版本/分支标签（用于首页状态卡片）
get_st_version_label() {
  is_installed || { echo "-"; return; }
  local br tag rev
  br=$(git -C "$ST_DIR" symbolic-ref -q --short HEAD 2>/dev/null)
  tag=$(git -C "$ST_DIR" describe --tags --exact-match 2>/dev/null)
  if [ -n "$br" ] && [ -n "$tag" ]; then
    echo "${br} (${tag})"
  elif [ -n "$tag" ]; then
    echo "${tag} (固定)"
  elif [ -n "$br" ]; then
    rev=$(git -C "$ST_DIR" rev-parse --short HEAD 2>/dev/null)
    echo "${br}${rev:+ (${rev})}"
  else
    git -C "$ST_DIR" rev-parse --short HEAD 2>/dev/null || echo "未知"
  fi
}

# 读取已配置的 Node.js 内存上限（单位 MB；未设置或无效时输出空）
get_mem_limit() {
  local val
  if [ -f "$MEM_LIMIT_FILE" ]; then
    IFS= read -r val < "$MEM_LIMIT_FILE" 2>/dev/null || true
    if [[ "$val" =~ ^[0-9]+$ ]] && [ "$val" -ge 256 ]; then
      echo "$val"
      return
    fi
  fi
  echo ""
}

# 读取设备内存信息（纯 bash 解析 /proc/meminfo，输出 "总内存MB 可用内存MB"）
get_device_mem_mb() {
  [ -r /proc/meminfo ] || return 1
  local key val total_kb=0 avail_kb=0
  while read -r key val _; do
    case "$key" in
      MemTotal:)
        [[ "$val" =~ ^[0-9]+$ ]] && total_kb="$val"
        ;;
      MemAvailable:)
        [[ "$val" =~ ^[0-9]+$ ]] && avail_kb="$val"
        ;;
    esac
    if [ "$total_kb" -gt 0 ] && [ "$avail_kb" -gt 0 ]; then
      break
    fi
  done < /proc/meminfo
  [ "$total_kb" -gt 0 ] || return 1
  echo "$((total_kb / 1024)) $((avail_kb / 1024))"
}

check_env() {
  command -v pkg >/dev/null 2>&1 || {
    error "未检测到 pkg 命令，请确认你正在 Termux 中运行本脚本。"
    exit 1
  }
  local arch
  arch=$(uname -m)
  if [ "$arch" != "aarch64" ]; then
    error "当前架构: $arch，本脚本仅适配 aarch64 (arm64) 设备。"
    exit 1
  fi
}

# 原子替换 ~/st.sh：校验非空与 bash 语法无误后再替换，避免原地覆写正在运行的脚本
install_st_script_from() {
  local src="$1"
  local staging="$HOME/.st.sh.staging"
  [ -s "$src" ] || return 1
  cp "$src" "$staging" || return 1
  if ! bash -n "$staging" >/dev/null 2>&1; then
    rm -f "$staging"
    return 1
  fi
  chmod +x "$staging" && mv -f "$staging" "$HOME/st.sh"
}

# 同步管理脚本本体到 ~/st.sh
# 优先走 github.com 的 git（安装 SillyTavern 用的就是它，一般可达）；
# raw.githubusercontent.com 在国内常被墙，curl（raw -> jsDelivr）作兜底。
sync_st_script() {
  local tmp="$HOME/.st-tools-sync"
  local dl_tmp="$HOME/.st.sh.download"
  local git_ok=0

  if command -v git >/dev/null 2>&1; then
    if [ -d "$tmp/.git" ]; then
      if (cd "$tmp" && git fetch --depth 1 origin main >/dev/null 2>&1 && git reset --hard FETCH_HEAD >/dev/null 2>&1); then
        git_ok=1
      fi
    else
      rm -rf "$tmp"
      if git clone --depth 1 "$TOOLS_REPO" "$tmp" >/dev/null 2>&1; then
        git_ok=1
      fi
    fi
    if [ "$git_ok" = "1" ] && install_st_script_from "$tmp/st.sh"; then
      return 0
    fi
  fi

  # 兜底：curl 下载（raw 失败则尝试 jsDelivr CDN）
  rm -f "$dl_tmp"
  if curl -fsSL "$BASE_URL/st.sh" -o "$dl_tmp" 2>/dev/null && install_st_script_from "$dl_tmp"; then
    rm -f "$dl_tmp"
    return 0
  fi
  rm -f "$dl_tmp"
  if curl -fsSL "https://cdn.jsdelivr.net/gh/${GITHUB_USER}/${REPO_NAME}@main/st.sh" -o "$dl_tmp" 2>/dev/null && install_st_script_from "$dl_tmp"; then
    rm -f "$dl_tmp"
    return 0
  fi
  rm -f "$dl_tmp"
  return 1
}

# ---------- 一键安装 ----------
cmd_install() {
  if [ "$NONINTERACTIVE" = "1" ]; then
    warn "检测到通过管道执行（curl | bash），将使用默认选项自动安装。"
    warn "如需交互式安装，推荐先下载再运行:"
    warn "  curl -fsSL ${BASE_URL}/st.sh -o ~/st.sh && bash ~/st.sh"
    echo
  fi

  echo "=============================================="
  echo "      Termux 一键安装 SillyTavern"
  echo "=============================================="
  check_env

  info "更新软件源..."
  pkg update -y || { error "pkg update 失败，请检查网络连接。"; exit 1; }

  if confirm "是否升级全部系统包？(首次使用建议执行，耗时较长)"; then
    pkg upgrade -y || { error "pkg upgrade 失败。"; exit 1; }
  else
    warn "跳过系统包升级。"
  fi

  info "安装依赖 (nodejs-lts, git)..."
  pkg install -y nodejs-lts git || { error "依赖安装失败。"; exit 1; }

  # Node.js 版本检查（SillyTavern 需要 20 及以上）
  local node_ver node_major port
  node_ver=$(node --version 2>/dev/null | sed 's/^v//')
  if [ -z "$node_ver" ]; then
    error "Node.js 安装失败。"
    exit 1
  fi
  node_major=${node_ver%%.*}
  if [ "${node_major:-0}" -lt 20 ]; then
    error "Node.js 版本过低 (v${node_ver})，SillyTavern 需要 Node.js 20 及以上。"
    warn "请先执行 pkg upgrade -y 升级系统包后重试。"
    exit 1
  fi
  info "Node.js 版本: v${node_ver} ✓"

  if confirm "npm 官方源下载慢？可切换国内镜像源 (npmmirror)"; then
    npm config set registry https://registry.npmmirror.com && info "npm 源已切换为 npmmirror。"
  fi

  if is_installed; then
    warn "检测到 $ST_DIR 已存在，跳过克隆。"
  else
    info "克隆 SillyTavern 官方仓库（官方默认稳定分支，浅克隆以节省空间）..."
    git clone --depth 1 "$ST_REPO" "$ST_DIR" || { error "克隆失败，请检查网络。"; exit 1; }
  fi

  info "安装依赖 (npm install)，视网络情况可能需要几分钟..."
  (cd "$ST_DIR" && npm install --no-audit --no-fund --omit=dev) || { error "npm install 失败。"; exit 1; }

  # 保存管理脚本本体（优先 git 同步，管道模式也可用）
  if [ ! -f "$HOME/st.sh" ]; then
    if sync_st_script; then
      info "管理脚本已保存到 ~/st.sh"
    else
      warn "管理脚本下载失败（网络问题），可稍后执行: bash ~/st.sh update"
    fi
  fi

  # 自动开启 Termux 自启动（管理菜单模式）：搭建完成后重启 Termux 即自动弹出管理菜单
  autostart_write menu
  info "已自动开启 Termux 自启动（管理菜单模式），重启 Termux 后自动弹出管理菜单。"

  port=$(get_st_port)
  echo
  info "=============================================="
  info "安装完成！"
  info "  启动方式:  bash ~/st.sh            (管理菜单)"
  info "  访问地址:  http://127.0.0.1:${port}"
  info "  首次使用:  浏览器打开上述地址，在右上角设置中配置模型 API"
  info "             (OpenAI 兼容接口 / Claude / Gemini / 本地后端等)"
  info "  自启动:    已开启，重启 Termux 后自动弹出管理菜单"
  info "  如需关闭:  bash ~/st.sh autostart off"
  info "=============================================="

  press_enter

  # 首次安装完成后，直接打开一次管理菜单（无需重启 Termux）
  if [ "${FROM_MENU:-0}" != "1" ] && [ -t 0 ]; then
    info "正在打开管理菜单..."
    cmd_menu
  fi
}

# ---------- 启动 ----------
cmd_start() {
  if ! is_installed; then
    error "尚未安装 SillyTavern，请先运行: bash ~/st.sh install"
    press_enter
    return 1
  fi
  if [ ! -d "$ST_DIR/node_modules" ]; then
    info "检测到依赖未安装，正在安装 (npm install)..."
    (cd "$ST_DIR" && npm install --no-audit --no-fund --omit=dev) || { error "npm install 失败。"; press_enter; return 1; }
  fi

  local port mem_mb wake_locked=0 rc=0
  port=$(get_st_port)
  mem_mb=$(get_mem_limit)
  if command -v termux-wake-lock >/dev/null 2>&1; then
    if termux-wake-lock 2>/dev/null; then
      wake_locked=1
      trap 'termux-wake-unlock 2>/dev/null || true' EXIT
    fi
  fi

  info "启动 SillyTavern，请用浏览器访问 http://127.0.0.1:${port}"
  if [ -n "$mem_mb" ]; then
    info "内存上限: ${mem_mb} MB (--max-old-space-size=${mem_mb})"
  fi
  info "按 Ctrl+C 停止服务。"
  trap 'true' INT
  if [ -n "$mem_mb" ]; then
    (cd "$ST_DIR" && node --max-old-space-size="${mem_mb}" server.js)
  else
    (cd "$ST_DIR" && node server.js)
  fi
  rc=$?
  trap - INT

  if [ "$wake_locked" = "1" ]; then
    termux-wake-unlock 2>/dev/null || true
    trap - EXIT
  fi

  if [ "$rc" -eq 134 ] || [ "$rc" -eq 137 ]; then
    error "SillyTavern 疑似因内存不足异常退出（退出码: ${rc}），建议在首页选择「设置内存限制」调整上限。"
  elif [ "$rc" -ne 0 ] && [ "$rc" -ne 130 ]; then
    error "SillyTavern 异常退出（退出码: ${rc}），请查看上方日志。"
  fi
  press_enter
  return "$rc"
}

# ---------- 更新 ----------
cmd_update() {
  if ! is_installed; then
    error "尚未安装 SillyTavern，请先运行: bash ~/st.sh install"
    press_enter
    return 1
  fi
  # 固定版本模式（游离 HEAD）：自动切回默认分支后再更新，无需手动操作
  if ! git -C "$ST_DIR" symbolic-ref -q HEAD >/dev/null 2>&1; then
    local defbr
    defbr=$(st_default_branch)
    warn "检测到固定版本模式，自动切回 ${defbr} 分支后再更新..."
    st_checkout "$defbr" || { press_enter; return 1; }
  fi
  info "拉取最新代码..."
  (cd "$ST_DIR" && git pull --ff-only) || { error "更新失败，请检查网络或本地文件改动。"; press_enter; return 1; }
  info "更新依赖 (npm install)..."
  (cd "$ST_DIR" && npm install --no-audit --no-fund --omit=dev) || { error "npm install 失败。"; press_enter; return 1; }
  # 同步更新管理脚本本体
  if sync_st_script; then
    info "管理脚本已同步到最新版（重启管理面板后生效）"
  else
    warn "管理脚本同步失败（网络问题），可稍后重试: bash ~/st.sh update"
  fi
  info "更新完毕！"
  info "当前 SillyTavern 版本: $(git -C "$ST_DIR" log -1 --format='%h %cs %s' 2>/dev/null)"
  press_enter
}

# ---------- 切换酒馆版本 ----------
# 纯 bash 版本号比较：$1 > $2 返回 1；相等返回 0；$1 < $2 返回 2
# 兼容带后缀的版本号（如 1.11.4-1、1.12.0-preview）：
#   主版本号不同时按段数值比较；主版本号相同时数字修订后缀高于无后缀，字母预发布后缀低于无后缀
ver_cmp() {
  local v1="$1" v2="$2"
  local base1="${v1%%-*}" base2="${v2%%-*}"
  local suf1="" suf2=""
  [[ "$v1" == *-* ]] && suf1="${v1#*-}"
  [[ "$v2" == *-* ]] && suf2="${v2#*-}"

  local -a a b
  local i ai bi
  IFS='.' read -r -a a <<< "$base1"
  IFS='.' read -r -a b <<< "$base2"
  for ((i=0; i<${#a[@]} || i<${#b[@]}; i++)); do
    ai="${a[$i]:-0}"
    bi="${b[$i]:-0}"
    if [[ "$ai" =~ ^[0-9]+$ ]] && [[ "$bi" =~ ^[0-9]+$ ]]; then
      if ((10#$ai > 10#$bi)); then return 1; fi
      if ((10#$ai < 10#$bi)); then return 2; fi
    else
      if [[ "$ai" > "$bi" ]]; then return 1; fi
      if [[ "$ai" < "$bi" ]]; then return 2; fi
    fi
  done

  if [ "$suf1" = "$suf2" ]; then return 0; fi
  if [ -z "$suf1" ]; then
    if [[ "$suf2" =~ ^[0-9]+$ ]]; then return 2; else return 1; fi
  fi
  if [ -z "$suf2" ]; then
    if [[ "$suf1" =~ ^[0-9]+$ ]]; then return 1; else return 2; fi
  fi
  if [[ "$suf1" =~ ^[0-9]+$ ]] && [[ "$suf2" =~ ^[0-9]+$ ]]; then
    if ((10#$suf1 > 10#$suf2)); then return 1; fi
    if ((10#$suf1 < 10#$suf2)); then return 2; fi
    return 0
  fi
  if [[ "$suf1" > "$suf2" ]]; then return 1; else return 2; fi
}

# 获取酒馆仓库的默认分支名（origin/HEAD 指向的分支，如 release）
# 纯 bash 实现，不写死分支名；origin/HEAD 缺失时按常见分支名兜底探测
st_default_branch() {
  local ref br
  ref=$(git -C "$ST_DIR" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null)
  if [ -n "$ref" ]; then
    echo "${ref#origin/}"
    return
  fi
  for br in release main master staging; do
    if git -C "$ST_DIR" rev-parse --verify "refs/remotes/origin/$br" >/dev/null 2>&1; then
      echo "$br"
      return
    fi
  done
  echo "release"
}

# 检出到指定版本：失败时显示真实错误，并自动暂存本地改动后重试（$1=检出目标）
st_checkout() {
  local out
  if ! out=$(cd "$ST_DIR" && git checkout "$1" 2>&1); then
    warn "直接检出 $1 失败（通常是有本地文件改动），自动暂存改动后重试..."
    (cd "$ST_DIR" && git stash push -u -m "st-version-switch" >/dev/null 2>&1)
    if ! out=$(cd "$ST_DIR" && git checkout "$1" 2>&1); then
      error "检出 $1 失败，git 错误信息如下："
      echo "$out"
      warn "可先手动运行: git -C ~/SillyTavern status 查看本地改动。"
      return 1
    fi
    warn "已自动暂存原有改动（git -C ~/SillyTavern stash list 可查看）；因版本不同未自动恢复，避免配置冲突。"
  fi
  return 0
}

cmd_switch() {
  if ! is_installed; then
    error "尚未安装 SillyTavern，请先安装后再切换版本。"
    press_enter
    return 1
  fi
  echo "当前版本: $(git -C "$ST_DIR" log -1 --format='%h %cs %s' 2>/dev/null)"
  echo
  local defbr
  defbr=$(st_default_branch)
  info "正在获取 SillyTavern 所有可用版本..."
  local raw line tag sel target cur cur_branch i pos total found rc
  # 纯 bash 解析：只依赖 git，避免 awk/sed/sort 等外部命令在部分设备上崩溃
  raw=$(git ls-remote --tags --refs "$ST_REPO" 2>/dev/null)
  if [ -z "$raw" ]; then
    error "获取版本列表失败（网络问题或 git 异常）。"
    error "可手动验证: git ls-remote --tags --refs https://github.com/SillyTavern/SillyTavern.git"
    press_enter
    return 1
  fi
  local -a tags=()
  while IFS= read -r line; do
    tag=${line##*refs/tags/}
    [ -n "$tag" ] && tags+=("$tag")
  done <<< "$raw"

  # 纯 bash 排序（新 → 旧）
  local -a versions=()
  for tag in "${tags[@]}"; do
    pos=${#versions[@]}
    for ((i=0; i<${#versions[@]}; i++)); do
      ver_cmp "$tag" "${versions[$i]}"
      rc=$?
      if [ "$rc" = "1" ]; then
        pos=$i
        break
      fi
    done
    versions=("${versions[@]:0:$pos}" "$tag" "${versions[@]:$pos}")
  done

  total=${#versions[@]}
  echo "共 $total 个版本（最新在前，仅显示前 30 个，可直接输入完整版本号选更旧的）："
  echo "   0) ${defbr}（跟随最新版）"
  for ((i=0; i<total && i<30; i++)); do
    printf "  %2d) %s\n" $((i+1)) "${versions[$i]}"
  done

  sel="${1:-}"
  if [ -z "$sel" ]; then
    echo
    read -r -p "输入编号或完整版本号（如 1.10.2），0=${defbr}: " sel
  fi

  target=""
  case "$sel" in
    0|"$defbr") target="$defbr" ;;
    *)
      if [[ "$sel" =~ ^[0-9]+$ ]]; then
        if [ "$sel" -ge 1 ] && [ "$sel" -le "$total" ]; then
          target="${versions[$((sel-1))]}"
        fi
      else
        target="${sel#v}"   # 容错：v1.17.0 → 1.17.0
      fi
      ;;
  esac

  if [ -z "$target" ]; then
    error "无效选择：$sel"
    press_enter
    return 1
  fi
  if [ "$target" != "$defbr" ]; then
    found=0
    for tag in "${tags[@]}"; do
      if [ "$tag" = "$target" ]; then found=1; break; fi
    done
    if [ "$found" = "0" ]; then
      error "版本 $target 不存在，请重试。"
      press_enter
      return 1
    fi
  fi

  # 区分分支模式与固定版本（游离 HEAD）模式，避免分支刚好打 tag 时误判
  cur_branch=$(git -C "$ST_DIR" symbolic-ref -q --short HEAD 2>/dev/null)
  if [ -n "$cur_branch" ]; then
    cur="$cur_branch"
  else
    cur=$(git -C "$ST_DIR" describe --tags --exact-match 2>/dev/null || echo "")
  fi
  if [ -n "$cur" ] && [ "$cur" = "$target" ]; then
    info "当前已经在该版本（$target），无需切换。"
    press_enter
    return 0
  fi

  warn "即将切换到：$target"
  warn "切换完成后会自动重新安装依赖（npm install）。"
  if ! confirm "确认切换？"; then
    warn "已取消。"
    press_enter
    return 0
  fi

  if [ "$target" = "$defbr" ]; then
    info "拉取 ${defbr} 分支最新代码..."
    st_checkout "$defbr" || { press_enter; return 1; }
    local perr
    if ! perr=$(cd "$ST_DIR" && git pull --ff-only origin "$defbr" 2>&1); then
      error "拉取更新失败，git 错误信息如下："
      echo "$perr"
      press_enter
      return 1
    fi
  else
    info "拉取版本 $target ..."
    local ferr
    if ! ferr=$(cd "$ST_DIR" && git fetch --depth 1 origin tag "$target" 2>&1); then
      error "拉取版本 $target 失败，git 错误信息如下："
      echo "$ferr"
      press_enter
      return 1
    fi
    st_checkout "$target" || { press_enter; return 1; }
  fi

  info "正在重新安装依赖 (npm install)，视网络情况可能需要几分钟..."
  (cd "$ST_DIR" && npm install --no-audit --no-fund --omit=dev) \
    || { error "npm install 失败。"; press_enter; return 1; }

  echo
  info "切换完成！当前版本: $(git -C "$ST_DIR" log -1 --format='%h %cs %s' 2>/dev/null)"
  if [ "$target" != "$defbr" ]; then
    warn "提示：当前为固定版本模式；之后直接运行「更新」会自动切回 ${defbr} 再更新，无需手动操作。"
  fi
  press_enter
}

# ---------- 卸载 ----------
cmd_uninstall() {
  if ! is_installed; then
    error "未检测到 SillyTavern 安装（$ST_DIR 不存在）。"
    press_enter
    return 1
  fi
  warn "卸载将删除 $ST_DIR 目录，包括所有聊天记录、角色卡、世界书等数据（不可恢复！）"
  if confirm "确定要卸载吗？"; then
    rm -rf "$ST_DIR"
    info "已删除 $ST_DIR"
    # 自动关闭 Termux 自启动，避免下次打开 Termux 时触发自动重装
    if autostart_is_on; then
      autostart_remove
      info "已同步关闭 Termux 自启动。"
    fi
    if [ -f "$HOME/st.sh" ] && confirm "是否同时删除管理脚本 ~/st.sh ?"; then
      rm -f "$HOME/st.sh" "$MEM_LIMIT_FILE"
      rm -rf "$HOME/.st-tools-sync"
      info "已删除 ~/st.sh 及脚本配置/缓存。"
    fi
    info "卸载完成。依赖 (nodejs-lts, git) 已保留，如需一并移除:"
    info "  pkg uninstall nodejs-lts git"
  else
    warn "已取消卸载。"
  fi
  press_enter
}

# ---------- 状态 ----------
cmd_status() {
  local port mem_mb
  port=$(get_st_port)
  mem_mb=$(get_mem_limit)
  echo
  echo -e "  ${C_BORDER}╭─${NC} ${BOLD}${C_ACCENT}系统状态信息${NC} ${C_BORDER}───────────────────────────────────${NC}"
  echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}设备架构${NC}   ${C_TEXT}$(uname -m)${NC}"
  echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}Node.js${NC}    ${C_TEXT}$(node --version 2>/dev/null || echo '未安装')${NC}"
  echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}npm 版本${NC}   ${C_TEXT}$(npm --version 2>/dev/null || echo '未安装')${NC}"
  if [ -n "$mem_mb" ]; then
    echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}内存限制${NC}   ${C_ACCENT}${mem_mb} MB${NC} ${C_MUTED}(--max-old-space-size=${mem_mb})${NC}"
  else
    echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}内存限制${NC}   ${C_MUTED}默认（Node.js 自动分配）${NC}"
  fi
  if is_installed; then
    echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}安装状态${NC}   ${C_OK}● 已安装${NC}"
    echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}安装目录${NC}   ${C_TEXT}${ST_DIR}${NC}"
    echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}当前版本${NC}   ${C_TEXT}$(git -C "$ST_DIR" log -1 --format='%h %cs %s' 2>/dev/null)${NC}"
    echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}访问地址${NC}   ${C_KEY}http://127.0.0.1:${port}${NC}"
  else
    echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}安装状态${NC}   ${C_MUTED}○ 未安装${NC}"
  fi
  echo -e "  ${C_BORDER}╰──────────────────────────────────────────────────${NC}"
  press_enter
}

# ---------- 内存限制设置 ----------
set_mem_limit() {
  local mb="$1" total_mb=0 mem_info
  if ! [[ "$mb" =~ ^[0-9]+$ ]]; then
    error "无效的内存数值：$mb（请输入正整数，单位 MB，例如 4096）"
    return 1
  fi
  if [ "$mb" -lt 256 ]; then
    error "内存限制过小（${mb} MB），至少需要 256 MB，否则 SillyTavern 无法正常启动。"
    return 1
  fi
  if mem_info=$(get_device_mem_mb); then
    read -r total_mb _ <<< "$mem_info"
    if [ "$total_mb" -gt 0 ] && [ "$mb" -ge "$total_mb" ]; then
      warn "设置值（${mb} MB）已达到或超过设备总内存（${total_mb} MB），过高可能触发安卓系统杀后台。"
      if ! confirm "仍要强制设置为 ${mb} MB 吗？"; then
        warn "已取消修改。"
        return 1
      fi
    fi
  fi
  printf '%s\n' "$mb" > "$MEM_LIMIT_FILE"
  info "已将 SillyTavern 内存上限设置为 ${mb} MB（下次启动生效）。"
  return 0
}

clear_mem_limit() {
  rm -f "$MEM_LIMIT_FILE"
  info "已恢复默认内存设置（由 Node.js 自动分配，下次启动生效）。"
}

cmd_memory() {
  local arg="${1:-}"
  case "$arg" in
    "") ;; # 进入交互子菜单
    default|off|reset|0)
      clear_mem_limit
      return 0
      ;;
    status)
      local cur
      cur=$(get_mem_limit)
      if [ -n "$cur" ]; then
        echo "${cur} MB (--max-old-space-size=${cur})"
      else
        echo "默认（由 Node.js 自动分配）"
      fi
      return 0
      ;;
    *)
      set_mem_limit "$arg"
      return $?
      ;;
  esac

  local cur mem_info total_mb avail_mb choice custom
  while true; do
    cur=$(get_mem_limit)
    echo
    echo -e "  ${C_BORDER}╭─${NC} ${BOLD}${C_ACCENT}内存限制设置${NC} ${C_BORDER}───────────────────────────────────${NC}"
    if mem_info=$(get_device_mem_mb); then
      read -r total_mb avail_mb <<< "$mem_info"
      echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}设备内存${NC}   ${C_TEXT}${total_mb} MB${NC} ${C_MUTED}（当前可用 ${avail_mb} MB）${NC}"
    fi
    if [ -n "$cur" ]; then
      echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}当前上限${NC}   ${C_ACCENT}${BOLD}${cur} MB${NC} ${C_MUTED}(--max-old-space-size=${cur})${NC}"
    else
      echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}当前上限${NC}   ${C_MUTED}默认（由 Node.js 自动分配）${NC}"
    fi
    echo -e "  ${C_BORDER}╰──────────────────────────────────────────────────${NC}"
    echo
    echo -e "    ${C_KEY}1${NC}  ${C_TEXT}1024 MB${NC}   ${C_MUTED}1 GB · 小内存设备${NC}"
    echo -e "    ${C_KEY}2${NC}  ${C_TEXT}2048 MB${NC}   ${C_MUTED}2 GB · 常规推荐${NC}"
    echo -e "    ${C_KEY}3${NC}  ${C_TEXT}3072 MB${NC}   ${C_MUTED}3 GB · 均衡流畅${NC}"
    echo -e "    ${C_KEY}4${NC}  ${C_TEXT}4096 MB${NC}   ${C_MUTED}4 GB · 大角色卡 / 多插件推荐${NC}"
    echo -e "    ${C_KEY}5${NC}  ${C_TEXT}6144 MB${NC}   ${C_MUTED}6 GB · 大内存设备${NC}"
    echo -e "    ${C_KEY}6${NC}  ${C_TEXT}8192 MB${NC}   ${C_MUTED}8 GB · 旗舰大内存设备${NC}"
    echo -e "    ${C_KEY}7${NC}  ${C_TEXT}自定义大小${NC} ${C_MUTED}手动输入 MB 数值${NC}"
    echo -e "    ${C_KEY}8${NC}  ${C_TEXT}恢复默认${NC}   ${C_MUTED}由 Node.js 自动分配${NC}"
    echo
    echo -e "    ${C_MUTED}0  返回首页${NC}"
    echo -e "  ${C_BORDER}──────────────────────────────────────────────────${NC}"
    read -r -p "  ▸ 请选择 [0-8]: " choice
    case "$choice" in
      1) set_mem_limit 1024 ;;
      2) set_mem_limit 2048 ;;
      3) set_mem_limit 3072 ;;
      4) set_mem_limit 4096 ;;
      5) set_mem_limit 6144 ;;
      6) set_mem_limit 8192 ;;
      7)
        read -r -p "请输入内存上限（单位 MB，如 4096，回车取消）: " custom
        if [ -n "$custom" ]; then
          set_mem_limit "$custom"
        fi
        ;;
      8) clear_mem_limit ;;
      0) return ;;
      *) warn "无效选择，请重新输入。" ;;
    esac
  done
}

# ---------- Termux 自启动 ----------
# 原理：向 ~/.bashrc 写入一段配置，每次打开 Termux 时自动执行。
# 用带标记的代码块管理，可随时开启/关闭/切换模式。

autostart_is_on() {
  [ -f "$HOME/.bashrc" ] && grep -qF "$AUTOSTART_BEGIN" "$HOME/.bashrc"
}

# 用纯 bash 删除 ~/.bashrc 中的自启动配置块（避免依赖 sed，且保留无末尾换行符的最后一行）
autostart_remove() {
  if [ -f "$HOME/.bashrc" ] && autostart_is_on; then
    local tmp line skip=0
    tmp="$HOME/.bashrc.st.tmp"
    : > "$tmp"
    while IFS= read -r line || [ -n "$line" ]; do
      if [ "$line" = "$AUTOSTART_BEGIN" ]; then
        skip=1
      fi
      if [ "$skip" = "0" ]; then
        printf '%s\n' "$line" >> "$tmp"
      fi
      if [ "$line" = "$AUTOSTART_END" ]; then
        skip=0
      fi
    done < "$HOME/.bashrc"
    mv -f "$tmp" "$HOME/.bashrc"
    info "已清除旧的自动启动配置。"
  fi
}

# $1 = menu（默认）| direct
autostart_write() {
  autostart_remove
  # 若 ~/.bashrc 非空且末尾没有换行符，先补换行符，避免标记拼接到上一行末尾
  if [ -s "$HOME/.bashrc" ] && [ -n "$(tail -c 1 "$HOME/.bashrc" 2>/dev/null)" ]; then
    printf '\n' >> "$HOME/.bashrc"
  fi
  {
    echo "$AUTOSTART_BEGIN"
    echo "# 由 st.sh 自动管理，请勿手动修改；临时跳过可执行: export ST_SKIP_AUTOSTART=1"
    echo 'if [[ $- == *i* ]] && [ -f "$HOME/st.sh" ] && [ -z "$ST_SKIP_AUTOSTART" ]; then'
    if [ "$1" = "direct" ]; then
      echo '    bash "$HOME/st.sh" start'
    else
      echo '    bash "$HOME/st.sh"'
    fi
    echo 'fi'
    echo "$AUTOSTART_END"
  } >> "$HOME/.bashrc"
}

# 自启动设置（支持命令行参数或交互子菜单）
cmd_autostart() {
  local mode="${1:-}"
  case "$mode" in
    on)
      autostart_write menu
      info "已开启自启动（管理菜单模式），下次打开 Termux 生效。"
      return
      ;;
    direct)
      autostart_write direct
      info "已开启自启动（直接启动模式），下次打开 Termux 生效。"
      return
      ;;
    off)
      autostart_remove
      info "已关闭自启动。"
      return
      ;;
    status)
      if autostart_is_on; then
        if grep -q 'st.sh" start' "$HOME/.bashrc"; then
          echo "已开启（打开 Termux 直接启动 SillyTavern）"
        else
          echo "已开启（打开 Termux 显示管理菜单）"
        fi
      else
        echo "未开启"
      fi
      return
      ;;
    "") ;; # 进入交互子菜单
    *)
      warn "未知参数: $1"
      return 1
      ;;
  esac

  while true; do
    echo
    echo -e "  ${C_BORDER}╭─${NC} ${BOLD}${C_ACCENT}Termux 自启动设置${NC} ${C_BORDER}──────────────────────────────${NC}"
    if autostart_is_on; then
      if grep -q 'st.sh" start' "$HOME/.bashrc"; then
        echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}当前状态${NC}   ${C_OK}● 已开启${NC} ${C_MUTED}（打开 Termux 直接启动 SillyTavern）${NC}"
      else
        echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}当前状态${NC}   ${C_OK}● 已开启${NC} ${C_MUTED}（打开 Termux 自动显示管理面板）${NC}"
      fi
    else
      echo -e "  ${C_BORDER}│${NC}  ${C_LABEL}当前状态${NC}   ${C_MUTED}○ 未开启${NC}"
    fi
    echo -e "  ${C_BORDER}╰──────────────────────────────────────────────────${NC}"
    echo
    echo -e "    ${C_KEY}1${NC}  ${C_TEXT}管理面板模式${NC}  ${C_MUTED}打开 Termux 自动显示管理面板${NC}"
    echo -e "    ${C_KEY}2${NC}  ${C_TEXT}直接启动模式${NC}  ${C_MUTED}打开 Termux 直接启动 SillyTavern${NC}"
    echo -e "    ${C_DANGER}3${NC}  ${C_TEXT}关闭自启动${NC}    ${C_MUTED}取消打开 Termux 自动执行${NC}"
    echo
    echo -e "    ${C_MUTED}0  返回首页${NC}"
    echo -e "  ${C_BORDER}──────────────────────────────────────────────────${NC}"
    read -r -p "  ▸ 请选择 [0-3]: " choice
    case "$choice" in
      1)
        autostart_write menu
        info "已开启自启动（管理菜单模式），下次打开 Termux 生效。"
        ;;
      2)
        autostart_write direct
        info "已开启自启动（直接启动模式），下次打开 Termux 生效。"
        ;;
      3)
        autostart_remove
        info "已关闭自启动。"
        ;;
      0) return ;;
      *) warn "无效选择，请重新输入。" ;;
    esac
  done
}

# ---------- 交互式菜单 ----------
cmd_menu() {
  local installed choice mem_mb mem_text port ver_label node_ver
  local status_badge autostart_badge
  # 晶蓝皇冠 V 徽标（TrueColor 半块字符渲染，18 列 × 8 行，透明底无黑框）
  local logo_0='        \033[38;2;32;51;66m▄\033[38;2;57;88;111m▄\033[0m        '
  local logo_1='      \033[38;2;28;40;59;48;2;6;18;42m▀\033[49;38;2;91;106;140m▄\033[38;2;22;32;47;48;2;98;123;171m▀\033[38;2;62;87;121;48;2;102;141;207m▀\033[49;38;2;107;115;144m▄\033[38;2;31;42;65;48;2;55;73;111m▀\033[0m      '
  local logo_2='   \033[38;2;69;89;131;48;2;10;29;57m▀\033[38;2;116;148;189;48;2;43;104;174m▀\033[38;2;141;167;190;48;2;156;207;255m▀\033[38;2;114;134;162;48;2;163;198;255m▀\033[38;2;73;79;103;48;2;50;64;90m▀\033[49;38;2;87;107;141m▀\033[38;2;55;69;104m▀\033[38;2;98;104;131m▀\033[38;2;46;74;109;48;2;34;68;126m▀\033[38;2;41;110;178;48;2;78;148;236m▀\033[38;2;135;153;185;48;2;142;172;231m▀\033[38;2;103;119;152;48;2;48;67;107m▀\033[38;2;44;56;80;48;2;45;61;92m▀\033[49;38;2;96;141;177m▄\033[38;2;58;97;109m▄\033[0m'
  local logo_3='    \033[38;2;0;18;48m▀\033[38;2;83;155;219;48;2;2;35;96m▀\033[38;2;161;196;249;48;2;127;149;194m▀\033[38;2;105;147;210;48;2;157;203;255m▀\033[38;2;25;30;40;48;2;67;99;150m▀\033[0m \033[38;2;30;37;55;48;2;120;146;172m▀\033[38;2;63;110;190;48;2;144;194;253m▀\033[38;2;96;145;222;48;2;77;137;208m▀\033[38;2;72;103;162;48;2;28;39;58m▀\033[0m \033[38;2;110;137;164m▄\033[38;2;84;129;178;48;2;72;89;116m▀\033[49;38;2;38;75;105m▀\033[0m'
  local logo_4='  \033[38;2;40;42;45m▄\033[38;2;17;24;38;48;2;65;85;128m▀\033[38;2;40;57;90;48;2;18;27;43m▀\033[49;38;2;8;12;30m▀\033[38;2;30;63;127;48;2;8;27;64m▀\033[38;2;115;157;235;48;2;70;103;166m▀\033[38;2;81;124;204;48;2;146;181;241m▀\033[38;2;53;71;113;48;2;40;83;182m▀\033[38;2;160;222;245;48;2;70;135;234m▀\033[38;2;116;154;198;48;2;63;109;174m▀\033[38;2;27;40;82;48;2;50;87;107m▀\033[38;2;36;45;54;48;2;49;78;107m▀\033[49;38;2;94;122;153m▀\033[38;2;94;132;164m▀\033[0m  '
  local logo_5='  \033[38;2;66;106;156;48;2;65;106;157m▀\033[38;2;58;81;108;48;2;45;112;198m▀\033[49;38;2;45;82;138m▄\033[38;2;76;104;147m▄\033[38;2;104;114;139m▄\033[38;2;61;81;122;48;2;75;98;137m▀\033[38;2;173;203;232;48;2;86;128;184m▀\033[38;2;126;172;231;48;2;99;156;231m▀\033[38;2;85;153;225;48;2;22;60;130m▀\033[49;38;2;56;102;127m▀\033[38;2;23;40;46m▀\033[0m     '
  local logo_6='   \033[38;2;26;46;77m▀\033[38;2;51;70;96m▀\033[38;2;40;53;75m▀\033[0m  \033[38;2;66;113;163;48;2;54;80;103m▀\033[38;2;111;155;219;48;2;73;110;151m▀\033[49;38;2;28;33;47m▀\033[0m       '
  local logo_7='                  '

  while true; do
    clear
    installed=0
    is_installed && installed=1
    port=$(get_st_port)
    ver_label=$(get_st_version_label)
    node_ver=$(node --version 2>/dev/null || echo "未安装")
    mem_mb=$(get_mem_limit)
    if [ -n "$mem_mb" ]; then
      mem_text="${C_WARN}${mem_mb} MB${NC}"
    else
      mem_text="${C_MUTED}自动${NC}"
    fi

    if [ "$installed" = "1" ]; then
      status_badge="${C_OK}● 已安装${NC}"
    else
      status_badge="${C_MUTED}○ 未安装${NC}"
    fi

    if autostart_is_on; then
      if grep -q 'st.sh" start' "$HOME/.bashrc"; then
        autostart_badge="${C_OK}● 直接启动${NC}"
      else
        autostart_badge="${C_OK}● 菜单模式${NC}"
      fi
    else
      autostart_badge="${C_MUTED}○ 已关闭${NC}"
    fi

    echo
    echo -e "  ${logo_0}   ${C_BORDER}╭─${NC} ${BOLD}${C_ACCENT}SillyTavern${NC} ${C_TEXT}控制面板${NC} ${C_BORDER}────────────${NC}"
    echo -e "  ${logo_1}   ${C_BORDER}│${NC}  ${C_LABEL}状态${NC}  ${status_badge}"
    echo -e "  ${logo_2}   ${C_BORDER}│${NC}  ${C_LABEL}版本${NC}  ${C_TEXT}${ver_label}${NC}"
    echo -e "  ${logo_3}   ${C_BORDER}│${NC}  ${C_LABEL}自启${NC}  ${autostart_badge}"
    echo -e "  ${logo_4}   ${C_BORDER}│${NC}  ${C_LABEL}内存${NC}  ${mem_text}"
    echo -e "  ${logo_5}   ${C_BORDER}│${NC}  ${C_LABEL}地址${NC}  ${C_KEY}127.0.0.1:${port}${NC}"
    echo -e "  ${logo_6}   ${C_BORDER}│${NC}  ${C_LABEL}Node${NC}  ${C_TEXT}${node_ver}${NC}"
    echo -e "  ${logo_7}   ${C_BORDER}╰───────────────────────────────────${NC}"
    echo
    if [ "$installed" = "1" ]; then
      echo -e "  ${C_MUTED}服务管理${NC}"
      echo -e "    ${C_OK}${BOLD}1${NC}  ${BOLD}${C_TEXT}启动 SillyTavern${NC}   ${C_MUTED}启动本地服务${NC}"
      echo -e "    ${C_KEY}2${NC}  ${C_TEXT}更新 SillyTavern${NC}   ${C_MUTED}拉取最新版与管理脚本${NC}"
      echo -e "    ${C_DANGER}3${NC}  ${C_DANGER}卸载 SillyTavern${NC}   ${C_MUTED}删除程序与本地数据${NC}"
      echo -e "    ${C_KEY}4${NC}  ${C_TEXT}查看状态信息${NC}       ${C_MUTED}系统环境与版本详情${NC}"
      echo
      echo -e "  ${C_MUTED}进阶配置${NC}"
      echo -e "    ${C_KEY}5${NC}  ${C_TEXT}Termux 自启动${NC}      ${C_MUTED}菜单模式 / 直接启动 / 关闭${NC}"
      echo -e "    ${C_KEY}6${NC}  ${C_TEXT}切换酒馆版本${NC}       ${C_MUTED}切换历史版本或回退${NC}"
      echo -e "    ${C_KEY}7${NC}  ${C_TEXT}设置内存限制${NC}       ${C_MUTED}调整内存上限防闪退${NC}"
    else
      echo -e "  ${C_MUTED}开始使用${NC}"
      echo -e "    ${C_OK}${BOLD}1${NC}  ${BOLD}${C_TEXT}一键安装 SillyTavern${NC}  ${C_MUTED}自动装依赖并配置环境${NC}"
      echo -e "    ${C_KEY}2${NC}  ${C_TEXT}查看状态信息${NC}          ${C_MUTED}检查当前系统环境${NC}"
      echo -e "    ${C_KEY}3${NC}  ${C_TEXT}Termux 自启动${NC}         ${C_MUTED}设置打开自动运行${NC}"
      echo -e "    ${C_KEY}4${NC}  ${C_TEXT}设置内存限制${NC}          ${C_MUTED}预设 Node.js 内存上限${NC}"
    fi
    echo
    echo -e "    ${C_MUTED}0  退出面板${NC}"
    echo
    echo -e "  ${C_BORDER}─────────────────────────────────────────────────────────${NC}"
    if [ "$installed" = "1" ]; then
      read -r -p "  ▸ 请选择操作 [0-7]: " choice
      case "$choice" in
        1) cmd_start ;;
        2) cmd_update ;;
        3) cmd_uninstall ;;
        4) cmd_status ;;
        5) cmd_autostart ;;
        6) cmd_switch ;;
        7) cmd_memory ;;
        0)
          echo
          echo -e "  ${C_MUTED}再见！${NC}"
          break
          ;;
        *) warn "无效选择，请重新输入。"; sleep 1 ;;
      esac
    else
      read -r -p "  ▸ 请选择操作 [0-4]: " choice
      case "$choice" in
        1) FROM_MENU=1 cmd_install ;;
        2) cmd_status ;;
        3) cmd_autostart ;;
        4) cmd_memory ;;
        0)
          echo
          echo -e "  ${C_MUTED}再见！${NC}"
          break
          ;;
        *) warn "无效选择，请重新输入。"; sleep 1 ;;
      esac
    fi
  done
}

# ---------- 入口 ----------
usage() {
  echo "用法: bash st.sh [命令]"
  echo
  echo "命令:"
  echo "  (无参数)    打开交互式管理菜单"
  echo "  install     一键安装 SillyTavern"
  echo "  start       启动 SillyTavern"
  echo "  update      更新 SillyTavern"
  echo "  uninstall   卸载 SillyTavern"
  echo "  status      查看状态信息"
  echo "  autostart   设置 Termux 自启动（可用参数: on/direct/off/status）"
  echo "  switch      切换酒馆版本（可用参数: 版本号，如 switch 1.10.2）"
  echo "  memory      设置 Node.js 内存上限（可用参数: MB数值/default/status，如 memory 4096）"
  echo "  help        显示本帮助"
}

main() {
  case "${1:-}" in
    "")
      if [ "$NONINTERACTIVE" = "1" ]; then
        cmd_install
      elif ! is_installed; then
        # 首次使用：直接自动安装 SillyTavern，无需手动选择
        warn "检测到尚未安装 SillyTavern，自动进入一键安装..."
        echo
        cmd_install
      else
        cmd_menu
      fi
      ;;
    install)        cmd_install ;;
    start)          cmd_start ;;
    update)         cmd_update ;;
    uninstall)      cmd_uninstall ;;
    status|info)    cmd_status ;;
    autostart)      cmd_autostart "${2:-}" ;;
    switch)         cmd_switch "${2:-}" ;;
    memory|mem)     cmd_memory "${2:-}" ;;
    help|-h|--help) usage ;;
    *)
      warn "未知命令: $1"
      usage
      exit 1
      ;;
  esac
}

main "$@"
