# Install.ps1 - Registra "Add Note" no menu de contexto da area de trabalho,
# configura autostart e (opcional) restaura o menu classico do Windows 11.
#
# Uso:
#   powershell -ExecutionPolicy Bypass -File .\Install.ps1
#   powershell -ExecutionPolicy Bypass -File .\Install.ps1 -KeepWin11Menu
#
# -KeepWin11Menu : NAO mexe no menu novo do Win11. Nesse caso "Add Note"
#   vai aparecer apenas dentro de "Mostrar mais opcoes" (Shift+F10 / Shift+RightClick).

param(
    [switch]$KeepWin11Menu
)

$ErrorActionPreference = 'Stop'

$root = $PSScriptRoot
$ps1  = Join-Path $root 'DesktopNotes.ps1'
$vbs  = Join-Path $root 'Hidden.vbs'

if (-not (Test-Path $ps1)) { throw "Nao achei DesktopNotes.ps1 em $ps1" }
if (-not (Test-Path $vbs)) { throw "Nao achei Hidden.vbs em $vbs" }

Write-Host ""
Write-Host "  Desktop Notes - Instalador" -ForegroundColor Cyan
Write-Host "  ==========================" -ForegroundColor Cyan
Write-Host ""
Write-Host "  Script  : $ps1"
Write-Host "  Launcher: $vbs"
Write-Host ""

# ----------------------------------------------------------------------------
# 1) Menu de contexto (clique direito na area de trabalho)
# ----------------------------------------------------------------------------
$shellKey = 'HKCU:\Software\Classes\DesktopBackground\Shell\01_AddDesktopNote'
$cmdKey   = "$shellKey\command"

if (-not (Test-Path $shellKey)) { New-Item -Path $shellKey -Force | Out-Null }
if (-not (Test-Path $cmdKey))   { New-Item -Path $cmdKey   -Force | Out-Null }

# (Default) value = texto exibido no menu
Set-Item -Path $shellKey -Value 'Add Note'
# Position=Top forca aparecer no topo
New-ItemProperty -Path $shellKey -Name 'Position' -Value 'Top' -PropertyType String -Force | Out-Null
# Icone (notepad)
New-ItemProperty -Path $shellKey -Name 'Icon' -Value "$env:SystemRoot\System32\notepad.exe,0" -PropertyType String -Force | Out-Null

$cmdValue = "wscript.exe `"$vbs`" `"$ps1`" -AddNote"
Set-Item -Path $cmdKey -Value $cmdValue

Write-Host "[OK] Menu de contexto registrado." -ForegroundColor Green

# ----------------------------------------------------------------------------
# 2) Autostart (HKCU Run)
# ----------------------------------------------------------------------------
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$startCmd = "wscript.exe `"$vbs`" `"$ps1`" -Background"
New-ItemProperty -Path $runKey -Name 'DesktopNotes' -Value $startCmd -PropertyType String -Force | Out-Null

Write-Host "[OK] Autostart configurado." -ForegroundColor Green

# ----------------------------------------------------------------------------
# 3) Restaurar menu classico do Win11 (para Add Note aparecer direto)
# ----------------------------------------------------------------------------
if (-not $KeepWin11Menu) {
    $clsidKey = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32'
    if (-not (Test-Path $clsidKey)) {
        New-Item -Path $clsidKey -Force | Out-Null
    }
    Set-Item -Path $clsidKey -Value ''
    Write-Host "[OK] Menu de contexto classico do Win11 restaurado." -ForegroundColor Green
    Write-Host "     (para reverter: rode Uninstall.ps1 ou apague a chave CLSID acima)" -ForegroundColor DarkGray

    # Reinicia explorer para o menu classico fazer efeito imediato
    try {
        Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 800
        if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) {
            Start-Process explorer.exe
        }
        Write-Host "[OK] Explorer reiniciado." -ForegroundColor Green
    } catch {
        Write-Host "[!] Falha ao reiniciar Explorer. Faca logoff/login para aplicar." -ForegroundColor Yellow
    }
} else {
    Write-Host "[--] Menu novo do Win11 mantido. 'Add Note' vai aparecer em 'Mostrar mais opcoes'." -ForegroundColor Yellow
}

# ----------------------------------------------------------------------------
# 4) Sobe a instancia em background imediatamente
# ----------------------------------------------------------------------------
# Mata instancia anterior, se existir
$shutdownFile = Join-Path $env:APPDATA 'DesktopNotes\.shutdown'
if (Test-Path (Split-Path $shutdownFile)) {
    Set-Content -Path $shutdownFile -Value 'shutdown' -Encoding ascii -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1
}

Start-Process -FilePath 'wscript.exe' -ArgumentList "`"$vbs`" `"$ps1`" -Background" -WindowStyle Hidden
Write-Host "[OK] Aplicativo iniciado em background." -ForegroundColor Green

Write-Host ""
Write-Host "Instalacao concluida." -ForegroundColor Cyan
Write-Host "  - Clique direito na area de trabalho -> 'Add Note'"
Write-Host "  - As anotacoes ficam em: $env:APPDATA\DesktopNotes\notes.json"
Write-Host "  - Para sair: clique no ICONE NA TRAY -> Sair"
Write-Host "  - Para desinstalar: rode Uninstall.ps1"
Write-Host ""
