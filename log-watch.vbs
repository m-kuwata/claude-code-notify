Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)

Do
    shell.Run "powershell -ExecutionPolicy Bypass -File """ & scriptDir & "\log-watch.ps1""", 0, True
    WScript.Sleep 3000
Loop

