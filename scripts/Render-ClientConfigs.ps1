[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^\d{1,3}(\.\d{1,3}){3}$')]
    [string] $ServerIp,

    [Parameter(Mandatory)]
    [ValidatePattern('^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')]
    [string] $WindowsUuid,

    [Parameter(Mandatory)]
    [ValidatePattern('^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')]
    [string] $IphoneUuid,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $RealityPublicKey,

    [Parameter(Mandatory)]
    [ValidatePattern('^[0-9a-fA-F]{2,16}$')]
    [string] $RealityShortId,

    [Parameter()]
    [string] $RealitySni = 'www.apple.com',

    [Parameter()]
    [int] $ServerPort = 443,

    [Parameter()]
    [string] $NodeName = 'private-ohio-exit',

    [Parameter()]
    [string] $OutputDir = (Join-Path $env:LOCALAPPDATA 'PrivateOhioExit')
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$templateDir = Join-Path $repoRoot 'lightsail-preflight'
$utf8 = [System.Text.UTF8Encoding]::new($false)

# Prevent accidentally writing real credentials inside the Git repository
$resolvedRepo = [IO.Path]::GetFullPath($repoRoot).TrimEnd('\')
$candidateOut = if ([IO.Path]::IsPathRooted($OutputDir)) { $OutputDir } else { Join-Path (Get-Location).Path $OutputDir }
$resolvedOut = [IO.Path]::GetFullPath($candidateOut).TrimEnd('\')
if ($resolvedOut -ieq $resolvedRepo -or $resolvedOut.StartsWith($resolvedRepo + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to write rendered configs inside the Git repository ($resolvedRepo). Choose an OutputDir outside the repo."
}
New-Item -Path $resolvedOut -ItemType Directory -Force | Out-Null

function Render-Template([string]$templateFile, [string]$outputFile, [hashtable]$replacements) {
    $text = Get-Content -LiteralPath (Join-Path $templateDir $templateFile) -Raw
    foreach ($key in $replacements.Keys) {
        $text = $text.Replace($key, [string]$replacements[$key])
    }
    if ($text -match '__[A-Z0-9_]+__') {
        throw "Unresolved placeholder remained in $outputFile"
    }
    [IO.File]::WriteAllText((Join-Path $resolvedOut $outputFile), $text.Replace("`r`n", "`n"), $utf8)
}

Render-Template 'clash-verge-reality.yaml.example' 'Ohio-Clash.yaml' @{
    '__LIGHTSAIL_PUBLIC_IPV4__' = $ServerIp
    '__SERVER_PORT__'           = $ServerPort
    '__WINDOWS_UUID__'          = $WindowsUuid
    '__REALITY_SNI__'           = $RealitySni
    '__REALITY_PUBLIC_KEY__'    = $RealityPublicKey
    '__REALITY_SHORT_ID__'      = $RealityShortId
}

Render-Template 'shadowrocket-ohio-ai-standalone.conf.example' 'Ohio-AI-Standalone-Shadowrocket.conf' @{
    '__LIGHTSAIL_PUBLIC_IPV4__' = $ServerIp
}

Render-Template 'shadowrocket-ohio-ai.sgmodule.example' 'Ohio-AI-Shadowrocket.sgmodule' @{
    '__LIGHTSAIL_PUBLIC_IPV4__' = $ServerIp
    '__OHIO_POLICY__'           = $NodeName
}

$iphoneUri = "vless://${IphoneUuid}@${ServerIp}:${ServerPort}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${RealitySni}&fp=ios&pbk=${RealityPublicKey}&sid=${RealityShortId}&type=tcp#${NodeName}`n"
[IO.File]::WriteAllText((Join-Path $resolvedOut 'iphone-reality-uri.txt'), $iphoneUri, $utf8)

Write-Host "Rendered client configs outside the repo into: $resolvedOut"
Get-ChildItem -LiteralPath $resolvedOut -File | Where-Object {
    $_.Name -in @('Ohio-Clash.yaml', 'Ohio-AI-Standalone-Shadowrocket.conf', 'Ohio-AI-Shadowrocket.sgmodule', 'iphone-reality-uri.txt')
} | Select-Object Name, Length
