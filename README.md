# Termux 一键安装 SillyTavern

在安卓手机 / 平板的 **Termux** 中一键安装并管理 [SillyTavern](https://github.com/SillyTavern/SillyTavern)（AI 聊天前端），提供中文交互式管理菜单，支持启动、更新、卸载，全程无需敲复杂命令。

> 本项目与 SillyTavern 官方无关联，仅提供 Termux 环境的自动化安装与管理脚本。

## ✨ 功能特性

- **一键安装**：自动更新软件源、安装依赖、克隆官方仓库、npm 安装依赖
- **自动自启动**：安装完成后默认开启，重启 Termux 自动弹出管理菜单
- **交互式菜单**：启动 / 更新 / 卸载 / 查看状态 / 切换版本 / 内存限制 / 网络加速，中文提示
- **架构检测**：仅适配 `aarch64` 设备，其他架构友好提示并退出
- **国内免代理加速**：自动检测 GitHub 连通性，直连受限时自动启用国内加速镜像、Termux 国内软件源及 npmmirror 镜像
- **安全默认**：默认仅本机 `localhost` 访问，不暴露到局域网
- **支持管道安装**：`curl | bash` 也能用（自动采用默认选项安装）

## 📱 环境要求

| 项目 | 要求 |
|---|---|
| 系统 | Android 8.0 及以上 |
| 终端 | Termux（请使用 [F-Droid](https://f-droid.org/packages/com.termux/) 或 [GitHub](https://github.com/termux/termux-app/releases) 版本，Play 商店版已无法使用） |
| 架构 | aarch64 (arm64)，Termux 中运行 `uname -m` 可查看 |
| 存储 | 建议预留 2GB 以上空间 |

> 💡 首次使用 Termux 建议先执行 `pkg update -y && pkg upgrade -y`；如需读写手机共享存储（可选），运行 `termux-setup-storage` 并授予权限。

## 🚀 一键安装
!!!都推荐开代理，不然特别慢

**方法一（推荐 · 国内免代理首选）：gh-proxy 国内加速网关，无需安装 git**

```bash
curl -fsSL https://gh-proxy.com/https://raw.githubusercontent.com/Asuccc/asucooo-st/v1.8/st.sh -o ~/st.sh && bash ~/st.sh
```

> 若出现连接慢或超时，可使用下面任一国内备用线路（同一个稳定版 `v1.8` 脚本）：
>
> ```bash
> # 备用 1：ghfast 加速网关
> curl -fsSL https://ghfast.top/https://raw.githubusercontent.com/Asuccc/asucooo-st/v1.8/st.sh -o ~/st.sh && bash ~/st.sh
>
> # 备用 2：jsDelivr (gcore 节点，避免 cdn.jsdelivr.net 国内重置)
> curl -fsSL https://gcore.jsdelivr.net/gh/Asuccc/asucooo-st@v1.8/st.sh -o ~/st.sh && bash ~/st.sh
> ```

**方法二：GitHub 官方 raw —— 海外网络或已开代理直连更快**

```bash
curl -fsSL https://raw.githubusercontent.com/Asuccc/asucooo-st/main/st.sh -o ~/st.sh && bash ~/st.sh
```

**方法三：git 方式 —— 自动安装 git，始终获取最新版**

```bash
pkg install -y git && rm -rf ~/.st-tools-sync && git clone --depth 1 https://gh-proxy.com/https://github.com/Asuccc/asucooo-st.git ~/.st-tools-sync && cp ~/.st-tools-sync/st.sh ~/st.sh && bash ~/st.sh
```

**脚本检测到尚未安装 SillyTavern 时，会自动进入一键安装**（更新软件源 → 装依赖 → 克隆酒馆 → 装依赖 → 开启自启动），全程无需手动选择；安装完成后自动打开管理面板。已安装过的情况下直接打开管理面板：

```bash
bash ~/st.sh
```

安装完成后，用手机浏览器访问 **http://127.0.0.1:8000** 即可进入 SillyTavern 界面。

## 📖 日常使用

```bash
bash ~/st.sh
```

在菜单中即可完成启动、更新、卸载等操作。

| 命令 | 说明 |
|---|---|
| `bash ~/st.sh` | 打开管理菜单 |
| `bash ~/st.sh start` | 直接启动 |
| `bash ~/st.sh update` | 更新到最新版 |
| `bash ~/st.sh uninstall` | 卸载（删除全部数据） |
| `bash ~/st.sh status` | 查看状态信息 |
| `bash ~/st.sh autostart` | 设置打开 Termux 自启动 |
| `bash ~/st.sh switch` | 切换酒馆版本（如 `switch 1.10.2`） |
| `bash ~/st.sh memory` | 设置内存上限（防内存不足闪退，如 `memory 4096`） |
| `bash ~/st.sh mirror` | 设置国内免代理加速镜像（GitHub / npm） |

## 🔄 Termux 自启动

**安装完成后无需重启**：脚本会自动打开一次管理菜单，当场即可使用；之后每次打开 Termux 也会自动弹出管理菜单（默认已开启，无需手动设置）。

如需切换模式或关闭，打开管理菜单选择「**5) 设置 Termux 自启动**」：

1. 运行 `bash ~/st.sh` 打开管理菜单，选择「5) 设置 Termux 自启动」
2. 选择模式：
   - **1) 管理菜单模式**：打开 Termux 自动显示管理菜单（默认，推荐）
   - **2) 直接启动模式**：打开 Termux 直接启动 SillyTavern 服务
   - **3) 关闭**：取消自启动

也可以用命令直接设置：

```bash
bash ~/st.sh autostart on       # 开启（管理菜单模式）
bash ~/st.sh autostart direct   # 开启（直接启动模式）
bash ~/st.sh autostart off      # 关闭
bash ~/st.sh autostart status   # 查看当前状态
```

> 原理：脚本会向 `~/.bashrc` 写入一段带标记的配置块（`# >>> ST-AUTOSTART-BEGIN >>>`），由脚本统一管理，重复设置不会产生冗余。
>
> 临时跳过自启动：在 Termux 里先执行 `export ST_SKIP_AUTOSTART=1` 再打开新会话即可。

## 🔄 切换酒馆版本

在管理面板选择「**6) 切换酒馆版本**」，可查看并切换到 SillyTavern 任意历史版本：

- 输入列表编号，或直接输入完整版本号（如 `1.10.2`）
- 输入 `0` 或默认分支名（如 `release`）可切回跟随最新版
- **切换完成后自动重新安装依赖**（npm install），无需手动操作
- 固定版本模式下直接运行「更新」会自动切回默认分支再更新，无需手动操作

也可以用命令直接切换：

```bash
bash ~/st.sh switch          # 交互式选择版本
bash ~/st.sh switch 1.10.2   # 直接切换到指定版本
```

## 🧠 设置内存限制

如果加载大型角色卡、长聊天记录或较多插件时出现 `JavaScript heap out of memory` 等内存不足闪退报错，可以在管理面板选择「**7) 设置内存限制**」调整 Node.js 内存上限（`--max-old-space-size`）：

- 内置 `1024 MB` ~ `8192 MB` 常用预设，也支持自定义输入 MB 数值或恢复默认
- 自动读取设备总内存与当前可用内存供参考，设置过高时会给出提醒
- 设置会保存在 `~/.st-memory-limit`，下次启动 SillyTavern 时自动生效

也可以用命令直接设置：

```bash
bash ~/st.sh memory          # 交互式选择内存上限
bash ~/st.sh memory 4096     # 直接设置为 4096 MB (4 GB)
bash ~/st.sh memory default  # 恢复默认（由 Node.js 自动分配）
bash ~/st.sh memory status   # 查看当前内存限制
```

## 🌐 国内免代理网络加速

脚本默认开启**自动探测模式**：安装、更新、切换版本时，如果检测到无法直连 GitHub，会自动切换至国内加速镜像（`gh-proxy.com` / `ghfast.top` / `hk.gh-proxy.org`），并在安装时自动切换 Termux 清华/中科大源与 npmmirror，全程无需代理。

如需手动指定镜像、填写自建加速地址，或已开代理想强制直连，可在首页选择「**8) 网络加速设置**」，或使用命令：

```bash
bash ~/st.sh mirror                        # 交互式设置
bash ~/st.sh mirror auto                   # 自动探测模式（默认）
bash ~/st.sh mirror https://gh-proxy.com/  # 指定加速前缀
bash ~/st.sh mirror direct                 # 关闭加速（强制直连）
bash ~/st.sh mirror status                 # 查看当前模式
```

## 🔌 配置模型后端

SillyTavern 是一个前端界面，**需要连接模型后端才能对话**：

- **远程 API**：在界面右上角「设置」中填入 OpenAI 兼容 API / Claude / Gemini 等服务的 Key 与地址（也可使用各类中转 / 代理服务）
- **本地模型**：可在 Termux 或局域网内其他设备运行 KoboldCpp / llama.cpp 等推理服务，然后在设置中选择对应 API 类型并填写地址
- 详细配置请参考 [SillyTavern 官方文档](https://docs.sillytavern.app/)

## ❓ 常见问题

**Q: 安装/更新时提示「管理脚本同步失败」？**

A: 管理脚本自更新优先走 `github.com` 的 git，失败一般是网络波动，稍后重试 `bash ~/st.sh update` 即可；也可以重新执行「方法三」的 git 安装命令强制拉取最新版。

**Q: npm install 很慢或失败？**

A: 安装时选择切换国内镜像，或手动执行 `npm config set registry https://registry.npmmirror.com` 后重新运行安装。

**Q: 提示「未检测到 pkg 命令」？**

A: 请确认使用的是 Termux 终端（而不是 proot 里的 Debian 等其他环境）。

**Q: 提示架构不支持？**

A: 本脚本仅适配 `aarch64`，运行 `uname -m` 查看你的设备架构。

**Q: 如何在电脑浏览器上访问手机里的 SillyTavern？**

A: 手机和电脑连接同一 WiFi，首次启动后会生成 `~/SillyTavern/config.yaml`（注意不要修改 `default/config.yaml` 模板，否则会影响后续更新），编辑 `~/SillyTavern/config.yaml`：

```yaml
listen: true        # 开启局域网监听
whitelistMode: true # 建议开启白名单模式（在 whitelist 中添加电脑的局域网 IP）
basicAuthMode: true # 建议开启账号密码认证（在 basicAuthUser 中设置用户名和密码）
```

保存并重启 SillyTavern 后，即可通过 `http://手机局域网IP:8000` 访问。

**Q: 如何修改端口？**

A: 编辑 `~/SillyTavern/config.yaml` 中的顶层 `port` 字段，然后重启（脚本会自动读取修改后的端口）。

**Q: 聊天记录存在哪里？**

A: 存放在 `~/SillyTavern/data/` 目录下，卸载前请自行备份。

## ⚠️ 免责声明

本脚本仅用于技术学习与合法用途。使用 SillyTavern 及所连接的任何模型服务时，请遵守相关服务条款与当地法律法规。

## 📄 许可证

[MIT](LICENSE)
