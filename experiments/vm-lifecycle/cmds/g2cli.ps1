Get-CimInstance Win32_Process -Filter "Name='arad_client_starter.exe'" | ForEach-Object { "CMDLINE=" + $_.CommandLine }
