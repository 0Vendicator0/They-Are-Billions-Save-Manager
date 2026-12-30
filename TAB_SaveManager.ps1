# ==============================================================================
# They Are Billions - Save Manager (Edition GitHub)
# Interface WPF moderne | Compatible Windows PowerShell 5.1+ et PowerShell 7+
# ==============================================================================

param(
    [switch]$AutoLaunched
)

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.IO.Compression.FileSystem

# --- Empêche les doublons de fenêtre ---
$uiMutexName = "Global\TAB_SaveManager_UI_Mutex"
$uiCreated   = $false
$uiMutex     = New-Object System.Threading.Mutex($true, $uiMutexName, [ref]$uiCreated)
if (-not $uiCreated) { exit }

# --- Détection automatique du dossier Saves ---
function Get-InitialSavesDirectory {
    $current = $PSScriptRoot
    $parent  = Split-Path -Path $current -Parent
    $default = Join-Path ([Environment]::GetFolderPath('MyDocuments')) "My Games\They Are Billions\Saves"

    if (Get-ChildItem -LiteralPath $current -Filter "*.zxsav" -ErrorAction SilentlyContinue) {
        return $current
    }
    elseif ($parent -and (Get-ChildItem -LiteralPath $parent -Filter "*.zxsav" -ErrorAction SilentlyContinue)) {
        return $parent
    }
    elseif (Test-Path -LiteralPath $default) {
        return $default
    }
    else {
        return $current
    }
}

# --- Détection automatique du jeu (GOG, processus actif, Steam) ---
function Find-GameExe {
    try {
        $running = Get-Process -Name "TheyAreBillions" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($running -and $running.Path -and (Test-Path -LiteralPath $running.Path)) {
            return $running.Path
        }
    } catch { }

    $gogRegPaths = @(
        "HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games\*",
        "HKLM:\SOFTWARE\GOG.com\Games\*"
    )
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
    if (-not $ExePath -or -not (Test-Path -LiteralPath $ExePath)) { return "Non détecté (configurable dans Paramètres)" }
    $dir = Split-Path -Path $ExePath -Parent
    if ((Test-Path -LiteralPath (Join-Path $dir "goggame-*.info")) -or ($ExePath -like "*GOG*")) {
        return "Version GOG détectée"
    }
    elseif ($ExePath -like "*Steam*") {
        return "Version Steam détectée"
    }
    else {
        return "Exécutable local détecté"
    }
}

# --- Gestion de la configuration persistante (config.json) ---
$script:ConfigPath     = Join-Path $PSScriptRoot "config.json"
$script:StartupVbsPath = Join-Path ([Environment]::GetFolderPath('Startup')) "TAB_SaveManager_AutoWatcher.vbs"
$script:WatcherScript  = Join-Path $PSScriptRoot "TAB_GameWatcher.ps1"

$script:Config = [PSCustomObject]@{
    SavesDir           = Get-InitialSavesDirectory
    GameExePath        = ""
    MinKB              = 25
    MaxKeep            = 15
    AutoStartBackup    = $true
    LaunchWithGame     = $false
    CloseAfterGame     = $false
    StartInTray        = $true
    NotifyOnAutoBackup = $true
}

function Load-Config {
    if (Test-Path -LiteralPath $script:ConfigPath) {
        try {
            $loaded = Get-Content -LiteralPath $script:ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($loaded.SavesDir -and (Test-Path -LiteralPath $loaded.SavesDir)) { $script:Config.SavesDir = $loaded.SavesDir }
            if ($loaded.GameExePath -and (Test-Path -LiteralPath $loaded.GameExePath)) { $script:Config.GameExePath = $loaded.GameExePath }
            if ($loaded.MinKB) { $script:Config.MinKB = [int]$loaded.MinKB }
            if ($loaded.MaxKeep) { $script:Config.MaxKeep = [int]$loaded.MaxKeep }
            if ($null -ne $loaded.AutoStartBackup)    { $script:Config.AutoStartBackup    = [bool]$loaded.AutoStartBackup }
            if ($null -ne $loaded.LaunchWithGame)     { $script:Config.LaunchWithGame     = [bool]$loaded.LaunchWithGame }
            if ($null -ne $loaded.CloseAfterGame)     { $script:Config.CloseAfterGame     = [bool]$loaded.CloseAfterGame }
            if ($null -ne $loaded.StartInTray)        { $script:Config.StartInTray        = [bool]$loaded.StartInTray }
            if ($null -ne $loaded.NotifyOnAutoBackup) { $script:Config.NotifyOnAutoBackup = [bool]$loaded.NotifyOnAutoBackup }
        }
        catch { }
    }
    if (-not $script:Config.GameExePath) { $script:Config.GameExePath = Find-GameExe }
    $script:Config.LaunchWithGame = (Test-Path -LiteralPath $script:StartupVbsPath)
}

function Save-Config {
    try {
        $script:Config | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $script:ConfigPath -Encoding UTF8
    }
    catch { }
}

Load-Config

$script:SavesDir        = $script:Config.SavesDir
$script:BackupDir       = Join-Path $PSScriptRoot "_Backups_TAB"
$script:GameExePath     = $script:Config.GameExePath
$script:LastWrites      = @{}
$script:Watching        = $false
$script:GameWasRunning  = $false
$script:GameClosedSince = $null

# --- Activation / Désactivation de la veille au démarrage du jeu ---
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
        Write-Log "Veille activée : l'outil s'ouvrira automatiquement dès que They Are Billions démarre."
    }
    else {
        if (Test-Path -LiteralPath $script:StartupVbsPath) {
            Remove-Item -LiteralPath $script:StartupVbsPath -Force -ErrorAction SilentlyContinue
        }
        $procs = Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction SilentlyContinue |
                 Where-Object { $_.CommandLine -like "*TAB_GameWatcher.ps1*" }
        foreach ($p in $procs) {
            Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
        }
        $script:Config.LaunchWithGame = $false
        Save-Config
        Write-Log "Veille désactivée."
    }
}

# --- Test d'intégrité ZIP adapté aux sauvegardes TAB (ZIP chiffré) ---
function Test-TabArchive {
    param([string]$FilePath)

    $result = [PSCustomObject]@{ Valid = $false; Entries = @(); ErrorMsg = "" }
    if (-not (Test-Path -LiteralPath $FilePath)) { $result.ErrorMsg = "Fichier introuvable"; return $result }

    try {
        $fs = [System.IO.File]::OpenRead($FilePath)
        $sig = New-Object byte[] 4
        $read = $fs.Read($sig, 0, 4)
        $fs.Close()
        if ($read -lt 4 -or $sig[0] -ne 0x50 -or $sig[1] -ne 0x4B) {
            $result.ErrorMsg = "En-tête ZIP invalide"
            return $result
        }
    }
    catch { $result.ErrorMsg = $_.Exception.Message; return $result }

    $zip = $null
    try {
        $zip = [System.IO.Compression.ZipFile]::OpenRead($FilePath)
        $entryNames = @()
        foreach ($entry in $zip.Entries) { $entryNames += $entry.Name }
        $result.Entries = $entryNames
        if ($entryNames.Count -gt 0) { $result.Valid = $true } else { $result.ErrorMsg = "Archive vide" }
    }
    catch { $result.Valid = $false; $result.ErrorMsg = $_.Exception.Message }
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

# --- Boîte de dialogue WPF pour saisir une note sur un backup ---
function Show-NoteDialog {
    param([string]$CurrentNote = "", [string]$TitleText = "Note du backup")

    [xml]$dlgXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="$TitleText" Height="185" Width="440"
        WindowStartupLocation="CenterOwner" ResizeMode="NoResize"
        Background="#141821" Foreground="#E6EDF3" FontFamily="Segoe UI">
    <StackPanel Margin="18">
        <TextBlock Text="Étiquette / Note (ex : Jour 48 - Avant vague 4) :" FontSize="12.5" Foreground="#B8C4D8" Margin="0,0,0,8"/>
        <TextBox x:Name="TxtNoteInput" Padding="8,7" Background="#0F1117" Foreground="#FFFFFF" BorderBrush="#30363D" FontSize="13"/>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
            <Button x:Name="BtnCancel" Content="Annuler" Width="85" Height="32" Background="#212636" Foreground="#FFFFFF" BorderThickness="0" Margin="0,0,8,0" Cursor="Hand"/>
            <Button x:Name="BtnOk" Content="Enregistrer" Width="105" Height="32" Background="#238636" Foreground="#FFFFFF" FontWeight="SemiBold" BorderThickness="0" Cursor="Hand"/>
        </StackPanel>
    </StackPanel>
</Window>
"@
    $r = New-Object System.Xml.XmlNodeReader $dlgXaml
    $dlg = [Windows.Markup.XamlReader]::Load($r)
    $dlg.Owner = $window
    $tb = $dlg.FindName("TxtNoteInput")
    $tb.Text = $CurrentNote
    $tb.SelectAll()
    $tb.Focus()

    $script:DialogResultText = $null
    $dlg.FindName("BtnOk").Add_Click({ $script:DialogResultText = $tb.Text.Trim(); $dlg.DialogResult = $true; $dlg.Close() })
    $dlg.FindName("BtnCancel").Add_Click({ $dlg.DialogResult = $false; $dlg.Close() })

    if ($dlg.ShowDialog() -eq $true) { return $script:DialogResultText }
    return $null
}

# ==============================================================================
# INTERFACE XAML (WPF DARK THEME)
# ==============================================================================
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="They Are Billions — Save Manager"
        Height="790" Width="1180" MinHeight="690" MinWidth="1040"
        WindowStartupLocation="CenterScreen"
        Background="#0F1117" Foreground="#E6EDF3" FontFamily="Segoe UI">

    <Window.Resources>
        <Style x:Key="NavBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#9EA7B8"/>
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
                                <Setter TargetName="bd" Property="Background" Value="#1E2433"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="ActionBtn" TargetType="Button">
            <Setter Property="Background" Value="#212636"/>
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
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Opacity" Value="0.88"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Opacity" Value="0.75"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="CardBtn" TargetType="Button">
            <Setter Property="Background" Value="#1B2232"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="BorderBrush" Value="#2C364D"/>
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
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Opacity" Value="0.90"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Opacity" Value="0.78"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="DataGrid">
            <Setter Property="Background" Value="#161B26"/>
            <Setter Property="Foreground" Value="#E6EDF3"/>
            <Setter Property="BorderBrush" Value="#262E3F"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="RowBackground" Value="#161B26"/>
            <Setter Property="AlternatingRowBackground" Value="#1A202E"/>
            <Setter Property="GridLinesVisibility" Value="Horizontal"/>
            <Setter Property="HorizontalGridLinesBrush" Value="#232A3A"/>
            <Setter Property="HeadersVisibility" Value="Column"/>
            <Setter Property="RowHeight" Value="34"/>
            <Setter Property="CanUserAddRows" Value="False"/>
            <Setter Property="CanUserDeleteRows" Value="False"/>
            <Setter Property="SelectionMode" Value="Single"/>
            <Setter Property="AutoGenerateColumns" Value="False"/>
        </Style>

        <Style TargetType="DataGridColumnHeader">
            <Setter Property="Background" Value="#1F2636"/>
            <Setter Property="Foreground" Value="#9EA7B8"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="Padding" Value="10,8"/>
            <Setter Property="BorderBrush" Value="#262E3F"/>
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
            <ColumnDefinition Width="245"/>
            <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>

        <!-- ==================== BARRE LATÉRALE ==================== -->
        <Border Grid.Column="0" Background="#141821" BorderBrush="#232A3A" BorderThickness="0,0,1,0">
            <DockPanel LastChildFill="True">
                <StackPanel DockPanel.Dock="Top" Margin="16,18,16,14">
                    <TextBlock Text="THEY ARE BILLIONS" FontSize="15" FontWeight="Bold" Foreground="#FFFFFF"/>
                    <TextBlock Text="Save Manager" FontSize="11.5" Foreground="#7D8590" Margin="0,2,0,0"/>
                </StackPanel>

                <!-- Indicateurs + Bouton Arrêt d'urgence en bas de la sidebar -->
                <StackPanel DockPanel.Dock="Bottom" Margin="12">
                    <Button x:Name="BtnKillGame" Content="Arrêt d'urgence (Kill jeu)" Style="{StaticResource ActionBtn}" Background="#A82424" Margin="0,0,0,10" Padding="10,9"
                            ToolTip="Ferme instantanément TheyAreBillions.exe sans sauvegarder (avant une défaite)"/>

                    <Border Padding="11" Background="#1A202E" CornerRadius="8" BorderBrush="#262E3F" BorderThickness="1" Margin="0,0,0,8">
                        <StackPanel>
                            <TextBlock Text="AUTO-BACKUP EN JEU" FontSize="10" FontWeight="Bold" Foreground="#7D8590"/>
                            <TextBlock x:Name="TxtSidebarWatch" Text="Arrêté" FontSize="12" FontWeight="SemiBold" Foreground="#8B949E" Margin="0,3,0,0"/>
                        </StackPanel>
                    </Border>
                    <Border Padding="11" Background="#1A202E" CornerRadius="8" BorderBrush="#262E3F" BorderThickness="1">
                        <StackPanel>
                            <TextBlock Text="ÉTAT DU JEU (EN DIRECT)" FontSize="10" FontWeight="Bold" Foreground="#7D8590"/>
                            <TextBlock x:Name="TxtGameStatus" Text="Vérification..." FontSize="12" FontWeight="SemiBold" Foreground="#56D364" Margin="0,3,0,0" TextWrapping="Wrap"/>
                        </StackPanel>
                    </Border>
                </StackPanel>

                <!-- Navigation -->
                <StackPanel Margin="0,4,0,0">
                    <Button x:Name="NavSaves" Content="  Mes Sauvegardes" Style="{StaticResource NavBtn}" Background="#1F3A68" Foreground="#FFFFFF"/>
                    <Button x:Name="NavHistory" Content="  Auto-Backup &amp; Historique (0)" Style="{StaticResource NavBtn}"/>
                    <Button x:Name="NavBin" Content="  Corbeille (0)" Style="{StaticResource NavBtn}"/>
                    <Separator Background="#232A3A" Margin="14,10"/>
                    <Button x:Name="NavSettings" Content="  Paramètres" Style="{StaticResource NavBtn}"/>
                </StackPanel>
            </DockPanel>
        </Border>

        <!-- ==================== CONTENU PRINCIPAL ==================== -->
        <Grid Grid.Column="1">
            <Grid.RowDefinitions>
                <RowDefinition Height="64"/>
                <RowDefinition Height="*"/>
                <RowDefinition Height="112"/>
            </Grid.RowDefinitions>

            <!-- Bandeau supérieur -->
            <Border Grid.Row="0" Background="#141821" BorderBrush="#232A3A" BorderThickness="0,0,0,1" Padding="18,0">
                <DockPanel VerticalAlignment="Center">
                    <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
                        <Button x:Name="BtnLaunchGame" Content="Lancer le jeu" Style="{StaticResource ActionBtn}" Background="#238636" Margin="0,0,8,0"/>
                        <Button x:Name="BtnHideToTray" Content="Réduire (Tray)" Style="{StaticResource ActionBtn}" Margin="0,0,8,0" ToolTip="Masque la fenêtre dans la zone de notification près de l'horloge"/>
                        <Button x:Name="BtnOpenDir" Content="Ouvrir Saves" Style="{StaticResource ActionBtn}" Margin="0,0,8,0"/>
                        <Button x:Name="BtnRefresh" Content="Actualiser" Style="{StaticResource ActionBtn}" Background="#2F81F7"/>
                    </StackPanel>
                    <StackPanel VerticalAlignment="Center">
                        <TextBlock x:Name="TxtPageTitle" Text="Mes Sauvegardes" FontSize="16" FontWeight="Bold" Foreground="#FFFFFF"/>
                        <TextBlock x:Name="TxtSavesPath" Text="Dossier : ..." FontSize="11.5" Foreground="#8B949E" TextTrimming="CharacterEllipsis"/>
                    </StackPanel>
                </DockPanel>
            </Border>

            <!-- ========== PAGE 1 : SAUVEGARDES ========== -->
            <Grid x:Name="PageSaves" Grid.Row="1" Margin="18,14,18,10" Visibility="Visible">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <Border Grid.Row="0" Background="#161D2B" BorderBrush="#26344F" BorderThickness="1" CornerRadius="8" Padding="12,9" Margin="0,0,0,10">
                    <TextBlock TextWrapping="Wrap" FontSize="12" Foreground="#B8C4D8">
                        <Run FontWeight="Bold" Foreground="#58A6FF" Text="Tu viens de perdre une partie ? "/>
                        <Run Text="1) Ferme le jeu (ou utilise "/>
                        <Run FontWeight="Bold" Foreground="#F85149" Text="Arrêt d'urgence"/>
                        <Run Text=" avant la fin).  2) Clique sur ta partie.  3) Clique sur "/>
                        <Run FontWeight="Bold" Foreground="#F0A830" Text="Annuler ma défaite"/>
                        <Run Text=" ou restaure un point précis dans "/>
                        <Run FontWeight="Bold" Foreground="#56D364" Text="Auto-Backup &amp; Historique"/>
                        <Run Text="."/>
                    </TextBlock>
                </Border>

                <DataGrid x:Name="DgSaves" Grid.Row="1" IsReadOnly="True">
                    <DataGrid.Columns>
                        <DataGridTextColumn Header="Fichier" Binding="{Binding Name}" Width="210"/>
                        <DataGridTextColumn Header="Taille" Binding="{Binding SizeText}" Width="80"/>
                        <DataGridTextColumn Header="Modifié le" Binding="{Binding DateText}" Width="125"/>
                        <DataGridTextColumn Header="Paire .zxcheck" Binding="{Binding CheckText}" Width="110"/>
                        <DataGridTextColumn Header="Archive ZIP" Binding="{Binding ZipText}" Width="130"/>
                        <DataGridTextColumn Header="Diagnostic" Binding="{Binding DiagText}" Width="*">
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
                            <TextBlock Text="Annuler ma défaite" FontSize="13" FontWeight="Bold" Foreground="#F2B84B"/>
                            <TextBlock Text="Charge la sauvegarde auto (_Backup) faite avant de perdre." FontSize="11" Foreground="#D2C5B0" TextWrapping="Wrap" Margin="0,3,0,0"/>
                        </StackPanel>
                    </Button>

                    <Button x:Name="BtnManualBackup" Style="{StaticResource CardBtn}" Background="#132E1C" BorderBrush="#238636" Margin="0,0,8,0">
                        <StackPanel>
                            <TextBlock Text="Sauvegarder maintenant" FontSize="13" FontWeight="Bold" Foreground="#56D364"/>
                            <TextBlock Text="Crée un point de secours manuel (avec note) avant une vague." FontSize="11" Foreground="#B9D9C2" TextWrapping="Wrap" Margin="0,3,0,0"/>
                        </StackPanel>
                    </Button>

                    <Button x:Name="BtnSyncBackup" Style="{StaticResource CardBtn}" Background="#13243D" BorderBrush="#1F6FEB" Margin="0,0,8,0">
                        <StackPanel>
                            <TextBlock Text="Réparer le chargement" FontSize="13" FontWeight="Bold" Foreground="#58A6FF"/>
                            <TextBlock Text="Recrée la paire _Backup si le jeu affiche une erreur." FontSize="11" Foreground="#B8CCE8" TextWrapping="Wrap" Margin="0,3,0,0"/>
                        </StackPanel>
                    </Button>

                    <Button x:Name="BtnRestoreCamp" Style="{StaticResource CardBtn}" Background="#24173D" BorderBrush="#6E40C9">
                        <StackPanel>
                            <TextBlock Text="Plan B : Carte Campagne" FontSize="13" FontWeight="Bold" Foreground="#D2A8FF"/>
                            <TextBlock Text="Revient sur la carte du monde avant la mission (~)." FontSize="11" Foreground="#CFC0E6" TextWrapping="Wrap" Margin="0,3,0,0"/>
                        </StackPanel>
                    </Button>
                </UniformGrid>
            </Grid>

            <!-- ========== PAGE 2 : AUTO-BACKUP & HISTORIQUE ========== -->
            <Grid x:Name="PageHistory" Grid.Row="1" Margin="18,14,18,10" Visibility="Collapsed">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <Border Grid.Row="0" Background="#161D2B" BorderBrush="#26344F" BorderThickness="1" CornerRadius="8" Padding="14" Margin="0,0,0,12">
                    <Grid>
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <StackPanel Grid.Column="0" Margin="0,0,16,0" VerticalAlignment="Center">
                            <TextBlock Text="Sauvegarde automatique pendant que tu joues" FontSize="14" FontWeight="Bold" Foreground="#FFFFFF"/>
                            <TextBlock TextWrapping="Wrap" FontSize="12" Foreground="#B8C4D8" Margin="0,4,0,4">
                                Copie automatiquement ta mission dès que le jeu sauvegarde, sans jamais écraser avec un écran de défaite (~12 Ko).
                            </TextBlock>
                            <TextBlock x:Name="TxtHistorySummary" Text="Seuils actifs : 25 Ko min. | 15 backups max (réglable dans Paramètres)" FontSize="11.5" Foreground="#7D8590"/>
                        </StackPanel>
                        <StackPanel Grid.Column="1" VerticalAlignment="Center">
                            <Button x:Name="BtnToggleWatch" Content="Démarrer l'Auto-Backup" Style="{StaticResource ActionBtn}" Background="#238636" Padding="18,11" Width="215"/>
                            <TextBlock x:Name="TxtWatchState" Text="État : Arrêté" HorizontalAlignment="Center" Margin="0,5,0,0" FontSize="11.5" FontWeight="Bold" Foreground="#8B949E"/>
                        </StackPanel>
                    </Grid>
                </Border>

                <DataGrid x:Name="DgHistory" Grid.Row="1" IsReadOnly="True">
                    <DataGrid.Columns>
                        <DataGridTextColumn Header="Date &amp; Heure" Binding="{Binding DateText}" Width="135"/>
                        <DataGridTextColumn Header="Type" Binding="{Binding TypeText}" Width="105">
                            <DataGridTextColumn.ElementStyle>
                                <Style TargetType="TextBlock">
                                    <Setter Property="Foreground" Value="{Binding TypeColor}"/>
                                    <Setter Property="FontWeight" Value="SemiBold"/>
                                </Style>
                            </DataGridTextColumn.ElementStyle>
                        </DataGridTextColumn>
                        <DataGridTextColumn Header="Sauvegarde (.zxsav)" Binding="{Binding FileName}" Width="190"/>
                        <DataGridTextColumn Header="Taille" Binding="{Binding SizeText}" Width="75"/>
                        <DataGridTextColumn Header="Note / Étiquette" Binding="{Binding NoteText}" Width="*">
                            <DataGridTextColumn.ElementStyle>
                                <Style TargetType="TextBlock">
                                    <Setter Property="Foreground" Value="#F2CC60"/>
                                </Style>
                            </DataGridTextColumn.ElementStyle>
                        </DataGridTextColumn>
                    </DataGrid.Columns>
                </DataGrid>

                <DockPanel Grid.Row="2" Margin="0,12,0,0">
                    <Button x:Name="BtnOpenBackups" DockPanel.Dock="Right" Content="Ouvrir _Backups_TAB" Style="{StaticResource ActionBtn}"/>
                    <StackPanel Orientation="Horizontal">
                        <Button x:Name="BtnRestoreHistory" Content="Restaurer (1 clic)" Style="{StaticResource ActionBtn}" Background="#238636" Padding="16,10" Margin="0,0,8,0"/>
                        <Button x:Name="BtnEditNote" Content="Ajouter / Modifier note" Style="{StaticResource ActionBtn}" Background="#1F6FEB" Padding="14,10" Margin="0,0,8,0"/>
                        <Button x:Name="BtnDeleteBackup" Content="Supprimer" Style="{StaticResource ActionBtn}" Background="#8B2626" Padding="14,10" Margin="0,0,8,0"/>
                        <Button x:Name="BtnRefreshHistory" Content="Rafraîchir" Style="{StaticResource ActionBtn}" Padding="14,10"/>
                    </StackPanel>
                </DockPanel>
            </Grid>

            <!-- ========== PAGE 3 : CORBEILLE ========== -->
            <Grid x:Name="PageBin" Grid.Row="1" Margin="18,14,18,10" Visibility="Collapsed">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <Border Grid.Row="0" Background="#161D2B" BorderBrush="#26344F" BorderThickness="1" CornerRadius="8" Padding="12,10" Margin="0,0,0,12">
                    <TextBlock TextWrapping="Wrap" FontSize="12" Foreground="#B8C4D8">
                        <Run FontWeight="Bold" Foreground="#D2A8FF" Text="Récupération depuis la Corbeille Windows : "/>
                        <Run Text="Si tu as supprimé une sauvegarde à la main, coche la paire (.zxsav + .zxcheck) ci-dessous puis clique sur Restaurer. Les fichiers originaux restent dans la corbeille par sécurité."/>
                    </TextBlock>
                </Border>

                <DataGrid x:Name="DgBin" Grid.Row="1">
                    <DataGrid.Columns>
                        <DataGridCheckBoxColumn Header="OK" Binding="{Binding IsSelected, UpdateSourceTrigger=PropertyChanged}" Width="42"/>
                        <DataGridTextColumn Header="Nom d'origine" Binding="{Binding OriginalFileName}" Width="210" IsReadOnly="True"/>
                        <DataGridTextColumn Header="Taille" Binding="{Binding SizeText}" Width="75" IsReadOnly="True"/>
                        <DataGridTextColumn Header="Modifié le" Binding="{Binding LastWriteTime}" Width="120" IsReadOnly="True"/>
                        <DataGridTextColumn Header="Supprimé le" Binding="{Binding DeletedDate}" Width="125" IsReadOnly="True"/>
                        <DataGridTextColumn Header="Archive ZIP" Binding="{Binding ZipInfo}" Width="*" IsReadOnly="True"/>
                    </DataGrid.Columns>
                </DataGrid>

                <StackPanel Grid.Row="2" Orientation="Horizontal" Margin="0,12,0,0">
                    <Button x:Name="BtnRestoreBin" Content="Restaurer les fichiers cochés vers Saves" Style="{StaticResource ActionBtn}" Background="#238636" Padding="16,10" Margin="0,0,8,0"/>
                    <Button x:Name="BtnToggleAllBin" Content="Tout cocher / décocher" Style="{StaticResource ActionBtn}" Margin="0,0,8,0"/>
                    <Button x:Name="BtnScanBin" Content="Rescanner la Corbeille" Style="{StaticResource ActionBtn}" Background="#1F6FEB"/>
                </StackPanel>
            </Grid>

            <!-- ========== PAGE 4 : PARAMÈTRES (CENTRALISÉ) ========== -->
            <ScrollViewer x:Name="PageSettings" Grid.Row="1" Margin="18,14,18,10" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
                <StackPanel>
                    <!-- Section 1 : Automatisation & Confort -->
                    <Border Background="#161B26" BorderBrush="#262E3F" BorderThickness="1" CornerRadius="8" Padding="16" Margin="0,0,0,12">
                        <StackPanel>
                            <TextBlock Text="AUTOMATISATION &amp; CONFORT EN JEU" FontSize="11.5" FontWeight="Bold" Foreground="#58A6FF" Margin="0,0,0,12"/>

                            <CheckBox x:Name="ChkLaunchWithGame" Foreground="#FFFFFF" FontSize="13" FontWeight="SemiBold" Margin="0,0,0,3" Cursor="Hand"
                                      Content="Ouvrir automatiquement ce Save Manager quand je lance le jeu (GOG / Steam)"/>
                            <TextBlock Text="Installe une veille discrète au démarrage de Windows qui détecte TheyAreBillions.exe."
                                       FontSize="11.5" Foreground="#8B949E" Margin="24,0,0,10" TextWrapping="Wrap"/>

                            <CheckBox x:Name="ChkStartInTray" Foreground="#FFFFFF" FontSize="13" FontWeight="SemiBold" Margin="0,0,0,3" Cursor="Hand"
                                      Content="Démarrer réduit dans la zone de notification (System Tray) avec le jeu"/>
                            <TextBlock Text="Évite que la fenêtre passe devant le jeu au lancement automatique (icône près de l'horloge avec menu clic droit)."
                                       FontSize="11.5" Foreground="#8B949E" Margin="24,0,0,10" TextWrapping="Wrap"/>

                            <CheckBox x:Name="ChkAutoStartBackup" Foreground="#FFFFFF" FontSize="13" FontWeight="SemiBold" Margin="0,0,0,3" Cursor="Hand"
                                      Content="Démarrer automatiquement l'Auto-Backup à l'ouverture de l'outil"/>
                            <TextBlock Text="Active la protection des sauvegardes dès le lancement."
                                       FontSize="11.5" Foreground="#8B949E" Margin="24,0,0,10" TextWrapping="Wrap"/>

                            <CheckBox x:Name="ChkNotifyOnAutoBackup" Foreground="#FFFFFF" FontSize="13" FontWeight="SemiBold" Margin="0,0,0,3" Cursor="Hand"
                                      Content="Afficher une notification Windows discrète à chaque Auto-Backup"/>
                            <TextBlock Text="Te confirme qu'une sauvegarde vient d'être mise à l'abri sans quitter le jeu."
                                       FontSize="11.5" Foreground="#8B949E" Margin="24,0,0,10" TextWrapping="Wrap"/>

                            <CheckBox x:Name="ChkCloseAfterGame" Foreground="#FFFFFF" FontSize="13" FontWeight="SemiBold" Margin="0,0,0,3" Cursor="Hand"
                                      Content="Fermer automatiquement l'outil après avoir quitté They Are Billions"/>
                            <TextBlock Text="Ferme proprement le Save Manager 5 secondes après la fermeture du jeu."
                                       FontSize="11.5" Foreground="#8B949E" Margin="24,0,0,12" TextWrapping="Wrap"/>

                            <Border Background="#141821" BorderBrush="#262E3F" BorderThickness="1" CornerRadius="6" Padding="10">
                                <StackPanel Orientation="Horizontal">
                                    <TextBlock Text="Veille Windows : " FontSize="12" Foreground="#9EA7B8"/>
                                    <TextBlock x:Name="TxtWatcherStatus" Text="..." FontSize="12" FontWeight="Bold" Foreground="#56D364"/>
                                </StackPanel>
                            </Border>
                        </StackPanel>
                    </Border>

                    <!-- Section 2 : Réglages Auto-Backup -->
                    <Border Background="#161B26" BorderBrush="#262E3F" BorderThickness="1" CornerRadius="8" Padding="16" Margin="0,0,0,12">
                        <StackPanel>
                            <TextBlock Text="RÉGLAGES DE L'AUTO-BACKUP" FontSize="11.5" FontWeight="Bold" Foreground="#56D364" Margin="0,0,0,12"/>
                            <StackPanel Orientation="Horizontal" Margin="0,0,0,10">
                                <TextBlock Text="Taille minimum d'une sauvegarde de mission (Ko) :" VerticalAlignment="Center" Width="310" Foreground="#E6EDF3" FontSize="12.5"/>
                                <TextBox x:Name="TxtMinKB" Text="25" Width="70" Padding="6,4" Background="#0F1117" Foreground="#FFFFFF" BorderBrush="#30363D"/>
                                <TextBlock Text="(ignore les sauvegardes de défaite ~12 Ko)" VerticalAlignment="Center" Margin="10,0,0,0" Foreground="#7D8590" FontSize="11.5"/>
                            </StackPanel>
                            <StackPanel Orientation="Horizontal">
                                <TextBlock Text="Nombre maximum d'Auto-Backups conservés :" VerticalAlignment="Center" Width="310" Foreground="#E6EDF3" FontSize="12.5"/>
                                <TextBox x:Name="TxtMaxKeep" Text="15" Width="70" Padding="6,4" Background="#0F1117" Foreground="#FFFFFF" BorderBrush="#30363D"/>
                                <TextBlock Text="(rotation automatique des plus anciens)" VerticalAlignment="Center" Margin="10,0,0,0" Foreground="#7D8590" FontSize="11.5"/>
                            </StackPanel>
                        </StackPanel>
                    </Border>

                    <!-- Section 3 : Dossiers & Exécutable du jeu -->
                    <Border Background="#161B26" BorderBrush="#262E3F" BorderThickness="1" CornerRadius="8" Padding="16" Margin="0,0,0,12">
                        <StackPanel>
                            <TextBlock Text="DOSSIERS &amp; EXÉCUTABLE DU JEU (GOG / STEAM)" FontSize="11.5" FontWeight="Bold" Foreground="#D2A8FF" Margin="0,0,0,12"/>

                            <StackPanel Orientation="Horizontal" Margin="0,0,0,4">
                                <TextBlock Text="Exécutable du jeu (TheyAreBillions.exe) : " FontSize="12" Foreground="#9EA7B8"/>
                                <TextBlock x:Name="TxtGameEdition" Text="" FontSize="12" FontWeight="SemiBold" Foreground="#56D364"/>
                            </StackPanel>
                            <DockPanel Margin="0,0,0,12">
                                <Button x:Name="BtnAutoDetectGame" DockPanel.Dock="Right" Content="Auto-détecter" Style="{StaticResource ActionBtn}" Background="#1F6FEB" Margin="6,0,0,0"/>
                                <Button x:Name="BtnBrowseGame" DockPanel.Dock="Right" Content="Parcourir..." Style="{StaticResource ActionBtn}" Margin="8,0,0,0"/>
                                <TextBox x:Name="TxtGameExePath" IsReadOnly="True" Padding="8,6" Background="#0F1117" Foreground="#E6EDF3" BorderBrush="#30363D"/>
                            </DockPanel>

                            <TextBlock Text="Dossier Saves de They Are Billions :" FontSize="12" Foreground="#9EA7B8" Margin="0,0,0,4"/>
                            <DockPanel>
                                <Button x:Name="BtnChangeDir" DockPanel.Dock="Right" Content="Parcourir..." Style="{StaticResource ActionBtn}" Margin="8,0,0,0"/>
                                <TextBox x:Name="TxtSettingsSavesDir" IsReadOnly="True" Padding="8,6" Background="#0F1117" Foreground="#E6EDF3" BorderBrush="#30363D"/>
                            </DockPanel>
                        </StackPanel>
                    </Border>

                    <!-- Boutons bas de page Paramètres -->
                    <DockPanel Margin="0,0,0,8">
                        <Button x:Name="BtnResetSettings" DockPanel.Dock="Right" Content="Réinitialiser par défaut" Style="{StaticResource ActionBtn}" Background="#3D1F24"/>
                        <StackPanel Orientation="Horizontal">
                            <Button x:Name="BtnSaveSettings" Content="Enregistrer les réglages" Style="{StaticResource ActionBtn}" Background="#238636" Padding="18,9" Margin="0,0,10,0"/>
                            <Button x:Name="BtnOpenAppDir" Content="Ouvrir le dossier de l'outil" Style="{StaticResource ActionBtn}" Padding="14,9"/>
                        </StackPanel>
                    </DockPanel>
                </StackPanel>
            </ScrollViewer>

            <!-- ========== JOURNAL D'ACTIVITÉ ========== -->
            <Border Grid.Row="2" Background="#141821" BorderBrush="#232A3A" BorderThickness="0,1,0,0" Padding="16,6,16,10">
                <DockPanel>
                    <TextBlock DockPanel.Dock="Top" Text="Journal d'activité" FontSize="11" FontWeight="Bold" Foreground="#7D8590" Margin="0,0,0,4"/>
                    <TextBox x:Name="TxtLog" IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                             Background="#0F1117" Foreground="#C9D1D9" BorderBrush="#232A3A" BorderThickness="1"
                             FontFamily="Consolas" FontSize="11.5" Padding="8,5"/>
                </DockPanel>
            </Border>
        </Grid>
    </Grid>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

# Récupération des contrôles
$NavSaves              = $window.FindName("NavSaves")
$NavHistory            = $window.FindName("NavHistory")
$NavBin                = $window.FindName("NavBin")
$NavSettings           = $window.FindName("NavSettings")
$PageSaves             = $window.FindName("PageSaves")
$PageHistory           = $window.FindName("PageHistory")
$PageBin               = $window.FindName("PageBin")
$PageSettings          = $window.FindName("PageSettings")
$TxtPageTitle          = $window.FindName("TxtPageTitle")
$TxtSavesPath          = $window.FindName("TxtSavesPath")
$TxtGameStatus         = $window.FindName("TxtGameStatus")
$TxtSidebarWatch       = $window.FindName("TxtSidebarWatch")
$TxtLog                = $window.FindName("TxtLog")

$BtnLaunchGame         = $window.FindName("BtnLaunchGame")
$BtnHideToTray         = $window.FindName("BtnHideToTray")
$BtnOpenDir            = $window.FindName("BtnOpenDir")
$BtnRefresh            = $window.FindName("BtnRefresh")
$BtnKillGame           = $window.FindName("BtnKillGame")

$DgSaves               = $window.FindName("DgSaves")
$BtnManualBackup       = $window.FindName("BtnManualBackup")
$BtnSyncBackup         = $window.FindName("BtnSyncBackup")
$BtnRestoreBackup      = $window.FindName("BtnRestoreBackup")
$BtnRestoreCamp        = $window.FindName("BtnRestoreCamp")

$DgHistory             = $window.FindName("DgHistory")
$TxtHistorySummary     = $window.FindName("TxtHistorySummary")
$BtnToggleWatch        = $window.FindName("BtnToggleWatch")
$TxtWatchState         = $window.FindName("TxtWatchState")
$BtnRestoreHistory     = $window.FindName("BtnRestoreHistory")
$BtnEditNote           = $window.FindName("BtnEditNote")
$BtnDeleteBackup       = $window.FindName("BtnDeleteBackup")
$BtnRefreshHistory     = $window.FindName("BtnRefreshHistory")
$BtnOpenBackups        = $window.FindName("BtnOpenBackups")

$DgBin                 = $window.FindName("DgBin")
$BtnScanBin            = $window.FindName("BtnScanBin")
$BtnToggleAllBin       = $window.FindName("BtnToggleAllBin")
$BtnRestoreBin         = $window.FindName("BtnRestoreBin")

# Paramètres
$ChkLaunchWithGame     = $window.FindName("ChkLaunchWithGame")
$ChkStartInTray        = $window.FindName("ChkStartInTray")
$ChkAutoStartBackup    = $window.FindName("ChkAutoStartBackup")
$ChkNotifyOnAutoBackup = $window.FindName("ChkNotifyOnAutoBackup")
$ChkCloseAfterGame     = $window.FindName("ChkCloseAfterGame")
$TxtWatcherStatus      = $window.FindName("TxtWatcherStatus")
$TxtMinKB              = $window.FindName("TxtMinKB")
$TxtMaxKeep            = $window.FindName("TxtMaxKeep")
$TxtGameEdition        = $window.FindName("TxtGameEdition")
$TxtGameExePath        = $window.FindName("TxtGameExePath")
$BtnBrowseGame         = $window.FindName("BtnBrowseGame")
$BtnAutoDetectGame     = $window.FindName("BtnAutoDetectGame")
$TxtSettingsSavesDir   = $window.FindName("TxtSettingsSavesDir")
$BtnChangeDir          = $window.FindName("BtnChangeDir")
$BtnSaveSettings       = $window.FindName("BtnSaveSettings")
$BtnResetSettings      = $window.FindName("BtnResetSettings")
$BtnOpenAppDir         = $window.FindName("BtnOpenAppDir")

# ==============================================================================
# SYSTEM TRAY (ZONE DE NOTIFICATION)
# ==============================================================================
$script:IconPath = Join-Path $PSScriptRoot "tab_zombie.ico"
if (Test-Path -LiteralPath $script:IconPath) {
    try {
        $window.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create([Uri]::new($script:IconPath))
    } catch { }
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
$miShow    = $trayMenu.Items.Add("Ouvrir Save Manager")
$miBackup  = $trayMenu.Items.Add("Sauvegarder maintenant")
$miLaunch  = $trayMenu.Items.Add("Lancer They Are Billions")
[void]$trayMenu.Items.Add("-")
$miKill    = $trayMenu.Items.Add("Arrêt d'urgence (Kill jeu)")
[void]$trayMenu.Items.Add("-")
$miQuit    = $trayMenu.Items.Add("Quitter")
$notifyIcon.ContextMenuStrip = $trayMenu

function Show-MainWindow {
    $window.Show()
    $window.WindowState = "Normal"
    $window.Activate() | Out-Null
}

function Hide-ToTray {
    $window.Hide()
    $notifyIcon.ShowBalloonTip(2500, "TAB Save Manager", "Réduit dans la zone de notification. Double-clic sur l'icône pour rouvrir.", [System.Windows.Forms.ToolTipIcon]::Info)
}

$notifyIcon.Add_DoubleClick({ Show-MainWindow })
$miShow.Add_Click({ Show-MainWindow })
$script:ForceExit = $false
$miQuit.Add_Click({
    $script:ForceExit = $true
    $window.Close()
})

# ==============================================================================
# UTILITAIRES UI & LOGS
# ==============================================================================
function Write-Log {
    param([string]$Message)
    $time = Get-Date -Format "HH:mm:ss"
    $TxtLog.AppendText("[$time] $Message`r`n")
    $TxtLog.ScrollToEnd()
}

function Set-ActivePage {
    param([string]$PageName)
    $pages  = @{ Saves = $PageSaves; History = $PageHistory; Bin = $PageBin; Settings = $PageSettings }
    $navs   = @{ Saves = $NavSaves;  History = $NavHistory;  Bin = $NavBin;  Settings = $NavSettings }
    $titles = @{
        Saves    = "Mes Sauvegardes"
        History  = "Auto-Backup & Historique"
        Bin      = "Corbeille (Session en cours)"
        Settings = "Paramètres"
    }

    foreach ($k in $pages.Keys) {
        if ($k -eq $PageName) {
            $pages[$k].Visibility = "Visible"
            $navs[$k].Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#1F3A68")
            $navs[$k].Foreground = [System.Windows.Media.Brushes]::White
        } else {
            $pages[$k].Visibility = "Collapsed"
            $navs[$k].Background = [System.Windows.Media.Brushes]::Transparent
            $navs[$k].Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#9EA7B8")
        }
    }
    $TxtPageTitle.Text = $titles[$PageName]
}

function Invoke-LaunchGame {
    if ($script:GameExePath -and (Test-Path -LiteralPath $script:GameExePath)) {
        try {
            Start-Process -FilePath $script:GameExePath -WorkingDirectory (Split-Path -Path $script:GameExePath -Parent)
            Write-Log "Jeu lancé : $($script:GameExePath)"
            return
        }
        catch { Write-Log "Échec lancement jeu : $($_.Exception.Message)" }
    }
    else {
        $ans = [System.Windows.MessageBox]::Show("Exécutable TheyAreBillions.exe (GOG / Steam) non encore configuré.`r`nVeux-tu le sélectionner maintenant ?", "Jeu non trouvé", "YesNo", "Question")
        if ($ans -eq "Yes") {
            $ofd = New-Object System.Windows.Forms.OpenFileDialog
            $ofd.Filter = "TheyAreBillions.exe|TheyAreBillions.exe|Exécutables (*.exe)|*.exe"
            $ofd.Title  = "Sélectionner TheyAreBillions.exe (version GOG ou Steam)"
            if ($ofd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $script:GameExePath = $ofd.FileName
                $script:Config.GameExePath = $script:GameExePath
                Save-Config
                Update-SettingsUI
                Start-Process -FilePath $script:GameExePath -WorkingDirectory (Split-Path -Path $script:GameExePath -Parent)
                Write-Log "Jeu configuré et lancé : $($script:GameExePath)"
            }
        }
    }
}

function Invoke-KillGame {
    $procs = Get-Process -Name "TheyAreBillions" -ErrorAction SilentlyContinue
    if (-not $procs) {
        Write-Log "Arrêt d'urgence : TheyAreBillions.exe n'est pas en cours d'exécution."
        return
    }
    try {
        $procs | Stop-Process -Force -ErrorAction Stop
        Write-Log "[ARRÊT D'URGENCE] TheyAreBillions.exe fermé instantanément sans écraser la sauvegarde !"
        $notifyIcon.ShowBalloonTip(3000, "Arrêt d'urgence effectué", "TheyAreBillions.exe a été fermé avant l'écrasement de la sauvegarde.", [System.Windows.Forms.ToolTipIcon]::Warning)
        Update-GameStatus
    }
    catch {
        Write-Log "Impossible de tuer le processus : $($_.Exception.Message)"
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
                    Save-Config
                    Update-SettingsUI
                    Write-Log "Chemin du jeu détecté automatiquement : $($proc.Path)"
                }
            } catch { }
        }

        $script:GameWasRunning  = $true
        $script:GameClosedSince = $null
        $TxtGameStatus.Text = "ACTIF (ferme le jeu avant de restaurer)"
        $TxtGameStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#F85149")
    } else {
        if ($script:GameWasRunning -and $script:Config.CloseAfterGame) {
            if ($null -eq $script:GameClosedSince) {
                $script:GameClosedSince = Get-Date
                Write-Log "Jeu quitté détecté — fermeture automatique de l'outil dans 5 secondes..."
                $TxtGameStatus.Text = "Fermeture auto dans 5s..."
                $TxtGameStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#E3B341")
            }
            elseif (((Get-Date) - $script:GameClosedSince).TotalSeconds -ge 5) {
                $script:ForceExit = $true
                $window.Close()
                return
            }
        } else {
            $script:GameClosedSince = $null
            $TxtGameStatus.Text = "Jeu fermé (prêt)"
            $TxtGameStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#56D364")
        }
    }
}

function Update-SettingsUI {
    $TxtMinKB.Text                   = [string]$script:Config.MinKB
    $TxtMaxKeep.Text                 = [string]$script:Config.MaxKeep
    $ChkLaunchWithGame.IsChecked     = $script:Config.LaunchWithGame
    $ChkStartInTray.IsChecked        = $script:Config.StartInTray
    $ChkAutoStartBackup.IsChecked    = $script:Config.AutoStartBackup
    $ChkNotifyOnAutoBackup.IsChecked = $script:Config.NotifyOnAutoBackup
    $ChkCloseAfterGame.IsChecked     = $script:Config.CloseAfterGame
    $TxtSettingsSavesDir.Text        = $script:SavesDir
    $TxtGameExePath.Text             = if ($script:GameExePath) { $script:GameExePath } else { "Non détecté — clique sur Parcourir ou lance le jeu une fois" }
    $TxtGameEdition.Text             = Get-GameEditionLabel $script:GameExePath
    $TxtHistorySummary.Text          = "Seuils actifs : $($script:Config.MinKB) Ko min. | $($script:Config.MaxKeep) backups max (réglable dans Paramètres)"

    $installed = Test-Path -LiteralPath $script:StartupVbsPath
    if ($installed) {
        $TxtWatcherStatus.Text = "ACTIVE (l'outil s'ouvrira tout seul au lancement du jeu)"
        $TxtWatcherStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#56D364")
    } else {
        $TxtWatcherStatus.Text = "Désactivée (ouverture manuelle uniquement)"
        $TxtWatcherStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#8B949E")
    }
}

function Invoke-SafetyBackup {
    param([string]$Label = "Manuel", [string]$Note = "")
    if (-not (Test-Path -LiteralPath $script:BackupDir)) {
        New-Item -ItemType Directory -Path $script:BackupDir -Force | Out-Null
    }
    $stamp = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
    $dest  = Join-Path $script:BackupDir "${stamp}_${Label}"
    New-Item -ItemType Directory -Path $dest -Force | Out-Null

    $files = Get-ChildItem -LiteralPath $script:SavesDir -File -ErrorAction SilentlyContinue | Where-Object {
        $_.Extension -in ".zxsav", ".zxcheck", ".zxcampaign"
    }
    foreach ($f in $files) { Copy-Item -LiteralPath $f.FullName -Destination $dest -Force }

    if (-not [string]::IsNullOrWhiteSpace($Note)) {
        Set-Content -LiteralPath (Join-Path $dest "note.txt") -Value $Note -Encoding UTF8
    }

    Write-Log "Copie de sécurité créée : ${stamp}_${Label} ($($files.Count) fichiers)"
    return $dest
}

# ==============================================================================
# CHARGEMENT DES DONNÉES
# ==============================================================================
function Refresh-SavesList {
    Update-GameStatus
    $TxtSavesPath.Text = "Dossier : $($script:SavesDir)"

    $rows = New-Object System.Collections.ObjectModel.ObservableCollection[Object]
    if (-not (Test-Path -LiteralPath $script:SavesDir)) {
        Write-Log "ERREUR : Dossier introuvable ($($script:SavesDir))"
        $DgSaves.ItemsSource = $rows
        return
    }

    $files = Get-ChildItem -LiteralPath $script:SavesDir -File -ErrorAction SilentlyContinue | Where-Object {
        $_.Extension -in ".zxsav", ".zxcampaign"
    } | Sort-Object Name

    foreach ($f in $files) {
        $sizeKB  = [math]::Round($f.Length / 1KB, 1)
        $dateStr = $f.LastWriteTime.ToString("dd/MM/yyyy HH:mm")
        $chkPath = Join-Path $script:SavesDir ($f.BaseName + ".zxcheck")
        $hasChk  = Test-Path -LiteralPath $chkPath
        $chkText = if ($hasChk) { "OK ($((Get-Item -LiteralPath $chkPath).Length) o)" } else { "MANQUANT !" }

        $zipTest = Test-TabArchive -FilePath $f.FullName
        $zipText = if ($zipTest.Valid) { "Valide ($($zipTest.Entries.Count) élém.)" } else { "CORROMPUE" }

        $diag  = ""
        $color = "#E6EDF3"
        if (-not $zipTest.Valid -or -not $hasChk) {
            $diag  = if (-not $hasChk) { "Paire .zxcheck manquante" } else { "Archive corrompue" }
            $color = "#F85149"
        }
        elseif ($f.Extension -eq ".zxcampaign") {
            $diag  = "Carte de campagne (~)"
            $color = "#D2A8FF"
        }
        elseif ($sizeKB -lt $script:Config.MinKB) {
            $diag  = "Petite taille (défaite ou carte)"
            $color = "#E3B341"
        }
        else {
            $diag  = if ($f.BaseName -match '_Backup$') { "Backup mission valide" } else { "Mission en cours valide" }
            $color = "#56D364"
        }

        $rows.Add([PSCustomObject]@{
            Name        = $f.Name
            FullPath    = $f.FullName
            SizeText    = "$sizeKB Ko"
            DateText    = $dateStr
            CheckText   = $chkText
            ZipText     = $zipText
            DiagText    = $diag
            StatusColor = $color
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
            $typeText   = if ($isAuto) { "Auto-Backup" } else { "Manuel / Sécu" }
            $typeColor  = if ($isAuto) { "#56D364" } else { "#58A6FF" }
            $sizeKB     = [math]::Round($f.Length / 1KB, 1)

            $noteFile = Join-Path $parentDir "note.txt"
            $noteText = if (Test-Path -LiteralPath $noteFile) { (Get-Content -LiteralPath $noteFile -Raw -Encoding UTF8).Trim() } else { "" }

            $rows.Add([PSCustomObject]@{
                DateText   = $f.LastWriteTime.ToString("dd/MM/yyyy HH:mm:ss")
                TypeText   = $typeText
                TypeColor  = $typeColor
                FileName   = $f.Name
                SizeText   = "$sizeKB Ko"
                NoteText   = $noteText
                FolderName = $folderName
                FullPath   = $f.FullName
                ParentDir  = $parentDir
                BaseName   = $f.BaseName
            })
        }
    }

    $DgHistory.ItemsSource = $rows
    $NavHistory.Content = "  Auto-Backup & Historique ($($rows.Count))"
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
                if (-not $origName.ToLower().EndsWith($ext)) { $origFileName = $origName + $ext } else { $origFileName = $origName }

                $deletedDate = $recycleBin.GetDetailsOf($item, 2)
                $fileObj     = Get-Item -LiteralPath $actualPath -Force -ErrorAction SilentlyContinue
                $lengthBytes = if ($fileObj) { $fileObj.Length } else { 0 }
                $lastWrite   = if ($fileObj) { $fileObj.LastWriteTime.ToString("dd/MM/yyyy HH:mm") } else { "Inconnue" }
                $sizeText    = if ($ext -eq ".zxcheck") { "$lengthBytes o" } else { "$([math]::Round($lengthBytes / 1KB, 1)) Ko" }

                $zipInfo = "Fichier .zxcheck"
                if ($ext -in ".zxsav", ".zxcampaign") {
                    $test = Test-TabArchive -FilePath $actualPath
                    $zipInfo = if ($test.Valid) { "Valide ($($test.Entries.Count) élém.)" } else { "CORROMPUE" }
                }

                $rows.Add([PSCustomObject]@{
                    IsSelected       = $false
                    OriginalFileName = $origFileName
                    SizeText         = $sizeText
                    LastWriteTime    = $lastWrite
                    DeletedDate      = $deletedDate
                    ZipInfo          = $zipInfo
                    ActualPath       = $actualPath
                })
            }
        }
    }
    catch { Write-Log "Erreur lecture Corbeille : $($_.Exception.Message)" }

    $DgBin.ItemsSource = $rows
    $NavBin.Content = "  Corbeille ($($rows.Count))"
}

# --- Contrôle Auto-Backup ---
function Start-AutoBackup {
    if ($script:Watching) { return }
    $script:LastWrites = @{}
    Get-ChildItem -LiteralPath $script:SavesDir -Filter "*.zxsav" -File -ErrorAction SilentlyContinue | Where-Object {
        $_.BaseName -notmatch '_Backup$'
    } | ForEach-Object { $script:LastWrites[$_.FullName] = $_.LastWriteTimeUtc.Ticks }

    $script:Watching = $true
    $backupTimer.Start()
    $BtnToggleWatch.Content = "Arrêter l'Auto-Backup"
    $BtnToggleWatch.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#DA3633")
    $TxtWatchState.Text = "ACTIF (scan toutes les 5s)"
    $TxtWatchState.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#56D364")
    $TxtSidebarWatch.Text = "ACTIF (protection en cours)"
    $TxtSidebarWatch.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#56D364")
    Write-Log "Surveillance Auto-Backup démarrée."
}

function Stop-AutoBackup {
    if (-not $script:Watching) { return }
    $script:Watching = $false
    $backupTimer.Stop()
    $BtnToggleWatch.Content = "Démarrer l'Auto-Backup"
    $BtnToggleWatch.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#238636")
    $TxtWatchState.Text = "État : Arrêté"
    $TxtWatchState.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#8B949E")
    $TxtSidebarWatch.Text = "Arrêté"
    $TxtSidebarWatch.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#8B949E")
    Write-Log "Surveillance Auto-Backup arrêtée."
}

# ==============================================================================
# ÉVÉNEMENTS NAVIGATION & ACTIONS
# ==============================================================================
$NavSaves.Add_Click({ Set-ActivePage "Saves" })
$NavHistory.Add_Click({ Refresh-HistoryList; Set-ActivePage "History" })
$NavBin.Add_Click({ Set-ActivePage "Bin" })
$NavSettings.Add_Click({ Update-SettingsUI; Set-ActivePage "Settings" })

$BtnLaunchGame.Add_Click({ Invoke-LaunchGame })
$miLaunch.Add_Click({ Invoke-LaunchGame })
$BtnKillGame.Add_Click({ Invoke-KillGame })
$miKill.Add_Click({ Invoke-KillGame })
$BtnHideToTray.Add_Click({ Hide-ToTray })

$miBackup.Add_Click({
    Invoke-SafetyBackup -Label "Manuel" | Out-Null
    Refresh-HistoryList
    $notifyIcon.ShowBalloonTip(2500, "Backup manuel créé", "Tes sauvegardes ont été mises à l'abri.", [System.Windows.Forms.ToolTipIcon]::Info)
})

$BtnRefresh.Add_Click({
    Refresh-SavesList
    Refresh-HistoryList
    Refresh-RecycleBinList
    if (-not $script:GameExePath) { $script:GameExePath = Find-GameExe }
    Update-SettingsUI
    Write-Log "Interface actualisée."
})

$BtnOpenDir.Add_Click({ if (Test-Path -LiteralPath $script:SavesDir) { Start-Process explorer.exe $script:SavesDir } })
$BtnOpenBackups.Add_Click({
    if (-not (Test-Path -LiteralPath $script:BackupDir)) { New-Item -ItemType Directory -Path $script:BackupDir -Force | Out-Null }
    Start-Process explorer.exe $script:BackupDir
})
$BtnOpenAppDir.Add_Click({ Start-Process explorer.exe $PSScriptRoot })

$BtnManualBackup.Add_Click({
    $note = Show-NoteDialog -CurrentNote "" -TitleText "Sauvegarde manuelle — Ajouter une note (optionnel)"
    if ($null -eq $note) { return }
    Invoke-SafetyBackup -Label "Manuel" -Note $note | Out-Null
    Refresh-HistoryList
    [System.Windows.MessageBox]::Show("Sauvegarde manuelle créée ! Tu peux la restaurer en 1 clic dans 'Auto-Backup & Historique'.", "Sauvegarde créée", "OK", "Information") | Out-Null
})

function Get-SelectedProfile {
    $sel = $DgSaves.SelectedItem
    if (-not $sel) {
        [System.Windows.MessageBox]::Show("Clique d'abord sur une ligne dans le tableau des sauvegardes.", "Sélection requise", "OK", "Information") | Out-Null
        return $null
    }
    return (Get-ProfileNameFromFile $sel.Name)
}

$BtnSyncBackup.Add_Click({
    $p = Get-SelectedProfile
    if (-not $p) { return }
    $mainSav = Join-Path $script:SavesDir "$p.zxsav"
    $mainChk = Join-Path $script:SavesDir "$p.zxcheck"
    if (-not (Test-Path -LiteralPath $mainSav) -or -not (Test-Path -LiteralPath $mainChk)) {
        [System.Windows.MessageBox]::Show("Fichiers principaux $p.zxsav / .zxcheck introuvables.", "Erreur", "OK", "Error") | Out-Null
        return
    }
    Invoke-SafetyBackup -Label "Avant_Reparation" | Out-Null
    Copy-Item -LiteralPath $mainSav -Destination (Join-Path $script:SavesDir "${p}_Backup.zxsav") -Force
    Copy-Item -LiteralPath $mainChk -Destination (Join-Path $script:SavesDir "${p}_Backup.zxcheck") -Force
    Write-Log "Paire ${p}_Backup recréée à l'identique."
    Refresh-SavesList; Refresh-HistoryList
})

$BtnRestoreBackup.Add_Click({
    $p = Get-SelectedProfile
    if (-not $p) { return }
    $bakSav = Join-Path $script:SavesDir "${p}_Backup.zxsav"
    $bakChk = Join-Path $script:SavesDir "${p}_Backup.zxcheck"
    if (-not (Test-Path -LiteralPath $bakSav) -or -not (Test-Path -LiteralPath $bakChk)) {
        [System.Windows.MessageBox]::Show("Aucun fichier _Backup trouvé pour '$p' dans Saves.`r`nVérifie l'onglet 'Auto-Backup & Historique' ou la 'Corbeille'.", "Aucun _Backup", "OK", "Warning") | Out-Null
        return
    }
    $ans = [System.Windows.MessageBox]::Show("Annuler ta défaite pour '$p' en restaurant ${p}_Backup ?`r`n(Une copie de sécurité sera créée avant.)", "Confirmer", "YesNo", "Question")
    if ($ans -ne "Yes") { return }
    Invoke-SafetyBackup -Label "Avant_AnnulerDefaite" | Out-Null
    Copy-Item -LiteralPath $bakSav -Destination (Join-Path $script:SavesDir "$p.zxsav") -Force
    Copy-Item -LiteralPath $bakChk -Destination (Join-Path $script:SavesDir "$p.zxcheck") -Force
    Write-Log "Défaite annulée : '$p' restauré depuis _Backup."
    Refresh-SavesList; Refresh-HistoryList
})

$BtnRestoreCamp.Add_Click({
    $p = Get-SelectedProfile
    if (-not $p) { return }
    $campSav = Join-Path $script:SavesDir "$p~.zxcampaign"
    $campChk = Join-Path $script:SavesDir "$p~.zxcheck"
    if (-not (Test-Path -LiteralPath $campSav) -or -not (Test-Path -LiteralPath $campChk)) {
        [System.Windows.MessageBox]::Show("Fichiers de campagne $p~.zxcampaign / .zxcheck introuvables.", "Erreur", "OK", "Error") | Out-Null
        return
    }
    $ans = [System.Windows.MessageBox]::Show("Appliquer le Plan B pour '$p' ?`r`nCela revient sur la carte de campagne juste avant la mission.", "Confirmer Plan B", "YesNo", "Question")
    if ($ans -ne "Yes") { return }
    Invoke-SafetyBackup -Label "Avant_PlanB" | Out-Null
    Copy-Item -LiteralPath $campSav -Destination (Join-Path $script:SavesDir "$p.zxsav") -Force
    Copy-Item -LiteralPath $campChk -Destination (Join-Path $script:SavesDir "$p.zxcheck") -Force
    Copy-Item -LiteralPath $campSav -Destination (Join-Path $script:SavesDir "${p}_Backup.zxsav") -Force
    Copy-Item -LiteralPath $campChk -Destination (Join-Path $script:SavesDir "${p}_Backup.zxcheck") -Force
    Write-Log "Plan B appliqué : '$p' restauré sur la carte de campagne."
    Refresh-SavesList; Refresh-HistoryList
})

# --- Actions Historique (Restaurer / Note / Supprimer) ---
$BtnRefreshHistory.Add_Click({ Refresh-HistoryList })

$BtnRestoreHistory.Add_Click({
    $sel = $DgHistory.SelectedItem
    if (-not $sel) {
        [System.Windows.MessageBox]::Show("Sélectionne d'abord une sauvegarde dans le tableau d'historique.", "Sélection requise", "OK", "Information") | Out-Null
        return
    }
    $srcSav = $sel.FullPath
    $srcChk = Join-Path $sel.ParentDir ($sel.BaseName + ".zxcheck")
    if (-not (Test-Path -LiteralPath $srcChk)) {
        [System.Windows.MessageBox]::Show("Le fichier .zxcheck associé est introuvable dans ce backup.", "Paire incomplète", "OK", "Error") | Out-Null
        return
    }
    $ans = [System.Windows.MessageBox]::Show("Restaurer '$($sel.FileName)' du $($sel.DateText) ($($sel.SizeText)) dans Saves ?", "Restaurer depuis l'historique", "YesNo", "Question")
    if ($ans -ne "Yes") { return }

    Invoke-SafetyBackup -Label "Avant_RestoreHistorique" | Out-Null
    $p = $sel.BaseName
    Copy-Item -LiteralPath $srcSav -Destination (Join-Path $script:SavesDir "$p.zxsav") -Force
    Copy-Item -LiteralPath $srcChk -Destination (Join-Path $script:SavesDir "$p.zxcheck") -Force
    Copy-Item -LiteralPath $srcSav -Destination (Join-Path $script:SavesDir "${p}_Backup.zxsav") -Force
    Copy-Item -LiteralPath $srcChk -Destination (Join-Path $script:SavesDir "${p}_Backup.zxcheck") -Force
    Write-Log "Restauration 1 clic réussie : '$($sel.FileName)' ($($sel.DateText))."
    Refresh-SavesList; Refresh-HistoryList
    [System.Windows.MessageBox]::Show("Sauvegarde restaurée ! Tu peux cliquer sur 'Lancer le jeu'.", "Restauration réussie", "OK", "Information") | Out-Null
})

$BtnEditNote.Add_Click({
    $sel = $DgHistory.SelectedItem
    if (-not $sel) {
        [System.Windows.MessageBox]::Show("Sélectionne d'abord un backup dans la liste.", "Sélection requise", "OK", "Information") | Out-Null
        return
    }
    $newNote = Show-NoteDialog -CurrentNote $sel.NoteText -TitleText "Modifier la note du backup"
    if ($null -eq $newNote) { return }
    $noteFile = Join-Path $sel.ParentDir "note.txt"
    if ([string]::IsNullOrWhiteSpace($newNote)) {
        if (Test-Path -LiteralPath $noteFile) { Remove-Item -LiteralPath $noteFile -Force -ErrorAction SilentlyContinue }
    } else {
        Set-Content -LiteralPath $noteFile -Value $newNote -Encoding UTF8
    }
    Write-Log "Note mise à jour sur $($sel.FolderName)."
    Refresh-HistoryList
})

$BtnDeleteBackup.Add_Click({
    $sel = $DgHistory.SelectedItem
    if (-not $sel) {
        [System.Windows.MessageBox]::Show("Sélectionne d'abord un backup à supprimer.", "Sélection requise", "OK", "Information") | Out-Null
        return
    }
    $ans = [System.Windows.MessageBox]::Show("Supprimer définitivement le dossier de backup '$($sel.FolderName)' ?", "Confirmer la suppression", "YesNo", "Warning")
    if ($ans -ne "Yes") { return }
    try {
        Remove-Item -LiteralPath $sel.ParentDir -Recurse -Force -ErrorAction Stop
        Write-Log "Backup supprimé : $($sel.FolderName)"
        Refresh-HistoryList
    }
    catch { Write-Log "Erreur suppression backup : $($_.Exception.Message)" }
})

# --- Corbeille ---
$BtnScanBin.Add_Click({ Refresh-RecycleBinList })
$BtnToggleAllBin.Add_Click({
    $items = $DgBin.ItemsSource
    if (-not $items) { return }
    $anyUnchecked = $false
    foreach ($it in $items) { if (-not $it.IsSelected) { $anyUnchecked = $true; break } }
    foreach ($it in $items) { $it.IsSelected = $anyUnchecked }
    $DgBin.Items.Refresh()
})
$BtnRestoreBin.Add_Click({
    $items = @($DgBin.ItemsSource | Where-Object { $_.IsSelected })
    if ($items.Count -eq 0) {
        [System.Windows.MessageBox]::Show("Coche au moins un fichier à restaurer.", "Aucun fichier coché", "OK", "Information") | Out-Null
        return
    }
    $ans = [System.Windows.MessageBox]::Show("Restaurer $($items.Count) fichier(s) depuis la Corbeille vers Saves ?", "Confirmer", "YesNo", "Question")
    if ($ans -ne "Yes") { return }
    Invoke-SafetyBackup -Label "Avant_RestoreCorbeille" | Out-Null
    foreach ($it in $items) {
        $destPath = Join-Path $script:SavesDir $it.OriginalFileName
        try {
            Copy-Item -LiteralPath $it.ActualPath -Destination $destPath -Force
            (Get-Item -LiteralPath $destPath -Force).Attributes = 'Normal'
            Write-Log "Restauré depuis la Corbeille : $($it.OriginalFileName)"
        }
        catch { Write-Log "Échec restauration $($it.OriginalFileName) : $($_.Exception.Message)" }
    }
    Refresh-SavesList; Refresh-HistoryList
})

# --- Événements Paramètres ---
$ChkLaunchWithGame.Add_Click({ Set-LaunchWithGame -Enable ([bool]$ChkLaunchWithGame.IsChecked); Update-SettingsUI })
$ChkStartInTray.Add_Click({ $script:Config.StartInTray = [bool]$ChkStartInTray.IsChecked; Save-Config })
$ChkAutoStartBackup.Add_Click({ $script:Config.AutoStartBackup = [bool]$ChkAutoStartBackup.IsChecked; Save-Config })
$ChkNotifyOnAutoBackup.Add_Click({ $script:Config.NotifyOnAutoBackup = [bool]$ChkNotifyOnAutoBackup.IsChecked; Save-Config })
$ChkCloseAfterGame.Add_Click({ $script:Config.CloseAfterGame = [bool]$ChkCloseAfterGame.IsChecked; Save-Config })

$BtnAutoDetectGame.Add_Click({
    $detected = Find-GameExe
    if ($detected) {
        $script:GameExePath = $detected
        $script:Config.GameExePath = $detected
        Save-Config
        Update-SettingsUI
        Write-Log "Jeu détecté : $detected ($(Get-GameEditionLabel $detected))"
    } else {
        [System.Windows.MessageBox]::Show("TheyAreBillions.exe n'a pas été trouvé automatiquement.`r`nUtilise 'Parcourir...' pour le pointer, ou lance le jeu une fois pendant que l'outil est ouvert.", "Auto-détection", "OK", "Information") | Out-Null
    }
})

$BtnBrowseGame.Add_Click({
    $ofd = New-Object System.Windows.Forms.OpenFileDialog
    $ofd.Filter = "TheyAreBillions.exe|TheyAreBillions.exe|Exécutables (*.exe)|*.exe"
    $ofd.Title  = "Sélectionner TheyAreBillions.exe (version GOG ou Steam)"
    if ($ofd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $script:GameExePath = $ofd.FileName
        $script:Config.GameExePath = $script:GameExePath
        Save-Config
        Update-SettingsUI
        Write-Log "Exécutable du jeu configuré : $($script:GameExePath)"
    }
})

$BtnChangeDir.Add_Click({
    $fbd = New-Object System.Windows.Forms.FolderBrowserDialog
    $fbd.SelectedPath = $script:SavesDir
    $fbd.Description = "Sélectionne le dossier Saves de They Are Billions"
    if ($fbd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $script:SavesDir = $fbd.SelectedPath
        $script:Config.SavesDir = $script:SavesDir
        Save-Config
        Update-SettingsUI; Refresh-SavesList
    }
})

$BtnSaveSettings.Add_Click({
    $vMin = 25; if ([int]::TryParse($TxtMinKB.Text, [ref]$vMin) -and $vMin -gt 0) { $script:Config.MinKB = $vMin }
    $vMax = 15; if ([int]::TryParse($TxtMaxKeep.Text, [ref]$vMax) -and $vMax -gt 0) { $script:Config.MaxKeep = $vMax }
    Save-Config
    Update-SettingsUI; Refresh-SavesList
    Write-Log "Paramètres enregistrés."
    [System.Windows.MessageBox]::Show("Paramètres enregistrés !", "Paramètres", "OK", "Information") | Out-Null
})

$BtnResetSettings.Add_Click({
    $ans = [System.Windows.MessageBox]::Show("Réinitialiser tous les paramètres par défaut ?", "Réinitialiser", "YesNo", "Question")
    if ($ans -ne "Yes") { return }
    Set-LaunchWithGame -Enable $false
    $script:SavesDir    = Get-InitialSavesDirectory
    $script:GameExePath = Find-GameExe
    $script:Config.SavesDir           = $script:SavesDir
    $script:Config.GameExePath        = $script:GameExePath
    $script:Config.MinKB              = 25
    $script:Config.MaxKeep            = 15
    $script:Config.AutoStartBackup    = $true
    $script:Config.LaunchWithGame     = $false
    $script:Config.CloseAfterGame     = $false
    $script:Config.StartInTray        = $true
    $script:Config.NotifyOnAutoBackup = $true
    Save-Config
    Update-SettingsUI; Refresh-SavesList
    Write-Log "Paramètres réinitialisés par défaut."
})

# --- Timer 1 : État du jeu en direct + Auto-détection GOG/Steam + Fermeture auto ---
$statusTimer = New-Object System.Windows.Threading.DispatcherTimer
$statusTimer.Interval = [TimeSpan]::FromSeconds(2)
$statusTimer.Add_Tick({ Update-GameStatus })
$statusTimer.Start()

# --- Timer 2 : Auto-Backup toutes les 5 secondes ---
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
        $key = $f.FullName
        $mtime = $f.LastWriteTimeUtc.Ticks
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
                    Write-Log "Auto-Backup OK : $($f.Name) ($sizeKB Ko)"

                    if ($script:Config.NotifyOnAutoBackup) {
                        $notifyIcon.ShowBalloonTip(2500, "Auto-Backup réussi", "$($f.Name) ($sizeKB Ko) mis à l'abri.", [System.Windows.Forms.ToolTipIcon]::Info)
                    }

                    $oldDirs = Get-ChildItem -LiteralPath $autoDir -Directory | Sort-Object CreationTime -Descending | Select-Object -Skip $maxKeep
                    foreach ($od in $oldDirs) { Remove-Item -LiteralPath $od.FullName -Recurse -Force -ErrorAction SilentlyContinue }
                    Refresh-HistoryList
                }
            }
        }
    }
})

$BtnToggleWatch.Add_Click({
    if (-not $script:Watching) { Start-AutoBackup } else { Stop-AutoBackup }
})

# ==============================================================================
# INITIALISATION
# ==============================================================================
Update-SettingsUI
Refresh-SavesList
Refresh-HistoryList
Refresh-RecycleBinList

if ($script:Config.AutoStartBackup) {
    Start-AutoBackup
}



$app = [System.Windows.Application]::Current
if (-not $app) {
    $app = New-Object System.Windows.Application
}
$app.ShutdownMode = [System.Windows.ShutdownMode]::OnExplicitShutdown

$window.Add_Closing({
    param($s, $e)
    if ($script:ForceExit) {
        $app.Shutdown()
    } else {
        # Clic sur la croix X -> ferme proprement l'application
        $app.Shutdown()
    }
})

try {
    if ($AutoLaunched -and $script:Config.StartInTray) {
        $notifyIcon.ShowBalloonTip(3000, "TAB Save Manager actif", "Protection Auto-Backup active en arrière-plan (clic droit sur l'icône zombie).", [System.Windows.Forms.ToolTipIcon]::Info)
    } else {
        $window.Show()
    }
    [void]$app.Run()
}
finally {
    $statusTimer.Stop()
    $backupTimer.Stop()
    $notifyIcon.Visible = $false
    $notifyIcon.Dispose()
    if ($uiMutex) {
        $uiMutex.ReleaseMutex()
        $uiMutex.Dispose()
    }
}
