Get-CimInstance Win32_Process -Filter "Name='arad-control.exe'" | ForEach-Object { "ARGS: " + $_.CommandLine; "CWD-par: " + (Get-Process -Id $_.ProcessId -EA SilentlyContinue).Path }
