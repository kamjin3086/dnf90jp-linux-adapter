#!/bin/bash
P=/home/kamjin/Downloads/90jp-dnf/.proton-probe/perf
export WINEPREFIX=$P/pfx WINEDEBUG=-all DISPLAY=:97
R="wine reg add"
$R 'HKCU\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\http\UserChoice' /v Progid /d WineBrowser.HTTP /f >/dev/null 2>&1
$R 'HKCU\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\https\UserChoice' /v Progid /d WineBrowser.HTTP /f >/dev/null 2>&1
$R 'HKCR\WineBrowser.HTTP' /ve /d 'URL: wine browser' /f >/dev/null 2>&1
$R 'HKCR\WineBrowser.HTTP\shell\open\command' /ve /d 'winebrowser.exe -nohome %1' /f >/dev/null 2>&1
$R 'HKCU\Software\Clients\StartMenuInternet' /ve /d WINEBROWSER /f >/dev/null 2>&1
$R 'HKLM\Software\Clients\StartMenuInternet\WINEBROWSER\Capabilities\URLAssociations' /v HTTP /d http /f >/dev/null 2>&1
$R 'HKLM\Software\Clients\StartMenuInternet\WINEBROWSER\Capabilities\URLAssociations' /v HTTPS /d https /f >/dev/null 2>&1
$R 'HKLM\Software\RegisteredApplications' /v WINEBROWSER /d 'Software\Clients\StartMenuInternet\WINEBROWSER\Capabilities' /f >/dev/null 2>&1
wine reg query 'HKCU\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\http\UserChoice' 2>&1 | tail -2
wine cmd /c start http://127.0.0.1:41181/test
sleep 3
pgrep -af "[x]dg-open|[w]inebrowser|[c]hrome" | head -3
