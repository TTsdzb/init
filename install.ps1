#Requires -Version 7.0
<#
.SYNOPSIS
    Windows + PowerShell 7 全新环境终端美化安装脚本。
.DESCRIPTION
    使用 winget 安装 Oh My Posh、Atuin、Carapace、fzf（仅安装不 init）、zoxide，
    使用交互式 `atuin setup` 配置 Atuin，并按参考配置写入 Microsoft.PowerShell_profile.ps1。
    仅支持全新安装：若目标 profile 已存在非空内容，将立即停止。
#>

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

function Write-Info {
    param([string]$Message)
    Write-Host "[INFO] $Message" -ForegroundColor Cyan
}

function Write-Warn {
    param([string]$Message)
    Write-Host "[WARN] $Message" -ForegroundColor Yellow
}

function Update-SessionEnvironment {
    $skipKeys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($k in @('Path', 'PATHEXT', 'PSModulePath', 'USERNAME', 'USERDOMAIN', 'USERPROFILE', 'COMPUTERNAME', 'TEMP', 'TMP')) {
        $null = $skipKeys.Add($k)
    }

    foreach ($scope in @('Machine', 'User')) {
        $vars = [System.Environment]::GetEnvironmentVariables($scope)
        foreach ($entry in $vars.GetEnumerator()) {
            $name = [string]$entry.Key
            if ($skipKeys.Contains($name) -or [string]::IsNullOrEmpty($name)) {
                continue
            }
            $value = [string]$entry.Value
            if ($null -ne $value) {
                $expanded = [System.Environment]::ExpandEnvironmentVariables($value)
                [System.Environment]::SetEnvironmentVariable($name, $expanded, 'Process')
            }
        }
    }

    $rawSources = [System.Collections.Generic.List[string]]::new()
    $machinePath = [System.Environment]::GetEnvironmentVariable('Path', 'Machine')
    $userPath = [System.Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not [string]::IsNullOrWhiteSpace($machinePath)) { $rawSources.Add($machinePath) }
    if (-not [string]::IsNullOrWhiteSpace($userPath)) { $rawSources.Add($userPath) }

    foreach ($linksDir in @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links'),
        (Join-Path $env:ProgramFiles 'WinGet\Links')
    )) {
        if (-not [string]::IsNullOrWhiteSpace($linksDir) -and (Test-Path -LiteralPath $linksDir -PathType Container)) {
            $rawSources.Add($linksDir)
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($env:Path)) { $rawSources.Add($env:Path) }

    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $merged = [System.Collections.Generic.List[string]]::new()

    foreach ($source in $rawSources) {
        foreach ($part in ($source -split ';')) {
            $trimmed = $part.Trim()
            if ([string]::IsNullOrWhiteSpace($trimmed)) {
                continue
            }
            $expanded = [System.Environment]::ExpandEnvironmentVariables($trimmed)
            $norm = if ($expanded.Length -gt 3) { $expanded.TrimEnd('\') } else { $expanded }
            if ($seen.Add($norm)) {
                $merged.Add($norm)
            }
        }
    }

    $env:Path = $merged -join ';'
}

function Resolve-InstalledCommandDir {
    param(
        [Parameter(Mandatory)][string]$PackageId,
        [Parameter(Mandatory)][string]$CommandName
    )

    $exeName = "$CommandName.exe"
    $directDirs = [System.Collections.Generic.List[string]]::new()
    $directDirs.Add((Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links'))
    $directDirs.Add((Join-Path $env:ProgramFiles 'WinGet\Links'))

    if ($PackageId -eq 'JanDeDobbeleer.OhMyPosh') {
        $directDirs.Add((Join-Path $env:LOCALAPPDATA 'Programs\oh-my-posh\bin'))
        $directDirs.Add((Join-Path $env:ProgramFiles 'oh-my-posh\bin'))
    }

    foreach ($dir in $directDirs) {
        if ([string]::IsNullOrWhiteSpace($dir) -or -not (Test-Path -LiteralPath $dir -PathType Container)) {
            continue
        }
        $candidate = Join-Path $dir $exeName
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return $dir
        }
    }

    foreach ($packagesRoot in @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'),
        (Join-Path $env:ProgramFiles 'WinGet\Packages')
    )) {
        if ([string]::IsNullOrWhiteSpace($packagesRoot) -or -not (Test-Path -LiteralPath $packagesRoot -PathType Container)) {
            continue
        }
        $matchedDirs = Get-ChildItem -LiteralPath $packagesRoot -Directory -Filter "$PackageId*" -ErrorAction SilentlyContinue
        foreach ($pkgDir in $matchedDirs) {
            $hit = Get-ChildItem -LiteralPath $pkgDir.FullName -File -Filter $exeName -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($hit) {
                return $hit.DirectoryName
            }
        }
    }

    return $null
}

if ($PSVersionTable.PSVersion.Major -lt 7) {
    throw '本脚本仅支持 PowerShell 7 及以上版本，请在 pwsh 中运行。'
}

if (-not $IsWindows) {
    throw '本脚本仅支持 Windows + PowerShell 7，其他平台请使用 install.sh。'
}

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw '未检测到 winget，请先安装 Microsoft App Installer（WinGet）。'
}

$ProfilePath = $PROFILE.CurrentUserCurrentHost

# 全新安装检查：必须在安装任何软件包之前执行
if (Test-Path -LiteralPath $ProfilePath) {
    if (-not (Test-Path -LiteralPath $ProfilePath -PathType Leaf)) {
        throw "检测到 $ProfilePath 已存在且不是文件，本脚本仅支持全新安装，已停止。"
    }
    $existingContent = Get-Content -LiteralPath $ProfilePath -Raw
    if (-not [string]::IsNullOrWhiteSpace($existingContent)) {
        throw "检测到 $ProfilePath 中已有内容，本脚本仅支持全新安装，已停止。"
    }
}

$Packages = @(
    @{ Name = 'Oh My Posh'; Id = 'JanDeDobbeleer.OhMyPosh'; Command = 'oh-my-posh' }
    @{ Name = 'Atuin';      Id = 'Atuinsh.Atuin';           Command = 'atuin' }
    @{ Name = 'Carapace';   Id = 'rsteube.Carapace';        Command = 'carapace' }
    @{ Name = 'fzf';        Id = 'junegunn.fzf';            Command = 'fzf' }
    @{ Name = 'zoxide';     Id = 'ajeetdsouza.zoxide';      Command = 'zoxide' }
)

Update-SessionEnvironment

foreach ($pkg in $Packages) {
    if (Get-Command $pkg.Command -ErrorAction SilentlyContinue) {
        Write-Info "已检测到 $($pkg.Name)（$($pkg.Command)），跳过安装。"
        continue
    }

    Write-Info "正在使用 winget 安装 $($pkg.Name)（$($pkg.Id)）..."
    & winget install --exact --id $pkg.Id --source winget --accept-package-agreements --accept-source-agreements
    $exitCode = $LASTEXITCODE
    # 0 = 成功；-1978335135 (0x8A150061) = 已安装；-1978335189 (0x8A15002B) = 无可用更新
    if ($exitCode -notin @(0, -1978335135, -1978335189)) {
        throw "安装 $($pkg.Name) 失败（winget 退出码: $exitCode）。"
    }

    Update-SessionEnvironment

    if (-not (Get-Command $pkg.Command -ErrorAction SilentlyContinue)) {
        $fallbackDir = Resolve-InstalledCommandDir -PackageId $pkg.Id -CommandName $pkg.Command
        if ($fallbackDir) {
            $env:Path = "$fallbackDir;$env:Path"
            Write-Warn "已在 $fallbackDir 找到 $($pkg.Command)，已临时加入当前会话 PATH（若新终端找不到该命令，请检查系统/用户 PATH）。"
        }
    }
}

foreach ($pkg in $Packages) {
    if (-not (Get-Command $pkg.Command -ErrorAction SilentlyContinue)) {
        throw "安装后在已刷新的 PATH 及 WinGet 安装目录中仍未找到命令 $($pkg.Command)，请检查 winget 安装日志。"
    }
}

& atuin setup --help *> $null
if ($LASTEXITCODE -ne 0) {
    throw "当前安装的 atuin 不支持 'atuin setup' 子命令（需要 v18.25.0+）。"
}

$ProfileDir = Split-Path -Parent $ProfilePath
if (-not (Test-Path -LiteralPath $ProfileDir)) {
    New-Item -ItemType Directory -Path $ProfileDir -Force | Out-Null
}

$Utf8NoBom = [System.Text.UTF8Encoding]::new($false)

$HeaderBlock = @'
# Zsh/Bash key mode
Set-PSReadLineOption -EditMode Emacs

# Oh My Posh
oh-my-posh init pwsh --config 'agnoster' | Invoke-Expression
'@

[System.IO.File]::WriteAllText($ProfilePath, ($HeaderBlock.TrimEnd() + "`n"), $Utf8NoBom)

Write-Info '正在启动交互式 atuin setup（请按提示完成配置）...'
& atuin setup
if ($LASTEXITCODE -ne 0) {
    throw "atuin setup 退出异常（退出码: $LASTEXITCODE）。"
}

$CurrentProfile = [System.IO.File]::ReadAllText($ProfilePath, $Utf8NoBom).TrimEnd()

$FooterBlock = @'
# Carapace
Set-PSReadLineOption -Colors @{ "Selection" = "`e[7m" }
Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
carapace _carapace | Out-String | Invoke-Expression

# Zoxide
Invoke-Expression (& { (zoxide init powershell | Out-String) })
'@

$FinalContent = $CurrentProfile + "`n`n" + $FooterBlock.TrimEnd() + "`n"
[System.IO.File]::WriteAllText($ProfilePath, $FinalContent, $Utf8NoBom)

Write-Info "全部完成！已写入 $ProfilePath 。"
Write-Info '请重新打开 PowerShell 7 或执行 ". $PROFILE" 使配置生效。'
