# Fails when a Markdown file links to a path that does not exist.
# Run from CI or by hand: pwsh tools/scripts/check_doc_links.ps1
#Requires -Version 5.1

$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Push-Location $root
try {
  $missing = New-Object System.Collections.Generic.List[string]
  $checked = 0

  $files = & git ls-files '*.md'
  foreach ($file in $files) {
    $full = Join-Path $root $file
    if (-not (Test-Path -LiteralPath $full)) { continue }
    $text = [IO.File]::ReadAllText($full)

    foreach ($m in [regex]::Matches($text, '\[[^\]]*\]\(([^)]+)\)')) {
      $target = $m.Groups[1].Value.Trim()
      # External links, anchors and mail are not this check's job.
      if ($target -match '^(https?:|mailto:|#)') { continue }
      $target = ($target -split '#')[0]
      if ([string]::IsNullOrWhiteSpace($target)) { continue }

      $target = [uri]::UnescapeDataString($target)
      $checked++
      $resolved = if ($target.StartsWith('/')) {
        Join-Path $root $target.TrimStart('/')
      } else {
        Join-Path (Split-Path $full -Parent) $target
      }
      if (-not (Test-Path -LiteralPath $resolved)) {
        $missing.Add("${file} -> ${target}")
      }
    }
  }

  if ($missing.Count -gt 0) {
    Write-Host "Broken relative links: $($missing.Count) of $checked"
    $missing | ForEach-Object { Write-Host "  $_" }
    exit 1
  }

  Write-Host "Documentation links OK ($checked checked)."
  exit 0
}
finally {
  Pop-Location
}
