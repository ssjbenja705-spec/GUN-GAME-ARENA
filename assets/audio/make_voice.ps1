# make_voice.ps1 — genera las frases del presentador con la voz masculina "Raul" (es-MX) de Windows.
# build_audio.py después las procesa (más grave, ecualización, compresión y sala).
param([Parameter(Mandatory = $true)][string]$Out)
New-Item -ItemType Directory -Force $Out | Out-Null
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Media.SpeechSynthesis.SpeechSynthesizer, Windows.Media.SpeechSynthesis, ContentType = WindowsRuntime]
$s = New-Object Windows.Media.SpeechSynthesis.SpeechSynthesizer
$v = [Windows.Media.SpeechSynthesis.SpeechSynthesizer]::AllVoices | Where-Object { $_.DisplayName -like '*Raul*' } | Select-Object -First 1
if ($null -eq $v) { throw "Instala la voz 'Microsoft Raul' (Configuración > Hora e idioma > Voz)" }
$s.Voice = $v
$asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0].MakeGenericMethod([Windows.Media.SpeechSynthesis.SpeechSynthesisStream])
$lines = [ordered]@{ VoGunGame = 'Juego de armas'; VoFirstBlood = 'Primera baja'; VoDouble = 'Doble baja'; VoMulti = 'Baja múltiple'; VoStreak = 'Racha de bajas'; VoFinalLevel = 'Último nivel'; VoNearWin = 'Un jugador está a punto de ganar'; VoVictory = 'Victoria'; VoDefeat = 'Derrota'; VoHumiliation = 'Humillación'; VoHalfway = 'Mitad del camino'; VoOneMinute = 'Queda un minuto'; VoMatchEnd = 'Partida finalizada' }
foreach ($k in $lines.Keys) {
  $ssml = "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='es-MX'><prosody rate='-12%' pitch='-18%' volume='loud'>$($lines[$k])</prosody></speak>"
  $stream = $asTask.Invoke($null, @($s.SynthesizeSsmlToStreamAsync($ssml))).Result
  $io = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($stream.GetInputStreamAt(0))
  $fs = [System.IO.File]::Create((Join-Path $Out "$k.wav")); $io.CopyTo($fs); $fs.Close(); $io.Close()
}
Write-Host "Voz: $($lines.Count) frases en $Out"
