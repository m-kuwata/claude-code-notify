Set shell = CreateObject("WScript.Shell")

Do
    shell.Run "powershell -ExecutionPolicy Bypass -File ""REMOVED_PATH/log-watch.ps1""", 0, True
    WScript.Sleep 3000
Loop

