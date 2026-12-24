# Ouvre l'app compilée, clique sur la croix et mesure le temps de fermeture.
# Mesure aussi la version publiée, pour comparer.
$ErrorActionPreference = 'Stop'

function Measure-Close([string]$exe) {
  $p = Start-Process $exe -PassThru
  $null = $p.Handle
  Start-Sleep -Seconds 12
  $p.Refresh()
  if ($p.HasExited) { throw "L'app s'est arretee toute seule (code $($p.ExitCode))." }
  $t = [Diagnostics.Stopwatch]::StartNew()
  if (-not $p.CloseMainWindow()) { $p.Kill(); throw 'Fenetre introuvable.' }
  $done = $p.WaitForExit(30000)
  $ms = $t.ElapsedMilliseconds
  if (-not $done) { $p.Kill() }
  return $ms
}

try {
  $old = Join-Path $env:RUNNER_TEMP 'publiee'
  $url = "https://github.com/$env:GITHUB_REPOSITORY/releases/download/dev-build/AI-Clip-This-Windows.zip"
  Invoke-WebRequest $url -OutFile "$old.zip"
  Expand-Archive "$old.zip" $old
  $exe = (Get-ChildItem $old -Filter *.exe | Select-Object -First 1).FullName
  Write-Host "Version publiee : fermee en $(Measure-Close $exe) ms"
} catch { Write-Host "Version publiee non mesuree : $_" }

$exe = (Get-ChildItem build/windows/x64/runner/Release -Filter *.exe | Select-Object -First 1).FullName
$ms = Measure-Close $exe
Write-Host "Nouvelle version : fermee en $ms ms"
if ($ms -gt 5000) { throw 'Fermeture trop lente.' }
