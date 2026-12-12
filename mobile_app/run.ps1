# Jalankan aplikasi mobile memakai kredensial dari mobile_app/.env
#
#   .\run.ps1                 # jalankan di perangkat default
#   .\run.ps1 -Device chrome  # contoh target lain (web/emulator/HP)
#
# Script ini meneruskan seluruh argumen tambahan ke `flutter run`.

param(
  [string]$Device,
  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$ExtraArgs
)

$ErrorActionPreference = 'Stop'
$envPath = Join-Path $PSScriptRoot '.env'

if (-not (Test-Path $envPath)) {
  Write-Error "File .env tidak ditemukan. Salin .env.example menjadi .env lalu isi kredensial Supabase."
}

$values = @{}
Get-Content $envPath | ForEach-Object {
  $line = $_.Trim()
  if ($line -eq '' -or $line.StartsWith('#')) { return }
  $pair = $line -split '=', 2
  if ($pair.Count -eq 2) {
    $values[$pair[0].Trim()] = $pair[1].Trim()
  }
}

$url = if ($values['SUPABASE_URL']) {
  $values['SUPABASE_URL']
} else {
  $values['VITE_SUPABASE_URL']
}
$key = if ($values['SUPABASE_PUBLISHABLE_KEY']) {
  $values['SUPABASE_PUBLISHABLE_KEY']
} elseif ($values['VITE_SUPABASE_PUBLISHABLE_KEY']) {
  $values['VITE_SUPABASE_PUBLISHABLE_KEY']
} else {
  if ($values['SUPABASE_ANON_KEY']) {
    $values['SUPABASE_ANON_KEY']
  } else {
    $values['VITE_SUPABASE_ANON_KEY']
  }
}

if (-not $url -or -not $key) {
  Write-Error "SUPABASE_URL dan SUPABASE_PUBLISHABLE_KEY/SUPABASE_ANON_KEY (atau awalan VITE_) wajib diisi di .env"
}

$flutterArgs = @(
  'run',
  "--dart-define=SUPABASE_URL=$url",
  "--dart-define=SUPABASE_PUBLISHABLE_KEY=$key"
)

if ($Device) { $flutterArgs += @('-d', $Device) }
if ($ExtraArgs) { $flutterArgs += $ExtraArgs }

Write-Host "Menjalankan flutter $($flutterArgs -join ' ')" -ForegroundColor Cyan
& flutter @flutterArgs
