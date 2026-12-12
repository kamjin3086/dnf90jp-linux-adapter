$p=(Get-Process ARAD -EA SilentlyContinue|Select -First 1).Id
if(-not $p){ "no client"; exit }
"client pid=$p"
$sb=New-Object System.Text.StringBuilder
$sb.AppendLine("[EnvReader]::Dump($p)")
& { . { } } 2>$null
Add-Type -TypeDefinition (Get-Content C:\Users\alt\EXP\agent\envread.cs -Raw -EA SilentlyContinue) -EA SilentlyContinue
