# Installs Snowy for Windows (https://github.com/Elshod09K/snowy) for the current account.
#   irm https://snowy.elshod.xyz/install.ps1 | iex
# It reads the current version from snowy.elshod.xyz, downloads that installer from GitHub,
# checks it against its published SHA-256, installs it silently and opens Snowy.
# No admin rights are needed and nothing outside Snowy's own folder is changed.

& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'   # the progress bar makes downloads in Windows PowerShell very slow
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $build = [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber
    if ($build -lt 22000) { Write-Host 'Snowy needs Windows 11.' -ForegroundColor Red; return }

    $arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    $arch = switch ($arch) { 'ARM64' { 'arm64' } 'AMD64' { 'x64' } default { $null } }
    if (-not $arch) { Write-Host 'Snowy needs a 64-bit PC (x64 or Arm).' -ForegroundColor Red; return }

    $version = (Invoke-RestMethod -UseBasicParsing 'https://snowy.elshod.xyz/windows/update.json').version
    if ($version -notmatch '^\d+\.\d+\.\d+\.\d+$') { Write-Host 'Could not read the current Snowy version.' -ForegroundColor Red; return }
    $name = "Snowy-Setup-$arch.exe"
    $base = "https://github.com/Elshod09K/snowy/releases/download/windows-v$version"

    $work = Join-Path ([IO.Path]::GetTempPath()) ("snowy-" + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    try {
        Write-Host "Downloading Snowy $version ($arch)..."
        $setup = Join-Path $work $name
        Invoke-WebRequest -UseBasicParsing "$base/$name" -OutFile $setup
        # GitHub serves the checksum as a binary file, so save it and read it back as text.
        $sumFile = "$setup.sha256"
        Invoke-WebRequest -UseBasicParsing "$base/$name.sha256" -OutFile $sumFile
        $expected = ((Get-Content -LiteralPath $sumFile -Raw).Trim() -split '\s+')[0]
        $actual = (Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash
        if ($actual -ne $expected.ToUpperInvariant()) {
            Write-Host 'The download does not match its checksum. Nothing was installed.' -ForegroundColor Red
            return
        }

        # Setup refuses to replace a running copy, so close Snowy first.
        Get-Process -Name Snowy -ErrorAction SilentlyContinue | Stop-Process -Force
        Start-Sleep -Milliseconds 500

        Write-Host 'Installing...'
        $result = Start-Process -FilePath $setup -ArgumentList '/S' -PassThru -Wait
        $app = Join-Path $env:LOCALAPPDATA 'Programs\Snowy\Snowy.exe'
        if ($result.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $app)) {
            Write-Host "Setup did not finish (exit code $($result.ExitCode))." -ForegroundColor Red
            return
        }
        Start-Process -FilePath $app
        Write-Host 'Snowy is installed and running. Look for the snowflake near the clock (or under the ^ arrow).' -ForegroundColor Green
    }
    finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}
