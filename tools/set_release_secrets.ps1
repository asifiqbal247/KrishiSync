# Sends the private files the release pipeline needs to GitHub as repository
# secrets (.github/workflows/release.yml). Run once, and again whenever one
# of the files changes (e.g. a new address in app_secrets.dart).
#
#   cd D:\Project\GolaGhor
#   powershell -ExecutionPolicy Bypass -File tools\set_release_secrets.ps1
#
# Needs: gh (signed in with access to the repository). Nothing is printed
# or written to disk; GitHub stores secrets encrypted and never shows them.

param([string]$FirebaseKey = '')

$ErrorActionPreference = 'Stop'
# Text piped to gh must not start with a byte-order mark.
$OutputEncoding = New-Object System.Text.UTF8Encoding $false
$repo = 'asifiqbal247/KrishiSync'
$root = Split-Path -Parent $PSScriptRoot

function Read-Props($path) {
  $p = @{}
  foreach ($line in Get-Content $path) {
    if ($line -match '^\s*([^#=\s]+)\s*=\s*(.*)$') { $p[$matches[1]] = $matches[2].Trim() }
  }
  return $p
}

function Set-Secret($name, $value) {
  if ([string]::IsNullOrEmpty($value)) { throw "No value for $name" }
  $value | gh secret set $name --repo $repo
  if ($LASTEXITCODE -ne 0) { throw "Could not set $name" }
  Write-Host "set $name"
}

function Get-Base64($path) {
  if (-not (Test-Path $path)) { throw "Missing file: $path" }
  return [Convert]::ToBase64String([IO.File]::ReadAllBytes($path))
}

$props = Read-Props (Join-Path $root 'android\key.properties')

Set-Secret 'KEYSTORE_BASE64' (Get-Base64 $props['storeFile'])
Set-Secret 'KEY_STORE_PASSWORD' $props['storePassword']
Set-Secret 'KEY_PASSWORD' $props['keyPassword']
Set-Secret 'KEY_ALIAS' $props['keyAlias']
Set-Secret 'GOOGLE_SERVICES_JSON_BASE64' (Get-Base64 (Join-Path $root 'android\app\google-services.json'))
Set-Secret 'FIREBASE_OPTIONS_DART_BASE64' (Get-Base64 (Join-Path $root 'lib\firebase_options.dart'))
Set-Secret 'APP_SECRETS_DART_BASE64' (Get-Base64 (Join-Path $root 'lib\core\config\app_secrets.dart'))

# Optional: the Firebase service-account key, so the pipeline can also
# update Firestore appConfig/android (phones are told about the release).
# This key can read and write the whole Firebase project.
#   ... -File tools\set_release_secrets.ps1 -FirebaseKey D:\path\key.json
if ($FirebaseKey) {
  Set-Secret 'FIREBASE_SERVICE_ACCOUNT_BASE64' (Get-Base64 $FirebaseKey)
}

Write-Host 'Done. Check: gh secret list --repo' $repo
