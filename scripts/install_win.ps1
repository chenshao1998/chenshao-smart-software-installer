param(
    [Parameter(Mandatory=$true)]
    [string]$InstallerPath,

    [Parameter(Mandatory=$true)]
    [string]$AppName,

    [string]$InstallRoot = "D:\Software",

    [switch]$KeepInstaller
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $InstallerPath)) {
    Write-Error "Installer not found: $InstallerPath"
    exit 1
}

# Enforce non-C drive policy by default
$targetDrive = Split-Path -Path $InstallRoot -Qualifier
if ($targetDrive -eq "C:") {
    Write-Error "Refusing to install to C: drive by default. Specify a non-C InstallRoot or get explicit user approval."
    exit 1
}
if (-not (Test-Path "$targetDrive\")) {
    Write-Error "Target drive $targetDrive does not exist. Check available drives and ask the user before proceeding."
    exit 1
}

# Basic check that file is not an HTML error page
$headBytes = [System.IO.File]::ReadAllBytes($InstallerPath) | Select-Object -First 64
$headText = [System.Text.Encoding]::UTF8.GetString($headBytes)
if ($headText -match "^\s*<(?:!DOCTYPE|html|HTML)") {
    Write-Error "Downloaded file appears to be an HTML page, not a valid installer."
    exit 1
}

$targetDir = Join-Path $InstallRoot $AppName
New-Item -ItemType Directory -Force -Path $targetDir | Out-Null

$ext = [System.IO.Path]::GetExtension($InstallerPath).ToLower()
$verified = $false

function New-DesktopShortcut {
    param([string]$ExePath, [string]$ShortcutName)
    $desktop = [Environment]::GetFolderPath("Desktop")
    $lnkPath = Join-Path $desktop "$ShortcutName.lnk"
    $wsh = New-Object -ComObject WScript.Shell
    $sc = $wsh.CreateShortcut($lnkPath)
    $sc.TargetPath = $ExePath
    $sc.WorkingDirectory = Split-Path $ExePath -Parent
    $sc.Save()
    Write-Host "Created desktop shortcut: $lnkPath"
}

switch ($ext) {
    ".zip" {
        Write-Host "Extracting ZIP to $targetDir ..."
        Expand-Archive -Path $InstallerPath -DestinationPath $targetDir -Force
        $exe = Get-ChildItem -Path $targetDir -Filter "*.exe" -Recurse | Where-Object { $_.Name -notmatch "unins|setup|update" } | Select-Object -First 1
        if ($exe) {
            New-DesktopShortcut -ExePath $exe.FullName -ShortcutName $AppName
            Write-Host "[VERIFIED] Extracted and found main executable: $($exe.FullName)"
            $verified = $true
        } elseif ((Get-ChildItem -Path $targetDir).Count -gt 0) {
            Write-Host "[VERIFIED] Extracted files to $targetDir"
            $verified = $true
        }
    }

    ".msi" {
        $logFile = Join-Path $env:TEMP "${AppName}_msi_install.log"
        Write-Host "Installing MSI to $targetDir ..."
        $args = "/i `"$InstallerPath`" INSTALLDIR=`"$targetDir`" TARGETDIR=`"$targetDir`" APPDIR=`"$targetDir`" /qn /norestart /L*v `"$logFile`""
        $proc = Start-Process -FilePath "msiexec.exe" -ArgumentList $args -Wait -PassThru
        if ($proc.ExitCode -eq 0 -or $proc.ExitCode -eq 3010) {
            if ((Get-ChildItem -Path $targetDir -ErrorAction SilentlyContinue).Count -gt 0) {
                Write-Host "[VERIFIED] MSI installed to $targetDir (ExitCode: $($proc.ExitCode))"
                $verified = $true
            } else {
                Write-Warning "MSI succeeded (ExitCode: $($proc.ExitCode)) but $targetDir is empty. The MSI may ignore custom path properties. Check log: $logFile"
                exit 2
            }
        } else {
            Write-Error "MSI installation failed with ExitCode: $($proc.ExitCode). See log: $logFile"
            exit 1
        }
    }

    ".exe" {
        # Inspect binary strings to identify installer framework (Inno Setup vs NSIS)
        $rawContent = [System.IO.File]::ReadAllText($InstallerPath, [System.Text.Encoding]::ASCII)
        $proc = $null

        if ($rawContent -match "Inno Setup") {
            Write-Host "Detected Inno Setup installer. Installing to $targetDir ..."
            $proc = Start-Process -FilePath $InstallerPath -ArgumentList "/VERYSILENT /NORESTART /DIR=`"$targetDir`"" -Wait -PassThru
        } elseif ($rawContent -match "NullsoftInst") {
            Write-Host "Detected NSIS installer. Installing to $targetDir ..."
            # NSIS requires /D= to be the last parameter without quotes
            $proc = Start-Process -FilePath $InstallerPath -ArgumentList "/S /D=$targetDir" -Wait -PassThru
        } else {
            Write-Warning "[UNSUPPORTED_SILENT_DIR] Cannot reliably verify silent D:\ installation for this .exe installer."
            Write-Host "Options: (1) Download a portable .zip version; (2) Run interactively to pick $targetDir; (3) Ask user for permission."
            exit 3
        }

        if ($proc.ExitCode -eq 0 -or $proc.ExitCode -eq 3010) {
            if ((Get-ChildItem -Path $targetDir -ErrorAction SilentlyContinue).Count -gt 0) {
                Write-Host "[VERIFIED] EXE installed to $targetDir (ExitCode: $($proc.ExitCode))"
                $verified = $true
            } else {
                Write-Warning "Installer exited with $($proc.ExitCode), but $targetDir is empty. Do not delete installer yet."
                exit 2
            }
        } else {
            Write-Error "EXE installer failed with ExitCode: $($proc.ExitCode)"
            exit 1
        }
    }

    default {
        Write-Error "Unsupported Windows installer format: $ext"
        exit 1
    }
}

if ($verified -and -not $KeepInstaller) {
    Remove-Item -Path $InstallerPath -Force
    Write-Host "[CLEANED] Deleted installer: $InstallerPath"
    $parentDir = Split-Path -Path $InstallerPath -Parent
    if ((Split-Path -Path $parentDir -Leaf) -eq "_agent_installer_tmp") {
        if ((Get-ChildItem -Path $parentDir -ErrorAction SilentlyContinue).Count -eq 0) {
            Remove-Item -Path $parentDir -Force
        }
    }
}
