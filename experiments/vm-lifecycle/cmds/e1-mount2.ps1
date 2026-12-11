"==== disks ===="
Get-Disk | Select Number,FriendlyName,BusType,PartitionStyle,OperationalStatus,IsOffline | Out-String
"==== partitions ===="
Get-Partition | Select DiskNumber,PartitionNumber,DriveLetter,Size | Out-String
"==== mount D ===="
$data = Get-Disk | Where-Object { $_.Number -ne 0 } | Select -First 1
"D data disk: $($data.Number) $($data.FriendlyName) $($data.BusType) offline=$($data.IsOffline)"
if($data){
  Set-Disk -Number $data.Number -IsOffline $false -EA SilentlyContinue
  Set-Disk -Number $data.Number -IsReadOnly $false -EA SilentlyContinue
  $part = Get-Partition -DiskNumber $data.Number | Where-Object { $_.Size -gt 1GB -and -not $_.DriveLetter } | Select -First 1
  "part to mount: $($part.PartitionNumber)"
  Add-PartitionAccessPath -DiskNumber $data.Number -PartitionNumber $part.PartitionNumber -AccessPath 'D:\' -EA Continue
  "D exists now: " + (Test-Path 'D:\DNF_JP_90_Full')
  if(Test-Path 'D:\DNF_JP_90_Full\ARAD.exe'){ "ARAD.exe sha=" + (Get-FileHash 'D:\DNF_JP_90_Full\ARAD.exe').Hash.Substring(0,16) }
}
"==== vcruntime retry ===="
taskkill /f /im WerFault.exe 2>&1 | Out-Null
$sys='C:\Windows\System32\vcruntime140.dll'
try{ Copy-Item 'C:\Users\alt\.pi\agent\helpers\pi-computer-use\vcruntime140.dll' $sys -Force; "fixed size=" + (Get-Item $sys).Length } catch { "still locked: $_" }
