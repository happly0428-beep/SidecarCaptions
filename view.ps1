$script:story = $null; $script:broadcast = @()
$script:reports = @()
$script:song = $null
$script:details = ''
$script:scrollStart = 0L
$script:scrolling = $false
$script:dialogue = @()
$script:language = 0
$script:clearSongAt = 0L
$script:clearRadioAt = 0L
$script:radioLevel = 0.0
$script:musicLevel = 0.0
$script:lastFrame = 0L
$script:voices = @{}
foreach ($lane in 'story','npc') {
    $script:voices[$lane] = @{ key=''; pending=''; due=0L; clear=0L; level=0.0; rows=@() }
}
$script:mediaSpace = 0.0
$script:mediaUntil = 0L
$script:focusStory = $false
$script:storySpace = 0.0
$script:otherSpace = 0.0
$opacity = 1.0

function Get-TextKey($text) {
    return ([string]$text -replace '^[^：:\r\n]{1,10}[：:]','' -replace '[^\p{L}\p{N}]','').ToLowerInvariant()
}
function Test-SameLine($a,$b) {
    if (!$a -or !$b) { return $false }
    foreach ($lang in 'en','zh') {
        $key = Get-TextKey $a.$lang
        if (!$key) { continue }
        foreach ($line in ([string]$b.$lang -split "\n")) {
            if ($key -eq (Get-TextKey $line)) { return $true }
        }
    }
    return $false
}

function Queue-Dialogue($lane,$rows,$now) {
    $v = $script:voices[$lane]
    if (!$rows.Count) {
        $v.pending = ''
        if (!$v.clear) {
            $hold = if ($lane -eq 'story') { [Math]::Clamp(1600+([string]$script:story.en).Length*18,1900,3700) } else { 2300 }
            $v.clear = $now + $hold
        }
        return
    }
    $v.clear = 0L
    $key = ($rows | ForEach-Object { if ($_.en) { $_.en.Trim() } else { $_.zh } }) -join "|"
    if ($key -eq $v.key) {
        $v.pending = ''
        if ($lane -eq 'npc' -and $script:dialogue[0].predicted -and !$rows[0].predicted) {
            $script:dialogue = $rows
        }
        # OCR may lose just the Chinese half on an uncertain frame.
        if ($lane -eq 'story' -and $rows[0].zh -and !$script:story.zh) {
            $script:story = $rows[0]
            $caption.Invalidate()
        }
        return
    }
    if ($key -ne $v.pending) { $v.due = $now + $(if ($lane -eq 'story') { 55 } else { 115 }) }
    $v.pending = $key
    $v.rows = $rows
    $timer.Interval = 30
}

function Step-Media($now) {
    $delta = [Math]::Clamp(($now-$script:lastFrame)/380.0, 0.0, .25)
    $script:lastFrame = $now
    $musicOn = $script:song.title -and (!$script:clearSongAt -or $now -lt $script:clearSongAt)
    $radioOn = $script:broadcast.Count -and (!$script:clearRadioAt -or $now -lt $script:clearRadioAt)
    $oldM = $script:musicLevel
    $oldR = $script:radioLevel
    $script:musicLevel = [Math]::Clamp($oldM + $(if ($musicOn) {$delta} else {-$delta}),0.0,1.0)
    $script:radioLevel = [Math]::Clamp($oldR + $(if ($radioOn) {$delta} else {-$delta}),0.0,1.0)
    if (!$musicOn -and !$script:musicLevel) { $script:song = $null; $script:clearSongAt = 0 }
    if (!$radioOn -and !$script:radioLevel) { $script:broadcast = @(); $script:clearRadioAt = 0 }
    $moving = $oldM -ne $script:musicLevel -or $oldR -ne $script:radioLevel
    if ($musicOn -or $radioOn) { $script:mediaUntil = $now + 3000 }
    $before = $script:mediaSpace
    $script:mediaSpace = if ($now -lt $script:mediaUntil) { 1.0 } else { [Math]::Max(0.0,$before-$delta*.6) }
    $moving = $moving -or $before -ne $script:mediaSpace
    foreach ($lane in 'story','npc') {
        $v = $script:voices[$lane]
        if ($v.pending -and $now -ge $v.due) {
            $v.previous = $null
            if ($v.key -and $v.level -gt 0) {
                if ($lane -eq 'story') {
                    if (!(Test-SameLine $script:story $v.rows[0]) -and !(Test-SameLine $v.rows[0] $script:story)) {
                        $v.previous = $script:story
                    }
                } elseif ($script:dialogue.Count -eq 1 -and $v.rows.Count -eq 1) {
                    $prior = $script:dialogue[0]
                    $nextLine = $v.rows[0]
                    $shared = @($prior.topics | Where-Object { $_ -and $_ -in $nextLine.topics })
                    if (!$prior.predicted -and (($prior.clip -and $prior.clip -eq $nextLine.clip) -or $shared.Count)) {
                        $v.previous = $prior
                    }
                }
            }
            if ($lane -eq 'story') { $script:story = $v.rows[0] }
            else { $script:dialogue = $v.rows }
            foreach ($spoken in $v.rows) {
                if ($lane -eq 'story') { Remember-Caption '剧情' $spoken }
                else { Remember-Caption '路人' $spoken }
            }
            $v.key = $v.pending
            $v.pending = ''
            $moving = $true
        }
        $old = $v.level
        if ($v.clear -and $now -ge $v.clear) {
            $v.level = [Math]::Max(0.0,$old-$delta)
            if (!$v.level) {
                if ($lane -eq 'story') { $script:story = $null } else { $script:dialogue = @() }
                $v.key = ''
                $v.previous = $null
                $v.clear = 0L
            }
        } elseif ($v.key) { $v.level = [Math]::Min(1.0,$old+$delta*2) }
        if ($old -ne $v.level -or $v.pending) { $moving = $true }
    }
    $solo = $script:story -and $script:focusStory
    $streetRows = @($script:dialogue | Where-Object { !(Test-SameLine $_ $script:story) })
    $other = !$solo -and ($script:reports.Count -or $streetRows.Count)
    $media = !$solo -and $script:mediaSpace
    $target = if (!$script:story) { 0.0 } elseif ($other -and $media) { .45 } elseif ($other) { .62 } elseif ($media) { .60 } else { 1.0 }
    $rest = if (!$other) { 0.0 } elseif ($media) { if ($script:story) { .27 } else { .44 } } else { 1.0-$target }
    foreach ($slot in 'storySpace','otherSpace') {
        $old = if ($slot -eq 'storySpace') { $script:storySpace } else { $script:otherSpace }
        $goal = if ($slot -eq 'storySpace') { $target } else { $rest }
        $next = if (!$old -or !$goal) { $goal } else { $old+[Math]::Clamp([double]($goal-$old),-$delta,$delta) }
        if ($next -ne $old) { $moving = $true }
        if ($slot -eq 'storySpace') { $script:storySpace=$next } else { $script:otherSpace=$next }
    }
    $scroll = $script:scrolling
    $script:scrolling = $scroll -and ($now-$script:scrollStart -lt 360)
    $timer.Interval = if ($moving -or $script:scrolling) { 30 } else { 100 }
    if ($moving -or $scroll) { $caption.Invalidate() }
}


function Update-SubtitleView($message) {
    $now = [Environment]::TickCount64
    switch ($message.kind) {
        'music' {
            $next = $message.song
            if (!$next.title) {
                if (!$script:clearSongAt) { $script:clearSongAt = $now + 1450 }
                return
            }
            $script:clearSongAt = 0
            $next | Add-Member -NotePropertyName rows -NotePropertyValue @(
                $next.cues | Where-Object { $_ -and ($_.translation -or $_.original) } |
                    Sort-Object { [int]$_.index } -Unique
            ) -Force
            $center = if ($null -ne $next.center) { $next.center } else { $next.current_index }
            $slot = [array]::IndexOf(@($next.rows | ForEach-Object { $_.index }), $center)
            if ($slot -lt 0) { $slot = [int][Math]::Floor($next.rows.Count/2) }
            $next | Add-Member -NotePropertyName slot -NotePropertyValue $slot -Force
            if (!$next.audio_id -or $next.audio_id -ne $script:song.audio_id) {
                $script:scrolling = $false
            } elseif ($slot -gt 0 -and $script:song.rows.Count -and
                      $next.rows[$slot-1].index -eq $script:song.rows[$script:song.slot].index) {
                $script:scrollStart = $now
                $script:scrolling = $true
                $timer.Interval = 25
            }
            $script:song = $next
        }
        'speech' {
            Queue-Dialogue npc @($message.npc | Where-Object { $_ }) $now
            $incoming = @($message.radio | Where-Object { $_ })
            if ($incoming.Count) {
                foreach ($part in $incoming) { Remember-Caption '电台' $part }
                $script:broadcast = $incoming
                $script:clearRadioAt = 0
            } elseif (!$script:clearRadioAt -and $script:broadcast.Count) {
                $script:clearRadioAt = $now + 850
            }
        }
        'story' {
            Queue-Dialogue story @(if ($message.zh -or $message.en) { $message }) $now
        }
        'dispatch' {
            $script:details = (@($message.place,$message.movement) | Where-Object { $_ }) -join '    /    '
            if ($message.reset) { $script:details = '' }
        }
        'police' {
            $line = if ($message.zh) { $message.zh } else { $message.en }
            foreach ($old in $script:reports) {
                if ($old.line -eq $line) { return }
                if ($line.StartsWith($old.line) -and $old.line.Length -ge 3 -and $now - $old.at -lt 4000) {
                    $old.line = $line
                    $old.data = $message
                    $old.at = $now
                    $caption.Invalidate()
                    return
                }
            }
            $entry = [pscustomobject]@{line=$line;data=$message;at=$now;time=(Get-Date -Format 'HH:mm:ss')}
            $script:reports = @(@($entry) + $script:reports | Select-Object -First 3)
            Remember-Caption '警情' $message
        }
    }
    $caption.Invalidate()
}

function Draw-LineBox($value, $x, $y, $width, $height, $size, $color, $bold=$false) {
    if (!$value -or $height -le 0 -or $width -le 0) { return }
    $style = if ($bold) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular }
    $brush = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb([int](255*$opacity),[Drawing.ColorTranslator]::FromHtml($color)))
    $box = [Drawing.RectangleF]::new($x,$y,$width,$height)
    $pixels = [Math]::Max(12.0, $size * $scale)
    do {
        $font = [Drawing.Font]::new('Microsoft YaHei UI',[single]$pixels,$style,[Drawing.GraphicsUnit]::Pixel)
        $measure = $g.MeasureString([string]$value,$font,[int]$width,$fmt)
        if ($measure.Height -le $height -or $pixels -le 12) { break }
        $font.Dispose()
        $pixels -= 2
    } while ($true)
    $g.DrawString([string]$value,$font,$brush,$box,$fmt)
    $brush.Dispose()
    $font.Dispose()
}

function Draw-Cue($zh,$en,$y,$height,$size,$accent,$secondary) {
    $size *= $script:zoom / 100.0
    if ($script:language -eq 1 -and $zh) { $en = '' }
    if ($script:language -eq 2 -and $en) { $zh = '' }
    if ($zh -and $en -and $zh -ne $en) {
        $fmt.LineAlignment = 'Far'
        Draw-LineBox $zh $margin $y $contentWidth ($height*.55) $size $accent $true
        $fmt.LineAlignment = 'Near'
        Draw-LineBox $en $margin ($y+$height*.55+4) $contentWidth ($height*.45-4) ($size*.74) $secondary
        $fmt.LineAlignment = 'Center'
    } else {
        $single = if ($zh) { $zh } else { $en }
        Draw-LineBox $single $margin $y $contentWidth $height $size $accent $true
    }
}
function Draw-Context($cue,$y,$height) {
    if ($height -lt 56) {
        $text = if (($script:language -eq 2 -and $cue.en) -or !$cue.zh) { $cue.en } else { $cue.zh }
        Draw-LineBox $text $margin $y $contentWidth $height 27 '#ACB8D0'
    } else {
        Draw-Cue $cue.zh $cue.en $y $height 25 '#A0ABC8' '#8995AE'
    }
}

function Draw-Region($kind,$left,$top,$w,$h) {
    $save = $g.Save()
    try {
        $g.TranslateTransform([single]$left,[single]$top)
        $area = $h
        $scale = [Math]::Min(1.45,[Math]::Min($w/1050.0,$h/540.0))
        $margin = $w*.055
        $contentWidth = $w - 2*$margin
        $fmt.Alignment = 'Near'
        $g.SetClip([Drawing.RectangleF]::new(0,0,$w,$h))
        $opacity = 1.0
        if ($kind -in 'story','npc') {
            $opacity = if ($script:failed) { 1.0 } else { $script:voices[$kind].level }
            $scale = [Math]::Min(1.5,[Math]::Min($w/1130.0,$h/265.0))
        }
        if ($kind -in 'police','media') { $scale = [Math]::Min(1.35,[Math]::Min($w/1080.0,[Math]::Max(.59,$h/395.0))) }
        if ($kind -eq 'police') {
            if ($area -lt 145) {
                $entry = $script:reports[0]
                Draw-LineBox "警用电台  $($entry.time)  $script:details" $margin 0 ($contentWidth*.26) $area 26 '#77D7FF' $true
                $margin += $contentWidth*.28
                $contentWidth *= .72
                Draw-Cue $entry.data.zh $entry.data.en 0 $area 46 '#FFFFFF' '#BAD2ED'
                return
            }
            Draw-LineBox '警用电台   /   DISPATCH' $margin 0 ($contentWidth*.4) ($area*.13) 29 '#77D7FF' $true
            Draw-LineBox $script:details ($margin+$contentWidth*.4) 0 ($contentWidth*.6) ($area*.13) 28 '#F9CA85'
            if ($area -lt 325) {
                $limit = [Math]::Min($script:reports.Count,[int][Math]::Max(1.0,[Math]::Floor($area/76)))
                $row = $area*.84/$limit
                for ($i=0; $i -lt $limit; $i++) {
                    $entry = $script:reports[$i]
                    $y = $area*.14+$i*$row
                    Draw-LineBox $entry.time $margin $y ($contentWidth*.21) $row 22 '#80D3FF'
                    $m = $margin
                    $cw = $contentWidth
                    $margin += $cw*.22
                    $contentWidth *= .78
                    $ink = if (!$i) { '#FFFFFF' } else { '#A2B6CD' }
                    Draw-Cue $entry.data.zh $entry.data.en $y $row 42 $ink '#9BB8D4'
                    $margin = $m
                    $contentWidth = $cw
                }
                return
            }
            $offset = $area*.14
            for ($i=0; $i -lt $script:reports.Count; $i++) {
                $entry = $script:reports[$i]
                $row = if ($i -eq 0) { $area*.35 } else { $area*.245 }
                $ink = if ($i -eq 0) { '#FFFFFF' } else { '#A2B6CD' }
                $bar = if ($i -eq 0) { [Drawing.Brushes]::Coral } else { [Drawing.Brushes]::SteelBlue }
                $g.FillRectangle($bar,[int]($margin-22),[int]$offset,5,[int]($row*.92))
                Draw-LineBox $entry.time $margin $offset $contentWidth ($row*.21) 20 '#80D3FF'
                $size = if ($i -eq 0) { 54 } else { 36 }
                Draw-Cue $entry.data.zh $entry.data.en ($offset+$row*.21) ($row*.70) $size $ink '#9BB8D4'
                $offset += $row
            }
        }
        if ($kind -eq 'media') {
            # One stable radio surface. When the DJ talks over a track, give
            # speech a separate band instead of splitting the entire screen.
            $m = $script:musicLevel
            $r = $script:radioLevel
            $song = $script:song
            $area = $h*(1.0-.36*$r)
            $radioTop = $h*.64*$m
            if ($r -gt 0 -and $m -gt 0) {
                $area = $h*$m/($m+.5625*$r)
                $radioTop = $area
            }
            if ($m -gt 0 -and $song.title -and $area -gt 40) {
                $opacity = $m
                $title = (@($song.title,$song.artist) | Where-Object { $_ }) -join '   ·   '
                $fmt.Alignment = 'Center'
                Draw-LineBox "音乐   ·   $title" $margin 0 $contentWidth ($area*.14) 31 '#FFBDD4' $true
                $step = $area*.28
                $shift = if ($script:scrolling) {
                    [Math]::Pow([Math]::Clamp(1.0-($now-$script:scrollStart)/360.0,0.0,1.0),3.0)
                } else { 0.0 }
                $saved = $g.Save()
                $g.SetClip([Drawing.RectangleF]::new(0,$area*.14,$w,$area*.86))
                for ($i=0; $i -lt $song.rows.Count; $i++) {
                    $cue = $song.rows[$i]
                    $y = $area*.43 + ($i-$song.slot+$shift)*$step
                    $lineState = $g.Save()
                    $g.IntersectClip([Drawing.RectangleF]::new(0,$y,$w,$step*.98))
                    if ($i -eq $song.slot -and $song.current_index -ge 0) {
                        Draw-Cue $cue.translation $cue.original $y ($step*.96) 65 '#FFFFFF' '#F8D5E5'
                    } else {
                        Draw-Cue $cue.translation $cue.original $y ($step*.96) 40 '#C9B9D3' '#AFA7C4'
                    }
                    $g.Restore($lineState)
                }
                $g.Restore($saved)
            }
            if ($r -gt 0 -and $script:broadcast.Count -and ($h-$radioTop) -gt 36) {
                $opacity = $r
                $band = $h-$radioTop
                $g.SetClip([Drawing.RectangleF]::new(0,$radioTop,$w,$band))
                $fmt.Alignment = 'Near'
                Draw-LineBox '电台节目' $margin $radioTop $contentWidth ($band*.2) 30 '#FFD184' $true
                $fmt.Alignment = 'Center'
                $row = $band*.76/$script:broadcast.Count
                for ($i=0; $i -lt $script:broadcast.Count; $i++) {
                    $item = $script:broadcast[$i]
                    Draw-Cue $item.zh $item.en ($radioTop+$band*.2+$i*$row) $row 52 '#FFFFFF' '#FFE0B8'
                }
            }
        }
        if ($kind -in 'story','npc') {
            $fmt.Alignment = 'Center'
            $label,$accent = if ($kind -eq 'story') { '剧情对白','#74EBD8' } else { '街头对白','#C7B6FF' }
            $items = @(if ($kind -eq 'story') { $script:story } else { $street })
            $voice = $script:voices[$kind]
            if ($kind -eq 'story' -and $items[0].turns.Count -eq 2) { $items = @($items[0].turns) }
            if ($kind -eq 'npc' -and $items[0].predicted) { $label = '对白推测' }
            $topPad = [Math]::Max(0.0,($h-425)*.29)
            $head = [Math]::Min($h*.21,58.0*$scale)
            $center = $w*.5
            $gap = [Math]::Max(44.0,78*$scale)
            $rule = [Drawing.Pen]::new([Drawing.Color]::FromArgb([int](85*$opacity),[Drawing.ColorTranslator]::FromHtml($accent)),1)
            $g.DrawLine($rule,[single]($w*.13),[single]($topPad+$head*.5),[single]($center-$gap),[single]($topPad+$head*.5))
            $g.DrawLine($rule,[single]($center+$gap),[single]($topPad+$head*.5),[single]($w*.87),[single]($topPad+$head*.5))
            $rule.Dispose()
            Draw-LineBox $label $margin $topPad $contentWidth $head 25 $accent $true
            $body = ($h-2*$topPad-$head)*.95
            $startY = $topPad+$head
            if ($items.Count -eq 1 -and $body -ge 152) {
                $past = $voice.previous
                $future = $items[0].upcoming
                $side = $body*.205
                if ($past) {
                    Draw-Context $past $startY $side
                }
                if ($future) {
                    Draw-Context $future ($startY+$body-$side) $side
                }
                $startY += $side
                $body -= 2*$side
            }
            $row = $body/$items.Count
            for ($i=0; $i -lt $items.Count; $i++) {
                Draw-Cue $items[$i].zh $items[$i].en ($startY+$i*$row) $row 53 '#FFFFFF' '#CBD9F2'
            }
        }
    } finally { $g.Restore($save) }
}

$caption.Add_Paint({
    param($panel,$paint)
    $g = $paint.Graphics
    $w = $panel.ClientSize.Width
    $h = $panel.ClientSize.Height
    if ($w -lt 80 -or $h -lt 80) { return }
    $wash = [Drawing.Drawing2D.LinearGradientBrush]::new($panel.ClientRectangle,[Drawing.Color]::FromArgb(68,40,91),[Drawing.Color]::FromArgb(10,48,62),65.0)
    $blend = [Drawing.Drawing2D.ColorBlend]::new(3)
    $blend.Colors = @([Drawing.Color]::FromArgb(68,40,91),[Drawing.Color]::FromArgb(24,30,57),[Drawing.Color]::FromArgb(10,48,62))
    $blend.Positions = [single[]]@(0,.56,1)
    $wash.InterpolationColors = $blend
    $g.FillRectangle($wash,$panel.ClientRectangle)
    $wash.Dispose()
    if ($script:highContrast) { $g.Clear([Drawing.Color]::FromArgb(6,10,18)) }
    $fmt = [Drawing.StringFormat]::new()
    $fmt.LineAlignment = 'Center'
    $fmt.Trimming = 'EllipsisCharacter'
    $now = [Environment]::TickCount64
    $live = $script:story -or $script:dialogue.Count -or $script:reports.Count -or $script:musicLevel -or $script:radioLevel
    if ($live) { $script:lastContent = $now }
    if ($script:page -or (!$script:activeBranch -and !$live -and ($now-$script:lastContent) -gt 12000)) {
        try { Draw-Panel $script:page } finally { $fmt.Dispose() }
        return
    }
    $street = @($script:dialogue | Where-Object { !(Test-SameLine $_ $script:story) })
    $solo = $script:story -and $script:focusStory
    $storyHeight = $h*$script:storySpace
    $secondary = [Math]::Min($h-$storyHeight,$h*$script:otherSpace)
    $mediaHeight = $h-$storyHeight-$secondary
    if (!$solo -and $mediaHeight -gt 35 -and ($script:musicLevel -or $script:radioLevel)) {
        Draw-Region media 0 0 $w $mediaHeight
    }
    $lanes = @(
        if ($script:reports.Count) { 'police' }
        if ($street.Count) { 'npc' }
    )
    if (!$solo -and $lanes.Count -and $secondary -gt 1) {
        $start = $mediaHeight
        $height = $secondary/$lanes.Count
        for ($i=0; $i -lt $lanes.Count; $i++) {
            Draw-Region $lanes[$i] 0 ($start+$i*$height) $w $height
        }
    }
    if ($script:story -and $storyHeight -gt 1) { Draw-Region story 0 ($h-$storyHeight) $w $storyHeight }
    $fmt.Dispose()
})
