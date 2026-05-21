#requires -Version 7.0
[CmdletBinding()]
param(
    [string] $RepoRoot = $PSScriptRoot,
    [string] $GdalDir = "C:\ms4w_MSSQL\GDAL",
    [string] $CountyId = "taoyuan",
    [switch] $Force
)

$ErrorActionPreference = "Stop"

function New-Directory {
    param([Parameter(Mandatory)][string] $Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Invoke-Gdal {
    param(
        [Parameter(Mandatory)][string] $Exe,
        [Parameter(Mandatory)][string[]] $Args,
        [switch] $AllowFailure
    )

    $path = Join-Path $GdalDir $Exe
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Missing GDAL tool: $path"
    }

    Write-Host "[CMD] $path $($Args -join ' ')"
    $output = & $path @Args 2>&1
    $exitCode = $LASTEXITCODE

    if ($exitCode -ne 0 -and $AllowFailure) {
        return $false
    }

    if ($output) {
        $output | Write-Host
    }

    if ($exitCode -ne 0) {
        throw "GDAL command failed ($exitCode): $Exe"
    }

    if ($AllowFailure) {
        return $true
    }
}

function Get-MinPositiveStep {
    param(
        [Parameter(Mandatory)][int[]] $Values,
        [int] $DefaultStep = 20
    )

    $sorted = @($Values | Sort-Object -Unique)
    $step = $null
    for ($i = 1; $i -lt $sorted.Count; $i++) {
        $diff = $sorted[$i] - $sorted[$i - 1]
        if ($diff -gt 0 -and ($null -eq $step -or $diff -lt $step)) {
            $step = $diff
        }
    }

    if ($null -eq $step) {
        return $DefaultStep
    }
    return $step
}

function Convert-SparseXyzToCompleteXyz {
    param(
        [Parameter(Mandatory)][string] $SourcePath,
        [Parameter(Mandatory)][string] $TargetPath,
        [string] $NodataValue = "-32768"
    )

    $points = [System.Collections.Generic.Dictionary[string, string]]::new()
    $xValues = [System.Collections.Generic.HashSet[int]]::new()
    $yValues = [System.Collections.Generic.HashSet[int]]::new()

    foreach ($line in Get-Content -LiteralPath $SourcePath) {
        $trimmed = $line.Trim()
        if (-not $trimmed) {
            continue
        }

        $parts = $trimmed -split "\s+"
        if ($parts.Count -lt 3) {
            continue
        }

        $x = [int]$parts[0]
        $y = [int]$parts[1]
        $z = $parts[2]
        $points["$x,$y"] = $z
        [void]$xValues.Add($x)
        [void]$yValues.Add($y)
    }

    if ($points.Count -lt 1) {
        throw "Sparse XYZ has no usable points: $SourcePath"
    }

    $minX = [int](($xValues | Measure-Object -Minimum).Minimum)
    $maxX = [int](($xValues | Measure-Object -Maximum).Maximum)
    $minY = [int](($yValues | Measure-Object -Minimum).Minimum)
    $maxY = [int](($yValues | Measure-Object -Maximum).Maximum)
    $stepX = Get-MinPositiveStep -Values @($xValues)
    $stepY = Get-MinPositiveStep -Values @($yValues)

    New-Directory -Path (Split-Path -Parent $TargetPath)
    $writer = [System.IO.StreamWriter]::new($TargetPath, $false, [System.Text.UTF8Encoding]::new($false))
    try {
        for ($y = $minY; $y -le $maxY; $y += $stepY) {
            for ($x = $minX; $x -le $maxX; $x += $stepX) {
                $key = "$x,$y"
                $z = if ($points.ContainsKey($key)) { $points[$key] } else { $NodataValue }
                $writer.WriteLine("$x $y $z")
            }
        }
    } finally {
        $writer.Dispose()
    }
}

$configPath = Join-Path $RepoRoot "config\counties.json"
if (-not (Test-Path -LiteralPath $configPath)) {
    throw "Missing config: $configPath"
}

$county = (Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json) | Where-Object id -eq $CountyId
if (-not $county) {
    throw "Unknown county id: $CountyId"
}

$rawPath = Join-Path $RepoRoot "data\raw\$CountyId"
$extractPath = Join-Path $rawPath "extract"
$zipPath = Join-Path $rawPath $county.zipName
$workPath = Join-Path $RepoRoot "data\work\$CountyId"
$northupPath = Join-Path $workPath "northup"
$completeXyzPath = Join-Path $workPath "complete_xyz"
$sourceList = Join-Path $workPath "$CountyId-converted-sources.txt"
$sourceVrt = Join-Path $workPath "$CountyId-source.vrt"
$outputHillshade = Join-Path $PSScriptRoot "$CountyId-hillshade.tif"
$outputPreview = Join-Path $PSScriptRoot "$CountyId-hillshade-preview.png"

New-Directory -Path $rawPath
New-Directory -Path $workPath
New-Directory -Path $northupPath
New-Directory -Path $completeXyzPath

if (-not (Test-Path -LiteralPath $zipPath)) {
    Write-Host "Downloading $($county.name) DEM: $($county.url)"
    Invoke-WebRequest -Uri $county.url -OutFile $zipPath -TimeoutSec 1800
}

if (-not (Test-Path -LiteralPath $extractPath)) {
    New-Directory -Path $extractPath
    Write-Host "Extracting $zipPath"
    Expand-Archive -LiteralPath $zipPath -DestinationPath $extractPath -Force
}

$sourceFiles = @(Get-ChildItem -LiteralPath $extractPath -Recurse -File -Filter "*.grd" | Sort-Object FullName)
if ($sourceFiles.Count -lt 1) {
    throw "No .grd DEM files found under $extractPath"
}

$converted = New-Object System.Collections.Generic.List[string]
$index = 0
foreach ($source in $sourceFiles) {
    $index++
    $target = Join-Path $northupPath "$($source.BaseName).tif"
    if ($Force -and (Test-Path -LiteralPath $target)) {
        Remove-Item -LiteralPath $target -Force
    }

    if (-not (Test-Path -LiteralPath $target)) {
        Write-Host ("[{0}/{1}] north-up {2}" -f $index, $sourceFiles.Count, $source.Name)
        $convertedOk = Invoke-Gdal -Exe "gdalwarp.exe" -AllowFailure -Args @(
            "-overwrite",
            "-s_srs", $county.sourceSrs,
            "-t_srs", $county.sourceSrs,
            "-r", "near",
            "-srcnodata", "-32768",
            "-dstnodata", "-32768",
            "-of", "GTiff",
            "-co", "TILED=YES",
            "-co", "COMPRESS=LZW",
            $source.FullName,
            $target
        )

        if (-not $convertedOk) {
            if (Test-Path -LiteralPath $target) {
                Remove-Item -LiteralPath $target -Force
            }

            $completeXyz = Join-Path $completeXyzPath "$($source.BaseName)-complete.xyz"
            if ($Force -or -not (Test-Path -LiteralPath $completeXyz)) {
                Write-Host "  sparse XYZ fallback: $($source.Name)"
                Convert-SparseXyzToCompleteXyz -SourcePath $source.FullName -TargetPath $completeXyz
            }

            Invoke-Gdal -Exe "gdalwarp.exe" -Args @(
                "-overwrite",
                "-s_srs", $county.sourceSrs,
                "-t_srs", $county.sourceSrs,
                "-r", "near",
                "-srcnodata", "-32768",
                "-dstnodata", "-32768",
                "-of", "GTiff",
                "-co", "TILED=YES",
                "-co", "COMPRESS=LZW",
                $completeXyz,
                $target
            )
        }
    }

    [void]$converted.Add($target)
}

$converted | Set-Content -LiteralPath $sourceList -Encoding utf8
Invoke-Gdal -Exe "gdalbuildvrt.exe" -Args @(
    "-overwrite",
    "-a_srs", $county.sourceSrs,
    "-input_file_list", $sourceList,
    $sourceVrt
)

if ($Force -and (Test-Path -LiteralPath $outputHillshade)) {
    Remove-Item -LiteralPath $outputHillshade -Force
}

Invoke-Gdal -Exe "gdaldem.exe" -Args @(
    "hillshade",
    $sourceVrt,
    $outputHillshade,
    "-multidirectional",
    "-compute_edges",
    "-of", "GTiff",
    "-co", "TILED=YES",
    "-co", "COMPRESS=LZW"
)

if ($Force -and (Test-Path -LiteralPath $outputPreview)) {
    Remove-Item -LiteralPath $outputPreview -Force
}

Invoke-Gdal -Exe "gdal_translate.exe" -Args @(
    "-of", "PNG",
    "-outsize", "1200", "0",
    $outputHillshade,
    $outputPreview
)

Write-Host "Hillshade: $outputHillshade"
Write-Host "Preview:   $outputPreview"
