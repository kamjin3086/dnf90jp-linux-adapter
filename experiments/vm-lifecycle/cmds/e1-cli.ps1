Get-ChildItem E:\ | Select-Object Name | Out-String
if(Test-Path E:\DNF_JP_90_Full){
  'ARAD.exe sha=' + (Get-FileHash E:\DNF_JP_90_Full\ARAD.exe).Hash.Substring(0,16)
  (Get-ChildItem E:\DNF_JP_90_Full | Measure-Object).Count.ToString() + ' top-level items'
  Get-ChildItem E:\DNF_JP_90_Full | Select -First 15 Name | Out-String
  "bridge leftovers (should be none): " + ((Test-Path E:\DNF_JP_90_Full\aradLogin.dll) -or (Test-Path E:\DNF_JP_90_Full\starter.exe))
}
