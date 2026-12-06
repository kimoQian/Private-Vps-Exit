[CmdletBinding(DefaultParameterSetName = 'Templates')]
param(
    [Parameter()]
    [string] $SingBoxPath,

    [Parameter()]
    [string] $MihomoPath,

    [Parameter(Mandatory, ParameterSetName = 'Traffic')]
    [ValidateScript({ $_ -ge 0 })]
    [decimal] $MonthlyIngressGB,

    [Parameter(Mandatory, ParameterSetName = 'Traffic')]
    [ValidateScript({ $_ -ge 0 })]
    [decimal] $MonthlyEgressGB
)

$ErrorActionPreference = 'Stop'

function Assert-Preflight([bool] $Condition, [string] $Message) {
    if (-not $Condition) { throw $Message }
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$server = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'server-wg0.conf.example') -Raw
$serverRealityText = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'server-singbox-reality.json.example') -Raw
$serverReality = ConvertFrom-Json -InputObject $serverRealityText
$firewall = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'server-egress.nft.example') -Raw
$phone = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'phone-manual-tunnel.conf.example') -Raw
$clashReality = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'clash-verge-reality.yaml.example') -Raw
$shadowrocketModule = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'shadowrocket-ohio-ai.sgmodule.example') -Raw
$shadowrocketStandalone = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'shadowrocket-ohio-ai-standalone.conf.example') -Raw
$clientText = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'client-domain-split.json.example') -Raw
$client = ConvertFrom-Json -InputObject $clientText
$installScript = Get-Content -LiteralPath (Join-Path $repoRoot 'scripts\install-server.sh') -Raw
$renderScript = Get-Content -LiteralPath (Join-Path $repoRoot 'scripts\Render-ClientConfigs.ps1') -Raw

$port = [regex]::Match($server, '(?m)^ListenPort[ \t]*=[ \t]*(\d+)[ \t]*\r?$').Groups[1].Value
$peers = @([regex]::Matches($server, '(?m)^AllowedIPs[ \t]*=[ \t]*(10\.66\.85\.\d+)/32[ \t]*\r?$') |
    ForEach-Object { $_.Groups[1].Value })

Assert-Preflight ($peers.Count -eq 2 -and $peers[0] -eq '10.66.85.2' -and $peers[1] -eq '10.66.85.3') 'Expected distinct Windows and iPhone addresses in the server template.'
Assert-Preflight ($port -eq '51820' -and $client.endpoints[0].peers[0].port -eq [int]$port -and
    $phone.Contains('__LIGHTSAIL_PUBLIC_IPV4__:' + $port)) 'The server and clients disagree on the WireGuard endpoint port.'
Assert-Preflight ($server.Contains('PublicKey = __WINDOWS_PUBLIC_KEY__') -and
    $server.Contains('PublicKey = __PHONE_PUBLIC_KEY__') -and $phone.Contains($peers[1] + '/32') -and
    $phone.Contains('PrivateKey = __PHONE_PRIVATE_KEY__') -and
    $client.endpoints[0].private_key -eq '__DEVICE_PRIVATE_KEY__') 'Each device must keep a separate WireGuard identity.'

Assert-Preflight ($firewall.Contains($peers[0]) -and $firewall.Contains($peers[1]) -and
    $firewall.Contains('169.254.0.0/16') -and $firewall.Contains('iifname "wg0" ip daddr @non_public_v4 drop') -and
    $firewall.Contains('hook forward priority filter; policy drop;')) 'The forwarding template must restrict both device sources and reject private destinations.'

$tunnelRoutes = @($client.route.rules | Where-Object { $_.outbound -eq 'wireguard-us' })
$selectedSites = @($client.route.rule_set | Where-Object { $_.tag -eq 'selected-sites' })
Assert-Preflight ($client.route.final -eq 'direct' -and $client.dns.final -eq 'dns-direct' -and
    $tunnelRoutes.Count -eq 1 -and $tunnelRoutes[0].rule_set -eq 'selected-sites' -and $selectedSites.Count -eq 1) 'Unexpected default route or selected-site routing.'

$clientDomains = @($selectedSites[0].rules[0].domain)
$clientSuffixes = @($selectedSites[0].rules[0].domain_suffix)
$clientCidrs = @($selectedSites[0].rules[0].ip_cidr)

Assert-Preflight ($shadowrocketModule.Contains('IP-CIDR,__LIGHTSAIL_PUBLIC_IPV4__/32,DIRECT,no-resolve')) 'Shadowrocket module must bypass the Lightsail public IPv4.'
Assert-Preflight ($shadowrocketStandalone.Contains('IP-CIDR,__LIGHTSAIL_PUBLIC_IPV4__/32,DIRECT,no-resolve') -and
    $shadowrocketStandalone.Contains('FINAL,DIRECT')) 'Shadowrocket standalone config must bypass Lightsail IPv4 and default to DIRECT.'
Assert-Preflight ($clashReality.Contains('server: __LIGHTSAIL_PUBLIC_IPV4__') -and
    $clashReality.Contains('uuid: __WINDOWS_UUID__') -and
    $clashReality.Contains('public-key: __REALITY_PUBLIC_KEY__') -and
    $clashReality.Contains('short-id: __REALITY_SHORT_ID__') -and
    $clashReality.Contains('IP-CIDR,__LIGHTSAIL_PUBLIC_IPV4__/32,DIRECT,no-resolve') -and
    $clashReality.Contains('- MATCH,DIRECT')) 'Clash Verge VLESS-Reality template is missing required placeholders or default DIRECT rule.'

foreach ($d in $clientDomains) {
    Assert-Preflight ($shadowrocketModule.Contains("DOMAIN,$d,__OHIO_POLICY__")) "Shadowrocket module is missing exact domain '$d'."
    Assert-Preflight ($shadowrocketStandalone.Contains("DOMAIN,$d,PROXY")) "Shadowrocket standalone config is missing exact domain '$d'."
    Assert-Preflight ($clashReality.Contains("- DOMAIN,$d,Ohio")) "Clash Verge template is missing exact domain '$d'."
}
foreach ($s in $clientSuffixes) {
    Assert-Preflight ($shadowrocketModule.Contains("DOMAIN-SUFFIX,$s,__OHIO_POLICY__")) "Shadowrocket module is missing domain suffix '$s'."
    Assert-Preflight ($shadowrocketStandalone.Contains("DOMAIN-SUFFIX,$s,PROXY")) "Shadowrocket standalone config is missing domain suffix '$s'."
    Assert-Preflight ($clashReality.Contains("- DOMAIN-SUFFIX,$s,Ohio")) "Clash Verge template is missing domain suffix '$s'."
}
foreach ($c in $clientCidrs) {
    Assert-Preflight ($shadowrocketModule.Contains("IP-CIDR,$c,__OHIO_POLICY__,no-resolve")) "Shadowrocket module is missing IP-CIDR '$c'."
    Assert-Preflight ($shadowrocketStandalone.Contains("IP-CIDR,$c,PROXY,no-resolve")) "Shadowrocket standalone config is missing IP-CIDR '$c'."
    Assert-Preflight ($clashReality.Contains("- IP-CIDR,$c,Ohio,no-resolve")) "Clash Verge template is missing IP-CIDR '$c'."
}

Assert-Preflight ($serverReality.inbounds[0].type -eq 'vless' -and
    $serverReality.inbounds[0].listen_port -eq 443 -and
    $serverReality.inbounds[0].users.Count -eq 2 -and
    $serverReality.inbounds[0].users[0].uuid -eq '__WINDOWS_UUID__' -and
    $serverReality.inbounds[0].users[1].uuid -eq '__IPHONE_UUID__' -and
    $serverReality.inbounds[0].tls.reality.private_key -eq '__REALITY_PRIVATE_KEY__' -and
    $serverRealityText.Contains('169.254.0.0/16') -and
    $serverRealityText.Contains('"ip_is_private": true')) 'VLESS Reality server template must isolate device UUIDs and reject private destinations.'

$sensitivePattern = '(?<![A-Za-z0-9+/])[A-Za-z0-9+/]{43}=(?![A-Za-z0-9+/])|\b(?:AKIA|ASIA)[A-Z0-9]{16}\b|\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b'
$allTrackedText = $server + $serverRealityText + $firewall + $phone + $clashReality + $shadowrocketModule + $shadowrocketStandalone + $clientText + $installScript + $renderScript
Assert-Preflight ($allTrackedText -notmatch $sensitivePattern) 'A key-like or UUID value was found. Keep only placeholders in the repository templates and scripts.'

if ($SingBoxPath) {
    $singBox = (Resolve-Path -LiteralPath $SingBoxPath).Path
    Assert-Preflight ((Split-Path -Leaf $singBox) -ieq 'sing-box.exe') 'Provide the path to the verified upstream Windows sing-box.exe.'

    $scratch = Join-Path ([IO.Path]::GetTempPath()) ('lightsail-preflight-' + [guid]::NewGuid().ToString('N'))
    New-Item -Path $scratch -ItemType Directory | Out-Null
    $scratchConfig = Join-Path $scratch 'synthetic-client.json'
    $dummyPublic = [Convert]::ToBase64String([byte[]](65..96))
    try {
        for ($index = 0; $index -lt $peers.Count; $index++) {
            $firstByte = 1 + ($index * 32)
            $dummyPrivate = [Convert]::ToBase64String([byte[]]($firstByte..($firstByte + 31)))
            $synthetic = $clientText.Replace('__DEVICE_TUNNEL_IPV4__', $peers[$index]).
                Replace('__DEVICE_PRIVATE_KEY__', $dummyPrivate).
                Replace('__LIGHTSAIL_PUBLIC_IPV4__', '192.0.2.2').
                Replace('__SERVER_PUBLIC_KEY__', $dummyPublic)
            Assert-Preflight ($synthetic -notmatch '__[A-Z0-9_]+__') 'An unresolved client placeholder remains.'
            [IO.File]::WriteAllText($scratchConfig, $synthetic, [System.Text.UTF8Encoding]::new($false))
            & $singBox check --config $scratchConfig *> $null
            Assert-Preflight ($LASTEXITCODE -eq 0) "sing-box rejected synthetic client $($index + 1)."
        }
    }
    finally {
        if (Test-Path -LiteralPath $scratchConfig) { Remove-Item -LiteralPath $scratchConfig }
        Remove-Item -LiteralPath $scratch
    }
    'PASS: sing-box parsed both synthetic device configurations.'
}

if ($MihomoPath) {
    $mihomo = (Resolve-Path -LiteralPath $MihomoPath).Path
    $scratch = Join-Path ([IO.Path]::GetTempPath()) ('lightsail-mihomo-' + [guid]::NewGuid().ToString('N'))
    New-Item -Path $scratch -ItemType Directory | Out-Null
    $scratchYaml = Join-Path $scratch 'synthetic-clash.yaml'
    try {
        $syntheticYaml = $clashReality.Replace('__LIGHTSAIL_PUBLIC_IPV4__', '192.0.2.2').
            Replace('__SERVER_PORT__', '443').
            Replace('__WINDOWS_UUID__', '00000000-0000-4000-8000-000000000001').
            Replace('__REALITY_SNI__', 'www.apple.com').
            Replace('__REALITY_PUBLIC_KEY__', 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA').
            Replace('__REALITY_SHORT_ID__', '0123456789abcdef')
        Assert-Preflight ($syntheticYaml -notmatch '__[A-Z0-9_]+__') 'An unresolved Clash Verge placeholder remains.'
        [IO.File]::WriteAllText($scratchYaml, $syntheticYaml, [System.Text.UTF8Encoding]::new($false))
        & $mihomo -t -f $scratchYaml *> $null
        Assert-Preflight ($LASTEXITCODE -eq 0) 'Mihomo rejected synthetic Clash Verge configuration.'
    }
    finally {
        if (Test-Path -LiteralPath $scratchYaml) { Remove-Item -LiteralPath $scratchYaml }
        Remove-Item -LiteralPath $scratch
    }
    'PASS: Mihomo parsed the synthetic Clash Verge VLESS-Reality configuration.'
}

'PASS: template placeholders, device addresses, routing rules, scripts, and firewall guards are consistent.'

if ($PSCmdlet.ParameterSetName -eq 'Traffic') {
    $allowanceGB = [decimal] 1024
    $ohioPublicOverageUSDPerGB = [decimal] 0.09
    $combinedGB = $MonthlyIngressGB + $MonthlyEgressGB
    $beyondAllowanceGB = [Math]::Max([decimal] 0, $combinedGB - $allowanceGB)
    $upperBillableEgressGB = [Math]::Min($MonthlyEgressGB, $beyondAllowanceGB)
    [pscustomobject]@{
        CombinedTrafficGB = $combinedGB
        RemainingAllowanceGB = [Math]::Max([decimal] 0, $allowanceGB - $combinedGB)
        UpperPublicEgressOverageGB = $upperBillableEgressGB
        EstimatedUpperOverageUSDPreTaxBeforeCredits = [Math]::Round($upperBillableEgressGB * $ohioPublicOverageUSDPerGB, 2)
    }
}
