# Valheim-Transfert

Petit outil Windows pour passer un monde Valheim d'un hôte à l'autre, et continuer à jouer quand l'hôte habituel est indisponible.

Outil non officiel, sans lien avec Iron Gate.

## Installation

1. Sur cette page : **Code > Download ZIP**, puis extrayez l'archive.
2. Gardez `Valheim-Transfert.bat` et `Valheim-Transfert.ps1` dans le même dossier.
3. Double-cliquez sur `Valheim-Transfert.bat`.

Rien d'autre à installer : l'outil utilise le PowerShell fourni avec Windows.

## Utilisation

Fermez Valheim, lancez l'outil, puis choisissez :

- **1. SAUVEGARDER** : copie un monde de ce PC vers un autre emplacement (dossier partagé, clé USB...). À faire après avoir hébergé.
- **2. RÉCUPÉRER** : copie une sauvegarde vers le dossier Valheim de la session Windows en cours. À faire avant d'héberger.
- **3. Changer le dossier Valheim** : utile pour une installation particulière. Le choix est mémorisé.

Pour l'emplacement : Entrée accepte le chemin proposé, `P` ouvre une fenêtre pour parcourir, ou tapez un autre chemin.

Le plus simple à plusieurs est un dossier synchronisé (OneDrive, Google Drive, Dropbox...) partagé entre les hôtes.

## Mondes pris en charge

- **Valheim 1.0 et suivants** : chaque monde est un dossier (`_main.N.fwl2`, `_main.N.db2`, fichiers `.chunk`...). Il se copie toujours en entier.
- **Avant la 1.0** : un fichier `.fwl` et un fichier `.db`.

Les mondes sont cherchés en local (`worlds_local`) et dans le Steam Cloud. Si vous jouez chez un ami, le monde se trouve sur le PC de l'hôte : c'est à l'hôte de le sauvegarder.

## Dossier Valheim

L'outil cherche la version Steam dans toutes les bibliothèques Steam du PC. S'il ne trouve pas Valheim, il demande le chemin du dossier `Valheim`.

Valheim n'enregistre pas ses mondes dans son dossier d'installation, mais dans `C:\Users\<vous>\AppData\LocalLow\IronGate\Valheim\worlds_local`. Si vous indiquez le dossier d'installation, l'outil utilise donc automatiquement ce dossier-là.

## Protections

- Refuse de copier si Valheim ou son serveur est ouvert.
- Avertit si la version à remplacer est plus récente.
- Vérifie la copie avant de remplacer quoi que ce soit.
- Conserve les 10 dernières versions remplacées de chaque monde.

## Limites

- Un seul hôte à la fois : deux progressions séparées ne peuvent pas être fusionnées.
- Le monde récupéré est toujours placé en local (`worlds_local`), pas dans le Steam Cloud.
- Un serveur dédié utilisant un dossier personnalisé (`-savedir`) n'est pas détecté : indiquez ce dossier avec le choix 3.
- Les personnages ne sont pas copiés : chaque joueur garde le sien sur son PC.

## En ligne de commande

```powershell
.\Valheim-Transfert.bat -Mode Export -Monde MonMonde -Dossier "D:\Partage"
.\Valheim-Transfert.bat -Mode Import -Monde MonMonde -Dossier "D:\Partage"
```

Ajoutez `-Valheim "D:\MonDossier\Valheim"` pour imposer le dossier Valheim.

Ajoutez `-Oui` pour ne pas avoir de confirmation, y compris si la version remplacée est plus récente.
