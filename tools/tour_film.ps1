$o = "C:/Users/romeu/AppData/Local/Temp/claude/s/426271159879/scratchpad"; Set-Location "$o/wt"; New-Item -ItemType Directory -Force "$o/film" | Out-Null
$env:APPDATA = "$o/ud_gfx".Replace('/','\'); $env:PRESET = "high"; $env:POPULATION_MAX = "60000"; $env:SHOTS = "$o/film/s"; Remove-Item Env:SMALL_WORLD -ErrorAction SilentlyContinue
foreach ($s in $args) {
  while (Get-CimInstance Win32_Process -Filter "name like 'Godot%'" | Where-Object { $_.CommandLine -match '--path' }) { Start-Sleep 20 }
  $ai = @(); if ($s -eq "town") { $ai = @("-Ai") }
  powershell -ExecutionPolicy Bypass -File tests/hidden.ps1 @ai -Priority Normal -Log "$o/film/$s.log" -Timeout 900 -Line "--path . --resolution 1920x1080 --write-movie $o/film/$s.avi --fixed-fps 60 --script tests/probe_player.gd -- $s" | Out-Null
  "$s " + ((Select-String -Path "$o/film/$s.log" -Pattern "ROLL|CUT|nothing to|SCRIPT ERROR" | Select-Object -First 5 | ForEach-Object { $_.Line }) -join " | ") + " " + [int]((Get-Item "$o/film/$s.avi" -ErrorAction SilentlyContinue).Length / 1MB) + " MB"
}
