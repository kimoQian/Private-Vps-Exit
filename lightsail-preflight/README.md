# Lightsail 私人美国出口部署前准备

**状态：用户明确接受可能发生实扣后，已在 Ohio 创建一台 `private-ohio-exit`。服务端现以 `sing-box` VLESS + XTLS-Vision + REALITY（TCP `443`，独立非特权用户 + `nftables` 防私网/元数据泄漏）作为唯一业务出口；原 WireGuard 服务（`wg-quick@wg0`、`/etc/wireguard/wg0.conf`、IPv4 转发与 Lightsail UDP `51820`）已彻底关闭并收回，公网仅保留 TCP `443` 与受限管理 TCP `22`。Windows Clash Verge 原生直连已实测通过。**

初次启动时，Lightsail 用 POSIX shell 运行启动脚本，脚本因 `pipefail` 退出。已用 SSH 和 Bash 在原实例补齐配置。后续实测确认校园网出口会丢弃 WireGuard 跨境 UDP 回包，因此已全面切换为 **VLESS + XTLS-Vision + REALITY（TCP `443`）** 并关闭 WireGuard；`sing-box` 与 `nftables` 均已设为开机启动。Windows 端 Clash Verge Rev 已改为原生直连配置，iPhone 无论 5G 还是校园网 Wi-Fi 均可不依赖第三方机场直连。

## 套餐与区域

在 `us-east-2`（Ohio）用 Lightsail 只读目录核实了 Linux 套餐 `nano_3_0` 和 Ubuntu 24.04 LTS 镜像 `ubuntu_24_04` 均为 active。套餐目录返回 `$5/月`、2 vCPU、0.5 GB 内存、20 GB 系统盘、1024 GB 月传输配额。候选组合为 **Linux/Unix → OS Only → Ubuntu 24.04 LTS → Dual-stack → `nano_3_0`**，只选一台。现已为实例绑定同区域（`us-east-2`）静态 IPv4 `private-ohio-exit-ip`（绑定在运行中/已存在的 Lightsail 实例上免费，但**实例退役删除时必须一并释放删除该静态 IP**，否则未绑定的静态 IP 会按小时计费）。 [Lightsail 区域](https://docs.aws.amazon.com/lightsail/latest/userguide/understanding-regions-and-availability-zones-in-amazon-lightsail.html) · [实例套餐](https://docs.aws.amazon.com/lightsail/latest/userguide/amazon-lightsail-bundles.html) · [Ubuntu 镜像](https://docs.aws.amazon.com/lightsail/latest/userguide/compare-options-choose-lightsail-instance-image.html) · [IP 和计费说明](https://aws.amazon.com/lightsail/faq/)

套餐按小时计费并受月套餐价限制。入站和出站都占配额，Ohio 超额公网出站为 `$0.09/GB`。经 VPS 转发的数据通常会经过一次入站和一次出站，验收后以 Lightsail 的用量为准。快照、额外磁盘、负载均衡、附加静态 IP 等均不在候选清单中。 [Lightsail 计费 FAQ](https://aws.amazon.com/lightsail/faq/)

## 费用放行条件

在现有 AWS 账单支持工单中核对以下事项。当前估算按俄勒冈一般销售税 `$0`，该假设仅用于估算。实际税费及现金应付以 AWS 针对该项目的答复为准。 [俄勒冈州税务局](https://www.oregon.gov/dor/programs/businesses/pages/sales-tax.aspx)

- [ ] 确认当前项目可以用现有抵扣金全额覆盖 `us-east-2` 的 `nano_3_0` 实例小时费，确认含公网 IPv4 的计费项目，以及公网出站超额的抵扣规则。
- [ ] 确认该项目和账单所在地会产生哪些税费、附加费或其他不适用抵扣金的项目。AWS 通用促销金条款排除适用的销售税、使用税及类似交易税，因此需要明确该方案是否会出现任何现金应付。 [AWS 促销金条款](https://aws.amazon.com/awscredits/#AWS_Promotional_Credit_Terms_and_Conditions)
- [ ] 确认该项目在抵扣金用完或到期时的处理方式，是否有 AWS 端机制能阻止新增实扣，以及该机制是否覆盖 Lightsail 的实例小时费、流量超额和税费。在零实扣仍无法核实、用户也未接受实扣风险时，继续保持未部署状态。
- [ ] 确认停止计费的操作和时点、尚未入账用量的滞后，以及应提前多长时间删除实例和核对账单。项目暂停对已停机 Lightsail 实例计费是否有例外，单独请 AWS 确认。

AWS Budgets 提醒只用于监测。全新 AWS Experience 的 Paid Plan 项目支出限制最低至少 `$20`，按税前费用计算且不计抵扣金。它不能作为本方案的零实扣保证。 [AWS 项目支出限制](https://docs.aws.amazon.com/accounts/latest/reference/create-spend-limit.html) · [免费方案与付费方案](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/free-tier-plans.html)

## 运行本地预检

在项目根目录用 PowerShell 5.1 或 PowerShell 7 运行。默认检查五份模板（含 Shadowrocket AI 模块）、占位符、对端地址、UDP 端口、私网拦截、AI 域名一致性与默认直连策略。可选的 sing-box 检查使用已校验的官方 Windows 便携版和临时虚拟配置，只执行 `check`。流量参数只接受手工输入的当月入站和出站用量。三种用法均无需 AWS 凭证。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\lightsail-preflight\Test-Preflight.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\lightsail-preflight\Test-Preflight.ps1 -SingBoxPath 'C:\path\to\sing-box.exe'
powershell -NoProfile -ExecutionPolicy Bypass -File .\lightsail-preflight\Test-Preflight.ps1 -MonthlyIngressGB 350 -MonthlyEgressGB 400
```

第三条是示例数据，结果为合计 750 GB、剩余 274 GB。脚本按单实例当月使用计算，超额按所有出站均为公网流量的保守上界估算，未计税、未应用抵扣金。实际账单还取决于入出站发生顺序及 AWS 的计量归属。部署后用 Lightsail 用量与账单复核；停用时间按 AWS 确认的计量延迟和剩余额度提前安排。 [Lightsail 流量计费](https://aws.amazon.com/lightsail/faq/#billing-and-account-management)

## 复用的开源项目

| 项目 | 本方案中的用途 |
| --- | --- |
| [WireGuard/wireguard-tools](https://github.com/WireGuard/wireguard-tools) | 采用 Ubuntu 仓库的 `wireguard-tools`，由 `wg` 和 `wg-quick` 管理密钥与接口。GitHub 是官方源码的镜像。 |
| [SagerNet/sing-box](https://github.com/SagerNet/sing-box) | 采用现成的 WireGuard 端点、TUN 和域名路由。项目只提供挂接设备和域名清单的配置。 |
| [angristan/wireguard-install](https://github.com/angristan/wireguard-install) | 可作为交互式安装参考。脚本会修改主机网络并启动服务，生成的客户端默认全流量。直接使用 Ubuntu 包，避免与本方案的防火墙和分流规则叠加。 |
| [wg-easy](https://github.com/wg-easy/wg-easy) | 提供设备管理和二维码。官方快速安装使用容器并带 Web 管理界面，这两台设备可以直接用原生工具管理。 |

## 分流模板

| 文件 | 用途 |
| --- | --- |
| `server-wg0.conf.example` | Ubuntu 上的 WireGuard 模板。Windows 和 iPhone 使用独立密钥对与隧道地址。 |
| `server-singbox-reality.json.example` | Ubuntu 上的 `sing-box` VLESS + XTLS-Vision + REALITY（TCP `443`）服务端模板。Windows 与 iPhone 使用独立 UUID，内置私网与 AWS 元数据拦截，并由 `nftables` 按 `ohio-singbox` UID 二次兜底。 |
| `server-egress.nft.example` | 只转发两台客户端的公网 IPv4 流量，挡住 VPS 私网、主机和 AWS 实例元数据方向。适用于这台专用实例。 |
| `client-domain-split.json.example` | Windows、Android 和可安装官方客户端的 iPhone 使用的 sing-box 域名分流模板。命中精选 AI 列表走 Ohio 出口，其余直连（国内直连 DNS 使用 AliDNS DoH `223.5.5.5`，避免 `1.1.1.1:443` 在国内直连超时）。 |
| `shadowrocket-ohio-ai.sgmodule.example` | iPhone Shadowrocket 专用模块模板（适合与 `default_proxy_list.conf` 及其他机场共存）。只将精选 AI 域名导向 Ohio 节点，不破坏原配置 `update-url`，同时绕过 `18.208.0.0/13` 对实例公网 IPv4 的误拦截并优先于 `# Google => PROXY` 生效。 |
| `shadowrocket-ohio-ai-standalone.conf.example` | iPhone Shadowrocket 独立纯 AI 分流配置模板（适合**不使用第三方机场**时单独使用）。仅精选 AI 域名走 `PROXY`，其余默认 `FINAL,DIRECT`，避免把普通海外视频/下载流量送入 Lightsail。 |
| `phone-manual-tunnel.conf.example` | 手机原生 WireGuard 备用模板。手动开启时整机入隧道，关闭后恢复原网络。Android 客户端若提供应用包含列表，可只把选定应用送入隧道。 |

主方案使用同一台 VPS 上的 VLESS + XTLS-Vision + REALITY（TCP `443`）。客户端分流列表已覆盖：**AI 服务**（OpenAI / ChatGPT 全依赖、Claude、Gemini / AI Studio、Perplexity、Grok、Copilot、Cursor、HuggingFace）、**X / Twitter**、**YouTube**、**Google 生态**、**Telegram（含官方 IP-CIDR）**、**Instagram / Meta**，以及 **GitHub / Wikipedia / Reddit / Discord / Medium / Pixiv / Spotify / Notion / 常用学术站点**；其余国内站点、Apple / Windows 更新、游戏下载与大流量网盘保持默认直连（`DIRECT`），以保护 1024 GB 月配额。通过系统 DNS 的列表内域名由隧道端经 Cloudflare DoH 解析，其他直连域名由客户端经本地系统 DNS 或 AliDNS DoH（`223.5.5.5`）解析。设备或应用自行使用加密 DNS、缓存 IP 或隐藏域名时，可能影响识别，需要逐一验收。Windows 需要 TUN 权限。iPhone 的官方 sing-box 客户端要求 iOS 15+，且发布方注明需要中国大陆以外地区的 Apple 账户。若设备只能用原生 WireGuard，iPhone 仍可手动按需切换，但无法用此备用配置按域名分流。 [WireGuard 端点](https://sing-box.sagernet.org/configuration/endpoint/wireguard/) · [TUN 配置](https://sing-box.sagernet.org/configuration/inbound/tun/) · [Android 客户端](https://sing-box.sagernet.org/clients/android/) · [Apple 客户端](https://sing-box.sagernet.org/clients/apple/) · [WireGuard 官方客户端下载](https://www.wireguard.com/install/)

客户端模板已用 GitHub 官方发布的 sing-box 1.14.7 和虚拟值通过 `sing-box check`。运行时表现、目标站点对该出口的接受情况和 Ubuntu 防火墙行为留待获批后验收。 [验证所用版本](https://github.com/SagerNet/sing-box/releases/tag/v1.14.7)

### 设备密钥与启用顺序

| 设备 | 隧道地址 | 公钥配置位置 |
| --- | --- | --- |
| Windows | `10.66.85.2/32` | 服务端 `__WINDOWS_PUBLIC_KEY__` |
| iPhone | `10.66.85.3/32` | 服务端 `__PHONE_PUBLIC_KEY__` |
| Ubuntu | `10.66.85.1/24` | 两台客户端的 `__SERVER_PUBLIC_KEY__` |

1. Windows 和 iPhone 在各自设备的官方 WireGuard 客户端新建空白隧道以生成自己的密钥对。在 Ubuntu 上用发行版的 `wg` 工具生成第三对。只交换公钥；用各自设备上的私钥填写成品配置，避免把私钥贴到聊天、终端输出或写进项目。服务端成品配置的权限限制为 `0600`。 [WireGuard 密钥说明](https://www.wireguard.com/quickstart/#key-generation)
2. 先检查表中地址是否与本地网络冲突。以设备地址填充 sing-box 模板，并在对应设备上建本地配置。iPhone 域名分流与整机备用隧道只启用其中之一。移除丢失设备时，只撤销对应的服务端 peer。
3. Lightsail 和主机防火墙放行公网 IPv4 的 WireGuard UDP `51820`，SSH 限管理来源地址。IPv6 入站保持关闭，WireGuard 握手用 IPv4。该实例仅向持有已登记密钥的两台设备开放隧道。
4. 保留 AWS 控制台恢复访问路径，核对 Ubuntu 默认 IPv4 路由并替换 `__WAN_IF__`。合并专用 nftables 表，先运行 `nft -c -f` 校验，再启用 `net.ipv4.ip_forward=1`，并让 WireGuard 在防火墙载入后启动。宿主只转发公网 IPv4。 [Ubuntu 官方网关指南](https://ubuntu.com/server/docs/how-to/wireguard-vpn/vpn-as-the-default-gateway/)

## 分流验收清单

- [ ] 关闭隧道记录各设备的 IPv4、IPv6 与 DNS 基线。启用后，先用未入规则的 [AWS 公网 IP 回显](https://checkip.amazonaws.com/) 确认直连出口仍是基线公网 IPv4。
- [ ] 临时把 `api.ipify.org` 加入 `selected-sites`，清除 DNS 缓存或重启客户端，再用该域名检查 IPv4 等于 Lightsail 公网地址。移除临时域名并复测恢复直连。仅发送小请求。
- [ ] 使用实际目标 app 或浏览器验证常用登录、页面加载和轻量上传。用临时诊断日志确认命中域名走 `wireguard-us`，未命中域名走 `direct`。确认 HTTPS、DNS、IPv6 和手机 Wi-Fi／蜂窝切换表现，验收后恢复默认日志级别。
- [ ] 在客户端保持分流开启时，临时让测试设备的 WireGuard 端点不可达，确认受控测试域名连接失败且未切换到直连，确认普通网站仍通。每台设备单独验收；独立 DoH 或直接使用 IP 的应用需补测。
- [ ] 证实 Windows 和手机使用不同的对端密钥。检查服务端转发规则拒绝私网、链路本地地址和对端之间的访问；无需向元数据接口发出请求。
- [ ] 首次运行核对 Lightsail 入站、出站用量和账单入账延迟。使用短小测试请求，结合 AWS 书面答复拟定提前停用时间及用量余量。

## Windows 按需启动

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\PrivateOhioExit\Start-OhioExit.ps1"
```

把需要使用的浏览器或应用代理设置为 `127.0.0.1:18785`（支持 HTTP 和 SOCKS5），或通过同目录的 `Start-OhioClash.ps1` + `Ohio-Clash.yaml` 配合 Clash Verge Rev 使用。启动器默认自动识别并绑定物理出口网卡（过滤 `YYSSR` / `Meta Tunnel` / `Radmin` / `vEthernet` 等虚拟网卡），使 `ohio-reality`（TCP `443` VLESS + XTLS-Vision + REALITY）直连 Ohio 实例而不受第三方代理或公网 IP 变动影响；直连域名走 AliDNS DoH（`223.5.5.5`），精选 AI 域名走 Ohio 出口。默认命令在终端按 `Ctrl+C` 即停止。

管理用 SSH（TCP `22`）仍同时在 Lightsail 入站规则与服务端限制来源 IP，日常使用 `ohio-reality` 无需再因换网去修改 TCP `22` 白名单。

可在命令末尾加 `-Tun` 进入管理员模式。注意：如果本机已开启 `YYSSR`（`Meta Tunnel`）等占用 `0.0.0.0/0`（metric `0`）与 `198.18.0.0/15` FakeIP 段的系统级 TUN，启动器会主动拦截并提示先关闭其他 TUN，以避免双 TUN 路由与地址段冲突；共存场景直接使用默认本机代理模式（`127.0.0.1:18785`）即可。

## iPhone 使用 Shadowrocket

1. **导入 VLESS + REALITY 节点（推荐，校园网 Wi-Fi 与 5G 全直连，无需机场中转）**：将本机 `%LOCALAPPDATA%\PrivateOhioExit\iphone-reality-uri.txt` 中的 `vless://...#private-ohio-exit` 链接粘贴导入 Shadowrocket（若此前已有名为 `private-ohio-exit` 的 WireGuard 节点，可先将其改名为 `private-ohio-wg` 保留备用）。
2. **分流规则二选一**：
   - **有日常机场、与 `default_proxy_list.conf` 共存**：首页继续选中日常机场节点，在「配置 → 模块」中启用 [shadowrocket-ohio-ai.sgmodule.example](shadowrocket-ohio-ai.sgmodule.example) 渲染后的 `Ohio-AI-Shadowrocket.sgmodule`，仅将精选 AI 域名导向 `private-ohio-exit`。
   - **不使用任何第三方机场（纯 Ohio 模式）**：导入由 [shadowrocket-ohio-ai-standalone.conf.example](shadowrocket-ohio-ai-standalone.conf.example) 渲染后的 `Ohio-AI-Standalone-Shadowrocket.conf` 并设为当前配置，首页选中 `private-ohio-exit`、全局路由选「配置」，这样仅 AI 域名走 Ohio，其余流量全部 `FINAL,DIRECT`，避免消耗 Lightsail 月配额。

iPhone 与 Windows 使用各自独立的 UUID 与 WireGuard 密钥对；如设备丢失，仅需在服务端撤销对应设备的 UUID 和 WireGuard peer 即可。真机验收时请在校园网 Wi-Fi 和 5G 蜂窝网络下分别核对 AI 域名走 Ohio 出口、普通站点按预期直连或走日常节点。

## 停用与清理清单

- [ ] 临时停用时，在 Windows 和手机关掉隧道。结束整个方案时，从各设备移除配置。若单个设备丢失，从服务端移除该设备的 WireGuard 对端公钥。
- [ ] 退役前确认用户已批准删除，必要资料只保存到本地安全位置。删除 Ohio 中对应的 Lightsail 实例 `private-ohio-exit`，并**立即释放/删除已绑定的静态 IP `private-ohio-exit-ip`**（未绑定到实例的静态 IP 会继续计费）。Lightsail 实例普通停机仍计费，删除才停止实例小时费。 [Lightsail 计费 FAQ](https://aws.amazon.com/lightsail/faq/) · [删除 Lightsail 实例](https://docs.aws.amazon.com/lightsail/latest/userguide/delete-an-amazon-lightsail-instance.html)
- [ ] 用 Ohio 资源清单核实实例已消失，并检查本方案名下有无遗留的静态 IP、快照或额外磁盘。若后来另有添加，清理前逐项确认归属和删除授权。
- [ ] 按 AWS 支持确认的账单延迟复查用量和应付金额，覆盖删除前最后一个计费窗口。移除本地保存的实际密钥，保留本目录的空白模板即可。
