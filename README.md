# They Are Billions — Save Manager

Gestionnaire de sauvegardes moderne (interface WPF thème sombre) pour **They Are Billions** (compatible **GOG** et **Steam**), pensé pour éviter de tout recommencer en cas de défaite ou de sauvegarde corrompue — sans aucune dépendance externe à installer.

---

## Fonctionnalités

* **Diagnostic en temps réel :** analyse le dossier `Saves`, vérifie les paires `.zxsav` / `.zxcheck`, contrôle l'intégrité ZIP (adapté au chiffrement natif du jeu) et distingue les sauvegardes de mission des écrans de défaite ou cartes de campagne.
* **Annuler une défaite en 1 clic :** restaure la sauvegarde automatique `_Backup` du jeu (ou revient sur la carte de campagne via le *Plan B* `~.zxcampaign`) avec copie de sécurité automatique avant chaque modification.
* **Auto-Backup en jeu & Historique :** surveille le dossier `Saves` toutes les 5 secondes et met à l'abri chaque nouvelle sauvegarde valide (en ignorant les sauvegardes de défaite de ~12 Ko), avec rotation automatique, notes personnalisées (*ex : « Jour 48 - Avant vague 4 »*) et restauration en 1 clic.
* **Récupération depuis la Corbeille Windows :** scanne la corbeille de la session en cours pour retrouver et restaurer des sauvegardes supprimées par erreur.
* **Arrêt d'urgence (`Kill jeu`) :** ferme instantanément `TheyAreBillions.exe` avant que le jeu n'écrase la sauvegarde si une vague perce vos défenses.
* **Automatisation complète & System Tray :**
  * Détection automatique des installations **GOG** et **Steam** (et apprentissage automatique du chemin dès que le jeu tourne).
  * Ouverture automatique de l'outil au démarrage du jeu (veille légère en arrière-plan).
  * Démarrage réduit près de l'horloge (*System Tray*) avec menu clic droit rapide et notifications discrètes.
  * Fermeture automatique de l'outil après avoir quitté le jeu.

---

## Prérequis

* **Windows 10 / 11**
* **Windows PowerShell 5.1** (inclus nativement dans Windows) ou **PowerShell 7+**
* Aucune installation supplémentaire requise.

---

## Installation & Utilisation

1. Téléchargez les fichiers du dépôt (ou l'archive depuis l'onglet **Releases**).
2. Extrayez-les dans un dossier dédié **en dehors** du dossier `Saves` (par exemple : `Documents\My Games\They Are Billions\TAB Save Manager\`).
3. Double-cliquez sur **`Lancer_TAB_SaveManager.vbs`** (lance l'interface silencieusement sans fenêtre PowerShell).
4. Rendez-vous dans l'onglet **Paramètres** pour activer le lancement automatique avec le jeu, le mode *System Tray* et la fermeture automatique.

> **Astuce Steam :** pensez à désactiver le **Steam Cloud** dans les propriétés de *They Are Billions* sur Steam afin d'éviter qu'il n'écrase vos sauvegardes restaurées localement.

---

## Structure du projet

| Fichier | Rôle |
| :--- | :--- |
| `Lancer_TAB_SaveManager.vbs` | Lanceur silencieux (évite la fenêtre PowerShell en arrière-plan sur Windows 11). |
| `TAB_SaveManager.ps1` | Application principale WPF (diagnostic, restaurations, historique, corbeille, Tray, paramètres). |
| `TAB_GameWatcher.ps1` | Veille légère en arrière-plan détectant le démarrage de `TheyAreBillions.exe`. |

---

## Licence

Distribué sous licence **MIT**. Voir le fichier `LICENSE` pour plus d'informations.
