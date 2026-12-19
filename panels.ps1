# Local-only views. Coordinates are relative to a 1440 x 800 design surface.
$script:page = ''
$script:recent = @()
$script:historyOffset = 0
$script:saves = @()
$script:samples = @()
$script:activeBranch = ''
$script:guardState = '读取存档信息中'
$script:lastContent = 0L
$script:audioState = '正在载入'

function Remember-Caption($source,$line) {
    if (!$line -or (!$line.zh -and !$line.en) -or $line.predicted) { return }
    $last = $script:recent[0]
    if ($last -and $last.zh -eq $line.zh -and $last.en -eq $line.en) { return }
    $entry = [pscustomobject]@{source=$source; zh=$line.zh; en=$line.en; time=(Get-Date -Format 'HH:mm:ss')}
    $script:recent = @(@($entry) + $script:recent | Select-Object -First 80)
    if ($script:page -eq 'history' -and $script:historyOffset -gt 0) {
        $script:historyOffset = [Math]::Min($script:recent.Count-1,$script:historyOffset+1)
    }
}
function Select-Panel($next) {
    $script:page = if ($script:page -eq $next) { '' } else { $next }
    $script:historyOffset = 0
    $caption.Invalidate()
}
function Scroll-History([int]$amount) {
    if ($script:page -eq 'history') {
        $script:historyOffset = [Math]::Clamp([int]($script:historyOffset+$amount),0,[Math]::Max(0,$script:recent.Count-5))
        $caption.Invalidate()
    }
}
function Draw-Panel($mode) {
    $saved = $g.Save()
    $scale = 1.0
    $opacity = 1.0
    $white='#F7F6FF';$blue='#B4C7E8';$mint='#7CECD2';$gold='#FFCC96'
    $g.SmoothingMode = 'AntiAlias'
    $factor = [Math]::Min($w/1440.0,$h/800.0)
    $g.TranslateTransform([single](($w-1440*$factor)/2),[single](($h-800*$factor)/2))
    $g.ScaleTransform([single]$factor,[single]$factor)
    $fmt.Alignment = 'Near'
    $pen = [Drawing.Pen]::new([Drawing.Color]::FromArgb(48,194,211,250),1.4)
    $tint = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(23,131,251,233))
    try {
        $g.DrawLine($pen,80,100,1360,100)
        foreach ($i in 0..6) {
            $radius = @(6,12,19,10,16,9,5)[$i]
            $g.FillRectangle([Drawing.Brushes]::Aquamarine,82+8*$i,62-$radius,4,2*$radius)
        }
        Draw-LineBox 'S I D E C A R    /    C A P T I O N S' 160 37 650 50 20 $white $true
        $fmt.Alignment='Far'
        Draw-LineBox (Get-Date -Format 'MM.dd    HH:mm') 825 37 530 50 25 $blue
        $fmt.Alignment='Near'
        if ($mode -eq 'help') {
            Draw-LineBox '使用与自检' 78 117 700 80 44 $white $true
            Draw-LineBox '副屏窗口获得焦点后使用快捷键' 778 127 580 58 23 $blue
            $rows = @(
                @('F1   /   F2   /   F3','帮助、对白回看、存档与性能'),
                @('F8   /   H','显示或隐藏帧率栏、状态栏'),
                @('F11   /   D','切换全屏、剧情专注模式'),
                @('L   /   +  −  0','切换字幕语言、调整或重置字号'),
                @('R   /   Ctrl + R','重新连接音频、重启识别服务'),
                @('B   /   右键','打开本地备份、更多选项'),
                @('Esc','返回字幕、退出全屏、关闭窗口')
            )
            $y = 215
            foreach ($pair in $rows) {
                Draw-LineBox $pair[0] 80 $y 241 61 23 $mint $true
                Draw-LineBox $pair[1] 330 $y 422 61 23 $white
                $y+=66
            }
            $g.FillRectangle($tint,778,214,580,465)
            Draw-LineBox "音频  ·  $script:audioState" 810 239 510 44 26 $mint $true
            Draw-LineBox "$script:device" 810 289 515 63 20 $blue
            Draw-LineBox "剧情  ·  $script:storyState" 810 360 505 65 24 $white $true
            Draw-LineBox "已加载 $script:count 个音频通道   /   本次匹配 $script:hitCount 次" 810 438 510 47 22 $blue
            Draw-LineBox $script:guardState 810 496 510 56 22 $blue
            Draw-LineBox '没有声音先按 R；剧情字幕需要游戏在前台，并开启游戏内简体中文字幕。' 810 563 510 93 21 $white
            $legend='F1  返回字幕      ·      右键打开菜单和离线说明书'
        } elseif ($mode -eq 'history') {
            Draw-LineBox '对白回看' 78 117 600 80 44 $white $true
            Draw-LineBox "本次会话  /  $($script:recent.Count) 条     ·     只在内存中保留" 761 127 594 58 23 $blue
            if (!$script:recent.Count) { Draw-LineBox '听到第一句对白后，这里会开始记录。' 83 275 1200 100 32 $blue }
            for ($i=0; $i -lt 5; $i++) {
                $item = $script:recent[$i+$script:historyOffset]
                if (!$item) {break}
                $y = 201+$i*101
                $g.DrawLine($pen,82,$y,1357,$y)
                Draw-LineBox $item.source 84 ($y+8) 166 42 23 $mint $true
                Draw-LineBox $item.time 84 ($y+50) 166 40 20 $blue
                Draw-LineBox $item.zh 264 ($y+4) 1080 47 27 $white $true
                Draw-LineBox $item.en 264 ($y+51) 1080 45 22 $blue
            }
            $legend='滚轮或 ↑ ↓  翻阅      ·      Home  回到最新      ·      F2  返回字幕'
        } elseif ($script:guardState -eq '仅音频模式') {
            Draw-LineBox '音频字幕' 80 232 1180 109 62 $white $true
            Draw-LineBox $script:audioState 84 360 1180 80 32 $mint
            Draw-LineBox $script:device 84 452 1180 95 26 $blue
            $legend='F1  帮助      ·      F2  回看      ·      R  重新连接      ·      右键  更多'
        } else {
            $ordered = @($script:saves | Sort-Object stamp -Descending)
            $featured = if ($script:activeBranch) { $ordered | Where-Object branch -eq $script:activeBranch | Select-Object -First 1 } else { $ordered[0] }
            $lead = if ($script:activeBranch) { "当前版本    /    $script:activeBranch" } else { '最近一次保存    /    等待游戏启动' }
            Draw-LineBox $lead 81 132 920 48 23 $mint $true
            $title = if ($featured.task) { $featured.task -replace '^\(自动保存\)\s*','' } else { '等待存档信息' }
            Draw-LineBox $title 76 185 830 99 61 $white $true
            $note = if ($featured.stamp) { $featured.branch + '    ·    ' + [datetimeoffset]::FromUnixTimeSeconds($featured.stamp).LocalDateTime.ToString('MM 月 dd 日   HH:mm:ss') } else { $script:guardState }
            Draw-LineBox $note 82 290 830 54 24 $blue
            if ($script:samples.Count -gt 1) {
                $prev=$null
                $linePen=[Drawing.Pen]::new([Drawing.Color]::Aquamarine,3)
                for ($i=0;$i -lt $script:samples.Count;$i++) {
                    $point=[Drawing.PointF]::new(930+420*$i/($script:samples.Count-1),295-[Math]::Min(144.0,$script:samples[$i].fps*2.0))
                    if ($prev) { $g.DrawLine($linePen,$prev,$point) }
                    $prev=$point
                }
                $linePen.Dispose()
                Draw-LineBox "基础 $($script:samples[-1].fps) FPS    /    最近 $($script:samples.Count) 次" 926 300 430 49 20 $blue
            } else {
                Draw-LineBox '本地存档保护' 930 167 420 60 30 $white $true
                Draw-LineBox $script:guardState 930 224 420 87 22 $mint
            }
            Draw-LineBox '游戏版本' 93 373 366 44 19 $blue
            Draw-LineBox '最新存档' 481 373 450 44 19 $blue
            Draw-LineBox '写入时间' 958 373 190 44 19 $blue
            Draw-LineBox '本地副本' 1177 373 190 44 19 $blue
            $y=424
            foreach ($row in $ordered | Select-Object -First 3) {
                if ($row.branch -eq $featured.branch) { $g.FillRectangle($tint,80,$y,1280,79) }
                $g.DrawLine($pen,80,$y,1360,$y)
                $ink = if ($row.status -eq '已备份') { $mint } else { $gold }
                $date = if ($row.stamp) { [datetimeoffset]::FromUnixTimeSeconds($row.stamp).LocalDateTime.ToString('MM.dd   HH:mm') } else { '—' }
                Draw-LineBox $row.branch 92 $y 370 79 26 $white $true
                Draw-LineBox $row.task 478 $y 458 79 24 $white
                Draw-LineBox $date 957 $y 209 79 23 $blue
                Draw-LineBox $row.status 1177 $y 175 79 22 $ink $true
                $y+=79
            }
            $legend='F1  帮助      ·      F2  回看      ·      F3  存档与性能      ·      B  打开备份      ·      右键  更多'
            if ($script:page -eq 'saves') { $legend='B  打开备份      ·      各版本独立保存，不同步进度      ·      F3  返回字幕' }
        }
        $g.DrawLine($pen,80,716,1360,716)
        Draw-LineBox $legend 80 730 1280 52 22 $blue
    } finally {
        $pen.Dispose()
        $tint.Dispose()
        $g.Restore($saved)
    }
}
