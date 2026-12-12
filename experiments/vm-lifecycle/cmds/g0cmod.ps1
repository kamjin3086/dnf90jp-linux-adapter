if (Test-Path C:\MOD) { Get-ChildItem C:\MOD | Select -First 5 Name; "ISLINK: " + ((Get-Item C:\MOD).LinkType) } else { "no C:\MOD" }
