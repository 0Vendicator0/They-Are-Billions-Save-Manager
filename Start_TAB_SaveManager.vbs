Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
ps1 = dir & "\app\TAB_SaveManager.ps1"
If Not fso.FileExists(ps1) Then
    ps1 = dir & "\TAB_SaveManager.ps1"
End If
extraArgs = ""
If WScript.Arguments.Count > 0 Then
    If LCase(WScript.Arguments(0)) = "/auto" Then
        extraArgs = " -AutoLaunched"
    End If
End If
shell.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File """ & ps1 & """" & extraArgs, 0, False
