# Developer's rule (2026-12-10): every screenshot goes into the project and into a commit.
# Copies the PNGs of a folder into docs/screenshots/<today>/ as JPG (about a tenth of the size).
# Usage: powershell -File tests/save_shots.ps1 <folder with .png files> [name prefix]
param([Parameter(Mandatory)][string]$From, [string]$Prefix = "")
Add-Type -AssemblyName System.Drawing
$to = Join-Path $PSScriptRoot ("..\docs\screenshots\" + (Get-Date -Format "yyyy-MM-dd"))
New-Item -ItemType Directory -Force $to | Out-Null
$codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object MimeType -eq "image/jpeg"
$how = New-Object System.Drawing.Imaging.EncoderParameters 1
$how.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter ([System.Drawing.Imaging.Encoder]::Quality, 85L)
foreach ($f in Get-ChildItem $From -Filter *.png) {
	$img = [System.Drawing.Image]::FromFile($f.FullName)
	$img.Save((Join-Path $to ($Prefix + $f.BaseName + ".jpg")), $codec, $how)
	$img.Dispose()
}
"saved to $((Resolve-Path $to).Path)"
