$ev = Get-WinEvent -FilterHashtable @{LogName='Application'; Provider='Application Error'} -MaxEvents 8 -EA SilentlyContinue | Where-Object { $_.Message -like '*windows-bridge*' }
if(-not $ev){ "no Application Error entries for windows-bridge"; Get-WinEvent -FilterHashtable @{LogName='Application'; Level=2} -MaxEvents 5 -EA SilentlyContinue | ForEach-Object { $_.ProviderName + ': ' + $_.Message.Substring(0,[Math]::Min(200,$_.Message.Length)) } }
else { $ev | ForEach-Object { $_.TimeCreated; $_.Message } }
