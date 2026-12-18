param([switch]$Test)
$ErrorActionPreference = 'Stop'
$config = Get-Content -LiteralPath "$PSScriptRoot/config.local.json" -Raw | ConvertFrom-Json
if (!(Test-Path -LiteralPath (Join-Path $config.gameSub 'runtime/python.exe'))) { throw '请重新运行 Setup.cmd 配置 GameSub。' }
if (!$Test) {
    $created = $false
    $instance = [Threading.Mutex]::new($false, 'LocalSidecarCaptions.Subtitles', [ref]$created)
    if (!$created) { $instance.Dispose(); return }
}
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -Path "$PSScriptRoot/endpoint.cs"
[System.Windows.Forms.Application]::SetHighDpiMode('PerMonitorV2') | Out-Null
$screen = [System.Windows.Forms.Screen]::AllScreens | Where-Object { !$_.Primary } | Select-Object -First 1
$singleScreen = !$screen
if ($singleScreen) { $screen = [System.Windows.Forms.Screen]::PrimaryScreen }
$form = [System.Windows.Forms.Form]::new()
if (Test-Path "$PSScriptRoot/subtitles.ico") {
    $form.Icon = [Drawing.Icon]::new("$PSScriptRoot/subtitles.ico")
}
$form.Text = 'SidecarCaptions • 副屏字幕'
$form.StartPosition = 'Manual'
$form.Bounds = $screen.WorkingArea
if ($singleScreen) {
    $form.Width = [Math]::Min(1100, $screen.WorkingArea.Width)
    $form.Height = 660
    $form.StartPosition = 'CenterScreen'
}
$form.BackColor = [Drawing.Color]::FromArgb(10,14,21)
$form.KeyPreview = $true
$script:zoom = 100
$zoomFile = Join-Path $PSScriptRoot 'zoom.txt'
if (Test-Path $zoomFile) {
    $value = (Get-Content $zoomFile -Raw).Trim()
    if ($value -match '^\d{2,3}$') { $script:zoom = [Math]::Clamp([int]$value,70,160) }
}
function Switch-FullScreen {
    if ($form.FormBorderStyle -eq 'None') {
        $form.FormBorderStyle = 'Sizable'
        $form.Bounds = $script:previousBounds
    } else {
        $script:previousBounds = $form.Bounds
        $target = [Windows.Forms.Screen]::FromControl($form)
        $form.WindowState = 'Normal'
        $form.FormBorderStyle = 'None'
        $form.Bounds = $target.Bounds
    }
}
$form.Add_KeyDown({
    $key = $_.KeyCode.ToString()
    switch ($key) {
        'Escape' {
            if ($form.FormBorderStyle -eq 'None') { Switch-FullScreen } else { $form.Close() }
        }
        'F11' { Switch-FullScreen }
        'H' { $status.Visible = !$status.Visible }
        'R' { Request-AudioRefresh }
        'L' { $script:language = ($script:language + 1) % 3 }
        { $_ -in 'Oemplus','Add','OemMinus','Subtract','D0','NumPad0' } {
            $step = if ($_ -in 'Add','Oemplus') { 10 } else { -10 }
            $script:zoom = if ($_ -in 'D0','NumPad0') { 100 } else { [Math]::Clamp(($script:zoom+$step),70,160) }
            Set-Content -LiteralPath $zoomFile -Value $script:zoom -ErrorAction SilentlyContinue
        }
    }
    $caption.Invalidate()
})
$caption = [Windows.Forms.PictureBox]::new()
$caption.Dock = 'Fill'
$caption.Add_DoubleClick({ Switch-FullScreen })
$caption.Add_Resize({ $caption.Invalidate() })
. "$PSScriptRoot/view.ps1"
$status = [Windows.Forms.Label]::new()
$status.Dock = 'Bottom'
$status.Height = 46
$status.TextAlign = 'MiddleCenter'
$status.ForeColor = [Drawing.Color]::LightSteelBlue
$status.Font = [Drawing.Font]::new('Microsoft YaHei UI',10)
$status.Text = '正在载入简中字幕库…   ·   Esc 退出'
$form.Controls.Add($caption)
$form.Controls.Add($status)
$script:storyState = "加载中"
$timer = [Windows.Forms.Timer]::new()
$timer.Interval = 100
$process = [Diagnostics.Process]::new()
$process.StartInfo.WorkingDirectory = $config.gameSub
$process.StartInfo.FileName = Join-Path $process.StartInfo.WorkingDirectory 'runtime\python.exe'
$process.StartInfo.Arguments = '-B -u "' + (Join-Path $PSScriptRoot 'listen.py') + '"'
if ($Test) { $process.StartInfo.Arguments += ' --test' }
$process.StartInfo.UseShellExecute = $false
$process.StartInfo.CreateNoWindow = $true
$process.StartInfo.RedirectStandardOutput = $true
$process.StartInfo.RedirectStandardInput = $true
$script:endpoint = [PlaybackEndpoint]::Current()
$script:nextCheck = 0L
function Request-AudioRefresh {
    if (!$process.HasExited) {
        try { $process.StandardInput.WriteLine('reconnect') } catch { return }
        $status.Text = '正在重新连接播放设备…'
        $script:song = $null
        $script:radioLevel = $script:musicLevel = 0.0
        $script:clearRadioAt = $script:clearSongAt = 0L
        $script:broadcast = @(); $script:dialogue = @()
        $script:voices.npc = @{ key=''; pending=''; due=0L; clear=0L; level=0.0; rows=@() }
        $script:reports = @()
        $script:details = ''
        $caption.Invalidate()
    }
}
$script:device = ''
$script:warning = ''
$script:failed = $false
$script:count = 0
$timer.Add_Tick({
    $now = [Environment]::TickCount64
    if (!$Test -and $now -ge $script:nextCheck) {
        $script:nextCheck = $now + 3000
        $current = [PlaybackEndpoint]::Current()
        if ($current -ne $script:endpoint) {
            $script:endpoint = $current
            Request-AudioRefresh
        }
    }
    Step-Media $now
    if ($script:reports.Count -and ($now - $script:reports[0].at) -gt 18000) {
        $script:reports = @()
        $caption.Invalidate()
    }
    while ($script:line.IsCompleted) {
        $raw = $script:line.GetAwaiter().GetResult()
        if ($null -eq $raw) {
            $timer.Stop()
            if (!$script:failed) { $status.Text = '识别已停止，重新打开窗口即可重试' }
            if ($Test) { $form.Close() }
            return
        }
        $script:line = $process.StandardOutput.ReadLineAsync()
        if (!$raw.StartsWith('{')) { continue }
        try {
            $msg = ConvertFrom-Json -InputObject $raw -ErrorAction Stop
        } catch {
            if ($Test) { $script:failed = $true }
            continue
        }
        if ($msg.channels) { $script:count = $msg.channels.Count }
        if ($msg.device) { $script:device = $msg.device }
        if ($msg.reconnecting) { $status.Text = '播放设备暂不可用，正在自动重连…' }
        if ($msg.warning) { $script:warning = $msg.warning }
        if ($msg.error) {
            $script:failed = $true
            $status.Text = '识别失败   ·   Esc 退出'
            $script:dialogue = @([pscustomobject]@{zh=$msg.error;en=''})
            $caption.Invalidate()
        }
        if ($script:failed) { continue }
        if ($msg.story_state) { $script:storyState = $msg.story_state }; if ($msg.kind) { Update-SubtitleView $msg }
        if ($null -ne $msg.signal) {
            $state = if ($msg.signal) { '有声音，正在匹配' } else { '等待播放声音' }
            $lang = @('双语','中文','原文')[$script:language]
            $status.Text = "$state   ·   剧情 $script:storyState   ·   $script:device   ·   $lang $script:zoom%   ·   F11 全屏   L 语言   ± 字号   H 隐藏   R 重连  $script:warning"
            $form.Text = "SidecarCaptions • 副屏字幕 | $state | 剧情 $script:storyState | 音频包 $($msg.packets) | 匹配 $($msg.matches)"
        }
    }
})
try {
    $process.Start() | Out-Null
    $process.StandardInput.AutoFlush = $true
    $script:line = $process.StandardOutput.ReadLineAsync()
    $timer.Start()
    if ($Test) { $form.Opacity = 0; $form.ShowInTaskbar = $false }
    [Windows.Forms.Application]::Run($form)
    if ($Test) { Write-Output "$script:count $script:device $script:failed $script:warning $($screen.Bounds) $($caption.Text)" }
} catch {
    if ($Test) { throw }
    [Windows.Forms.MessageBox]::Show($_.Exception.Message, '副屏字幕') | Out-Null
} finally {
    $timer.Dispose()
    if ($process.Id -and !$process.HasExited) { $process.Kill($true) }
    $process.Dispose()
    $form.Dispose()
    if (!$Test) { $instance.Dispose() }
}
