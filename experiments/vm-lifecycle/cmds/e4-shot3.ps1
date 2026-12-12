Add-Type -AssemblyName System.Windows.Forms,System.Drawing
$b=New-Object System.Drawing.Bitmap 1024,768
$g=[System.Drawing.Graphics]::FromImage($b)
$g.CopyFromScreen(0,0,0,0,$b.Size)
$b.Save("$env:TEMP\town.png")
curl.exe -s -T "$env:TEMP\town.png" http://10.0.2.2:8080/put/town.png | Out-Null
"ok"
