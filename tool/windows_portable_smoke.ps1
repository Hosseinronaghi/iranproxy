$ErrorActionPreference = 'Stop'
foreach ($edition in @('full','lite')) {
  $archive = if ($edition -eq 'lite') { 'IranProxy-Lite-windows-x64.zip' } else { 'IranProxy-windows-x64.zip' }
  $folder = Join-Path $env:RUNNER_TEMP ("Portable QA " + $edition + " " + [guid]::NewGuid().ToString())
  Expand-Archive -LiteralPath $archive -DestinationPath $folder
  $marker = (Get-Content -Raw (Join-Path $folder 'data/edition.txt')).Trim()
  if ($marker -ne "portable-$edition") {throw 'Expected portable flag'}
  $exe = Join-Path $folder 'iranproxy.exe'
  $app = Start-Process -FilePath $exe -WorkingDirectory $env:RUNNER_TEMP -PassThru
  try {
    $limit = (Get-Date).AddSeconds(35)
    do {
      Start-Sleep -Milliseconds 400
      $app.Refresh()
      if ($app.HasExited) { throw "Early exit in $edition" }
    } while (($app.MainWindowHandle -eq 0) -and ((Get-Date) -lt $limit))
    if ($app.MainWindowHandle -eq 0) {throw "No first frame in $edition"}
    if (Test-Path (Join-Path $folder 'UserData/iranproxy.sqlite')) {throw 'Unexpected vault before consent'}
    Write-Output "PASS $edition first frame from a different working directory"
  } finally {
    if (!$app.HasExited) {
      $null = $app.CloseMainWindow()
      if (!$app.WaitForExit(6000)) { $app.Kill(); $app.WaitForExit() }
    }
  }
}
