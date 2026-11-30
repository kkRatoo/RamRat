' Abre o Auto Otimizador pela tarefa agendada (inicia JA como administrador)
' Se a tarefa nao existir, cai no modo normal (Iniciar.vbs).
Dim sh, fso, dir, rc
Set sh  = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
dir = fso.GetParentFolderName(WScript.ScriptFullName)

rc = sh.Run("schtasks.exe /Run /TN ""Auto Otimizador - Elliot""", 0, True)

If rc <> 0 Then
    sh.Run "wscript.exe """ & dir & "\Iniciar.vbs""", 0, False
End If
