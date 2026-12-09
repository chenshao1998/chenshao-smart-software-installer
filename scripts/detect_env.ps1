$ErrorActionPreference = "Stop"

$arch = $env:PROCESSOR_ARCHITECTURE
$osInfo = Get-CimInstance Win32_OperatingSystem

Write-Host "=== Environment Detection ==="
Write-Host "OS: $($osInfo.Caption) ($($osInfo.Version))"
Write-Host "Raw Arch: $arch"

switch ($arch.ToUpper()) {
    "AMD64" { Write-Host "Preferred Keywords: x64, win64, amd64, 64-bit" }
    "ARM64" { Write-Host "Preferred Keywords: arm64, aarch64" }
    default { Write-Host "Preferred Keywords: x86, win32, 32-bit" }
}

Write-Host "`n=== Available Disks ==="
$disks = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Used -ne $null -or $_.Free -ne $null }
foreach ($d in $disks) {
    $freeGB = [math]::Round($d.Free / 1GB, 2)
    Write-Host "$($d.Name):\ - Free: ${freeGB} GB"
}

if (Test-Path "D:\") {
    Write-Host "`nDefault Install Root: D:\Software"
    Write-Host "Temp Download Dir: D:\Temp\_agent_installer_tmp"
} else {
    $otherDisk = $disks | Where-Object { $_.Name -ne "C" } | Select-Object -First 1
    if ($otherDisk) {
        Write-Host "`n[WARNING] D:\ drive not found. Alternative non-C drive: $($otherDisk.Name):\"
        Write-Host "Suggested Install Root: $($otherDisk.Name):\Software"
    } else {
        Write-Host "`n[WARNING] D:\ drive not found and no other non-C drive exists. Ask user before installing to C:\."
    }
}
