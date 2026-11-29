# 毎朝の株価取得アプリ(過去1週間の推移つき)
# 使い方: powershell -ExecutionPolicy Bypass -File StockMorning.ps1 [-NoOpen]
param([switch]$NoOpen)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# ---- 銘柄設定(ここを編集すれば銘柄を追加・変更できます) ----
$Stocks = @(
    @{ Code = '9434'; Name = 'ソフトバンク' }
    @{ Code = '6857'; Name = 'アドバンテスト' }
    @{ Code = '8035'; Name = '東京エレクトロン' }
)
# ソフトバンクグループにしたい場合は Code = '9984' に変更

$Days     = 5   # 推移を表示する営業日数(1週間 = 5営業日)
$Dir      = Split-Path -Parent $MyInvocation.MyCommand.Path
$CsvPath  = Join-Path $Dir 'stock_history.csv'
$HtmlPath = Join-Path $Dir 'stock_report.html'
$Now      = Get-Date
$Jst      = [TimeSpan]::FromHours(9)
$Dow      = '日','月','火','水','木','金','土'

function Get-Quote($code) {
    $url = "https://query1.finance.yahoo.com/v8/finance/chart/$code.T?range=1mo&interval=1d"
    $r = Invoke-RestMethod $url -UserAgent 'Mozilla/5.0' -TimeoutSec 20
    $res  = $r.chart.result[0]
    $meta = $res.meta
    $ts     = @($res.timestamp)
    $closes = @($res.indicators.quote[0].close)

    # 日付と終値の組(終値が欠けている日は除く)
    $bars = for ($i = 0; $i -lt $ts.Count; $i++) {
        if ($closes[$i] -ne $null) {
            [pscustomobject]@{
                Date  = [DateTimeOffset]::FromUnixTimeSeconds([int64]$ts[$i]).ToOffset($Jst).Date
                Close = [double]$closes[$i]
            }
        }
    }
    $bars = @($bars)

    # 直近 $Days 営業日 + その前日(前日比の計算用)
    $start = [math]::Max(0, $bars.Count - $Days - 1)
    $slice = @($bars[$start..($bars.Count - 1)])
    $week = for ($i = 1; $i -lt $slice.Count; $i++) {
        $p = $slice[$i - 1].Close; $c = $slice[$i].Close
        [pscustomobject]@{ Date = $slice[$i].Date; Close = $c; Change = $c - $p; Pct = ($c - $p) / $p * 100 }
    }
    $week = @($week)

    $price = [double]$meta.regularMarketPrice
    $prev  = $slice[-2].Close
    $base  = $slice[0].Close   # 1週間前の終値
    [pscustomobject]@{
        Price   = $price
        Prev    = $prev
        Change  = $price - $prev
        Pct     = ($price - $prev) / $prev * 100
        WChange = $price - $base
        WPct    = ($price - $base) / $base * 100
        Time    = [DateTimeOffset]::FromUnixTimeSeconds([int64]$meta.regularMarketTime).ToOffset($Jst).DateTime
        Week    = $week
    }
}

$rows = foreach ($s in $Stocks) {
    try {
        $q = Get-Quote $s.Code
        [pscustomobject]@{ Code=$s.Code; Name=$s.Name; Ok=$true; Q=$q; Err=$null }
    } catch {
        [pscustomobject]@{ Code=$s.Code; Name=$s.Name; Ok=$false; Q=$null; Err=$_.Exception.Message }
    }
}

function Fmt-Chg($v)  { '{0:+#,0.0;-#,0.0;0.0}' -f $v }
function Fmt-Pct($v)  { '{0:+0.00;-0.00;0.00}%' -f $v }
function Fmt-Date($d) { '{0:M/d}({1})' -f $d, $Dow[[int]$d.DayOfWeek] }

# ---- コンソール表示 ----
Write-Host ("=== 株価 {0:yyyy/MM/dd HH:mm} 過去{1}営業日の推移 ===" -f $Now, $Days)
foreach ($r in $rows) {
    Write-Host ''
    if (-not $r.Ok) { Write-Host ("{0} {1} 取得失敗: {2}" -f $r.Code, $r.Name, $r.Err); continue }
    Write-Host ("{0} {1}  現在値 {2:N1} 円  週間 {3} ({4})" -f $r.Code, $r.Name, $r.Q.Price, (Fmt-Chg $r.Q.WChange), (Fmt-Pct $r.Q.WPct))
    foreach ($d in $r.Q.Week) {
        Write-Host ("  {0,-8} {1,10:N1} 円  {2,9} ({3})" -f (Fmt-Date $d.Date), $d.Close, (Fmt-Chg $d.Change), (Fmt-Pct $d.Pct))
    }
}

# ---- CSV 履歴に追記(取得時点の値) ----
$csvRows = $rows | Where-Object Ok | ForEach-Object {
    [pscustomobject]@{
        取得日時   = $Now.ToString('yyyy-MM-dd HH:mm')
        市場時刻   = $_.Q.Time.ToString('yyyy-MM-dd HH:mm')
        コード     = $_.Code
        銘柄       = $_.Name
        株価       = $_.Q.Price
        前日終値   = [math]::Round($_.Q.Prev, 1)
        前日比     = [math]::Round($_.Q.Change, 1)
        騰落率     = [math]::Round($_.Q.Pct, 2)
    }
}
if ($csvRows) { $csvRows | Export-Csv $CsvPath -NoTypeInformation -Encoding UTF8 -Append }

# ---- HTML レポート ----
function Spark($vals) {
    if ($vals.Count -lt 2) { return '' }
    $min = ($vals | Measure-Object -Minimum).Minimum; $max = ($vals | Measure-Object -Maximum).Maximum
    $rng = if ($max -eq $min) { 1 } else { $max - $min }
    $w = 240; $h = 48
    $pts = for ($i = 0; $i -lt $vals.Count; $i++) {
        '{0:0.0},{1:0.0}' -f (4 + $i * ($w - 8) / ($vals.Count - 1)), ($h - ($vals[$i] - $min) / $rng * ($h - 8) - 4)
    }
    $dots = ($pts | ForEach-Object { $xy = $_ -split ','; "<circle cx='$($xy[0])' cy='$($xy[1])' r='2.5' fill='currentColor'/>" }) -join ''
    "<svg width='100%' height='$h' viewBox='0 0 $w $h' preserveAspectRatio='none'><polyline fill='none' stroke='currentColor' stroke-width='1.8' points='$($pts -join ' ')'/>$dots</svg>"
}
function Cls($v) { if ($v -gt 0) { 'up' } elseif ($v -lt 0) { 'down' } else { 'flat' } }

$cards = foreach ($r in $rows) {
    if (-not $r.Ok) {
        "<div class='card'><div class='name'>$($r.Name) <span>$($r.Code)</span></div><div class='err'>取得失敗</div></div>"
        continue
    }
    $q = $r.Q
    $trs = ($q.Week | ForEach-Object {
        "<tr><td>$(Fmt-Date $_.Date)</td><td class='num'>$('{0:N1}' -f $_.Close)</td><td class='num $(Cls $_.Change)'>$(Fmt-Chg $_.Change)</td><td class='num $(Cls $_.Change)'>$(Fmt-Pct $_.Pct)</td></tr>"
    }) -join "`n"
    @"
<div class='card'>
  <div class='name'>$($r.Name) <span>$($r.Code)</span></div>
  <div class='price'>$('{0:N1}' -f $q.Price)<small> 円</small></div>
  <div class='chg'><span class='lbl'>前日比</span> <span class='$(Cls $q.Change)'>$(Fmt-Chg $q.Change) ($(Fmt-Pct $q.Pct))</span></div>
  <div class='chg'><span class='lbl'>週間</span> <span class='$(Cls $q.WChange)'>$(Fmt-Chg $q.WChange) ($(Fmt-Pct $q.WPct))</span></div>
  <div class='spark $(Cls $q.WChange)'>$(Spark @($q.Week | ForEach-Object Close))</div>
  <table><thead><tr><th>日付</th><th class='num'>終値</th><th class='num'>前日比</th><th class='num'>騰落率</th></tr></thead>
  <tbody>
$trs
  </tbody></table>
  <div class='meta'>$($q.Time.ToString('M/d HH:mm')) 時点</div>
</div>
"@
}

$html = @"
<!DOCTYPE html><html lang='ja'><head><meta charset='utf-8'><title>今朝の株価</title>
<style>
body{font-family:'Yu Gothic UI','Meiryo',sans-serif;background:#f5f6f8;color:#222;margin:0;padding:32px}
h1{font-size:20px;margin:0 0 4px} .sub{color:#666;font-size:13px;margin-bottom:24px}
.grid{display:flex;gap:16px;flex-wrap:wrap}
.card{background:#fff;border-radius:10px;padding:18px 20px;width:300px;box-shadow:0 1px 3px rgba(0,0,0,.08)}
.name{font-weight:600} .name span{color:#888;font-weight:400;font-size:12px}
.price{font-size:28px;font-weight:700;margin:8px 0 4px;font-variant-numeric:tabular-nums} .price small{font-size:14px;font-weight:400}
.chg{font-size:14px;font-variant-numeric:tabular-nums;margin:2px 0} .lbl{display:inline-block;width:48px;color:#888;font-size:12px}
.up{color:#d1242f} .down{color:#1a7f37} .flat{color:#666}
.spark{margin:12px 0 6px}
table{width:100%;border-collapse:collapse;font-size:13px;font-variant-numeric:tabular-nums}
th{color:#888;font-weight:400;font-size:11px;text-align:left;border-bottom:1px solid #eee;padding:4px 2px}
td{padding:4px 2px;border-bottom:1px solid #f3f3f3} .num{text-align:right}
.meta{color:#888;font-size:11px;margin-top:8px} .err{color:#d1242f;margin-top:8px}
</style></head><body>
<h1>今朝の株価 ・ 過去1週間の推移</h1><div class='sub'>$($Now.ToString('yyyy年M月d日 HH:mm')) 取得 ・ 直近$($Days)営業日の終値 ・ データ: Yahoo Finance(遅延あり)</div>
<div class='grid'>
$($cards -join "`n")
</div></body></html>
"@
[IO.File]::WriteAllText($HtmlPath, $html, (New-Object System.Text.UTF8Encoding $true))

if (-not $NoOpen) { Start-Process $HtmlPath }
