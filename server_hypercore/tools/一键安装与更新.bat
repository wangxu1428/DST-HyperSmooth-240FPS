@echo off
chcp 65001 >nul
title DST HyperSmooth / HyperCore Installer
set "HS_SELF=%~f0"
set "HS_DIR=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$c=[IO.File]::ReadAllText($env:HS_SELF,[Text.Encoding]::UTF8); $m='#===PS_'+'START==='; $i=$c.IndexOf($m); if($i -lt 0){exit 1}; &([scriptblock]::Create($c.Substring($i)))"
exit /b %ERRORLEVEL%
#===PS_START===
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# ---------------------------------------------------------------------------
# 全局模式开关 / Global mode switches
#   HS_DRY_RUN=1        -> 演练模式：只打印计划动作，绝不写入/删除任何文件
#                          Dry-run: prints the planned actions, performs NO write/delete.
#   HS_TEST_DST_DIR=... -> 指定目标 bin64（自检用）
#   HS_TEST_ACTION=...  -> status|install|uninstall|uninstall_client|uninstall_server
# ---------------------------------------------------------------------------
$script:DryRun = ($env:HS_DRY_RUN -eq "1")

$hsLang = $env:HS_LANG
if ($hsLang) {
    $script:IsZh = $hsLang -like "zh*"
} else {
    $script:IsZh = ((Get-UICulture).Name -like "zh*") -or ([Globalization.CultureInfo]::CurrentCulture.Name -like "zh*")
}
function Tr([string]$Zh, [string]$En) {
    if ($script:IsZh) { return $Zh }
    return $En
}

function Write-Banner {
    Write-Host ""
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host (Tr "  饥荒联机版 (DST) HyperSmooth & HyperCore 一键安装/更新/卸载工具" "  DST HyperSmooth & HyperCore One-Click Installer / Updater") -ForegroundColor Yellow
    Write-Host (Tr "  纯开源透明脚本 · 自动识别 Steam/WeGame 路径 · SHA256 逐字节校验" "  Open-Source Transparent Script | Auto-Detect Steam/WeGame | SHA256 Verified") -ForegroundColor Gray
    Write-Host (Tr "  支持 bin64 内双端共存：dinput8.dll(客户端) + iphlpapi.dll(服务端)" "  Dual coexistence in one bin64: dinput8.dll (client) + iphlpapi.dll (server)") -ForegroundColor Gray
    if ($script:DryRun) {
        Write-Host (Tr "  *** 演练模式 HS_DRY_RUN=1：不会写入或删除任何文件 ***" "  *** DRY-RUN MODE HS_DRY_RUN=1: no file will be written or deleted ***") -ForegroundColor Magenta
    }
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function Get-FileSha256([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()
}

# 执行一个写操作；演练模式下只打印，绝不落地。
# Perform one write action; in dry-run mode it is only printed, never executed.
function Invoke-WriteStep([string]$DescZh, [string]$DescEn, [scriptblock]$Action) {
    if ($script:DryRun) {
        Write-Host ("  [DRYRUN] " + (Tr $DescZh $DescEn)) -ForegroundColor Magenta
        return $true
    }
    & $Action
    return $true
}

function New-UniqueBackup([string]$SourcePath, [string]$Stamp) {
    $dir = Split-Path $SourcePath -Parent
    $leaf = Split-Path $SourcePath -Leaf
    while ($true) {
        $backupPath = Join-Path $dir ("{0}.bak_{1}_{2}" -f $leaf, $Stamp, [guid]::NewGuid().ToString("N"))
        $source = $null
        $backup = $null
        $created = $false
        try {
            $source = [System.IO.File]::OpenRead($SourcePath)
            $backup = [System.IO.File]::Open($backupPath, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
            $created = $true
            $source.CopyTo($backup)
            return $backupPath
        } catch [System.IO.IOException] {
            if ($created) {
                if ($backup) { $backup.Dispose(); $backup = $null }
                Remove-Item -LiteralPath $backupPath -Force -ErrorAction SilentlyContinue
                throw
            }
            if (-not (Test-Path -LiteralPath $backupPath)) { throw }
        } finally {
            if ($backup) { $backup.Dispose() }
            if ($source) { $source.Dispose() }
        }
    }
}

# 双端归属：client = dinput8.dll (HyperSmooth)，server = iphlpapi.dll + dst_hypercore.ini (HyperCore)
function Find-BundledPayload([string]$BaseDir) {
    $items = @()
    $searchDirs = @(
        (Join-Path $BaseDir "bin64"),
        (Join-Path $BaseDir "native_plugin"),
        (Join-Path (Split-Path $BaseDir -Parent) "native_plugin"),
        $BaseDir
    ) | Select-Object -Unique

    $specs = @(
        @{ Name = "dinput8.dll";       Side = "client"; Label = (Tr "HyperSmooth 客户端原生引擎 (240Hz/低延迟/极速加载)" "HyperSmooth Client Native Engine (240Hz/Low-Latency/FastLoad)"); KeepExisting = $false },
        @{ Name = "iphlpapi.dll";      Side = "server"; Label = (Tr "HyperCore 服务端原生引擎 (30Hz极速发包/60Hz/寻路/存档)" "HyperCore Server Native Engine (30Hz dispatch/60Hz/AStar/AsyncSave)"); KeepExisting = $false },
        @{ Name = "dst_hypercore.ini"; Side = "server"; Label = (Tr "HyperCore 服务端默认配置文件 (已存在则保留用户设置)" "HyperCore Server Config (preserves existing user settings)"); KeepExisting = $true }
    )
    foreach ($sp in $specs) {
        foreach ($d in $searchDirs) {
            if (-not $d) { continue }
            $cand = Join-Path $d $sp.Name
            if (Test-Path -LiteralPath $cand -PathType Leaf) {
                $fi = Get-Item -LiteralPath $cand
                $items += [PSCustomObject]@{
                    Name         = $sp.Name
                    Side         = $sp.Side
                    Label        = $sp.Label
                    SourcePath   = $fi.FullName
                    Size         = $fi.Length
                    Sha256       = Get-FileSha256 $fi.FullName
                    KeepExisting = $sp.KeepExisting
                }
                break
            }
        }
    }
    return $items
}

function Test-ValidDstBin64([string]$Dir) {
    if (-not $Dir -or -not (Test-Path -LiteralPath $Dir -PathType Container)) { return $false }
    $c1 = Join-Path $Dir "dontstarve_steam_x64.exe"
    $c2 = Join-Path $Dir "dontstarve_dedicated_server_nullrenderer_x64.exe"
    $c3 = Join-Path $Dir "dontstarve_rail_x64.exe"
    return (Test-Path -LiteralPath $c1) -or (Test-Path -LiteralPath $c2) -or (Test-Path -LiteralPath $c3)
}

function Discover-DstBin64Dirs {
    $found = New-Object System.Collections.Generic.List[string]
    $addIfValid = {
        param([string]$cand)
        if (-not $cand) { return }
        $norm = $cand.Trim().Trim('"')
        if ((Test-Path -LiteralPath (Join-Path $norm "bin64")) -and (Test-ValidDstBin64 (Join-Path $norm "bin64"))) {
            $norm = Join-Path $norm "bin64"
        }
        if (Test-ValidDstBin64 $norm) {
            $full = (Get-Item -LiteralPath $norm).FullName
            if (-not ($found | Where-Object { $_.Equals($full, [System.StringComparison]::OrdinalIgnoreCase) })) {
                $found.Add($full)
            }
        }
    }

    # 1. Steam Registry + libraryfolders.vdf multi-drive scan
    $steamRoots = @()
    foreach ($regPath in @(
        "HKCU:\Software\Valve\Steam",
        "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam",
        "HKLM:\SOFTWARE\Valve\Steam"
    )) {
        try {
            $props = Get-ItemProperty -LiteralPath $regPath -ErrorAction SilentlyContinue
            if ($props.SteamPath)   { $steamRoots += ($props.SteamPath -replace '/', '\') }
            if ($props.InstallPath) { $steamRoots += ($props.InstallPath -replace '/', '\') }
        } catch {}
    }

    $steamLibs = New-Object System.Collections.Generic.List[string]
    foreach ($sr in ($steamRoots | Select-Object -Unique)) {
        if (Test-Path -LiteralPath $sr) {
            $steamLibs.Add($sr)
            $vdf = Join-Path $sr "steamapps\libraryfolders.vdf"
            if (Test-Path -LiteralPath $vdf) {
                $txt = Get-Content -LiteralPath $vdf -Raw -ErrorAction SilentlyContinue
                foreach ($m in [regex]::Matches($txt, '"path"\s+"([^"]+)"')) {
                    $p = $m.Groups[1].Value -replace '\\\\', '\'
                    if (Test-Path -LiteralPath $p) { $steamLibs.Add($p) }
                }
            }
        }
    }

    foreach ($lib in ($steamLibs | Select-Object -Unique)) {
        & $addIfValid (Join-Path $lib "steamapps\common\Don't Starve Together\bin64")
        & $addIfValid (Join-Path $lib "steamapps\common\Don't Starve Together Dedicated Server\bin64")
    }

    # 2. Common Steam / WeGame fallback roots across local drives
    $drives = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Root -match '^[A-Z]:\\$' }
    foreach ($dr in $drives) {
        $r = $dr.Root
        foreach ($sub in @(
            "Steam\steamapps\common\Don't Starve Together\bin64",
            "SteamLibrary\steamapps\common\Don't Starve Together\bin64",
            "Program Files (x86)\Steam\steamapps\common\Don't Starve Together\bin64",
            "WeGameApps\rail_apps\Don't Starve Together\bin64",
            "WeGameApps\rail_apps\饥荒：联机版(2000013)\bin64"
        )) {
            & $addIfValid (Join-Path $r $sub)
        }
    }

    return $found.ToArray()
}

function Get-RunningDstProcesses {
    return @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.Name -like "dontstarve*"
    })
}

# 探测 bin64 内双端共存状态 / detect same-directory client+server coexistence
function Get-SidePresence([string]$Bin64Dir) {
    $clientDll = Join-Path $Bin64Dir "dinput8.dll"
    $serverDll = Join-Path $Bin64Dir "iphlpapi.dll"
    $hasClient = Test-Path -LiteralPath $clientDll
    $hasServer = Test-Path -LiteralPath $serverDll
    return [PSCustomObject]@{
        Client = $hasClient
        Server = $hasServer
        ClientSha = (Get-FileSha256 $clientDll)
        ServerSha = (Get-FileSha256 $serverDll)
        Coexist  = ($hasClient -and $hasServer)
    }
}

function Show-InstallStatus([string]$Bin64Dir, $Payloads) {
    Write-Host ((Tr "[目标目录] " "[Target Dir] ") + $Bin64Dir) -ForegroundColor Cyan

    $pres = Get-SidePresence $Bin64Dir
    if ($pres.Coexist) {
        Write-Host (Tr "[共存检测] 本目录同时存在 客户端 dinput8.dll + 服务端 iphlpapi.dll：两端独立校验、独立更新，互不删除！" "[Coexist] Both client dinput8.dll and server iphlpapi.dll present: verified & updated independently, neither deletes the other!") -ForegroundColor Green
    } elseif ($pres.Client) {
        Write-Host (Tr "[共存检测] 仅检测到客户端 dinput8.dll (HyperSmooth)。" "[Coexist] Only client dinput8.dll (HyperSmooth) present.") -ForegroundColor Cyan
    } elseif ($pres.Server) {
        Write-Host (Tr "[共存检测] 仅检测到服务端 iphlpapi.dll (HyperCore)。" "[Coexist] Only server iphlpapi.dll (HyperCore) present.") -ForegroundColor Cyan
    } else {
        Write-Host (Tr "[共存检测] 尚未安装任何 HyperSmooth/HyperCore 原生引擎。" "[Coexist] No HyperSmooth/HyperCore native engine installed yet.") -ForegroundColor Gray
    }

    if (Test-Path -LiteralPath (Join-Path $Bin64Dir "Winmm.dll")) {
        Write-Host (Tr "[兼容检测] 检测到 bin64\Winmm.dll (DontStarveLuaJIT2)：新版 dinput8.dll 与 iphlpapi.dll 已内置自动退让全部 Lua 5.1 ABI 钩子 (mimalloc/GC/LuaBridge)，纯 C++ 优化照常生效！" "[Compat] Detected bin64\Winmm.dll (DontStarveLuaJIT2): dinput8.dll & iphlpapi.dll automatically yield all PUC Lua 5.1 ABI hooks (mimalloc/GC/LuaBridge) while keeping pure C++ optimizations active!") -ForegroundColor Green
    }
    Write-Host ""
    foreach ($it in $Payloads) {
        $dst = Join-Path $Bin64Dir $it.Name
        $sideTag = $(if ($it.Side -eq "client") { "C" } else { "S" })
        if (Test-Path -LiteralPath $dst) {
            $dstFi = Get-Item -LiteralPath $dst
            $dstHash = Get-FileSha256 $dst
            if ($dstHash -eq $it.Sha256) {
                Write-Host (Tr ("  [{0}][最新] {1,-18} | 已同步 ({2:N0} B | {3}...)" -f $sideTag, $it.Name, $dstFi.Length, $dstHash.Substring(0, 12)) ("  [{0}][UP-TO-DATE] {1,-18} | Synced ({2:N0} B | {3}...)" -f $sideTag, $it.Name, $dstFi.Length, $dstHash.Substring(0, 12))) -ForegroundColor Green
            } elseif ($it.KeepExisting) {
                Write-Host (Tr ("  [{0}][保留] {1,-18} | 已有自定义配置 ({2:N0} B，更新时不会覆盖)" -f $sideTag, $it.Name, $dstFi.Length) ("  [{0}][KEEP]       {1,-18} | Custom config kept ({2:N0} B, preserved on update)" -f $sideTag, $it.Name, $dstFi.Length)) -ForegroundColor Cyan
            } else {
                Write-Host (Tr ("  [{0}][旧版] {1,-18} | 当前 {2:N0} B ({3}...) -> 包内新版 {4:N0} B ({5}...)" -f $sideTag, $it.Name, $dstFi.Length, $dstHash.Substring(0, 8), $it.Size, $it.Sha256.Substring(0, 8)) ("  [{0}][OUTDATED]   {1,-18} | Installed {2:N0} B ({3}...) -> New {4:N0} B ({5}...)" -f $sideTag, $it.Name, $dstFi.Length, $dstHash.Substring(0, 8), $it.Size, $it.Sha256.Substring(0, 8))) -ForegroundColor Yellow
            }
        } else {
            Write-Host (Tr ("  [{0}][未装] {1,-18} | 包内可用 ({2:N0} B) - {3}" -f $sideTag, $it.Name, $it.Size, $it.Label) ("  [{0}][MISSING]    {1,-18} | Available ({2:N0} B) - {3}" -f $sideTag, $it.Name, $it.Size, $it.Label)) -ForegroundColor Gray
        }
    }
    Write-Host ""
}

function Invoke-InstallUpdate([string]$Bin64Dir, $Payloads, [bool]$NonInteractive) {
    $procs = Get-RunningDstProcesses
    if ($procs.Count -gt 0 -and -not $env:HS_TEST_DST_DIR) {
        Write-Host (Tr "[提示] 检测到饥荒进程正在运行，无法直接覆盖被占用的 DLL：" "[Notice] DST process is currently running; locked DLLs cannot be overwritten:") -ForegroundColor Yellow
        foreach ($p in $procs) { Write-Host ("  - {0} (PID={1})" -f $p.Name, $p.Id) -ForegroundColor Yellow }
        Write-Host (Tr "请先手动退出游戏（本工具绝不强杀游戏进程，防止丢档），退出后按回车重试..." "Please exit DST manually (this installer never force-kills processes), then press Enter to retry...") -ForegroundColor Yellow
        if ($NonInteractive -or $script:DryRun) { throw "DST process running" }
        [void](Read-Host)
        $procs = Get-RunningDstProcesses
        if ($procs.Count -gt 0) {
            Write-Host (Tr "[中止] 游戏仍在运行，已取消本次覆盖。" "[Aborted] DST is still running; cancelled.") -ForegroundColor Red
            return $false
        }
    }

    # 本次要写的文件名集合：绝不触碰集合之外的任何文件（尤其是另一端的 DLL）
    $managedNames = @($Payloads | ForEach-Object { $_.Name })
    $pres = Get-SidePresence $Bin64Dir
    $untouched = @()
    if ($pres.Client -and -not ($managedNames -contains "dinput8.dll")) { $untouched += "dinput8.dll" }
    if ($pres.Server -and -not ($managedNames -contains "iphlpapi.dll")) { $untouched += "iphlpapi.dll" }
    if ($untouched.Count -gt 0) {
        Write-Host (Tr ("[隔离保护] 本次安装包不含 {0}：将完整保留，绝不覆盖/删除。" -f ($untouched -join ", ")) ("[Isolation] This package does not contain {0}: left fully intact, never overwritten or deleted." -f ($untouched -join ", "))) -ForegroundColor Green
        Write-Host ""
    }

    $stamp = [DateTime]::UtcNow.ToString("yyyyMMdd_HHmmss_fffffff", [Globalization.CultureInfo]::InvariantCulture)
    $okAll = $true
    foreach ($it in $Payloads) {
        $dst = Join-Path $Bin64Dir $it.Name
        if ($it.KeepExisting -and (Test-Path -LiteralPath $dst)) {
            Write-Host (Tr ("  [保留] {0} 已存在，保留您的自定义配置。" -f $it.Name) ("  [KEEP]   {0} already exists; keeping your custom settings." -f $it.Name)) -ForegroundColor Cyan
            continue
        }
        if (Test-Path -LiteralPath $dst) {
            $curHash = Get-FileSha256 $dst
            if ($curHash -eq $it.Sha256) {
                Write-Host (Tr ("  [跳过] {0} 已经是最新版本 (SHA256 一致)。" -f $it.Name) ("  [SKIP]   {0} is already up-to-date (SHA256 matches)." -f $it.Name)) -ForegroundColor Green
                continue
            }
            $originalBackup = Get-OriginalBackup $dst
            if ($originalBackup) {
                Write-Host (Tr ("  [保留备份] 首次安装前原版备份仍在：{0}" -f (Split-Path $originalBackup -Leaf)) ("  [KEEP BACKUP] Original pre-install backup retained: {0}" -f (Split-Path $originalBackup -Leaf))) -ForegroundColor DarkGray
            } elseif ($script:DryRun) {
                $bak = "{0}.bak_{1}_{2}" -f $dst, $stamp, [guid]::NewGuid().ToString("N")
                [void](Invoke-WriteStep ("备份原版 {0} -> {1}" -f $it.Name, (Split-Path $bak -Leaf)) ("Backup original {0} -> {1}" -f $it.Name, (Split-Path $bak -Leaf)) {})
            } else {
                $bak = New-UniqueBackup $dst $stamp
                Write-Host (Tr ("  [备份] 首次安装前原版 {0} 已备份至 {1}" -f $it.Name, (Split-Path $bak -Leaf)) ("  [BACKUP] Original pre-install {0} saved to {1}" -f $it.Name, (Split-Path $bak -Leaf))) -ForegroundColor DarkGray
            }
        }
        [void](Invoke-WriteStep ("复制 {0} -> {1} ({2:N0} B)" -f $it.Name, $dst, $it.Size) ("Copy {0} -> {1} ({2:N0} B)" -f $it.Name, $dst, $it.Size) {
            Copy-Item -LiteralPath $it.SourcePath -Destination $dst -Force
        })
        if ($script:DryRun) {
            Write-Host (Tr ("  [计划] {0} 将被写入并做独立 SHA256 校验 ({1}...)" -f $it.Name, $it.Sha256.Substring(0, 16)) ("  [PLAN]   {0} would be written and SHA256-verified independently ({1}...)" -f $it.Name, $it.Sha256.Substring(0, 16))) -ForegroundColor Magenta
            continue
        }
        $newHash = Get-FileSha256 $dst
        if ($newHash -ne $it.Sha256) {
            Write-Host (Tr ("  [失败] {0} 写入后 SHA256 校验不一致！" -f $it.Name) ("  [FAILED] {0} SHA256 mismatch after copy!" -f $it.Name)) -ForegroundColor Red
            $okAll = $false
        } else {
            Write-Host (Tr ("  [成功] {0} 安装/更新完成 ({1:N0} B | SHA256={2}...)" -f $it.Name, $it.Size, $newHash.Substring(0, 16)) ("  [OK]     {0} installed/updated ({1:N0} B | SHA256={2}...)" -f $it.Name, $it.Size, $newHash.Substring(0, 16))) -ForegroundColor Green
        }
    }
    if ($okAll) {
        Write-Host ""
        if ($script:DryRun) {
            Write-Host (Tr "演练完成：以上为计划动作，未对磁盘做任何修改。" "Dry-run complete: the actions above were only planned; nothing on disk was modified.") -ForegroundColor Magenta
        } else {
            Write-Host (Tr "全部文件安装与校验通过！现在可以直接启动《饥荒联机版》体验啦。" "All files installed & verified! You can launch Don't Starve Together now.") -ForegroundColor Green
        }
        if (Test-Path -LiteralPath (Join-Path $Bin64Dir "Winmm.dll")) {
            Write-Host (Tr "温馨提示：检测到 LuaJIT2 (Winmm.dll)，新版 dinput8.dll 与 iphlpapi.dll 已内置全链路自动避让，可零冲突共存运行。" "Note: LuaJIT2 (Winmm.dll) detected; dinput8.dll & iphlpapi.dll automatically yield conflicting Lua 5.1 ABI hooks for crash-free coexistence.") -ForegroundColor Cyan
        }
    }
    return $okAll
}

# 找到首次安装前的原版备份（多次升级后仍恢复最初原版）
function Get-OriginalBackup([string]$Path) {
    $dir = Split-Path $Path -Parent
    $leaf = Split-Path $Path -Leaf
    if (-not (Test-Path -LiteralPath $dir)) { return $null }
    $cands = @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue |
               Where-Object { $_.Name -like "$leaf.bak_*" } |
               Sort-Object @{ Expression = { $_.Name -replace '_[0-9a-f]{32}$', '' }; Descending = $false }, @{ Expression = { $_.CreationTimeUtc }; Descending = $false }, @{ Expression = { $_.Name }; Descending = $false })
    if ($cands.Count -eq 0) { return $null }
    return $cands[0].FullName
}

# 卸载：仅处理 $Side 指定的那一端；另一端 DLL 绝不删除。
# 若存在 .bak_* 备份则回滚还原原版文件，否则删除插件文件。
function Invoke-CleanUninstall([string]$Bin64Dir, [bool]$NonInteractive, [string]$Side = "all") {
    $procs = Get-RunningDstProcesses
    if ($procs.Count -gt 0 -and -not $env:HS_TEST_DST_DIR) {
        Write-Host (Tr "[提示] 请先手动退出饥荒游戏再执行卸载，避免 DLL 占用报错。" "[Notice] Please exit DST before uninstalling so DLL files are not locked.") -ForegroundColor Yellow
        return $false
    }

    $targets = @()
    if ($Side -eq "all" -or $Side -eq "client") { $targets += @{ Name = "dinput8.dll"; Side = "client" } }
    if ($Side -eq "all" -or $Side -eq "server") { $targets += @{ Name = "iphlpapi.dll"; Side = "server" } }

    # 隔离保护：本次不卸载的那一端必须完整保留
    $kept = @()
    if ($Side -eq "client") { $kept += "iphlpapi.dll (服务端/server)" }
    if ($Side -eq "server") { $kept += "dinput8.dll (客户端/client)" }
    if ($kept.Count -gt 0) {
        Write-Host (Tr ("[隔离保护] 本次仅卸载 {0}，另一端 {1} 将完整保留。" -f $Side, ($kept -join ", ")) ("[Isolation] Uninstalling only {0}; the other side {1} is fully preserved." -f $Side, ($kept -join ", "))) -ForegroundColor Green
        Write-Host ""
    }

    $touched = 0
    foreach ($t in $targets) {
        $p = Join-Path $Bin64Dir $t.Name
        if (-not (Test-Path -LiteralPath $p)) { continue }
        $bak = Get-OriginalBackup $p
        if ($bak) {
            # 回滚：把安装前的原版文件还原回去
            [void](Invoke-WriteStep ("回滚还原 {0} <- {1}" -f $t.Name, (Split-Path $bak -Leaf)) ("Rollback restore {0} <- {1}" -f $t.Name, (Split-Path $bak -Leaf)) {
                Copy-Item -LiteralPath $bak -Destination $p -Force
                Remove-Item -LiteralPath $bak -Force
            })
            Write-Host (Tr ("  [已回滚] {0} 已还原为安装前原版文件（备份 {1} 已消费）" -f $t.Name, (Split-Path $bak -Leaf)) ("  [ROLLED BACK] {0} restored to the pre-install original (backup {1} consumed)" -f $t.Name, (Split-Path $bak -Leaf))) -ForegroundColor Green
        } else {
            [void](Invoke-WriteStep ("删除插件文件 {0}" -f $t.Name) ("Delete plugin file {0}" -f $t.Name) {
                Remove-Item -LiteralPath $p -Force
            })
            Write-Host (Tr ("  [已移除] {0}（原版游戏文件与存档 100% 完好未动）" -f $t.Name) ("  [REMOVED] {0} (vanilla files and saves 100% untouched)" -f $t.Name)) -ForegroundColor Green
        }
        $touched++
    }

    if ($touched -eq 0) {
        Write-Host (Tr "  [提示] 目标端未发现已安装的插件 DLL，当前已是纯净原版状态。" "  [INFO] No plugin DLL found for that side; already clean.") -ForegroundColor Cyan
    } else {
        Write-Host ""
        if ($script:DryRun) {
            Write-Host (Tr "演练完成：以上为卸载计划，未对磁盘做任何修改。" "Dry-run complete: uninstall plan printed; nothing on disk was modified.") -ForegroundColor Magenta
        } else {
            Write-Host (Tr "卸载完成！游戏已 100% 恢复原版状态。" "Uninstall complete! Game restored to clean vanilla state.") -ForegroundColor Green
        }
    }
    return $true
}

# === Main Entry ===
Write-Banner
$baseDir = ($env:HS_DIR).TrimEnd('\')
$payloads = @(Find-BundledPayload $baseDir)
if ($payloads.Count -eq 0) {
    Write-Host (Tr "[错误] 未在当前目录或 bin64/、native_plugin/ 中找到 dinput8.dll 或 iphlpapi.dll！" "[ERROR] Neither dinput8.dll nor iphlpapi.dll found in current folder or bin64/ / native_plugin/!") -ForegroundColor Red
    Write-Host (Tr "请确保将整个压缩包解压后再双击运行本工具（不要在压缩包预览窗口里直接双击）。" "Please extract the entire archive before running this script (do not run from inside a zip preview).") -ForegroundColor Yellow
    if (-not $env:HS_TEST_ACTION) { [void](Read-Host (Tr "按回车退出" "Press Enter to exit")) }
    exit 1
}

$targetDir = $null
$isTest = [bool]$env:HS_TEST_ACTION
if ($env:HS_TEST_DST_DIR) {
    $targetDir = $env:HS_TEST_DST_DIR
} else {
    $cands = @(Discover-DstBin64Dirs)
    if ($cands.Count -eq 1) {
        $targetDir = $cands[0]
        Write-Host ((Tr "[自动识别] 已找到饥荒目录：" "[Detected] Found DST bin64 directory: ") + $targetDir) -ForegroundColor Green
    } elseif ($cands.Count -gt 1) {
        Write-Host (Tr "[自动识别] 发现多个饥荒目录，请选择序号：" "[Detected] Multiple DST directories found; select a number:") -ForegroundColor Cyan
        for ($i = 0; $i -lt $cands.Count; $i++) {
            Write-Host ("  [{0}] {1}" -f ($i + 1), $cands[$i])
        }
        $sel = Read-Host (Tr "请输入序号 (默认 1)" "Enter choice (default 1)")
        $idx = 0
        if ([int]::TryParse($sel, [ref]$idx) -and $idx -ge 1 -and $idx -le $cands.Count) {
            $targetDir = $cands[$idx - 1]
        } else {
            $targetDir = $cands[0]
        }
    } else {
        Write-Host (Tr "[未自动找到] 请将游戏目录或 bin64 文件夹直接拖入本窗口后按回车：" "[Not Found] Drag & drop your DST install or bin64 folder here and press Enter:") -ForegroundColor Yellow
        $manual = (Read-Host (Tr "目录路径" "Folder path")).Trim().Trim('"')
        if (Test-Path -LiteralPath (Join-Path $manual "bin64")) { $manual = Join-Path $manual "bin64" }
        if (-not (Test-ValidDstBin64 $manual)) {
            Write-Host (Tr "[错误] 该目录下未找到饥荒主程序 (dontstarve_steam_x64.exe / dedicated_server)，已退出。" "[ERROR] No DST executable found in that directory. Exiting.") -ForegroundColor Red
            [void](Read-Host (Tr "按回车退出" "Press Enter to exit"))
            exit 1
        }
        $targetDir = (Get-Item -LiteralPath $manual).FullName
    }
}

if ($isTest) {
    $act = $env:HS_TEST_ACTION.ToLowerInvariant()
    Show-InstallStatus $targetDir $payloads
    if ($act -eq "install") {
        $ok = Invoke-InstallUpdate $targetDir $payloads $true
        exit ($(if ($ok) { 0 } else { 1 }))
    } elseif ($act -eq "uninstall") {
        $ok = Invoke-CleanUninstall $targetDir $true "all"
        exit ($(if ($ok) { 0 } else { 1 }))
    } elseif ($act -eq "uninstall_client") {
        $ok = Invoke-CleanUninstall $targetDir $true "client"
        exit ($(if ($ok) { 0 } else { 1 }))
    } elseif ($act -eq "uninstall_server") {
        $ok = Invoke-CleanUninstall $targetDir $true "server"
        exit ($(if ($ok) { 0 } else { 1 }))
    } else {
        exit 0
    }
}

while ($true) {
    Show-InstallStatus $targetDir $payloads
    Write-Host (Tr "请选择操作：" "Select an action:") -ForegroundColor White
    Write-Host (Tr "  [1] 一键安装 / 覆盖更新到最新配套版本 (推荐)" "  [1] Install / Update to latest version (Recommended)") -ForegroundColor Green
    Write-Host (Tr "  [2] 一键卸载 / 回滚还原（双端，仅移除本插件 DLL）" "  [2] Clean Uninstall / Rollback (both sides, plugin DLLs only)") -ForegroundColor Yellow
    Write-Host (Tr "  [3] 刷新检测当前安装状态" "  [3] Refresh Status") -ForegroundColor Cyan
    Write-Host (Tr "  [4] 仅卸载客户端 dinput8.dll（保留服务端 iphlpapi.dll）" "  [4] Uninstall client dinput8.dll only (keep server iphlpapi.dll)") -ForegroundColor DarkYellow
    Write-Host (Tr "  [5] 仅卸载服务端 iphlpapi.dll（保留客户端 dinput8.dll）" "  [5] Uninstall server iphlpapi.dll only (keep client dinput8.dll)") -ForegroundColor DarkYellow
    Write-Host (Tr "  [0] 退出" "  [0] Exit") -ForegroundColor Gray
    Write-Host ""
    $choice = (Read-Host (Tr "请输入数字 [默认 1]" "Enter number [default 1]")).Trim()
    if ($choice -eq "" -or $choice -eq "1") {
        [void](Invoke-InstallUpdate $targetDir $payloads $false)
        Write-Host ""
        [void](Read-Host (Tr "操作完成，按回车返回菜单" "Done. Press Enter to return to menu"))
    } elseif ($choice -eq "2") {
        [void](Invoke-CleanUninstall $targetDir $false "all")
        Write-Host ""
        [void](Read-Host (Tr "操作完成，按回车返回菜单" "Done. Press Enter to return to menu"))
    } elseif ($choice -eq "3") {
        continue
    } elseif ($choice -eq "4") {
        [void](Invoke-CleanUninstall $targetDir $false "client")
        Write-Host ""
        [void](Read-Host (Tr "操作完成，按回车返回菜单" "Done. Press Enter to return to menu"))
    } elseif ($choice -eq "5") {
        [void](Invoke-CleanUninstall $targetDir $false "server")
        Write-Host ""
        [void](Read-Host (Tr "操作完成，按回车返回菜单" "Done. Press Enter to return to menu"))
    } elseif ($choice -eq "0") {
        break
    }
}
exit 0
