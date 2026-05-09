# Uninstall.ps1 - Remove tudo que o Install.ps1 criou.
# As notas em %APPDATA%\DesktopNotes\ NAO sao apagadas (preserva conteudo).

param(
    [switch]$AlsoDeleteNotes,
    [switch]$RestoreWin11Menu
)

$ErrorActionPreference = 'Continue'

Write-Host ""
Write-Host "  Desktop Notes - Desinstalador" -ForegroundColor Cyan
Write-Host "  =============================" -ForegroundColor Cyan
Write-Host ""

# 1) Pede para a instancia rodando se desligar
$NotesDir = Join-Path $env:APPDATA 'DesktopNotes'
$shutdownFile = Join-Path $NotesDir '.shutdown'
if (Test-Path $NotesDir) {
    Set-Content -Path $shutdownFile -Value 'shutdown' -Encoding ascii -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1
}

# 2) Remove menu de contexto
$shellKey = 'HKCU:\Software\Classes\DesktopBackground\Shell\01_AddDesktopNote'
if (Test-Path $shellKey) {
    Remove-Item -Path $shellKey -Recurse -Force
    Write-Host "[OK] Menu de contexto removido." -ForegroundColor Green
} else {
    Write-Host "[--] Menu de contexto nao estava registrado." -ForegroundColor DarkGray
}

# 3) Remove autostart
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
if (Get-ItemProperty -Path $runKey -Name 'DesktopNotes' -ErrorAction SilentlyContinue) {
    Remove-ItemProperty -Path $runKey -Name 'DesktopNotes' -Force
    Write-Host "[OK] Autostart removido." -ForegroundColor Green
} else {
    Write-Host "[--] Autostart nao estava configurado." -ForegroundColor DarkGray
}

# 4) Restaura menu novo do Win11 (se -RestoreWin11Menu, padrao)
$clsidKey = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'
if ($RestoreWin11Menu -or -not $PSBoundParameters.ContainsKey('RestoreWin11Menu')) {
    if (Test-Path $clsidKey) {
        Remove-Item -Path $clsidKey -Recurse -Force
        Write-Host "[OK] Menu novo do Win11 restaurado." -ForegroundColor Green
        try {
            Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 800
            if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) {
                Start-Process explorer.exe
            }
        } catch {}
    }
}

# 5) Apaga notas (opcional)
if ($AlsoDeleteNotes -and (Test-Path $NotesDir)) {
    Remove-Item -Path $NotesDir -Recurse -Force
    Write-Host "[OK] Notas apagadas em $NotesDir" -ForegroundColor Green
} else {
    Write-Host "[--] Notas preservadas em $NotesDir" -ForegroundColor DarkGray
    Write-Host "     (use -AlsoDeleteNotes para tambem apagar o conteudo)"
}

Write-Host ""
Write-Host "Desinstalacao concluida." -ForegroundColor Cyan
Write-Host ""
