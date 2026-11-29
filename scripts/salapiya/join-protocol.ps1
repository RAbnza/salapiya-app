param([switch]$Remove, [ValidateSet('Release', 'Debug')][string]$Build = 'Release')
# Invite links (0.8, 16.6): points salapiya:// at a local build for review,
# for the current user only. The installer registers it for an installed app;
# this is for the build in build/windows/x64/runner. -Remove undoes it.
$ErrorActionPreference = 'Stop'
$repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$exePath = [IO.Path]::GetFullPath((Join-Path $repoRoot "apps/salapiya/build/windows/x64/runner/$Build/salapiya.exe"))
$registryPath = 'Registry::HKEY_CURRENT_USER\Software\Classes\salapiya'
$commandPath = "$registryPath\shell\open\command"
$command = '"' + $exePath + '" "%1"'
if (Test-Path -LiteralPath $registryPath) {
  $current = if (Test-Path -LiteralPath $commandPath) { (Get-Item -LiteralPath $commandPath).GetValue('') } else { $null }
  if ($current -ne $command) {
    throw "salapiya:// already points at $current; leaving it alone. Uninstall Salapiya or remove it by hand first."
  }
  if ($Remove) {
    Remove-Item -LiteralPath $registryPath -Recurse
    Write-Output 'Removed the review build''s salapiya:// link.'
  } else { Write-Output 'salapiya:// already opens this build.' }
} elseif ($Remove) {
  Write-Output 'Nothing to remove.'
} else {
  if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) { throw "Build $Build first: $exePath is missing." }
  New-Item -Path $commandPath -Force | Out-Null
  Set-Item -LiteralPath $registryPath -Value 'URL:Salapiya invite link'
  New-ItemProperty -LiteralPath $registryPath -Name 'URL Protocol' -Value '' -PropertyType String | Out-Null
  Set-Item -LiteralPath $commandPath -Value $command
  Write-Output "salapiya:// now opens $exePath."
}
