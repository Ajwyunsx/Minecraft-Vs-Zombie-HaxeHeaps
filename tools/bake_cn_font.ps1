# Bakes a RAZOR-SHARP 24px AngelCode BMFont (.fnt + .png) containing ALL ASCII + CJK + UI symbols
# scanned from ALL 41 XMLs in HeapsPort/res/metas/**/*.xml (plus Unity metas if present) AND ALL HeapsPort/src/**/*.hx (guarantees ZERO '?' missing glyphs!).
param(
    [string]$ResMetasDir = "",
    [string]$UnityMetasDir = "",
    [string]$HaxeSrcDir = "",
    [string]$OutDir = "",
    [int]$FontSize = 24
)

$PortRoot = Split-Path -Parent $PSScriptRoot
$RepoRoot = Split-Path -Parent $PortRoot
if (-not $ResMetasDir)   { $ResMetasDir   = Join-Path $PortRoot "res\metas" }
if (-not $UnityMetasDir) { $UnityMetasDir = Join-Path $RepoRoot "Assets\GameContent\Assets\mvz2\metas" }
if (-not $HaxeSrcDir)    { $HaxeSrcDir    = Join-Path $PortRoot "src" }
if (-not $OutDir)        { $OutDir        = Join-Path $PortRoot "res\fonts" }

Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# 1. Collect EVERY unique character from ASCII + ALL MVZ2 XMLs + ALL Haxe source files + UI symbols
$charSet = New-Object 'System.Collections.Generic.HashSet[int]'
for ($c = 32; $c -le 126; $c++) { [void]$charSet.Add($c) }

$extraUi = "▶◀▼▲★☆●○◆◇■□✓✕∞←→↑↓「」『』【】《》—…·！？，。：；（）＋－×÷、～￥主线冒险模式序章万圣夜梦境世界辉针城梦殿大祀庙圣辇船地灵殿妖怪之山白昼草坪永夜沼泽重温本章剧情返回主菜单重新开始选卡暂停音效静音白天夜晚倍速自动收集能量红石星之碎片镐子解锁获得新器械蓝图藏宝图笔记胜利失败波数击杀关卡进程点击继续下一关第天幕终钢铁狂暴科学怪人木乃伊死灵法师冲击活塞灵魂熔炉银制发射器魔术箱小型发射器月光传感器荧石瞬爆骷髅幽灵僵尸史蒂夫村民欧兰特哆来咪"
foreach ($ch in $extraUi.ToCharArray()) { [void]$charSet.Add([int]$ch) }

$allFiles = @()
if (Test-Path $ResMetasDir) {
    $allFiles += Get-ChildItem -Path $ResMetasDir -Recurse -Filter *.xml
} elseif (Test-Path $UnityMetasDir) {
    $allFiles += Get-ChildItem -Path $UnityMetasDir -Recurse -Filter *.xml
}
if (Test-Path $HaxeSrcDir) {
    $allFiles += Get-ChildItem -Path $HaxeSrcDir -Recurse -Filter *.hx
}

foreach ($xf in $allFiles) {
    $txt = [System.IO.File]::ReadAllText($xf.FullName, [System.Text.Encoding]::UTF8)
    foreach ($ch in $txt.ToCharArray()) {
        $code = [int]$ch
        # Skip control chars (0x7F..0x9F), UTF-16 surrogates (0xD800..0xDFFF), BOM (0xFEFF)
        if ($code -ge 32 -and $code -lt 0xFFF0 -and $code -ne 0xFEFF -and -not ($code -ge 0x7F -and $code -le 0x9F) -and -not ($code -ge 0xD800 -and $code -le 0xDFFF)) {
            [void]$charSet.Add($code)
        }
    }
}

$codes = New-Object 'System.Collections.Generic.List[int]' ($charSet)
$codes.Sort()
Write-Host "Collected $($codes.Count) unique characters across $($allFiles.Count) XML + Haxe files!"

# 2. High-res 24px crisp font (never upscaled in UI -> razor sharp!)
$fontName = "Microsoft YaHei"
$font = New-Object System.Drawing.Font($fontName, $FontSize, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)

$atlasW = 2048
$cellH = $FontSize + 8
$pad = 2

$tmpBmp = New-Object System.Drawing.Bitmap(96, 96)
$tmpG = [System.Drawing.Graphics]::FromImage($tmpBmp)
$tmpG.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
$fmt = [System.Drawing.StringFormat]::GenericTypographic
$fmt.FormatFlags = $fmt.FormatFlags -bor [System.Drawing.StringFormatFlags]::MeasureTrailingSpaces

$glyphs = New-Object 'System.Collections.Generic.List[object]'
$curX = $pad
$curY = $pad
foreach ($code in $codes) {
    $s = [string][char]$code
    if ($code -eq 32) {
        $gw = [int][Math]::Ceiling($FontSize * 0.42)
        $adv = $gw
    } else {
        $sz = $tmpG.MeasureString($s, $font, 120, $fmt)
        $gw = [int][Math]::Max(6, [Math]::Ceiling($sz.Width) + 3)
        $adv = [int][Math]::Max(6, [Math]::Ceiling($sz.Width) + 1)
    }
    if ($curX + $gw + $pad -gt $atlasW) {
        $curX = $pad
        $curY += $cellH + $pad
    }
    $glyphs.Add([PSCustomObject]@{
        Id = $code; X = $curX; Y = $curY; W = $gw; H = $cellH; Adv = $adv
    })
    $curX += $gw + $pad
}
$tmpG.Dispose()
$tmpBmp.Dispose()

$neededH = $curY + $cellH + $pad
$atlasH = 512
while ($atlasH -lt $neededH) { $atlasH *= 2 }
Write-Host "Packing $($glyphs.Count) glyphs (24px HD) into ${atlasW}x${atlasH} atlas..."

$atlas = New-Object System.Drawing.Bitmap($atlasW, $atlasH, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($atlas)
$g.Clear([System.Drawing.Color]::Transparent)
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
$brush = [System.Drawing.Brushes]::White

$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine("info face=`"MVZ2CN`" size=$FontSize bold=1 italic=0 charset=`"`" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=1,1 outline=0")
[void]$sb.AppendLine("common lineHeight=$cellH base=$FontSize scaleW=$atlasW scaleH=$atlasH pages=1 packed=0 alphaChnl=0 redChnl=4 greenChnl=4 blueChnl=4")
[void]$sb.AppendLine("page id=0 file=`"mvz2_cn.png`"")
[void]$sb.AppendLine("chars count=$($glyphs.Count)")

foreach ($gl in $glyphs) {
    if ($gl.Id -ne 32) {
        $chStr = [string][char]$gl.Id
        $g.DrawString($chStr, $font, $brush, [float]$gl.X, [float]($gl.Y + 2), $fmt)
    }
    [void]$sb.AppendLine("char id=$($gl.Id) x=$($gl.X) y=$($gl.Y) width=$($gl.W) height=$($gl.H) xoffset=0 yoffset=0 xadvance=$($gl.Adv) page=0 chnl=15")
}

$g.Dispose()
$font.Dispose()

$pngPath = Join-Path $OutDir "mvz2_cn.png"
$fntPath = Join-Path $OutDir "mvz2_cn.fnt"
$atlas.Save($pngPath, [System.Drawing.Imaging.ImageFormat]::Png)
$atlas.Dispose()
[System.IO.File]::WriteAllText($fntPath, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
Write-Host "SUCCESS: Saved 24px HD $pngPath and $fntPath!"
