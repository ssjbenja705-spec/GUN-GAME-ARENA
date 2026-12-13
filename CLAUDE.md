# GUN GAME: ARENA — guía para Claude

FPS Gun Game para Roblox. Repo `ssjbenja705-spec/GUN-GAME-ARENA` (rama main). Place 85254119615154, que se abre en Studio como «JUEGO DE ARMAS».

- Contenido original y sin sangre.
- Compatible con PC y móvil.
- Responder al usuario en español.

## Dónde está cada sistema
| Sistema | Archivos |
|---|---|
| Disparos, daño y validación en servidor | `src/server/CombatManager.luau` (`onFire`, `Combat.Damage`), `AntiExploitManager.luau` (límites de frecuencia, `Strike`, velocidad) |
| Reglas: niveles, bajas, cuchillo, asistencias, victoria | `src/server/ProgressionManager.luau`, reglas puras en `src/shared/Rules.luau` |
| Partida, tiempo y votación de mapa | `MatchManager.luau`, `MatchmakingManager.luau`, `MapService.luau`, `MapData_*.luau` |
| Apariciones y protección | `SpawnManager.luau`: puntaje por distancia, línea de vista y muertes recientes |
| Bots | `BotManager.luau`: usan `Combat.ServerFire` con objetos falsos, no instancias `Player` |
| Armas: datos, modelos y sujeción | `src/shared/WeaponConfig.luau`, `RealWeaponsData.luau`, `ArsenalPackData.luau`, `WeaponHold.luau`, `src/server/WeaponPackLoader.luau` |
| Primera persona: viewmodel, manos, ADS, retroceso, deslizamiento | `src/client/WeaponController.luau`, `CameraController.luau`, `ReticleController.luau` |
| Interfaz | `HUD.luau`, `MatchScreens.luau`, `MenuScreens.luau`, `LobbyScreen.luau`, `UIKit.luau` |
| Modos (escaleras de armas como datos), voto de modo | `src/shared/Ladders.luau`, `WeaponConfig.SetLadder` (atributo `Ladder` de ReplicatedStorage.GunGame), `MatchmakingManager` (`VoteMode`), `MatchManager` (rotación) |
| Doble XP de fin de semana, registro de cambios | `Rules.XPMultiplier` + `GameConfig.WeekendXP` (lo aplica `PlayerData.AddXP`), `src/shared/Changelog.luau` (MENÚ → NOTICIAS) |
| Datos guardados | `PlayerDataManager.luau` |
| Configuración del juego | `src/shared/GameConfig.luau` (duración, protección, puntos, asistencias, deslizamiento) |

## Reglas actuales
- 25 niveles, con cuchillos al final.
- Bajas:
  - Cada baja sube 1 nivel.
  - Varias bajas con el mismo disparo cuentan como un solo nivel.
- Cuerpo a cuerpo: la víctima baja 1 nivel y el atacante no sube.
- Asistencias: el 25 % del daño en 5 s cuenta como asistencia. Cada 2 asistencias suben un arma, pero nunca hasta el último nivel.
- Suicidio o caída: nadie progresa (`SuicideDemotes = false`).
- Partida de 6 min y protección de 2 s al aparecer.
- Gana la primera baja hecha en el último nivel.
- Modos por voto (sin votos → Clásico): Clásico 25, Solo pistolas 13, Rotación (cada 20 s), Aleatoria. Studio: `workspace:SetAttribute("GGForceMode", "Rotacion")`; poner a `nil` antes de guardar.
- Doble XP sábado y domingo, hora de Chile (UTC−3).

## Cómo probar
1. Compilar: `lune run <scratchpad>/chk.luau <archivos>`.
2. Pruebas: `lune run tests/run.luau`. Todas deben pasar.
3. Hacer commit y `git push origin HEAD:main`.
4. Sincronizar Studio pegando el comando GGSYNC en la barra de comandos con el SHA del commit. Debe imprimir `GGSYNC ok 66 @ <sha>`.
5. Probar y luego guardar:
   - Probar, JUGAR, votar MIRADOR y esperar unos 55 s hasta aparecer.
   - Solo en Studio: `workspace:SetAttribute("GGDebugTour", true)` activa un recorrido por las armas. `GGDebugTourList = "17,15"` limita el recorrido a esos niveles.
   - Antes de guardar, poner los dos atributos a `nil`.
6. Guardar con Archivo → Guardar en Roblox.

**No publicar ni gastar Robux sin permiso explícito del usuario.**

## Convenciones
- Antes de modificar un archivo, copiarlo al scratchpad.
- Reutilizar la arquitectura existente.
- No borrar sistemas que funcionan.
- Investigación de referencia y prompts pendientes: `docs/investigacion-gun-game.md`.
- Problemas conocidos: `docs/problemas.md`.
