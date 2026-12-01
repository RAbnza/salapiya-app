param(
  [Parameter(Mandatory=$true)][string]$BaselineInstaller,
  [Parameter(Mandatory=$true)][string]$CandidateInstaller,
  [Parameter(Mandatory=$true)][string]$CandidateBundle,
  [Parameter(Mandatory=$true)][string]$TestRoot,
  # What each installer should leave installed, e.g. 0.7.80+10 and 0.7.81+11.
  [Parameter(Mandatory=$true)][string]$BaselineVersion,
  [Parameter(Mandatory=$true)][string]$CandidateVersion,
  # Updates (0.8): run the candidate as the app does, with /RELAUNCH, and check
  # setup opened the installed app. It opens the app, so only in an account
  # with no Salapiya profile.
  [switch]$CheckRelaunch
)
# Actual per-user staging installation. Never launches an unknown owner profile.
# No screenshots, trust-store changes, SmartScreen changes or signing claims.
$ErrorActionPreference='Stop'
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$allowed=[IO.Path]::GetFullPath((Join-Path $repo 'out'))+[IO.Path]::DirectorySeparatorChar
$target=[IO.Path]::GetFullPath($TestRoot)
if(-not $target.StartsWith($allowed,[StringComparison]::OrdinalIgnoreCase)) { throw 'Installer testing must use a dedicated repository out directory.' }
$key='HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{6345880B-55F4-478B-BB8C-60D67321621C}_is1'
if(Test-Path -LiteralPath $key) { throw 'An existing installed Salapiya package is present. Preserve it; use a separate Windows test account.' }
if(Test-Path -LiteralPath $target) { throw 'Choose a new empty installer test directory; previous evidence is preserved.' }
foreach($file in @($BaselineInstaller,$CandidateInstaller,(Join-Path $CandidateBundle 'salapiya.exe'))) {
  if(-not(Test-Path -LiteralPath $file -PathType Leaf)) { throw 'Build the checked baseline and candidate first.' }
}
$evidence=Join-Path $target 'evidence'
$install=Join-Path $target 'installed'
New-Item -ItemType Directory -Path $evidence -Force | Out-Null
$support=Join-Path $env:APPDATA 'dev.salapiya\Salapiya'
if($CheckRelaunch -and (Test-Path -LiteralPath (Join-Path $support 'local-v1'))) { throw 'The relaunch check opens Salapiya. Run it in an account with no Salapiya profile.' }
function Protected-Inventory {
  $files=@()
  $profile=Join-Path $support 'local-v1'
  if(Test-Path -LiteralPath $profile) { $files+=@(Get-ChildItem -LiteralPath $profile -File -Recurse) }
  foreach($name in @('flutter_secure_storage.dat','flutter_secure_storage.dat.bak')) {
    $vault=Join-Path $support $name
    if(Test-Path -LiteralPath $vault) { $files+=Get-Item -LiteralPath $vault }
  }
  $entries=@($files | Sort-Object FullName | ForEach-Object { $_.FullName+'|'+(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash })
  return ($entries -join "`n")
}
$before=Protected-Inventory
# The installer registers both for the current user: the OAuth callback and,
# since 0.8 (16.6), salapiya: for invite links. Each is kept and put back.
$protocols=@(
  @{ name='dev.salapiya.p0'; backup=(Join-Path $evidence 'original-callback.reg') },
  @{ name='salapiya'; backup=(Join-Path $evidence 'original-join-link.reg') }
)
foreach($protocol in $protocols) {
  $protocol.path="HKCU:\Software\Classes\$($protocol.name)"
  $protocol.existed=Test-Path -LiteralPath $protocol.path
  if($protocol.existed) {
    & reg.exe export "HKCU\Software\Classes\$($protocol.name)" $protocol.backup /y | Out-Null
    if($LASTEXITCODE -ne 0) { throw "Could not preserve the original $($protocol.name) registration." }
  }
}
$links=@((Join-Path ([Environment]::GetFolderPath('Programs')) 'Salapiya.lnk'),(Join-Path ([Environment]::GetFolderPath('Desktop')) 'Salapiya.lnk'))
$originalLinks=@{}
for($i=0;$i -lt $links.Count;$i++) {
  if(Test-Path -LiteralPath $links[$i]) {
    $saved=Join-Path $evidence "original-shortcut-$i.lnk"
    Copy-Item -LiteralPath $links[$i] -Destination $saved
    $originalLinks[$links[$i]]=$saved
  }
}
function Install-Staging([string]$file,[string]$log,[switch]$relaunch) {
  $arguments=@('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/SP-',('/DIR="'+$install+'"'),('/LOG="'+$log+'"'))
  if($relaunch) { $arguments+='/RELAUNCH' }
  $process=Start-Process -FilePath ([IO.Path]::GetFullPath($file)) -WindowStyle Hidden -ArgumentList $arguments -PassThru -Wait
  return $process.ExitCode
}
# The app setup opened from the test folder, if any, within 30 seconds.
function Wait-Relaunched {
  $exe=[IO.Path]::GetFullPath((Join-Path $install 'salapiya.exe'))
  for($i=0;$i -lt 60;$i++) {
    $found=@(Get-Process -Name salapiya -ErrorAction SilentlyContinue | Where-Object { $_.Path -and [IO.Path]::GetFullPath($_.Path).Equals($exe,[StringComparison]::OrdinalIgnoreCase) })
    if($found.Count -gt 0) { return $found }
    Start-Sleep -Milliseconds 500
  }
  return @()
}
$proof=[ordered]@{ measuredAt=[DateTime]::UtcNow.ToString('o'); stagingUnsigned=$true; screenshots=$false; applicationLaunched=$false; syntheticProfileUpgrade=$false }
try {
  if((Install-Staging $BaselineInstaller (Join-Path $evidence 'baseline-install.log')) -ne 0) { throw 'Baseline installer did not complete.' }
  if((Get-Item -LiteralPath (Join-Path $install 'salapiya.exe')).VersionInfo.ProductVersion -ne $BaselineVersion) { throw 'Unexpected installed update baseline.' }
  if((Protected-Inventory) -cne $before) { throw 'Protected local files changed during baseline installation. Stop for review.' }
  $proof.freshBaselineInstall=$true
  if((Install-Staging $CandidateInstaller (Join-Path $evidence 'candidate-upgrade.log') -relaunch:$CheckRelaunch) -ne 0) { throw 'Candidate upgrade did not complete.' }
  if($CheckRelaunch) {
    $opened=Wait-Relaunched
    if($opened.Count -eq 0) { throw 'Setup did not open Salapiya after a /RELAUNCH update.' }
    $opened | Stop-Process -Force
    Start-Sleep -Seconds 1
    $proof.applicationLaunched=$true
    $proof.relaunchedAfterUpdate=$true
  }
  $version=(Get-Item -LiteralPath (Join-Path $install 'salapiya.exe')).VersionInfo.ProductVersion
  if($version -ne $CandidateVersion) { throw 'Unexpected installed candidate identity.' }
  $proof.installedVersion=$version
  $proof.installedDisplayVersion=(Get-ItemProperty -LiteralPath $key).DisplayVersion
  $verified=0
  $bundleRoot=[IO.Path]::GetFullPath($CandidateBundle)
  foreach($file in Get-ChildItem -LiteralPath $bundleRoot -File -Recurse) {
    $relative=$file.FullName.Substring($bundleRoot.Length).TrimStart('\')
    $installedFile=Join-Path $install $relative
    if(-not(Test-Path -LiteralPath $installedFile) -or (Get-FileHash -LiteralPath $file.FullName).Hash -ne (Get-FileHash -LiteralPath $installedFile).Hash) { throw 'Installed payload differs from the complete candidate bundle.' }
    $verified++
  }
  $proof.payloadFilesVerified=$verified
  $proof.packageUpgrade=$true
  foreach($protocol in $protocols) {
    # The updater's test builds (0.7.80, 0.7.81) predate invite links, so
    # salapiya: is checked only when the candidate registered it.
    if($protocol.name -eq 'salapiya' -and -not (Test-Path -LiteralPath $protocol.path)) { continue }
    $command=(Get-ItemProperty -LiteralPath ($protocol.path+'\shell\open\command')).'(default)'
    if(-not $command.Contains((Join-Path $install 'salapiya.exe'))) { throw "Installer $($protocol.name) registration does not target the installed candidate." }
  }
  $proof.callbackRegistration=$true
  $proof.joinLinkRegistration=Test-Path -LiteralPath 'HKCU:\Software\Classes\salapiya'
  if((Protected-Inventory) -cne $before) { throw 'Protected local files changed during candidate upgrade.' }
  $downgrade=Install-Staging $BaselineInstaller (Join-Path $evidence 'downgrade-rejection.log')
  if($downgrade -eq 0 -or (Get-Item -LiteralPath (Join-Path $install 'salapiya.exe')).VersionInfo.ProductVersion -ne $version) { throw 'Ordinary downgrade was not rejected safely.' }
  $proof.ordinaryDowngradeRejected=$true
  $proof.downgradeExitCode=$downgrade
} finally {
  # Only uninstall the package this script just installed at the checked target.
  if(Test-Path -LiteralPath $key) {
    $location=(Get-ItemProperty -LiteralPath $key).InstallLocation
    if(-not $location -or -not [IO.Path]::GetFullPath($location).TrimEnd('\').Equals($install,[StringComparison]::OrdinalIgnoreCase)) { throw 'Installed location changed. No unrelated package was uninstalled.' }
    $uninstaller=Join-Path $install 'unins000.exe'
    $process=Start-Process -FilePath $uninstaller -WindowStyle Hidden -ArgumentList @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART',('/LOG="'+(Join-Path $evidence 'uninstall.log')+'"')) -PassThru -Wait
    if($process.ExitCode -ne 0) { throw 'Staging uninstallation did not complete.' }
    $proof.uninstalled=$true
  }
  foreach($protocol in $protocols) {
    if($protocol.existed) {
      # Windows PowerShell classifies reg.exe's successful stderr message as an
      # error record. Inspect the native exit code without aborting cleanup.
      $previousAction=$ErrorActionPreference
      try {
        $ErrorActionPreference='Continue'
        & reg.exe import $protocol.backup 2>&1 | Out-Null
        $registryExit=$LASTEXITCODE
      } finally { $ErrorActionPreference=$previousAction }
      if($registryExit -ne 0) { throw "Restore the preserved $($protocol.name) registration before continuing." }
    } elseif(Test-Path -LiteralPath $protocol.path) { Remove-Item -LiteralPath $protocol.path -Recurse }
  }
  foreach($link in $links) {
    if($originalLinks.ContainsKey($link)) { Copy-Item -LiteralPath $originalLinks[$link] -Destination $link -Force }
    elseif(Test-Path -LiteralPath $link) { Remove-Item -LiteralPath $link }
  }
  $proof.originalCallbackAndShortcutsRestored=$true
  if((Protected-Inventory) -cne $before) { throw 'Protected profile/key bytes changed. Preserve evidence; no reset is authorized.' }
  $proof.protectedProfileAndKeyBytesUnchanged=$true
  $proof | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $evidence 'installer-proof.json') -Encoding UTF8
}
$proof | ConvertTo-Json -Depth 4
