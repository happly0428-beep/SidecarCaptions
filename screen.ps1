param([switch]$Test)
$ErrorActionPreference = 'Stop'
if (!$Test) {
    $created = $false
    $instance = [Threading.Mutex]::new($false, 'LocalSidecarCaptions.Subtitles', [ref]$created)
    if (!$created) {
        $instance.Dispose()
        $old = Get-Process pwsh -ErrorAction SilentlyContinue | Where-Object { $_.Id -ne $PID -and $_.MainWindowTitle -like 'SidecarCaptions  |*' } | Select-Object -First 1
        if ($old) { (New-Object -ComObject WScript.Shell).AppActivate($old.Id) | Out-Null }
        return
    }
}
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -Path "$PSScriptRoot/endpoint.cs"
[System.Windows.Forms.Application]::SetHighDpiMode('PerMonitorV2') | Out-Null
$screen = [System.Windows.Forms.Screen]::AllScreens | Where-Object { !$_.Primary } | Select-Object -First 1
$singleScreen = !$screen
if ($singleScreen) { $screen = [System.Windows.Forms.Screen]::PrimaryScreen }
$form = [System.Windows.Forms.Form]::new()
$form.MinimumSize = [Drawing.Size]::new(740,510)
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
$caption = [Windows.Forms.PictureBox]::new()
. "$PSScriptRoot/panels.ps1"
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
. "$PSScriptRoot/performance.ps1"
$frameBar = [Windows.Forms.Label]::new()
$frameBar.Dock = 'Bottom'
$frameBar.Height = 40
$frameBar.TextAlign = 'MiddleCenter'
$frameBar.ForeColor = [Drawing.Color]::Aquamarine
$frameBar.Font = [Drawing.Font]::new('Microsoft YaHei UI',12,[Drawing.FontStyle]::Bold)
$frameBar.Text = '等待游戏'
$script:nextFrameRead = 0L
$form.Controls.Add($caption)
$form.Controls.Add($frameBar)
$form.Controls.Add($status)
$script:storyState = "加载中"
$timer = [Windows.Forms.Timer]::new()
$timer.Interval = 100
$config = Get-Content -LiteralPath "$PSScriptRoot/config.local.json" -Raw | ConvertFrom-Json
if (!(Test-Path -LiteralPath (Join-Path $config.gameSub 'runtime/python.exe'))) { throw '请重新运行 Setup.cmd 配置 GameSub。' }
$games = [ordered]@{}
foreach ($file in $config.players) {
    $folder = [IO.FileInfo]::new($file).Directory.Parent
    $games["$($games.Count+1) · $($folder.Name)"] = $folder.FullName
}
$config | Add-Member -NotePropertyName games -NotePropertyValue ([pscustomobject]$games) -Force
. "$PSScriptRoot/services.ps1"
$prefFile = Join-Path $PSScriptRoot 'preferences.json'
$script:backup = $false
$script:showFrames = $true
$script:showStatus = $true
$script:highContrast = $false
$script:alwaysFull = $false
if (Test-Path $prefFile) {
    try {
        $prefs = Get-Content $prefFile -Raw | ConvertFrom-Json
        $script:language = [Math]::Clamp([int]$prefs.language,0,2)
        $script:backup = $prefs.backup -eq $true
        $script:showStatus = $prefs.showStatus -ne $false
        $script:showFrames = $prefs.showFrames -ne $false
        $script:alwaysFull = $prefs.full -eq $true
        $script:highContrast = $prefs.contrast -eq $true
        $script:focusStory = $prefs.focusStory -eq $true
    } catch {}
}
$frameBar.Visible = $script:showFrames
$status.Visible = $script:showStatus
function Save-Options {
    if ($Test) { return }
    try {
        $pref = @{language=$script:language; backup=$script:backup; showFrames=$script:showFrames; showStatus=$script:showStatus; full=$script:alwaysFull; contrast=$script:highContrast}
        $pref.focusStory = $script:focusStory
        [IO.File]::WriteAllText("$prefFile.tmp",($pref | ConvertTo-Json))
        [IO.File]::Move("$prefFile.tmp",$prefFile,$true)
    } catch { $script:warning = '偏好未能保存，请检查目录权限' }
}
function Invoke-PanelAction([string]$key) {
    switch ($key) {
        Escape {
            if ($script:page) { Select-Panel '' }
            elseif ($form.FormBorderStyle -eq 'None') { Switch-FullScreen }
            else { $form.Close() }
        }
        F1 { Select-Panel help }
        F2 { Select-Panel history }
        F3 { Select-Panel saves }
        F8 { $script:showFrames = !$script:showFrames; $frameBar.Visible=$script:showFrames; Save-Options }
        F11 { Switch-FullScreen }
        H { $script:showStatus = !$script:showStatus; $status.Visible=$script:showStatus; Save-Options }
        R { Request-AudioRefresh }
        Restart { Reset-Listen }
        L { $script:language = ($script:language+1)%3; Save-Options }
        C { $script:highContrast = !$script:highContrast; Save-Options }
        D { $script:focusStory = !$script:focusStory; Save-Options }
        B {
            $path = Join-Path $PSScriptRoot '私人备份'
            if (Test-Path -LiteralPath $path) { Start-Process explorer.exe -ArgumentList ('"'+$path+'"') -WindowStyle Normal }
        }
        Manual { Start-Process notepad.exe -ArgumentList ('"'+$PSScriptRoot+'\README.md"') -WindowStyle Normal }
        Diagnose { Start-Process -FilePath (Join-Path $PSScriptRoot '一键自检.cmd') -WorkingDirectory $PSScriptRoot -WindowStyle Normal }
        Backup { $script:backup = !$script:backup; Save-Options }
        AutoFull { $script:alwaysFull = !$script:alwaysFull; Save-Options }
        Up { Scroll-History 1 }
        Down { Scroll-History -1 }
        Home { $script:historyOffset = 0 }
        Clear { $script:recent = @(); $script:historyOffset = 0 }
        Quit { $form.Close() }
        { $_ -in 'Oemplus','Add','OemMinus','Subtract','D0','NumPad0' } {
            $step = if ($_ -in 'Add','Oemplus') { 10 } else { -10 }
            $script:zoom = if ($_ -in 'D0','NumPad0') { 100 } else { [Math]::Clamp([int]($script:zoom+$step),70,160) }
            if (!$Test) { Set-Content -LiteralPath $zoomFile -Value $script:zoom -ErrorAction SilentlyContinue }
        }
    }
    if (!$form.IsDisposed) { $caption.Invalidate() }
}
$form.Add_KeyDown({
    $key = $_.KeyCode.ToString()
    if ($_.Control -and $key -eq 'R') { $key='Restart' }
    Invoke-PanelAction $key
})
$form.Add_MouseWheel({ if ($_.Delta -gt 0) { Scroll-History 1 } else { Scroll-History -1 } })
$menu=[Windows.Forms.ContextMenuStrip]::new()
$menu.Font=[Drawing.Font]::new('Microsoft YaHei UI',10)
foreach ($pair in @(
    'F1|使用与自检     F1','F2|对白回看     F2','Clear|清空回看记录','F3|各版本存档与性能     F3','B|打开备份位置     B','Backup|自动备份存档',
    '-','D|剧情专注模式     D','L|切换语言     L','Add|放大字号     +','Subtract|缩小字号     −','C|深色高对比背景     C',
    'F8|帧率栏     F8','H|状态栏     H','F11|切换全屏     F11','AutoFull|启动时全屏',
    '-','R|重新连接音频     R','Restart|重启字幕识别     Ctrl+R','Diagnose|运行一键自检','Manual|打开离线说明书','Quit|退出字幕工具'
)) {
    if ($pair -eq '-') { $menu.Items.Add([Windows.Forms.ToolStripSeparator]::new())|Out-Null;continue }
    $id,$label=$pair.Split('|')
    $item=$menu.Items.Add($label)
    $item.Name=$id
    $item.Add_Click({param($sender,$e) Invoke-PanelAction $sender.Name})
}
$menu.Add_Opening({
    $menu.Items['Backup'].Checked=$script:backup
    $menu.Items['C'].Checked=$script:highContrast
    $menu.Items['D'].Checked=$script:focusStory
    $menu.Items['F8'].Checked=$script:showFrames
    $menu.Items['H'].Checked=$script:showStatus
    $menu.Items['AutoFull'].Checked=$script:alwaysFull
})
$form.ContextMenuStrip=$menu
$caption.ContextMenuStrip=$menu
$timer.Add_Tick({
    $now = [Environment]::TickCount64
    if (!$Test -and $now -ge $script:nextFrameRead) {
        $script:nextFrameRead = $now + 2000
        Update-FrameBar
    }
    if (!$Test -and $now -ge $script:nextCheck) {
        $script:nextCheck = $now + 3000
        $current = Get-AudioEndpoint
        if ($current -ne $script:endpoint) {
            $script:endpoint = $current
            Request-AudioRefresh
        }
    }
    Step-Media $now
    if ($script:reports.Count -and ($now - $script:reports[0].at) -gt 18000) {
        $script:reports = @()
        $script:details = ''
        $caption.Invalidate()
    }
    foreach ($worker in @($script:workers.Values)) { Read-WorkerEvents $worker $now }
    if (!$Test -and $now -ge $script:nextFooter) {
        $script:nextFooter = $now + 1000
        Refresh-Footer $now
    }
    if ($Test -and $now -gt $script:deadline) { $script:failed=$true; $form.Close() }
})
try {
    $script:deadline=[Environment]::TickCount64+60000
    if (!$Test -and $games.Count) { Start-LocalWorker save_guard }
    elseif (!$games.Count) { $script:guardState='仅音频模式' }
    Start-LocalWorker listen
    $timer.Start()
    if ($Test) { $form.Opacity = 0; $form.ShowInTaskbar = $false }
    elseif ($script:alwaysFull) { Switch-FullScreen }
    [Windows.Forms.Application]::Run($form)
    if ($Test) {
        if ($script:failed -or !$script:count -or !$script:device) { throw "音频测试未通过 $script:warning" }
        Write-Output "设备已连接   通道 $script:count   音频包 $script:packets   $script:device"
        if (!$script:packets) { Write-Output '未收到播放数据，静音时可能正常。可播放游戏声音后重测。' }
    }
} catch {
    if ($Test) { throw }
    [Windows.Forms.MessageBox]::Show($_.Exception.Message, '副屏字幕') | Out-Null
} finally {
    $timer.Dispose()
    foreach ($worker in @($script:workers.Values)) { Stop-LocalWorker $worker }
    $menu.Dispose()
    $form.Dispose()
    if (!$Test) { $instance.Dispose() }
}
