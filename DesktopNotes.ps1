param(
    [switch]$AddNote,
    [switch]$Background,
    [switch]$InitialNote
)

$ErrorActionPreference = 'Stop'
$ScriptRoot = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$VbsLauncher = Join-Path $ScriptRoot 'Hidden.vbs'

$NotesDir   = Join-Path $env:APPDATA 'DesktopNotes'
$NotesFile  = Join-Path $NotesDir 'notes.json'
$TriggerFile = Join-Path $NotesDir '.trigger'
$ShutdownFile = Join-Path $NotesDir '.shutdown'
if (-not (Test-Path $NotesDir)) { New-Item -ItemType Directory -Path $NotesDir -Force | Out-Null }

$mutexName = "Local\DesktopNotes_$($env:USERNAME)"
$mutex = New-Object System.Threading.Mutex($false, $mutexName)

# ==========================================================================
# MODO -AddNote : invocado pelo menu de contexto. Se ja existe instancia
# rodando, dispara trigger; caso contrario, sobe instancia em background
# pedindo a primeira nota.
# ==========================================================================
if ($AddNote -and -not $Background) {
    $acquired = $false
    try { $acquired = $mutex.WaitOne(0) } catch { $acquired = $false }

    if ($acquired) {
        try { $mutex.ReleaseMutex() } catch {}
        Start-Process -FilePath 'wscript.exe' `
            -ArgumentList "`"$VbsLauncher`" `"$($MyInvocation.MyCommand.Path)`" -Background -InitialNote" `
            -WindowStyle Hidden
    } else {
        # Instancia existente -> trigger
        Set-Content -Path $TriggerFile -Value ([guid]::NewGuid().ToString()) -Encoding ascii -Force
    }
    exit 0
}

# ==========================================================================
# MODO -Background : a instancia real, com janelas WPF e tray icon.
# ==========================================================================

# Single-instance enforcement
$acquired = $false
try { $acquired = $mutex.WaitOne(0) } catch { $acquired = $false }
if (-not $acquired) {
    if ($InitialNote) {
        Set-Content -Path $TriggerFile -Value ([guid]::NewGuid().ToString()) -Encoding ascii -Force
    }
    exit 0
}

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$script:NotesList = @{}
$script:Saving = $false
$script:LastTriggerWrite = if (Test-Path $TriggerFile) { (Get-Item $TriggerFile).LastWriteTimeUtc } else { [DateTime]::MinValue }
if (Test-Path $ShutdownFile) { Remove-Item $ShutdownFile -Force -ErrorAction SilentlyContinue }

function Save-AllNotes {
    if ($script:Saving) { return }
    $script:Saving = $true
    try {
        $list = @()
        foreach ($id in @($script:NotesList.Keys)) {
            $entry = $script:NotesList[$id]
            if ($null -eq $entry -or $null -eq $entry.Window) { continue }
            $w = $entry.Window
            $list += [PSCustomObject]@{
                id     = $id
                text   = $entry.TextBox.Text
                left   = [double]$w.Left
                top    = [double]$w.Top
                width  = [double]$w.Width
                height = [double]$w.Height
                color  = $entry.Color
            }
        }
        $json = $list | ConvertTo-Json -Depth 4
        if ($null -eq $json) { $json = '[]' }
        # Garante array mesmo com 1 nota
        if ($list.Count -eq 1) { $json = "[$json]" }
        if ($list.Count -eq 0) { $json = '[]' }
        Set-Content -Path $NotesFile -Value $json -Encoding utf8 -Force
    } finally {
        $script:Saving = $false
    }
}

function Load-Notes {
    if (-not (Test-Path $NotesFile)) { return @() }
    try {
        $raw = Get-Content $NotesFile -Raw -Encoding utf8
        if ([string]::IsNullOrWhiteSpace($raw)) { return @() }
        $parsed = $raw | ConvertFrom-Json
        if ($null -eq $parsed) { return @() }
        if ($parsed -is [array]) { return $parsed }
        return @($parsed)
    } catch {
        return @()
    }
}

[xml]$NoteXaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Desktop Note"
        WindowStyle="None" ResizeMode="CanResizeWithGrip" ShowInTaskbar="False"
        AllowsTransparency="True" Background="Transparent"
        Width="260" Height="240" MinWidth="160" MinHeight="120" Topmost="False">
  <Border Name="OuterBorder" CornerRadius="6" BorderThickness="1" BorderBrush="#FFA8A29E" Background="#FFD6D3D1">
    <Border.Effect>
      <DropShadowEffect BlurRadius="14" ShadowDepth="2" Opacity="0.35"/>
    </Border.Effect>
    <Grid>
      <Grid.RowDefinitions>
        <RowDefinition Height="30"/>
        <RowDefinition Height="*"/>
      </Grid.RowDefinitions>
      <Border Name="Header" Grid.Row="0" Background="#FF44403C" CornerRadius="5,5,0,0">
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="*"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
          </Grid.ColumnDefinitions>
          <TextBlock Text="  Note" Foreground="#FFE5E7EB" FontWeight="SemiBold" Padding="6,0,0,0" VerticalAlignment="Center" FontSize="12" FontFamily="Segoe UI"/>
          <Button Name="BtnColor" Grid.Column="1" Width="26" Height="26" Margin="0,2" Content="◐" Background="Transparent" BorderThickness="0" FontWeight="Bold" Foreground="#FFE5E7EB" Cursor="Hand" ToolTip="Trocar cor"/>
          <Button Name="BtnAdd"   Grid.Column="2" Width="26" Height="26" Margin="0,2" Content="+" Background="Transparent" BorderThickness="0" FontWeight="Bold" Foreground="#FFE5E7EB" FontSize="14" Cursor="Hand" ToolTip="Nova anotacao"/>
          <Button Name="BtnClose" Grid.Column="3" Width="26" Height="26" Margin="0,2,4,0" Content="✕" Background="Transparent" BorderThickness="0" Foreground="#FFE5E7EB" FontWeight="Bold" Cursor="Hand" ToolTip="Apagar anotacao"/>
        </Grid>
      </Border>
      <TextBox Name="TxtNote" Grid.Row="1" Background="Transparent" BorderThickness="0"
               TextWrapping="Wrap" AcceptsReturn="True" Padding="10" FontSize="14"
               VerticalScrollBarVisibility="Auto" FontFamily="Segoe UI" Foreground="#FF1F2937"/>
    </Grid>
  </Border>
</Window>
"@

$Colors = @(
    @{ Bg = '#FFD6D3D1'; Header = '#FF44403C' },  # taupe / sepia (padrao - executive)
    @{ Bg = '#FFE5E7EB'; Header = '#FF374151' },  # grafite claro
    @{ Bg = '#FFD1D5DB'; Header = '#FF1F2937' },  # grafite medio
    @{ Bg = '#FFCBD5E1'; Header = '#FF334155' },  # azul ardosia (slate)
    @{ Bg = '#FFDBEAFE'; Header = '#FF1E3A8A' },  # azul corporativo
    @{ Bg = '#FFE5E5E5'; Header = '#FF262626' }   # carvao
)

function Find-ColorIndex([string]$bg) {
    for ($i = 0; $i -lt $Colors.Count; $i++) {
        if ($Colors[$i].Bg -eq $bg) { return $i }
    }
    return 0
}

function New-NoteWindow {
    param(
        [string]$Id    = ([guid]::NewGuid().ToString()),
        [string]$Text  = '',
        $Left  = $null,
        $Top   = $null,
        $Width = $null,
        $Height= $null,
        [string]$Color = '#FFD6D3D1'
    )

    $reader = New-Object System.Xml.XmlNodeReader $NoteXaml
    $window = [Windows.Markup.XamlReader]::Load($reader)

    if ($null -ne $Width)  { $window.Width  = [double]$Width }
    if ($null -ne $Height) { $window.Height = [double]$Height }

    if ($null -ne $Left -and $null -ne $Top) {
        $window.WindowStartupLocation = 'Manual'
        $window.Left = [double]$Left
        $window.Top  = [double]$Top
    } else {
        $window.WindowStartupLocation = 'Manual'
        $rand = [System.Random]::new()
        $screen = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $window.Left = $screen.Left + 80 + $rand.Next(0, [Math]::Max(1, $screen.Width - 400))
        $window.Top  = $screen.Top  + 80 + $rand.Next(0, [Math]::Max(1, $screen.Height - 400))
    }

    $outer    = $window.FindName('OuterBorder')
    $header   = $window.FindName('Header')
    $txt      = $window.FindName('TxtNote')
    $btnClose = $window.FindName('BtnClose')
    $btnAdd   = $window.FindName('BtnAdd')
    $btnColor = $window.FindName('BtnColor')

    $txt.Text = $Text

    # aplicar cor
    $idx = Find-ColorIndex $Color
    $outer.Background  = (New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.ColorConverter]::ConvertFromString($Colors[$idx].Bg)))
    $header.Background = (New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.ColorConverter]::ConvertFromString($Colors[$idx].Header)))

    $entry = [pscustomobject]@{
        Window   = $window
        TextBox  = $txt
        Color    = $Colors[$idx].Bg
        SaveTimer= $null
    }
    $script:NotesList[$Id] = $entry

    $saveTimer = New-Object System.Windows.Threading.DispatcherTimer
    $saveTimer.Interval = [TimeSpan]::FromMilliseconds(600)
    $saveTimer.Tag = $Id
    $saveTimer.Add_Tick({
        param($sender, $e)
        $sender.Stop()
        Save-AllNotes
    })
    $entry.SaveTimer = $saveTimer

    # arrastar pela header
    $header.Add_MouseLeftButtonDown({
        param($s, $e)
        try { $window.DragMove() } catch {}
    }.GetNewClosure())

    $txt.Add_TextChanged({
        $saveTimer.Stop(); $saveTimer.Start()
    }.GetNewClosure())

    $window.Add_LocationChanged({
        $saveTimer.Stop(); $saveTimer.Start()
    }.GetNewClosure())

    $window.Add_SizeChanged({
        $saveTimer.Stop(); $saveTimer.Start()
    }.GetNewClosure())

    $btnClose.Add_Click({
        $r = [System.Windows.MessageBox]::Show($window, 'Apagar esta anotacao?', 'Confirmar', 'YesNo', 'Question')
        if ($r -eq 'Yes') {
            if ($script:NotesList.ContainsKey($Id)) { $script:NotesList.Remove($Id) }
            $window.Close()
            Save-AllNotes
        }
    }.GetNewClosure())

    $btnAdd.Add_Click({
        $w = New-NoteWindow
        $w.Show()
        Save-AllNotes
    }.GetNewClosure())

    $btnColor.Add_Click({
        $cur = Find-ColorIndex $entry.Color
        $next = ($cur + 1) % $Colors.Count
        $entry.Color = $Colors[$next].Bg
        $outer.Background  = (New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.ColorConverter]::ConvertFromString($Colors[$next].Bg)))
        $header.Background = (New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.ColorConverter]::ConvertFromString($Colors[$next].Header)))
        Save-AllNotes
    }.GetNewClosure())

    return $window
}

# Carrega notas existentes
$saved = Load-Notes
foreach ($n in $saved) {
    try {
        $w = New-NoteWindow -Id $n.id -Text $n.text -Left $n.left -Top $n.top -Width $n.width -Height $n.height -Color $n.color
        $w.Show()
    } catch {}
}

# Cria nota inicial se foi pedida
if ($InitialNote) {
    $w = New-NoteWindow
    $w.Show()
    $w.Activate()
    Save-AllNotes
}

# Tray icon (System.Windows.Forms.NotifyIcon)
$tray = New-Object System.Windows.Forms.NotifyIcon
try {
    $iconPath = "$env:SystemRoot\System32\imageres.dll"
    $extracted = [System.Drawing.Icon]::ExtractAssociatedIcon("$env:SystemRoot\System32\notepad.exe")
    if ($extracted) { $tray.Icon = $extracted } else { $tray.Icon = [System.Drawing.SystemIcons]::Information }
} catch {
    $tray.Icon = [System.Drawing.SystemIcons]::Information
}
$tray.Text = 'Desktop Notes'
$tray.Visible = $true

$ctx = New-Object System.Windows.Forms.ContextMenuStrip
$miAdd = $ctx.Items.Add('Nova anotacao')
$miAdd.Add_Click({
    $w = New-NoteWindow
    $w.Show()
    $w.Activate()
    Save-AllNotes
})
$miShow = $ctx.Items.Add('Mostrar todas')
$miShow.Add_Click({
    foreach ($id in $script:NotesList.Keys) {
        $w = $script:NotesList[$id].Window
        if ($w) { $w.Show(); $w.Activate() }
    }
})
[void]$ctx.Items.Add('-')
$miExit = $ctx.Items.Add('Sair')
$miExit.Add_Click({
    Save-AllNotes
    $tray.Visible = $false
    [System.Windows.Application]::Current.Shutdown()
})
$tray.ContextMenuStrip = $ctx

# Polling do trigger e shutdown files
$pollTimer = New-Object System.Windows.Threading.DispatcherTimer
$pollTimer.Interval = [TimeSpan]::FromMilliseconds(450)
$pollTimer.Add_Tick({
    # shutdown
    if (Test-Path $ShutdownFile) {
        try { Remove-Item $ShutdownFile -Force -ErrorAction SilentlyContinue } catch {}
        Save-AllNotes
        $tray.Visible = $false
        [System.Windows.Application]::Current.Shutdown()
        return
    }
    # add note trigger
    if (Test-Path $TriggerFile) {
        try {
            $mt = (Get-Item $TriggerFile).LastWriteTimeUtc
            if ($mt -gt $script:LastTriggerWrite) {
                $script:LastTriggerWrite = $mt
                $w = New-NoteWindow
                $w.Show()
                $w.Activate()
                Save-AllNotes
            }
        } catch {}
    }
})
$pollTimer.Start()

# Salvar e sair em logoff/shutdown
[Microsoft.Win32.SystemEvents]::add_SessionEnding({
    Save-AllNotes
    [System.Windows.Application]::Current.Shutdown()
})

$app = New-Object System.Windows.Application
$app.ShutdownMode = [System.Windows.ShutdownMode]::OnExplicitShutdown
[void]$app.Run()

try { $tray.Visible = $false; $tray.Dispose() } catch {}
try { $mutex.ReleaseMutex() } catch {}
try { $mutex.Dispose() } catch {}
