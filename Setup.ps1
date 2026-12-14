#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Install','Uninstall')][string] $Mode = 'Install',
    [string] $Path
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$action = if ($Mode -eq 'Install') { '安装' } else { '卸载' }

function Assert-Closed {
    $running = @(Get-Process -Name 'PBZ','PBZ-Win64-Shipping','PhantomGladiator' -ErrorAction SilentlyContinue)
    if ($running.Count) { throw '请先完全退出《影之刃零》和 PhantomGladiator 助手。' }
}

function Select-Folder {
    Add-Type -AssemblyName System.Windows.Forms
    $box = [Windows.Forms.FolderBrowserDialog]::new()
    try {
        $box.Description = "$action 同伴扩展。请选择已装好斗蛐蛐的 PBZ 游戏目录，或模组的 PhantomGladiator 文件夹。"
        $box.ShowNewFolderButton = $false
        if ($box.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) { return $box.SelectedPath }
    } finally { $box.Dispose() }
}

function Resolve-Mod([string]$Selected) {
    $dir = Get-Item -LiteralPath $Selected -Force
    if (-not $dir.PSIsContainer) { throw '请选择文件夹。' }
    if ($dir.Name -eq 'Scripts') { $dir = $dir.Parent }
    foreach ($part in @('.', 'PhantomGladiator', 'Mods\PhantomGladiator', 'ue4ss\Mods\PhantomGladiator',
                       'steam\ue4ss\Mods\PhantomGladiator', 'platform\steam\ue4ss\Mods\PhantomGladiator')) {
        $candidate = [IO.Path]::GetFullPath([IO.Path]::Combine($dir.FullName, $part)).TrimEnd([char]'\')
        if ([IO.Path]::GetFileName($candidate) -eq 'PhantomGladiator' -and
            [IO.File]::Exists("$candidate\Scripts\main.lua")) { return $candidate }
    }
    throw '未找到 PhantomGladiator\Scripts\main.lua。请先安装斗蛐蛐 v0.40.30，再选择 PBZ 游戏目录。'
}

function Assert-Regular([string]$File) {
    if (Test-Path -LiteralPath $File) {
        if ([IO.File]::GetAttributes($File) -band [IO.FileAttributes]::ReparsePoint) {
            throw "跳过链接或重定向路径，未对其写入  $File"
        }
    }
}

function Get-Digest([byte[]]$Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-', '') }
    finally { $sha.Dispose() }
}

function Get-Checksum([string]$File) {
    return Get-Digest ([IO.File]::ReadAllBytes($File))
}

function Add-Hooks([string]$Text) {
    if ($Text.Contains('-- InkCompanion v')) { throw '入口已有同伴扩展标记，未重复安装。' }
    if ([regex]::Matches($Text, '(?m)^local BUILD = "v0\.40\.30"\r?$').Count -ne 1) {
        throw '本包只适配 PhantomGladiator v0.40.30。未修改入口。'
    }
    $anchors = [ordered]@{
        tick  = "    if companionBars then step('companionBars',function()companionBars:sync(tickMembers)end) end"
        start = 'keyPoll:start()'
        stop  = "        stop('clockHUD',clockHUD)"
    }
    foreach ($name in $anchors.Keys) {
        $re = '(?m)^' + [regex]::Escape($anchors[$name]) + '(?=\r?\n)'
        $hits = [regex]::Matches($Text, $re)
        if ($hits.Count -ne 1) { throw "入口与预期不同，无法定位 $name ，未修改入口。" }
        $at = $hits[0].Index + $hits[0].Length
        $nl = if ($Text[$at] -eq "`r") { "`r`n" } else { "`n" }
        $chunk = [IO.File]::ReadAllText("$PSScriptRoot\patch\$name.txt", $utf8).Trim([char[]]"`r`n")
        if (-not $chunk.Contains("-- InkCompanion v0.2.0 $name")) { throw "片段缺失或损坏  $name.txt" }
        $Text = $Text.Insert($at, $nl + ($chunk -replace '\r?\n', $nl))
    }
    return $Text
}

# Only touch files that this package can add. Leave edited files and unrelated files alone.
function Get-FileList {
    foreach ($name in @('ink_bridge','ink_settings','ink_hud','ink_mind','ink_lines','ink_records','ink_history')) {
        "Scripts\$name.lua"
    }
    foreach ($name in @('InkVoice.ps1','StartVoice.cmd','README.txt')) { "Voice\$name" }
}

function Remove-Added($Entries, [bool]$CreatedVoice) {
    foreach ($row in $Entries) {
        $dest = Join-Path $mod $row.Name
        if (-not [IO.File]::Exists($dest)) { continue }
        Assert-Regular $dest
        if ((Get-Checksum $dest) -eq $row.Sha) { [IO.File]::Delete($dest) }
        else { Write-Warning "保留已修改的扩展文件  $dest" }
    }
    if ($CreatedVoice -and [IO.Directory]::Exists("$mod\Voice") -and
        [IO.Directory]::GetFileSystemEntries("$mod\Voice").Length -eq 0) {
        [IO.Directory]::Delete("$mod\Voice", $false)
    }
}

# Stage on the same volume. File.Replace is the commit point, after a final checksum check.
function Set-Entry([byte[]]$Content, [string]$Expected) {
    $stage = Join-Path $backup ('stage-' + [guid]::NewGuid().ToString('N'))
    $old = $stage + '.previous'
    try {
        [IO.File]::WriteAllBytes($stage, $Content)
        Assert-Closed
        if ((Get-Checksum $entry) -ne $Expected) { throw '入口文件在操作期间发生变动，已停止。' }
        [IO.File]::Replace($stage, $entry, $old)
        if ((Get-Checksum $old) -ne $Expected) { throw "入口文件发生并发变动，已保留交换前的文件  $old" }
        [IO.File]::Delete($old)
    } finally {
        if ([IO.File]::Exists($stage)) { [IO.File]::Delete($stage) }
    }
}

function Remove-State {
    [IO.File]::Delete($manifest)
    [IO.File]::Delete($original)
    if ([IO.Directory]::GetFileSystemEntries($backup).Length -eq 0) {
        [IO.Directory]::Delete($backup, $false)
    } else { Write-Warning "备份目录内另有文件，已保留  $backup" }
}

function Install-Extension {
    if (Test-Path -LiteralPath $backup) { throw "已存在安装备份，请先卸载旧扩展，勿覆盖备份  $backup" }
    Assert-Regular "$mod\Scripts\ink_voice.tsv"
    $before = [IO.File]::ReadAllBytes($entry)
    $after = $utf8.GetBytes((Add-Hooks ($utf8.GetString($before))))
    $preHash = Get-Digest $before
    $postHash = Get-Digest $after
    $list = @()
    $createVoice = $false
    $hasVoice = Test-Path -LiteralPath "$mod\Voice"
    if ($hasVoice) { Write-Warning '已有 Voice 路径，保留原状，仅安装字幕和同伴逻辑。' }
    foreach ($name in (Get-FileList)) {
        if ($name.StartsWith('Voice\')) {
            if ($hasVoice -or -not [IO.Directory]::Exists("$PSScriptRoot\Voice")) { continue }
            $createVoice = $true
        }
        if (-not [IO.File]::Exists("$PSScriptRoot\$name") -or (Get-Item -LiteralPath "$PSScriptRoot\$name").Length -eq 0) {
            throw "包内文件缺失或为空，请先完整解压  $name"
        }
        if (Test-Path -LiteralPath "$mod\$name") { throw "目标文件已存在，未覆盖  $name" }
        $list += [pscustomobject]@{Name=$name; Sha=(Get-Checksum "$PSScriptRoot\$name")}
    }
    $record = [ordered]@{Format='InkCompanion1'; Before=$preHash; After=$postHash; Files=$list; Voice=$createVoice}
    $added = @()
    [void][IO.Directory]::CreateDirectory($backup)
    try {
        [IO.File]::WriteAllBytes($original, $before)
        if ((Get-Checksum $original) -ne $preHash) { throw '备份校验失败。' }
        [IO.File]::WriteAllText($manifest, ($record | ConvertTo-Json -Depth 4), $utf8)
        if ($createVoice) { [void][IO.Directory]::CreateDirectory("$mod\Voice") }
        foreach ($row in $list) {
            $target = Join-Path $mod $row.Name
            [IO.File]::Copy((Join-Path $PSScriptRoot $row.Name), $target, $false)
            $added += $row
            if ((Get-Checksum $target) -ne $row.Sha) { throw "扩展文件校验失败  $target" }
        }
        Set-Entry $after $preHash
        if ((Get-Checksum $entry) -ne $postHash) { throw '写入校验失败，请检查备份。' }
    } catch {
        if ([IO.File]::Exists($entry) -and (Get-Checksum $entry) -eq $preHash) {
            Remove-Added $added $createVoice
            Remove-State
        } else { Write-Warning "已保留备份，请先检查  $backup" }
        throw
    }
    Write-Host "安装完成。入口备份保存在  $original" -ForegroundColor Green
    if ($createVoice) { Write-Host "可选中文语音，双击  $mod\Voice\StartVoice.cmd" }
}

function Uninstall-Extension {
    if (-not [IO.File]::Exists($manifest)) { throw '没有本安装器的清单，未修改任何文件。' }
    Assert-Regular $manifest
    Assert-Regular $original
    $record = [IO.File]::ReadAllText($manifest, $utf8) | ConvertFrom-Json
    if ($record.Format -ne 'InkCompanion1' -or (Get-Checksum $original) -ne $record.Before) {
        throw '原始备份缺失或校验失败，未修改文件。'
    }
    $allowed = @(Get-FileList)
    foreach ($row in $record.Files) {
        if ($row.Name -notin $allowed -or $row.Sha -notmatch '^[0-9A-F]{64}$') { throw '安装清单与此安装包不一致。' }
    }
    $current = Get-Checksum $entry
    if ($current -eq $record.After) {
        Set-Entry ([IO.File]::ReadAllBytes($original)) $current
    } elseif ($current -ne $record.Before) {
        throw "入口已更新或手工修改，未覆盖任何文件。请与原始备份比较，勿直接用旧版覆盖新版本  $original"
    }
    if ((Get-Checksum $entry) -ne $record.Before) { throw '还原校验失败，已保留备份。' }
    Remove-Added $record.Files $record.Voice
    Remove-State
    Write-Host '卸载完成。已核对原始入口文件。' -ForegroundColor Green
}

$created = $false
$mutex = [Threading.Mutex]::new($true, 'Local\PBZ_InkCompanionSetup_1', [ref]$created)
try {
    if (-not $created) { throw '请先完成另一个同伴扩展安装或卸载窗口的操作。' }
    Assert-Closed
    if (-not $Path) { $Path = Select-Folder }
    if (-not $Path) { Write-Host '操作已取消。'; exit 0 }
    $mod = Resolve-Mod $Path
    $entry = "$mod\Scripts\main.lua"
    $backup = "$mod\InkCompanion.backup"
    $original = "$backup\main.lua.original"
    $manifest = "$backup\manifest.json"
    foreach ($item in @($mod, "$mod\Scripts", "$mod\Voice", $entry, $backup)) { Assert-Regular $item }
    Write-Host "模组目录  $mod"
    if ($Mode -eq 'Install') { Install-Extension } else { Uninstall-Extension }
} catch {
    Write-Host ("$action 未完成。" + $_.Exception.Message) -ForegroundColor Yellow
    exit 1
} finally {
    if ($created) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
