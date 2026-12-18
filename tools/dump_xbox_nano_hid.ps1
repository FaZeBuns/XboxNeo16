<#
.SYNOPSIS
    Lists connected Microsoft (VID 0x045E) HID & Bluetooth game controllers on Windows.
.DESCRIPTION
    Useful for verifying the exact Vendor ID, Product ID, and HID hardware IDs of an
    Xbox Nano ("Neo") Controller (0x045E:0x0B4F BLE / 0x045E:0x0B4E USB) before testing on iOS 16.
#>

Write-Host "=== Microsoft (0x045E) HID / Bluetooth Controllers ===" -ForegroundColor Cyan

$devices = Get-PnpDevice -PresentOnly | Where-Object {
    $_.InstanceId -match "VID_045E|VID&0002045E|045E" -and
    ($_.Class -in @("HIDClass", "Bluetooth", "XboxComposite", "XnaComposite", "USB"))
}

if (-not $devices) {
    Write-Host "No Microsoft (0x045E) controllers currently connected." -ForegroundColor Yellow
    Write-Host "Pair your Xbox Nano via Bluetooth or plug it in via USB-C and re-run this script."
    exit 0
}

foreach ($dev in $devices) {
    $hwIds = (Get-PnpDeviceProperty -InstanceId $dev.InstanceId -KeyName "DEVPKEY_Device_HardwareIds" -ErrorAction SilentlyContinue).Data
    $pidMatch = [regex]::Match(($hwIds -join " "), "PID[_&]([0-9A-Fa-f]{4})")
    $pidHex = if ($pidMatch.Success) { "0x" + $pidMatch.Groups[1].Value.ToUpper() } else { "Unknown" }

    [PSCustomObject]@{
        Name       = $dev.FriendlyName
        Class      = $dev.Class
        Status     = $dev.Status
        ProductID  = $pidHex
        HardwareID = ($hwIds | Select-Object -First 1)
    }
} | Format-Table -AutoSize
