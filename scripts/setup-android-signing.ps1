<#
.SYNOPSIS
    Sets up Captionary production Android release signing locally and prepares GitHub Actions secrets.

.DESCRIPTION
    Creates a new production keystore (or uses an existing one), verifies it with keytool,
    places a gitignored copy + key.properties in flutter_mobile/android/ for local release builds,
    and either uploads the 4 required secrets via GitHub CLI (`-UploadSecrets`) or copies
    ANDROID_KEYSTORE_BASE64 to your clipboard so you can paste it into GitHub Secrets.

    Passwords are read with -AsSecureString and are never printed to the console.

.PARAMETER KeystorePath
    Where to store (or read) the backup keystore outside the repository.
    Default: $HOME\captionary-release.jks

.PARAMETER Alias
    Keystore key alias. Default: captionary

.PARAMETER UseExisting
    Use an existing keystore at -KeystorePath instead of generating a new one.

.PARAMETER UploadSecrets
    Upload all 4 signing secrets directly to GitHub using the `gh` CLI (requires `gh auth login`).

.PARAMETER Repo
    Target GitHub repository for -UploadSecrets. Default: brianproducedit/captionary

.EXAMPLE
    .\scripts\setup-android-signing.ps1
    .\scripts\setup-android-signing.ps1 -UseExisting -KeystorePath "D:\Backups\captionary-release.jks"
    .\scripts\setup-android-signing.ps1 -UploadSecrets
#>

[CmdletBinding()]
param(
    [string]$KeystorePath = (Join-Path $HOME "captionary-release.jks"),
    [string]$Alias = "captionary",
    [switch]$UseExisting,
    [switch]$UploadSecrets,
    [string]$Repo = "brianproducedit/captionary"
)

$ErrorActionPreference = "Stop"

function ConvertFrom-SecureStringPlain([Security.SecureString]$Secure) {
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
}

$RepoRoot = Split-Path -Parent $PSScriptRoot
$AndroidDir = Join-Path $RepoRoot "flutter_mobile\android"
$LocalKeystorePath = Join-Path $AndroidDir "captionary-release.jks"
$KeyPropsPath = Join-Path $AndroidDir "key.properties"

if (-not (Get-Command keytool -ErrorAction SilentlyContinue)) {
    throw "keytool was not found on PATH. Install JDK 17+ or add its bin folder to PATH."
}

$FullKeystorePath = [IO.Path]::GetFullPath($KeystorePath)
if ($FullKeystorePath.StartsWith([IO.Path]::GetFullPath($RepoRoot), [StringComparison]::OrdinalIgnoreCase)) {
    Write-Warning "Recommended: store your backup keystore OUTSIDE the repository (e.g. $HOME\captionary-release.jks)."
}

if ($UseExisting) {
    if (-not (Test-Path -LiteralPath $FullKeystorePath -PathType Leaf)) {
        throw "Existing keystore not found at: $FullKeystorePath"
    }
    Write-Host "Using existing keystore: $FullKeystorePath" -ForegroundColor Cyan
} else {
    if (Test-Path -LiteralPath $FullKeystorePath -PathType Leaf) {
        throw "Keystore already exists at $FullKeystorePath. Pass -UseExisting to reuse it or specify a different -KeystorePath."
    }
    $ParentDir = Split-Path -Parent $FullKeystorePath
    if (-not (Test-Path -LiteralPath $ParentDir)) {
        New-Item -ItemType Directory -Path $ParentDir -Force | Out-Null
    }
}

$StorePassSecure = Read-Host "Enter keystore (store) password (min 6 chars)" -AsSecureString
$StorePass = ConvertFrom-SecureStringPlain $StorePassSecure
if ($StorePass.Length -lt 6) {
    throw "Keystore password must be at least 6 characters."
}

$SamePass = Read-Host "Use the same password for the key alias '$Alias'? (Y/n)"
if ($SamePass -eq 'n' -or $SamePass -eq 'N') {
    $KeyPassSecure = Read-Host "Enter key password for alias '$Alias' (min 6 chars)" -AsSecureString
    $KeyPass = ConvertFrom-SecureStringPlain $KeyPassSecure
    if ($KeyPass.Length -lt 6) {
        throw "Key password must be at least 6 characters."
    }
} else {
    $KeyPass = $StorePass
}

if (-not $UseExisting) {
    $CommonName = Read-Host "Certificate Name / Organization (default: Captionary)"
    if ([string]::IsNullOrWhiteSpace($CommonName)) { $CommonName = "Captionary" }
    $Country = Read-Host "2-letter Country Code (default: ZW)"
    if ([string]::IsNullOrWhiteSpace($Country)) { $Country = "ZW" }
    $DName = "CN=$CommonName, O=$CommonName, C=$($Country.ToUpper())"

    Write-Host "`nGenerating RSA 2048-bit release keystore..." -ForegroundColor Cyan
    & keytool -genkeypair -v `
        -keystore $FullKeystorePath `
        -storetype PKCS12 `
        -keyalg RSA `
        -keysize 2048 `
        -validity 10000 `
        -alias $Alias `
        -storepass $StorePass `
        -keypass $KeyPass `
        -dname $DName
    if ($LASTEXITCODE -ne 0) {
        throw "keytool -genkeypair failed with exit code $LASTEXITCODE."
    }
}

Write-Host "Verifying keystore and alias '$Alias'..." -ForegroundColor Cyan
& keytool -list -keystore $FullKeystorePath -alias $Alias -storepass $StorePass | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "Failed to verify alias '$Alias' in $FullKeystorePath. Check the password and alias."
}

# Copy keystore into flutter_mobile/android/ and write key.properties (both gitignored)
Copy-Item -LiteralPath $FullKeystorePath -Destination $LocalKeystorePath -Force

# Verify both files remain ignored by git
$ignoredCheck = @(git -C $RepoRoot check-ignore flutter_mobile/android/key.properties flutter_mobile/android/captionary-release.jks 2>$null)
if ($ignoredCheck.Count -lt 2) {
    Write-Warning "Confirm flutter_mobile/android/key.properties and captionary-release.jks are in .gitignore before committing!"
}

$KeyPropsContent = @"
storePassword=$StorePass
keyPassword=$KeyPass
keyAlias=$Alias
storeFile=captionary-release.jks
"@
Set-Content -LiteralPath $KeyPropsPath -Value $KeyPropsContent -Encoding ASCII

Write-Host "[OK] Local signing configured:" -ForegroundColor Green
Write-Host "     Backup keystore : $FullKeystorePath"
Write-Host "     Local keystore  : $LocalKeystorePath (gitignored)"
Write-Host "     Key properties  : $KeyPropsPath (gitignored)"

$Base64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($FullKeystorePath))

if ($UploadSecrets) {
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        throw "GitHub CLI (gh) not found. Re-run without -UploadSecrets to copy Base64 to clipboard instead."
    }
    Write-Host "`nUploading 4 signing secrets to $Repo via gh CLI..." -ForegroundColor Cyan
    $Base64 | & gh secret set ANDROID_KEYSTORE_BASE64 --repo $Repo
    if ($LASTEXITCODE -ne 0) { throw "Failed to set ANDROID_KEYSTORE_BASE64 (ensure 'gh auth login' has run)." }
    $Alias | & gh secret set ANDROID_KEY_ALIAS --repo $Repo
    if ($LASTEXITCODE -ne 0) { throw "Failed to set ANDROID_KEY_ALIAS." }
    $KeyPass | & gh secret set ANDROID_KEY_PASSWORD --repo $Repo
    if ($LASTEXITCODE -ne 0) { throw "Failed to set ANDROID_KEY_PASSWORD." }
    $StorePass | & gh secret set ANDROID_STORE_PASSWORD --repo $Repo
    if ($LASTEXITCODE -ne 0) { throw "Failed to set ANDROID_STORE_PASSWORD." }
    Write-Host "[OK] All 4 GitHub Actions signing secrets uploaded to $Repo!" -ForegroundColor Green
} else {
    $Base64 | Set-Clipboard
    Write-Host "`n[OK] ANDROID_KEYSTORE_BASE64 has been copied to your clipboard." -ForegroundColor Green
    Write-Host "Add these 4 secrets at https://github.com/$Repo/settings/secrets/actions :" -ForegroundColor Yellow
    Write-Host "  1. ANDROID_KEYSTORE_BASE64  (paste from clipboard)"
    Write-Host "  2. ANDROID_KEY_ALIAS        ($Alias)"
    Write-Host "  3. ANDROID_KEY_PASSWORD     (your key password)"
    Write-Host "  4. ANDROID_STORE_PASSWORD   (your store password)"
}

Write-Host "`nIMPORTANT:" -ForegroundColor Yellow
Write-Host "  - Back up $FullKeystorePath and its passwords safely (password manager + offline copy)."
Write-Host "  - Losing it prevents future in-place Android app updates."
Write-Host "  - Also ensure R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_ACCOUNT_ID are set in GitHub Secrets."

