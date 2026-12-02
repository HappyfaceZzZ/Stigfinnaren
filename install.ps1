<#
  Stigfinnaren - installation

  Run:   .\install.ps1              installs (copies) Stigfinnaren
         .\install.ps1 -Dev         links the project folder into WoW, so /reload in game is enough
         .\install.ps1 -Uninstall

  The script finds WoW by itself, checks that Guidelime, TUG and Questie are there and enabled,
  and keeps a backup of an old Stigfinnaren before replacing it.
#>
[CmdletBinding()]
param(
  [switch]$Dev,
  [switch]$Uninstall,
  [string]$WowPath,
  [string]$Flavor = "_forever_"
)

$ErrorActionPreference = "Stop"
$AddonName = "!Stigfinnaren"
$Source    = Join-Path $PSScriptRoot $AddonName
$BackupDir = Join-Path $env:LOCALAPPDATA "Stigfinnaren\backup"

function Write-Ok   ($t) { Write-Host "  [OK]      $t" -ForegroundColor Green }
function Write-Warn ($t) { Write-Host "  [NOTE]    $t" -ForegroundColor Yellow }
function Write-Bad  ($t) { Write-Host "  [MISSING] $t" -ForegroundColor Red }
function Write-Step ($t) { Write-Host ""; Write-Host $t -ForegroundColor Cyan }

# 1. Find WoW -------------------------------------------------------------------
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
  Write-Bad "Could not find World of Warcraft with the folder $Flavor."
  Write-Host "  Run again with a path:  .\install.ps1 -WowPath 'D:\World of Warcraft'"
  exit 1
}
$addons = Join-Path $wow "$Flavor\Interface\AddOns"
New-Item -ItemType Directory -Force -Path $addons | Out-Null
$target = Join-Path $addons $AddonName
Write-Ok "WoW: $wow ($Flavor)"

# Uninstall ---------------------------------------------------------------------
if ($Uninstall) {
  if (Test-Path $target) {
    $item = Get-Item $target -Force
    if ($item.LinkType) { $item.Delete() } else { Remove-Item $target -Recurse -Force }
    Write-Ok "Stigfinnaren is removed. Your settings in the WTF folder are kept."
  } else {
    Write-Ok "Stigfinnaren was not installed."
  }
  exit 0
}

if (-not (Test-Path (Join-Path $Source "$AddonName.toc"))) {
  Write-Bad "Cannot find $AddonName next to the script ($Source)."
  exit 1
}

# 2. Dependencies ---------------------------------------------------------------
Write-Step "Checking addons Stigfinnaren needs"

function Get-TocVersion($folder) {
  $tocs = Get-ChildItem -Path $folder -Filter *.toc -ErrorAction SilentlyContinue
  foreach ($t in $tocs) {
    $line = Select-String -Path $t.FullName -Pattern "^## Version:\s*(.+)$" | Select-Object -First 1
    if ($line) { return $line.Matches[0].Groups[1].Value.Trim() }
  }
  return "?"
}

# Disabled addons are listed as "Name: disabled" in WTF\Account\...\AddOns.txt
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
  @{ Name = "Guidelime";              Why = "loads the guide";            Required = $true },
  @{ Name = "GuideLime_TUGs_Forever"; Why = "the TUG guide itself";       Required = $true },
  @{ Name = "Questie";                Why = "quest names, levels, alternative quests"; Required = $false }
)
$missing = 0
foreach ($d in $deps) {
  $path = Join-Path $addons $d.Name
  if (Test-Path $path) {
    $v = Get-TocVersion $path
    if ($disabled.ContainsKey($d.Name)) {
      Write-Warn "$($d.Name) $v is there but disabled on some character. Enable it in the addon list."
    } else {
      Write-Ok "$($d.Name) $v  ($($d.Why))"
    }
  } elseif ($d.Required) {
    Write-Bad "$($d.Name) - $($d.Why). Install it with the CurseForge app."
    $missing++
  } else {
    Write-Warn "$($d.Name) is missing - Stigfinnaren works, but shows fewer quest names."
  }
}

# 3. Install --------------------------------------------------------------------
Write-Step "Installing Stigfinnaren"

if (Test-Path $target) {
  $item = Get-Item $target -Force
  if ($item.LinkType) {
    if ($Dev -and ($item.Target -contains $Source -or "$($item.Target)" -eq $Source)) {
      Write-Ok "The link already exists: $target -> $Source"
      $linked = $true
    } else {
      $item.Delete()
    }
  } else {
    New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $backup = Join-Path $BackupDir "$AddonName-$stamp"
    Move-Item -Path $target -Destination $backup
    Write-Ok "Old version saved in $backup"
  }
}

if ($Dev) {
  if (-not $linked) {
    New-Item -ItemType Junction -Path $target -Target $Source | Out-Null
    Write-Ok "Developer mode: $target -> $Source"
  }
  Write-Host "  Edit the files in the project folder and type /reload in game."
} else {
  Copy-Item -Path $Source -Destination $target -Recurse
  $ver = Get-TocVersion $target
  Write-Ok "Stigfinnaren $ver installed in $target"
}

# 4. Done -----------------------------------------------------------------------
Write-Step "Done"
if (Get-Process -Name "Wow*" -ErrorAction SilentlyContinue) {
  Write-Warn "WoW is running. Type /reload in game (or log out and in)."
}
if ($missing -gt 0) {
  Write-Warn "$missing addon(s) missing. Stigfinnaren starts, but shows no guide until they are there."
}
Write-Host "  In game: the window sits below the minimap. /sf shows all commands."
