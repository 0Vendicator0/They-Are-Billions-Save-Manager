# ==============================================================================
# They Are Billions - Save Manager v1.4.0
# WPF Modern & Steampunk Theme | EN/FR | Custom Maps | GitHub Auto-Updater
# Compatible Windows PowerShell 5.1+ & PowerShell 7+
# ==============================================================================

param(
    [switch]$AutoLaunched
)

$script:AppVersion = "1.4.0"
$script:GitHubRepo = "0Vendicator0/They-Are-Billions-Save-Manager"

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.IO.Compression.FileSystem

# --- Smart Folder Structure Resolution (root / app / assets) ---
$script:AppDir = $PSScriptRoot
$script:RootDir = if ((Split-Path -Path $PSScriptRoot -Leaf) -ieq "app") {
    Split-Path -Path $PSScriptRoot -Parent
} else {
    $PSScriptRoot
}
$script:AssetsDir = if (Test-Path -LiteralPath (Join-Path $script:RootDir "assets")) {
    Join-Path $script:RootDir "assets"
} else {
    $script:RootDir
}

# --- Win32 Shell / Taskbar Icon Helper (AppUserModelID + WM_SETICON) ---
if (-not ([System.Management.Automation.PSTypeName]'TABShellHelper').Type) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class TABShellHelper {
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern int SetCurrentProcessExplicitAppUserModelID(string AppID);

    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern IntPtr SendMessage(IntPtr hWnd, int Msg, IntPtr wParam, IntPtr lParam);
}
"@
}
try { [void][TABShellHelper]::SetCurrentProcessExplicitAppUserModelID("0Vendicator0.TABSaveManager") } catch { }


# --- Win32 Interop for Permanent In-Game Health Bars ---
if (-not ([System.Management.Automation.PSTypeName]'TABKeyHelper').Type) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class TABKeyHelper {
    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll", SetLastError = true)]
    public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    [DllImport("user32.dll")]
    public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    [DllImport("user32.dll")]
    public static extern uint MapVirtualKey(uint uCode, uint uMapType);

    [DllImport("user32.dll")]
    public static extern short GetAsyncKeyState(int vKey);

    private const uint KEYEVENTF_KEYUP = 0x0002;
    private const uint KEYEVENTF_EXTENDEDKEY = 0x0001;

    public static void HoldKey(byte vk) {
        byte scan = (byte)MapVirtualKey(vk, 0);
        uint flags = (vk == 0xA3) ? KEYEVENTF_EXTENDEDKEY : 0;
        keybd_event(vk, scan, flags, UIntPtr.Zero);
    }

    public static void ReleaseKey(byte vk) {
        byte scan = (byte)MapVirtualKey(vk, 0);
        uint flags = KEYEVENTF_KEYUP | ((vk == 0xA3) ? KEYEVENTF_EXTENDEDKEY : 0);
        keybd_event(vk, scan, flags, UIntPtr.Zero);
    }

    public static bool IsKeyDown(byte vk) {
        return (GetAsyncKeyState(vk) & 0x8000) != 0;
    }
}
"@
}

$script:HealthBarKeyMap = @{
    "F12"        = [byte]0x7B
    "F11"        = [byte]0x7A
    "NumPad1"    = [byte]0x61
    "NumPad0"    = [byte]0x60
    "ScrollLock" = [byte]0x91
    "RightCtrl"  = [byte]0xA3
}
$script:HealthBarKeyHeld = $false
$script:HeldHealthBarVk  = [byte]0


try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13
} catch {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}

# --- Prevent duplicate windows ---
$uiMutexName = "Global\TAB_SaveManager_UI_Mutex"
$uiCreated   = $false
$uiMutex     = New-Object System.Threading.Mutex($true, $uiMutexName, [ref]$uiCreated)
if (-not $uiCreated) { exit }

# ==============================================================================
# LOCALIZATION DICTIONARY (EN default / FR)
# ==============================================================================
$script:Strings = @{
    EN = @{
        AppTitle            = "They Are Billions — Save Manager v$($script:AppVersion)"
        Subtitle            = "Save Manager v$($script:AppVersion)"
        NavSaves            = "  My Saves"
        NavHistory          = "  Auto-Backup & History"
        NavMaps             = "  Custom Maps"
        NavBin              = "  Recycle Bin"
        NavSettings         = "  Settings"
        TitleSaves          = "My Saves"
        TitleHistory        = "Auto-Backup & History"
        TitleMaps           = "Custom Maps (Workshop & Local)"
        TitleBin            = "Recycle Bin (Current Session)"
        TitleSettings       = "Settings"
        BtnLaunchGame       = "Launch Game"
        BtnHideToTray       = "Minimize (Tray)"
        BtnOpenDir          = "Open Saves"
        BtnRefresh          = "Refresh"
        BtnKillGame         = "Emergency Kill (Game)"
        BadgeUpdateFmt      = "Update v{0} Available"
        LblAutoBackupSide   = "IN-GAME AUTO-BACKUP"
        LblGameStatusSide   = "GAME STATUS (LIVE)"
        WatchStopped        = "Stopped"
        WatchActiveSide     = "ACTIVE (protecting)"
        GameActive          = "RUNNING (close game before restoring)"
        GameClosed          = "Game closed (ready)"
        GameClosingSoon     = "Auto-closing in 5s..."
        FolderPrefix        = "Folder:"
        LogTitle            = "Activity Log"
        SavesGuideBold      = "Just lost a mission? "
        SavesGuideText1     = "1) Close the game (or use Emergency Kill before defeat).  2) Select your save below.  3) Click Undo Defeat or restore an older point in Auto-Backup & History."
        ColFile             = "File"
        ColSize             = "Size"
        ColModified         = "Modified"
        ColCheck            = ".zxcheck Pair"
        ColZip              = "ZIP Archive"
        ColDiag             = "Status"
        CardUndoTitle       = "Undo Defeat"
        CardUndoDesc        = "Restores the game's _Backup auto-save made before defeat."
        CardManualTitle     = "Backup Now"
        CardManualDesc      = "Creates a manual safety point (with note) before a big wave."
        CardRepairTitle     = "Repair Loading"
        CardRepairDesc      = "Recreates the _Backup pair if the game fails to load."
        CardPlanBTitle      = "Plan B: Campaign Map"
        CardPlanBDesc       = "Returns to the world map right before the mission (~)."
        HistHeaderTitle     = "Automatic backup while playing"
        HistHeaderDesc      = "Automatically copies your mission save every 5 seconds when updated, never overwriting with a ~12 KB defeat save."
        HistSummaryFmt      = "Active thresholds: {0} KB min | {1} max backups (configurable in Settings)"
        BtnStartWatch       = "Start Auto-Backup"
        BtnStopWatch        = "Stop Auto-Backup"
        WatchStateStopped   = "Status: Stopped"
        WatchStateActive    = "ACTIVE (scanning every 5s)"
        ColDate             = "Date & Time"
        ColType             = "Type"
        ColSaveFile         = "Save (.zxsav)"
        ColNote             = "Note / Label"
        BtnRestore1Click    = "Restore (1-Click)"
        BtnEditNote         = "Add / Edit Note"
        BtnDeleteBackup     = "Delete"
        BtnOpenBackups      = "Open _Backups_TAB"
        MapsHeaderTitle     = "Import Custom Maps (Steam Workshop & Local)"
        MapsHeaderDesc      = "Paste a Steam Workshop URL or Map ID (downloads via SteamCMD into CustomLevels), or import a local .tablevel / .zip / .zxsav map."
        BtnOpenWorkshop     = "Browse Steam Workshop"
        BtnDownloadWorkshop = "Download from Workshop"
        BtnImportLocalMap   = "Import Local (.tablevel / .zip / .zxsav)"
        ColMapName          = "Custom Map"
        ColMapPath          = "Location"
        BtnDeleteMap        = "Delete Selected Map"
        BtnOpenMapsDir      = "Open CustomLevels"
        BinGuideBold        = "Windows Recycle Bin Recovery: "
        BinGuideText        = "If you manually deleted a save, check the pair (.zxsav + .zxcheck) below and click Restore. Original files stay in the Recycle Bin."
        ColOrigName         = "Original Name"
        ColDeleted          = "Deleted On"
        BtnRestoreBin       = "Restore Checked to Saves"
        BtnToggleAllBin     = "Check / Uncheck All"
        BtnScanBin          = "Rescan Recycle Bin"
        SetSecLangUpd       = "APPEARANCE, LANGUAGE & UPDATES"
        LblLanguage         = "Interface language:"
        LblTheme            = "Visual theme:"
        ChkCheckUpdates     = "Automatically check for updates on GitHub at startup"
        BtnCheckUpdateNow   = "Check for Updates"
        LblCurrentVer       = "Current version: v$($script:AppVersion)"
        SetSecAuto          = "GAME AUTOMATION & COMFORT"
        ChkLaunchWithGame   = "Automatically open Save Manager when launching the game (GOG / Steam)"
        ChkLaunchWithGameD  = "Installs a lightweight background watcher at Windows startup that detects TheyAreBillions.exe."
        ChkStartInTray      = "Start minimized to System Tray when launched with the game"
        ChkStartInTrayD     = "Prevents the window from popping over the game (right-click the zombie tray icon for quick actions)."
        ChkAutoStartBackup  = "Automatically start Auto-Backup when Save Manager opens"
        ChkAutoStartBackupD = "Protects your saves immediately on launch."
        ChkNotifyAuto       = "Show a discreet Windows notification on each Auto-Backup"
        ChkNotifyAutoD      = "Confirms a save was backed up without leaving the game."
        ChkCloseAfterGame   = "Automatically close Save Manager after exiting They Are Billions"
        ChkCloseAfterGameD  = "Cleanly closes the tool 5 seconds after the game exits."
        LblWatcherPrefix    = "Windows Watcher: "
        WatcherActive       = "ACTIVE (tool will auto-open with the game)"
        WatcherOff          = "Disabled (manual launch only)"
        SetSecBackup        = "AUTO-BACKUP SETTINGS"
        LblMinKB            = "Minimum mission save size (KB):"
        LblMinKBHint        = "(ignores ~12 KB defeat saves)"
        LblMaxKeep          = "Maximum Auto-Backups to keep:"
        LblMaxKeepHint      = "(auto-rotates oldest backups)"
        SetSecPaths         = "FOLDERS & GAME EXECUTABLE (GOG / STEAM)"
        LblGameExe          = "Game executable (TheyAreBillions.exe): "
        BtnAutoDetect       = "Auto-Detect"
        BtnBrowse           = "Browse..."
        LblSavesFolder      = "They Are Billions Saves folder:"
        BtnSaveSettings     = "Save Settings"
        BtnOpenAppDir       = "Open Tool Folder"
        BtnResetSettings    = "Reset Defaults"
        TrayOpen            = "Open Save Manager"
        TrayBackup          = "Backup Now"
        TrayLaunch          = "Launch They Are Billions"
        TrayKill            = "Emergency Kill (Game)"
        TrayQuit            = "Quit"
        SetSecHealthBar     = "PERMANENT HEALTH BARS (IN-GAME)"
        ChkPermHealthBars   = "Keep Unit & Building Health Bars permanently visible in-game"
        LblHealthBarKey     = "Key bound in-game:"
        HealthBarTipWhatB   = "What this does: "
        HealthBarTipWhatT   = "Automatically holds the health-bar key whenever They Are Billions is focused (even after Alt+Tab or starting a new game), and instantly releases it when you switch back to Windows, Discord, or your browser."
        HealthBarTipKeyB    = "Recommended in-game setup: "
        HealthBarTipKeyT    = "In They Are Billions > Options > Controls > Show Health Bars, bind F12 (recommended: never types characters in save names and has no Windows shortcut conflict) or NumPad 1 as a reliable fallback. Avoid Alt (causes Alt+Tab / Alt+F4 conflicts)."
        TrayHealthOn        = "Permanent Health Bars: ON"
        TrayHealthOff       = "Permanent Health Bars: OFF"
        BtnRenameMap        = "Rename Map"
        RenameMapTitle      = "Rename Custom Map"
        RenameMapPrompt     = "New map name (without extension):"
        RenameMapExists     = "A custom map named '{0}' already exists. Choose another name."
        RenameMapDone       = "Custom map renamed: '{0}' -> '{1}'"
        BtnShortcutDesktop  = "Desktop Shortcut"
        BtnShortcutStart    = "Start Menu Shortcut"
        ShortcutCreated     = "Shortcut created with zombie icon:`r`n{0}"
        ShortcutFailed      = "Unable to create shortcut: {0}"
        LogAutoBackupStart  = "Auto-Backup started."
        LogAutoBackupStop   = "Auto-Backup stopped."
        LogGameLaunched     = "Game launched: {0}"
        LogLaunchError      = "Launch error: {0}"
        LogKillNotRunning   = "Emergency Kill: TheyAreBillions.exe is not running."
        LogKillDone         = "[EMERGENCY KILL] TheyAreBillions.exe terminated!"
        BalloonKillTitle    = "Emergency Kill"
        BalloonKillMsg      = "TheyAreBillions.exe terminated before overwriting save."
        LogKillFail         = "Kill failed: {0}"
        LogGameAutoPath     = "Auto-detected game path: {0}"
        LogGameAutoClose    = "Game exited — auto-closing in 5s..."
        LogSafetyCreated    = "Safety backup created: {0} ({1} files)"
        LogSettingsSaved    = "Settings saved (MinKB={0}, MaxKeep={1})."
        LogDetectedGame     = "Detected game: {0}"
        LogMapDeleted       = "Custom map deleted: {0}"
        LogLocalMapImport   = "Local map import: {0} file(s) installed in CustomLevels."
        LogWsDownloading    = "SteamCMD: downloading Workshop item {0} (App 644930)..."
        LogWsImported       = "Workshop map imported: {0} -> {1}"
        MsgWsImported       = "Custom map imported: {0}`r`nSaved as: {1}"
        LogWsFailed         = "Workshop ID {0} not downloaded (anonymous access restricted or invalid ID)."
        LogWsError          = "Workshop download error: {0}"
        LogSteamCmdDl       = "Downloading SteamCMD..."
        LogSteamCmdDone     = "SteamCMD installed."
        LogSteamCmdFail     = "SteamCMD download failed: {0}"
        MsgSelectSaveFirst  = "Select a save row first."
        TitleSelection      = "Selection"
        TitleConfirm        = "Confirm"
        TitleNotFound       = "Not Found"
        MsgNoBackupFound    = "No _Backup found for '{0}'. Check Auto-Backup & History or Recycle Bin."
        MsgConfirmUndo      = "Restore '{0}' from {0}_Backup?"
        MsgConfirmPlanB     = "Apply Plan B (Campaign Map) for '{0}'?"
        MsgConfirmHistRest  = "Restore '{0}' ({1})?"
        MsgConfirmDelBak    = "Delete backup '{0}'?"
        MsgConfirmDelMap    = "Delete custom map '{0}'?"
        LogRepairDone       = "Recreated {0}_Backup pair."
        LogUndoDone         = "Restored '{0}' from _Backup."
        LogPlanBDone        = "Plan B applied for '{0}'."
        LogHistRestDone     = "Restored '{0}' from history."
        BalloonManualDone   = "Manual backup created."
        BalloonTrayActive   = "Auto-Backup active in System Tray."
        LogHBState          = "Permanent Health Bars: {0}"
        LogHBKeySet         = "Health Bars key set to: {0}"
        LogHBTrayToggle     = "Permanent Health Bars toggled from Tray: {0}"
        LogAutoBakOk        = "Auto-Backup OK: {0} ({1} KB)"
        LogUpdDownloading   = "Downloading v{0}..."
        LogUpdFailed        = "Update failed: {0}"
        MsgUpdNoMain        = "TAB_SaveManager.ps1 not found in the downloaded archive."
        UpdateChecking      = "Checking GitHub for updates..."
        UpdateUpToDate      = "You are up to date (v$($script:AppVersion))."
        UpdateAvailTitle    = "Update Available"
        UpdateAvailMsg      = "A new version (v{0}) is available on GitHub!`r`nCurrent version: v{1}`r`n`r`nDo you want to download and install it automatically?`r`n(Your config.json and _Backups_TAB folder will be preserved.)"
        UpdateErr           = "Unable to check for updates: {0}"
    }
    FR = @{
        AppTitle            = "They Are Billions — Save Manager v$($script:AppVersion)"
        Subtitle            = "Save Manager v$($script:AppVersion)"
        NavSaves            = "  Mes Sauvegardes"
        NavHistory          = "  Auto-Backup & Historique"
        NavMaps             = "  Custom Maps"
        NavBin              = "  Corbeille"
        NavSettings         = "  Paramètres"
        TitleSaves          = "Mes Sauvegardes"
        TitleHistory        = "Auto-Backup & Historique"
        TitleMaps           = "Custom Maps (Workshop & Local)"
        TitleBin            = "Corbeille (Session en cours)"
        TitleSettings       = "Paramètres"
        BtnLaunchGame       = "Lancer le jeu"
        BtnHideToTray       = "Réduire (Tray)"
        BtnOpenDir          = "Ouvrir Saves"
        BtnRefresh          = "Actualiser"
        BtnKillGame         = "Arrêt d'urgence (Kill jeu)"
        BadgeUpdateFmt      = "MAJ v{0} disponible"
        LblAutoBackupSide   = "AUTO-BACKUP EN JEU"
        LblGameStatusSide   = "ÉTAT DU JEU (EN DIRECT)"
        WatchStopped        = "Arrêté"
        WatchActiveSide     = "ACTIF (protection en cours)"
        GameActive          = "ACTIF (ferme le jeu avant de restaurer)"
        GameClosed          = "Jeu fermé (prêt)"
        GameClosingSoon     = "Fermeture auto dans 5s..."
        FolderPrefix        = "Dossier :"
        LogTitle            = "Journal d'activité"
        SavesGuideBold      = "Tu viens de perdre une partie ? "
        SavesGuideText1     = "1) Ferme le jeu (ou utilise Arrêt d'urgence avant la fin).  2) Clique sur ta partie.  3) Clique sur Annuler ma défaite ou restaure un point précis dans Auto-Backup & Historique."
        ColFile             = "Fichier"
        ColSize             = "Taille"
        ColModified         = "Modifié le"
        ColCheck            = "Paire .zxcheck"
        ColZip              = "Archive ZIP"
        ColDiag             = "Diagnostic"
        CardUndoTitle       = "Annuler ma défaite"
        CardUndoDesc        = "Charge la sauvegarde auto (_Backup) faite avant de perdre."
        CardManualTitle     = "Sauvegarder maintenant"
        CardManualDesc      = "Crée un point de secours manuel (avec note) avant une vague."
        CardRepairTitle     = "Réparer le chargement"
        CardRepairDesc      = "Recrée la paire _Backup si le jeu affiche une erreur."
        CardPlanBTitle      = "Plan B : Carte Campagne"
        CardPlanBDesc       = "Revient sur la carte du monde avant la mission (~)."
        HistHeaderTitle     = "Sauvegarde automatique pendant que tu joues"
        HistHeaderDesc      = "Copie automatiquement ta mission toutes les 5 secondes dès que le jeu sauvegarde, sans jamais écraser avec un écran de défaite (~12 Ko)."
        HistSummaryFmt      = "Seuils actifs : {0} Ko min. | {1} backups max (réglable dans Paramètres)"
        BtnStartWatch       = "Démarrer l'Auto-Backup"
        BtnStopWatch        = "Arrêter l'Auto-Backup"
        WatchStateStopped   = "État : Arrêté"
        WatchStateActive    = "ACTIF (scan toutes les 5s)"
        ColDate             = "Date & Heure"
        ColType             = "Type"
        ColSaveFile         = "Sauvegarde (.zxsav)"
        ColNote             = "Note / Étiquette"
        BtnRestore1Click    = "Restaurer (1 clic)"
        BtnEditNote         = "Ajouter / Modifier note"
        BtnDeleteBackup     = "Supprimer"
        BtnOpenBackups      = "Ouvrir _Backups_TAB"
        MapsHeaderTitle     = "Importer des Custom Maps (Steam Workshop & Local)"
        MapsHeaderDesc      = "Colle un lien Steam Workshop ou un ID de carte (télécharge via SteamCMD dans CustomLevels), ou importe une carte locale (.tablevel / .zip / .zxsav)."
        BtnOpenWorkshop     = "Ouvrir Steam Workshop"
        BtnDownloadWorkshop = "Télécharger du Workshop"
        BtnImportLocalMap   = "Importer local (.tablevel / .zip / .zxsav)"
        ColMapName          = "Carte personnalisée"
        ColMapPath          = "Emplacement"
        BtnDeleteMap        = "Supprimer la carte"
        BtnOpenMapsDir      = "Ouvrir CustomLevels"
        BinGuideBold        = "Récupération depuis la Corbeille Windows : "
        BinGuideText        = "Si tu as supprimé une sauvegarde à la main, coche la paire (.zxsav + .zxcheck) ci-dessous puis clique sur Restaurer. Les originaux restent dans la corbeille."
        ColOrigName         = "Nom d'origine"
        ColDeleted          = "Supprimé le"
        BtnRestoreBin       = "Restaurer les fichiers cochés"
        BtnToggleAllBin     = "Tout cocher / décocher"
        BtnScanBin          = "Rescanner la Corbeille"
        SetSecLangUpd       = "APPARENCE, LANGUE & MISES À JOUR"
        LblLanguage         = "Langue de l'interface :"
        LblTheme            = "Thème visuel :"
        ChkCheckUpdates     = "Vérifier automatiquement les mises à jour GitHub au démarrage"
        BtnCheckUpdateNow   = "Vérifier les mises à jour"
        LblCurrentVer       = "Version actuelle : v$($script:AppVersion)"
        SetSecAuto          = "AUTOMATISATION & CONFORT EN JEU"
        ChkLaunchWithGame   = "Ouvrir automatiquement ce Save Manager quand je lance le jeu (GOG / Steam)"
        ChkLaunchWithGameD  = "Installe une veille discrète au démarrage de Windows qui détecte TheyAreBillions.exe."
        ChkStartInTray      = "Démarrer réduit dans la zone de notification (System Tray) avec le jeu"
        ChkStartInTrayD     = "Évite que la fenêtre passe devant le jeu au lancement (clic droit sur l'icône zombie)."
        ChkAutoStartBackup  = "Démarrer automatiquement l'Auto-Backup à l'ouverture de l'outil"
        ChkAutoStartBackupD = "Active la protection des sauvegardes dès le lancement."
        ChkNotifyAuto       = "Afficher une notification Windows discrète à chaque Auto-Backup"
        ChkNotifyAutoD      = "Te confirme qu'une sauvegarde vient d'être mise à l'abri sans quitter le jeu."
        ChkCloseAfterGame   = "Fermer automatiquement l'outil après avoir quitté They Are Billions"
        ChkCloseAfterGameD  = "Ferme proprement le Save Manager 5 secondes après la fermeture du jeu."
        LblWatcherPrefix    = "Veille Windows : "
        WatcherActive       = "ACTIVE (l'outil s'ouvrira tout seul avec le jeu)"
        WatcherOff          = "Désactivée (ouverture manuelle uniquement)"
        SetSecBackup        = "RÉGLAGES DE L'AUTO-BACKUP"
        LblMinKB            = "Taille minimum d'une sauvegarde de mission (Ko) :"
        LblMinKBHint        = "(ignore les sauvegardes de défaite ~12 Ko)"
        LblMaxKeep          = "Nombre maximum d'Auto-Backups conservés :"
        LblMaxKeepHint      = "(rotation automatique des plus anciens)"
        SetSecPaths         = "DOSSIERS & EXÉCUTABLE DU JEU (GOG / STEAM)"
        LblGameExe          = "Exécutable du jeu (TheyAreBillions.exe) : "
        BtnAutoDetect       = "Auto-détecter"
        BtnBrowse           = "Parcourir..."
        LblSavesFolder      = "Dossier Saves de They Are Billions :"
        BtnSaveSettings     = "Enregistrer les réglages"
        BtnOpenAppDir       = "Ouvrir le dossier de l'outil"
        BtnResetSettings    = "Réinitialiser par défaut"
        TrayOpen            = "Ouvrir Save Manager"
        TrayBackup          = "Sauvegarder maintenant"
        TrayLaunch          = "Lancer They Are Billions"
        TrayKill            = "Arrêt d'urgence (Kill jeu)"
        TrayQuit            = "Quitter"
        SetSecHealthBar     = "BARRES DE VIE PERMANENTES (EN JEU)"
        ChkPermHealthBars   = "Garder les barres de vie (unités & bâtiments) affichées en permanence"
        LblHealthBarKey     = "Touche configurée en jeu :"
        HealthBarTipWhatB   = "Ce que ça permet : "
        HealthBarTipWhatT   = "Maintient automatiquement la touche des barres de vie dès que They Are Billions est au premier plan (même après un Alt+Tab ou en début de nouvelle partie), et la relâche instantanément dès que tu reviens sur Windows, Discord ou ton navigateur."
        HealthBarTipKeyB    = "Touche conseillée (à régler dans le jeu) : "
        HealthBarTipKeyT    = "Dans They Are Billions > Options > Contrôles > Afficher les barres de vie, assigne F12 (conseillé : n'écrit aucun caractère dans les noms de sauvegardes et ne perturbe aucun raccourci Windows) ou PavNum 1 en alternative sûre. Évite la touche Alt (risque de conflits Alt+Tab / Alt+F4)."
        TrayHealthOn        = "Barres de vie permanentes : ON"
        TrayHealthOff       = "Barres de vie permanentes : OFF"
        BtnRenameMap        = "Renommer la carte"
        RenameMapTitle      = "Renommer la carte personnalisée"
        RenameMapPrompt     = "Nouveau nom de la carte (sans extension) :"
        RenameMapExists     = "Une carte nommée '{0}' existe déjà. Choisis un autre nom."
        RenameMapDone       = "Carte renommée : '{0}' -> '{1}'"
        BtnShortcutDesktop  = "Raccourci Bureau"
        BtnShortcutStart    = "Raccourci Menu Démarrer"
        ShortcutCreated     = "Raccourci créé avec l'icône zombie :`r`n{0}"
        ShortcutFailed      = "Impossible de créer le raccourci : {0}"
        LogAutoBackupStart  = "Auto-Backup démarré."
        LogAutoBackupStop   = "Auto-Backup arrêté."
        LogGameLaunched     = "Jeu lancé : {0}"
        LogLaunchError      = "Erreur au lancement : {0}"
        LogKillNotRunning   = "Arrêt d'urgence : TheyAreBillions.exe n'est pas lancé."
        LogKillDone         = "[ARRÊT D'URGENCE] TheyAreBillions.exe arrêté !"
        BalloonKillTitle    = "Arrêt d'urgence"
        BalloonKillMsg      = "TheyAreBillions.exe arrêté avant d'écraser la sauvegarde."
        LogKillFail         = "Échec de l'arrêt d'urgence : {0}"
        LogGameAutoPath     = "Chemin du jeu détecté automatiquement : {0}"
        LogGameAutoClose    = "Jeu fermé — fermeture auto dans 5s..."
        LogSafetyCreated    = "Sauvegarde de secours créée : {0} ({1} fichiers)"
        LogSettingsSaved    = "Paramètres enregistrés (MinKB={0}, MaxKeep={1})."
        LogDetectedGame     = "Jeu détecté : {0}"
        LogMapDeleted       = "Carte personnalisée supprimée : {0}"
        LogLocalMapImport   = "Import local : {0} fichier(s) installé(s) dans CustomLevels."
        LogWsDownloading    = "SteamCMD : téléchargement de l'élément Workshop {0} (App 644930)..."
        LogWsImported       = "Carte Workshop importée : {0} -> {1}"
        MsgWsImported       = "Carte personnalisée importée : {0}`r`nEnregistrée sous : {1}"
        LogWsFailed         = "ID Workshop {0} non téléchargé (accès anonyme restreint ou ID invalide)."
        LogWsError          = "Erreur de téléchargement Workshop : {0}"
        LogSteamCmdDl       = "Téléchargement de SteamCMD..."
        LogSteamCmdDone     = "SteamCMD installé."
        LogSteamCmdFail     = "Échec du téléchargement de SteamCMD : {0}"
        MsgSelectSaveFirst  = "Sélectionne d'abord une sauvegarde dans le tableau."
        TitleSelection      = "Sélection"
        TitleConfirm        = "Confirmation"
        TitleNotFound       = "Introuvable"
        MsgNoBackupFound    = "Aucun _Backup trouvé pour '{0}'. Vérifie Auto-Backup & Historique ou la Corbeille."
        MsgConfirmUndo      = "Restaurer '{0}' depuis {0}_Backup ?"
        MsgConfirmPlanB     = "Appliquer le Plan B (Carte de campagne) pour '{0}' ?"
        MsgConfirmHistRest  = "Restaurer '{0}' ({1}) ?"
        MsgConfirmDelBak    = "Supprimer le backup '{0}' ?"
        MsgConfirmDelMap    = "Supprimer la carte personnalisée '{0}' ?"
        LogRepairDone       = "Paire {0}_Backup recréée."
        LogUndoDone         = "'{0}' restaurée depuis _Backup."
        LogPlanBDone        = "Plan B appliqué pour '{0}'."
        LogHistRestDone     = "'{0}' restaurée depuis l'historique."
        BalloonManualDone   = "Sauvegarde manuelle créée."
        BalloonTrayActive   = "Auto-Backup actif dans la zone de notification."
        LogHBState          = "Barres de vie permanentes : {0}"
        LogHBKeySet         = "Touche des barres de vie définie sur : {0}"
        LogHBTrayToggle     = "Barres de vie permanentes basculées depuis le Tray : {0}"
        LogAutoBakOk        = "Auto-Backup OK : {0} ({1} Ko)"
        LogUpdDownloading   = "Téléchargement de la v{0}..."
        LogUpdFailed        = "Échec de la mise à jour : {0}"
        MsgUpdNoMain        = "TAB_SaveManager.ps1 introuvable dans l'archive téléchargée."
        UpdateChecking      = "Vérification des mises à jour sur GitHub..."
        UpdateUpToDate      = "Vous êtes à jour (v$($script:AppVersion))."
        UpdateAvailTitle    = "Mise à jour disponible"
        UpdateAvailMsg      = "Une nouvelle version (v{0}) est disponible sur GitHub !`r`nVersion actuelle : v{1}`r`n`r`nVoulez-vous la télécharger et l'installer automatiquement ?`r`n(Votre config.json et votre dossier _Backups_TAB seront conservés.)"
        UpdateErr           = "Impossible de vérifier les mises à jour : {0}"
    }
}

function T {
    param([string]$Key)
    $lang = if ($script:Config -and $script:Config.Language -eq "FR") { "FR" } else { "EN" }
    if ($script:Strings[$lang].ContainsKey($Key)) { return $script:Strings[$lang][$Key] }
    return $Key
}

# --- Folder & Game Detection ---
function Get-InitialSavesDirectory {
    $current = $script:RootDir
    $parent  = Split-Path -Path $current -Parent
    $default = Join-Path ([Environment]::GetFolderPath('MyDocuments')) "My Games\They Are Billions\Saves"
    if (Get-ChildItem -LiteralPath $current -Filter "*.zxsav" -ErrorAction SilentlyContinue) { return $current }
    elseif ($parent -and (Get-ChildItem -LiteralPath $parent -Filter "*.zxsav" -ErrorAction SilentlyContinue)) { return $parent }
    elseif (Test-Path -LiteralPath $default) { return $default }
    else { return $current }
}

function Get-CustomLevelsDir {
    $parent = Split-Path -Path $script:SavesDir -Parent
    if ($parent -and (Test-Path -LiteralPath $parent)) {
        return (Join-Path $parent "CustomLevels")
    }
    return (Join-Path ([Environment]::GetFolderPath('MyDocuments')) "My Games\They Are Billions\CustomLevels")
}

function Find-GameExe {
    try {
        $running = Get-Process -Name "TheyAreBillions" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($running -and $running.Path -and (Test-Path -LiteralPath $running.Path)) { return $running.Path }
    } catch { }

    $gogRegPaths = @("HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games\*", "HKLM:\SOFTWARE\GOG.com\Games\*")
    foreach ($regPath in $gogRegPaths) {
        try {
            $keys = Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue
            foreach ($k in $keys) {
                if ($k.gameName -like "*They Are Billions*") {
                    if ($k.exe -and (Test-Path -LiteralPath $k.exe)) { return $k.exe }
                    if ($k.path) {
                        $cand = Join-Path $k.path "TheyAreBillions.exe"
                        if (Test-Path -LiteralPath $cand) { return $cand }
                    }
                }
            }
        } catch { }
    }

    $drives = @("C:", "D:", "E:", "F:", "G:")
    $relPaths = @(
        "GOG Games\They Are Billions\TheyAreBillions.exe",
        "Program Files (x86)\GOG Galaxy\Games\They Are Billions\TheyAreBillions.exe",
        "Program Files\GOG Galaxy\Games\They Are Billions\TheyAreBillions.exe",
        "Games\They Are Billions\TheyAreBillions.exe",
        "Jeux\They Are Billions\TheyAreBillions.exe",
        "Program Files (x86)\Steam\steamapps\common\They Are Billions\TheyAreBillions.exe",
        "SteamLibrary\steamapps\common\They Are Billions\TheyAreBillions.exe"
    )
    foreach ($d in $drives) {
        if (Test-Path -LiteralPath "$d\") {
            foreach ($rp in $relPaths) {
                $full = Join-Path "$d\" $rp
                if (Test-Path -LiteralPath $full) { return $full }
            }
        }
    }
    return ""
}

function Get-GameEditionLabel {
    param([string]$ExePath)
    $isFr = ($script:Config.Language -eq "FR")
    if (-not $ExePath -or -not (Test-Path -LiteralPath $ExePath)) { return $(if ($isFr) { "Non détecté" } else { "Not detected" }) }
    $dir = Split-Path -Path $ExePath -Parent
    if ((Test-Path -LiteralPath (Join-Path $dir "goggame-*.info")) -or ($ExePath -like "*GOG*")) {
        return $(if ($isFr) { "Version GOG détectée" } else { "GOG Version detected" })
    } elseif ($ExePath -like "*Steam*") {
        return $(if ($isFr) { "Version Steam détectée" } else { "Steam Version detected" })
    } else {
        return $(if ($isFr) { "Exécutable local détecté" } else { "Local executable detected" })
    }
}

# --- Persistent Config (config.json) ---
$script:ConfigPath     = Join-Path $script:RootDir "config.json"
$script:StartupVbsPath = Join-Path ([Environment]::GetFolderPath('Startup')) "TAB_SaveManager_AutoWatcher.vbs"
$script:WatcherScript  = Join-Path $script:AppDir "TAB_GameWatcher.ps1"

$script:Config = [PSCustomObject]@{
    Language           = "EN"
    Theme              = "Steampunk"
    CheckUpdates       = $true
    SavesDir           = Get-InitialSavesDirectory
    GameExePath        = ""
    MinKB              = 25
    MaxKeep            = 15
    AutoStartBackup    = $true
    LaunchWithGame     = $false
    CloseAfterGame     = $false
    StartInTray         = $true
    NotifyOnAutoBackup  = $true
    PermanentHealthBars = $false
    HealthBarKey        = "F12"
}

function Load-Config {
    if (Test-Path -LiteralPath $script:ConfigPath) {
        try {
            $loaded = Get-Content -LiteralPath $script:ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($loaded.Language -in "EN", "FR")          { $script:Config.Language = $loaded.Language }
            if ($loaded.Theme -in "Dark", "Steampunk")    { $script:Config.Theme    = $loaded.Theme }
            if ($null -ne $loaded.CheckUpdates)           { $script:Config.CheckUpdates = [bool]$loaded.CheckUpdates }
            if ($loaded.SavesDir -and (Test-Path -LiteralPath $loaded.SavesDir)) { $script:Config.SavesDir = $loaded.SavesDir }
            if ($loaded.GameExePath -and (Test-Path -LiteralPath $loaded.GameExePath)) { $script:Config.GameExePath = $loaded.GameExePath }
            if ($loaded.MinKB)   { $script:Config.MinKB   = [int]$loaded.MinKB }
            if ($loaded.MaxKeep) { $script:Config.MaxKeep = [int]$loaded.MaxKeep }
            if ($null -ne $loaded.AutoStartBackup)    { $script:Config.AutoStartBackup    = [bool]$loaded.AutoStartBackup }
            if ($null -ne $loaded.LaunchWithGame)     { $script:Config.LaunchWithGame     = [bool]$loaded.LaunchWithGame }
            if ($null -ne $loaded.CloseAfterGame)     { $script:Config.CloseAfterGame     = [bool]$loaded.CloseAfterGame }
            if ($null -ne $loaded.StartInTray)         { $script:Config.StartInTray         = [bool]$loaded.StartInTray }
            if ($null -ne $loaded.NotifyOnAutoBackup)  { $script:Config.NotifyOnAutoBackup  = [bool]$loaded.NotifyOnAutoBackup }
            if ($null -ne $loaded.PermanentHealthBars) { $script:Config.PermanentHealthBars = [bool]$loaded.PermanentHealthBars }
            if ($loaded.HealthBarKey -and $script:HealthBarKeyMap.ContainsKey($loaded.HealthBarKey)) { $script:Config.HealthBarKey = $loaded.HealthBarKey }
        } catch { }
    }
    if (-not $script:Config.GameExePath) { $script:Config.GameExePath = Find-GameExe }
    $script:Config.LaunchWithGame = (Test-Path -LiteralPath $script:StartupVbsPath)
}

function Save-Config {
    try { $script:Config | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $script:ConfigPath -Encoding UTF8 } catch { }
}

Load-Config

$script:SavesDir        = $script:Config.SavesDir
$script:BackupDir       = Join-Path $script:RootDir "_Backups_TAB"
$script:GameExePath     = $script:Config.GameExePath
$script:LastWrites      = @{}
$script:Watching        = $false
$script:GameWasRunning  = $false
$script:GameClosedSince = $null
$script:CurrentPage     = "Saves"
$script:HistoryCount    = 0
$script:MapsCount       = 0
$script:BinCount        = 0
$script:PendingUpdate   = $null

# --- Windows Startup Watcher ---
function Set-LaunchWithGame {
    param([bool]$Enable)
    if ($Enable) {
        $vbs = "Set shell = CreateObject(`"WScript.Shell`")`r`n" +
               "shell.Run `"powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"`"$($script:WatcherScript)`"`"`", 0, False`r`n"
        Set-Content -LiteralPath $script:StartupVbsPath -Value $vbs -Encoding ASCII

        $oldProcs = Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction SilentlyContinue |
                    Where-Object { $_.CommandLine -like "*TAB_GameWatcher.ps1*" }
        foreach ($p in $oldProcs) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }

        if (Test-Path -LiteralPath $script:WatcherScript) {
            Start-Process -FilePath "wscript.exe" -ArgumentList "`"$($script:StartupVbsPath)`"" -WindowStyle Hidden
        }
        $script:Config.LaunchWithGame = $true
        Save-Config
    } else {
        if (Test-Path -LiteralPath $script:StartupVbsPath) { Remove-Item -LiteralPath $script:StartupVbsPath -Force -ErrorAction SilentlyContinue }
        $procs = Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction SilentlyContinue |
                 Where-Object { $_.CommandLine -like "*TAB_GameWatcher.ps1*" }
        foreach ($p in $procs) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
        $script:Config.LaunchWithGame = $false
        Save-Config
    }
}

# --- ZIP Integrity Check (TAB encrypted ZIP compatible) ---
function Test-TabArchive {
    param([string]$FilePath)
    $result = [PSCustomObject]@{ Valid = $false; Entries = @(); ErrorMsg = "" }
    if (-not (Test-Path -LiteralPath $FilePath)) { $result.ErrorMsg = "Missing"; return $result }

    try {
        $fs = [System.IO.File]::OpenRead($FilePath)
        $sig = New-Object byte[] 4
        $read = $fs.Read($sig, 0, 4)
        $fs.Close()
        if ($read -lt 4 -or $sig[0] -ne 0x50 -or $sig[1] -ne 0x4B) { $result.ErrorMsg = "Invalid ZIP header"; return $result }
    } catch { $result.ErrorMsg = $_.Exception.Message; return $result }

    $zip = $null
    try {
        $zip = [System.IO.Compression.ZipFile]::OpenRead($FilePath)
        $entryNames = @()
        foreach ($entry in $zip.Entries) { $entryNames += $entry.Name }
        $result.Entries = $entryNames
        if ($entryNames.Count -gt 0) { $result.Valid = $true } else { $result.ErrorMsg = "Empty archive" }
    } catch { $result.Valid = $false; $result.ErrorMsg = $_.Exception.Message }
    finally { if ($zip) { $zip.Dispose() } }
    return $result
}

function Get-ProfileNameFromFile {
    param([string]$FileName)
    $base = [System.IO.Path]::GetFileNameWithoutExtension($FileName)
    $base = $base -replace '_Backup$', ''
    $base = $base -replace '~$', ''
    return $base
}

# --- Note Dialog ---
function Show-NoteDialog {
    param([string]$CurrentNote = "", [string]$TitleText = "Backup Note")
    $promptLbl = if ($script:Config.Language -eq "FR") { "Étiquette / Note (ex : Jour 48 - Avant vague 4) :" } else { "Label / Note (e.g. Day 48 - Before Wave 4):" }
    $cancelLbl = if ($script:Config.Language -eq "FR") { "Annuler" } else { "Cancel" }
    $okLbl     = if ($script:Config.Language -eq "FR") { "Enregistrer" } else { "Save" }

    [xml]$dlgXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="$TitleText" Height="185" Width="440"
        WindowStartupLocation="CenterOwner" ResizeMode="NoResize"
        Background="#141821" Foreground="#E6EDF3" FontFamily="Segoe UI">
    <StackPanel Margin="18">
        <TextBlock Text="$promptLbl" FontSize="12.5" Foreground="#B8C4D8" Margin="0,0,0,8"/>
        <TextBox x:Name="TxtNoteInput" Padding="8,7" Background="#0F1117" Foreground="#FFFFFF" BorderBrush="#30363D" FontSize="13"/>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
            <Button x:Name="BtnCancel" Content="$cancelLbl" Width="85" Height="32" Background="#212636" Foreground="#FFFFFF" BorderThickness="0" Margin="0,0,8,0" Cursor="Hand"/>
            <Button x:Name="BtnOk" Content="$okLbl" Width="105" Height="32" Background="#238636" Foreground="#FFFFFF" FontWeight="SemiBold" BorderThickness="0" Cursor="Hand"/>
        </StackPanel>
    </StackPanel>
</Window>
"@
    $r = New-Object System.Xml.XmlNodeReader $dlgXaml
    $dlg = [Windows.Markup.XamlReader]::Load($r)
    $dlg.Owner = $window
    $tb = $dlg.FindName("TxtNoteInput")
    $tb.Text = $CurrentNote; $tb.SelectAll(); $tb.Focus()

    $script:DialogResultText = $null
    $dlg.FindName("BtnOk").Add_Click({ $script:DialogResultText = $tb.Text.Trim(); $dlg.DialogResult = $true; $dlg.Close() })
    $dlg.FindName("BtnCancel").Add_Click({ $dlg.DialogResult = $false; $dlg.Close() })

    if ($dlg.ShowDialog() -eq $true) { return $script:DialogResultText }
    return $null
}


function Show-TextPromptDialog {
    param([string]$CurrentValue = "", [string]$TitleText = "Rename", [string]$PromptText = "New value:")
    $cancelLbl = if ($script:Config.Language -eq "FR") { "Annuler" } else { "Cancel" }
    $okLbl     = if ($script:Config.Language -eq "FR") { "Valider" } else { "OK" }
    $safeTitle  = [System.Security.SecurityElement]::Escape($TitleText)
    $safePrompt = [System.Security.SecurityElement]::Escape($PromptText)

    [xml]$dlgXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="$safeTitle" Height="185" Width="440"
        WindowStartupLocation="CenterOwner" ResizeMode="NoResize"
        Background="#141821" Foreground="#E6EDF3" FontFamily="Segoe UI">
    <StackPanel Margin="18">
        <TextBlock Text="$safePrompt" FontSize="12.5" Foreground="#B8C4D8" Margin="0,0,0,8"/>
        <TextBox x:Name="TxtPromptInput" Padding="8,7" Background="#0F1117" Foreground="#FFFFFF" BorderBrush="#30363D" FontSize="13"/>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
            <Button x:Name="BtnCancel" Content="$cancelLbl" Width="85" Height="32" Background="#212636" Foreground="#FFFFFF" BorderThickness="0" Margin="0,0,8,0" Cursor="Hand"/>
            <Button x:Name="BtnOk" Content="$okLbl" Width="105" Height="32" Background="#238636" Foreground="#FFFFFF" FontWeight="SemiBold" BorderThickness="0" Cursor="Hand"/>
        </StackPanel>
    </StackPanel>
</Window>
"@
    $r = New-Object System.Xml.XmlNodeReader $dlgXaml
    $dlg = [Windows.Markup.XamlReader]::Load($r)
    $dlg.Owner = $window
    $tb = $dlg.FindName("TxtPromptInput")
    $tb.Text = $CurrentValue; $tb.SelectAll(); $tb.Focus()

    $script:PromptResultText = $null
    $dlg.FindName("BtnOk").Add_Click({ $script:PromptResultText = $tb.Text.Trim(); $dlg.DialogResult = $true; $dlg.Close() })
    $dlg.FindName("BtnCancel").Add_Click({ $dlg.DialogResult = $false; $dlg.Close() })

    if ($dlg.ShowDialog() -eq $true) { return $script:PromptResultText }
    return $null
}

function New-AppShortcut {
    param([ValidateSet("Desktop","StartMenu")][string]$TargetLocation)
    try {
        $launcherVbs = Join-Path $script:RootDir "Start_TAB_SaveManager.vbs"
        if (-not (Test-Path -LiteralPath $launcherVbs)) {
            $launcherVbs = Join-Path $script:RootDir "Lancer_TAB_SaveManager.vbs"
        }
        $folder = if ($TargetLocation -eq "Desktop") {
            [Environment]::GetFolderPath('Desktop')
        } else {
            Join-Path ([Environment]::GetFolderPath('Programs')) "They Are Billions Save Manager"
        }
        if (-not (Test-Path -LiteralPath $folder)) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }

        $lnkPath = Join-Path $folder "They Are Billions Save Manager.lnk"
        $wsh = New-Object -ComObject WScript.Shell
        $sc = $wsh.CreateShortcut($lnkPath)
        $sc.TargetPath = "$env:SystemRoot\System32\wscript.exe"
        $sc.Arguments = "`"$launcherVbs`""
        $sc.WorkingDirectory = $script:RootDir
        $sc.Description = "They Are Billions — Save Manager"
        if (Test-Path -LiteralPath $script:IconPath) {
            $sc.IconLocation = "$($script:IconPath),0"
        }
        $sc.Save()

        $msg = (T "ShortcutCreated") -f $lnkPath
        Write-Log $msg.Replace("`r`n", " ")
        [System.Windows.MessageBox]::Show($msg, "Shortcut", "OK", "Information") | Out-Null
    }
    catch {
        $err = (T "ShortcutFailed") -f $_.Exception.Message
        Write-DebugLog -Context "New-AppShortcut" -Details ($_.Exception.ToString())
        Write-Log $err
        [System.Windows.MessageBox]::Show($err, "Error", "OK", "Warning") | Out-Null
    }
}

# ==============================================================================
# GITHUB AUTO-UPDATER (WITH BADGE + WATCHER RESTART)
# ==============================================================================
function Check-GitHubUpdate {
    param([switch]$Silent)

    $apiUrl = "https://api.github.com/repos/$($script:GitHubRepo)/releases/latest"
    if (-not $Silent) { Write-Log (T "UpdateChecking") }

    try {
        $headers = @{ "User-Agent" = "TAB-SaveManager/$($script:AppVersion)" }
        $release = Invoke-RestMethod -Uri $apiUrl -Headers $headers -TimeoutSec 8 -ErrorAction Stop

        $tagRaw    = [string]$release.tag_name
        $latestStr = $tagRaw -replace '^[vV]', ''
        $vLatest   = [version]$latestStr
        $vCurrent  = [version]$script:AppVersion

        if ($vLatest -gt $vCurrent) {
            $zipAsset = $release.assets | Where-Object { $_.name -like "*.zip" } | Select-Object -First 1
            $dlUrl = if ($zipAsset) { $zipAsset.browser_download_url } else { $release.zipball_url }

            $script:PendingUpdate = [PSCustomObject]@{ Version = $latestStr; Url = $dlUrl }
            $BtnUpdateBadge.Content    = (T "BadgeUpdateFmt") -f $latestStr
            $BtnUpdateBadge.Visibility = "Visible"

            Write-Log "GitHub: v$latestStr available (current: v$($script:AppVersion))."
            $msg = (T "UpdateAvailMsg") -f $latestStr, $script:AppVersion
            $ans = [System.Windows.MessageBox]::Show($msg, (T "UpdateAvailTitle"), "YesNo", "Information")
            if ($ans -eq "Yes" -and $dlUrl) {
                Invoke-ApplyUpdate -DownloadUrl $dlUrl -NewVersion $latestStr
            }
        } else {
            $BtnUpdateBadge.Visibility = "Collapsed"
            if (-not $Silent) {
                Write-Log (T "UpdateUpToDate")
                [System.Windows.MessageBox]::Show((T "UpdateUpToDate"), "GitHub", "OK", "Information") | Out-Null
            }
        }
    }
    catch {
        if (-not $Silent) {
            $errMsg = (T "UpdateErr") -f $_.Exception.Message
            Write-Log $errMsg
            [System.Windows.MessageBox]::Show($errMsg, "GitHub", "OK", "Warning") | Out-Null
        }
    }
}

function Invoke-ApplyUpdate {
    param([string]$DownloadUrl, [string]$NewVersion)

    try {
        $tempDir  = Join-Path ([System.IO.Path]::GetTempPath()) "TAB_SaveManager_Update_$NewVersion"
        if (Test-Path -LiteralPath $tempDir) { Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue }
        New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

        $zipPath = Join-Path $tempDir "update.zip"
        $extDir  = Join-Path $tempDir "extracted"
        Write-Log ((T "LogUpdDownloading") -f $NewVersion)
        Invoke-WebRequest -Uri $DownloadUrl -OutFile $zipPath -Headers @{ "User-Agent" = "TAB-SaveManager" } -UseBasicParsing -ErrorAction Stop

        [System.IO.Compression.ZipFile]::ExtractToDirectory($zipPath, $extDir)
        $mainFile = Get-ChildItem -LiteralPath $extDir -Filter "TAB_SaveManager.ps1" -Recurse -File | Select-Object -First 1
        if (-not $mainFile) {
            [System.Windows.MessageBox]::Show((T "MsgUpdNoMain"), "Update Error", "OK", "Error") | Out-Null
            return
        }

        $mainParent = Split-Path -Path $mainFile.FullName -Parent
        $srcRoot = if ((Split-Path -Path $mainParent -Leaf) -ieq "app") {
            Split-Path -Path $mainParent -Parent
        } else {
            $mainParent
        }

        $updaterPs1   = Join-Path $tempDir "apply_update.ps1"
        $destRoot     = $script:RootDir
        $startupVbs   = $script:StartupVbsPath
        $restartWatch = if ($script:Config.LaunchWithGame -and (Test-Path -LiteralPath $startupVbs)) { "`$true" } else { "`$false" }

        $updaterCode = @"
Start-Sleep -Seconds 2
`$wProcs = Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction SilentlyContinue |
           Where-Object { `$_.CommandLine -like "*TAB_GameWatcher.ps1*" }
foreach (`$p in `$wProcs) { Stop-Process -Id `$p.ProcessId -Force -ErrorAction SilentlyContinue }

`$srcRoot    = '$($srcRoot.Replace("'", "''"))'
`$destRoot   = '$($destRoot.Replace("'", "''"))'
`$startupVbs = '$($startupVbs.Replace("'", "''"))'
`$tempDir    = '$($tempDir.Replace("'", "''"))'
`$destApp    = Join-Path `$destRoot "app"
`$destAst    = Join-Path `$destRoot "assets"

if (Test-Path -LiteralPath (Join-Path `$srcRoot "app")) {
    New-Item -ItemType Directory -Path `$destApp -Force | Out-Null
    Copy-Item -Path (Join-Path `$srcRoot "app\*") -Destination `$destApp -Recurse -Force -ErrorAction SilentlyContinue
}
if (Test-Path -LiteralPath (Join-Path `$srcRoot "assets")) {
    New-Item -ItemType Directory -Path `$destAst -Force | Out-Null
    Copy-Item -Path (Join-Path `$srcRoot "assets\*") -Destination `$destAst -Recurse -Force -ErrorAction SilentlyContinue
}

`$rootFiles = @("Start_TAB_SaveManager.vbs", "Lancer_TAB_SaveManager.vbs", "README.md", "LICENSE", ".gitignore")
foreach (`$rf in `$rootFiles) {
    `$s = Join-Path `$srcRoot `$rf
    if (Test-Path -LiteralPath `$s) {
        Copy-Item -LiteralPath `$s -Destination (Join-Path `$destRoot `$rf) -Force -ErrorAction SilentlyContinue
    }
}

if ($restartWatch -and (Test-Path -LiteralPath `$startupVbs)) {
    try {
        `$watcherPath = Join-Path `$destApp "TAB_GameWatcher.ps1"
        if (Test-Path -LiteralPath `$watcherPath) {
            `$q = [char]34
            `$nl = [Environment]::NewLine
            `$vbs = "Set shell = CreateObject(" + `$q + "WScript.Shell" + `$q + ")" + `$nl +
                   "shell.Run " + `$q + "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " + `$q + `$q + `$watcherPath + `$q + `$q + `$q + ", 0, False" + `$nl
            Set-Content -LiteralPath `$startupVbs -Value `$vbs -Encoding ASCII
        }
        Start-Process -FilePath "wscript.exe" -ArgumentList ('"' + `$startupVbs + '"') -WindowStyle Hidden -ErrorAction SilentlyContinue
    } catch { }
}

`$launcher = Join-Path `$destRoot "Start_TAB_SaveManager.vbs"
if (-not (Test-Path -LiteralPath `$launcher)) { `$launcher = Join-Path `$destRoot "Lancer_TAB_SaveManager.vbs" }
if (Test-Path -LiteralPath `$launcher) {
    Start-Process -FilePath "wscript.exe" -ArgumentList ('"' + `$launcher + '"') -WindowStyle Hidden
}
Start-Sleep -Seconds 2
Remove-Item -LiteralPath `$tempDir -Recurse -Force -ErrorAction SilentlyContinue
"@
        Set-Content -LiteralPath $updaterPs1 -Value $updaterCode -Encoding UTF8
        Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$updaterPs1`"" -WindowStyle Hidden

        $script:ForceExit = $true
        $window.Close()
    }
    catch {
        $errMsg = (T "LogUpdFailed") -f $_.Exception.Message
        Write-DebugLog -Context "Invoke-ApplyUpdate" -Details ($_.Exception.ToString())
        Write-Log $errMsg
        [System.Windows.MessageBox]::Show($errMsg, "Error", "OK", "Error") | Out-Null
    }
}

# ==============================================================================
# XAML LOAD
# ==============================================================================
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="They Are Billions — Save Manager"
        Height="800" Width="1200" MinHeight="690" MinWidth="1050"
        WindowStartupLocation="CenterScreen"
        Background="{DynamicResource BgMainBrush}" Foreground="{DynamicResource TextPrimaryBrush}" FontFamily="Segoe UI">

    <Window.Resources>
        <SolidColorBrush x:Key="BgMainBrush" Color="#0F1117"/>
        <SolidColorBrush x:Key="BgSidebarBrush" Color="#141821"/>
        <SolidColorBrush x:Key="BgPanelBrush" Color="#161B26"/>
        <SolidColorBrush x:Key="BgGuideBrush" Color="#161D2B"/>
        <SolidColorBrush x:Key="BgRowAltBrush" Color="#1A202E"/>
        <SolidColorBrush x:Key="BgHeaderBrush" Color="#1F2636"/>
        <SolidColorBrush x:Key="BorderMainBrush" Color="#232A3A"/>
        <SolidColorBrush x:Key="BorderGuideBrush" Color="#26344F"/>
        <SolidColorBrush x:Key="TextPrimaryBrush" Color="#E6EDF3"/>
        <SolidColorBrush x:Key="TextTitleBrush" Color="#FFFFFF"/>
        <SolidColorBrush x:Key="TextMutedBrush" Color="#9EA7B8"/>
        <SolidColorBrush x:Key="BtnDefaultBrush" Color="#212636"/>
        <FontFamily x:Key="TitleFontFamily">Segoe UI</FontFamily>

        <Style x:Key="NavBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="{DynamicResource TextMutedBrush}"/>
            <Setter Property="FontSize" Value="13.5"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Height" Value="42"/>
            <Setter Property="HorizontalContentAlignment" Value="Left"/>
            <Setter Property="Padding" Value="16,0,12,0"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8" Margin="8,3">
                            <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" Margin="{TemplateBinding Padding}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="{DynamicResource BgHeaderBrush}"/>
                                <Setter Property="Foreground" Value="{DynamicResource TextTitleBrush}"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="ActionBtn" TargetType="Button">
            <Setter Property="Background" Value="{DynamicResource BtnDefaultBrush}"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="13,8"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="7" Padding="{TemplateBinding Padding}">
                            <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Opacity" Value="0.88"/></Trigger>
                            <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Opacity" Value="0.75"/></Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="CardBtn" TargetType="Button">
            <Setter Property="Background" Value="{DynamicResource BgPanelBrush}"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="BorderBrush" Value="{DynamicResource BorderMainBrush}"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="12,9"/>
            <Setter Property="HorizontalContentAlignment" Value="Left"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8" Padding="{TemplateBinding Padding}">
                            <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Opacity" Value="0.90"/></Trigger>
                            <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Opacity" Value="0.78"/></Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="DataGrid">
            <Setter Property="Background" Value="{DynamicResource BgPanelBrush}"/>
            <Setter Property="Foreground" Value="{DynamicResource TextPrimaryBrush}"/>
            <Setter Property="BorderBrush" Value="{DynamicResource BorderMainBrush}"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="RowBackground" Value="{DynamicResource BgPanelBrush}"/>
            <Setter Property="AlternatingRowBackground" Value="{DynamicResource BgRowAltBrush}"/>
            <Setter Property="GridLinesVisibility" Value="Horizontal"/>
            <Setter Property="HorizontalGridLinesBrush" Value="{DynamicResource BorderMainBrush}"/>
            <Setter Property="HeadersVisibility" Value="Column"/>
            <Setter Property="RowHeight" Value="34"/>
            <Setter Property="CanUserAddRows" Value="False"/>
            <Setter Property="CanUserDeleteRows" Value="False"/>
            <Setter Property="SelectionMode" Value="Single"/>
            <Setter Property="AutoGenerateColumns" Value="False"/>
        </Style>

        <Style TargetType="DataGridColumnHeader">
            <Setter Property="Background" Value="{DynamicResource BgHeaderBrush}"/>
            <Setter Property="Foreground" Value="{DynamicResource TextMutedBrush}"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="Padding" Value="10,8"/>
            <Setter Property="BorderBrush" Value="{DynamicResource BorderMainBrush}"/>
            <Setter Property="BorderThickness" Value="0,0,1,1"/>
        </Style>

        <Style TargetType="DataGridCell">
            <Setter Property="Padding" Value="10,0"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="DataGridCell">
                        <Border Padding="{TemplateBinding Padding}" Background="{TemplateBinding Background}">
                            <ContentPresenter VerticalAlignment="Center"/>
                        </Border>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
            <Style.Triggers>
                <Trigger Property="IsSelected" Value="True">
                    <Setter Property="Background" Value="#243B6B"/>
                    <Setter Property="Foreground" Value="#FFFFFF"/>
                </Trigger>
            </Style.Triggers>
        </Style>
    </Window.Resources>

    <Grid>
        <Grid.ColumnDefinitions>
            <ColumnDefinition Width="250"/>
            <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>

        <!-- ==================== SIDEBAR ==================== -->
        <Border Grid.Column="0" Background="{DynamicResource BgSidebarBrush}" BorderBrush="{DynamicResource BorderMainBrush}" BorderThickness="0,0,1,0">
            <DockPanel LastChildFill="True">
                <StackPanel DockPanel.Dock="Top" Margin="16,18,16,14">
                    <TextBlock Text="THEY ARE BILLIONS" FontFamily="{DynamicResource TitleFontFamily}" FontSize="15.5" FontWeight="Bold" Foreground="{DynamicResource TextTitleBrush}"/>
                    <TextBlock x:Name="TxtSubtitle" Text="Save Manager" FontSize="11.5" Foreground="{DynamicResource TextMutedBrush}" Margin="0,2,0,0"/>
                </StackPanel>

                <StackPanel DockPanel.Dock="Bottom" Margin="12">
                    <Button x:Name="BtnKillGame" Content="Emergency Kill (Game)" Style="{StaticResource ActionBtn}" Background="#A82424" Margin="0,0,0,10" Padding="10,9"/>

                    <Border Padding="11" Background="{DynamicResource BgRowAltBrush}" CornerRadius="8" BorderBrush="{DynamicResource BorderMainBrush}" BorderThickness="1" Margin="0,0,0,8">
                        <StackPanel>
                            <TextBlock x:Name="LblAutoBackupSide" Text="IN-GAME AUTO-BACKUP" FontSize="10" FontWeight="Bold" Foreground="{DynamicResource TextMutedBrush}"/>
                            <TextBlock x:Name="TxtSidebarWatch" Text="Stopped" FontSize="12" FontWeight="SemiBold" Foreground="#8B949E" Margin="0,3,0,0"/>
                        </StackPanel>
                    </Border>
                    <Border Padding="11" Background="{DynamicResource BgRowAltBrush}" CornerRadius="8" BorderBrush="{DynamicResource BorderMainBrush}" BorderThickness="1">
                        <StackPanel>
                            <TextBlock x:Name="LblGameStatusSide" Text="GAME STATUS (LIVE)" FontSize="10" FontWeight="Bold" Foreground="{DynamicResource TextMutedBrush}"/>
                            <TextBlock x:Name="TxtGameStatus" Text="..." FontSize="12" FontWeight="SemiBold" Foreground="#56D364" Margin="0,3,0,0" TextWrapping="Wrap"/>
                        </StackPanel>
                    </Border>
                </StackPanel>

                <StackPanel Margin="0,4,0,0">
                    <Button x:Name="NavSaves" Content="  My Saves" Style="{StaticResource NavBtn}" Background="#1F3A68" Foreground="#FFFFFF"/>
                    <Button x:Name="NavHistory" Content="  Auto-Backup &amp; History (0)" Style="{StaticResource NavBtn}"/>
                    <Button x:Name="NavMaps" Content="  Custom Maps (0)" Style="{StaticResource NavBtn}"/>
                    <Button x:Name="NavBin" Content="  Recycle Bin (0)" Style="{StaticResource NavBtn}"/>
                    <Separator Background="{DynamicResource BorderMainBrush}" Margin="14,10"/>
                    <Button x:Name="NavSettings" Content="  Settings" Style="{StaticResource NavBtn}"/>
                </StackPanel>
            </DockPanel>
        </Border>

        <!-- ==================== MAIN CONTENT ==================== -->
        <Grid x:Name="MainContentGrid" Grid.Column="1" Background="{DynamicResource BgMainBrush}">
            <Grid.RowDefinitions>
                <RowDefinition Height="64"/>
                <RowDefinition Height="*"/>
                <RowDefinition Height="112"/>
            </Grid.RowDefinitions>

            <!-- Top Bar -->
            <Border Grid.Row="0" Background="{DynamicResource BgSidebarBrush}" BorderBrush="{DynamicResource BorderMainBrush}" BorderThickness="0,0,0,1" Padding="18,0">
                <DockPanel VerticalAlignment="Center">
                    <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
                        <Button x:Name="BtnUpdateBadge" Content="Update Available!" Style="{StaticResource ActionBtn}" Background="#D29922" Margin="0,0,8,0" Visibility="Collapsed"/>
                        <Button x:Name="BtnLaunchGame" Content="Launch Game" Style="{StaticResource ActionBtn}" Background="#238636" Margin="0,0,8,0"/>
                        <Button x:Name="BtnHideToTray" Content="Minimize (Tray)" Style="{StaticResource ActionBtn}" Margin="0,0,8,0"/>
                        <Button x:Name="BtnOpenDir" Content="Open Saves" Style="{StaticResource ActionBtn}" Margin="0,0,8,0"/>
                        <Button x:Name="BtnRefresh" Content="Refresh" Style="{StaticResource ActionBtn}" Background="#2F81F7"/>
                    </StackPanel>
                    <StackPanel VerticalAlignment="Center">
                        <TextBlock x:Name="TxtPageTitle" Text="My Saves" FontFamily="{DynamicResource TitleFontFamily}" FontSize="16.5" FontWeight="Bold" Foreground="{DynamicResource TextTitleBrush}"/>
                        <TextBlock x:Name="TxtSavesPath" Text="..." FontSize="11.5" Foreground="{DynamicResource TextMutedBrush}" TextTrimming="CharacterEllipsis"/>
                    </StackPanel>
                </DockPanel>
            </Border>

            <!-- ========== PAGE 1 : SAVES ========== -->
            <Grid x:Name="PageSaves" Grid.Row="1" Margin="18,14,18,10" Visibility="Visible">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <Border Grid.Row="0" Background="{DynamicResource BgGuideBrush}" BorderBrush="{DynamicResource BorderGuideBrush}" BorderThickness="1" CornerRadius="8" Padding="12,9" Margin="0,0,0,10">
                    <TextBlock TextWrapping="Wrap" FontSize="12" Foreground="{DynamicResource TextPrimaryBrush}">
                        <Run x:Name="RunSavesGuideBold" FontWeight="Bold" Foreground="#E3B341" Text="Just lost a mission? "/>
                        <Run x:Name="RunSavesGuideText" Text="..."/>
                    </TextBlock>
                </Border>

                <DataGrid x:Name="DgSaves" Grid.Row="1" IsReadOnly="True">
                    <DataGrid.Columns>
                        <DataGridTextColumn x:Name="ColSavesFile" Header="File" Binding="{Binding Name}" Width="210"/>
                        <DataGridTextColumn x:Name="ColSavesSize" Header="Size" Binding="{Binding SizeText}" Width="80"/>
                        <DataGridTextColumn x:Name="ColSavesDate" Header="Modified" Binding="{Binding DateText}" Width="125"/>
                        <DataGridTextColumn x:Name="ColSavesCheck" Header=".zxcheck Pair" Binding="{Binding CheckText}" Width="110"/>
                        <DataGridTextColumn x:Name="ColSavesZip" Header="ZIP Archive" Binding="{Binding ZipText}" Width="130"/>
                        <DataGridTextColumn x:Name="ColSavesDiag" Header="Status" Binding="{Binding DiagText}" Width="*">
                            <DataGridTextColumn.ElementStyle>
                                <Style TargetType="TextBlock">
                                    <Setter Property="Foreground" Value="{Binding StatusColor}"/>
                                    <Setter Property="FontWeight" Value="SemiBold"/>
                                </Style>
                            </DataGridTextColumn.ElementStyle>
                        </DataGridTextColumn>
                    </DataGrid.Columns>
                </DataGrid>

                <UniformGrid Grid.Row="2" Columns="4" Margin="0,12,0,0">
                    <Button x:Name="BtnRestoreBackup" Style="{StaticResource CardBtn}" Background="#3D2B10" BorderBrush="#B07419" Margin="0,0,8,0">
                        <StackPanel>
                            <TextBlock x:Name="TxtCardUndoTitle" Text="Undo Defeat" FontFamily="{DynamicResource TitleFontFamily}" FontSize="13" FontWeight="Bold" Foreground="#F2B84B"/>
                            <TextBlock x:Name="TxtCardUndoDesc" Text="..." FontSize="11" Foreground="#D2C5B0" TextWrapping="Wrap" Margin="0,3,0,0"/>
                        </StackPanel>
                    </Button>

                    <Button x:Name="BtnManualBackup" Style="{StaticResource CardBtn}" Background="#132E1C" BorderBrush="#238636" Margin="0,0,8,0">
                        <StackPanel>
                            <TextBlock x:Name="TxtCardManualTitle" Text="Backup Now" FontFamily="{DynamicResource TitleFontFamily}" FontSize="13" FontWeight="Bold" Foreground="#56D364"/>
                            <TextBlock x:Name="TxtCardManualDesc" Text="..." FontSize="11" Foreground="#B9D9C2" TextWrapping="Wrap" Margin="0,3,0,0"/>
                        </StackPanel>
                    </Button>

                    <Button x:Name="BtnSyncBackup" Style="{StaticResource CardBtn}" Background="#13243D" BorderBrush="#1F6FEB" Margin="0,0,8,0">
                        <StackPanel>
                            <TextBlock x:Name="TxtCardRepairTitle" Text="Repair Loading" FontFamily="{DynamicResource TitleFontFamily}" FontSize="13" FontWeight="Bold" Foreground="#58A6FF"/>
                            <TextBlock x:Name="TxtCardRepairDesc" Text="..." FontSize="11" Foreground="#B8CCE8" TextWrapping="Wrap" Margin="0,3,0,0"/>
                        </StackPanel>
                    </Button>

                    <Button x:Name="BtnRestoreCamp" Style="{StaticResource CardBtn}" Background="#24173D" BorderBrush="#6E40C9">
                        <StackPanel>
                            <TextBlock x:Name="TxtCardPlanBTitle" Text="Plan B: Campaign Map" FontFamily="{DynamicResource TitleFontFamily}" FontSize="13" FontWeight="Bold" Foreground="#D2A8FF"/>
                            <TextBlock x:Name="TxtCardPlanBDesc" Text="..." FontSize="11" Foreground="#CFC0E6" TextWrapping="Wrap" Margin="0,3,0,0"/>
                        </StackPanel>
                    </Button>
                </UniformGrid>
            </Grid>

            <!-- ========== PAGE 2 : AUTO-BACKUP & HISTORY ========== -->
            <Grid x:Name="PageHistory" Grid.Row="1" Margin="18,14,18,10" Visibility="Collapsed">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <Border Grid.Row="0" Background="{DynamicResource BgGuideBrush}" BorderBrush="{DynamicResource BorderGuideBrush}" BorderThickness="1" CornerRadius="8" Padding="14" Margin="0,0,0,12">
                    <Grid>
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <StackPanel Grid.Column="0" Margin="0,0,16,0" VerticalAlignment="Center">
                            <TextBlock x:Name="TxtHistHeaderTitle" Text="Automatic backup while playing" FontFamily="{DynamicResource TitleFontFamily}" FontSize="14" FontWeight="Bold" Foreground="{DynamicResource TextTitleBrush}"/>
                            <TextBlock x:Name="TxtHistHeaderDesc" TextWrapping="Wrap" FontSize="12" Foreground="{DynamicResource TextPrimaryBrush}" Margin="0,4,0,4" Text="..."/>
                            <TextBlock x:Name="TxtHistorySummary" Text="..." FontSize="11.5" Foreground="{DynamicResource TextMutedBrush}"/>
                        </StackPanel>
                        <StackPanel Grid.Column="1" VerticalAlignment="Center">
                            <Button x:Name="BtnToggleWatch" Content="Start Auto-Backup" Style="{StaticResource ActionBtn}" Background="#238636" Padding="18,11" Width="215"/>
                            <TextBlock x:Name="TxtWatchState" Text="..." HorizontalAlignment="Center" Margin="0,5,0,0" FontSize="11.5" FontWeight="Bold" Foreground="{DynamicResource TextMutedBrush}"/>
                        </StackPanel>
                    </Grid>
                </Border>

                <DataGrid x:Name="DgHistory" Grid.Row="1" IsReadOnly="True">
                    <DataGrid.Columns>
                        <DataGridTextColumn x:Name="ColHistDate" Header="Date &amp; Time" Binding="{Binding DateText}" Width="135"/>
                        <DataGridTextColumn x:Name="ColHistType" Header="Type" Binding="{Binding TypeText}" Width="105">
                            <DataGridTextColumn.ElementStyle>
                                <Style TargetType="TextBlock">
                                    <Setter Property="Foreground" Value="{Binding TypeColor}"/>
                                    <Setter Property="FontWeight" Value="SemiBold"/>
                                </Style>
                            </DataGridTextColumn.ElementStyle>
                        </DataGridTextColumn>
                        <DataGridTextColumn x:Name="ColHistFile" Header="Save (.zxsav)" Binding="{Binding FileName}" Width="190"/>
                        <DataGridTextColumn x:Name="ColHistSize" Header="Size" Binding="{Binding SizeText}" Width="75"/>
                        <DataGridTextColumn x:Name="ColHistNote" Header="Note / Label" Binding="{Binding NoteText}" Width="*">
                            <DataGridTextColumn.ElementStyle>
                                <Style TargetType="TextBlock">
                                    <Setter Property="Foreground" Value="#F2CC60"/>
                                </Style>
                            </DataGridTextColumn.ElementStyle>
                        </DataGridTextColumn>
                    </DataGrid.Columns>
                </DataGrid>

                <DockPanel Grid.Row="2" Margin="0,12,0,0">
                    <Button x:Name="BtnOpenBackups" DockPanel.Dock="Right" Content="Open _Backups_TAB" Style="{StaticResource ActionBtn}"/>
                    <StackPanel Orientation="Horizontal">
                        <Button x:Name="BtnRestoreHistory" Content="Restore (1-Click)" Style="{StaticResource ActionBtn}" Background="#238636" Padding="16,10" Margin="0,0,8,0"/>
                        <Button x:Name="BtnEditNote" Content="Add / Edit Note" Style="{StaticResource ActionBtn}" Background="#1F6FEB" Padding="14,10" Margin="0,0,8,0"/>
                        <Button x:Name="BtnDeleteBackup" Content="Delete" Style="{StaticResource ActionBtn}" Background="#8B2626" Padding="14,10" Margin="0,0,8,0"/>
                        <Button x:Name="BtnRefreshHistory" Content="Refresh" Style="{StaticResource ActionBtn}" Padding="14,10"/>
                    </StackPanel>
                </DockPanel>
            </Grid>

            <!-- ========== PAGE 3 : CUSTOM MAPS (WORKSHOP & LOCAL) ========== -->
            <Grid x:Name="PageMaps" Grid.Row="1" Margin="18,14,18,10" Visibility="Collapsed">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <Border Grid.Row="0" Background="{DynamicResource BgGuideBrush}" BorderBrush="{DynamicResource BorderGuideBrush}" BorderThickness="1" CornerRadius="8" Padding="14" Margin="0,0,0,12">
                    <StackPanel>
                        <DockPanel Margin="0,0,0,6">
                            <Button x:Name="BtnOpenWorkshop" DockPanel.Dock="Right" Content="Browse Steam Workshop" Style="{StaticResource ActionBtn}" Background="#1F6FEB" Padding="12,5"/>
                            <TextBlock x:Name="TxtMapsHeaderTitle" Text="Import Custom Maps (Steam Workshop &amp; Local)" FontFamily="{DynamicResource TitleFontFamily}" FontSize="14" FontWeight="Bold" Foreground="{DynamicResource TextTitleBrush}" VerticalAlignment="Center"/>
                        </DockPanel>
                        <TextBlock x:Name="TxtMapsHeaderDesc" TextWrapping="Wrap" FontSize="12" Foreground="{DynamicResource TextMutedBrush}" Margin="0,0,0,10"
                                   Text="Paste a Steam Workshop URL or Map ID (downloads automatically via SteamCMD into CustomLevels), or import a local .zip / .zxsav map file."/>
                        <DockPanel>
                            <Button x:Name="BtnImportLocalMap" DockPanel.Dock="Right" Content="Import Local (.tablevel / .zip / .zxsav)" Style="{StaticResource ActionBtn}" Margin="8,0,0,0"/>
                            <Button x:Name="BtnDownloadWorkshop" DockPanel.Dock="Right" Content="Download from Workshop" Style="{StaticResource ActionBtn}" Background="#238636" Margin="8,0,0,0"/>
                            <TextBox x:Name="TxtWorkshopUrl" Padding="8,7" Background="#0F1117" Foreground="#FFFFFF" BorderBrush="#30363D" FontSize="12.5"
                                     ToolTip="https://steamcommunity.com/sharedfiles/filedetails/?id=1234567890"/>
                        </DockPanel>
                    </StackPanel>
                </Border>

                <DataGrid x:Name="DgMaps" Grid.Row="1" IsReadOnly="True">
                    <DataGrid.Columns>
                        <DataGridTextColumn x:Name="ColMapName" Header="Custom Map" Binding="{Binding Name}" Width="260"/>
                        <DataGridTextColumn x:Name="ColMapSize" Header="Size" Binding="{Binding SizeText}" Width="85"/>
                        <DataGridTextColumn x:Name="ColMapDate" Header="Modified" Binding="{Binding DateText}" Width="130"/>
                        <DataGridTextColumn x:Name="ColMapCheck" Header=".zxcheck" Binding="{Binding CheckText}" Width="110"/>
                        <DataGridTextColumn x:Name="ColMapPath" Header="Location" Binding="{Binding RelPath}" Width="*"/>
                    </DataGrid.Columns>
                </DataGrid>

                <DockPanel Grid.Row="2" Margin="0,12,0,0">
                    <Button x:Name="BtnOpenMapsDir" DockPanel.Dock="Right" Content="Open CustomLevels" Style="{StaticResource ActionBtn}"/>
                    <StackPanel Orientation="Horizontal">
                        <Button x:Name="BtnRenameMap" Content="Rename Map" Style="{StaticResource ActionBtn}" Background="#1F6FEB" Padding="14,10" Margin="0,0,8,0"/>
                        <Button x:Name="BtnDeleteMap" Content="Delete Selected Map" Style="{StaticResource ActionBtn}" Background="#8B2626" Padding="14,10" Margin="0,0,8,0"/>
                        <Button x:Name="BtnRefreshMaps" Content="Refresh" Style="{StaticResource ActionBtn}" Padding="14,10"/>
                    </StackPanel>
                </DockPanel>
            </Grid>

            <!-- ========== PAGE 4 : RECYCLE BIN ========== -->
            <Grid x:Name="PageBin" Grid.Row="1" Margin="18,14,18,10" Visibility="Collapsed">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <Border Grid.Row="0" Background="{DynamicResource BgGuideBrush}" BorderBrush="{DynamicResource BorderGuideBrush}" BorderThickness="1" CornerRadius="8" Padding="12,10" Margin="0,0,0,12">
                    <TextBlock TextWrapping="Wrap" FontSize="12" Foreground="{DynamicResource TextPrimaryBrush}">
                        <Run x:Name="RunBinGuideBold" FontWeight="Bold" Foreground="#D2A8FF" Text="Windows Recycle Bin Recovery: "/>
                        <Run x:Name="RunBinGuideText" Text="..."/>
                    </TextBlock>
                </Border>

                <DataGrid x:Name="DgBin" Grid.Row="1">
                    <DataGrid.Columns>
                        <DataGridCheckBoxColumn Header="OK" Binding="{Binding IsSelected, UpdateSourceTrigger=PropertyChanged}" Width="42"/>
                        <DataGridTextColumn x:Name="ColBinOrig" Header="Original Name" Binding="{Binding OriginalFileName}" Width="210" IsReadOnly="True"/>
                        <DataGridTextColumn x:Name="ColBinSize" Header="Size" Binding="{Binding SizeText}" Width="75" IsReadOnly="True"/>
                        <DataGridTextColumn x:Name="ColBinMod" Header="Modified" Binding="{Binding LastWriteTime}" Width="120" IsReadOnly="True"/>
                        <DataGridTextColumn x:Name="ColBinDel" Header="Deleted On" Binding="{Binding DeletedDate}" Width="125" IsReadOnly="True"/>
                        <DataGridTextColumn x:Name="ColBinZip" Header="ZIP Archive" Binding="{Binding ZipInfo}" Width="*" IsReadOnly="True"/>
                    </DataGrid.Columns>
                </DataGrid>

                <StackPanel Grid.Row="2" Orientation="Horizontal" Margin="0,12,0,0">
                    <Button x:Name="BtnRestoreBin" Content="Restore Checked to Saves" Style="{StaticResource ActionBtn}" Background="#238636" Padding="16,10" Margin="0,0,8,0"/>
                    <Button x:Name="BtnToggleAllBin" Content="Check / Uncheck All" Style="{StaticResource ActionBtn}" Margin="0,0,8,0"/>
                    <Button x:Name="BtnScanBin" Content="Rescan Recycle Bin" Style="{StaticResource ActionBtn}" Background="#1F6FEB"/>
                </StackPanel>
            </Grid>

            <!-- ========== PAGE 5 : SETTINGS ========== -->
            <ScrollViewer x:Name="PageSettings" Grid.Row="1" Margin="18,14,18,10" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
                <StackPanel>
                    <!-- Section 0 : Appearance, Language & Updates -->
                    <Border Background="{DynamicResource BgPanelBrush}" BorderBrush="{DynamicResource BorderMainBrush}" BorderThickness="1" CornerRadius="8" Padding="16" Margin="0,0,0,12">
                        <StackPanel>
                            <TextBlock x:Name="LblSetSecLangUpd" Text="APPEARANCE, LANGUAGE &amp; UPDATES" FontSize="11.5" FontWeight="Bold" Foreground="#F2CC60" Margin="0,0,0,12"/>
                            <StackPanel Orientation="Horizontal" Margin="0,0,0,10">
                                <TextBlock x:Name="LblLanguage" Text="Interface language:" VerticalAlignment="Center" Width="170" Foreground="{DynamicResource TextPrimaryBrush}" FontSize="12.5"/>
                                <ComboBox x:Name="CmbLanguage" Width="175" Padding="6,4" Margin="0,0,28,0">
                                    <ComboBoxItem Content="English (EN)" Tag="EN"/>
                                    <ComboBoxItem Content="Français (FR)" Tag="FR"/>
                                </ComboBox>
                                <TextBlock x:Name="LblTheme" Text="Visual theme:" VerticalAlignment="Center" Width="115" Foreground="{DynamicResource TextPrimaryBrush}" FontSize="12.5"/>
                                <ComboBox x:Name="CmbTheme" Width="220" Padding="6,4">
                                    <ComboBoxItem Content="Dark Modern" Tag="Dark"/>
                                    <ComboBoxItem Content="They Are Billions (Steampunk)" Tag="Steampunk"/>
                                </ComboBox>
                            </StackPanel>
                            <CheckBox x:Name="ChkCheckUpdates" Foreground="{DynamicResource TextPrimaryBrush}" FontSize="13" FontWeight="SemiBold" Margin="0,6,0,10" Cursor="Hand"
                                      Content="Automatically check for updates on GitHub at startup"/>
                            <StackPanel Orientation="Horizontal">
                                <Button x:Name="BtnCheckUpdateNow" Content="Check for Updates" Style="{StaticResource ActionBtn}" Background="#1F6FEB" Margin="0,0,14,0"/>
                                <TextBlock x:Name="TxtCurrentVer" Text="Current version: v1.3.1" VerticalAlignment="Center" Foreground="{DynamicResource TextMutedBrush}" FontSize="12"/>
                            </StackPanel>
                        </StackPanel>
                    </Border>

                    <!-- Section 1 : Automation -->
                    <Border Background="{DynamicResource BgPanelBrush}" BorderBrush="{DynamicResource BorderMainBrush}" BorderThickness="1" CornerRadius="8" Padding="16" Margin="0,0,0,12">
                        <StackPanel>
                            <TextBlock x:Name="LblSetSecAuto" Text="GAME AUTOMATION &amp; COMFORT" FontSize="11.5" FontWeight="Bold" Foreground="#58A6FF" Margin="0,0,0,12"/>

                            <CheckBox x:Name="ChkLaunchWithGame" Foreground="{DynamicResource TextPrimaryBrush}" FontSize="13" FontWeight="SemiBold" Margin="0,0,0,3" Cursor="Hand" Content="..."/>
                            <TextBlock x:Name="TxtChkLaunchWithGameD" Text="..." FontSize="11.5" Foreground="{DynamicResource TextMutedBrush}" Margin="24,0,0,10" TextWrapping="Wrap"/>

                            <CheckBox x:Name="ChkStartInTray" Foreground="{DynamicResource TextPrimaryBrush}" FontSize="13" FontWeight="SemiBold" Margin="0,0,0,3" Cursor="Hand" Content="..."/>
                            <TextBlock x:Name="TxtChkStartInTrayD" Text="..." FontSize="11.5" Foreground="{DynamicResource TextMutedBrush}" Margin="24,0,0,10" TextWrapping="Wrap"/>

                            <CheckBox x:Name="ChkAutoStartBackup" Foreground="{DynamicResource TextPrimaryBrush}" FontSize="13" FontWeight="SemiBold" Margin="0,0,0,3" Cursor="Hand" Content="..."/>
                            <TextBlock x:Name="TxtChkAutoStartBackupD" Text="..." FontSize="11.5" Foreground="{DynamicResource TextMutedBrush}" Margin="24,0,0,10" TextWrapping="Wrap"/>

                            <CheckBox x:Name="ChkNotifyOnAutoBackup" Foreground="{DynamicResource TextPrimaryBrush}" FontSize="13" FontWeight="SemiBold" Margin="0,0,0,3" Cursor="Hand" Content="..."/>
                            <TextBlock x:Name="TxtChkNotifyAutoD" Text="..." FontSize="11.5" Foreground="{DynamicResource TextMutedBrush}" Margin="24,0,0,10" TextWrapping="Wrap"/>

                            <CheckBox x:Name="ChkCloseAfterGame" Foreground="{DynamicResource TextPrimaryBrush}" FontSize="13" FontWeight="SemiBold" Margin="0,0,0,3" Cursor="Hand" Content="..."/>
                            <TextBlock x:Name="TxtChkCloseAfterGameD" Text="..." FontSize="11.5" Foreground="{DynamicResource TextMutedBrush}" Margin="24,0,0,12" TextWrapping="Wrap"/>

                            <Border Background="{DynamicResource BgSidebarBrush}" BorderBrush="{DynamicResource BorderMainBrush}" BorderThickness="1" CornerRadius="6" Padding="10">
                                <StackPanel Orientation="Horizontal">
                                    <TextBlock x:Name="LblWatcherPrefix" Text="Windows Watcher: " FontSize="12" Foreground="{DynamicResource TextMutedBrush}"/>
                                    <TextBlock x:Name="TxtWatcherStatus" Text="..." FontSize="12" FontWeight="Bold" Foreground="#56D364"/>
                                </StackPanel>
                            </Border>
                        </StackPanel>
                    </Border>

                    <!-- Section 1b : Permanent Health Bars -->
                    <Border Background="{DynamicResource BgPanelBrush}" BorderBrush="{DynamicResource BorderMainBrush}" BorderThickness="1" CornerRadius="8" Padding="16" Margin="0,0,0,12">
                        <StackPanel>
                            <TextBlock x:Name="LblSetSecHealthBar" Text="PERMANENT HEALTH BARS (IN-GAME)" FontSize="11.5" FontWeight="Bold" Foreground="#F0A830" Margin="0,0,0,12"/>

                            <CheckBox x:Name="ChkPermHealthBars" Foreground="{DynamicResource TextPrimaryBrush}" FontSize="13" FontWeight="SemiBold" Margin="0,0,0,10" Cursor="Hand"
                                      Content="Keep Unit &amp; Building Health Bars permanently visible in-game"/>

                            <StackPanel Orientation="Horizontal" Margin="24,0,0,12">
                                <TextBlock x:Name="LblHealthBarKey" Text="Key bound in-game:" VerticalAlignment="Center" Width="165" Foreground="{DynamicResource TextPrimaryBrush}" FontSize="12.5"/>
                                <ComboBox x:Name="CmbHealthBarKey" Width="210" Padding="6,4">
                                    <ComboBoxItem Content="F12 (Recommended)" Tag="F12"/>
                                    <ComboBoxItem Content="F11" Tag="F11"/>
                                    <ComboBoxItem Content="NumPad 1 (PavNum 1)" Tag="NumPad1"/>
                                    <ComboBoxItem Content="NumPad 0 (PavNum 0)" Tag="NumPad0"/>
                                    <ComboBoxItem Content="Scroll Lock" Tag="ScrollLock"/>
                                    <ComboBoxItem Content="Right Ctrl" Tag="RightCtrl"/>
                                </ComboBox>
                            </StackPanel>

                            <Border Background="{DynamicResource BgGuideBrush}" BorderBrush="#B07419" BorderThickness="1" CornerRadius="6" Padding="12,10">
                                <StackPanel>
                                    <TextBlock TextWrapping="Wrap" FontSize="11.5" Foreground="{DynamicResource TextPrimaryBrush}" Margin="0,0,0,6">
                                        <Run x:Name="RunHBTipWhatB" FontWeight="Bold" Foreground="#58A6FF" Text="What this does: "/>
                                        <Run x:Name="RunHBTipWhatT" Text="..."/>
                                    </TextBlock>
                                    <TextBlock TextWrapping="Wrap" FontSize="11.5" Foreground="{DynamicResource TextPrimaryBrush}">
                                        <Run x:Name="RunHBTipKeyB" FontWeight="Bold" Foreground="#F2B84B" Text="Recommended in-game setup: "/>
                                        <Run x:Name="RunHBTipKeyT" Text="..."/>
                                    </TextBlock>
                                </StackPanel>
                            </Border>
                        </StackPanel>
                    </Border>

                    <!-- Section 2 : Auto-Backup Settings -->
                    <Border Background="{DynamicResource BgPanelBrush}" BorderBrush="{DynamicResource BorderMainBrush}" BorderThickness="1" CornerRadius="8" Padding="16" Margin="0,0,0,12">
                        <StackPanel>
                            <TextBlock x:Name="LblSetSecBackup" Text="AUTO-BACKUP SETTINGS" FontSize="11.5" FontWeight="Bold" Foreground="#56D364" Margin="0,0,0,12"/>
                            <StackPanel Orientation="Horizontal" Margin="0,0,0,10">
                                <TextBlock x:Name="LblMinKB" Text="Minimum mission save size (KB):" VerticalAlignment="Center" Width="310" Foreground="{DynamicResource TextPrimaryBrush}" FontSize="12.5"/>
                                <TextBox x:Name="TxtMinKB" Text="25" Width="70" Padding="6,4" Background="#0F1117" Foreground="#FFFFFF" BorderBrush="#30363D"/>
                                <TextBlock x:Name="LblMinKBHint" Text="..." VerticalAlignment="Center" Margin="10,0,0,0" Foreground="{DynamicResource TextMutedBrush}" FontSize="11.5"/>
                            </StackPanel>
                            <StackPanel Orientation="Horizontal">
                                <TextBlock x:Name="LblMaxKeep" Text="Maximum Auto-Backups to keep:" VerticalAlignment="Center" Width="310" Foreground="{DynamicResource TextPrimaryBrush}" FontSize="12.5"/>
                                <TextBox x:Name="TxtMaxKeep" Text="15" Width="70" Padding="6,4" Background="#0F1117" Foreground="#FFFFFF" BorderBrush="#30363D"/>
                                <TextBlock x:Name="LblMaxKeepHint" Text="..." VerticalAlignment="Center" Margin="10,0,0,0" Foreground="{DynamicResource TextMutedBrush}" FontSize="11.5"/>
                            </StackPanel>
                        </StackPanel>
                    </Border>

                    <!-- Section 3 : Paths -->
                    <Border Background="{DynamicResource BgPanelBrush}" BorderBrush="{DynamicResource BorderMainBrush}" BorderThickness="1" CornerRadius="8" Padding="16" Margin="0,0,0,12">
                        <StackPanel>
                            <TextBlock x:Name="LblSetSecPaths" Text="FOLDERS &amp; GAME EXECUTABLE" FontSize="11.5" FontWeight="Bold" Foreground="#D2A8FF" Margin="0,0,0,12"/>

                            <StackPanel Orientation="Horizontal" Margin="0,0,0,4">
                                <TextBlock x:Name="LblGameExe" Text="Game executable: " FontSize="12" Foreground="{DynamicResource TextMutedBrush}"/>
                                <TextBlock x:Name="TxtGameEdition" Text="" FontSize="12" FontWeight="SemiBold" Foreground="#56D364"/>
                            </StackPanel>
                            <DockPanel Margin="0,0,0,12">
                                <Button x:Name="BtnAutoDetectGame" DockPanel.Dock="Right" Content="Auto-Detect" Style="{StaticResource ActionBtn}" Background="#1F6FEB" Margin="6,0,0,0"/>
                                <Button x:Name="BtnBrowseGame" DockPanel.Dock="Right" Content="Browse..." Style="{StaticResource ActionBtn}" Margin="8,0,0,0"/>
                                <TextBox x:Name="TxtGameExePath" IsReadOnly="True" Padding="8,6" Background="#0F1117" Foreground="#E6EDF3" BorderBrush="#30363D"/>
                            </DockPanel>

                            <TextBlock x:Name="LblSavesFolder" Text="Saves folder:" FontSize="12" Foreground="{DynamicResource TextMutedBrush}" Margin="0,0,0,4"/>
                            <DockPanel>
                                <Button x:Name="BtnChangeDir" DockPanel.Dock="Right" Content="Browse..." Style="{StaticResource ActionBtn}" Margin="8,0,0,0"/>
                                <TextBox x:Name="TxtSettingsSavesDir" IsReadOnly="True" Padding="8,6" Background="#0F1117" Foreground="#E6EDF3" BorderBrush="#30363D"/>
                            </DockPanel>
                        </StackPanel>
                    </Border>

                    <DockPanel Margin="0,0,0,8">
                        <Button x:Name="BtnResetSettings" DockPanel.Dock="Right" Content="Reset Defaults" Style="{StaticResource ActionBtn}" Background="#3D1F24"/>
                        <StackPanel Orientation="Horizontal">
                            <Button x:Name="BtnSaveSettings" Content="Save Settings" Style="{StaticResource ActionBtn}" Background="#238636" Padding="18,9" Margin="0,0,8,0"/>
                            <Button x:Name="BtnShortcutDesktop" Content="Desktop Shortcut" Style="{StaticResource ActionBtn}" Background="#1F6FEB" Padding="13,9" Margin="0,0,8,0"/>
                            <Button x:Name="BtnShortcutStart" Content="Start Menu Shortcut" Style="{StaticResource ActionBtn}" Background="#1F6FEB" Padding="13,9" Margin="0,0,8,0"/>
                            <Button x:Name="BtnOpenAppDir" Content="Open Tool Folder" Style="{StaticResource ActionBtn}" Padding="13,9"/>
                        </StackPanel>
                    </DockPanel>
                </StackPanel>
            </ScrollViewer>

            <!-- ========== ACTIVITY LOG ========== -->
            <Border Grid.Row="2" Background="{DynamicResource BgSidebarBrush}" BorderBrush="{DynamicResource BorderMainBrush}" BorderThickness="0,1,0,0" Padding="16,6,16,10">
                <DockPanel>
                    <TextBlock x:Name="LblLogTitle" DockPanel.Dock="Top" Text="Activity Log" FontSize="11" FontWeight="Bold" Foreground="{DynamicResource TextMutedBrush}" Margin="0,0,0,4"/>
                    <TextBox x:Name="TxtLog" IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                             Background="#0F1117" Foreground="#C9D1D9" BorderBrush="{DynamicResource BorderMainBrush}" BorderThickness="1"
                             FontFamily="Consolas" FontSize="11.5" Padding="8,5"/>
                </DockPanel>
            </Border>
        </Grid>
    </Grid>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

# Bind controls
$MainContentGrid        = $window.FindName("MainContentGrid")
$TxtSubtitle            = $window.FindName("TxtSubtitle")
$NavSaves               = $window.FindName("NavSaves")
$NavHistory             = $window.FindName("NavHistory")
$NavMaps                = $window.FindName("NavMaps")
$NavBin                 = $window.FindName("NavBin")
$NavSettings            = $window.FindName("NavSettings")
$PageSaves              = $window.FindName("PageSaves")
$PageHistory            = $window.FindName("PageHistory")
$PageMaps               = $window.FindName("PageMaps")
$PageBin                = $window.FindName("PageBin")
$PageSettings           = $window.FindName("PageSettings")
$TxtPageTitle           = $window.FindName("TxtPageTitle")
$TxtSavesPath           = $window.FindName("TxtSavesPath")
$LblAutoBackupSide      = $window.FindName("LblAutoBackupSide")
$LblGameStatusSide      = $window.FindName("LblGameStatusSide")
$TxtGameStatus          = $window.FindName("TxtGameStatus")
$TxtSidebarWatch        = $window.FindName("TxtSidebarWatch")
$LblLogTitle            = $window.FindName("LblLogTitle")
$TxtLog                 = $window.FindName("TxtLog")

$BtnUpdateBadge         = $window.FindName("BtnUpdateBadge")
$BtnLaunchGame          = $window.FindName("BtnLaunchGame")
$BtnHideToTray          = $window.FindName("BtnHideToTray")
$BtnOpenDir             = $window.FindName("BtnOpenDir")
$BtnRefresh             = $window.FindName("BtnRefresh")
$BtnKillGame            = $window.FindName("BtnKillGame")

$RunSavesGuideBold      = $window.FindName("RunSavesGuideBold")
$RunSavesGuideText      = $window.FindName("RunSavesGuideText")
$DgSaves                = $window.FindName("DgSaves")
$ColSavesFile           = $window.FindName("ColSavesFile")
$ColSavesSize           = $window.FindName("ColSavesSize")
$ColSavesDate           = $window.FindName("ColSavesDate")
$ColSavesCheck          = $window.FindName("ColSavesCheck")
$ColSavesZip            = $window.FindName("ColSavesZip")
$ColSavesDiag           = $window.FindName("ColSavesDiag")
$BtnManualBackup        = $window.FindName("BtnManualBackup")
$BtnSyncBackup          = $window.FindName("BtnSyncBackup")
$BtnRestoreBackup       = $window.FindName("BtnRestoreBackup")
$BtnRestoreCamp         = $window.FindName("BtnRestoreCamp")
$TxtCardUndoTitle       = $window.FindName("TxtCardUndoTitle")
$TxtCardUndoDesc        = $window.FindName("TxtCardUndoDesc")
$TxtCardManualTitle     = $window.FindName("TxtCardManualTitle")
$TxtCardManualDesc      = $window.FindName("TxtCardManualDesc")
$TxtCardRepairTitle     = $window.FindName("TxtCardRepairTitle")
$TxtCardRepairDesc      = $window.FindName("TxtCardRepairDesc")
$TxtCardPlanBTitle      = $window.FindName("TxtCardPlanBTitle")
$TxtCardPlanBDesc       = $window.FindName("TxtCardPlanBDesc")

$TxtHistHeaderTitle     = $window.FindName("TxtHistHeaderTitle")
$TxtHistHeaderDesc      = $window.FindName("TxtHistHeaderDesc")
$TxtHistorySummary      = $window.FindName("TxtHistorySummary")
$DgHistory              = $window.FindName("DgHistory")
$ColHistDate            = $window.FindName("ColHistDate")
$ColHistType            = $window.FindName("ColHistType")
$ColHistFile            = $window.FindName("ColHistFile")
$ColHistSize            = $window.FindName("ColHistSize")
$ColHistNote            = $window.FindName("ColHistNote")
$BtnToggleWatch         = $window.FindName("BtnToggleWatch")
$TxtWatchState          = $window.FindName("TxtWatchState")
$BtnRestoreHistory      = $window.FindName("BtnRestoreHistory")
$BtnEditNote            = $window.FindName("BtnEditNote")
$BtnDeleteBackup        = $window.FindName("BtnDeleteBackup")
$BtnRefreshHistory      = $window.FindName("BtnRefreshHistory")
$BtnOpenBackups         = $window.FindName("BtnOpenBackups")

$TxtMapsHeaderTitle     = $window.FindName("TxtMapsHeaderTitle")
$TxtMapsHeaderDesc      = $window.FindName("TxtMapsHeaderDesc")
$BtnOpenWorkshop        = $window.FindName("BtnOpenWorkshop")
$TxtWorkshopUrl         = $window.FindName("TxtWorkshopUrl")
$BtnDownloadWorkshop    = $window.FindName("BtnDownloadWorkshop")
$BtnImportLocalMap      = $window.FindName("BtnImportLocalMap")
$DgMaps                 = $window.FindName("DgMaps")
$ColMapName             = $window.FindName("ColMapName")
$ColMapSize             = $window.FindName("ColMapSize")
$ColMapDate             = $window.FindName("ColMapDate")
$ColMapCheck            = $window.FindName("ColMapCheck")
$ColMapPath             = $window.FindName("ColMapPath")
$BtnRenameMap           = $window.FindName("BtnRenameMap")
$BtnDeleteMap           = $window.FindName("BtnDeleteMap")
$BtnRefreshMaps         = $window.FindName("BtnRefreshMaps")
$BtnOpenMapsDir         = $window.FindName("BtnOpenMapsDir")

$RunBinGuideBold        = $window.FindName("RunBinGuideBold")
$RunBinGuideText        = $window.FindName("RunBinGuideText")
$DgBin                  = $window.FindName("DgBin")
$ColBinOrig             = $window.FindName("ColBinOrig")
$ColBinSize             = $window.FindName("ColBinSize")
$ColBinMod              = $window.FindName("ColBinMod")
$ColBinDel              = $window.FindName("ColBinDel")
$ColBinZip              = $window.FindName("ColBinZip")
$BtnScanBin             = $window.FindName("BtnScanBin")
$BtnToggleAllBin        = $window.FindName("BtnToggleAllBin")
$BtnRestoreBin          = $window.FindName("BtnRestoreBin")

# Settings controls
$LblSetSecLangUpd       = $window.FindName("LblSetSecLangUpd")
$LblLanguage            = $window.FindName("LblLanguage")
$CmbLanguage            = $window.FindName("CmbLanguage")
$LblTheme               = $window.FindName("LblTheme")
$CmbTheme               = $window.FindName("CmbTheme")
$ChkCheckUpdates        = $window.FindName("ChkCheckUpdates")
$BtnCheckUpdateNow      = $window.FindName("BtnCheckUpdateNow")
$TxtCurrentVer          = $window.FindName("TxtCurrentVer")
$LblSetSecAuto          = $window.FindName("LblSetSecAuto")
$ChkLaunchWithGame      = $window.FindName("ChkLaunchWithGame")
$TxtChkLaunchWithGameD  = $window.FindName("TxtChkLaunchWithGameD")
$ChkStartInTray         = $window.FindName("ChkStartInTray")
$TxtChkStartInTrayD     = $window.FindName("TxtChkStartInTrayD")
$ChkAutoStartBackup     = $window.FindName("ChkAutoStartBackup")
$TxtChkAutoStartBackupD = $window.FindName("TxtChkAutoStartBackupD")
$ChkNotifyOnAutoBackup  = $window.FindName("ChkNotifyOnAutoBackup")
$TxtChkNotifyAutoD      = $window.FindName("TxtChkNotifyAutoD")
$ChkCloseAfterGame      = $window.FindName("ChkCloseAfterGame")
$TxtChkCloseAfterGameD  = $window.FindName("TxtChkCloseAfterGameD")
$LblWatcherPrefix       = $window.FindName("LblWatcherPrefix")
$TxtWatcherStatus       = $window.FindName("TxtWatcherStatus")
$LblSetSecHealthBar     = $window.FindName("LblSetSecHealthBar")
$ChkPermHealthBars      = $window.FindName("ChkPermHealthBars")
$LblHealthBarKey        = $window.FindName("LblHealthBarKey")
$CmbHealthBarKey        = $window.FindName("CmbHealthBarKey")
$RunHBTipWhatB          = $window.FindName("RunHBTipWhatB")
$RunHBTipWhatT          = $window.FindName("RunHBTipWhatT")
$RunHBTipKeyB           = $window.FindName("RunHBTipKeyB")
$RunHBTipKeyT           = $window.FindName("RunHBTipKeyT")
$LblSetSecBackup        = $window.FindName("LblSetSecBackup")
$LblMinKB               = $window.FindName("LblMinKB")
$TxtMinKB               = $window.FindName("TxtMinKB")
$LblMinKBHint           = $window.FindName("LblMinKBHint")
$LblMaxKeep             = $window.FindName("LblMaxKeep")
$TxtMaxKeep             = $window.FindName("TxtMaxKeep")
$LblMaxKeepHint         = $window.FindName("LblMaxKeepHint")
$LblSetSecPaths         = $window.FindName("LblSetSecPaths")
$LblGameExe             = $window.FindName("LblGameExe")
$TxtGameEdition         = $window.FindName("TxtGameEdition")
$TxtGameExePath         = $window.FindName("TxtGameExePath")
$BtnBrowseGame          = $window.FindName("BtnBrowseGame")
$BtnAutoDetectGame      = $window.FindName("BtnAutoDetectGame")
$LblSavesFolder         = $window.FindName("LblSavesFolder")
$TxtSettingsSavesDir    = $window.FindName("TxtSettingsSavesDir")
$BtnChangeDir           = $window.FindName("BtnChangeDir")
$BtnSaveSettings        = $window.FindName("BtnSaveSettings")
$BtnResetSettings       = $window.FindName("BtnResetSettings")
$BtnShortcutDesktop     = $window.FindName("BtnShortcutDesktop")
$BtnShortcutStart       = $window.FindName("BtnShortcutStart")
$BtnOpenAppDir          = $window.FindName("BtnOpenAppDir")

# ==============================================================================
# THEME ENGINE (Dark Modern / They Are Billions Steampunk)
# ==============================================================================
function Set-BrushRes {
    param([string]$Key, [string]$Hex)
    $window.Resources[$Key] = [System.Windows.Media.BrushConverter]::new().ConvertFromString($Hex)
}

function Apply-Theme {
    param([string]$ThemeName)
    $bgPng = Join-Path $script:AssetsDir "tab_theme_bg.png"; if (-not (Test-Path -LiteralPath $bgPng)) { $bgPng = Join-Path $script:RootDir "tab_theme_bg.png" }

    if ($ThemeName -eq "Steampunk") {
        Set-BrushRes "BgMainBrush"      "#0B120E"
        Set-BrushRes "BgSidebarBrush"   "#101A14"
        Set-BrushRes "BgPanelBrush"     "#142119"
        Set-BrushRes "BgGuideBrush"     "#18261C"
        Set-BrushRes "BgRowAltBrush"    "#18271E"
        Set-BrushRes "BgHeaderBrush"    "#1E3024"
        Set-BrushRes "BorderMainBrush"  "#7A5D28"
        Set-BrushRes "BorderGuideBrush" "#B88E3E"
        Set-BrushRes "TextPrimaryBrush" "#EFE6D0"
        Set-BrushRes "TextTitleBrush"   "#E8C978"
        Set-BrushRes "TextMutedBrush"   "#A8A088"
        Set-BrushRes "BtnDefaultBrush"  "#292318"
        $window.Resources["TitleFontFamily"] = New-Object System.Windows.Media.FontFamily("Georgia")

        if (Test-Path -LiteralPath $bgPng) {
            try {
                $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
                $bmp.BeginInit()
                $bmp.UriSource = [Uri]::new($bgPng)
                $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
                $bmp.EndInit()
                $imgBrush = New-Object System.Windows.Media.ImageBrush($bmp)
                $imgBrush.Stretch = [System.Windows.Media.Stretch]::UniformToFill
                $MainContentGrid.Background = $imgBrush
            } catch {
                $MainContentGrid.Background = $window.Resources["BgMainBrush"]
            }
        }
    }
    else {
        Set-BrushRes "BgMainBrush"      "#0F1117"
        Set-BrushRes "BgSidebarBrush"   "#141821"
        Set-BrushRes "BgPanelBrush"     "#161B26"
        Set-BrushRes "BgGuideBrush"     "#161D2B"
        Set-BrushRes "BgRowAltBrush"    "#1A202E"
        Set-BrushRes "BgHeaderBrush"    "#1F2636"
        Set-BrushRes "BorderMainBrush"  "#232A3A"
        Set-BrushRes "BorderGuideBrush" "#26344F"
        Set-BrushRes "TextPrimaryBrush" "#E6EDF3"
        Set-BrushRes "TextTitleBrush"   "#FFFFFF"
        Set-BrushRes "TextMutedBrush"   "#9EA7B8"
        Set-BrushRes "BtnDefaultBrush"  "#212636"
        $window.Resources["TitleFontFamily"] = New-Object System.Windows.Media.FontFamily("Segoe UI")
        $MainContentGrid.Background = $window.Resources["BgMainBrush"]
    }
    Set-ActivePage $script:CurrentPage
}

# ==============================================================================
# SYSTEM TRAY & ZOMBIE ICON
# ==============================================================================
$script:IconPath = Join-Path $script:AssetsDir "tab_zombie.ico"; if (-not (Test-Path -LiteralPath $script:IconPath)) { $script:IconPath = Join-Path $script:RootDir "tab_zombie.ico" }
$script:WinIconSmall = $null
$script:WinIconBig   = $null
if (Test-Path -LiteralPath $script:IconPath) {
    try { $window.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create([Uri]::new($script:IconPath)) } catch { }
    $window.Add_SourceInitialized({
        try {
            $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($window)).Handle
            $script:WinIconSmall = New-Object System.Drawing.Icon($script:IconPath, 16, 16)
            $script:WinIconBig   = New-Object System.Drawing.Icon($script:IconPath, 48, 48)
            [void][TABShellHelper]::SendMessage($hwnd, 0x0080, [IntPtr]0, $script:WinIconSmall.Handle)
            [void][TABShellHelper]::SendMessage($hwnd, 0x0080, [IntPtr]1, $script:WinIconBig.Handle)
        } catch { }
    })
}

$notifyIcon = New-Object System.Windows.Forms.NotifyIcon
if (Test-Path -LiteralPath $script:IconPath) {
    try { $notifyIcon.Icon = New-Object System.Drawing.Icon($script:IconPath) }
    catch { $notifyIcon.Icon = [System.Drawing.SystemIcons]::Shield }
} else {
    $notifyIcon.Icon = [System.Drawing.SystemIcons]::Shield
}
$notifyIcon.Text = "They Are Billions — Save Manager"
$notifyIcon.Visible = $true

$trayMenu = New-Object System.Windows.Forms.ContextMenuStrip
$miShow   = $trayMenu.Items.Add("Open Save Manager")
$miBackup = $trayMenu.Items.Add("Backup Now")
$miLaunch     = $trayMenu.Items.Add("Launch They Are Billions")
$miHealthBars = $trayMenu.Items.Add("Permanent Health Bars: OFF")
[void]$trayMenu.Items.Add("-")
$miKill   = $trayMenu.Items.Add("Emergency Kill (Game)")
[void]$trayMenu.Items.Add("-")
$miQuit   = $trayMenu.Items.Add("Quit")
$notifyIcon.ContextMenuStrip = $trayMenu

function Show-MainWindow {
    if ($script:IsClosing -or $script:WindowClosed) { return }
    try {
        if (-not $window.IsVisible) { $window.Show() }
        if ($window.WindowState -eq "Minimized") { $window.WindowState = "Normal" }
        $window.Activate() | Out-Null
    } catch { }
}

function Hide-ToTray {
    if ($script:IsClosing -or $script:WindowClosed) { return }
    try {
        $window.Hide()
        $msg = if ($script:Config.Language -eq "FR") { "Réduit dans la zone de notification. Double-clic sur l'icône zombie pour rouvrir." } else { "Minimized to System Tray. Double-click the zombie icon to reopen." }
        $notifyIcon.ShowBalloonTip(2500, "TAB Save Manager", $msg, [System.Windows.Forms.ToolTipIcon]::Info)
    } catch { }
}

$script:ForceExit = $false
$script:IsClosing = $false
$script:WindowClosed = $false
$notifyIcon.Add_DoubleClick({ if (-not $script:IsClosing -and -not $script:WindowClosed) { Show-MainWindow } })
$miShow.Add_Click({ Show-MainWindow })
$miQuit.Add_Click({ $script:ForceExit = $true; $window.Close() })

# ==============================================================================
# APPLY LANGUAGE
# ==============================================================================
function Apply-Language {
    $window.Title               = T "AppTitle"
    $TxtSubtitle.Text           = T "Subtitle"
    $NavSaves.Content           = T "NavSaves"
    $NavHistory.Content         = "$(T 'NavHistory') ($($script:HistoryCount))"
    $NavMaps.Content            = "$(T 'NavMaps') ($($script:MapsCount))"
    $NavBin.Content             = "$(T 'NavBin') ($($script:BinCount))"
    $NavSettings.Content        = T "NavSettings"

    if ($script:PendingUpdate) {
        $BtnUpdateBadge.Content = (T "BadgeUpdateFmt") -f $script:PendingUpdate.Version
    }

    $BtnLaunchGame.Content      = T "BtnLaunchGame"
    $BtnHideToTray.Content      = T "BtnHideToTray"
    $BtnOpenDir.Content         = T "BtnOpenDir"
    $BtnRefresh.Content         = T "BtnRefresh"
    $BtnKillGame.Content        = T "BtnKillGame"
    $LblAutoBackupSide.Text     = T "LblAutoBackupSide"
    $LblGameStatusSide.Text     = T "LblGameStatusSide"
    $LblLogTitle.Text           = T "LogTitle"

    $RunSavesGuideBold.Text     = T "SavesGuideBold"
    $RunSavesGuideText.Text     = T "SavesGuideText1"
    $ColSavesFile.Header        = T "ColFile"
    $ColSavesSize.Header        = T "ColSize"
    $ColSavesDate.Header        = T "ColModified"
    $ColSavesCheck.Header       = T "ColCheck"
    $ColSavesZip.Header         = T "ColZip"
    $ColSavesDiag.Header        = T "ColDiag"

    $TxtCardUndoTitle.Text      = T "CardUndoTitle"
    $TxtCardUndoDesc.Text       = T "CardUndoDesc"
    $TxtCardManualTitle.Text    = T "CardManualTitle"
    $TxtCardManualDesc.Text     = T "CardManualDesc"
    $TxtCardRepairTitle.Text    = T "CardRepairTitle"
    $TxtCardRepairDesc.Text     = T "CardRepairDesc"
    $TxtCardPlanBTitle.Text     = T "CardPlanBTitle"
    $TxtCardPlanBDesc.Text      = T "CardPlanBDesc"

    $TxtHistHeaderTitle.Text    = T "HistHeaderTitle"
    $TxtHistHeaderDesc.Text     = T "HistHeaderDesc"
    $ColHistDate.Header         = T "ColDate"
    $ColHistType.Header         = T "ColType"
    $ColHistFile.Header         = T "ColSaveFile"
    $ColHistSize.Header         = T "ColSize"
    $ColHistNote.Header         = T "ColNote"
    $BtnRestoreHistory.Content  = T "BtnRestore1Click"
    $BtnEditNote.Content        = T "BtnEditNote"
    $BtnDeleteBackup.Content    = T "BtnDeleteBackup"
    $BtnRefreshHistory.Content  = T "BtnRefresh"
    $BtnOpenBackups.Content     = T "BtnOpenBackups"

    $TxtMapsHeaderTitle.Text    = T "MapsHeaderTitle"
    $TxtMapsHeaderDesc.Text     = T "MapsHeaderDesc"
    $BtnOpenWorkshop.Content    = T "BtnOpenWorkshop"
    $BtnDownloadWorkshop.Content = T "BtnDownloadWorkshop"
    $BtnImportLocalMap.Content  = T "BtnImportLocalMap"
    $ColMapName.Header          = T "ColMapName"
    $ColMapSize.Header          = T "ColSize"
    $ColMapDate.Header          = T "ColModified"
    $ColMapCheck.Header         = ".zxcheck"
    $ColMapPath.Header          = T "ColMapPath"
    $BtnRenameMap.Content       = T "BtnRenameMap"
    $BtnDeleteMap.Content       = T "BtnDeleteMap"
    $BtnRefreshMaps.Content     = T "BtnRefresh"
    $BtnOpenMapsDir.Content     = T "BtnOpenMapsDir"

    $RunBinGuideBold.Text       = T "BinGuideBold"
    $RunBinGuideText.Text       = T "BinGuideText"
    $ColBinOrig.Header          = T "ColOrigName"
    $ColBinSize.Header          = T "ColSize"
    $ColBinMod.Header           = T "ColModified"
    $ColBinDel.Header           = T "ColDeleted"
    $ColBinZip.Header           = T "ColZip"
    $BtnRestoreBin.Content      = T "BtnRestoreBin"
    $BtnToggleAllBin.Content    = T "BtnToggleAllBin"
    $BtnScanBin.Content         = T "BtnScanBin"

    $LblSetSecLangUpd.Text      = T "SetSecLangUpd"
    $LblLanguage.Text           = T "LblLanguage"
    $LblTheme.Text              = T "LblTheme"
    $ChkCheckUpdates.Content    = T "ChkCheckUpdates"
    $BtnCheckUpdateNow.Content  = T "BtnCheckUpdateNow"
    $TxtCurrentVer.Text         = T "LblCurrentVer"

    $LblSetSecAuto.Text            = T "SetSecAuto"
    $ChkLaunchWithGame.Content     = T "ChkLaunchWithGame"
    $TxtChkLaunchWithGameD.Text    = T "ChkLaunchWithGameD"
    $ChkStartInTray.Content        = T "ChkStartInTray"
    $TxtChkStartInTrayD.Text       = T "ChkStartInTrayD"
    $ChkAutoStartBackup.Content    = T "ChkAutoStartBackup"
    $TxtChkAutoStartBackupD.Text   = T "ChkAutoStartBackupD"
    $ChkNotifyOnAutoBackup.Content = T "ChkNotifyAuto"
    $TxtChkNotifyAutoD.Text        = T "ChkNotifyAutoD"
    $ChkCloseAfterGame.Content     = T "ChkCloseAfterGame"
    $TxtChkCloseAfterGameD.Text    = T "ChkCloseAfterGameD"
    $LblWatcherPrefix.Text         = T "LblWatcherPrefix"

    $LblSetSecBackup.Text       = T "SetSecBackup"
    $LblMinKB.Text              = T "LblMinKB"
    $LblMinKBHint.Text          = T "LblMinKBHint"
    $LblMaxKeep.Text            = T "LblMaxKeep"
    $LblMaxKeepHint.Text        = T "LblMaxKeepHint"
    $LblSetSecPaths.Text        = T "SetSecPaths"
    $LblGameExe.Text            = T "LblGameExe"
    $BtnAutoDetectGame.Content  = T "BtnAutoDetect"
    $BtnBrowseGame.Content      = T "BtnBrowse"
    $LblSavesFolder.Text        = T "LblSavesFolder"
    $BtnChangeDir.Content       = T "BtnBrowse"
    $BtnSaveSettings.Content    = T "BtnSaveSettings"
    $BtnShortcutDesktop.Content = T "BtnShortcutDesktop"
    $BtnShortcutStart.Content   = T "BtnShortcutStart"
    $BtnOpenAppDir.Content      = T "BtnOpenAppDir"
    $BtnResetSettings.Content   = T "BtnResetSettings"

    $miShow.Text   = T "TrayOpen"
    $miBackup.Text = T "TrayBackup"
    $LblSetSecHealthBar.Text    = T "SetSecHealthBar"
    $ChkPermHealthBars.Content  = T "ChkPermHealthBars"
    $LblHealthBarKey.Text       = T "LblHealthBarKey"
    $RunHBTipWhatB.Text         = T "HealthBarTipWhatB"
    $RunHBTipWhatT.Text         = T "HealthBarTipWhatT"
    $RunHBTipKeyB.Text          = T "HealthBarTipKeyB"
    $RunHBTipKeyT.Text          = T "HealthBarTipKeyT"
    $miLaunch.Text              = T "TrayLaunch"
    $miHealthBars.Text          = if ($script:Config.PermanentHealthBars) { T "TrayHealthOn" } else { T "TrayHealthOff" }
    $miKill.Text   = T "TrayKill"
    $miQuit.Text   = T "TrayQuit"

    if ($script:Watching) {
        $BtnToggleWatch.Content = T "BtnStopWatch"
        $TxtWatchState.Text     = T "WatchStateActive"
        $TxtSidebarWatch.Text   = T "WatchActiveSide"
    } else {
        $BtnToggleWatch.Content = T "BtnStartWatch"
        $TxtWatchState.Text     = T "WatchStateStopped"
        $TxtSidebarWatch.Text   = T "WatchStopped"
    }

    Set-ActivePage $script:CurrentPage
    Update-SettingsUI
    Update-GameStatus
    $TxtSavesPath.Text = "$(T 'FolderPrefix') $($script:SavesDir)"
}

# ==============================================================================
# UI UTILITIES & LOGS
# ==============================================================================
function Write-Log {
    param([string]$Message)
    $time = Get-Date -Format "HH:mm:ss"
    $TxtLog.AppendText("[$time] $Message`r`n")
    $TxtLog.ScrollToEnd()
}

$script:DebugLogPath = Join-Path $script:RootDir "debug.log"
function Write-DebugLog {
    param([string]$Context, [string]$Details)
    try {
        $stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        $entry = "[$stamp] [$Context] $Details`r`n"
        Add-Content -LiteralPath $script:DebugLogPath -Value $entry -Encoding UTF8 -ErrorAction SilentlyContinue
    } catch { }
}


function Set-ActivePage {
    param([string]$PageName)
    $script:CurrentPage = $PageName
    $pages  = @{ Saves = $PageSaves; History = $PageHistory; Maps = $PageMaps; Bin = $PageBin; Settings = $PageSettings }
    $navs   = @{ Saves = $NavSaves;  History = $NavHistory;  Maps = $NavMaps;  Bin = $NavBin;  Settings = $NavSettings }
    $titles = @{
        Saves    = T "TitleSaves"
        History  = T "TitleHistory"
        Maps     = T "TitleMaps"
        Bin      = T "TitleBin"
        Settings = T "TitleSettings"
    }

    $activeBgHex = if ($script:Config.Theme -eq "Steampunk") { "#3D3116" } else { "#1F3A68" }
    $activeFg    = if ($script:Config.Theme -eq "Steampunk") { "#F5D98B" } else { "#FFFFFF" }

    foreach ($k in $pages.Keys) {
        if ($k -eq $PageName) {
            $pages[$k].Visibility = "Visible"
            $navs[$k].Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString($activeBgHex)
            $navs[$k].Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString($activeFg)
        } else {
            $pages[$k].Visibility = "Collapsed"
            $navs[$k].Background = [System.Windows.Media.Brushes]::Transparent
            $navs[$k].Foreground = $window.Resources["TextMutedBrush"]
        }
    }
    $TxtPageTitle.Text = $titles[$PageName]
}

function Invoke-LaunchGame {
    if ($script:GameExePath -and (Test-Path -LiteralPath $script:GameExePath)) {
        try {
            Start-Process -FilePath $script:GameExePath -WorkingDirectory (Split-Path -Path $script:GameExePath -Parent)
            Write-Log ((T "LogGameLaunched") -f $script:GameExePath)
            return
        } catch { Write-Log ((T "LogLaunchError") -f $_.Exception.Message) }
    } else {
        $msg = if ($script:Config.Language -eq "FR") { "TheyAreBillions.exe (GOG / Steam) non configuré.`r`nVeux-tu le sélectionner maintenant ?" } else { "TheyAreBillions.exe (GOG / Steam) not configured yet.`r`nWould you like to select it now?" }
        $ans = [System.Windows.MessageBox]::Show($msg, "They Are Billions", "YesNo", "Question")
        if ($ans -eq "Yes") {
            $ofd = New-Object System.Windows.Forms.OpenFileDialog
            $ofd.Filter = "TheyAreBillions.exe|TheyAreBillions.exe|Executables (*.exe)|*.exe"
            if ($ofd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $script:GameExePath = $ofd.FileName
                $script:Config.GameExePath = $script:GameExePath
                Save-Config; Update-SettingsUI
                Start-Process -FilePath $script:GameExePath -WorkingDirectory (Split-Path -Path $script:GameExePath -Parent)
            }
        }
    }
}

function Invoke-KillGame {
    $procs = Get-Process -Name "TheyAreBillions" -ErrorAction SilentlyContinue
    if (-not $procs) { Write-Log (T "LogKillNotRunning"); return }
    try {
        $procs | Stop-Process -Force -ErrorAction Stop
        Write-Log (T "LogKillDone")
        $notifyIcon.ShowBalloonTip(3000, (T "BalloonKillTitle"), (T "BalloonKillMsg"), [System.Windows.Forms.ToolTipIcon]::Warning)
        Update-GameStatus
    } catch { Write-Log ((T "LogKillFail") -f $_.Exception.Message) }
}


function Release-HealthBarKey {
    if ($script:HealthBarKeyHeld -and $script:HeldHealthBarVk -ne 0) {
        try { [TABKeyHelper]::ReleaseKey($script:HeldHealthBarVk) } catch { }
        $script:HealthBarKeyHeld = $false
        $script:HeldHealthBarVk  = [byte]0
    }
}

function Test-IsGameForeground {
    try {
        $hwnd = [TABKeyHelper]::GetForegroundWindow()
        if ($hwnd -eq [IntPtr]::Zero) { return $false }
        $fgPid = [uint32]0
        [void][TABKeyHelper]::GetWindowThreadProcessId($hwnd, [ref]$fgPid)
        if ($fgPid -eq 0) { return $false }
        $p = Get-Process -Id $fgPid -ErrorAction SilentlyContinue
        return ($null -ne $p -and $p.ProcessName -eq "TheyAreBillions")
    } catch { return $false }
}

function Sync-HealthBarKeyState {
    if (-not $script:Config.PermanentHealthBars) {
        Release-HealthBarKey
        return
    }
    if (Test-IsGameForeground) {
        $vk = $script:HealthBarKeyMap[$script:Config.HealthBarKey]
        if (-not $vk) { $vk = [byte]0x7B }
        if ($script:HealthBarKeyHeld -and $script:HeldHealthBarVk -ne $vk) {
            Release-HealthBarKey
        }
        if (-not $script:HealthBarKeyHeld -or -not ([TABKeyHelper]::IsKeyDown($vk))) {
            [TABKeyHelper]::HoldKey($vk)
            $script:HealthBarKeyHeld = $true
            $script:HeldHealthBarVk  = $vk
        }
    } else {
        Release-HealthBarKey
    }
}

function Update-GameStatus {
    $proc = Get-Process -Name "TheyAreBillions" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($proc) {
        if (-not $script:GameExePath) {
            try {
                if ($proc.Path -and (Test-Path -LiteralPath $proc.Path)) {
                    $script:GameExePath = $proc.Path
                    $script:Config.GameExePath = $proc.Path
                    Save-Config; Update-SettingsUI
                    Write-Log ((T "LogGameAutoPath") -f $proc.Path)
                }
            } catch { }
        }
        $script:GameWasRunning  = $true
        $script:GameClosedSince = $null
        $TxtGameStatus.Text = T "GameActive"
        $TxtGameStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#F85149")
    } else {
        if ($script:GameWasRunning -and $script:Config.CloseAfterGame) {
            if ($null -eq $script:GameClosedSince) {
                $script:GameClosedSince = Get-Date
                Write-Log (T "LogGameAutoClose")
                $TxtGameStatus.Text = T "GameClosingSoon"
                $TxtGameStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#E3B341")
            } elseif (((Get-Date) - $script:GameClosedSince).TotalSeconds -ge 5) {
                $script:ForceExit = $true; $window.Close(); return
            }
        } else {
            $script:GameClosedSince = $null
            $TxtGameStatus.Text = T "GameClosed"
            $TxtGameStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#56D364")
        }
    }
}

function Update-SettingsUI {
    $CmbLanguage.SelectedIndex       = if ($script:Config.Language -eq "FR") { 1 } else { 0 }
    $CmbTheme.SelectedIndex          = if ($script:Config.Theme -eq "Steampunk") { 1 } else { 0 }
    $ChkCheckUpdates.IsChecked       = $script:Config.CheckUpdates
    $TxtMinKB.Text                   = [string]$script:Config.MinKB
    $TxtMaxKeep.Text                 = [string]$script:Config.MaxKeep
    $ChkLaunchWithGame.IsChecked     = $script:Config.LaunchWithGame
    $ChkStartInTray.IsChecked        = $script:Config.StartInTray
    $ChkAutoStartBackup.IsChecked    = $script:Config.AutoStartBackup
    $ChkNotifyOnAutoBackup.IsChecked = $script:Config.NotifyOnAutoBackup
    $ChkCloseAfterGame.IsChecked     = $script:Config.CloseAfterGame
    $ChkPermHealthBars.IsChecked     = $script:Config.PermanentHealthBars
    $keyOrder = @("F12", "F11", "NumPad1", "NumPad0", "ScrollLock", "RightCtrl")
    $kIdx = [Array]::IndexOf($keyOrder, $script:Config.HealthBarKey)
    $CmbHealthBarKey.SelectedIndex   = if ($kIdx -ge 0) { $kIdx } else { 0 }
    $miHealthBars.Text               = if ($script:Config.PermanentHealthBars) { T "TrayHealthOn" } else { T "TrayHealthOff" }
    $TxtSettingsSavesDir.Text        = $script:SavesDir
    $TxtGameExePath.Text             = if ($script:GameExePath) { $script:GameExePath } else { "-" }
    $TxtGameEdition.Text             = Get-GameEditionLabel $script:GameExePath
    $TxtHistorySummary.Text          = (T "HistSummaryFmt") -f $script:Config.MinKB, $script:Config.MaxKeep

    $installed = Test-Path -LiteralPath $script:StartupVbsPath
    if ($installed) {
        $TxtWatcherStatus.Text = T "WatcherActive"
        $TxtWatcherStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#56D364")
    } else {
        $TxtWatcherStatus.Text = T "WatcherOff"
        $TxtWatcherStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#8B949E")
    }
}

function Invoke-SafetyBackup {
    param([string]$Label = "Manual", [string]$Note = "")
    if (-not (Test-Path -LiteralPath $script:BackupDir)) { New-Item -ItemType Directory -Path $script:BackupDir -Force | Out-Null }
    $stamp = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
    $dest  = Join-Path $script:BackupDir "${stamp}_${Label}"
    New-Item -ItemType Directory -Path $dest -Force | Out-Null

    $files = Get-ChildItem -LiteralPath $script:SavesDir -File -ErrorAction SilentlyContinue | Where-Object {
        $_.Extension -in ".zxsav", ".zxcheck", ".zxcampaign"
    }
    foreach ($f in $files) { Copy-Item -LiteralPath $f.FullName -Destination $dest -Force }
    if (-not [string]::IsNullOrWhiteSpace($Note)) { Set-Content -LiteralPath (Join-Path $dest "note.txt") -Value $Note -Encoding UTF8 }
    Write-Log ((T "LogSafetyCreated") -f "${stamp}_${Label}", $files.Count)
    return $dest
}

# ==============================================================================
# CUSTOM MAPS (STEAM WORKSHOP VIA STEAMCMD + LOCAL IMPORT)
# ==============================================================================
function Refresh-CustomMapsList {
    $mapsDir = Get-CustomLevelsDir
    $rows = New-Object System.Collections.ObjectModel.ObservableCollection[Object]

    if (Test-Path -LiteralPath $mapsDir) {
        $mapFiles = Get-ChildItem -LiteralPath $mapsDir -File -Recurse -ErrorAction SilentlyContinue |
                    Where-Object { $_.Extension.ToLower() -in ".tablevel", ".zxsav" } |
                    Sort-Object Name
        foreach ($f in $mapFiles) {
            $parent  = Split-Path -Path $f.FullName -Parent
            $ext     = $f.Extension.ToLower()
            $chkPath = Join-Path $parent ($f.BaseName + ".zxcheck")
            $chkText = if ($ext -eq ".tablevel") {
                "TABLEVEL"
            } elseif (Test-Path -LiteralPath $chkPath) {
                "OK"
            } else {
                "Missing"
            }
            $rel     = $f.FullName.Substring($mapsDir.Length).TrimStart('\')
            $rows.Add([PSCustomObject]@{
                Name      = $f.BaseName
                SizeText  = "$([math]::Round($f.Length / 1KB, 1)) " + $(if ($script:Config.Language -eq "FR") { "Ko" } else { "KB" })
                DateText  = $f.LastWriteTime.ToString("dd/MM/yyyy HH:mm")
                CheckText = $chkText
                RelPath   = $rel
                FullPath  = $f.FullName
                CheckPath = $chkPath
                ParentDir = $parent
            })
        }
    }
    $script:MapsCount = $rows.Count
    $DgMaps.ItemsSource = $rows
    $NavMaps.Content = "$(T 'NavMaps') ($($rows.Count))"
}

function Get-WorkshopItemTitle {
    param([string]$WorkshopId)
    try {
        $body = "itemcount=1&publishedfileids[0]=$WorkshopId"
        $resp = Invoke-RestMethod -Method Post -Uri "https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/" -Body $body -ContentType "application/x-www-form-urlencoded" -TimeoutSec 6 -ErrorAction Stop
        $details = $resp.response.publishedfiledetails[0]
        if ($details -and $details.title) {
            return [string]$details.title
        }
    } catch { }
    return ""
}

function ConvertTo-SafeFileName {
    param([string]$Name, [string]$Fallback)
    if ([string]::IsNullOrWhiteSpace($Name)) { return $Fallback }
    $invalid = [System.IO.Path]::GetInvalidFileNameChars()
    $clean = $Name.Trim()
    foreach ($c in $invalid) { $clean = $clean.Replace($c, '_') }
    $clean = ($clean -replace '[!@#$%^&*+=]+', '').Trim()
    $clean = ($clean -replace '\s+', ' ').Trim()
    if ([string]::IsNullOrWhiteSpace($clean)) { return $Fallback }
    return $clean
}

function Invoke-DownloadWorkshopMap {
    param([string]$InputText)

    $id = ""
    if ($InputText -match 'id=(\d+)') { $id = $Matches[1] }
    elseif ($InputText.Trim() -match '^(\d{6,15})$') { $id = $Matches[1] }

    if (-not $id) {
        $msg = if ($script:Config.Language -eq "FR") { "Colle une URL Steam Workshop valide (ex: https://steamcommunity.com/sharedfiles/filedetails/?id=123456789) ou un ID numérique." } else { "Please paste a valid Steam Workshop URL (e.g. https://steamcommunity.com/sharedfiles/filedetails/?id=123456789) or numeric ID." }
        [System.Windows.MessageBox]::Show($msg, "Workshop", "OK", "Warning") | Out-Null
        return
    }

    $steamCmdDir = Join-Path $script:RootDir "_Tools\steamcmd"
    $steamCmdExe = Join-Path $steamCmdDir "steamcmd.exe"

    if (-not (Test-Path -LiteralPath $steamCmdExe)) {
        $ask = if ($script:Config.Language -eq "FR") { "SteamCMD (outil officiel Valve, ~2 Mo) est requis pour télécharger depuis le Workshop.`r`nLe télécharger automatiquement dans _Tools\steamcmd ?" } else { "SteamCMD (official Valve CLI tool, ~2 MB) is required to download from Steam Workshop.`r`nDownload it automatically into _Tools\steamcmd?" }
        if ([System.Windows.MessageBox]::Show($ask, "SteamCMD", "YesNo", "Question") -ne "Yes") { return }

        try {
            New-Item -ItemType Directory -Path $steamCmdDir -Force | Out-Null
            $scZip = Join-Path $steamCmdDir "steamcmd.zip"
            Write-Log (T "LogSteamCmdDl")
            Invoke-WebRequest -Uri "https://steamcdn-a.akamaihd.net/client/installer/steamcmd.zip" -OutFile $scZip -UseBasicParsing -ErrorAction Stop
            [System.IO.Compression.ZipFile]::ExtractToDirectory($scZip, $steamCmdDir)
            Remove-Item -LiteralPath $scZip -Force -ErrorAction SilentlyContinue
            Write-Log (T "LogSteamCmdDone")
        } catch {
            Write-Log ((T "LogSteamCmdFail") -f $_.Exception.Message)
            [System.Windows.MessageBox]::Show(((T "LogSteamCmdFail") -f $_.Exception.Message), "Error", "OK", "Error") | Out-Null
            return
        }
    }

    Write-Log ((T "LogWsDownloading") -f $id)
    try {
        $BtnDownloadWorkshop.IsEnabled = $false
        $proc = Start-Process -FilePath $steamCmdExe -ArgumentList "+login anonymous +workshop_download_item 644930 $id +quit" -WorkingDirectory $steamCmdDir -PassThru -WindowStyle Minimized
        while (-not $proc.HasExited) {
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 150
        }
        $BtnDownloadWorkshop.IsEnabled = $true

        $dlFolder = Join-Path $steamCmdDir "steamapps\workshop\content\644930\$id"
        if (-not (Test-Path -LiteralPath $dlFolder)) {
            $failMsg = if ($script:Config.Language -eq "FR") { "Le téléchargement anonyme SteamCMD n'a rien récupéré pour l'ID $id (Valve restreint parfois l'accès anonyme sur TAB).`r`nUtilise 'Importer local (.tablevel / .zip / .zxsav)' comme plan B." } else { "SteamCMD anonymous download returned no files for ID $id (Valve sometimes restricts anonymous downloads for TAB).`r`nUse 'Import Local (.tablevel / .zip / .zxsav)' as a fallback." }
            Write-Log ((T "LogWsFailed") -f $id)
            [System.Windows.MessageBox]::Show($failMsg, "Workshop", "OK", "Warning") | Out-Null
            return
        }

        $mapsDir = Get-CustomLevelsDir
        if (-not (Test-Path -LiteralPath $mapsDir)) { New-Item -ItemType Directory -Path $mapsDir -Force | Out-Null }

        $realTitle = Get-WorkshopItemTitle -WorkshopId $id
        $safeTitle = ConvertTo-SafeFileName -Name $realTitle -Fallback "Workshop_$id"

        $files = Get-ChildItem -LiteralPath $dlFolder -File -Recurse
        $copied = 0
        foreach ($f in $files) {
            $destName = $f.Name
            if ($f.Name -ieq "CustomLevel.TABLEVEL") {
                $destName = "${safeTitle}.TABLEVEL"
            }
            Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $mapsDir $destName) -Force
            $copied++
        }
        $displayTitle = if ($realTitle) { "$realTitle ($id)" } else { "ID $id" }
        Write-Log ((T "LogWsImported") -f $displayTitle, "$safeTitle.TABLEVEL")
        Refresh-CustomMapsList
        [System.Windows.MessageBox]::Show(((T "MsgWsImported") -f $displayTitle, "$safeTitle.TABLEVEL"), "Workshop", "OK", "Information") | Out-Null
    } catch {
        $BtnDownloadWorkshop.IsEnabled = $true
        Write-DebugLog -Context "WorkshopDownload" -Details ($_.Exception.ToString())
        Write-Log ((T "LogWsError") -f $_.Exception.Message)
    }
}

function Invoke-ImportLocalMap {
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Multiselect = $true
    $ofd.Filter = "TAB Custom Maps (*.tablevel;*.zip;*.zxsav;*.zxcheck)|*.tablevel;*.zip;*.zxsav;*.zxcheck|All files (*.*)|*.*"
    if ($ofd.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

    $mapsDir = Get-CustomLevelsDir
    if (-not (Test-Path -LiteralPath $mapsDir)) { New-Item -ItemType Directory -Path $mapsDir -Force | Out-Null }

    $count = 0
    foreach ($file in $ofd.FileNames) {
        $ext = [System.IO.Path]::GetExtension($file).ToLower()
        if ($ext -eq ".zip") {
            $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("TAB_Map_" + [Guid]::NewGuid().ToString("N"))
            try {
                [System.IO.Compression.ZipFile]::ExtractToDirectory($file, $tmp)
                $extracted = Get-ChildItem -LiteralPath $tmp -File -Recurse | Where-Object { $_.Extension.ToLower() -in ".tablevel", ".zxsav", ".zxcheck", ".dxlevel", ".png", ".jpg", ".txt" }
                foreach ($ef in $extracted) {
                    Copy-Item -LiteralPath $ef.FullName -Destination (Join-Path $mapsDir $ef.Name) -Force
                    $count++
                }
            } finally {
                if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
            }
        } else {
            Copy-Item -LiteralPath $file -Destination (Join-Path $mapsDir ([System.IO.Path]::GetFileName($file))) -Force
            $count++
        }
    }
    Write-Log ((T "LogLocalMapImport") -f $count)
    Refresh-CustomMapsList
}

# ==============================================================================
# DATA LOADERS (SAVES / HISTORY / RECYCLE BIN)
# ==============================================================================
function Refresh-SavesList {
    Update-GameStatus
    $TxtSavesPath.Text = "$(T 'FolderPrefix') $($script:SavesDir)"
    $isFr = ($script:Config.Language -eq "FR")

    $rows = New-Object System.Collections.ObjectModel.ObservableCollection[Object]
    if (-not (Test-Path -LiteralPath $script:SavesDir)) { $DgSaves.ItemsSource = $rows; return }

    $files = Get-ChildItem -LiteralPath $script:SavesDir -File -ErrorAction SilentlyContinue | Where-Object {
        $_.Extension -in ".zxsav", ".zxcampaign"
    } | Sort-Object Name

    foreach ($f in $files) {
        $sizeKB  = [math]::Round($f.Length / 1KB, 1)
        $dateStr = $f.LastWriteTime.ToString("dd/MM/yyyy HH:mm")
        $chkPath = Join-Path $script:SavesDir ($f.BaseName + ".zxcheck")
        $hasChk  = Test-Path -LiteralPath $chkPath
        $chkText = if ($hasChk) { "OK ($((Get-Item -LiteralPath $chkPath).Length) B)" } else { "MISSING!" }

        $zipTest = Test-TabArchive -FilePath $f.FullName
        $zipText = if ($zipTest.Valid) { "Valid ($($zipTest.Entries.Count))" } else { "CORRUPTED" }

        $diag  = ""; $color = "#E6EDF3"
        if (-not $zipTest.Valid -or -not $hasChk) {
            $diag  = if (-not $hasChk) { $(if ($isFr) { "Paire .zxcheck manquante" } else { "Missing .zxcheck pair" }) } else { $(if ($isFr) { "Archive corrompue" } else { "Corrupted archive" }) }
            $color = "#F85149"
        } elseif ($f.Extension -eq ".zxcampaign") {
            $diag  = if ($isFr) { "Carte de campagne (~)" } else { "Campaign Map (~)" }
            $color = "#D2A8FF"
        } elseif ($sizeKB -lt $script:Config.MinKB) {
            $diag  = if ($isFr) { "Petite taille (défaite ou carte)" } else { "Small size (defeat or map)" }
            $color = "#E3B341"
        } else {
            $diag  = if ($f.BaseName -match '_Backup$') { $(if ($isFr) { "Backup mission valide" } else { "Valid mission backup" }) } else { $(if ($isFr) { "Mission en cours valide" } else { "Valid active mission" }) }
            $color = "#56D364"
        }

        $rows.Add([PSCustomObject]@{
            Name = $f.Name; FullPath = $f.FullName; SizeText = "$sizeKB " + $(if ($script:Config.Language -eq "FR") { "Ko" } else { "KB" }); DateText = $dateStr
            CheckText = $chkText; ZipText = $zipText; DiagText = $diag; StatusColor = $color
        })
    }
    $DgSaves.ItemsSource = $rows
}

function Refresh-HistoryList {
    $rows = New-Object System.Collections.ObjectModel.ObservableCollection[Object]
    if (Test-Path -LiteralPath $script:BackupDir) {
        $allSavs = Get-ChildItem -LiteralPath $script:BackupDir -Filter "*.zxsav" -File -Recurse -ErrorAction SilentlyContinue |
                   Where-Object { $_.BaseName -notmatch '_Backup$' } |
                   Sort-Object LastWriteTime -Descending

        foreach ($f in $allSavs) {
            $parentDir  = Split-Path -Path $f.FullName -Parent
            $folderName = Split-Path -Path $parentDir -Leaf
            $isAuto     = ($parentDir -like "*\_Backups_TAB\Auto\*")
            $typeText   = if ($isAuto) { "Auto-Backup" } else { "Manual" }
            $typeColor  = if ($isAuto) { "#56D364" } else { "#58A6FF" }
            $sizeKB     = [math]::Round($f.Length / 1KB, 1)
            $noteFile   = Join-Path $parentDir "note.txt"
            $noteText   = if (Test-Path -LiteralPath $noteFile) { (Get-Content -LiteralPath $noteFile -Raw -Encoding UTF8).Trim() } else { "" }

            $rows.Add([PSCustomObject]@{
                DateText = $f.LastWriteTime.ToString("dd/MM/yyyy HH:mm:ss"); TypeText = $typeText; TypeColor = $typeColor
                FileName = $f.Name; SizeText = "$sizeKB " + $(if ($script:Config.Language -eq "FR") { "Ko" } else { "KB" }); NoteText = $noteText
                FolderName = $folderName; FullPath = $f.FullName; ParentDir = $parentDir; BaseName = $f.BaseName
            })
        }
    }
    $script:HistoryCount = $rows.Count
    $DgHistory.ItemsSource = $rows
    $NavHistory.Content = "$(T 'NavHistory') ($($rows.Count))"
}

function Refresh-RecycleBinList {
    $rows = New-Object System.Collections.ObjectModel.ObservableCollection[Object]
    try {
        $shell = New-Object -ComObject Shell.Application
        $recycleBin = $shell.Namespace(0xA)
        if ($recycleBin) {
            foreach ($item in $recycleBin.Items()) {
                $actualPath = $item.Path
                if (-not $actualPath) { continue }
                $ext = [System.IO.Path]::GetExtension($actualPath).ToLower()
                if ($ext -notin ".zxsav", ".zxcheck", ".zxcampaign") { continue }

                $origName = $item.Name
                $origFileName = if (-not $origName.ToLower().EndsWith($ext)) { $origName + $ext } else { $origName }
                $deletedDate  = $recycleBin.GetDetailsOf($item, 2)
                $fileObj      = Get-Item -LiteralPath $actualPath -Force -ErrorAction SilentlyContinue
                $lengthBytes  = if ($fileObj) { $fileObj.Length } else { 0 }
                $lastWrite    = if ($fileObj) { $fileObj.LastWriteTime.ToString("dd/MM/yyyy HH:mm") } else { "?" }
                $sizeText     = if ($ext -eq ".zxcheck") { "$lengthBytes B" } else { "$([math]::Round($lengthBytes / 1KB, 1)) KB" }
                $zipInfo      = ".zxcheck"
                if ($ext -in ".zxsav", ".zxcampaign") {
                    $test = Test-TabArchive -FilePath $actualPath
                    $zipInfo = if ($test.Valid) { "Valid ($($test.Entries.Count))" } else { "CORRUPTED" }
                }
                $rows.Add([PSCustomObject]@{
                    IsSelected = $false; OriginalFileName = $origFileName; SizeText = $sizeText
                    LastWriteTime = $lastWrite; DeletedDate = $deletedDate; ZipInfo = $zipInfo; ActualPath = $actualPath
                })
            }
        }
    } catch { }
    $script:BinCount = $rows.Count
    $DgBin.ItemsSource = $rows
    $NavBin.Content = "$(T 'NavBin') ($($rows.Count))"
}

# --- Auto-Backup Control ---
function Start-AutoBackup {
    if ($script:Watching) { return }
    $script:LastWrites = @{}
    Get-ChildItem -LiteralPath $script:SavesDir -Filter "*.zxsav" -File -ErrorAction SilentlyContinue | Where-Object {
        $_.BaseName -notmatch '_Backup$'
    } | ForEach-Object { $script:LastWrites[$_.FullName] = $_.LastWriteTimeUtc.Ticks }

    $script:Watching = $true
    $backupTimer.Start()
    $BtnToggleWatch.Content     = T "BtnStopWatch"
    $BtnToggleWatch.Background  = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#DA3633")
    $TxtWatchState.Text         = T "WatchStateActive"
    $TxtWatchState.Foreground   = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#56D364")
    $TxtSidebarWatch.Text       = T "WatchActiveSide"
    $TxtSidebarWatch.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#56D364")
    Write-Log (T "LogAutoBackupStart")
}

function Stop-AutoBackup {
    if (-not $script:Watching) { return }
    $script:Watching = $false
    $backupTimer.Stop()
    $BtnToggleWatch.Content     = T "BtnStartWatch"
    $BtnToggleWatch.Background  = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#238636")
    $TxtWatchState.Text         = T "WatchStateStopped"
    $TxtWatchState.Foreground   = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#8B949E")
    $TxtSidebarWatch.Text       = T "WatchStopped"
    $TxtSidebarWatch.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#8B949E")
    Write-Log (T "LogAutoBackupStop")
}

# ==============================================================================
# EVENTS
# ==============================================================================
$NavSaves.Add_Click({ Set-ActivePage "Saves" })
$NavHistory.Add_Click({ Refresh-HistoryList; Set-ActivePage "History" })
$NavMaps.Add_Click({ Refresh-CustomMapsList; Set-ActivePage "Maps" })
$NavBin.Add_Click({ Set-ActivePage "Bin" })
$NavSettings.Add_Click({ Update-SettingsUI; Set-ActivePage "Settings" })

$BtnUpdateBadge.Add_Click({
    if ($script:PendingUpdate -and $script:PendingUpdate.Url) {
        $msg = (T "UpdateAvailMsg") -f $script:PendingUpdate.Version, $script:AppVersion
        if ([System.Windows.MessageBox]::Show($msg, (T "UpdateAvailTitle"), "YesNo", "Information") -eq "Yes") {
            Invoke-ApplyUpdate -DownloadUrl $script:PendingUpdate.Url -NewVersion $script:PendingUpdate.Version
        }
    } else {
        Check-GitHubUpdate
    }
})

$BtnLaunchGame.Add_Click({ Invoke-LaunchGame })
$miLaunch.Add_Click({ Invoke-LaunchGame })
$BtnKillGame.Add_Click({ Invoke-KillGame })
$miKill.Add_Click({ Invoke-KillGame })
$BtnHideToTray.Add_Click({ Hide-ToTray })

$miBackup.Add_Click({
    Invoke-SafetyBackup -Label "Manual" | Out-Null
    Refresh-HistoryList
    $notifyIcon.ShowBalloonTip(2500, "TAB Save Manager", (T "BalloonManualDone"), [System.Windows.Forms.ToolTipIcon]::Info)
})

$BtnRefresh.Add_Click({
    Refresh-SavesList; Refresh-HistoryList; Refresh-CustomMapsList; Refresh-RecycleBinList
    if (-not $script:GameExePath) { $script:GameExePath = Find-GameExe }
    Update-SettingsUI
})

$BtnOpenDir.Add_Click({ if (Test-Path -LiteralPath $script:SavesDir) { Start-Process explorer.exe $script:SavesDir } })
$BtnOpenBackups.Add_Click({
    if (-not (Test-Path -LiteralPath $script:BackupDir)) { New-Item -ItemType Directory -Path $script:BackupDir -Force | Out-Null }
    Start-Process explorer.exe $script:BackupDir
})
$BtnOpenAppDir.Add_Click({ Start-Process explorer.exe $script:RootDir })
$BtnShortcutDesktop.Add_Click({ New-AppShortcut -TargetLocation "Desktop" })
$BtnShortcutStart.Add_Click({ New-AppShortcut -TargetLocation "StartMenu" })

# Custom Maps Events
$BtnOpenWorkshop.Add_Click({ Start-Process "https://steamcommunity.com/app/644930/workshop/" })
$BtnDownloadWorkshop.Add_Click({ Invoke-DownloadWorkshopMap -InputText $TxtWorkshopUrl.Text })
$BtnImportLocalMap.Add_Click({ Invoke-ImportLocalMap })
$BtnRefreshMaps.Add_Click({ Refresh-CustomMapsList })
$BtnOpenMapsDir.Add_Click({
    $d = Get-CustomLevelsDir
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    Start-Process explorer.exe $d
})
$BtnRenameMap.Add_Click({
    $sel = $DgMaps.SelectedItem; if (-not $sel) { return }
    $inputName = Show-TextPromptDialog -CurrentValue $sel.Name -TitleText (T "RenameMapTitle") -PromptText (T "RenameMapPrompt")
    if ([string]::IsNullOrWhiteSpace($inputName)) { return }

    $safeName = ConvertTo-SafeFileName -Name $inputName -Fallback ""
    if ([string]::IsNullOrWhiteSpace($safeName) -or $safeName -eq $sel.Name) { return }

    $ext = [System.IO.Path]::GetExtension($sel.FullPath)
    $destPath = Join-Path $sel.ParentDir ($safeName + $ext)
    if (Test-Path -LiteralPath $destPath) {
        [System.Windows.MessageBox]::Show(((T "RenameMapExists") -f ($safeName + $ext)), (T "RenameMapTitle"), "OK", "Warning") | Out-Null
        return
    }
    try {
        Rename-Item -LiteralPath $sel.FullPath -NewName ($safeName + $ext) -ErrorAction Stop
        if ($ext.ToLower() -eq ".zxsav" -and (Test-Path -LiteralPath $sel.CheckPath)) {
            Rename-Item -LiteralPath $sel.CheckPath -NewName ($safeName + ".zxcheck") -ErrorAction SilentlyContinue
        }
        Write-Log ((T "RenameMapDone") -f $sel.Name, $safeName)
        Refresh-CustomMapsList
    } catch {
        Write-DebugLog -Context "RenameMap" -Details ($_.Exception.ToString())
        Write-Log $_.Exception.Message
    }
})

$BtnDeleteMap.Add_Click({
    $sel = $DgMaps.SelectedItem; if (-not $sel) { return }
    if ([System.Windows.MessageBox]::Show(((T "MsgConfirmDelMap") -f $sel.Name), (T "TitleConfirm"), "YesNo", "Warning") -ne "Yes") { return }
    Remove-Item -LiteralPath $sel.FullPath -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $sel.CheckPath) { Remove-Item -LiteralPath $sel.CheckPath -Force -ErrorAction SilentlyContinue }
    Write-Log ((T "LogMapDeleted") -f $sel.Name)
    Refresh-CustomMapsList
})

# Saves Events
$BtnManualBackup.Add_Click({
    $note = Show-NoteDialog -CurrentNote "" -TitleText (T "CardManualTitle")
    if ($null -eq $note) { return }
    Invoke-SafetyBackup -Label "Manual" -Note $note | Out-Null
    Refresh-HistoryList
})

function Get-SelectedProfile {
    $sel = $DgSaves.SelectedItem
    if (-not $sel) { [System.Windows.MessageBox]::Show((T "MsgSelectSaveFirst"), (T "TitleSelection"), "OK", "Information") | Out-Null; return $null }
    return (Get-ProfileNameFromFile $sel.Name)
}

$BtnSyncBackup.Add_Click({
    $p = Get-SelectedProfile; if (-not $p) { return }
    $mainSav = Join-Path $script:SavesDir "$p.zxsav"; $mainChk = Join-Path $script:SavesDir "$p.zxcheck"
    if (-not (Test-Path -LiteralPath $mainSav) -or -not (Test-Path -LiteralPath $mainChk)) { return }
    Invoke-SafetyBackup -Label "Before_Repair" | Out-Null
    Copy-Item -LiteralPath $mainSav -Destination (Join-Path $script:SavesDir "${p}_Backup.zxsav") -Force
    Copy-Item -LiteralPath $mainChk -Destination (Join-Path $script:SavesDir "${p}_Backup.zxcheck") -Force
    Write-Log ((T "LogRepairDone") -f $p)
    Refresh-SavesList; Refresh-HistoryList
})

$BtnRestoreBackup.Add_Click({
    $p = Get-SelectedProfile; if (-not $p) { return }
    $bakSav = Join-Path $script:SavesDir "${p}_Backup.zxsav"; $bakChk = Join-Path $script:SavesDir "${p}_Backup.zxcheck"
    if (-not (Test-Path -LiteralPath $bakSav) -or -not (Test-Path -LiteralPath $bakChk)) {
        [System.Windows.MessageBox]::Show(((T "MsgNoBackupFound") -f $p), (T "TitleNotFound"), "OK", "Warning") | Out-Null
        return
    }
    if ([System.Windows.MessageBox]::Show(((T "MsgConfirmUndo") -f $p), (T "TitleConfirm"), "YesNo", "Question") -ne "Yes") { return }
    Invoke-SafetyBackup -Label "Before_UndoDefeat" | Out-Null
    Copy-Item -LiteralPath $bakSav -Destination (Join-Path $script:SavesDir "$p.zxsav") -Force
    Copy-Item -LiteralPath $bakChk -Destination (Join-Path $script:SavesDir "$p.zxcheck") -Force
    Write-Log ((T "LogUndoDone") -f $p)
    Refresh-SavesList; Refresh-HistoryList
})

$BtnRestoreCamp.Add_Click({
    $p = Get-SelectedProfile; if (-not $p) { return }
    $campSav = Join-Path $script:SavesDir "$p~.zxcampaign"; $campChk = Join-Path $script:SavesDir "$p~.zxcheck"
    if (-not (Test-Path -LiteralPath $campSav) -or -not (Test-Path -LiteralPath $campChk)) { return }
    if ([System.Windows.MessageBox]::Show(((T "MsgConfirmPlanB") -f $p), (T "TitleConfirm"), "YesNo", "Question") -ne "Yes") { return }
    Invoke-SafetyBackup -Label "Before_PlanB" | Out-Null
    Copy-Item -LiteralPath $campSav -Destination (Join-Path $script:SavesDir "$p.zxsav") -Force
    Copy-Item -LiteralPath $campChk -Destination (Join-Path $script:SavesDir "$p.zxcheck") -Force
    Copy-Item -LiteralPath $campSav -Destination (Join-Path $script:SavesDir "${p}_Backup.zxsav") -Force
    Copy-Item -LiteralPath $campChk -Destination (Join-Path $script:SavesDir "${p}_Backup.zxcheck") -Force
    Write-Log ((T "LogPlanBDone") -f $p)
    Refresh-SavesList; Refresh-HistoryList
})

# History Events
$BtnRefreshHistory.Add_Click({ Refresh-HistoryList })
$BtnRestoreHistory.Add_Click({
    $sel = $DgHistory.SelectedItem; if (-not $sel) { return }
    $srcSav = $sel.FullPath; $srcChk = Join-Path $sel.ParentDir ($sel.BaseName + ".zxcheck")
    if (-not (Test-Path -LiteralPath $srcChk)) { return }
    if ([System.Windows.MessageBox]::Show(((T "MsgConfirmHistRest") -f $sel.FileName, $sel.DateText), (T "TitleConfirm"), "YesNo", "Question") -ne "Yes") { return }
    Invoke-SafetyBackup -Label "Before_HistoryRestore" | Out-Null
    $p = $sel.BaseName
    Copy-Item -LiteralPath $srcSav -Destination (Join-Path $script:SavesDir "$p.zxsav") -Force
    Copy-Item -LiteralPath $srcChk -Destination (Join-Path $script:SavesDir "$p.zxcheck") -Force
    Copy-Item -LiteralPath $srcSav -Destination (Join-Path $script:SavesDir "${p}_Backup.zxsav") -Force
    Copy-Item -LiteralPath $srcChk -Destination (Join-Path $script:SavesDir "${p}_Backup.zxcheck") -Force
    Write-Log ((T "LogHistRestDone") -f $sel.FileName)
    Refresh-SavesList; Refresh-HistoryList
})
$BtnEditNote.Add_Click({
    $sel = $DgHistory.SelectedItem; if (-not $sel) { return }
    $newNote = Show-NoteDialog -CurrentNote $sel.NoteText -TitleText (T "BtnEditNote")
    if ($null -eq $newNote) { return }
    $noteFile = Join-Path $sel.ParentDir "note.txt"
    if ([string]::IsNullOrWhiteSpace($newNote)) {
        if (Test-Path -LiteralPath $noteFile) { Remove-Item -LiteralPath $noteFile -Force -ErrorAction SilentlyContinue }
    } else { Set-Content -LiteralPath $noteFile -Value $newNote -Encoding UTF8 }
    Refresh-HistoryList
})
$BtnDeleteBackup.Add_Click({
    $sel = $DgHistory.SelectedItem; if (-not $sel) { return }
    if ([System.Windows.MessageBox]::Show(((T "MsgConfirmDelBak") -f $sel.FolderName), (T "TitleConfirm"), "YesNo", "Warning") -ne "Yes") { return }
    Remove-Item -LiteralPath $sel.ParentDir -Recurse -Force -ErrorAction SilentlyContinue
    Refresh-HistoryList
})

# Bin Events
$BtnScanBin.Add_Click({ Refresh-RecycleBinList })
$BtnToggleAllBin.Add_Click({
    $items = $DgBin.ItemsSource; if (-not $items) { return }
    $any = $false; foreach ($it in $items) { if (-not $it.IsSelected) { $any = $true; break } }
    foreach ($it in $items) { $it.IsSelected = $any }
    $DgBin.Items.Refresh()
})
$BtnRestoreBin.Add_Click({
    $items = @($DgBin.ItemsSource | Where-Object { $_.IsSelected })
    if ($items.Count -eq 0) { return }
    Invoke-SafetyBackup -Label "Before_BinRestore" | Out-Null
    foreach ($it in $items) {
        $destPath = Join-Path $script:SavesDir $it.OriginalFileName
        Copy-Item -LiteralPath $it.ActualPath -Destination $destPath -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $destPath) { (Get-Item -LiteralPath $destPath -Force).Attributes = 'Normal' }
    }
    Refresh-SavesList; Refresh-HistoryList
})

# Settings Events
$CmbLanguage.Add_SelectionChanged({
    $selItem = $CmbLanguage.SelectedItem
    if ($selItem -and $selItem.Tag) {
        $newLang = [string]$selItem.Tag
        if ($newLang -ne $script:Config.Language) {
            $script:Config.Language = $newLang; Save-Config; Apply-Language; Refresh-SavesList
        }
    }
})

$CmbTheme.Add_SelectionChanged({
    $selItem = $CmbTheme.SelectedItem
    if ($selItem -and $selItem.Tag) {
        $newTheme = [string]$selItem.Tag
        if ($newTheme -ne $script:Config.Theme) {
            $script:Config.Theme = $newTheme; Save-Config; Apply-Theme $newTheme
        }
    }
})

$ChkCheckUpdates.Add_Click({ $script:Config.CheckUpdates = [bool]$ChkCheckUpdates.IsChecked; Save-Config })
$BtnCheckUpdateNow.Add_Click({ Check-GitHubUpdate })
$ChkLaunchWithGame.Add_Click({ Set-LaunchWithGame -Enable ([bool]$ChkLaunchWithGame.IsChecked); Update-SettingsUI })
$ChkStartInTray.Add_Click({ $script:Config.StartInTray = [bool]$ChkStartInTray.IsChecked; Save-Config })
$ChkAutoStartBackup.Add_Click({ $script:Config.AutoStartBackup = [bool]$ChkAutoStartBackup.IsChecked; Save-Config })
$ChkNotifyOnAutoBackup.Add_Click({ $script:Config.NotifyOnAutoBackup = [bool]$ChkNotifyOnAutoBackup.IsChecked; Save-Config })
$ChkCloseAfterGame.Add_Click({ $script:Config.CloseAfterGame = [bool]$ChkCloseAfterGame.IsChecked; Save-Config })

$ChkPermHealthBars.Add_Click({
    $script:Config.PermanentHealthBars = [bool]$ChkPermHealthBars.IsChecked
    Save-Config
    if (-not $script:Config.PermanentHealthBars) { Release-HealthBarKey }
    Update-SettingsUI
    Write-Log ((T "LogHBState") -f $(if ($script:Config.PermanentHealthBars) { "ON ($($script:Config.HealthBarKey))" } else { "OFF" }))
})

$CmbHealthBarKey.Add_SelectionChanged({
    $selItem = $CmbHealthBarKey.SelectedItem
    if ($selItem -and $selItem.Tag) {
        $newKey = [string]$selItem.Tag
        if ($newKey -ne $script:Config.HealthBarKey) {
            Release-HealthBarKey
            $script:Config.HealthBarKey = $newKey
            Save-Config
            Write-Log ((T "LogHBKeySet") -f $newKey)
        }
    }
})

$miHealthBars.Add_Click({
    $script:Config.PermanentHealthBars = -not $script:Config.PermanentHealthBars
    Save-Config
    if (-not $script:Config.PermanentHealthBars) { Release-HealthBarKey }
    Update-SettingsUI
    $stateStr = if ($script:Config.PermanentHealthBars) { "ON ($($script:Config.HealthBarKey))" } else { "OFF" }
    Write-Log ((T "LogHBTrayToggle") -f $stateStr)
    $notifyIcon.ShowBalloonTip(2000, "TAB Save Manager", ((T "LogHBState") -f $stateStr), [System.Windows.Forms.ToolTipIcon]::Info)
})

$BtnAutoDetectGame.Add_Click({
    $detected = Find-GameExe
    if ($detected) {
        $script:GameExePath = $detected; $script:Config.GameExePath = $detected
        Save-Config; Update-SettingsUI; Write-Log ((T "LogDetectedGame") -f $detected)
    }
})
$BtnBrowseGame.Add_Click({
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Filter = "TheyAreBillions.exe|TheyAreBillions.exe|Executables (*.exe)|*.exe"
    if ($ofd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $script:GameExePath = $ofd.FileName; $script:Config.GameExePath = $script:GameExePath
        Save-Config; Update-SettingsUI
    }
})
$BtnChangeDir.Add_Click({
    $fbd = New-Object System.Windows.Forms.FolderBrowserDialog
    $fbd.SelectedPath = $script:SavesDir
    if ($fbd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $script:SavesDir = $fbd.SelectedPath; $script:Config.SavesDir = $script:SavesDir
        Save-Config; Update-SettingsUI; Refresh-SavesList; Refresh-CustomMapsList
    }
})
$BtnSaveSettings.Add_Click({
    $vMin = 0
    $vMax = 0
    $isFr = ($script:Config.Language -eq "FR")
    if (-not [int]::TryParse($TxtMinKB.Text.Trim(), [ref]$vMin) -or $vMin -le 0) {
        $msg = if ($isFr) { "La taille minimum (Ko) doit être un nombre entier positif." } else { "Minimum save size (KB) must be a positive whole number." }
        [System.Windows.MessageBox]::Show($msg, "Validation", "OK", "Warning") | Out-Null
        $TxtMinKB.Text = [string]$script:Config.MinKB
        return
    }
    if (-not [int]::TryParse($TxtMaxKeep.Text.Trim(), [ref]$vMax) -or $vMax -le 0) {
        $msg = if ($isFr) { "Le nombre maximum d'Auto-Backups doit être un nombre entier positif." } else { "Maximum Auto-Backups must be a positive whole number." }
        [System.Windows.MessageBox]::Show($msg, "Validation", "OK", "Warning") | Out-Null
        $TxtMaxKeep.Text = [string]$script:Config.MaxKeep
        return
    }
    $script:Config.MinKB = $vMin
    $script:Config.MaxKeep = $vMax
    Save-Config; Update-SettingsUI; Refresh-SavesList; Write-Log ((T "LogSettingsSaved") -f $vMin, $vMax)
})
$BtnResetSettings.Add_Click({
    Set-LaunchWithGame -Enable $false
    $script:SavesDir = Get-InitialSavesDirectory; $script:GameExePath = Find-GameExe
    $script:Config.Language = "EN"; $script:Config.Theme = "Steampunk"; $script:Config.CheckUpdates = $true
    $script:Config.SavesDir = $script:SavesDir; $script:Config.GameExePath = $script:GameExePath
    $script:Config.MinKB = 25; $script:Config.MaxKeep = 15
    $script:Config.AutoStartBackup = $true; $script:Config.LaunchWithGame = $false
    $script:Config.CloseAfterGame = $false; $script:Config.StartInTray = $true; $script:Config.NotifyOnAutoBackup = $true; $script:Config.PermanentHealthBars = $false; $script:Config.HealthBarKey = "F12"; Release-HealthBarKey
    Save-Config; Apply-Theme $script:Config.Theme; Apply-Language; Refresh-SavesList
})

# --- Timers ---
$statusTimer = New-Object System.Windows.Threading.DispatcherTimer
$statusTimer.Interval = [TimeSpan]::FromSeconds(2)
$statusTimer.Add_Tick({ Update-GameStatus })
$statusTimer.Start()

$healthBarTimer = New-Object System.Windows.Threading.DispatcherTimer
$healthBarTimer.Interval = [TimeSpan]::FromMilliseconds(700)
$healthBarTimer.Add_Tick({ Sync-HealthBarKeyState })
$healthBarTimer.Start()

$backupTimer = New-Object System.Windows.Threading.DispatcherTimer
$backupTimer.Interval = [TimeSpan]::FromSeconds(5)
$backupTimer.Add_Tick({
    $autoDir = Join-Path $script:BackupDir "Auto"
    if (-not (Test-Path -LiteralPath $autoDir)) { New-Item -ItemType Directory -Path $autoDir -Force | Out-Null }

    $minBytes = [int64]$script:Config.MinKB * 1KB
    $maxKeep  = [int]$script:Config.MaxKeep

    $savFiles = Get-ChildItem -LiteralPath $script:SavesDir -Filter "*.zxsav" -File -ErrorAction SilentlyContinue | Where-Object {
        $_.BaseName -notmatch '_Backup$'
    }
    foreach ($f in $savFiles) {
        $key = $f.FullName; $mtime = $f.LastWriteTimeUtc.Ticks
        if (-not $script:LastWrites.ContainsKey($key)) { $script:LastWrites[$key] = $mtime; continue }
        if ($script:LastWrites[$key] -ne $mtime) {
            $script:LastWrites[$key] = $mtime
            if ($f.Length -ge $minBytes) {
                $test = Test-TabArchive -FilePath $f.FullName
                if ($test.Valid) {
                    $stamp = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
                    $slotDir = Join-Path $autoDir "$($f.BaseName)_$stamp"
                    New-Item -ItemType Directory -Path $slotDir -Force | Out-Null
                    Copy-Item -LiteralPath $f.FullName -Destination $slotDir -Force
                    $chk = Join-Path $script:SavesDir ($f.BaseName + ".zxcheck")
                    if (Test-Path -LiteralPath $chk) { Copy-Item -LiteralPath $chk -Destination $slotDir -Force }
                    $sizeKB = [math]::Round($f.Length / 1KB, 1)
                    Write-Log ((T "LogAutoBakOk") -f $f.Name, $sizeKB)
                    if ($script:Config.NotifyOnAutoBackup) {
                        $notifyIcon.ShowBalloonTip(2500, "Auto-Backup OK", "$($f.Name) ($sizeKB " + $(if ($script:Config.Language -eq "FR") { "Ko" } else { "KB" }) + ")", [System.Windows.Forms.ToolTipIcon]::Info)
                    }
                    $oldDirs = Get-ChildItem -LiteralPath $autoDir -Directory | Sort-Object CreationTime -Descending | Select-Object -Skip $maxKeep
                    foreach ($od in $oldDirs) { Remove-Item -LiteralPath $od.FullName -Recurse -Force -ErrorAction SilentlyContinue }
                    Refresh-HistoryList
                }
            }
        }
    }
})

$BtnToggleWatch.Add_Click({ if (-not $script:Watching) { Start-AutoBackup } else { Stop-AutoBackup } })

# ==============================================================================
# INITIALIZATION & WPF LOOP
# ==============================================================================
Apply-Theme $script:Config.Theme
Apply-Language
Refresh-SavesList
Refresh-HistoryList
Refresh-CustomMapsList
Refresh-RecycleBinList

if ($script:Config.AutoStartBackup) { Start-AutoBackup }

$updateCheckTimer = New-Object System.Windows.Threading.DispatcherTimer
$updateCheckTimer.Interval = [TimeSpan]::FromSeconds(2)
$updateCheckTimer.Add_Tick({
    $updateCheckTimer.Stop()
    if ($script:Config.CheckUpdates) { Check-GitHubUpdate -Silent }
})
$updateCheckTimer.Start()

$app = [System.Windows.Application]::Current
if (-not $app) { $app = New-Object System.Windows.Application }
$app.ShutdownMode = [System.Windows.ShutdownMode]::OnExplicitShutdown
$app.Add_DispatcherUnhandledException({
    param($s, $e)
    Write-DebugLog -Context "DispatcherUnhandledException" -Details ($e.Exception.ToString())
    $e.Handled = $true
})

$window.Add_Closing({
    param($s, $e)
    $script:IsClosing = $true
    try { $statusTimer.Stop(); $healthBarTimer.Stop(); $backupTimer.Stop(); $updateCheckTimer.Stop() } catch { }
    try { Release-HealthBarKey } catch { }
    try { $notifyIcon.Visible = $false } catch { }
})
$window.Add_Closed({
    $script:WindowClosed = $true
    try { $app.Shutdown() } catch { }
})

try {
    if ($AutoLaunched -and $script:Config.StartInTray) {
        $notifyIcon.ShowBalloonTip(3000, "TAB Save Manager", (T "BalloonTrayActive"), [System.Windows.Forms.ToolTipIcon]::Info)
    } else {
        $window.Show()
    }
    [void]$app.Run()
}
finally {
    Release-HealthBarKey
    $statusTimer.Stop(); $healthBarTimer.Stop(); $backupTimer.Stop(); $updateCheckTimer.Stop()
    $notifyIcon.Visible = $false; $notifyIcon.Dispose()
    if ($script:WinIconSmall) { $script:WinIconSmall.Dispose() }
    if ($script:WinIconBig)   { $script:WinIconBig.Dispose() }
    if ($uiMutex) { $uiMutex.ReleaseMutex(); $uiMutex.Dispose() }
}
