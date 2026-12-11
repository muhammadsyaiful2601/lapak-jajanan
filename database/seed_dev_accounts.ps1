$ErrorActionPreference = 'Stop'

function ConvertFrom-SecureInput {
  param([Parameter(Mandatory)][Security.SecureString]$Value)

  $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Value)
  try {
    return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
  }
  finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
  }
}

function Invoke-SupabaseAuthAdmin {
  param(
    [Parameter(Mandatory)][string]$Uri,
    [Parameter(Mandatory)][string]$Method,
    [Parameter(Mandatory)][hashtable]$Headers,
    [hashtable]$Body
  )

  $parameters = @{
    Uri         = $Uri
    Method      = $Method
    Headers     = $Headers
    ContentType = 'application/json'
  }
  if ($Body) {
    $parameters.Body = $Body | ConvertTo-Json -Depth 10 -Compress
  }
  Invoke-RestMethod @parameters
}

$projectUrl = (Read-Host 'Supabase Project URL').Trim().TrimEnd('/')
if ($projectUrl -notmatch '^https?://[^/]+$') {
  throw 'Project URL tidak valid. Contoh: https://project-ref.supabase.co'
}

$secretInput = Read-Host 'Supabase secret/service_role key' -AsSecureString
$secretKey = ConvertFrom-SecureInput $secretInput
$headers = @{
  apikey        = $secretKey
  Authorization = "Bearer $secretKey"
}
$adminApi = "$projectUrl/auth/v1/admin"

try {
  $response = Invoke-SupabaseAuthAdmin `
    -Uri "$adminApi/users?page=1&per_page=1000" `
    -Method 'Get' `
    -Headers $headers
}
catch {
  throw 'Gagal membaca daftar user Supabase. Periksa Project URL dan secret/service_role key.'
}

$users = @($response.users)
$accounts = @(
  @{ Email = 'admin@lapakjajanan.dev'; Role = 'admin' },
  @{ Email = 'owner@lapakjajanan.dev'; Role = 'owner' }
)

foreach ($account in $accounts) {
  $user = $users | Where-Object {
    $_.email -and $_.email.Equals($account.Email, [StringComparison]::OrdinalIgnoreCase)
  } | Select-Object -First 1

  if ($user) {
    $appMetadata = @{}
    if ($user.app_metadata) {
      foreach ($property in $user.app_metadata.PSObject.Properties) {
        $appMetadata[$property.Name] = $property.Value
      }
    }
    $appMetadata.role = $account.Role

    try {
      Invoke-SupabaseAuthAdmin `
        -Uri "$adminApi/users/$($user.id)" `
        -Method 'Put' `
        -Headers $headers `
        -Body @{
          email_confirm = $true
          app_metadata  = $appMetadata
        } | Out-Null
    }
    catch {
      throw "Gagal memperbarui role akun $($account.Email). Periksa hak akses key dan coba lagi."
    }

    Write-Host "Role $($account.Role) siap untuk $($account.Email); password tidak diubah."
    continue
  }

  $passwordInput = Read-Host "Password baru untuk $($account.Email)" -AsSecureString
  $passwordConfirmation = Read-Host 'Ulangi password' -AsSecureString
  $password = ConvertFrom-SecureInput $passwordInput
  $confirmation = ConvertFrom-SecureInput $passwordConfirmation
  $passwordInput.Dispose()
  $passwordConfirmation.Dispose()

  if ($password.Length -lt 8) {
    $password = $null
    $confirmation = $null
    throw 'Password harus terdiri dari minimal 8 karakter.'
  }
  if ($password -cne $confirmation) {
    $password = $null
    $confirmation = $null
    throw 'Konfirmasi password tidak cocok. Jalankan ulang seeder.'
  }

  try {
    Invoke-SupabaseAuthAdmin `
      -Uri "$adminApi/users" `
      -Method 'Post' `
      -Headers $headers `
      -Body @{
        email         = $account.Email
        password      = $password
        email_confirm = $true
        app_metadata  = @{ role = $account.Role }
      } | Out-Null
  }
  catch {
    $password = $null
    $confirmation = $null
    throw "Gagal membuat akun $($account.Email). Periksa password policy dan status project Supabase."
  }

  $password = $null
  $confirmation = $null
  Write-Host "Akun $($account.Email) berhasil dibuat dengan role $($account.Role)."
}

$secretKey = $null
$headers.Clear()
Write-Host 'Selesai. Logout lalu login kembali di aplikasi agar role baru dimuat.'
