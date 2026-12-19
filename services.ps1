$script:workers = @{}
$script:hitCount = 0
$script:packets = 0
$script:count = 0
$script:device = ''
$script:warning = ''
$script:storyState = '加载中'
$script:failed = $false
$script:guardLast = 0L
$script:endpoint = ''
$script:nextCheck = 0L
$script:nextFrameRead = 0L

function Get-AudioEndpoint {
    try { return [PlaybackEndpoint]::Current() } catch { return '' }
}
function Start-LocalWorker($name) {
    $proc = [Diagnostics.Process]::new()
    $proc.StartInfo.WorkingDirectory = $config.gameSub
    $proc.StartInfo.FileName = Join-Path $config.gameSub 'runtime/python.exe'
    foreach ($arg in '-B','-u',"$PSScriptRoot/$name.py") { $proc.StartInfo.ArgumentList.Add($arg) }
    if ($Test) { $proc.StartInfo.ArgumentList.Add('--test') }
    $proc.StartInfo.UseShellExecute = $false
    $proc.StartInfo.CreateNoWindow = $true
    $proc.StartInfo.RedirectStandardOutput = $true
    $proc.StartInfo.RedirectStandardInput = $true
    $proc.StartInfo.StandardOutputEncoding = [Text.Encoding]::UTF8
    $entry = @{proc=$proc;name=$name;line=$null;retry=0L;last=[Environment]::TickCount64}
    $script:workers[$name] = $entry
    if ($name -eq 'listen') {
        $script:audioState = '载入字幕库…'
        $script:failed = $false
        $script:warning = ''
        $script:storyState = '加载中'
        $script:count = 0
        $script:endpoint = Get-AudioEndpoint
        $script:hitCount = $script:packets = 0
    }
    try {
        $proc.Start() | Out-Null
        $proc.StandardInput.AutoFlush = $true
        $entry.line = $proc.StandardOutput.ReadLineAsync()
    } catch {
        $proc.Dispose()
        $entry.proc = $null
        $entry.retry = [Environment]::TickCount64 + 30000
        if ($name -eq 'listen') {
            $script:failed = $true
            $script:audioState = '启动失败，请检查 GameSub 路径'
            if ($Test) { throw }
        } else { $script:guardState = '备份进程启动失败' }
    }
}
function Stop-LocalWorker($entry) {
    if (!$entry.proc) { return }
    $p = $entry.proc
    try {
        if (!$p.HasExited) {
            $p.StandardInput.Close()
            if ($entry.name -ne 'save_guard' -or !$p.WaitForExit(1500)) { $p.Kill($true) }
        }
    } catch {} finally { $p.Dispose(); $entry.proc = $null }
}
function Reset-Listen {
    Stop-LocalWorker $script:workers.listen
    $script:story = $null
    $script:reports = @()
    $script:dialogue = @()
    $script:song = $null
    $script:broadcast = @()
    $script:musicLevel = $script:radioLevel = 0.0
    foreach ($lane in 'story','npc') {
        $script:voices[$lane] = @{key='';pending='';due=0L;clear=0L;level=0.0;rows=@()}
    }
    Start-LocalWorker listen
    $caption.Invalidate()
}
function Request-AudioRefresh {
    $entry = $script:workers.listen
    if (!$entry.proc -or $entry.proc.HasExited) { Reset-Listen; return }
    try { $entry.proc.StandardInput.WriteLine('reconnect') } catch { Reset-Listen; return }
    $script:audioState = '重新连接音频…'
    $script:song = $null
    $script:radioLevel = $script:musicLevel = 0.0
    $script:clearRadioAt = $script:clearSongAt = 0L
    $script:broadcast = @(); $script:dialogue = @()
    $script:voices.npc = @{key='';pending='';due=0L;clear=0L;level=0.0;rows=@()}
    $script:reports = @()
    $script:details = ''
    $caption.Invalidate()
}
function Read-WorkerEvents($entry,$now) {
    if ($entry.retry) {
        if ($now -ge $entry.retry) {
            if ($entry.name -eq 'listen') { Reset-Listen } else { Start-LocalWorker save_guard }
        }
        return
    }
    for ($n=0; $n -lt 64 -and $entry.line.IsCompleted; $n++) {
        try { $raw = $entry.line.GetAwaiter().GetResult() } catch { $raw = $null }
        if ($null -eq $raw) {
            Stop-LocalWorker $entry
            if ($Test) { $form.Close(); return }
            $entry.retry = $now + 15000
            if ($entry.name -eq 'listen') {
                $script:audioState = '识别中断，15 秒后重试'
                $script:storyState = '暂停'
                $script:failed = $true
            } else { $script:guardState = '备份中断，15 秒后重试' }
            return
        }
        $entry.line = $entry.proc.StandardOutput.ReadLineAsync()
        if (!$raw.StartsWith('{')) { continue }
        try { $msg = ConvertFrom-Json -InputObject $raw -ErrorAction Stop } catch { continue }
        $entry.last = $now
        if ($entry.name -eq 'save_guard') {
            $script:saves = @($msg.saves)
            $script:guardLast = $now
            $saved = @($script:saves | Where-Object status -eq '已备份').Count
            $script:guardState = if ($script:backup) { "$saved / $($script:saves.Count) 个版本已备份" } else { '自动备份已暂停' }
            continue
        }
        if ($msg.channels) { $script:count = $msg.channels.Count }
        if ($msg.device) { $script:device = $msg.device }
        if ($msg.reconnecting) { $script:audioState = '等待音频设备，自动重连中' }
        if ($msg.warning) { $script:warning = $msg.warning }
        if ($msg.error) {
            $script:failed = $true
            $script:warning = ([string]$msg.error).Trim().Split("`n")[-1]
            $script:audioState = '识别失败，按 Ctrl + R 重试'
        }
        if ($msg.story_state) { $script:storyState = $msg.story_state }
        if ($msg.kind) { Update-SubtitleView $msg }
        if ($null -ne $msg.signal) {
            $script:audioState = if ($msg.signal) { '有声音，正在匹配' } else { '等待播放声音' }
            $script:hitCount = $msg.matches
            $script:packets = $msg.packets
        }
    }
    if (!$Test -and $entry.name -eq 'listen' -and $now-$entry.last -gt 90000) { Reset-Listen }
}

function Refresh-Footer($now) {
    $lang = @('双语','中文','原文')[$script:language]
    $save = $script:saves | Where-Object branch -eq $script:activeBranch | Select-Object -First 1
    $hint = $script:guardState
    $alert = $false
    if ($script:guardLast -and $now-$script:guardLast -gt 20000) {
        $script:guardState = $hint = '备份状态未更新'
        foreach ($row in $script:saves) { $row.status = '等待重连' }
        $alert = $true
    } elseif ($save -and $save.stamp -and $now-$script:guardLast -le 15000) {
        $elapsed = [Math]::Max(0.0, [Math]::Floor(([datetimeoffset]::Now.ToUnixTimeSeconds()-$save.stamp)/60))
        $hint = "最近存档 $elapsed 分钟前  ·  $($save.status)"
        if ($elapsed -ge 20) { $hint += '  ·  空闲时记得存档'; $alert = $true }
    }
    $status.ForeColor = if ($alert -or $script:failed) { [Drawing.Color]::PeachPuff } else { [Drawing.Color]::LightSteelBlue }
    $status.Text = "$script:audioState   ·   剧情 $script:storyState   ·   $lang $script:zoom%   ·   $hint   ·   F1 帮助   F2 回看   F3 存档   右键菜单   $script:warning"
    $form.Text = "SidecarCaptions  |  $script:audioState  |  剧情 $script:storyState  |  匹配 $script:hitCount  |  $script:guardState"
    if ($script:page -or !$script:activeBranch -or $script:lastBranch -ne $script:activeBranch) { $caption.Invalidate() }
    $script:lastBranch = $script:activeBranch
}
