# SPDX-License-Identifier: GPL-3.0-only
function Read-FrameSummary([string]$path, [datetime]$start, [datetime]$now) {
    $stream = [IO.File]::Open($path,'Open','Read','ReadWrite, Delete')
    try {
        $offset = [Math]::Max(0L,$stream.Length-65536L)
        $stream.Position = $offset
        $reader = [IO.StreamReader]::new($stream)
        try {
            if ($offset) { $null = $reader.ReadLine() }
            $text = $reader.ReadToEnd() -replace '\x1B\[[0-9;]*m',''
        } finally { $reader.Dispose() }
    } finally { $stream.Dispose() }
    $base = $shown = $frame = $memory = $queue = $null
    $pressure = $false
    $cutoff = $now.AddSeconds(-16)
    foreach ($line in $text.Split("`n")) {
        if ($line -notmatch '^([0-9T:.\-]+Z)\s+.*larp_gpu::(?:host|dlssfg):\s+(.*)$') { continue }
        $entry = $Matches[2]
        $when = [DateTimeOffset]::Parse($Matches[1],[cultureinfo]::InvariantCulture).UtcDateTime
        if ($when -lt $start -or $when -lt $cutoff -or $when -gt $now.AddSeconds(1)) { continue }
        if ($entry -match '^([\d.]+) fps, ([\d.]+) ms/frame') {
            $base = $Matches[1]; $frame = $Matches[2]
            $sample = $when.Ticks
        } elseif ($entry -match '^frame generation shown: ([\d.]+) pictures/s') {
            $shown = "$($Matches[1]) FPS"
        } elseif ($entry -match '^frame generation: off') {
            $shown = '关闭'
        } elseif ($entry -match "card's own in use (\d+) MB of a budget of (\d+) MB") {
            $memory = "$($Matches[1]) / $($Matches[2]) MB"
            $pressure = [int]$Matches[1] -ge .96*[int]$Matches[2] -and [int]$Matches[2] -gt 0
        } elseif ($entry -match 'pipelines since .*? (\d+) queued') {
            $queue = [int]$Matches[1]
        }
    }
    if (!$base) { return }
    if (!$shown) { $shown = '—' }
    $summary = "基础  $base FPS    ·    帧生成后  $shown    ·    $frame ms"
    if ($memory) { $summary += "    ·    显存 / 预算  $memory" }
    if ($queue -gt 50) { $summary += "    ·    排队管线  $queue" }
    [pscustomobject]@{text=$summary; fps=[double]$base; sample=$sample; pressure=$pressure}
}

function Update-FrameBar {
    $value = '等待游戏启动'
    $active = ''
    $stats = $null
    $game = $null
    try {
        $game = Get-Process -Name larp -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -and $_.MainWindowHandle } |
            Sort-Object StartTime -Descending | Select-Object -First 1
        if ($game) {
            $root = [IO.Directory]::GetParent($game.Path).Parent.FullName
            foreach ($property in $config.games.PSObject.Properties) {
                if ([IO.Path]::GetFullPath($property.Value) -eq $root) { $active = $property.Name }
            }
            $value = '等待帧率数据'
            if ($active) {
                $stats = Read-FrameSummary (Join-Path $root 'logs/play.log.err') $game.StartTime.ToUniversalTime() ([datetime]::UtcNow)
            } else { $value = '请运行 Setup.cmd 登记游戏目录' }
        }
    } catch { $value = '等待帧率日志' }
    if ($game.Id -ne $script:sessionID -or !$stats) {
        $script:samples = @()
        $script:sessionID = $game.Id
    }
    $script:activeBranch = $active
    $script:advice = ''
    if ($stats) {
        $value = $stats.text
        if (!$script:samples.Count -or $stats.sample -ne $script:samples[-1].sample) {
            $script:samples = @(($script:samples + $stats) | Select-Object -Last 60)
        }
        if ($script:samples.Count -ge 3) {
            $last = $script:samples[-3..-1]
            if (@($last | Where-Object fps -lt 18).Count -eq 3) {
                $script:advice = '连续低帧'
            }
            if (@($last | Where-Object pressure).Count -eq 3) {
                $script:advice += '  显存接近预算'
            }
        }
    }
    $script:performanceText = $value
    $frameBar.ForeColor = if ($script:advice) { [Drawing.Color]::PeachPuff } else { [Drawing.Color]::Aquamarine }
    $frameBar.Text = "$active   $value   $script:advice".Trim()
}
