# Stops a launcher unless the layer8 repo on DEV01 is on feature/battery-health with nothing uncommitted.
$repo = Join-Path $HOME 'source\repos\layer8'
$ErrorActionPreference = 'Continue'
$branch = (git -C $repo rev-parse --abbrev-ref HEAD 2>$null)
$dirty = (git -C $repo status --porcelain 2>$null)
if ($branch -ne 'feature/battery-health') { Write-Host "The repo is on '$branch', not feature/battery-health. Stopping." -ForegroundColor Red; exit 1 }
if ($dirty) { Write-Host "The repo has uncommitted changes. Stopping:" -ForegroundColor Red; $dirty | Out-Host; exit 1 }
Write-Host "Repo on feature/battery-health at $(git -C $repo rev-parse --short HEAD), clean." -ForegroundColor Green
exit 0
