[CmdletBinding()]
param(
  [switch]$ScanAll
)

$ErrorActionPreference = 'Stop'

if ($ScanAll) {
  $paths = @(git ls-files)
} else {
  $changed = @(
    (git diff --cached --name-only --diff-filter=ACMRT)
    (git diff --name-only --diff-filter=ACMRT)
    (git ls-files --others --exclude-standard)
  ) | Where-Object { $_ } | Sort-Object -Unique

  if ($changed.Count -gt 0) {
    $paths = $changed
  } else {
    # Fallback for clean CI push checkouts where diff is empty
    $paths = @(git ls-files)
  }
}

$blockedPathPattern = '(^|/)(\.env(?:\.[^/]+)?|.*\.(pem|key|p12|jks|keystore)|key\.properties)$'
$allowedEnvFiles = '(^|/)(\.env\.example|\.env\.development)$'
$blockedContentPattern = 'BEGIN [A-Z ]*PRIVATE KEY|AKIA[0-9A-Z]{16}|R2_SECRET_ACCESS_KEY\s*=\s*(?!replace-with-|your-|<|$)|R2_S3_API_KEY\s*=\s*(?!replace-with-|your-|<|$)'
$violations = @()

foreach ($path in $paths) {
  if (-not $path) { continue }
  $normalizedPath = $path.Replace('\', '/')
  if ($normalizedPath -match $blockedPathPattern -and $normalizedPath -notmatch $allowedEnvFiles) {
    $violations += "credential-like path: $normalizedPath"
    continue
  }

  if (Test-Path -LiteralPath $path -PathType Leaf) {
    $content = Get-Content -LiteralPath $path -Raw -ErrorAction SilentlyContinue
    if ($content -and $content -match $blockedContentPattern) {
      $violations += "credential-like content: $normalizedPath"
    }
  }
}

if ($violations.Count -gt 0) {
  Write-Error ("Secret scan failed:`n" + ($violations -join "`n"))
  exit 1
}

Write-Output 'Secret scan passed.'
