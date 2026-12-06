<div align="center">

# Private VPS Exit

**从 0 到 1 搭建个人专属代理 VPS：VLESS + XTLS-Vision + REALITY（TCP 443）全栈工程**

[![Protocol](https://img.shields.io/badge/Protocol-VLESS%20%2B%20REALITY-2563eb?style=flat-square)](https://sing-box.sagernet.org/)
[![Server](https://img.shields.io/badge/Server-Ubuntu%2024.04%20%7C%20sing--box-0f766e?style=flat-square)](./scripts/install-server.sh)
[![Clients](https://img.shields.io/badge/Clients-Clash%20Verge%20Rev%20%26%20Shadowrocket-7c3aed?style=flat-square)](#step-3生成并导入客户端配置)
[![Security](https://img.shields.io/badge/Security-nftables%20%2B%20Non--Root-15803d?style=flat-square)](#安全设计)
[![Cost](https://img.shields.io/badge/AWS%20Lightsail-%245%2Fmo%20%7C%201TB-ea580c?style=flat-square)](#step-0选购与开通-vps-订阅)

[AI 一键提示词](#ai-一键搭建提示词) · [架构设计](#架构设计) · [项目结构](#项目结构) · [选购与开通](#step-0选购与开通-vps-订阅) · [快速开始](#快速开始) · [分流与验收](#step-4分流策略与验收) · [排障指南](#常见问题排查) · [日常运维](#step-5日常维护与安全退役)

</div>

---

## AI 一键搭建提示词

克隆或打开本仓库后，把下面这段提示词**直接复制发给你的 AI 编程助手**（Antigravity / Codex / Claude Code / Cursor 等），即可由 AI 一步步带你完成从选型、建机、部署加固到客户端联调验收的全流程：

```text
请先完整阅读本仓库的 README.md、scripts/install-server.sh、scripts/Render-ClientConfigs.ps1 以及 lightsail-preflight/ 下的模板与 Test-Preflight.ps1，然后带我从 0 开始搭建一套私人代理 VPS（VLESS + XTLS-Vision + REALITY，TCP 443）。

【我的基本情况（按需修改，不改则按默认推进）】
1. VPS 平台与区域：AWS Lightsail（选定区域优先 us-east-2，套餐 nano_3_0，Ubuntu 24.04 LTS Dual-stack）；如我提供已有 Ubuntu 24.04 VPS IP 则跳过买机直接部署。
2. 客户端设备：Windows（Clash Verge Rev 原生直连，免命令行）+ iPhone（Shadowrocket）。
3. 日常模式：无第三方机场，使用纯自建白名单分流（如我有现有机场配置，请改用 .sgmodule 共存模块）。
4. 代理范围：AI 工具（ChatGPT/Claude/Gemini/Perplexity/Grok/Cursor 等）+ X / YouTube / Google / Telegram（含官方 IP-CIDR） / Instagram / GitHub 等常用海外站，其余国内应用与系统更新全部直连。

【必须遵守的工程与安全红线】
1. 费用确认：在创建任何可能产生费用的云资源（实例、静态 IP 等）前，必须先说明规格、费用、1024 GB 双向流量规则与「停机仍计费」风险，等我明确确认后再执行。
2. 零密钥入库：绝不把私钥、UUID、真实公网 IP 或成品配置写入 Git 仓库，也不要在终端/聊天中打印服务端 Reality 私钥或 SSH 私钥；所有成品配置必须通过 scripts/Render-ClientConfigs.ps1 渲染到仓库外目录。
3. 最小权限与防泄漏：公网仅开放 TCP 443 与限我当前公网 IP 的 TCP 22；服务端以非特权用户运行 sing-box，并在 sing-box 路由层与内核 nftables 双重拦截私网、IPv6 及 AWS 元数据（169.254.0.0/16）；每台设备分配独立 UUID。
4. 国内直连体验：Shadowrocket 独立配置保持 dns-server = system、dns-direct-system = true、ipv6 = true、FINAL,DIRECT，避免国内 App 变卡；Windows 避免与已有系统 TUN 冲突。
5. 实测验收：每完成关键阶段必须实测验证（sing-box check、verge-mihomo -t、Test-Preflight.ps1，以及海外出口 IP 与国内直连 IP 双验证），确认全部通过后再给我导入链接与最终总结。

现在请先检查本机环境（AWS CLI / SSH / Clash Verge 等）并向我确认第一步需要准备的事项。
```

---

一套面向 **AWS Lightsail（及任意 Ubuntu 24.04 VPS）** 的私人出口部署方案，涵盖**一键服务端加固部署、客户端本地渲染、跨端白名单分流模板与提交前防泄漏自检**。

### 核心特性

- **校园网 / 5G / 家宽全场景直连**：基于标准 **TCP `443` + VLESS + XTLS-Vision + REALITY**，无需购买域名、无需维护 TLS 证书、无需依赖第三方机场中转。
- **零命令行日常体验**：Windows 端使用 **Clash Verge Rev 原生直连**，iPhone 端使用 **Shadowrocket**（同时提供「纯自建独立配置」与「叠加现有机场模块」双方案）。
- **默认直连 + 精准分流**：仅代理 AI 服务与常用海外网站（235 条域名 + 6 条 Telegram 官方 IP 段），国内应用、校园网内网与系统更新全部走本地系统 DNS + 原生 IPv6 直连，兼顾流畅度与 1 TB 月配额。
- **纵深安全隔离**：非特权用户运行 `sing-box`、每台设备独立 UUID（随时单设备吊销）、路由层与内核 `nftables` 双重拦截私网及 AWS 元数据（`169.254.169.254`）。
- **仓库零密钥纪律**：仓库仅存放 `*.example` 脱敏模板；本地渲染脚本强制输出到仓库外目录，提交前由预检脚本自动校验跨端一致性与敏感信息防泄漏。

---

## 架构设计

```mermaid
flowchart LR
    subgraph Client["本地设备（白名单分流）"]
        W["Windows<br/>Clash Verge Rev / sing-box"]
        I["iPhone<br/>Shadowrocket"]
    end

    subgraph VPS["AWS Lightsail · Ubuntu 24.04 (TCP 443)"]
        SB["sing-box<br/>非特权用户 ohio-singbox<br/>VLESS + Vision + REALITY"]
        NFT["nftables 内核出站拦截<br/>屏蔽私网 / 回环 / IPv6 / AWS 元数据"]
        SB --> NFT
    end

    subgraph Net["目标网络"]
        OVERSEAS["公网 IPv4 出口<br/>AI · X · YouTube · Google · Telegram · IG · GitHub"]
        DIRECT["本地直连<br/>国内应用 · 校园网 · 系统更新<br/>系统 DNS + 原生 IPv6"]
    end

    W -- "TCP 443 加密通道" --> SB
    I -- "TCP 443 加密通道" --> SB
    NFT --> OVERSEAS
    W -. "FINAL,DIRECT" .-> DIRECT
    I -. "FINAL,DIRECT" .-> DIRECT
```

<details>
<summary><b>为什么选 VLESS + REALITY（TCP 443）而不是裸 WireGuard（UDP 51820）？</b></summary>

| 对比项 | VLESS + REALITY（本方案默认） | 裸 WireGuard（UDP 51820） |
| --- | --- | --- |
| **校园网 / 严格 NAT 穿透** | 极佳（标准 TCP 443 + TLS 1.3 指纹） | 易丢回包（实测校园网出口丢弃跨境 UDP 回包） |
| **是否需要域名 / 证书** | 不需要（REALITY 借用公开 TLS 1.3 握手） | 不需要 |
| **公网暴露特征** | 探测流量回落真实 HTTPS 站点，难识别 | 固定 UDP 端口与握手包特征明显 |
| **多端原生支持** | Clash Verge Rev / Shadowrocket / sing-box 全原生 | 原生支持，但在复杂网络下需额外部署中转 |
| **内存占用** | 约 20 MB（0.5 GB 内存实例轻松承载） | 内核态，极低 |

</details>

---

## 项目结构

```text
.
├── README.md                                                     # 从 0 到 1 完整部署与运维指南
├── .gitignore                                                    # 隔离私钥、成品配置、日志与二进制
├── scripts/
│   ├── install-server.sh                                         # Ubuntu 24.04 服务端一键安装与加固脚本
│   └── Render-ClientConfigs.ps1                                  # Windows 本机配置渲染脚本（禁止写入仓库内）
└── lightsail-preflight/
    ├── README.md                                                 # Lightsail Ohio 计费核对、验收与退役清单
    ├── Test-Preflight.ps1                                        # 跨端规则一致性、内核语法与防密钥泄漏自检
    ├── server-singbox-reality.json.example                       # 服务端 sing-box VLESS + REALITY 脱敏模板
    ├── clash-verge-reality.yaml.example                          # Windows Clash Verge Rev 原生直连模板
    ├── shadowrocket-ohio-ai-standalone.conf.example              # iPhone Shadowrocket 独立模式（无机场）模板
    ├── shadowrocket-ohio-ai.sgmodule.example                     # iPhone Shadowrocket 共存模块（叠加订阅）模板
    ├── client-domain-split.json.example                          # sing-box 客户端分流参考模板
    ├── server-wg0.conf.example                                   # （归档参考）WireGuard 服务端模板
    ├── server-egress.nft.example                                 # （归档参考）WireGuard nftables 模板
    └── phone-manual-tunnel.conf.example                          # （归档参考）手机原生 WireGuard 备用模板
```

> [!IMPORTANT]
> **零敏感信息原则**：本仓库只保存脚本与 `*.example` 脱敏模板，**绝不提交**真实公网 IP、私钥、UUID 或成品配置。提交前请务必运行 `Test-Preflight.ps1`。

---

## Step 0：选购与开通 VPS 订阅

本方案支持**任意 Ubuntu 24.04 LTS（`amd64` / `arm64`）公网 IPv4 VPS**，以下以本项目实测采用的 **AWS Lightsail（`us-east-2` Ohio）** 为例，覆盖从账号准备、套餐选购到费用风控的完整前置步骤。

### 1. 账号、区域与抵扣金确认
1. **登录 AWS 控制台并确认区域**：在 **AWS Settings → View all projects → Overview → Additional Info → Region** 确认项目选定区域（如 `us-east-2` Ohio；全新 AWS 体验下项目资源需创建在选定区域内）。
2. **核对账单方案与抵扣金**：在 **AWS Settings → Billing** 确认当前为 Free Tier 还是 Paid Plan、是否有可用促销抵扣金及其到期日。
   - 若希望严格控制实扣风险，可在下单前通过账单支持核实：抵扣金是否覆盖 Lightsail 小时费与超额流量、所在账单地址是否产生不适用抵扣金的税费、以及抵扣金耗尽后的停费时间点（详见 [`lightsail-preflight/README.md`](./lightsail-preflight/README.md) 中的核对清单）。
3. **配置预算告警（强烈建议）**：在 **AWS Billing and Cost Management → Budgets** 创建月度费用告警（例如设置阈值 \$1 / \$5），并按需在 **AWS Settings → Billing** 配置项目支出限制，避免流量异常超额时无感知。

### 2. 推荐套餐与计费规则

| 项目 | 规格 / 规则 |
| --- | --- |
| **推荐实例套餐** | Linux/Unix → OS Only → **Ubuntu 24.04 LTS** → Dual-stack → **`nano_3_0`**（2 vCPU / 0.5 GB RAM / 20 GB SSD，**\$5/月**，按小时计费且受月封顶价限制） |
| **月传输配额** | **1024 GB/月**（入站 + 出站合并计量 ≈ **512 GB 实际代理流量**，日均约 17 GB），Ohio 超额公网出站 **\$0.09/GB** |
| **静态 IP 计费** | 绑定在 Lightsail 实例上 **免费（\$0）**；若实例删除后遗留未绑定的静态 IP，将按小时单独计费 |
| **不要误选的附加项** | 保持不勾选自动快照（Automatic snapshots）、额外磁盘、负载均衡，避免额外月费 |

> [!WARNING]
> **停机仍计费**：Lightsail 普通「停止（Stop）」实例仍按小时计费。彻底停用时必须 **删除实例** 并 **立即释放/删除静态 IP**。

---

## 快速开始

### Step 1：创建实例、准备 SSH 密钥、绑定静态 IP 与防火墙

#### 1. 在 AWS Lightsail 控制台购买并创建实例
1. 打开 **AWS Management Console → Lightsail → Instances → Create instance**。
2. **Instance location**：确认为你的选定区域（例：`Ohio (us-east-2)`，可用区默认即可）。
3. **Pick your instance image**：
   - 平台选 **`Linux/Unix`**
   - 镜像选 **`OS Only`** → **`Ubuntu 24.04 LTS`**
4. **Optional — Change SSH key pair**：点击新建或下载专属 SSH 密钥对（`.pem`），保存到本机安全目录（如 `%LOCALAPPDATA%\PrivateOhioExit\`），**不要放进 Git 仓库**。
5. **Choose your network type**：选择 **`Dual-stack`**（双栈；后续防火墙保持关闭 IPv6 入站）。
6. **Choose your instance plan**：选择 **\$5/month（`nano_3_0`）**，仅创建 `1` 台。
7. **Identify your instance**：输入实例名（如 `private-ohio-exit`），点击 **Create instance**，等待状态变为 `Running`。

#### 2. 绑定静态 IP 与收紧防火墙
1. 进入实例详情页 **Networking（网络）** → 点击 **Attach static IP**，创建并绑定同区域静态 IP（如 `private-ohio-exit-ip`），记下固定公网 IPv4（重启实例不再变 IP）。
2. 在同页配置 **IPv4 Firewall**（IPv6 Firewall 保持全部关闭）：
   - **TCP `443`**：放行 `0.0.0.0/0`（VLESS + REALITY 业务端口）。
   - **TCP `22`**：**勾选「Restrict to IP address」仅放行你当前的公网 IP（`<YOUR_IP>/32`）**，同时保留 Lightsail 网页终端（`lightsail-connect`），禁止对 `0.0.0.0/0` 开放 22 端口。
3. 验证首次 SSH 登录连通性（或直接点实例页的「Connect using SSH」网页终端）：
   ```bash
   ssh -i <your-ssh-key> ubuntu@<SERVER_IP> "uname -a"
   ```

<details>
<summary><b>展开查看 AWS CLI 一键创建实例、绑静态 IP 与配置防火墙命令</b></summary>

```powershell
# 1. 创建 Lightsail 实例（us-east-2, Ubuntu 24.04 LTS, nano_3_0, Dual-stack）
aws lightsail create-instances --region us-east-2 `
  --instance-names private-ohio-exit `
  --availability-zone us-east-2a `
  --blueprint-id ubuntu_24_04 `
  --bundle-id nano_3_0 `
  --ip-address-type dualstack

# 2. 等待实例状态变为 running 后，分配并绑定静态 IP
aws lightsail allocate-static-ip --region us-east-2 --static-ip-name private-ohio-exit-ip
aws lightsail attach-static-ip --region us-east-2 --static-ip-name private-ohio-exit-ip --instance-name private-ohio-exit

# 3. 查询固定公网 IPv4
aws lightsail get-static-ip --region us-east-2 --static-ip-name private-ohio-exit-ip --query "staticIp.ipAddress" --output text

# 4. 配置防火墙（替换 <YOUR_PUBLIC_IP>）
aws lightsail put-instance-public-ports --region us-east-2 --instance-name private-ohio-exit `
  "fromPort=443,toPort=443,protocol=tcp,cidrs=[0.0.0.0/0]" `
  "fromPort=22,toPort=22,protocol=tcp,cidrs=[<YOUR_PUBLIC_IP>/32],cidrListAliases=[lightsail-connect]"
```

</details>

---

### Step 2：一键部署服务端（Ubuntu 24.04）

将 [`scripts/install-server.sh`](./scripts/install-server.sh) 上传到服务器并执行（或通过 Lightsail 网页终端运行）：

```bash
scp -i <your-ssh-key> scripts/install-server.sh ubuntu@<SERVER_IP>:/tmp/install-server.sh
ssh -i <your-ssh-key> ubuntu@<SERVER_IP> "bash /tmp/install-server.sh && rm -f /tmp/install-server.sh"
```

<details>
<summary><b>查看脚本自动执行的 6 项加固动作</b></summary>

1. 自动识别 `amd64` / `arm64` 并安装官方 `sing-box` 二进制（可通过 `SING_BOX_VERSION` 指定版本）。
2. 创建无登录权限的系统用户 `ohio-singbox`，通过 `AmbientCapabilities=CAP_NET_BIND_SERVICE` 监听 443。
3. 生成全新 Reality 密钥对（私钥仅保存在 `0640` 权限的 `/etc/sing-box/config.json`，绝不输出到终端）、ShortID 及 Windows / iPhone 独立 UUID。
4. 在 `sing-box` 路由层启用 `ipv4_only` 并拦截 `ip_is_private` 与全部非公网 CIDR。
5. 写入 `/etc/nftables.d/private-exit-singbox.nft`，按 `ohio-singbox` UID 在内核层二次封禁私网、回环、IPv6 与 AWS 元数据 `169.254.0.0/16`。
6. 注册并启动加固版 `sing-box.service`（`NoNewPrivileges`、`ProtectSystem=strict`、`ProtectHome=true`），最后仅输出客户端所需参数与 iPhone 导入链接。

</details>

---

### Step 3：生成并导入客户端配置

#### 1. 一键渲染本地客户端配置（Windows PowerShell）

将 Step 2 终端输出的 5 个参数填入 [`scripts/Render-ClientConfigs.ps1`](./scripts/Render-ClientConfigs.ps1)（默认输出至 `%LOCALAPPDATA%\PrivateOhioExit\`，脚本会拒绝写入 Git 仓库目录）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Render-ClientConfigs.ps1 `
  -ServerIp '<SERVER_IP>' `
  -WindowsUuid '<WINDOWS_UUID>' `
  -IphoneUuid '<IPHONE_UUID>' `
  -RealityPublicKey '<REALITY_PUBLIC_KEY>' `
  -RealityShortId '<REALITY_SHORT_ID>'
```

#### 2. Windows · Clash Verge Rev（原生直连，无需命令行）

1. 安装 [Clash Verge Rev](https://github.com/clash-verge-rev/clash-verge-rev) 并关闭其他占用系统代理或 TUN 的客户端。
2. 在「配置（Profiles）」中导入生成的 `Ohio-Clash.yaml` 并选中启用。
3. 模式设为 **规则（Rule）**，打开 **系统代理**（如需接管终端和桌面应用，再开 **TUN 模式**）。

#### 3. iPhone · Shadowrocket

1. 复制 `iphone-reality-uri.txt` 中的 `vless://...#private-ohio-exit` 链接，在 Shadowrocket 首页点 `+` → **从剪贴板导入**。
2. 按实际场景选择其一导入分流规则：
   - **纯自建（无第三方机场）**：导入 `Ohio-AI-Standalone-Shadowrocket.conf` 并设为当前配置；首页选中 `private-ohio-exit`，全局路由选 **「配置」**。
   - **与现有机场共存**：首页保持选中日常节点，在「配置 → 模块」导入并启用 `Ohio-AI-Shadowrocket.sgmodule`（模块规则优先级高于主配置，且不受远程 `update-url` 更新覆盖）。

---

### Step 4：分流策略与验收

默认采用 **「精选白名单代理 + `FINAL,DIRECT`」**，避免无关大流量消耗月配额：

| 分类 | 覆盖站点 |
| --- | --- |
| **AI 工具** | OpenAI / ChatGPT（含 Auth0、Turnstile、ArkoseLabs、LiveKit、Azure 静态存储）、Claude、Gemini / AI Studio、Perplexity、Grok、Copilot、Cursor、HuggingFace、Poe |
| **社交与媒体** | X / Twitter、YouTube、Google 全家桶、Telegram（域名 + 6 个官方 IPv4 段）、Instagram、Threads、Facebook、WhatsApp |
| **开发与知识** | GitHub、GitLab、StackOverflow、Docker、npm/PyPI、Vercel/Cloudflare、Wikipedia、Reddit、Discord、Medium、Pixiv、Spotify、Notion、Dropbox、arXiv / IEEE / ACM / Nature / Science / Springer / Zotero |
| **默认直连** | 全部国内网站与应用、校园网内网、Apple / Windows 更新、游戏下载 CDN |

#### 验收步骤
1. 访问 `https://api.openai.com/v1/models`（返回 `HTTP 401` 即代表 TLS 握手与出口正常），并测试 ChatGPT / Claude / Gemini / YouTube / X / Telegram。
2. 访问国内 IP 查询站（如 `http://myip.ipip.net`），确认仍为本地运营商 IP，且国内 App 速度正常。
3. 手机端在 **校园网 Wi-Fi** 与 **5G 蜂窝** 之间切换复测。

---

## 安全设计

- **最小权限进程**：`sing-box` 以独立无 Shell 系统用户 `ohio-singbox` 运行，配合 `systemd` 沙箱参数（`ProtectSystem=strict`、`ProtectHome=true`、`NoNewPrivileges=true`）。
- **防 SSRF / 云元数据泄漏**：`sing-box` 路由表与 Linux 内核 `nftables` 双层拒绝私网、链路本地与 AWS 元数据地址（`169.254.0.0/16`）。
- **最小暴露端口**：仅开放 `443/tcp` 与受限来源 `22/tcp`；未开放任何明文代理或无认证端口。
- **按设备隔离凭据**：Windows 与 iPhone 各自拥有独立 UUID，单设备丢失可即时精确吊销。

---

## 常见问题排查

> [!TIP]
> **国内直连 App 变卡 / 图片加载慢？**
> 1. 确认 Shadowrocket 首页全局路由为 **「配置」**（非「代理」）。
> 2. 确保配置文件 `[General]` 使用 `dns-server = system`、`dns-direct-system = true`、`ipv6 = true`（保留本地运营商/校园网 DNS 就近 CDN 调度与原生 IPv6；本仓库独立模板已默认优化）。

- **Windows 开启 TUN 断网或报错**：检查是否同时运行了其他带 TUN 的客户端（两个 TUN 同时抢占 `0.0.0.0/0` 与 `198.18.0.0/15` FakeIP 段会冲突），只保留一个系统 TUN。
- **Shadowrocket 模块规则未生效**：确认节点备注与模块策略名完全一致（默认 `private-ohio-exit`），并保留模块首行的 `IP-CIDR,<SERVER_IP>/32,DIRECT,no-resolve`，防止主配置里的 AWS 网段把节点本身误送进代理死循环。
- **更换网络后 SSH 连不上**：日常 VLESS + REALITY 不受本地 IP 变动影响；仅管理 SSH（TCP `22`）受 IP 白名单限制，需要运维时可直接使用 Lightsail 网页终端，或在控制台更新 22 端口允许 IP。

---

## Step 5：日常维护与安全退役

### 本地模板自检（提交 Git 前运行）

```powershell
# 基础一致性与防密钥泄漏校验
powershell -NoProfile -ExecutionPolicy Bypass -File .\lightsail-preflight\Test-Preflight.ps1

# 附带 sing-box 与 Clash Verge (Mihomo) 内核语法校验
powershell -NoProfile -ExecutionPolicy Bypass -File .\lightsail-preflight\Test-Preflight.ps1 `
  -SingBoxPath 'C:\path\to\sing-box.exe' `
  -MihomoPath 'C:\Program Files\Clash Verge\verge-mihomo.exe'

# 手工估算当月流量余量与超额费用上界
powershell -NoProfile -ExecutionPolicy Bypass -File .\lightsail-preflight\Test-Preflight.ps1 -MonthlyIngressGB 350 -MonthlyEgressGB 400
```

<details>
<summary><b>新增 / 吊销设备 UUID 与系统更新命令</b></summary>

```bash
# 生成独立新 UUID（切勿与他人共享你自己的 UUID）
/usr/local/bin/sing-box generate uuid

# 编辑 /etc/sing-box/config.json 增删 users 条目后，先校验再重启
sudo -u ohio-singbox /usr/local/bin/sing-box check -c /etc/sing-box/config.json
sudo systemctl restart sing-box

# 定期系统安全补丁（建议每 1–3 个月一次）
sudo apt update && sudo apt upgrade -y
```

</details>

> [!CAUTION]
> **彻底退役清理清单（防止继续产生费用）**
> 1. 在 AWS Lightsail 控制台 **删除实例**（仅 Stop 仍会计费）。
> 2. **立即释放/删除已绑定的静态 IP**（未绑定的静态 IP 会按小时计费）。
> 3. 检查并清理遗留快照或额外磁盘，删除本机保存的 SSH 私钥与成品客户端配置。
