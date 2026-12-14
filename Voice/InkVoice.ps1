#requires -Version 5.1
# This companion reads a single local status line. Never execute message text.
[CmdletBinding()]
param(
    [ValidateRange(-10, 10)][int]$Rate = 0,
    [ValidateRange(0, 100)][int]$Volume = 82,
    [string]$VoiceName = '',
    [switch]$SelfTest
)
$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$inbox = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\Scripts\ink_voice.tsv'))

function Read-InkLine {
    if (-not [IO.File]::Exists($inbox)) { return }
    try {
        $share = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
        $file = [IO.File]::Open($inbox, [IO.FileMode]::Open, [IO.FileAccess]::Read, $share)
        try {
            $length = $file.Length
            if ($length -lt 1 -or $length -gt 4096) { return }
            $buffer = [byte[]]::new($length)
            if ($file.Read($buffer, 0, $buffer.Length) -ne $length) { return }
            return $utf8.GetString($buffer)
        } finally { $file.Dispose() }
    } catch [IO.IOException] { return } # Another write or rename. Try again on the next poll.
      catch [Text.DecoderFallbackException] { return }
}

function Get-InkEvent([string]$Line, [long]$Now, $Seen) {
    # The final newline is part of the protocol. Ignore incomplete writes.
    if ($Line -cnotmatch '\A([0-9]{1,12})\t([^\x00-\x1F]{1,128})\t([^\x00-\x1F]{0,512})\r?\n\z') { return }
    $stamp = [long]$Matches[1]
    $id = $Matches[2]
    $speech = $Matches[3].Trim()
    if ($stamp -lt ($Now - 5) -or $stamp -gt ($Now + 1)) { return }
    if (-not $Seen.Add($id)) { return }
    return [pscustomobject]@{ Text = $speech; Stamp = $stamp }
}

if ($SelfTest) {
    $testSet = [Collections.Generic.HashSet[string]]::new()
    $sample = "100`ttest_1`t跟上。`n"
    $first = Get-InkEvent $sample 101 $testSet
    if ($first.Text -ne '跟上。') { throw 'UTF-8 message' }
    if (Get-InkEvent $sample 102 $testSet) { throw 'Duplicate' }
    if (Get-InkEvent "90`told`t迟到。`n" 100 $testSet) { throw 'Old' }
    if (Get-InkEvent "105`tahead`t早到。`n" 100 $testSet) { throw 'Future' }
    if (Get-InkEvent "100`tpartial`t半" 100 $testSet) { throw 'Partial' }
    if (Get-InkEvent "100`tx`t一`n100`ty`t二`n" 100 $testSet) { throw 'Extra line' }
    $cancel = Get-InkEvent "102`tstop`t`r`n" 102 $testSet
    if ($null -eq $cancel -or $cancel.Text -ne '') { throw 'Cancel' }
    Write-Host 'InkVoice protocol checks passed.'
    exit 0
}

$newWindow = $false
$guard = [Threading.Mutex]::new($false, 'Local\PBZ_InkVoice_1', [ref]$newWindow)
$tts = $null
try {
    if (-not $newWindow) { throw '已开启语音窗口，请直接使用原窗口。' }
    Add-Type -AssemblyName System.Speech
    $tts = [System.Speech.Synthesis.SpeechSynthesizer]::new()
    $voices = @($tts.GetInstalledVoices() | Where-Object {
        $_.Enabled -and $_.VoiceInfo.Culture.TwoLetterISOLanguageName -eq 'zh'
    } | ForEach-Object { $_.VoiceInfo })
    if (-not $voices.Count) {
        throw '未检测到 System.Speech 可用的中文语音。可继续看游戏字幕。'
    }
    if ($VoiceName) {
        $pick = $voices | Where-Object { $_.Name -eq $VoiceName } | Select-Object -First 1
        if (-not $pick) { throw '找不到指定中文声音，请检查 VoiceName 参数。' }
    } else {
        $pick = $voices | Where-Object { $_.Culture.Name -eq 'zh-CN' } | Select-Object -First 1
        if (-not $pick) { $pick = $voices[0] }
    }
    $tts.SelectVoice($pick.Name)
    $tts.SetOutputToDefaultAudioDevice()
    $tts.Rate = $Rate
    $tts.Volume = $Volume
    $seen = [Collections.Generic.HashSet[string]]::new()
    $last = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    # Skip whatever the game left in the file at startup, even if it is fresh.
    $null = Get-InkEvent (Read-InkLine) $last $seen
    Write-Host ('中文声音  ' + ($voices.Name -join ' / '))
    Write-Host ('正在使用  ' + $pick.Name)
    Write-Host '请保留此窗口。切回本窗口，按 T 试听，按 Q 退出。'
    Write-Host ('等待新台词  ' + $inbox)
    while ($true) {
        if ([Console]::KeyAvailable) {
            $key = [Console]::ReadKey($true).Key
            if ($key -eq [ConsoleKey]::Q) { break }
            if ($key -eq [ConsoleKey]::T) {
                $tts.SpeakAsyncCancelAll()
                $null = $tts.SpeakAsync('瞧你走得这么快，赶着去结账啊？')
            }
        }
        $eventLine = Get-InkEvent (Read-InkLine) ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) $seen
        if ($null -ne $eventLine -and $eventLine.Stamp -ge $last) {
            $last = $eventLine.Stamp
            $tts.SpeakAsyncCancelAll()
            if ($eventLine.Text.Length -gt 0) {
                $null = $tts.SpeakAsync([string]$eventLine.Text)
            }
        }
        Start-Sleep -Milliseconds 125
    }
} catch {
    Write-Host ('语音助手提示  ' + $_.Exception.Message) -ForegroundColor Yellow
    exit 1
} finally {
    if ($null -ne $tts) {
        try { $tts.SpeakAsyncCancelAll() } finally { $tts.Dispose() }
    }
    $guard.Dispose()
}
