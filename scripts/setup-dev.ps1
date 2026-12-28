param(
    [string]$AddOnsPath = "D:\Games\Battle.net\World of Warcraft\_forever_\Interface\AddOns",
    [switch]$ForceRefreshLibs
)

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$LibsRoot = Join-Path $RepoRoot "Libs"

$Libraries = @(
    @{
        Name = "LibStub"
        File = "LibStub.lua"
        Url  = "https://repos.wowace.com/wow/libstub/tags/1.0/LibStub.lua"
    },
    @{
        Name = "CallbackHandler-1.0"
        File = "CallbackHandler-1.0.lua"
        Url  = "https://repos.wowace.com/wow/callbackhandler/trunk/CallbackHandler-1.0/CallbackHandler-1.0.lua"
    },
    @{
        Name = "LibDataBroker-1.1"
        File = "LibDataBroker-1.1.lua"
        Url  = "https://raw.githubusercontent.com/tekkub/libdatabroker-1-1/master/LibDataBroker-1.1.lua"
    },
    @{
        Name = "LibDBIcon-1.0"
        File = "LibDBIcon-1.0.lua"
        Url  = "https://repos.wowace.com/wow/libdbicon-1-0/trunk/LibDBIcon-1.0/LibDBIcon-1.0.lua"
    }
)

Write-Output "=== Fetching external libraries into $LibsRoot ==="
foreach ($lib in $Libraries) {
    $destDir = Join-Path $LibsRoot $lib.Name
    $destFile = Join-Path $destDir $lib.File
    if (-not (Test-Path $destDir)) {
        New-Item -ItemType Directory -Path $destDir -Force | Out-Null
    }

    if ($ForceRefreshLibs -or -not (Test-Path $destFile)) {
        Write-Output "Downloading $($lib.Name)/$($lib.File)..."
        $downloaded = $false
        $curlCmd = Get-Command "curl.exe" -ErrorAction SilentlyContinue
        if ($curlCmd) {
            $prevPref = $ErrorActionPreference
            $ErrorActionPreference = "Continue"
            & curl.exe -fsSL $lib.Url -o $destFile 2>$null | Out-Null
            $curlExit = $LASTEXITCODE
            $ErrorActionPreference = $prevPref
            if ($curlExit -eq 0) {
                $downloaded = $true
            }
        }
        if (-not $downloaded) {
            $pythonCmd = Get-Command "python" -ErrorAction SilentlyContinue
            if ($pythonCmd) {
                & python -c "import sys, urllib.request; data = urllib.request.urlopen(sys.argv[1], timeout=20).read(); open(sys.argv[2], 'wb').write(data)" $lib.Url $destFile
                if ($LASTEXITCODE -eq 0) {
                    $downloaded = $true
                }
            }
        }
        if (-not $downloaded) {
            Invoke-WebRequest -Uri $lib.Url -OutFile $destFile -UseBasicParsing -TimeoutSec 20
        }
    } else {
        Write-Output "Already present: $($lib.Name)/$($lib.File)"
    }

    if (-not (Test-Path $destFile)) {
        throw "Missing library file after download: $destFile"
    }
    $item = Get-Item $destFile
    if ($item.Length -lt 200) {
        throw "Downloaded library file looks too small ($($item.Length) bytes): $destFile"
    }
    $head = (Get-Content -Path $destFile -TotalCount 5) -join "`n"
    if ($head -match "<html|<!DOCTYPE") {
        throw "Downloaded library file appears to be HTML instead of Lua: $destFile"
    }
}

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
        $isReparse = [bool]($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint)
        if ($isReparse) {
            Write-Output "Removing existing junction/link: $linkPath"
            [System.IO.Directory]::Delete($linkPath)
        } elseif ($existing.PSIsContainer) {
            Write-Output "Removing existing directory copy: $linkPath"
            Remove-Item -LiteralPath $linkPath -Recurse -Force
        } else {
            Write-Output "Removing existing file: $linkPath"
            Remove-Item -LiteralPath $linkPath -Force
        }
    }

    New-Item -ItemType Junction -Path $linkPath -Target $targetPath | Out-Null
    Write-Output "Linked: $linkPath -> $targetPath"
}

Write-Output "Setup complete."
