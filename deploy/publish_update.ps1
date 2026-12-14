param(
    [switch]$InitBase,
    [string]$Note = "",
    [switch]$SkipServerSync
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$ProjectDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$GodotExe   = "D:\godot\Godot_v4.7.2-stable_win64_console.exe"
$SshKey     = Join-Path $env:USERPROFILE ".ssh\oshi_xiuxianland_codex"
$EcsHost    = "root@121.199.2.222"
$SshOpts    = @("-i", $SshKey, "-o", "IdentitiesOnly=yes", "-o", "BatchMode=yes", "-o", "ConnectTimeout=15", "-o", "ServerAliveInterval=10", "-o", "ServerAliveCountMax=3", "-o", "TCPKeepAlive=yes")
$StatePath  = Join-Path $PSScriptRoot "release_state.json"
$PackScript = Join-Path $PSScriptRoot "pack_pck.gd"
$DistRoot   = Join-Path $ProjectDir "dist"
$DistGame   = Join-Path $DistRoot "欧世兰德传奇"
$DistZip    = Join-Path $DistRoot "欧世兰德传奇_安装包.zip"
$PatchOut   = Join-Path $DistRoot "patches_staging"

function Write-Utf8NoBom([string]$Path, [string]$Text) {
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Text, $enc)
}

function Get-Sha256Hex([string]$Path) {
    return (Get-FileHash -Path $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function To-ResPath([string]$AbsPath) {
    $rel = $AbsPath.Substring($ProjectDir.Length).TrimStart('\', '/').Replace('\', '/')
    return "res://" + $rel
}

function Parse-ImportDestFiles([string]$ImportAbsPath) {
    $results = @()
    if (-not (Test-Path $ImportAbsPath)) { return $results }
    $txt = Get-Content -Path $ImportAbsPath -Raw -Encoding UTF8
    $matches = [regex]::Matches($txt, 'res://\.godot/imported/[^"\r\n\]]+')
    $seen = @{}
    foreach ($m in $matches) {
        $rp = $m.Value
        if (-not $seen.ContainsKey($rp)) {
            $seen[$rp] = $true
            $abs = Join-Path $ProjectDir ($rp.Substring(6).Replace('/', '\'))
            if (Test-Path $abs) {
                $results += @{ res = $rp; abs = $abs.Replace('\', '/') }
            }
        }
    }
    return $results
}

function Invoke-GodotPack([array]$Items, [string]$OutPck) {
    $listJson = Join-Path $env:TEMP ("oshiland_pack_" + [guid]::NewGuid().ToString("N") + ".json")
    $json = ConvertTo-Json -InputObject @($Items) -Depth 4
    Write-Utf8NoBom $listJson $json
    try {
        & $GodotExe --headless --path $ProjectDir --script $PackScript -- "--list=$listJson" "--out=$OutPck"
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $OutPck)) {
            throw "Godot PCKPacker failed for $OutPck (exit=$LASTEXITCODE)"
        }
    } finally {
        Remove-Item $listJson -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-WithRetry([scriptblock]$Action, [string]$Label, [int]$MaxTries = 3) {
    for ($try = 1; $try -le $MaxTries; $try++) {
        & $Action
        if ($LASTEXITCODE -eq 0) { return }
        if ($try -lt $MaxTries) {
            Write-Host "      $Label 暂时中断，2 秒后第 $($try+1) 次重试..." -ForegroundColor DarkYellow
            Start-Sleep -Seconds 2
        }
    }
    throw "$Label failed after $MaxTries attempts (exit=$LASTEXITCODE)"
}

function Sync-DedicatedServer() {
    Write-Host "[同步联机服] 上传最新脚本至阿里云 121.199.2.222 并重启服务..." -ForegroundColor Cyan
    $id = "srv_" + [guid]::NewGuid().ToString("N")
    $tmpZip = Join-Path $env:TEMP "$id.zip"
    $tmpScript = Join-Path $env:TEMP "$id.sh"
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    try {
        $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot "activate_server.sh"))
        Write-Utf8NoBom $tmpScript ($source.Replace("`r`n", "`n"))
        $zip = [IO.Compression.ZipFile]::Open($tmpZip, 'Create')
        try {
            $items = Get-ChildItem -File -Path "$ProjectDir\project.godot","$ProjectDir\scenes\*.tscn","$ProjectDir\scripts\*.gd"
            foreach ($item in $items) {
                $entry = (To-ResPath $item.FullName).Substring(6)
                [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $item.FullName, $entry) | Out-Null
            }
        } finally { $zip.Dispose() }
        Invoke-WithRetry { & scp @SshOpts $tmpZip $tmpScript "${EcsHost}:/opt/xianxia-server/" } "SCP server package"
        # Brief pause avoids OpenSSH PerSourceMaxStartups rapid-handshake resets; only retry exit 255 if $id.sh never started.
        Start-Sleep -Milliseconds 1200
        $activated = $false
        for ($try = 1; $try -le 3; $try++) {
            & ssh @SshOpts $EcsHost "cd /opt/xianxia-server && bash $id.sh $id"
            if ($LASTEXITCODE -eq 0) { $activated = $true; break }
            if ($LASTEXITCODE -eq 255 -and $try -lt 3) {
                Write-Host "      SSH 连接短暂断开，检查远端脚本是否尚未执行..." -ForegroundColor DarkYellow
                Start-Sleep -Seconds 2
                & ssh @SshOpts $EcsHost "test -f /opt/xianxia-server/$id.sh"
                if ($LASTEXITCODE -eq 0) {
                    Write-Host "      确认脚本尚未启动，第 $($try+1) 次重试激活专用服..." -ForegroundColor DarkYellow
                    continue
                }
            }
            break
        }
        if (-not $activated) { throw "专用服发布未确认成功，请检查上方日志及 UDP 7777。已停止发布客户端清单。" }
    } finally {
        Remove-Item -LiteralPath $tmpScript,$tmpZip -Force -ErrorAction SilentlyContinue
    }
}

Write-Host "=================================================" -ForegroundColor Yellow
Write-Host "  《欧世兰德传奇》 一键热更发布工具" -ForegroundColor Yellow
Write-Host "=================================================" -ForegroundColor Yellow

# 1. Refresh Godot imported cache & script class cache cleanly
Write-Host "[1/5] 刷新 Godot 导入缓存与脚本类索引..." -ForegroundColor Cyan
& $GodotExe --headless --path $ProjectDir --import --quit | Out-Null

# Collect current SHA256 hashes of all files under assets/ (excluding *.import)
$assetHashes = [ordered]@{}
$assetsDir = Join-Path $ProjectDir "assets"
if (Test-Path $assetsDir) {
    Get-ChildItem -Path $assetsDir -Recurse -File | Where-Object {
        $_.Extension -ne ".import" -and $_.FullName -notmatch '\\assets\\refs\\'
    } | Sort-Object FullName | ForEach-Object {
        $rp = To-ResPath $_.FullName
        $assetHashes[$rp] = Get-Sha256Hex $_.FullName
    }
}

New-Item -ItemType Directory -Force -Path $DistRoot, $PatchOut | Out-Null

if ($InitBase -or -not (Test-Path $StatePath)) {
    Write-Host "[2/5] 导出 Windows 独立客户端安装包 (欧世兰德传奇.exe)..." -ForegroundColor Cyan
    if (Test-Path $DistGame) { Remove-Item $DistGame -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $DistGame | Out-Null
    $exeOut = Join-Path $DistGame "欧世兰德传奇.exe"
    & $GodotExe --headless --path $ProjectDir --export-release "Windows Desktop" $exeOut
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $exeOut)) {
        throw "Godot Windows release export failed (exit=$LASTEXITCODE)"
    }

    Write-Host "[3/5] 打包给朋友的初始压缩包..." -ForegroundColor Cyan
    if (Test-Path $DistZip) { Remove-Item $DistZip -Force }
    Compress-Archive -Path $DistGame -DestinationPath $DistZip -Force
    $zipMB = [math]::Round((Get-Item $DistZip).Length / 1MB, 2)
    Write-Host "      初始安装包已生成: $DistZip ($zipMB MB)" -ForegroundColor Green

    $version = 1
    $noteTxt = if ($Note -ne "") { $Note } else { "初始发布版本 v1" }
    $manifest = [ordered]@{
        game             = "欧世兰德传奇"
        version          = $version
        min_base_version = 1
        note             = $noteTxt
        updated_at       = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        patches          = @()
    }
    $state = [ordered]@{
        version          = $version
        min_base_version = 1
        asset_hashes     = $assetHashes
        asset_patches    = @()
    }

    $manifestLocal = Join-Path $PatchOut "manifest.json"
    Write-Utf8NoBom $manifestLocal (ConvertTo-Json -InputObject $manifest -Depth 6)
    if (-not $SkipServerSync) { Sync-DedicatedServer }

    Write-Host "[4/5] 上传初始清单到阿里云更新源 (https://121.199.2.222/oshiland/)..." -ForegroundColor Cyan
    & ssh -i $SshKey -o BatchMode=yes $EcsHost "mkdir -p /opt/xianxia-server/updates/patches && rm -f /opt/xianxia-server/updates/patches/*.pck"
    & scp -i $SshKey -o BatchMode=yes $manifestLocal "${EcsHost}:/opt/xianxia-server/updates/manifest.json"
    if ($LASTEXITCODE -ne 0) { throw "SCP manifest failed" }
    Write-Utf8NoBom $StatePath (ConvertTo-Json -InputObject $state -Depth 6)


    Write-Host ""
    Write-Host "完成！请将 $DistZip 发给朋友解压双击即可。" -ForegroundColor Green
    Write-Host "以后每次改完游戏，直接双击 根目录下的『发布更新.bat』，朋友打开即自动热更！" -ForegroundColor Green
    exit 0
}

# =========================================================================
# INCREMENTAL HOT-UPDATE PUBLISH MODE (Everyday one-click update!)
# =========================================================================
$stateRaw = Get-Content -Path $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
$newVersion = [int]$stateRaw.version + 1
$minBase    = if ($stateRaw.min_base_version) { [int]$stateRaw.min_base_version } else { 1 }

# Rebuild mutable dictionaries from previous state
$prevHashes = @{}
if ($stateRaw.asset_hashes) {
    $stateRaw.asset_hashes.PSObject.Properties | ForEach-Object { $prevHashes[$_.Name] = [string]$_.Value }
}
$assetPatches = @()
if ($stateRaw.asset_patches) {
    foreach ($ap in $stateRaw.asset_patches) {
        $assetPatches += [ordered]@{
            id     = [string]$ap.id
            file   = [string]$ap.file
            url    = [string]$ap.url
            sha256 = [string]$ap.sha256
            size   = [int64]$ap.size
        }
    }
}

# 2. Detect added / modified assets since last publish
Write-Host "[2/5] 检测变动的美术资源与脚本..." -ForegroundColor Cyan
$changedAssetPackItems = @()
$changedAssetCount = 0
foreach ($rp in $assetHashes.Keys) {
    $curH = $assetHashes[$rp]
    if (-not $prevHashes.ContainsKey($rp) -or $prevHashes[$rp] -ne $curH) {
        $changedAssetCount++
        $absAsset = Join-Path $ProjectDir ($rp.Substring(6).Replace('/', '\'))
        $impAbs   = $absAsset + ".import"
        if (Test-Path $impAbs) {
            $changedAssetPackItems += @{ res = ($rp + ".import"); abs = $impAbs.Replace('\', '/') }
            $destItems = Parse-ImportDestFiles $impAbs
            foreach ($di in $destItems) { $changedAssetPackItems += $di }
        } else {
            $changedAssetPackItems += @{ res = $rp; abs = $absAsset.Replace('\', '/') }
        }
    }
}

$filesToUpload = @()
$totalNewBytes = 0

if ($changedAssetCount -gt 0 -and $changedAssetPackItems.Count -gt 0) {
    $assetFile = "assets_v${newVersion}.pck"
    $assetOut  = Join-Path $PatchOut $assetFile
    Write-Host "      检测到 $changedAssetCount 个美术/音频资源变动，打包增量资源包 $assetFile..." -ForegroundColor Yellow
    Invoke-GodotPack $changedAssetPackItems $assetOut
    $aSize = (Get-Item $assetOut).Length
    $aSha  = Get-Sha256Hex $assetOut
    $assetPatches += [ordered]@{
        id     = "assets_v${newVersion}"
        file   = $assetFile
        url    = "patches/$assetFile"
        sha256 = $aSha
        size   = [int64]$aSize
    }
    $filesToUpload += $assetOut
    $totalNewBytes += $aSize
} else {
    Write-Host "      美术资源无变动（跳过资源包，仅更新极速代码包！）" -ForegroundColor Green
}

# 3. Always pack fresh compact code_v<N>.pck (scripts + scenes + shaders + class cache -> ~60-100 KB!)
Write-Host "[3/5] 打包轻量逻辑与场景补丁 code_v${newVersion}.pck..." -ForegroundColor Cyan
$codeItems = @()
foreach ($sub in @("scripts", "scenes", "shaders")) {
    $subDir = Join-Path $ProjectDir $sub
    if (Test-Path $subDir) {
        Get-ChildItem -Path $subDir -Recurse -File | Where-Object {
            $_.Name -notin @("boot.gd", "boot.tscn") -and $_.Extension -in @(".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc")
        } | ForEach-Object {
            $codeItems += @{ res = (To-ResPath $_.FullName); abs = $_.FullName.Replace('\', '/') }
        }
    }
}
foreach ($meta in @(".godot\global_script_class_cache.cfg", ".godot\uid_cache.bin")) {
    $mAbs = Join-Path $ProjectDir $meta
    if (Test-Path $mAbs) {
        $codeItems += @{ res = (To-ResPath $mAbs); abs = $mAbs.Replace('\', '/') }
    }
}

$codeFile = "code_v${newVersion}.pck"
$codeOut  = Join-Path $PatchOut $codeFile
Invoke-GodotPack $codeItems $codeOut
$cSize = (Get-Item $codeOut).Length
$cSha  = Get-Sha256Hex $codeOut
$filesToUpload += $codeOut
$totalNewBytes += $cSize

$codePatchEntry = [ordered]@{
    id     = "code"
    file   = $codeFile
    url    = "patches/$codeFile"
    sha256 = $cSha
    size   = [int64]$cSize
}

$allPatches = @()
foreach ($ap in $assetPatches) { $allPatches += $ap }
$allPatches += $codePatchEntry

$noteTxt = if ($Note -ne "") { $Note } else { "热更新 v${newVersion}" }
$manifest = [ordered]@{
    game             = "欧世兰德传奇"
    version          = $newVersion
    min_base_version = $minBase
    note             = $noteTxt
    updated_at       = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    patches          = @($allPatches)
}

$manifestLocal = Join-Path $PatchOut "manifest.json"
Write-Utf8NoBom $manifestLocal (ConvertTo-Json -InputObject $manifest -Depth 6)

# 4. Upload patches first (batched into one SCP call to avoid SSH connection bursts), then atomically replace manifest.json on ECS!
Write-Host "[4/5] 上传补丁与新版本清单至阿里云 121.199.2.222..." -ForegroundColor Cyan
if ($filesToUpload.Count -gt 0) {
    Invoke-WithRetry { & scp @SshOpts @filesToUpload "${EcsHost}:/opt/xianxia-server/updates/patches/" } "SCP patches"
}
Start-Sleep -Milliseconds 700
Invoke-WithRetry { & scp @SshOpts $manifestLocal "${EcsHost}:/opt/xianxia-server/updates/manifest.json.tmp" } "SCP manifest"
Start-Sleep -Milliseconds 700
if (-not $SkipServerSync) { Sync-DedicatedServer }
Start-Sleep -Milliseconds 700
Invoke-WithRetry { & ssh @SshOpts $EcsHost "mv -f /opt/xianxia-server/updates/manifest.json.tmp /opt/xianxia-server/updates/manifest.json && find /opt/xianxia-server/updates/patches -name 'code_v*.pck' ! -name '$codeFile' -delete" } "Atomic manifest swap"

# Persist new local release state ONLY after ECS upload succeeds!
$newState = [ordered]@{
    version          = $newVersion
    min_base_version = $minBase
    asset_hashes     = $assetHashes
    asset_patches    = @($assetPatches)
}
Write-Utf8NoBom $StatePath (ConvertTo-Json -InputObject $newState -Depth 6)


$sizeStr = if ($totalNewBytes -ge 1MB) { "{0:N2} MB" -f ($totalNewBytes / 1MB) } else { "{0:N1} KB" -f ($totalNewBytes / 1KB) }
Write-Host ""
Write-Host "=================================================" -ForegroundColor Green
Write-Host "  发布成功！当前线上版本: v${newVersion}（本次补丁 $sizeStr）" -ForegroundColor Green
Write-Host "  朋友下次双击《欧世兰德传奇.exe》即可全自动热更新！" -ForegroundColor Green
Write-Host "=================================================" -ForegroundColor Green
