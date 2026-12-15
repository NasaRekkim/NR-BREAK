!macro NSIS_HOOK_PREINSTALL
  nsExec::ExecToLog 'powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "sc.exe stop win-dpi-bypass 2>&1 | Out-Null; Get-Process winws2,tor,lyrebird,nr-break -EA 0 | Where-Object { $_.Path -like \"$INSTDIR*\" } | Stop-Process -Force -EA 0; Start-Sleep -Milliseconds 600; sc.exe stop WinDivert 2>&1 | Out-Null; $bak = Join-Path $env:TEMP \"nr-break-backup\"; New-Item -ItemType Directory -Force -Path $bak | Out-Null; foreach ($f in @(\"lists\user-bypass.txt\",\"lists\user-exclude.txt\",\"lists\domains-auto.txt\",\"logs-export.path\")) { $src = Join-Path \"$INSTDIR\" $f; if (Test-Path $src) { Copy-Item -Force $src (Join-Path $bak (Split-Path -Leaf $f)) -EA 0 } }"'
!macroend

!macro NSIS_HOOK_POSTINSTALL
  nsExec::ExecToLog 'powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$bak = Join-Path $env:TEMP \"nr-break-backup\"; if (Test-Path $bak) { foreach ($f in @(\"user-bypass.txt\",\"user-exclude.txt\",\"domains-auto.txt\")) { $src = Join-Path $bak $f; if (Test-Path $src) { Copy-Item -Force $src (Join-Path \"$INSTDIR\lists\" $f) -EA 0 } }; $exp = Join-Path $bak \"logs-export.path\"; if (Test-Path $exp) { Copy-Item -Force $exp (Join-Path \"$INSTDIR\" \"logs-export.path\") -EA 0 }; Remove-Item -Recurse -Force $bak -EA 0 }"'
!macroend

!macro NSIS_HOOK_PREUNINSTALL
  nsExec::ExecToLog 'powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$marker1 = Join-Path \"$INSTDIR\" \"_cache\spotify_proxy_set\"; $marker2 = Join-Path \"$env:LOCALAPPDATA\" \"NR-BREAK\spotify_proxy_set\"; $sp = Join-Path \"$INSTDIR\" \"scripts\spotify-proxy.ps1\"; if (((Test-Path $marker1) -or (Test-Path $marker2)) -and (Test-Path $sp)) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $sp -Disable 2>&1 | Out-Null }; sc.exe stop win-dpi-bypass 2>&1 | Out-Null; sc.exe delete win-dpi-bypass 2>&1 | Out-Null; Get-Process winws2,tor,lyrebird,nr-break -EA 0 | Where-Object { $_.Path -like \"$INSTDIR*\" } | Stop-Process -Force -EA 0; Start-Sleep -Milliseconds 600; sc.exe stop WinDivert 2>&1 | Out-Null; sc.exe delete WinDivert 2>&1 | Out-Null"'
!macroend

!macro NSIS_HOOK_POSTUNINSTALL
  nsExec::ExecToLog 'powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "foreach ($p in @(\"_cache\",\"logs\",\"winws2.conf\")) { $t = Join-Path \"$INSTDIR\" $p; if (Test-Path $t) { Remove-Item -Recurse -Force $t -EA 0 } }; if (Test-Path \"$INSTDIR\") { Remove-Item -Recurse -Force \"$INSTDIR\" -EA 0 }; Remove-Item -Force \"$env:APPDATA\Microsoft\Windows\Start Menu\Programs\NR-BREAK.lnk\" -EA 0; Remove-Item -Force \"$env:ProgramData\Microsoft\Windows\Start Menu\Programs\NR-BREAK.lnk\" -EA 0; if (Test-Path \"C:\ProgramData\NR-BREAK-Runtime\") { cmd.exe /c rmdir \"C:\ProgramData\NR-BREAK-Runtime\" 2>&1 | Out-Null }"'
!macroend
