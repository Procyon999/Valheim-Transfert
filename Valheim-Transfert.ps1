# Valheim-Transfert : passe un monde Valheim d'un hôte à l'autre via un dossier partagé.
# Usage normal : double-cliquer sur Valheim-Transfert.bat
# Usage direct : .\Valheim-Transfert.ps1 -Mode Export -Monde MonMonde -Dossier "D:\Partage" -Oui
param(
    [ValidateSet('', 'Export', 'Import')][string]$Mode = '',
    [string]$Monde = '',
    [string]$Dossier = '',
    [string]$Valheim = '',   # dossier Valheim à utiliser au lieu de la détection automatique
    [switch]$Oui   # répond oui à toutes les confirmations
)

$ErrorActionPreference = 'Stop'
$NbSauvegardes = 10

# Dossier où la version Steam enregistre les mondes (différent du dossier d'installation du jeu).
$RacineStandard = Join-Path $env:USERPROFILE 'AppData\LocalLow\IronGate\Valheim'
# Ligne 1 : dernier emplacement de sauvegarde. Ligne 2 : dossier Valheim choisi à la main.
$FichierConfig  = Join-Path $env:USERPROFILE '.valheim-transfert.txt'

function Confirm-Choix([string]$Question) {
    if ($Oui) { return $true }
    return (Read-Host "$Question (o/n)") -match '^\s*[oOyY]'
}

function Get-Config([int]$Ligne) {
    if (Test-Path -LiteralPath $FichierConfig) { return @(Get-Content -LiteralPath $FichierConfig -Encoding UTF8)[$Ligne] }
}

function Set-Config([int]$Ligne, [string]$Valeur) {
    $lignes = @("$(Get-Config 0)", "$(Get-Config 1)")
    $lignes[$Ligne] = $Valeur
    Set-Content -LiteralPath $FichierConfig -Value $lignes -Encoding UTF8
}

function Get-DossierSteam {
    (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
}

# Dossier d'installation du jeu, cherché dans toutes les bibliothèques Steam.
function Get-InstallationSteam {
    $steam = Get-DossierSteam
    if (-not $steam) { return }
    $bibliotheques = @($steam)
    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
    if (Test-Path -LiteralPath $vdf) {
        $bibliotheques += Get-Content -LiteralPath $vdf -Encoding UTF8 |
            Where-Object { $_ -match '^\s*"path"\s+"(.+)"' } | ForEach-Object { $Matches[1] -replace '\\\\', '\' }
    }
    foreach ($b in $bibliotheques) {
        # Combine et File.Exists : pas d'erreur si le disque d'une bibliothèque est débranché.
        $jeu = [IO.Path]::Combine($b, 'steamapps\common\Valheim')
        if ([IO.File]::Exists([IO.Path]::Combine($jeu, 'valheim.exe'))) { return [IO.Path]::GetFullPath($jeu) }
    }
}

function Read-Chemin([string]$Question, [string]$Titre) {
    $rep = "$(Read-Host $Question)".Trim().Trim('"')
    if ($rep -ne 'p') { return $rep }
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = $Titre
    if ($dlg.ShowDialog() -ne 'OK') { throw 'Aucun dossier choisi.' }
    return $dlg.SelectedPath
}

# Transforme le dossier indiqué en dossier contenant (ou devant contenir) worlds_local.
function Resolve-DossierValheim([string]$Chemin) {
    if (-not (Test-Path -LiteralPath $Chemin -PathType Container)) { throw "Dossier introuvable : $Chemin" }
    $Chemin = (Get-Item -LiteralPath $Chemin).FullName.TrimEnd('\')
    if ((Split-Path -Leaf $Chemin) -eq 'worlds_local') { return (Split-Path -Parent $Chemin) }
    if (Test-Path -LiteralPath (Join-Path $Chemin 'worlds_local')) { return $Chemin }
    foreach ($exe in 'valheim.exe', 'valheim_server.exe') {
        if (Test-Path -LiteralPath (Join-Path $Chemin $exe)) {
            Write-Host "C'est le dossier d'installation du jeu. Valheim enregistre ses mondes ailleurs, dans :" -ForegroundColor Yellow
            Write-Host "  $RacineStandard" -ForegroundColor Yellow
            return $RacineStandard
        }
    }
    Write-Host "Ce dossier ne contient ni le jeu, ni de sous-dossier worlds_local : $Chemin" -ForegroundColor Yellow
    if (Confirm-Choix 'L''utiliser quand même ?') { return $Chemin }
    throw 'Dossier refusé.'
}

function Read-DossierValheim {
    while ($true) {
        $rep = Read-Chemin 'Chemin du dossier "Valheim" (P = parcourir, Entrée = abandonner)' 'Choisissez le dossier Valheim'
        if (-not $rep) { throw 'Aucun dossier Valheim indiqué.' }
        try { $choix = Resolve-DossierValheim $rep }
        catch { Write-Host $_.Exception.Message -ForegroundColor Yellow; continue }
        Set-Config 1 $choix
        return $choix
    }
}

# Ordre : paramètre, dossier choisi précédemment, version Steam, puis question à l'utilisateur.
function Find-DossierValheim {
    if ($Valheim) { return Resolve-DossierValheim $Valheim }
    $retenu = Get-Config 1
    if ($retenu) {
        if (($retenu -eq $RacineStandard) -or (Test-Path -LiteralPath $retenu)) { return $retenu }
        Write-Host "Le dossier Valheim choisi précédemment est introuvable : $retenu" -ForegroundColor Yellow
    }
    $jeu = Get-InstallationSteam
    if ($jeu) { Write-Host "Valheim (Steam) : $jeu" }
    if ($jeu -or (Test-Path -LiteralPath $RacineStandard)) { return $RacineStandard }
    if ($Oui) { throw 'Valheim est introuvable sur ce PC. Indiquez son dossier avec -Valheim.' }
    Write-Host "`
Valheim est introuvable sur ce PC (ni version Steam, ni dossier de sauvegarde)." -ForegroundColor Yellow
    return Read-DossierValheim
}

function Assert-JeuFerme {
    if (Get-Process -Name 'valheim', 'valheim_server' -ErrorAction SilentlyContinue) {
        throw "Valheim (ou son serveur) est en cours d'exécution. Fermez-le puis relancez ce programme."
    }
}

# Date de la dernière sauvegarde complète d'un monde Valheim 1.0, ou rien si le dossier n'en est pas un.
# Un monde 1.0 est un dossier : des .chunk, plus _main.N.fwl2/.db2/.chunks/.ok (N augmente à chaque sauvegarde).
function Get-DateMonde([string]$Chemin) {
    $dates = foreach ($ok in Get-ChildItem -LiteralPath $Chemin -File | Where-Object { $_.Name -match '^_main\.\d+\.ok$' }) {
        $base = Join-Path $Chemin $ok.BaseName
        $manquants = @('.fwl2', '.db2', '.chunks' | Where-Object { -not (Test-Path -LiteralPath ($base + $_)) })
        if (-not $manquants) { (Get-Item -LiteralPath ($base + '.db2')).LastWriteTime }
    }
    $dates | Sort-Object -Descending | Select-Object -First 1
}

# Mondes complets d'un dossier, sans les sauvegardes automatiques du jeu.
function Get-Mondes([string]$Chemin, [string]$Origine) {
    if (-not (Test-Path -LiteralPath $Chemin)) { return }
    # Valheim 1.0 et suivants : un dossier par monde.
    foreach ($d in Get-ChildItem -LiteralPath $Chemin -Directory) {
        if ($d.Name -match '_backup_|^_transfert_en_cours_') { continue }
        $date = Get-DateMonde $d.FullName
        if ($date) {
            [pscustomobject]@{ Nom = $d.Name; Dossier = $Chemin; Origine = $Origine; Date = $date; Elements = @($d.Name) }
        }
    }
    # Avant la 1.0 : deux fichiers par monde.
    foreach ($fwl in Get-ChildItem -LiteralPath $Chemin -File | Where-Object { $_.Extension -eq '.fwl' }) {
        $nom = $fwl.BaseName
        $db = Join-Path $Chemin ($nom + '.db')
        if ($nom -match '_backup_' -or -not (Test-Path -LiteralPath $db)) { continue }
        [pscustomobject]@{
            Nom = $nom; Dossier = $Chemin; Origine = "$Origine, ancien format"
            Date = (Get-Item -LiteralPath $db).LastWriteTime; Elements = @("$nom.fwl", "$nom.db")
        }
    }
}

# Mondes enregistrés dans le Steam Cloud (892970 = identifiant Steam de Valheim).
function Get-MondesCloud {
    $steam = Get-DossierSteam
    if (-not $steam) { return }
    $userdata = Join-Path $steam 'userdata'
    if (-not (Test-Path -LiteralPath $userdata)) { return }
    foreach ($compte in Get-ChildItem -LiteralPath $userdata -Directory) {
        Get-Mondes (Join-Path $compte.FullName '892970\remote\worlds') 'Steam Cloud'
    }
}

function Select-Monde($Liste) {
    $Liste = @($Liste | Sort-Object Date -Descending)
    if ($Monde) {
        $trouve = @($Liste | Where-Object { $_.Nom -eq $Monde })
        if (-not $trouve) { throw "Monde introuvable : $Monde" }
        return $trouve[0]
    }
    Write-Host "`nMondes trouvés :"
    for ($i = 0; $i -lt $Liste.Count; $i++) {
        $m = $Liste[$i]
        Write-Host ("  {0}. {1}   [{2}]   modifié le {3:dd/MM/yyyy HH:mm}" -f ($i + 1), $m.Nom, $m.Origine, $m.Date)
    }
    while ($true) {
        $n = 0
        $rep = Read-Host 'Numéro du monde (Entrée = 1)'
        if (-not $rep) { return $Liste[0] }
        if ([int]::TryParse($rep, [ref]$n) -and $n -ge 1 -and $n -le $Liste.Count) { return $Liste[$n - 1] }
        Write-Host 'Numéro invalide.' -ForegroundColor Yellow
    }
}

function Select-DossierPartage([string]$Libelle) {
    if ($Dossier) { return $Dossier }
    # Proposition : dernier dossier utilisé, sinon OneDrive personnel (jamais le professionnel), sinon Documents.
    $propose = Get-Config 0
    if (-not $propose) {
        $base = [Environment]::GetFolderPath('MyDocuments')
        if ($env:OneDriveConsumer -and (Test-Path -LiteralPath $env:OneDriveConsumer)) { $base = $env:OneDriveConsumer }
        $propose = Join-Path $base 'Valheim-Partage'
    }
    Write-Host "`n$Libelle"
    Write-Host "Chemin proposé : $propose"
    $rep = Read-Chemin 'Entrée = accepter, P = parcourir, ou tapez un autre chemin' $Libelle
    if (-not $rep) { return $propose }
    return $rep
}

# Renommage en une seule opération : tout ou rien. Move-Item, lui, peut laisser un dossier à moitié
# déplacé si un fichier est verrouillé.
function Move-EnBloc([string]$De, [string]$Vers) {
    if ([IO.Directory]::Exists($De)) { [IO.Directory]::Move($De, $Vers) } else { [IO.File]::Move($De, $Vers) }
}

# Copie un monde, quel que soit son format. L'ancienne version de destination est mise de côté.
function Copy-Monde($Source, [string]$Destination, [string]$DossierAnciens) {
    $nom = $Source.Nom
    New-Item -ItemType Directory -Path $Destination -Force | Out-Null

    # Copie dans un dossier provisoire et contrôle, avant de toucher à l'existant.
    $provisoire = Join-Path $Destination "_transfert_en_cours_$nom"
    if (Test-Path -LiteralPath $provisoire) { Remove-Item -LiteralPath $provisoire -Recurse -Force }
    New-Item -ItemType Directory -Path $provisoire | Out-Null
    try {
        foreach ($element in $Source.Elements) {
            $origine = Join-Path $Source.Dossier $element
            $cible = Join-Path $provisoire $element
            if (Test-Path -LiteralPath $origine -PathType Container) {
                New-Item -ItemType Directory -Path $cible | Out-Null
                # cacheMinimap* : cache que le jeu recrée tout seul.
                $fichiers = @(Get-ChildItem -LiteralPath $origine -File -Force | Where-Object { $_.Name -notlike 'cacheMinimap*' })
            }
            else {
                $fichiers = @(Get-Item -LiteralPath $origine)
                $cible = $provisoire
            }
            foreach ($f in $fichiers) {
                $copie = Join-Path $cible $f.Name
                Copy-Item -LiteralPath $f.FullName -Destination $copie -Force
                if ((Get-FileHash -LiteralPath $f.FullName).Hash -ne (Get-FileHash -LiteralPath $copie).Hash) {
                    throw "La copie de $($f.Name) est corrompue. L'ancienne version n'a pas été modifiée."
                }
            }
        }

        # Tout ce qui porte ce nom est mis de côté, dans les deux formats, pour que le jeu ne les confonde pas.
        $existants = @($nom, "$nom.fwl", "$nom.db", "$nom.fwl.old", "$nom.db.old" |
            Where-Object { Test-Path -LiteralPath (Join-Path $Destination $_) })
        $parent = Join-Path $DossierAnciens $nom
        $garde = Join-Path $parent (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss-fff')
        if ($existants) { New-Item -ItemType Directory -Path $garde -Force | Out-Null }
        $deplaces = @(); $installes = @()
        try {
            foreach ($e in $existants) {
                Move-EnBloc (Join-Path $Destination $e) (Join-Path $garde $e)
                $deplaces += $e
            }
            foreach ($e in $Source.Elements) {
                Move-EnBloc (Join-Path $provisoire $e) (Join-Path $Destination $e)
                $installes += $e
            }
        }
        catch {
            # Retour à l'état de départ.
            foreach ($e in $installes) { Remove-Item -LiteralPath (Join-Path $Destination $e) -Recurse -Force }
            foreach ($e in $deplaces) { Move-EnBloc (Join-Path $garde $e) (Join-Path $Destination $e) }
            throw
        }
    }
    finally {
        Remove-Item -LiteralPath $provisoire -Recurse -Force -ErrorAction SilentlyContinue
    }

    if ($existants) {
        Write-Host "Ancienne version conservée dans : $garde"
        Get-ChildItem -LiteralPath $parent -Directory | Sort-Object Name -Descending |
            Select-Object -Skip $NbSauvegardes | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force }
    }
}

try {
    Write-Host '=== Transfert de monde Valheim ===' -ForegroundColor Cyan
    Write-Host "Session Windows : $env:USERPROFILE"
    Assert-JeuFerme
    $RacineValheim = Find-DossierValheim
    Write-Host "Dossier des mondes : $(Join-Path $RacineValheim 'worlds_local')"

    while (-not $Mode) {
        Write-Host "`n  1. SAUVEGARDER : copier mon monde de Valheim vers un autre emplacement"
        Write-Host '  2. RÉCUPÉRER   : copier une sauvegarde vers le dossier Valheim de cette session'
        Write-Host '  3. Changer le dossier Valheim'
        switch (Read-Host 'Votre choix') {
            '1' { $Mode = 'Export' }
            '2' { $Mode = 'Import' }
            '3' {
                $RacineValheim = Read-DossierValheim
                Write-Host "Dossier des mondes : $(Join-Path $RacineValheim 'worlds_local')"
            }
            default { throw 'Choix invalide.' }
        }
    }

    $MondesLocaux = Join-Path $RacineValheim 'worlds_local'
    if ($Mode -eq 'Export') {
        $liste = @(Get-Mondes $MondesLocaux 'Local') + @(Get-MondesCloud)
        if (-not $liste) { throw "Aucun monde trouvé sur ce PC (ni dans $MondesLocaux, ni dans le Steam Cloud). Si vous jouez chez un ami, le monde est sur le PC de l'hôte : c'est à l'hôte de faire la sauvegarde." }
        $source = Select-Monde $liste
        $partage = Select-DossierPartage 'Où copier le monde ?'
        $destination = $partage
        $anciens = Join-Path $partage '_anciennes_versions'
    }
    else {
        $partage = Select-DossierPartage 'Où se trouve la sauvegarde à récupérer ?'
        if (-not (Test-Path -LiteralPath $partage)) { throw "Emplacement introuvable : $partage" }
        # Un fichier a été indiqué : ancien format, on prend ce monde ; sinon on continue avec son dossier.
        if (Test-Path -LiteralPath $partage -PathType Leaf) {
            if ($partage -match '\.(fwl|db)$') { $Monde = [IO.Path]::GetFileNameWithoutExtension($partage) }
            $partage = Split-Path -Parent $partage
        }
        # Le dossier d'un monde 1.0 a été indiqué directement.
        if (Get-DateMonde $partage) {
            $Monde = Split-Path -Leaf $partage
            $partage = Split-Path -Parent $partage
        }
        $partage = (Get-Item -LiteralPath $partage).FullName.TrimEnd('\')
        if ($partage -eq $MondesLocaux) { throw 'Cet emplacement est déjà le dossier Valheim de cette session.' }
        $liste = @(Get-Mondes $partage 'Sauvegarde')
        if (-not $liste) {
            Write-Host 'Rien directement à cet emplacement, recherche dans les sous-dossiers...'
            $liste = @(Get-ChildItem -LiteralPath $partage -Directory -Recurse -Depth 4 -ErrorAction SilentlyContinue |
                ForEach-Object { Get-Mondes $_.FullName $_.FullName.Substring($partage.Length).TrimStart('\') })
        }
        if (-not $liste) { throw "Aucun monde Valheim complet dans $partage ni dans ses sous-dossiers." }
        $source = Select-Monde $liste
        $destination = $MondesLocaux
        $anciens = Join-Path $RacineValheim 'anciennes_versions_transfert'
        if (@(Get-MondesCloud | Where-Object { $_.Nom -eq $source.Nom })) {
            Write-Host "`nAttention : un monde '$($source.Nom)' existe aussi dans votre Steam Cloud." -ForegroundColor Yellow
            Write-Host "Dans Valheim, choisissez bien la version locale (sans l'icône nuage)." -ForegroundColor Yellow
        }
    }

    Write-Host "`nMonde : $($source.Nom)"
    Write-Host "De    : $($source.Dossier)"
    Write-Host "Vers  : $destination"

    $enPlace = Get-Mondes $destination '' | Where-Object { $_.Nom -eq $source.Nom } | Sort-Object Date -Descending | Select-Object -First 1
    if ($enPlace) {
        $dateDest = $enPlace.Date
        # Marge de 2 s : certains disques arrondissent les dates.
        if ($dateDest -gt $source.Date.AddSeconds(2)) {
            Write-Host ("`nATTENTION : la version de destination est PLUS RÉCENTE ({0:dd/MM/yyyy HH:mm}) que celle à copier ({1:dd/MM/yyyy HH:mm})." -f $dateDest, $source.Date) -ForegroundColor Red
            Write-Host 'Continuer ferait revenir le monde en arrière.' -ForegroundColor Red
        }
    }
    if (-not (Confirm-Choix 'Lancer la copie ?')) { Write-Host 'Annulé, rien n''a été modifié.'; exit 0 }

    Assert-JeuFerme
    Copy-Monde $source $destination $anciens
    Set-Config 0 $partage

    Write-Host "`nTerminé : copie vérifiée." -ForegroundColor Green
    if ($Mode -eq 'Export') { Write-Host 'Attendez la fin de la synchronisation (OneDrive, Drive...) avant d''éteindre le PC.' }
    else { Write-Host "Lancez Valheim, choisissez '$($source.Nom)' et cochez l'option de démarrage du serveur." }
    exit 0
}
catch {
    Write-Host "`nERREUR : $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
