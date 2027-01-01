param([Parameter(Mandatory)][string]$Version, [switch]$RequireSigned)
$ErrorActionPreference = 'Stop'
function Test-IranProxyFile([string]$Path) {
    $metadata = (Get-Item -LiteralPath $Path).VersionInfo
    if ($metadata.ProductName -cne 'IranProxy' -or $metadata.ProductVersion -cne $Version -or $metadata.FileVersion -cne $Version) {
        throw "Unexpected metadata for $Path ($($metadata.ProductName) $($metadata.ProductVersion) $($metadata.FileVersion))"
    }
    if ($RequireSigned) {
        $signature = Get-AuthenticodeSignature -LiteralPath $Path
        if ($signature.Status -ne 'Valid' -or !$signature.TimeStamperCertificate -or
            $signature.SignerCertificate.GetNameInfo('SimpleName', $false) -cne 'SignPath Foundation') {
            throw "Missing or unexpected publisher, timestamp or signature on $Path"
        }
    }
    Write-Output "Verified $Path (IranProxy $Version)"
}

$hostPath = 'build/windows/x64/runner/Release/iranproxy.exe'
Test-IranProxyFile $hostPath
foreach ($prefix in @('IranProxy-', 'IranProxy-Lite-')) {
    Test-IranProxyFile "${prefix}Setup-x64.exe"
    $archive = [IO.Compression.ZipFile]::OpenRead((Resolve-Path "${prefix}windows-x64.zip").Path)
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "$([guid]::NewGuid()).exe"
    try {
        foreach ($name in @('LICENSE','PRIVACY.md','SIGNING.md','iranproxy.exe')) {
            if (!$archive.GetEntry($name)) { throw "Missing $name in ${prefix}windows-x64.zip" }
        }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry('iranproxy.exe'), $tmp)
        if ((Get-FileHash $tmp).Hash -ne (Get-FileHash $hostPath).Hash) { throw 'Launcher changed in ZIP' }
        Test-IranProxyFile $tmp
    } finally {
        $archive.Dispose()
        if (Test-Path $tmp) { Remove-Item -LiteralPath $tmp }
    }
}
