# Asks the game to close like the window's close button (run in the interactive session): it stops its host, which stops
# the campaign process.
Get-Process -Name 'YGO Handheld' -ErrorAction SilentlyContinue | ForEach-Object { $_.CloseMainWindow() | Out-Null }
