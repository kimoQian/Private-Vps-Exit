# Private VPS Exit（从 0 搭建私人美国代理 VPS）

一套从 0 开始在 **AWS Lightsail（或任意 Ubuntu 24.04 VPS）** 上搭建个人专属出口的完整教程、自动化部署脚本、多端分流模板与防泄漏自检工具。

默认采用 **VLESS + XTLS-Vision + REALITY（TCP `443`）**，无需域名与证书，在 **校园网 Wi-Fi、5G 蜂窝、家庭宽带** 下均可不依赖第三方机场直连，同时默认仅代理指定海外站点，国内应用与系统更新全部直连。

---

## 架构概览

```mermaid
flowchart LR
    W["Windows (Clash Verge Rev / sing-box)"] -- "VLESS + Vision + REALITY (TCP 443)" --> S["Ubuntu 24.04 VPS (sing-box 非特权用户)"]
    I["iPhone (Shadowrocket)"] -- "VLESS + Vision + REALITY (TCP 443)" --> S
    S -- "nftables + sing-box 双重拦截私网/元数据" --> N["公网 IPv4 (AI / X / YouTube / Google / Telegram / IG / 常用站)"]
    W -. "直连 (本地系统 DNS + IPv6)" .-> CN["国内站点 / 校园网 / 系统更新"]
    I -. "直连 (本地系统 DNS + IPv6)" .-> CN
```

### 为什么选 VLESS + REALITY（TCP `443`）而非裸 WireGuard（UDP `51820`）？
- **穿透校园网与限制网络**：实测部分校园网与宽带 NAT 会丢弃 WireGuard 跨境 UDP `51820` 回包，导致客户端无法完成握手；标准 TCP `443` + REALITY（TLS 1.3 指纹伪装）可稳定穿透校园网、5G 与家用宽带。
- **零域名、零证书维护**：借用公开 TLS 1.3 站点握手，无需购买域名或续签证书。
- **更低维护成本与安全隔离**：
  - 服务端 `sing-box` 以独立非特权用户运行，仅授予 `CAP_NET_BIND_SERVICE` 监听 443。
  - 服务端路由与内核 `nftables` **双重拦截**私网、回环及 AWS 实例元数据地址（`169.254.169.254`），防止 SSRF 或横向访问。
  - 每台设备分配**独立 UUID**，设备丢失时可单独吊销，不影响其他设备。

---

## 仓库目录结构

| 路径 | 用途 |
| --- | --- |
| `README.md` | 本文档：从 0 到 1 完整部署、客户端配置、排障与维护指南 |
| `scripts/install-server.sh` | Ubuntu 24.04 一键服务端部署脚本（安装 `sing-box`、生成密钥/UUID、配置 `nftables` 与 `systemd`） |
| `scripts/Render-ClientConfigs.ps1` | Windows 本机配置渲染脚本：将仓库脱敏模板填充为成品配置并输出到仓库外目录，防密钥入库 |
| `lightsail-preflight/server-singbox-reality.json.example` | 服务端 `sing-box` VLESS + REALITY 脱敏模板 |
| `lightsail-preflight/clash-verge-reality.yaml.example` | Windows **Clash Verge Rev** 原生直连分流模板（无需开命令行） |
| `lightsail-preflight/shadowrocket-ohio-ai-standalone.conf.example` | iPhone **Shadowrocket** 独立分流模板（无第三方机场模式） |
| `lightsail-preflight/shadowrocket-ohio-ai.sgmodule.example` | iPhone **Shadowrocket** 共存模块模板（叠加在现有机场配置上，不覆盖远程订阅） |
| `lightsail-preflight/client-domain-split.json.example` | `sing-box` 客户端分流模板（备用 CLI / TUN 参考） |
| `lightsail-preflight/Test-Preflight.ps1` | 本地预检脚本：校验模板占位符、跨端规则一致性、防密钥/UUID 误提交、`sing-box` / `mihomo` 语法与月流量估算 |
| `lightsail-preflight/README.md` | AWS Lightsail Ohio 部署前预检记录、费用核对与验收清单 |

> **安全约定**：本仓库只存放脱敏模板（`*.example`）与脚本，**绝不提交**任何真实公网 IP、私钥、UUID 或成品配置；`.gitignore` 与 `Test-Preflight.ps1` 均内置防泄漏保护。

---

## Step 0：费用与配额说明（以 AWS Lightsail 为例）

- **推荐规格**：`us-east-2`（Ohio）Linux/Unix → OS Only → **Ubuntu 24.04 LTS** → Dual-stack → **`nano_3_0`**（2 vCPU / 0.5 GB 内存 / 20 GB SSD / 1024 GB 月流量，\$5/月）。
- **流量计算**：Lightsail 月配额按**入站 + 出站合并计算**（1024 GB 双向 ≈ **512 GB 实际代理流量**），Ohio 超额公网出站 **\$0.09/GB**。个人日常 AI + 偶尔刷 YouTube / X / Instagram / Google / Telegram 完全够用。
- **静态 IP 计费**：绑定在运行/存在的 Lightsail 实例上**免费（\$0）**；若实例删除后未释放静态 IP，闲置静态 IP 会按小时计费。
- **停机仍计费**：Lightsail 普通「停止（Stop）」实例仍按小时计费，彻底不用时必须**删除实例并释放静态 IP**。

---

## Step 1：创建 VPS、绑定静态 IP 与防火墙

### 方式 A：AWS 控制台操作
1. 在选定区域（如 `us-east-2`）创建 Lightsail 实例：**Linux/Unix → OS Only → Ubuntu 24.04 LTS → Dual-stack → `nano_3_0`**，命名为 `private-ohio-exit`。
2. 在实例「Networking（网络）」页点击 **Attach static IP**，创建并绑定同区域静态 IP（例如 `private-ohio-exit-ip`），记下固定公网 IPv4。
3. 配置 **IPv4 防火墙**（IPv6 入站保持关闭）：
   - 保留 **TCP `22`**，但**务必限制来源 IP** 为你自己的公网 IP（`<你的公网IP>/32`）以及 Lightsail 网页终端（`lightsail-connect`），**不要对 `0.0.0.0/0` 开放 22 端口**。
   - 新增 **TCP `443`**，来源 `0.0.0.0/0`（供 VLESS + REALITY 使用）。

### 方式 B：AWS CLI 参考命令
```powershell
# 1. 分配并绑定静态 IP
aws lightsail allocate-static-ip --region us-east-2 --static-ip-name private-ohio-exit-ip
aws lightsail attach-static-ip --region us-east-2 --static-ip-name private-ohio-exit-ip --instance-name private-ohio-exit

# 2. 仅放行 TCP 443（全网）与受限 TCP 22（替换 <YOUR_PUBLIC_IP>）
aws lightsail put-instance-public-ports --region us-east-2 --instance-name private-ohio-exit `
  "fromPort=443,toPort=443,protocol=tcp,cidrs=[0.0.0.0/0]" `
  "fromPort=22,toPort=22,protocol=tcp,cidrs=[<YOUR_PUBLIC_IP>/32],cidrListAliases=[lightsail-connect]"
```

---

## Step 2：一键部署服务端（Ubuntu 24.04）

通过 SSH（或 Lightsail 控制台网页终端）登录到 Ubuntu 实例，上传并运行 `scripts/install-server.sh`：

```bash
# 从本地上传脚本（或在服务器克隆本仓库后直接执行）
scp -i <your-ssh-key> scripts/install-server.sh ubuntu@<SERVER_IP>:/tmp/install-server.sh
ssh -i <your-ssh-key> ubuntu@<SERVER_IP> "bash /tmp/install-server.sh && rm -f /tmp/install-server.sh"
```

脚本会自动完成：
1. 安装官方 `sing-box` 二进制（自动识别 `amd64` / `arm64`）
2. 创建独立无登录权限的系统用户 `ohio-singbox`
3. 生成全新的 **Reality 密钥对**（私钥仅写入 `/etc/sing-box/config.json`，权限 `0640`，不打印到终端）、**ShortID** 以及 **Windows / iPhone 独立 UUID**
4. 配置 `/etc/nftables.d/private-exit-singbox.nft` 封禁 `ohio-singbox` 访问私网、回环、IPv6 与 AWS 元数据
5. 注册并启动加固后的 `sing-box.service`（开机自启）

执行完毕后，终端会打印客户端所需的非敏感参数：`SERVER_IP`、`REALITY_PUBLIC_KEY`、`REALITY_SHORT_ID`、`WINDOWS_UUID`、`IPHONE_UUID` 以及 iPhone `vless://` 导入链接。

---

## Step 3：生成并导入客户端配置

### 1. 在 Windows 本地一键渲染全部客户端配置（自动隔离在仓库之外）
在项目根目录运行 `scripts/Render-ClientConfigs.ps1`，把 Step 2 输出的参数填入（成品默认输出到 `%LOCALAPPDATA%\PrivateOhioExit\`，脚本会拒绝写入 Git 仓库目录）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Render-ClientConfigs.ps1 `
  -ServerIp '<SERVER_IP>' `
  -WindowsUuid '<WINDOWS_UUID>' `
  -IphoneUuid '<IPHONE_UUID>' `
  -RealityPublicKey '<REALITY_PUBLIC_KEY>' `
  -RealityShortId '<REALITY_SHORT_ID>'
```

渲染完成后会在 `%LOCALAPPDATA%\PrivateOhioExit\` 生成 4 个成品文件：
- `Ohio-Clash.yaml`
- `Ohio-AI-Standalone-Shadowrocket.conf`
- `Ohio-AI-Shadowrocket.sgmodule`
- `iphone-reality-uri.txt`

### 2. Windows 客户端（Clash Verge Rev 原生直连，免命令行）
1. 安装 [Clash Verge Rev](https://github.com/clash-verge-rev/clash-verge-rev)。
2. 退出其他正在占系统代理/TUN 的代理软件（避免双 TUN 或端口冲突）。
3. 在 Clash Verge Rev「配置（Profiles）」中导入 `%LOCALAPPDATA%\PrivateOhioExit\Ohio-Clash.yaml` 并选中它。
4. 将代理模式设为 **规则（Rule）**，开启 **系统代理**（如需接管命令行和所有桌面 App，可再开 **TUN 模式**）。

### 3. iPhone 客户端（Shadowrocket）
1. 复制 `iphone-reality-uri.txt` 中的 `vless://...#private-ohio-exit` 链接，在 Shadowrocket 首页点 `+` → **从剪贴板导入**。
2. 按你的使用习惯二选一导入分流规则（可通过微信文件传输助手或隔空投送传到手机并用 Shadowrocket 打开）：
   - **纯自建、无第三方机场（推荐）**：导入 `Ohio-AI-Standalone-Shadowrocket.conf` 并设为当前配置；首页选中 `private-ohio-exit`，全局路由选 **「配置」**。
   - **与现有机场配置共存**：首页继续选中日常机场节点，在「配置 → 模块」中导入并启用 `Ohio-AI-Shadowrocket.sgmodule`，即可在不覆盖原订阅 `update-url` 的前提下，将指定网站交由 `private-ohio-exit` 转发。

---

## Step 4：分流覆盖范围与实测验收

### 默认分流策略（白名单代理 + `FINAL,DIRECT`）
- **走 VPS 代理（共 235 条域名规则 + 6 条 Telegram IP 段）**：
  - **AI 服务**：OpenAI / ChatGPT（含 Auth0 登录、Cloudflare Turnstile、ArkoseLabs 验证、LiveKit 语音、Azure 静态存储）、Claude、Gemini / AI Studio、Perplexity、Grok、Copilot、Cursor、HuggingFace、Poe
  - **社交与媒体**：X / Twitter、YouTube、Google 全家桶、Telegram（含官方 IP-CIDR）、Instagram / Threads / Facebook / WhatsApp
  - **开发 / 社区 / 学术**：GitHub、GitLab、StackOverflow、Docker、npm/PyPI、Vercel/Cloudflare、Wikipedia、Reddit、Discord、Medium、Pixiv、Spotify、Notion、Dropbox、arXiv、IEEE、ACM、Nature、Science、Springer、Zotero 等
- **默认直连（`DIRECT`）**：国内全部网站与应用、校园网内网、Apple / Windows 系统更新、游戏下载 CDN。

### 验收清单
1. 访问 `https://api.openai.com/v1/models`（返回 HTTP `401` 表示 TLS 与出口正常）或打开 ChatGPT / Claude / Gemini / YouTube / X。
2. 访问国内 IP 查询站（如 `http://myip.ipip.net`），确认仍显示本地运营商 IP，且微信/淘宝/B站流畅不卡顿。
3. 在手机分别测试 **校园网 Wi-Fi** 与 **5G 蜂窝** 切换。

### 常见问题排查
- **国内 App 变卡**：确认 Shadowrocket 全局路由是「配置」（不是「代理」），且 `[General]` 中使用 `dns-server = system`、`dns-direct-system = true`、`ipv6 = true`（保留本地运营商/校园网 DNS 就近调度与原生 IPv6）。
- **Windows 开启 TUN 报错或断网**：检查是否同时运行了其他带 TUN 的代理软件（两个软件同时抢 `0.0.0.0/0` 与 `198.18.0.0/15` FakeIP 段会冲突），只保留一个系统 TUN。
- **Shadowrocket 模块规则被主配置抢走**：将自定义分流做成 `.sgmodule` 模块（优先级高于主配置 `[Rule]`），并在首行保留 `IP-CIDR,<SERVER_IP>/32,DIRECT,no-resolve` 防止主配置里的 AWS IP 段把节点本身送进死循环。

---

## Step 5：日常维护、设备吊销与彻底退役

### 1. 运行本地预检（改完模板准备提交 Git 前必跑）
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\lightsail-preflight\Test-Preflight.ps1
# 如需顺便校验 sing-box / Clash Verge 内核语法：
powershell -NoProfile -ExecutionPolicy Bypass -File .\lightsail-preflight\Test-Preflight.ps1 `
  -SingBoxPath 'C:\path\to\sing-box.exe' `
  -MihomoPath 'C:\Program Files\Clash Verge\verge-mihomo.exe'
# 手工估算当月流量余量与超额费用上界：
powershell -NoProfile -ExecutionPolicy Bypass -File .\lightsail-preflight\Test-Preflight.ps1 -MonthlyIngressGB 350 -MonthlyEgressGB 400
```

### 2. 新增或撤销设备（例如设备丢失 / 给熟人独立权限）
- **不要共享同一个 UUID**。登录服务器执行 `/usr/local/bin/sing-box generate uuid` 生成新 UUID，加到 `/etc/sing-box/config.json` 的 `users` 数组里。
- 校验并平滑重启：
  ```bash
  sudo -u ohio-singbox /usr/local/bin/sing-box check -c /etc/sing-box/config.json
  sudo systemctl restart sing-box
  ```
- 撤销设备时删掉对应的 user 条目并重启 `sing-box` 即可即时生效。

### 3. 定期维护
- 每月核对一次 Lightsail 流量用量与账单（含抵扣金到期日）。
- 每 1–3 个月在服务器执行 `sudo apt update && sudo apt upgrade -y` 更新系统安全补丁。

### 4. 彻底停用与清理（防持续扣费）
1. 在 AWS Lightsail 控制台**删除实例**（普通 Stop 仍计费）。
2. **立即释放/删除已绑定的静态 IP**（未绑定的静态 IP 会单独计费）。
3. 核对无遗留快照或附加磁盘，并删除本地保存的 SSH 私钥与成品客户端配置。
