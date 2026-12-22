' Doubao Desktop Pet - launcher (no console window)
Option Explicit
Dim fso, sh, here, ps1
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
here = fso.GetParentFolderName(WScript.ScriptFullName)
ps1 = here & "\pet.ps1"
If Not fso.FileExists(ps1) Then
  MsgBox "pet.ps1 not found. Keep all files in the same folder.", 48, "Desktop Pet"
  WScript.Quit
End If
sh.CurrentDirectory = here
sh.Run "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & ps1 & """", 0, False
