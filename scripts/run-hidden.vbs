If WScript.Arguments.Count = 0 Then WScript.Quit 1
Dim shell, scriptPath, extraArgs, i, cmd
Set shell = CreateObject("WScript.Shell")
scriptPath = WScript.Arguments(0)
extraArgs = ""
For i = 1 To WScript.Arguments.Count - 1
  extraArgs = extraArgs & " """ & WScript.Arguments(i) & """"
Next
cmd = "powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & scriptPath & """" & extraArgs
shell.Run cmd, 0, False
