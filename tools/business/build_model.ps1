# Builds docs/business/Dead_Reckoning_financial_model.xlsx with Excel (no other tools needed).
# Every guess lives on the Inputs sheet; all sheets except "Monte Carlo" recalculate by themselves.
# After changing inputs IN THIS FILE, run it again. Run: powershell -File tools/business/build_model.ps1 [-Charts <folder>]
param([string]$Charts = "")
$ErrorActionPreference = 'Stop'
[Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]'en-US'
$root = Split-Path (Split-Path $PSScriptRoot)
$out = Join-Path $root 'docs\business\Dead_Reckoning_financial_model.xlsx'
New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null

$xl = New-Object -ComObject Excel.Application
$xl.Visible = $false
$xl.DisplayAlerts = $false
try {
$wb = $xl.Workbooks.Add()
$sheetNames = 'Read me','Inputs','Per copy','Scenarios','Monthly','Marketing','Sensitivity','Monte Carlo'
while ($wb.Worksheets.Count -lt $sheetNames.Count) { [void]$wb.Worksheets.Add([Type]::Missing, $wb.Worksheets.Item($wb.Worksheets.Count)) }
for ($i = 0; $i -lt $sheetNames.Count; $i++) { $wb.Worksheets.Item($i + 1).Name = $sheetNames[$i] }
function Sheet($n) { $wb.Worksheets.Item($n) }
function Put($ws, $r, $c, $v) {
    $cell = $ws.Cells.Item($r, $c)
    # Always as text: PowerShell's COM binder fails when one line sets both numbers and text.
    $cell.Formula = [string]$v
}
function Row($ws, $r, $values, $c = 1) { $k = $c; foreach ($v in $values) { Put $ws $r $k $v; $k++ } }
function Title($ws, $text, $note) {
    Put $ws 1 1 $text; $ws.Cells.Item(1, 1).Font.Size = 16; $ws.Cells.Item(1, 1).Font.Bold = $true
    Put $ws 2 1 $note; $ws.Cells.Item(2, 1).Font.Italic = $true; $ws.Cells.Item(2, 1).Font.Color = 0x606060
}
function Head($ws, $r, $values) {
    Row $ws $r $values
    $rg = $ws.Range($ws.Cells.Item($r, 1), $ws.Cells.Item($r, $values.Count))
    $rg.Font.Bold = $true; $rg.Interior.Color = 0x3A2A5A; $rg.Font.Color = 0xFFFFFF; $rg.WrapText = $true
}
function Blue($rg) { $rg.Font.Color = 0xC00000; $rg.Interior.Color = 0xCCF2FF }
function L($c) { [string][char](64 + $c) }

# ---------------- Inputs ----------------
$in = Sheet 'Inputs'
Title $in 'Inputs (change the yellow cells)' 'Blue numbers on yellow are guesses or looked-up facts. The "Basis" column says which.'
$script:r = 4
function Section($text) { Put $in $script:r 1 $text; $in.Cells.Item($script:r, 1).Font.Bold = $true; $script:r++ }
function Inp($name, $label, $value, $fmt, $basis) {
    Put $in $script:r 1 $label; Put $in $script:r 2 $value; Put $in $script:r 3 $basis
    $c = $in.Cells.Item($script:r, 2); $c.NumberFormat = $fmt; Blue $c
    [void]$wb.Names.Add($name, "=Inputs!`$B`$$($script:r)")
    $script:r++
}
Section 'Price and what reaches you'
Inp 'Price' 'Steam base price (US dollars)' 14.99 '$#,##0.00' 'Your choice'
Inp 'FX' 'Euros per 1 US dollar' 0.93 '0.00' 'About 1.07 dollars per euro, late Dec 2026'
Inp 'Regional' 'Average price across countries / US price' 0.80 '0%' 'Public estimates: 20-25% below US price'
Inp 'Discount' 'Average discount actually given' 0.17 '0%' 'Guess: 10% launch week, 20-35% in sales'
Inp 'VAT' 'VAT / sales tax share of what buyers pay' 0.12 '0%' 'Guess: blend (EU prices include VAT, US adds it on top)'
Inp 'Refunds' 'Refunds' 0.095 '0.0%' 'GameDiscoverCo 2025 median'
Inp 'ValveCut' 'Valve share (first 10M USD)' 0.30 '0%' 'Steamworks'
Inp 'USShare' 'Share of sales to US buyers' 0.35 '0%' 'Guess'
Inp 'USWHT' 'US tax withheld on US sales (with W-8BEN)' 0.10 '0%' 'US-Portugal treaty cap on royalties (confirm)'
$script:r++
Section 'How sales behave'
Inp 'YearMult' 'Year-1 sales / first-week sales' 3.16 '0.00' 'GameDiscoverCo survey median (2024)'
Inp 'Tail2' 'Year 2 sales / year 1' 0.45 '0%' 'Guess'
Inp 'Tail3' 'Year 3 sales / year 1' 0.25 '0%' 'Guess'
Inp 'Month1' 'Share of year-1 sales in month 1' 0.45 '0%' 'Rule of thumb 30-50%'
$script:r++
Section 'Costs (euros)'
Inp 'SteamFee' 'Steam Direct fee (US dollars)' 100 '$#,##0' 'Paid back after 1,000 USD gross'
Inp 'Accountant' 'Accountant, per year' 400 '#,##0' 'Guess 300-600'
Inp 'Years' 'Years of accounting' 3 '0' 'Sales years'
Inp 'NameCheck' 'Name / trademark check' 300 '#,##0' 'Guess; EU trademark filing about 850 extra'
Inp 'AIMonthly' 'AI coding subscription, per month' 90 '#,##0' 'GUESS: put your real number (0 if none)'
Inp 'AIMonths' 'Months you pay it' 21 '0' 'Jan 2027 to 6 months after a Mar 2028 launch'
Inp 'Other' 'Domain, press tools, small things' 100 '#,##0' 'Guess'
Inp 'Ads' 'Paid marketing and paid art' 0 '#,##0' 'You asked for no paid assets'
$script:r++
Section 'Taxes in Portugal (a rough model: an accountant must confirm)'
Inp 'Coef' 'Share of income that is taxed (simplified regime)' 0.75 '0%' 'Category B coefficient (confirm; royalties differ)'
Inp 'SSRate' 'Social Security, share of income after year 1' 0.15 '0%' '21.4% of 70%; first year exempt (confirm)'
$script:r++
Section 'Scenarios'
$scenRow = $script:r
Head $in $script:r @('Scenario','Unseen','Small','Solid','Hit','Breakout','Basis'); $script:r++
$scen = @(
    @('Wishlists at launch', @(400,2500,9000,35000,150000), '#,##0', 'WL', '7,000-10,000 is the usual "visible" mark'),
    @('First-week sales per wishlist', @(0.08,0.10,0.10,0.11,0.13), '0.00', 'Conv', 'Median 0.10 above 10 USD (GameDiscoverCo 2025)'),
    @('Chance of this scenario', @(0.40,0.32,0.18,0.085,0.015), '0.0%', 'Prob', 'My judgement, not data'),
    @('IRS rate on taxed income', @(0.13,0.16,0.25,0.35,0.43), '0%', 'IRS', 'Guess; a minor is usually taxed with the parents')
)
foreach ($s in $scen) {
    Put $in $script:r 1 $s[0]
    for ($k = 0; $k -lt 5; $k++) { Put $in $script:r ($k + 2) $s[1][$k]; $in.Cells.Item($script:r, $k + 2).NumberFormat = $s[2]; Blue $in.Cells.Item($script:r, $k + 2) }
    Put $in $script:r 7 $s[4]
    [void]$wb.Names.Add("Sc$($s[3])", "=Inputs!`$B`$$($script:r):`$F`$$($script:r)")
    Set-Variable -Name "row$($s[3])" -Value $script:r
    $script:r++
}
Put $in $script:r 1 'Chances add up to'; Put $in $script:r 2 '=SUM(ScProb)'; $in.Cells.Item($script:r, 2).NumberFormat = '0%'
$in.Columns.Item(1).ColumnWidth = 48; foreach ($c in 2..6) { $in.Columns.Item($c).ColumnWidth = 13 }; $in.Columns.Item(3).ColumnWidth = 13; $in.Columns.Item(7).ColumnWidth = 50

# ---------------- Per copy ----------------
$pc = Sheet 'Per copy'
Title $pc 'What one sold copy is worth to you' 'Average over three years of sales, before income tax.'
Head $pc 4 @('Step','US dollars','Euros')
$steps = @(
    @('Shelf price (US)', '=Price'),
    @('After cheaper regional prices', '=B5*Regional'),
    @('After discounts and sales', '=B6*(1-Discount)'),
    @('After VAT / sales tax', '=B7*(1-VAT)'),
    @('After refunds', '=B8*(1-Refunds)'),
    @('After Valve''s 30%', '=B9*(1-ValveCut)'),
    @('After US withholding: what you receive', '=B10*(1-USShare*USWHT)')
)
for ($i = 0; $i -lt $steps.Count; $i++) {
    $r = 5 + $i; Put $pc $r 1 $steps[$i][0]; Put $pc $r 2 $steps[$i][1]; Put $pc $r 3 "=B$r*FX"
}
$pc.Range('B5:B11').NumberFormat = '$#,##0.00'; $pc.Range('C5:C11').NumberFormat = '#,##0.00 "EUR"'
[void]$wb.Names.Add('NetCopy', "='Per copy'!`$C`$11"); [void]$wb.Names.Add('GrossCopy', "='Per copy'!`$B`$7")
$pc.Range('A11:C11').Font.Bold = $true
Put $pc 13 1 'Share of the shelf price that reaches you'; Put $pc 13 2 '=B11/B5'; $pc.Range('B13').NumberFormat = '0%'
$pc.Columns.Item(1).ColumnWidth = 44; $pc.Columns.Item(2).ColumnWidth = 14; $pc.Columns.Item(3).ColumnWidth = 14

# ---------------- Scenarios ----------------
$sc = Sheet 'Scenarios'
Title $sc 'Three years after launch, by scenario' 'Last column = probability-weighted average (the "expected value"). It is pulled up by the rare big cases.'
Head $sc 4 @('','Unseen','Small','Solid','Hit','Breakout','Weighted')
$lines = @(
    @(5,  'Chance', '=INDEX(ScProb,{n})', '0.0%'),
    @(6,  'Wishlists at launch', '=INDEX(ScWL,{n})', '#,##0'),
    @(7,  'First-week copies', '={c}6*INDEX(ScConv,{n})', '#,##0'),
    @(8,  'Year 1 copies', '={c}7*YearMult', '#,##0'),
    @(9,  'Year 2 copies', '={c}8*Tail2', '#,##0'),
    @(10, 'Year 3 copies', '={c}8*Tail3', '#,##0'),
    @(11, 'Copies, 3 years', '=SUM({c}8:{c}10)', '#,##0'),
    @(12, 'Steam gross, USD (what buyers paid)', '={c}11*GrossCopy', '$#,##0'),
    @(13, 'You receive, EUR', '={c}11*NetCopy', '#,##0'),
    @(14, 'Costs, EUR', '=Accountant*Years+NameCheck+AIMonthly*AIMonths+Other+Ads+IF({c}12>=1000,0,SteamFee*FX)', '#,##0'),
    @(15, 'Profit before tax, EUR', '={c}13-{c}14', '#,##0'),
    @(16, 'IRS estimate, EUR', '={c}13*Coef*INDEX(ScIRS,{n})', '#,##0'),
    @(17, 'Social Security estimate, EUR', '=({c}9+{c}10)*NetCopy*SSRate', '#,##0'),
    @(18, 'Left in your family''s pocket, EUR', '={c}15-{c}16-{c}17', '#,##0'),
    @(19, 'Year-1 money received, EUR', '={c}8*NetCopy', '#,##0')
)
foreach ($ln in $lines) {
    Put $sc $ln[0] 1 $ln[1]
    for ($n = 1; $n -le 5; $n++) { $c = L ($n + 1); Put $sc $ln[0] ($n + 1) ($ln[2].Replace('{n}', "$n").Replace('{c}', $c)) }
    if ($ln[0] -ne 5) { Put $sc $ln[0] 7 "=SUMPRODUCT(B$($ln[0]):F$($ln[0]),`$B`$5:`$F`$5)" }
    $sc.Range("B$($ln[0]):G$($ln[0])").NumberFormat = $ln[3]
}
$sc.Range('A18:G18').Font.Bold = $true
Put $sc 21 1 'Copies needed to cover the costs'; Put $sc 21 2 '=ROUNDUP(B14/NetCopy,0)'; $sc.Range('B21').NumberFormat = '#,##0'
Put $sc 22 1 'Wishlists needed for that (median conversion)'; Put $sc 22 2 '=B21/(C7/C6*YearMult*(1+Tail2+Tail3))'; $sc.Range('B22').NumberFormat = '#,##0'
$sc.Columns.Item(1).ColumnWidth = 46; foreach ($c in 2..7) { $sc.Columns.Item($c).ColumnWidth = 13 }

# ---------------- Monthly ----------------
$mo = Sheet 'Monthly'
Title $mo 'Money arriving month by month (month 1 = launch month)' 'Steam pays about a month after the month of sale. Before tax and costs. Sales-event months count double.'
Head $mo 4 @('Month','Weight','Share of year-1 copies','Unseen','Small','Solid','Hit','Breakout','Weighted','Cumulative: Small','Cumulative: Solid','Cumulative: Weighted')
for ($m = 1; $m -le 37; $m++) {
    $r = 4 + $m; Put $mo $r 1 $m
    $w = if ($m -eq 1 -or $m -eq 37) { 0 } elseif (($m % 3) -eq 0) { 2 } else { 1 }
    Put $mo $r 2 $w
    if ($m -eq 1) { Put $mo $r 3 '=Month1' }
    elseif ($m -le 12) { Put $mo $r 3 "=(1-Month1)*B$r/SUM(`$B`$6:`$B`$16)" }
    elseif ($m -le 24) { Put $mo $r 3 "=Tail2*B$r/SUM(`$B`$17:`$B`$28)" }
    elseif ($m -le 36) { Put $mo $r 3 "=Tail3*B$r/SUM(`$B`$29:`$B`$40)" }
    else { Put $mo $r 3 0 }
    for ($n = 1; $n -le 5; $n++) {
        $c = L ($n + 1)
        $f = if ($m -eq 1) { 0 } else { "=`$C$($r - 1)*Scenarios!$c`$8*NetCopy" }
        Put $mo $r (3 + $n) $f
    }
    Put $mo $r 9 "=SUMPRODUCT(D${r}:H${r},Scenarios!`$B`$5:`$F`$5)"
    Put $mo $r 10 "=SUM(E`$5:E$r)"; Put $mo $r 11 "=SUM(F`$5:F$r)"; Put $mo $r 12 "=SUM(I`$5:I$r)"
}
$mo.Range('C5:C41').NumberFormat = '0.0%'; $mo.Range('D5:L41').NumberFormat = '#,##0'
$mo.Columns.Item(1).ColumnWidth = 8; foreach ($c in 2..12) { $mo.Columns.Item($c).ColumnWidth = 13 }
function LineChart($ws, $left, $top, $title, $xRange, $series, $type = 4) {
    $ch = $ws.ChartObjects().Add($left, $top, 620, 330).Chart
    $ch.ChartType = $type
    foreach ($s in $series) { $sr = $ch.SeriesCollection().NewSeries(); $sr.Name = $s[0]; $sr.Values = $ws.Range($s[1]); $sr.XValues = $ws.Range($xRange) }
    $ch.HasTitle = $true; $ch.ChartTitle.Text = $title; $ch.HasLegend = $true; $ch.Legend.Position = -4107
    return $ch
}
$chMoney = LineChart $mo 900 60 'Total money received, EUR (before tax and costs)' 'A5:A41' @(@('Small','J5:J41'), @('Weighted average','L5:L41'), @('Solid','K5:K41'))

# ---------------- Marketing ----------------
$mk = Sheet 'Marketing'
Title $mk 'Wishlist and community forecast, January 2027 to launch in March 2028' 'Three effort levels. Every rate is a guess: replace it with your own Steam numbers as soon as the page is live.'
Head $mk 4 @('Assumption','Light (about 2 h/week)','Steady (about 5 h/week)','Strong (about 9 h/week)')
$ma = @(
    @(5,  'Short videos per week', 1, 3, 5),
    @(6,  'Average views per short', 800, 1500, 3000),
    @(7,  'Wishlists per view', 0.002, 0.003, 0.004),
    @(8,  'Big posts per month (Reddit, devlog)', 1, 3, 4),
    @(9,  'Wishlists per big post (average; most get few, one gets thousands)', 25, 60, 150),
    @(10, 'Steam page own traffic, wishlists per month', 40, 150, 400),
    @(11, 'Demo release, one-off wishlists', 150, 600, 2500),
    @(12, 'Demo, extra wishlists per month after', 40, 200, 600),
    @(13, 'Creators and streamers, per month after the demo', 20, 150, 800),
    @(14, 'Next Fest (Oct 2027), one-off', 300, 1000, 5000),
    @(15, 'Launch trailer and press, per month (last 2 months)', 100, 500, 2000),
    @(16, 'Discord members per 100 wishlists', 2, 3, 4)
)
foreach ($a in $ma) { Put $mk $a[0] 1 $a[1]; for ($k = 0; $k -lt 3; $k++) { Put $mk $a[0] ($k + 2) $a[2 + $k]; Blue $mk.Cells.Item($a[0], $k + 2) } }
$mk.Range('B7:D7').NumberFormat = '0.0%'
Head $mk 18 @('Month','What happens','Time factor','Page live','Demo month','Demo live','Fest','Launch push','New: Light','New: Steady','New: Strong','Total: Light','Total: Steady','Total: Strong','Discord: Light','Discord: Steady','Discord: Strong')
$plan = @(
    @('Jan 2027','Parent + Steam account; decide the name; fix the Windows export',0.5,0,0,0,0,0),
    @('Feb 2027','First strangers play (5-10); devlog and shorts start',0.7,0,0,0,0,0),
    @('Mar 2027','Capsule art and first trailer; Discord opens',0.7,0,0,0,0,0),
    @('Apr 2027','Steam page submitted for review',0.5,0,0,0,0,0),
    @('May 2027','Steam page live (lighter: exams are close)',0.5,1,0,0,0,0),
    @('Jun 2027','9th-grade exams: almost nothing',0.2,1,0,0,0,0),
    @('Jul 2027','Summer: work on the hook and combat feel',1.3,1,0,0,0,0),
    @('Aug 2027','Demo out; write to creators',1.3,1,1,1,0,0),
    @('Sep 2027','Fix demo feedback; creators',1.0,1,0,1,0,0),
    @('Oct 2027','Steam Next Fest (date not announced yet)',1.0,1,0,1,1,0),
    @('Nov 2027','Updates; show what players asked for',1.0,1,0,1,0,0),
    @('Dec 2027','Winter: quiet, build',0.8,1,0,1,0,0),
    @('Jan 2028','Release date announced',1.0,1,0,1,0,0),
    @('Feb 2028','Launch trailer; review keys',1.0,1,0,1,0,1),
    @('Mar 2028','LAUNCH (10% off, first week)',1.0,1,0,1,0,1)
)
for ($i = 0; $i -lt $plan.Count; $i++) {
    $r = 19 + $i; $p = $plan[$i]
    Put $mk $r 1 "'$($p[0])"
    Row $mk $r @($p[1], $p[2], $p[3], $p[4], $p[5], $p[6], $p[7]) 2
    Blue $mk.Range("C$r")
    $k = 0
    foreach ($col in 'B','C','D') {
        $f = "=ROUND((`$D$r*($col`$10)+`$E$r*$col`$11+`$F$r*(1-`$E$r)*($col`$12+$col`$13)+`$G$r*$col`$14+`$H$r*$col`$15)+`$D$r*`$C$r*($col`$5*4.3*$col`$6*$col`$7+$col`$8*$col`$9),0)"
        Put $mk $r (9 + $k) $f
        $new = L (9 + $k); $tot = L (12 + $k)
        Put $mk $r (12 + $k) "=SUM($new`$19:$new$r)"
        Put $mk $r (15 + $k) "=ROUND($tot$r*$col`$16/100,0)"
        $k++
    }
}
$mk.Range('I19:Q33').NumberFormat = '#,##0'
$mk.Columns.Item(1).ColumnWidth = 62; $mk.Columns.Item(2).ColumnWidth = 56; foreach ($c in 3..17) { $mk.Columns.Item($c).ColumnWidth = 14 }
$chWish = LineChart $mk 20 560 'Total wishlists by month' 'A19:A33' @(@('Light','L19:L33'), @('Steady','M19:M33'), @('Strong','N19:N33'))

# ---------------- Sensitivity ----------------
$se = Sheet 'Sensitivity'
Title $se 'What changes the money most' 'Money you receive over 3 years, EUR, before tax and costs.'
Put $se 4 1 'A. Price (Solid scenario). The "buyers" factor is a guess: cheaper sells more.'; $se.Range('A4').Font.Bold = $true
Head $se 5 @('Price (USD)','Buyers compared with 14.99','Copies, 3 years','You receive, EUR')
$prices = @(@(9.99,1.25), @(14.99,1.0), @(19.99,0.85), @(24.99,0.72))
for ($i = 0; $i -lt 4; $i++) {
    $r = 6 + $i; Put $se $r 1 $prices[$i][0]; Put $se $r 2 $prices[$i][1]; Blue $se.Range("A${r}:B$r")
    Put $se $r 3 "=Scenarios!`$D`$11*B$r"; Put $se $r 4 "=C$r*NetCopy*A$r/Price"
}
$se.Range('A6:A9').NumberFormat = '$0.00'; $se.Range('C6:D9').NumberFormat = '#,##0'
Put $se 11 1 'B. Wishlists at launch (down) x first-week sales per wishlist (across)'; $se.Range('A11').Font.Bold = $true
$convs = 0.05, 0.08, 0.10, 0.15, 0.20; $wls = 500, 2000, 5000, 10000, 20000, 50000, 100000
Head $se 12 @('Wishlists','5%','8%','10%','15%','20%')
for ($k = 0; $k -lt 5; $k++) { Put $se 12 ($k + 2) $convs[$k]; $se.Cells.Item(12, $k + 2).NumberFormat = '0%' }
for ($i = 0; $i -lt $wls.Count; $i++) {
    $r = 13 + $i; Put $se $r 1 $wls[$i]
    for ($k = 0; $k -lt 5; $k++) { $c = L ($k + 2); Put $se $r ($k + 2) "=`$A$r*$c`$12*YearMult*(1+Tail2+Tail3)*NetCopy" }
}
$se.Range('A13:A19').NumberFormat = '#,##0'; $se.Range('B13:F19').NumberFormat = '#,##0'
[void]$se.Range('B13:F19').FormatConditions.AddColorScale(3)
$se.Columns.Item(1).ColumnWidth = 16; foreach ($c in 2..6) { $se.Columns.Item($c).ColumnWidth = 18 }

# ---------------- Monte Carlo (values, computed here from the workbook's inputs) ----------------
$xl.CalculateFull()
$net = [double]$wb.Names.Item('NetCopy').RefersToRange.Value2
$prob = 1..5 | ForEach-Object { [double]$in.Cells.Item($rowProb, $_ + 1).Value2 }
$wl   = 1..5 | ForEach-Object { [double]$in.Cells.Item($rowWL, $_ + 1).Value2 }
$conv = 1..5 | ForEach-Object { [double]$in.Cells.Item($rowConv, $_ + 1).Value2 }
$cost = [double]$sc.Range('D14').Value2
function V($n) { [double]$wb.Names.Item($n).RefersToRange.Value2 }
$tail = 1 + (V 'Tail2') + (V 'Tail3'); $mult = V 'YearMult'
$rng = New-Object System.Random 2027
function Tri($a, $m, $b) {
    $u = $rng.NextDouble(); $f = ($m - $a) / ($b - $a)
    if ($u -lt $f) { return $a + [Math]::Sqrt($u * ($b - $a) * ($m - $a)) }
    return $b - [Math]::Sqrt((1 - $u) * ($b - $a) * ($b - $m))
}
$N = 40000
$res = New-Object 'double[]' $N
for ($i = 0; $i -lt $N; $i++) {
    $u = $rng.NextDouble(); $s = 0; $acc = $prob[0]
    while ($u -gt $acc -and $s -lt 4) { $s++; $acc += $prob[$s] }
    $z = [Math]::Sqrt(-2 * [Math]::Log(1 - $rng.NextDouble())) * [Math]::Cos(6.283185307 * $rng.NextDouble())
    # Each shake is divided by its own average, so the shakes spread the results without inflating them.
    $copies = $wl[$s] * [Math]::Exp(0.5 * $z - 0.125) * $conv[$s] * ((Tri 0.6 1 1.6) / (3.2 / 3)) * ((Tri 2 $mult 5) * $mult / ((7 + $mult) / 3)) * $tail
    $res[$i] = $copies * $net * ((Tri 0.85 1 1.12) / 0.99)
}
[Array]::Sort($res)
$mc = Sheet 'Monte Carlo'
Title $mc "Monte Carlo: $N random futures" 'Each draws a scenario, then shakes wishlists, conversion, year-1 multiplier and price. Fixed numbers: rerun the script after changing inputs.'
Head $mc 4 @('How lucky','You receive over 3 years, EUR','Minus costs, EUR')
$pct = @(@('Bad (1 in 10 is worse)',0.10), @('Lower quarter',0.25), @('Middle (half are worse)',0.50), @('Upper quarter',0.75), @('1 in 10 is better',0.90), @('1 in 20 is better',0.95), @('1 in 100 is better',0.99))
$r = 5
foreach ($p in $pct) { $v = $res[[int]($p[1] * ($N - 1))]; Row $mc $r @($p[0], [Math]::Round($v), [Math]::Round($v - $cost)); $r++ }
$mean = ($res | Measure-Object -Average).Average
Row $mc $r @('Average', [Math]::Round($mean), [Math]::Round($mean - $cost))
$mc.Range('B5:C12').NumberFormat = '#,##0'
Head $mc 14 @('Chance that over 3 years...','Chance')
$r = 15
foreach ($t in @(@('the money covers the costs',$cost), @('you receive at least 5,000 EUR',5000), @('you receive at least 20,000 EUR',20000), @('you receive at least 50,000 EUR',50000), @('you receive at least 200,000 EUR',200000))) {
    $k = 0; foreach ($v in $res) { if ($v -ge $t[1]) { $k++ } }
    Row $mc $r @($t[0], ($k / $N)); $r++
}
$mc.Range('B15:B19').NumberFormat = '0.0%'
Head $mc 21 @('You receive (EUR)','Share of futures')
$edges = 0, 1000, 3000, 6000, 12000, 25000, 50000, 100000, 250000, 1e12
$names = 'under 1k','1-3k','3-6k','6-12k','12-25k','25-50k','50-100k','100-250k','250k+'
for ($b = 0; $b -lt $names.Count; $b++) {
    $k = 0; foreach ($v in $res) { if ($v -ge $edges[$b] -and $v -lt $edges[$b + 1]) { $k++ } }
    Row $mc (22 + $b) @("'$($names[$b])", ($k / $N))
}
$mc.Range('B22:B30').NumberFormat = '0%'
$mc.Columns.Item(1).ColumnWidth = 36; $mc.Columns.Item(2).ColumnWidth = 30; $mc.Columns.Item(3).ColumnWidth = 18
$chHist = LineChart $mc 560 60 'Where the 3-year money lands' 'A22:A30' @(,@('Share of futures','B22:B30')) 51
$chHist.HasLegend = $false

# ---------------- Read me ----------------
$rd = Sheet 'Read me'
Title $rd 'Dead Reckoning: financial model at 14.99 USD on Steam' 'Built 2026-12-27 by Claude. A forecast, not a promise, and not tax or legal advice.'
$text = @(
    'Inputs: every guess. Change a yellow cell and the other sheets follow (except Monte Carlo).',
    'Per copy: from the shelf price to the money that arrives.',
    'Scenarios: five futures, three years each, with costs and rough taxes.',
    'Monthly: when the money would arrive.',
    'Marketing: wishlists and Discord members month by month, at three levels of effort.',
    'Sensitivity: price, wishlists and conversion.',
    'Monte Carlo: 40,000 random futures.',
    'The written plan is docs/business/PLAN.md.'
)
for ($i = 0; $i -lt $text.Count; $i++) { Put $rd (4 + $i) 1 $text[$i] }
$rd.Columns.Item(1).ColumnWidth = 100

$xl.CalculateFull()
$bad = @()
foreach ($ws in $wb.Worksheets) {
    foreach ($cell in $ws.UsedRange.Cells) { if ($cell.Text -like '#*') { $bad += "$($ws.Name)!$($cell.Address()) $($cell.Text)" } }
}
(Sheet 'Read me').Activate()
$wb.SaveAs($out, 51)
if ($Charts) {
    New-Item -ItemType Directory -Force $Charts | Out-Null
    $xl.Visible = $false
    foreach ($p in @(@('Monthly',$chMoney,'money'), @('Marketing',$chWish,'wishlists'), @('Monte Carlo',$chHist,'spread'))) {
        (Sheet $p[0]).Activate(); $p[1].Parent.Activate(); [void]$p[1].Export((Join-Path $Charts "$($p[2]).png"))
    }
}
function Dump($n, $a) {
    "== $n $a"
    $rg = (Sheet $n).Range($a)
    foreach ($row in $rg.Rows) { ($row.Cells | ForEach-Object { $_.Text }) -join ' | ' }
}
Dump 'Per copy' 'A5:C13'
Dump 'Scenarios' 'A5:G22'
Dump 'Marketing' 'L19:Q33'
Dump 'Sensitivity' 'A6:D9'
Dump 'Sensitivity' 'A12:F19'
Dump 'Monte Carlo' 'A5:C30'
Dump 'Monthly' 'J40:L41'
"Year-1 share check: $([double](Sheet 'Monthly').Evaluate('SUM(C5:C16)'))"
"Error cells: $($bad.Count) $($bad | Select-Object -First 10)"
$wb.Close($false)
"Saved $out"
}
finally {
    $xl.Quit()
    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($xl)
}
