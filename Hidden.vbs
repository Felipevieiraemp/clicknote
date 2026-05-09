' Hidden.vbs - Launcher silencioso para PowerShell (sem janela de console)
' Uso: wscript.exe Hidden.vbs <caminho-do-script.ps1> [args...]

If WScript.Arguments.Count < 1 Then
    WScript.Quit 1
End If

Dim sh, ps1Path, extra, i, cmd
Set sh = CreateObject("WScript.Shell")
ps1Path = WScript.Arguments(0)
extra = ""

For i = 1 To WScript.Arguments.Count - 1
    extra = extra & " """ & WScript.Arguments(i) & """"
Next

cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & ps1Path & """" & extra

' 0 = janela oculta, False = nao espera terminar
sh.Run cmd, 0, False
