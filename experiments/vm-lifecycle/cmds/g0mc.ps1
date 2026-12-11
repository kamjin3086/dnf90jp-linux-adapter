Get-ChildItem "C:\Users\alt\EXP\AradServer\数据库" -Directory -EA SilentlyContinue | Select -Expand Name
"--- Script.mod.pvf locations:"
Get-ChildItem "C:\Users\alt\EXP\AradServer" -Recurse -Filter "Script*.pvf" -EA SilentlyContinue | Select -First 5 -Expand FullName
"--- mod-cache dirs:"
Get-ChildItem "C:\Users\alt\EXP\AradServer" -Recurse -Directory -Filter "mod-cache" -EA SilentlyContinue | Select -First 3 -Expand FullName
