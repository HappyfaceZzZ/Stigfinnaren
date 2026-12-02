<#
  Stigfinnaren - installation

  Kör:   .\installera.ps1            installerar (kopierar) Stigfinnaren
         .\installera.ps1 -Dev       länkar projektmappen till WoW, så räcker /reload i spelet
         .\installera.ps1 -Avinstallera

  Skriptet hittar WoW själv, kollar att Guidelime, TUG och Questie finns och är påslagna,
  och sparar en backup av en gammal Stigfinnaren innan den byts ut.
#>
[CmdletBinding()]
param(
  [switch]$Dev,
  [switch]$Avinstallera,
  [string]$WowPath,
  [string]$Flavor = "_forever_"
)

$ErrorActionPreference = "Stop"
$AddonName = "!Stigfinnaren"
$Source    = Join-Path $PSScriptRoot $AddonName
$BackupDir = Join-Path $env:LOCALAPPDATA "Stigfinnaren\backup"

function Write-Ok   ($t) { Write-Host "  [OK]    $t" -ForegroundColor Green }
function Write-Warn ($t) { Write-Host "  [OBS]   $t" -ForegroundColor Yellow }
function Write-Bad  ($t) { Write-Host "  [SAKNAS] $t" -ForegroundColor Red }
function Write-Step ($t) { Write-Host ""; Write-Host $t -ForegroundColor Cyan }

# 1. Hitta WoW ----------------------------------------------------------------
function Find-Wow {
  if ($WowPath) { return $WowPath }
  $candidates = @()
  foreach ($key in @("HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft",
                     "HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft")) {
    try {
      $p = (Get-ItemProperty -Path $key -ErrorAction Stop).InstallPath
      if ($p) { $candidates += (Split-Path $p.TrimEnd("\") -Parent); $candidates += $p }
    } catch {}
  }
  $candidates += @("C:\Program Files (x86)\World of Warcraft", "C:\Program Files\World of Warcraft",
                   "D:\World of Warcraft", "D:\Games\World of Warcraft", "E:\World of Warcraft")
  foreach ($c in $candidates) {
    if ($c -and (Test-Path (Join-Path $c $Flavor))) { return $c }
  }
  return $null
}

Write-Step "Stigfinnaren - installation"
$wow = Find-Wow
if (-not $wow) {
  Write-Bad "Hittade inte World of Warcraft med mappen $Flavor."
  Write-Host "  Kör igen med sökväg:  .\installera.ps1 -WowPath 'D:\World of Warcraft'"
  exit 1
}
$addons = Join-Path $wow "$Flavor\Interface\AddOns"
New-Item -ItemType Directory -Force -Path $addons | Out-Null
$target = Join-Path $addons $AddonName
Write-Ok "WoW: $wow ($Flavor)"

# Avinstallera ------------------------------------------------------------------
if ($Avinstallera) {
  if (Test-Path $target) {
    $item = Get-Item $target -Force
    if ($item.LinkType) { $item.Delete() } else { Remove-Item $target -Recurse -Force }
    Write-Ok "Stigfinnaren är borttagen. Dina inställningar i WTF-mappen finns kvar."
  } else {
    Write-Ok "Stigfinnaren var inte installerad."
  }
  exit 0
}

if (-not (Test-Path (Join-Path $Source "$AddonName.toc"))) {
  Write-Bad "Hittar inte $AddonName bredvid skriptet ($Source)."
  exit 1
}

# 2. Beroenden -------------------------------------------------------------------
Write-Step "Kollar addons som Stigfinnaren behöver"

function Get-TocVersion($folder) {
  $tocs = Get-ChildItem -Path $folder -Filter *.toc -ErrorAction SilentlyContinue
  foreach ($t in $tocs) {
    $line = Select-String -Path $t.FullName -Pattern "^## Version:\s*(.+)$" | Select-Object -First 1
    if ($line) { return $line.Matches[0].Groups[1].Value.Trim() }
  }
  return "?"
}

# Addons som är avstängda står som "Namn: disabled" i WTF\Account\...\AddOns.txt
$disabled = @{}
$wtf = Join-Path $wow "$Flavor\WTF\Account"
if (Test-Path $wtf) {
  Get-ChildItem -Path $wtf -Recurse -Filter AddOns.txt -ErrorAction SilentlyContinue | ForEach-Object {
    Select-String -Path $_.FullName -Pattern "^(.+?):\s*disabled" | ForEach-Object {
      $disabled[$_.Matches[0].Groups[1].Value.Trim()] = $true
    }
  }
}

$deps = @(
  @{ Name = "Guidelime";              Why = "läser in guiden";            Required = $true },
  @{ Name = "GuideLime_TUGs_Forever"; Why = "själva TUG-guiden";          Required = $true },
  @{ Name = "Questie";                Why = "questnamn, nivåer, alternativa quests"; Required = $false }
)
$missing = 0
foreach ($d in $deps) {
  $path = Join-Path $addons $d.Name
  if (Test-Path $path) {
    $v = Get-TocVersion $path
    if ($disabled.ContainsKey($d.Name)) {
      Write-Warn "$($d.Name) $v finns men är avstängd på någon karaktär. Slå på den i addon-listan."
    } else {
      Write-Ok "$($d.Name) $v  ($($d.Why))"
    }
  } elseif ($d.Required) {
    Write-Bad "$($d.Name) - $($d.Why). Installera den via CurseForge-appen."
    $missing++
  } else {
    Write-Warn "$($d.Name) saknas - Stigfinnaren fungerar, men visar färre questnamn."
  }
}

# 3. Installera -------------------------------------------------------------------
Write-Step "Installerar Stigfinnaren"

if (Test-Path $target) {
  $item = Get-Item $target -Force
  if ($item.LinkType) {
    if ($Dev -and ($item.Target -contains $Source -or "$($item.Target)" -eq $Source)) {
      Write-Ok "Länken finns redan: $target -> $Source"
      $linked = $true
    } else {
      $item.Delete()
    }
  } else {
    New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $backup = Join-Path $BackupDir "$AddonName-$stamp"
    Move-Item -Path $target -Destination $backup
    Write-Ok "Gamla versionen sparad i $backup"
  }
}

if ($Dev) {
  if (-not $linked) {
    New-Item -ItemType Junction -Path $target -Target $Source | Out-Null
    Write-Ok "Utvecklarläge: $target -> $Source"
  }
  Write-Host "  Ändra filerna i projektmappen och skriv /reload i spelet."
} else {
  Copy-Item -Path $Source -Destination $target -Recurse
  $ver = Get-TocVersion $target
  Write-Ok "Stigfinnaren $ver installerad i $target"
}

# 4. Klart --------------------------------------------------------------------------
Write-Step "Klart"
if (Get-Process -Name "Wow*" -ErrorAction SilentlyContinue) {
  Write-Warn "WoW är igång. Skriv /reload i spelet (eller logga ut och in)."
}
if ($missing -gt 0) {
  Write-Warn "$missing addon(s) saknas. Stigfinnaren startar, men visar ingen guide förrän de finns."
}
Write-Host "  I spelet: fönstret ligger under minikartan. /sf visar alla kommandon."
