param(
    [string]$ExtractionDir = (Join-Path $PSScriptRoot "..\..\kei_voice_extract"),
    [string]$Ffmpeg = "",
    [string]$FsBankEx = "",
    [switch]$PruneExtraction,
    [switch]$ExportIndividual
)

$ErrorActionPreference = "Stop"

function Resolve-Tool([string]$explicitPath, [string]$commandName, [string]$fallbackPath) {
    if ($explicitPath -ne "") {
        if (-not (Test-Path -LiteralPath $explicitPath -PathType Leaf)) {
            throw "Tool not found: $explicitPath"
        }
        return (Resolve-Path -LiteralPath $explicitPath).Path
    }
    $command = Get-Command $commandName -ErrorAction SilentlyContinue
    if ($command -ne $null) {
        return $command.Source
    }
    if ($fallbackPath -ne "" -and (Test-Path -LiteralPath $fallbackPath -PathType Leaf)) {
        return (Resolve-Path -LiteralPath $fallbackPath).Path
    }
    throw "Tool not found: $commandName. Pass -$commandName or add it to PATH."
}

$ffmpegPath = Resolve-Tool $Ffmpeg "ffmpeg" "C:\Users\caiha\AppData\Roaming\TRAE SOLO\ModularData\ai-agent\vm\tools\app\ffmpeg\ffmpeg.exe"
$fsbankexPath = Resolve-Tool $FsBankEx "fsbankexcl" "C:\Users\caiha\AppData\Local\Temp\fsbank-old\fsbankexcl.exe"
$extractionRoot = (Resolve-Path -LiteralPath $ExtractionDir).Path
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path
$soundRoot = Join-Path $repoRoot "sound"
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) "tendou-kei-voice-build"
$individualRoot = Join-Path $soundRoot "kei_voice_individual"

# Remove outputs from the old kei_voice package name so the game cannot pick
# up a stale FEV/FSB pair after the bank is renamed to its actual namespace.
foreach ($legacyName in @("kei_voice.fev", "kei_voice.fsb")) {
    $legacyPath = Join-Path $soundRoot $legacyName
    if (Test-Path -LiteralPath $legacyPath -PathType Leaf) {
        Remove-Item -LiteralPath $legacyPath -Force
    }
}

if (-not (Test-Path -LiteralPath (Join-Path $extractionRoot "manifest.json") -PathType Leaf)) {
    throw "manifest.json was not found in $extractionRoot"
}

$manifest = Get-Content -Raw -LiteralPath (Join-Path $extractionRoot "manifest.json") | ConvertFrom-Json
$itemsByIndex = @{}
foreach ($item in $manifest.items) {
    $itemsByIndex[[int]$item.index] = $item
}

# Keep the FEV-compatible names from the reference bank, while mapping them
# to Kei's Japanese combat, interaction, and upgrade lines selected from the
# extraction. Reference event names are reused as stable FEV slots.
$mapping = @(
    # The three requested short battle lines.
    @{ Name = "attacked_1"; Index = 49 },
    @{ Name = "attacked_2"; Index = 50 },
    @{ Name = "attacked_3"; Index = 51 },
    # Both death slots use the two complete Japanese battle-failure lines.
    @{ Name = "christmas_carol"; Index = 57 },
    @{ Name = "death"; Index = 58 },
    @{ Name = "do_emote"; Index = 85 },
    # Upgrade success lines, played when the protocol slot count increases.
    @{ Name = "drown_in_water"; Index = 53 },
    @{ Name = "feel_sleepy"; Index = 54 },
    # The FEV template uses this exact sample order for its event indices.
    @{ Name = "ghost_1"; Index = 18 },
    @{ Name = "ghost_2"; Index = 19 },
    @{ Name = "ghost_3"; Index = 24 },
    @{ Name = "ghost_4"; Index = 71 },
    @{ Name = "ghost_5"; Index = 25 },
    @{ Name = "pose"; Index = 55 },
    # The remaining requested regular speech lines.
    @{ Name = "talk_1"; Index = 4 },
    @{ Name = "talk_2"; Index = 10 },
    @{ Name = "talk_3"; Index = 13 },
    @{ Name = "talk_4"; Index = 16 },
    @{ Name = "talk_5"; Index = 17 },
    @{ Name = "yawn"; Index = 86 }
)

# Keep all 20 FEV slots in main-bank order. Only the first two events
# play hit reactions. The rest use short PCM silence, as in the music bank.
$hitMapping = @(
    @{ Name = "attacked_1"; Index = 42 },
    @{ Name = "attacked_2"; Index = 43 }
)
$hitSlots = @($mapping | ForEach-Object { $_.Name })
$hitByName = @{}
foreach ($entry in $hitMapping) {
    $hitByName[$entry.Name] = $entry.Index
}

if (Test-Path -LiteralPath $tempRoot) {
    Remove-Item -LiteralPath $tempRoot -Recurse -Force
}
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
New-Item -ItemType Directory -Path $soundRoot -Force | Out-Null
# Optional listening copies are not loaded by the game.
if ($ExportIndividual) {
    [IO.Directory]::CreateDirectory($individualRoot) | Out-Null
    $expectedIndividualFiles = @()
}

$listEntries = @()
foreach ($entry in $mapping) {
    $source = $itemsByIndex[$entry.Index]
    if ($source -eq $null) {
        throw "Voice index $($entry.Index) is missing from manifest.json"
    }
    $sourcePath = Join-Path $extractionRoot $source.filename
    $wavPath = Join-Path $tempRoot ($entry.Name + ".wav")
    & $ffmpegPath -hide_banner -loglevel error -y -i $sourcePath -ac 1 -ar 44100 -c:a pcm_s16le $wavPath
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $wavPath -PathType Leaf)) {
        throw "FFmpeg failed for $($source.filename)"
    }
    if ($ExportIndividual) {
        $individualPath = Join-Path $individualRoot ($entry.Name + ".ogg")
        & $ffmpegPath -hide_banner -loglevel error -y -i $wavPath -c:a libvorbis -q:a 6 $individualPath
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $individualPath -PathType Leaf)) {
            throw "FFmpeg failed to export individual voice $($entry.Name)"
        }
        $expectedIndividualFiles += [IO.Path]::GetFileName($individualPath)
    }
    $listEntries += ($entry.Name + ".wav")
}

$listPath = Join-Path $tempRoot "kei_voice.lst"
$listEntries | Set-Content -LiteralPath $listPath -Encoding ascii
$fsbPath = Join-Path $soundRoot "tendou_kei_vc.fsb"
Push-Location $tempRoot
try {
    # The reference FEV is paired with a PCM16 FSB. DST rejects a bank built
    # with a different codec even when all event and sample names match.
    & $fsbankexPath -format pcm -build_mode s -rebuild -o $fsbPath (Split-Path $listPath -Leaf)
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $fsbPath -PathType Leaf)) {
        throw "FSBank failed to build $fsbPath"
    }
}
finally {
    Pop-Location
}

$templatePath = Join-Path $repoRoot "..\Reference\Takanashi Hoshino\sound\hoshino_sound.fev"
if (-not (Test-Path -LiteralPath $templatePath -PathType Leaf)) {
    throw "Reference FEV was not found: $templatePath"
}
$fevBytes = [IO.File]::ReadAllBytes($templatePath)
$oldNamespace = [Text.Encoding]::ASCII.GetBytes("hoshino_sound")
$newNamespace = [Text.Encoding]::ASCII.GetBytes("tendou_kei_vc")
for ($i = 0; $i -le $fevBytes.Length - $oldNamespace.Length; $i++) {
    $match = $true
    for ($j = 0; $j -lt $oldNamespace.Length; $j++) {
        if ($fevBytes[$i + $j] -ne $oldNamespace[$j]) {
            $match = $false
            break
        }
    }
    if ($match) {
        [Array]::Copy($newNamespace, 0, $fevBytes, $i, $newNamespace.Length)
        $i += $oldNamespace.Length - 1
    }
}
[IO.File]::WriteAllBytes((Join-Path $soundRoot "tendou_kei_vc.fev"), $fevBytes)

$hitTempRoot = Join-Path $tempRoot "hit"
New-Item -ItemType Directory -Path $hitTempRoot -Force | Out-Null
$hitListEntries = @()
$silentPath = Join-Path $tempRoot "unused-hit-slot.wav"
& $ffmpegPath -hide_banner -loglevel error -y -f lavfi -i anullsrc=r=44100:cl=mono -t 0.05 -c:a pcm_s16le $silentPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $silentPath -PathType Leaf)) {
    throw "FFmpeg failed to create the unused hit slot."
}
foreach ($slot in $hitSlots) {
    $wavPath = Join-Path $hitTempRoot ($slot + ".wav")
    if ($hitByName.ContainsKey($slot)) {
        $source = $itemsByIndex[$hitByName[$slot]]
        if ($null -eq $source) {
            throw "Missing hit voice for $slot in manifest.json"
        }
        $sourcePath = Join-Path $extractionRoot $source.filename
        & $ffmpegPath -hide_banner -loglevel error -y -i $sourcePath -ac 1 -ar 44100 -c:a pcm_s16le $wavPath
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $wavPath -PathType Leaf)) {
            throw "FFmpeg failed for hit-bank sample $($source.filename)"
        }
    } else {
        Copy-Item -LiteralPath $silentPath -Destination $wavPath -Force
    }
    $hitListEntries += ($slot + ".wav")
}

if ($ExportIndividual) {
    for ($i = 0; $i -lt $hitMapping.Count; $i++) {
        $wavPath = Join-Path $hitTempRoot ($hitMapping[$i].Name + ".wav")
        $individualPath = Join-Path $individualRoot ("hit_{0}.ogg" -f ($i + 1))
        & $ffmpegPath -hide_banner -loglevel error -y -i $wavPath -c:a libvorbis -q:a 6 $individualPath
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $individualPath -PathType Leaf)) {
            throw "FFmpeg failed to export individual voice $($hitMapping[$i].Name)"
        }
        $expectedIndividualFiles += [IO.Path]::GetFileName($individualPath)
    }
    Get-ChildItem -LiteralPath $individualRoot -File -Filter "*.ogg" | ForEach-Object {
        if ($expectedIndividualFiles -notcontains $_.Name) {
            Remove-Item -LiteralPath $_.FullName -Force
        }
    }
}
$hitListPath = Join-Path $hitTempRoot "kei_hit_sound.lst"
$hitListEntries | Set-Content -LiteralPath $hitListPath -Encoding ascii
$hitFsbPath = Join-Path $soundRoot "kei_hit_sound.fsb"
Push-Location $hitTempRoot
try {
    & $fsbankexPath -format pcm -build_mode s -rebuild -o $hitFsbPath (Split-Path $hitListPath -Leaf)
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $hitFsbPath -PathType Leaf)) {
        throw "FSBank failed to build $hitFsbPath"
    }
}
finally {
    Pop-Location
}

$hitFevBytes = [IO.File]::ReadAllBytes($templatePath)
$hitNamespace = [Text.Encoding]::ASCII.GetBytes("kei_hit_sound")
for ($i = 0; $i -le $hitFevBytes.Length - $oldNamespace.Length; $i++) {
    $match = $true
    for ($j = 0; $j -lt $oldNamespace.Length; $j++) {
        if ($hitFevBytes[$i + $j] -ne $oldNamespace[$j]) {
            $match = $false
            break
        }
    }
    if ($match) {
        [Array]::Copy($hitNamespace, 0, $hitFevBytes, $i, $hitNamespace.Length)
        $i += $oldNamespace.Length - 1
    }
}
[IO.File]::WriteAllBytes((Join-Path $soundRoot "kei_hit_sound.fev"), $hitFevBytes)

$sourceManifest = @{
    source = $manifest.source_page
    language = $manifest.language
    format = "FSB5 PCM16, source normalized to mono 44100 Hz"
    bank = "sound/tendou_kei_vc.fsb"
    fev = "sound/tendou_kei_vc.fev"
    namespace = "tendou_kei_vc/tendou_kei_vc"
    mapping = $mapping
    hit_bank = "sound/kei_hit_sound.fsb"
    hit_fev = "sound/kei_hit_sound.fev"
    hit_namespace = "kei_hit_sound/kei_hit_sound"
    hit_mapping = $hitMapping
    hit_slot_names = $hitSlots
}
if ($ExportIndividual) {
    $sourceManifest.individual_directory = "sound/kei_voice_individual"
}
$sourceManifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $soundRoot "kei_voice_manifest.json") -Encoding utf8

if ($PruneExtraction) {
    # Keep only the source files that are part of the successfully built bank.
    $requiredSourceNames = @("manifest.json")
    foreach ($entry in $mapping) {
        $requiredSourceNames += $itemsByIndex[$entry.Index].filename
    }
    foreach ($entry in $hitMapping) {
        $requiredSourceNames += $itemsByIndex[$entry.Index].filename
    }
    Get-ChildItem -LiteralPath $extractionRoot -File | Where-Object {
        $requiredSourceNames -notcontains $_.Name
    } | Remove-Item -Force
    Write-Host "Pruned unused source voice files from $extractionRoot"
}

Write-Host "Built $fsbPath"
Write-Host "Built $(Join-Path $soundRoot 'tendou_kei_vc.fev')"
Write-Host "Built $hitFsbPath"
Write-Host "Built $(Join-Path $soundRoot 'kei_hit_sound.fev')"
