param(
    [string]$AddOnsPath = "D:\Games\Battle.net\World of Warcraft\_forever_\Interface\AddOns",
    [switch]$BackupExisting
)

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
& python -B (Join-Path $PSScriptRoot "validate_toc.py")
if ($LASTEXITCODE -ne 0) { throw "Package validation failed" }

if (-not (Test-Path $AddOnsPath)) {
    throw "AddOns folder not found: $AddOnsPath"
}

$Junctions = @(
    @{
        Name   = "HearthCore"
        Target = $RepoRoot
    },
    @{
        Name   = "HearthCore_Chat"
        Target = (Join-Path $RepoRoot "HearthCore_Chat")
    },
    @{
        Name   = "HearthCore_Minimap"
        Target = (Join-Path $RepoRoot "HearthCore_Minimap")
    },
    @{
        Name   = "HearthCore_BiS"
        Target = (Join-Path $RepoRoot "HearthCore_BiS")
    },
    @{
        Name   = "HearthCore_BiS_Data"
        Target = (Join-Path $RepoRoot "HearthCore_BiS_Data")
    },
    @{
        Name   = "HearthCore_Export"
        Target = (Join-Path $RepoRoot "HearthCore_Export")
    },
    @{
        Name   = "HearthCore_Loot"
        Target = (Join-Path $RepoRoot "HearthCore_Loot")
    },
    @{
        Name   = "HearthCore_QoL"
        Target = (Join-Path $RepoRoot "HearthCore_QoL")
    }
)

Write-Output "=== Creating NTFS junctions in $AddOnsPath ==="
foreach ($j in $Junctions) {
    $linkPath = Join-Path $AddOnsPath $j.Name
    $targetPath = $j.Target

    if (-not (Test-Path $targetPath)) {
        throw "Junction target does not exist: $targetPath"
    }

    if (Test-Path -LiteralPath $linkPath) {
        $existing = Get-Item -LiteralPath $linkPath -Force
        if ($existing.LinkType -eq "Junction" -and $existing.Target -eq $targetPath) {
            Write-Output "Already linked: $linkPath"
            continue
        }
        if (-not $BackupExisting) {
            throw "Existing path at $linkPath. Use -BackupExisting to rename it first."
        }
        $backupName = $j.Name + ".backup-" + (Get-Date -Format "yyyyMMdd-HHmmss")
        Rename-Item -LiteralPath $linkPath -NewName $backupName -ErrorAction Stop
    }

    New-Item -ItemType Junction -Path $linkPath -Target $targetPath | Out-Null
    Write-Output "Linked: $linkPath -> $targetPath"
}

Write-Output "Setup complete."
