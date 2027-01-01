﻿# ====================================================================
# FLAGS DE EJECUCION (version optimizada - heroesdecode_fast.ps1)
# $ExportCombinedText: genera combined_output.csv (texto) [default: $false]
# $DebugLog: habilita logs detallados por jugador/talento [default: $false]
# $ParallelJson: genera JSON en paralelo (requiere PS 7+) [default: $true]
# $ThrottleLimit: limite de paralelismo para JSON [default: 8]
# $ProgressEvery: cada cuantos archivos imprimir progreso en fase CSV [default: 25]
# $ShowTalentQuality: calcula resumen final de talentos con StreamReader [default: $true]
# ====================================================================
$ExportCombinedText = $false
$DebugLog = $false
$ParallelJson = $true
$ThrottleLimit = 8
$ProgressEvery = 25
$ShowTalentQuality = $true

# Directorios
$script_dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$replay_dir = Join-Path $script_dir "Saves"
$output_csv = Join-Path $script_dir "combined_output.csv"
$structured_csv = Join-Path $script_dir "structured_data.csv"
$json_dir = Join-Path $script_dir "json_output"

# Resolver ejecutable directo (evita overhead de muxer `dotnet heroes-decode`)
$decodeCmd = Get-Command "dotnet-heroes-decode" -ErrorAction SilentlyContinue
if ($decodeCmd) {
    $decodeExe = $decodeCmd.Source
    $useDirectExe = $true
} elseif (Test-Path (Join-Path $env:USERPROFILE ".dotnet\tools\dotnet-heroes-decode.exe")) {
    $decodeExe = Join-Path $env:USERPROFILE ".dotnet\tools\dotnet-heroes-decode.exe"
    $useDirectExe = $true
} else {
    $decodeExe = "dotnet"
    $useDirectExe = $false
}

# ====================================================================
# HERO NAME MAPPING: SPANISH -> ENGLISH
# ====================================================================
$heroMapping = @{
    "Abathur" = "Abathur"
    "Alarak" = "Alarak"
    "Alexstrasza" = "Alexstrasza"
    "Ana" = "Ana"
    "Anduin" = "Anduin"
    "Anub'arak" = "Anub'arak"
    "Artanis" = "Artanis"
    "Arthas" = "Arthas"
    "Auriel" = "Auriel"
    "Azmodán" = "Azmodan"
    "Blaze" = "Blaze"
    "Alasol" = "Brightwing"
    "Cassia" = "Cassia"
    "Chen" = "Chen"
    "Cho" = "Cho"
    "Cromi" = "Chromie"
    "Alamuerte" = "Deathwing"
    "Deckard" = "Deckard"
    "Dehaka" = "Dehaka"
    "Diablo" = "Diablo"
    "D.Va" = "D.Va"
    "E.T.C." = "E.T.C."
    "Falstad" = "Falstad"
    "Fénix" = "Fenix"
    "Gall" = "Gall"
    "Garrosh" = "Garrosh"
    "Gazlowe" = "Gazlowe"
    "Genji" = "Genji"
    "Cringris" = "Greymane"
    "Gul'dan" = "Gul'dan"
    "Hanzo" = "Hanzo"
    "Hogger" = "Hogger"
    "Illidan" = "Illidan"
    "Imperius" = "Imperius"
    "Jaina" = "Jaina"
    "Johanna" = "Johanna"
    "Junkrat" = "Junkrat"
    "Kael'thas" = "Kael'thas"
    "Kel'Thuzad" = "Kel'Thuzad"
    "Kerrigan" = "Kerrigan"
    "Kharazim" = "Kharazim"
    "Leoric" = "Leoric"
    "Li Li" = "Li Li"
    "Li-Ming" = "Li-Ming"
    "Teniente Morales" = "Lt. Morales"
    "Lúcio" = "Lúcio"
    "Lunara" = "Lunara"
    "Maiev" = "Maiev"
    "Malfurion" = "Malfurion"
    "Mal'Ganis" = "Mal'Ganis"
    "Maltael" = "Malthael"
    "Medivh" = "Medivh"
    "Mei" = "Mei"
    "Mefisto" = "Mephisto"
    "Muradin" = "Muradin"
    "Murky" = "Murky"
    "Nazeebo" = "Nazeebo"
    "Nova" = "Nova"
    "Orphea" = "Orphea"
    "Sondius" = "Probius"
    "Qhira" = "Qhira"
    "Ragnaros" = "Ragnaros"
    "Raynor" = "Raynor"
    "Rehgar" = "Rehgar"
    "Rexxar" = "Rexxar"
    "Samuro" = "Samuro"
    "Sargento Maza" = "Sgt. Hammer"
    "Sonya" = "Sonya"
    "Puntos" = "Stitches"
    "Stukov" = "Stukov"
    "Sylvanas" = "Sylvanas"
    "Tassadar" = "Tassadar"
    "El Carnicero" = "The Butcher"
    "Los Vikingos perdidos" = "The Lost Vikings"
    "Thrall" = "Thrall"
    "Tracer" = "Tracer"
    "Tychus" = "Tychus"
    "Tyrael" = "Tyrael"
    "Tyrande" = "Tyrande"
    "Uther" = "Uther"
    "Valeera" = "Valeera"
    "Vala" = "Valla"
    "Varian" = "Varian"
    "Melenablanca" = "Whitemane"
    "Xul" = "Xul"
    "Yrel" = "Yrel"
    "Zagara" = "Zagara"
    "Zarya" = "Zarya"
    "Zeratul" = "Zeratul"
    "Zul'jin" = "Zul'jin"
}

function Get-NormalizedHeroName {
    param([string]$HeroName)
    if ([string]::IsNullOrWhiteSpace($HeroName)) { return $HeroName }
    $trimmedName = $HeroName.Trim()
    if ($heroMapping.ContainsKey($trimmedName)) {
        $mappedName = $heroMapping[$trimmedName]
        if ($DebugLog) {
            Write-Host "      [MAPEO] '$trimmedName' -> '$mappedName'" -ForegroundColor Yellow
        }
        return $mappedName
    }
    return $trimmedName
}

# ====================================================================
# HERO ROLE MAPPING
# ====================================================================
$heroRoleMapping = @{
    "Abathur" = "Support"
    "Alarak" = "Melee Assassin"
    "Alexstrasza" = "Healer"
    "Ana" = "Healer"
    "Anduin" = "Healer"
    "Anub'arak" = "Tank"
    "Artanis" = "Bruiser"
    "Arthas" = "Tank"
    "Auriel" = "Healer"
    "Azmodan" = "Mage"
    "Blaze" = "Tank"
    "Brightwing" = "Healer"
    "Cassia" = "Ranged Assassin"
    "Chen" = "Bruiser"
    "Cho" = "Tank"
    "Chromie" = "Mage"
    "Deathwing" = "Tank"
    "Deckard" = "Healer"
    "Dehaka" = "Bruiser"
    "Diablo" = "Tank"
    "D.Va" = "Bruiser"
    "E.T.C." = "Tank"
    "Falstad" = "Ranged Assassin"
    "Fenix" = "Ranged Assassin"
    "Gall" = "Ranged Assassin"
    "Garrosh" = "Tank"
    "Gazlowe" = "Melee Assassin"
    "Genji" = "Ranged Assassin"
    "Greymane" = "Ranged Assassin"
    "Gul'dan" = "Mage"
    "Hanzo" = "Ranged Assassin"
    "Hogger" = "Tank"
    "Illidan" = "Melee Assassin"
    "Imperius" = "Bruiser"
    "Jaina" = "Mage"
    "Johanna" = "Tank"
    "Junkrat" = "Ranged Assassin"
    "Kael'thas" = "Mage"
    "Kel'Thuzad" = "Mage"
    "Kerrigan" = "Melee Assassin"
    "Kharazim" = "Healer"
    "Leoric" = "Bruiser"
    "Li Li" = "Healer"
    "Li-Ming" = "Mage"
    "Lt. Morales" = "Healer"
    "Lúcio" = "Healer"
    "Lunara" = "Ranged Assassin"
    "Maiev" = "Melee Assassin"
    "Malfurion" = "Healer"
    "Mal'Ganis" = "Tank"
    "Malthael" = "Bruiser"
    "Medivh" = "Support"
    "Mei" = "Tank"
    "Mephisto" = "Mage"
    "Muradin" = "Tank"
    "Murky" = "Melee Assassin"
    "Nazeebo" = "Mage"
    "Nova" = "Ranged Assassin"
    "Orphea" = "Ranged Assassin"
    "Probius" = "Ranged Assassin"
    "Qhira" = "Melee Assassin"
    "Ragnaros" = "Bruiser"
    "Raynor" = "Ranged Assassin"
    "Rehgar" = "Healer"
    "Rexxar" = "Bruiser"
    "Samuro" = "Melee Assassin"
    "Sgt. Hammer" = "Ranged Assassin"
    "Sonya" = "Bruiser"
    "Stitches" = "Tank"
    "Stukov" = "Healer"
    "Sylvanas" = "Ranged Assassin"
    "Tassadar" = "Support"
    "The Butcher" = "Melee Assassin"
    "The Lost Vikings" = "Support"
    "Thrall" = "Bruiser"
    "Tracer" = "Ranged Assassin"
    "Tychus" = "Ranged Assassin"
    "Tyrael" = "Tank"
    "Tyrande" = "Healer"
    "Uther" = "Healer"
    "Valeera" = "Melee Assassin"
    "Valla" = "Ranged Assassin"
    "Varian" = "Bruiser"
    "Whitemane" = "Healer"
    "Xul" = "Bruiser"
    "Yrel" = "Bruiser"
    "Zagara" = "Ranged Assassin"
    "Zarya" = "Support"
    "Zeratul" = "Melee Assassin"
    "Zul'jin" = "Ranged Assassin"
}

function Get-HeroRole {
    param([string]$HeroName)
    if ([string]::IsNullOrWhiteSpace($HeroName)) { return "" }
    $normalizedName = Get-NormalizedHeroName -HeroName $HeroName
    if ($heroRoleMapping.ContainsKey($normalizedName)) {
        return $heroRoleMapping[$normalizedName]
    }
    return ""
}

# ====================================================================
# PREPARACION DE DIRECTORIOS Y ARCHIVOS
# ====================================================================
if (-not (Test-Path $json_dir)) {
    New-Item -ItemType Directory -Path $json_dir | Out-Null
}

$appendMode = (Test-Path $structured_csv) -and ((Get-Item $structured_csv).Length -gt 0)
if ($appendMode) {
    Write-Host "Modo APPEND: Se agregaran nuevos replays al CSV existente" -ForegroundColor Cyan
}

if ($ExportCombinedText -and -not (Test-Path $output_csv)) {
    New-Item -ItemType File -Path $output_csv | Out-Null
}

$csv_header = @(
    "FileName", "Year", "GameMode", "Map", "Version", "Region", "GameTime", "Team",
    "PlayerName", "PlayerLevel", "HeroName", "Role", "HeroLevel", "Award",
    "Talents_L1", "Talents_L4", "Talents_L7", "Talents_L10", "Talents_L13", "Talents_L16", "Talents_L20",
    "HeroKills", "Assists", "Takedowns", "Deaths", "MinionDamage", "SummonDamage", "StructureDamage",
    "TotalSiegeDamage", "HeroDamage", "DamageTaken", "HealingShielding", "SelfHealing", "Experience",
    "SpentDead", "RootingHeroes", "SilenceHeroes", "StunHeroes", "CCHeroes", "OnFire",
    "SpellDamage", "PhysicalDamage", "MercDamage", "MercCampCaptures", "WatchTowerCaptures",
    "TownKills", "MinionKills", "RegenGlobes", "Winner"
)

# Pre-cargar JSON existentes
$existingJson = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
Get-ChildItem -Path $json_dir -Filter "*.json" -ErrorAction SilentlyContinue | ForEach-Object {
    [void]$existingJson.Add($_.BaseName)
}

# Obtener replays ordenados por nombre
$replay_files = Get-ChildItem -Path $replay_dir -Filter "*.StormReplay" | Sort-Object Name
$totalFiles = $replay_files.Count
$skippedCount = 0
$pendingFiles = [System.Collections.Generic.List[System.IO.FileInfo]]::new()

foreach ($file in $replay_files) {
    if ($existingJson.Contains($file.BaseName)) {
        $skippedCount++
    } else {
        $pendingFiles.Add($file)
    }
}

$filesToProcess = $pendingFiles.Count
$processedCount = 0
$successCount = 0
$errorCount = 0
$useParallel = $ParallelJson -and ($PSVersionTable.PSVersion.Major -ge 7)
$startTime = Get-Date

Write-Host ""
Write-Host "PROCESADOR DE REPLAYS HEROES OF THE STORM (OPTIMIZADO)" -ForegroundColor Magenta
Write-Host ("=" * 60) -ForegroundColor Gray
Write-Host "Directorio:       $replay_dir" -ForegroundColor White
Write-Host "PowerShell:       $($PSVersionTable.PSVersion)" -ForegroundColor White
Write-Host "Decodificador:    $decodeExe $(if ($useDirectExe) { '(directo)' } else { '(via dotnet)' })" -ForegroundColor White
Write-Host "Total archivos:   $totalFiles replays" -ForegroundColor Cyan
if ($skippedCount -gt 0) {
    Write-Host "Ya procesados:    $skippedCount replays (se saltaran)" -ForegroundColor Green
    Write-Host "Pendientes:       $filesToProcess replays nuevos" -ForegroundColor Yellow
}
if ($useParallel) {
    Write-Host "Modo:             JSON en PARALELO ($ThrottleLimit hilos) + CSV con StreamWriter" -ForegroundColor Green
} else {
    Write-Host "Modo:             SECUENCIAL + CSV con StreamWriter" -ForegroundColor Yellow
    if ($ParallelJson) {
        Write-Host "  (Instala/ejecuta con PowerShell 7 'pwsh' para habilitar el paralelismo)" -ForegroundColor DarkYellow
    }
}
Write-Host "Inicio:           $($startTime.ToString('yyyy-MM-dd HH:mm:ss'))" -ForegroundColor Gray
Write-Host ("=" * 60) -ForegroundColor Gray
Write-Host ""

if ($filesToProcess -eq 0) {
    Write-Host "Todos los replays ya fueron procesados anteriormente!" -ForegroundColor Green
} else {
    # ================================================================
    # FASE A: GENERACION DE JSON EN PARALELO (PS 7+)
    # ================================================================
    if ($useParallel) {
        $phaseAStart = Get-Date
        Write-Host "FASE A: Generando $filesToProcess JSON en paralelo (ThrottleLimit=$ThrottleLimit)..." -ForegroundColor Cyan

        $sync = [hashtable]::Synchronized(@{ Done = 0; Err = 0 })
        $pendingFiles | ForEach-Object -Parallel {
            $localExe = $using:decodeExe
            $localDirect = $using:useDirectExe
            $localJsonDir = $using:json_dir
            $total = $using:filesToProcess
            $localSync = $using:sync
            $localEvery = $using:ProgressEvery
            $localStart = $using:phaseAStart
            $isErr = $false

            try {
                if ($localDirect) {
                    $null = & $localExe get-json --replay-path $_.FullName --output-directory $localJsonDir --no-json-display 2>$null
                } else {
                    $null = & $localExe heroes-decode get-json --replay-path $_.FullName --output-directory $localJsonDir --no-json-display 2>$null
                }
                if ($LASTEXITCODE -ne 0) {
                    $isErr = $true
                }
            } catch {
                $isErr = $true
                Write-Host "  [ERROR JSON] $($_.Name): $($_.Exception.Message)" -ForegroundColor Red
            }

            [System.Threading.Monitor]::Enter($localSync.SyncRoot)
            try {
                $localSync.Done++
                if ($isErr) { $localSync.Err++ }
                $done = $localSync.Done
                $errCountNow = $localSync.Err
            } finally {
                [System.Threading.Monitor]::Exit($localSync.SyncRoot)
            }

            if (($done % $localEvery -eq 0) -or ($done -eq $total)) {
                $elapsed = (Get-Date) - $localStart
                $pct = [math]::Round(($done / $total) * 100, 1)
                $rate = if ($elapsed.TotalSeconds -gt 0) { [math]::Round(($done / $elapsed.TotalSeconds) * 60, 1) } else { 0 }
                $etaSec = if ($done -gt 0) { ($total - $done) * ($elapsed.TotalSeconds / $done) } else { 0 }
                $etaStr = "{0:hh\:mm\:ss}" -f [TimeSpan]::FromSeconds($etaSec)
                Write-Host "  [FASE A] $done / $total ($pct%) | $rate archivos/min | ETA: $etaStr | Errores: $errCountNow" -ForegroundColor Yellow
            }
        } -ThrottleLimit $ThrottleLimit

        $phaseAElapsed = (Get-Date) - $phaseAStart
        Write-Host "FASE A completada en $("{0:hh\:mm\:ss}" -f $phaseAElapsed) (errores: $($sync.Err))." -ForegroundColor Green
        Write-Host ""
    }

    # ================================================================
    # FASE B: CONVERSION A CSV CON UN SOLO STREAMWRITER ABIERTO
    # ================================================================
    $phaseBStart = Get-Date
    Write-Host "FASE B: Escribiendo datos estructurados en structured_data.csv..." -ForegroundColor Cyan

    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    $csvWriter = $null
    $textWriter = $null

    try {
        $csvWriter = [System.IO.StreamWriter]::new($structured_csv, $appendMode, $utf8NoBom)
        if (-not $appendMode) {
            $csvWriter.WriteLine(($csv_header -join ","))
        }

        if ($ExportCombinedText) {
            $textWriter = [System.IO.StreamWriter]::new($output_csv, $true, $utf8NoBom)
        }

        $csvBuilder = [System.Text.StringBuilder]::new(4096)

        foreach ($replay_file in $pendingFiles) {
            $processedCount++

            try {
                if ($ExportCombinedText) {
                    if ($useDirectExe) {
                        $textOutput = & $decodeExe --replay-path $replay_file.FullName --show-player-stats --show-player-talents
                    } else {
                        $textOutput = & $decodeExe heroes-decode --replay-path $replay_file.FullName --show-player-stats --show-player-talents
                    }
                    foreach ($line in $textOutput) {
                        $textWriter.WriteLine($line)
                    }
                }

                # Si no se uso paralelismo, generar JSON ahora
                if (-not $useParallel) {
                    if ($useDirectExe) {
                        $null = & $decodeExe get-json --replay-path $replay_file.FullName --output-directory $json_dir --no-json-display 2>$null
                    } else {
                        $null = & $decodeExe heroes-decode get-json --replay-path $replay_file.FullName --output-directory $json_dir --no-json-display 2>$null
                    }
                }

                $jsonFile = Join-Path $json_dir "$($replay_file.BaseName).json"
                if (-not (Test-Path $jsonFile)) {
                    throw "No se encontro el archivo JSON generado: $jsonFile"
                }

                $replayData = [System.IO.File]::ReadAllText($jsonFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json

                $fileName = $replay_file.Name
                $gameMode = $replayData.GameMode
                $mapName = $replayData.MapInfo.MapName
                $version = $replayData.Version
                $region = $replayData.Region
                $gameTime = $replayData.ReplayLength

                $year = ""
                if ($replayData.Timestamp) {
                    try {
                        $year = [DateTime]::Parse($replayData.Timestamp).Year.ToString()
                    } catch {
                        if ($fileName -match '(\d{4})') { $year = $matches[1] }
                    }
                } elseif ($fileName -match '(\d{4})') {
                    $year = $matches[1]
                }

                [void]$csvBuilder.Clear()

                foreach ($player in $replayData.Players) {
                    $teamName = if ($player.Team -eq "blue") { "Blue" } else { "Red" }
                    $winner = if ($player.IsWinner) { "Yes" } else { "No" }
                    $normalizedHeroName = Get-NormalizedHeroName -HeroName $player.PlayerHero.HeroName
                    $heroRole = Get-HeroRole -HeroName $normalizedHeroName

                    $talents = @("", "", "", "", "", "", "")
                    if ($player.HeroTalents) {
                        $sortedTalents = $player.HeroTalents | Where-Object { $_.Timestamp -and $_.Timestamp.Trim() -ne "" } | Sort-Object {
                            try { [TimeSpan]::Parse($_.Timestamp) } catch { [TimeSpan]::Zero }
                        }
                        $talentsWithoutTime = $player.HeroTalents | Where-Object { -not $_.Timestamp -or $_.Timestamp.Trim() -eq "" }
                        if ($talentsWithoutTime) {
                            $sortedTalents = @($sortedTalents) + @($talentsWithoutTime)
                        }

                        foreach ($talent in $sortedTalents) {
                            if ($normalizedHeroName -eq "Chromie") {
                                $tierIndex = switch ($talent.TalentSlotId) {
                                    0 { 0 }
                                    1 { 1 }
                                    2 { 2 }
                                    3 { 3 }
                                    4 { 4 }
                                    5 { 5 }
                                    6 { 6 }
                                    default { -1 }
                                }
                            } else {
                                $tierIndex = switch ($talent.TalentSlotId) {
                                    { $_ -in @(0,1,2) } { 0 }
                                    { $_ -in @(3,4,5) } { 1 }
                                    { $_ -in @(6,7,8) } { 2 }
                                    { $_ -in @(9,10) } { 3 }
                                    11 { 4 }
                                    { $_ -in @(12,13,14) } { 4 }
                                    { $_ -in @(15,16,17) } { 5 }
                                    { $_ -in @(18,19,20,21) } { 6 }
                                    default { -1 }
                                }
                            }
                            if ($tierIndex -ge 0 -and $tierIndex -lt 7) {
                                $talents[$tierIndex] = $talent.TalentNameId
                            }
                        }

                        if ($DebugLog) {
                            Write-Host "  [$($player.Name)] ($normalizedHeroName): [$($talents -join '] [')]" -ForegroundColor DarkGray
                        }
                    }

                    $stats = $player.ScoreResult
                    $csvRow = @(
                        "`"$fileName`"", "$year", "`"$gameMode`"", "`"$mapName`"", "`"$version`"", "`"$region`"", "`"$gameTime`"", "`"$teamName`"",
                        "`"$($player.Name)`"", "$($player.AccountLevel)", "`"$normalizedHeroName`"", "`"$heroRole`"", "$($player.PlayerHero.HeroLevel)", "`"$($player.MatchAwards -join ';')`"",
                        "`"$($talents[0])`"", "`"$($talents[1])`"", "`"$($talents[2])`"", "`"$($talents[3])`"", "`"$($talents[4])`"", "`"$($talents[5])`"", "`"$($talents[6])`"",
                        "$($stats.SoloKills)", "$($stats.Assists)", "$($stats.Takedowns)", "$($stats.Deaths)",
                        "$($stats.MinionDamage)", "$($stats.SummonDamage)", "$($stats.StructureDamage)", "$($stats.SiegeDamage)",
                        "$($stats.HeroDamage)", "$($stats.DamageTaken)", "$($stats.Healing)", "$($stats.SelfHealing)", "$($stats.ExperienceContribution)",
                        "`"$($stats.TimeSpentDead)`"", "`"$($stats.TimeRootingEnemyHeroes)`"", "`"$($stats.TimeSilencingEnemyHeroes)`"", "`"$($stats.TimeStunningEnemyHeroes)`"", "$($stats.ClutchHealsPerformed)", "`"$($stats.OnFireTimeonFire)`"",
                        "$($stats.SpellDamage)", "$($stats.PhysicalDamage)", "$($stats.CreepDamage)", "$($stats.MercCampCaptures)", "$($stats.WatchTowerCaptures)",
                        "$($stats.TownKills)", "$($stats.MinionKills)", "$($stats.RegenGlobes)", "`"$winner`""
                    )

                    [void]$csvBuilder.AppendLine(($csvRow -join ','))
                }

                if ($csvBuilder.Length -gt 0) {
                    $csvWriter.Write($csvBuilder.ToString())
                }

                $successCount++
            } catch {
                $errorCount++
                Write-Host "  [ERROR] $($replay_file.Name): $($_.Exception.Message)" -ForegroundColor Red
            }

            if (($processedCount % $ProgressEvery -eq 0) -or ($processedCount -eq $filesToProcess)) {
                $elapsedB = (Get-Date) - $phaseBStart
                $pct = [math]::Round(($processedCount / $filesToProcess) * 100, 1)
                $rate = if ($elapsedB.TotalSeconds -gt 0) { [math]::Round(($processedCount / $elapsedB.TotalSeconds) * 60, 1) } else { 0 }
                $etaSec = if ($processedCount -gt 0) { ($filesToProcess - $processedCount) * ($elapsedB.TotalSeconds / $processedCount) } else { 0 }
                $etaStr = "{0:hh\:mm\:ss}" -f [TimeSpan]::FromSeconds($etaSec)
                Write-Host "  [FASE B] $processedCount / $filesToProcess ($pct%) | OK: $successCount | ERR: $errorCount | $rate archivos/min | ETA: $etaStr" -ForegroundColor Cyan
            }
        }
    } finally {
        if ($csvWriter) {
            $csvWriter.Flush()
            $csvWriter.Dispose()
        }
        if ($textWriter) {
            $textWriter.Flush()
            $textWriter.Dispose()
        }
    }
}

# Limpiar secuencias ANSI del texto combinado si se exporto
if ($ExportCombinedText -and (Test-Path $output_csv)) {
    $content = [System.IO.File]::ReadAllText($output_csv, [System.Text.Encoding]::UTF8)
    $cleanContent = $content -replace '\x1b\[[0-9;]*m', ''
    [System.IO.File]::WriteAllText($output_csv, $cleanContent, [System.Text.UTF8Encoding]::new($false))
}

$endTime = Get-Date
$totalElapsed = $endTime - $startTime
$avgTimePerFile = if ($successCount -gt 0) { $totalElapsed.TotalSeconds / $successCount } else { 0 }

Write-Host ""
Write-Host "PROCESAMIENTO COMPLETADO" -ForegroundColor Magenta
Write-Host ("=" * 60) -ForegroundColor Gray
if ($successCount -gt 0) {
    Write-Host "TIEMPO TOTAL:           $("{0:hh\:mm\:ss}" -f $totalElapsed)" -ForegroundColor Yellow
    Write-Host "PROMEDIO POR ARCHIVO:   $([math]::Round($avgTimePerFile, 2)) segundos" -ForegroundColor Yellow
    Write-Host "VELOCIDAD PROMEDIO:     $([math]::Round(60 / $avgTimePerFile, 1)) archivos/minuto" -ForegroundColor Yellow
}
Write-Host ""
Write-Host "ESTADISTICAS FINALES:" -ForegroundColor Cyan
Write-Host "  - Total en carpeta:     $totalFiles replays" -ForegroundColor White
Write-Host "  - Saltados (ya exist.): $skippedCount" -ForegroundColor Cyan
Write-Host "  - Procesados ahora:     $processedCount" -ForegroundColor White
Write-Host "  - Exitosos:             $successCount" -ForegroundColor Green
Write-Host "  - Con errores:          $errorCount" -ForegroundColor $(if ($errorCount -gt 0) { "Red" } else { "Gray" })
if ($processedCount -gt 0) {
    $successRate = [math]::Round(($successCount / $processedCount) * 100, 1)
    Write-Host "  - Tasa de exito:        $successRate%" -ForegroundColor $(if ($errorCount -eq 0) { "Green" } else { "Yellow" })
}

$totalJsonFiles = (Get-ChildItem -Path $json_dir -Filter "*.json" -ErrorAction SilentlyContinue | Measure-Object).Count
Write-Host ""
Write-Host "ARCHIVOS:" -ForegroundColor Cyan
Write-Host "  - $structured_csv" -ForegroundColor White
Write-Host "  - $json_dir\ ($totalJsonFiles archivos JSON totales)" -ForegroundColor White
Write-Host ("=" * 60) -ForegroundColor Gray

# Resumen de calidad de talentos mediante StreamReader (bajo uso de memoria)
if ($ShowTalentQuality -and (Test-Path $structured_csv)) {
    $totalPlayers = 0
    $playersWithAllTalents = 0
    $reader = [System.IO.StreamReader]::new($structured_csv, [System.Text.Encoding]::UTF8)
    try {
        $null = $reader.ReadLine() # saltar encabezado
        while ($null -ne ($line = $reader.ReadLine())) {
            if ($line.Length -eq 0) { continue }
            $totalPlayers++
            $cols = $line.Split(',')
            if ($cols.Length -ge 21 -and
                $cols[14] -ne '""' -and $cols[15] -ne '""' -and $cols[16] -ne '""' -and
                $cols[17] -ne '""' -and $cols[18] -ne '""' -and $cols[19] -ne '""' -and $cols[20] -ne '""') {
                $playersWithAllTalents++
            }
        }
    } finally {
        $reader.Dispose()
    }

    if ($totalPlayers -gt 0) {
        $talentRate = [math]::Round(($playersWithAllTalents / $totalPlayers) * 100, 1)
        $partialCount = $totalPlayers - $playersWithAllTalents
        $partialRate = [math]::Round(($partialCount / $totalPlayers) * 100, 1)
        Write-Host ""
        Write-Host "CALIDAD DE EXTRACCION DE TALENTOS:" -ForegroundColor Cyan
        Write-Host "  - Jugadores analizados:   $totalPlayers" -ForegroundColor White
        Write-Host "  - Con todos los talentos: $playersWithAllTalents ($talentRate%)" -ForegroundColor Green
        Write-Host "  - Con talentos parciales: $partialCount ($partialRate%)" -ForegroundColor Yellow
    }
}
Write-Host ""
