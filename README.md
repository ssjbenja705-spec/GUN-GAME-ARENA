# GUN GAME — Roblox (Luau)

Modo **Juego de Armas** todos contra todos, de 2 a 10 jugadores. Hay **20 niveles** de equipamiento ficticio, **3 mapas originales** construidos en Blender, un presentador con voz masculina original, una sala de espera cinematográfica, estadísticas persistentes, desafíos, personalización, tienda cosmética y clasificaciones.

> Identidad propia: no se usan mapas, modelos, sonidos ni voces de Call of Duty ni de ningún otro juego. Los tres mapas toman *conceptos generales*: un yate, un barrio de pruebas retrofuturista y un pueblo fronterizo. Sus nombres, distribución y decoración son originales: **MAREA NEGRA**, **PRUEBA 59** y **FRONTERA**.

---

## 1. Instalación rápida

1. Abre **`GunGame.rbxl`** con doble clic. Contiene el juego completo: scripts, mapas, armas y escenario del menú.
2. En Studio, ve a **Archivo → Publicar en Roblox** para crear la experiencia.
3. En **Configuración del juego → Seguridad**, activa **"Habilitar acceso de Studio a los servicios de API"**. Sin esto, el guardado no funciona en Studio y el juego avisa con *"Tu progreso no se guardará"*.
4. En **Configuración del juego → Avatar**, elige **R15**. El arma en tercera persona se suelda a `RightHand`.
5. Opcional, sonido: sube los audios (sección 8) y pega sus ids en `src/shared/AudioIds.luau`. Mientras falten, el juego funciona con subtítulos y con los sonidos de respaldo incluidos en Roblox.
6. Opcional, monetización: crea 3 *Developer Products* y pon sus ids en `CosmeticsConfig.CreditPacks`. Con id 0, el botón aparece como "próximamente".

**Reconstruir todo desde cero** (Blender → Lune → pruebas → Rojo):
```powershell
powershell -ExecutionPolicy Bypass -File build.ps1 -Audio
```
Herramientas: Blender 5.2, y Rojo 7.7, Lune 0.10 y luau-lsp en `%LOCALAPPDATA%\Temp\nt\bin`.

## 2. Estructura del proyecto

```
ReplicatedStorage.GunGame
  Shared/            GameConfig · WeaponConfig · MapConfig · UIConfig · AudioConfig · AudioIds
                     CosmeticsConfig · ChallengeConfig · SettingsSchema · Remotes · Rules
  Remotes/           (creado por el servidor) State Board Game Profile Request Fire Action Fx(no fiable) Query(función)
  Assets/Weapons     20 modelos (Grip = PrimaryPart, Attachment Muzzle, pieza Fore, atributo SightY)
  Assets/MapPreviews versiones ligeras de los mapas para tarjetas de votación y pantalla de carga
ServerScriptService.GunGameServer
  Main (Script) · MatchManager · MatchmakingManager · ProgressionManager · CombatManager · SpawnManager
  ScoreboardManager · AnnouncementManager · PlayerDataManager · ChallengeService · StoreService
  GlobalLeaderboardService · AntiExploitManager · MapService
ServerStorage.Maps   MareaNegra · Prueba59 · Frontera (Geometry, Spawns, Lights, Water, Bounds, attr KillY/PartCount)
StarterPlayerScripts.GunGameClient
  Main (LocalScript) · State · UIKit · AudioController · CameraController · InputController
  WeaponController · EffectsController · HUD · MenuScreens · SettingsScreen · LobbyScreen · MatchScreens
Workspace            LobbyPresentation (escenario del menú) · ActiveMap · EffectsContainer
```
Las pantallas (`MainMenu`, `LobbyInterface`, `LoadingScreen`, `MatchHUD`, `Scoreboard`, `VictoryScreen`, `ResultsScreen`, `PauseMenu`, `SpectatorBar`, `NotificationsInterface`, `TouchControls`, `SplashScreen`) se crean desde código en `PlayerGui`, con el mismo estilo (UIKit).

Fuentes de los recursos: `assets/blender/gglib.py`, `build_maps.py` y `build_weapons.py`; `assets/audio/build_audio.py` y `make_voice.ps1`; `tools/build_assets.luau`; `tests/run.luau`.

## 3. Sistemas

| Sistema | Dónde | Qué hace |
|---|---|---|
| Emparejamiento | MatchmakingManager + Rules.Queue | Cola de 2 a 10 jugadores con espera de 60 s. Sala llena: cuenta inmediata. Al agotarse el tiempo con 2–9: cuenta de 10 s. Se cancela si quedan menos de 2. El voto es único y se puede cambiar. Empate o sin votos: sorteo. Grupos de hasta 5 que entran juntos; nunca se separan en silencio. |
| Partida | MatchManager | Fases Waiting → Countdown → Loading → Intro → Playing (aviso NearWin) → Victory → Results → Waiting. Reloj oficial con `GetServerTimeNow`. Espera confirmación de carga de los clientes. Fin por victoria, por tiempo (desempate determinista) o anulación por falta de rivales (sin estadísticas). Reconexión al mismo servidor durante 90 s. |
| Progresión | ProgressionManager + WeaponConfig | +1 nivel por baja válida. Varias bajas del mismo disparo dan un solo nivel. Una baja por contacto no avanza al atacante y hace retroceder a la víctima (mínimo nivel 1), con 15 s de protección por pareja. Suicidios y caídas no dan progreso. Una baja con el nivel 20 da la victoria. |
| Combate | CombatManager (servidor) + WeaponController (cliente) | El cliente propone el disparo y el servidor valida partida, vida, nivel, secuencia anti-repetición, cadencia, munición, recarga, origen, alcance, ángulo, posición del objetivo y línea de visión. Proyectiles simulados en el servidor. Contacto con cono y enfriamiento. Regeneración de vida, zonas fuera del mapa y radar de actividad. |
| Reapariciones | SpawnManager | Puntuación por distancia a rivales, penalización si un rival mira el punto con línea de visión, puntos ocupados o usados hace poco. Protección de 2,5 s que termina al disparar. Inmóviles durante la presentación. |
| Clasificación | ScoreboardManager + Rules.Compare | Nivel → bajas → quién llegó antes → menos muertes → UserId. Envío agrupado (máx. 4/s). Versión compacta en el HUD y ampliada con Tab o ☰. |
| Datos | PlayerDataManager | DataStore con bloqueo de sesión, reintentos, migraciones (`Version`), guardado solo con cambios, autoguardado cada 90 s y `BindToClose`. Si la carga falla, nunca sobrescribe el perfil. |
| Cuenta | PlayerData + ChallengeService | Nivel de cuenta y XP (separados del nivel de partida), créditos, medallas, historial de 10 partidas, desafíos diarios, semanales y permanentes (rotación determinista por fecha). Todo se aplica al terminar una partida válida. |
| Tienda | StoreService | Solo cosméticos, con precio visible y sin cajas de azar. Compras con créditos validadas en el servidor. Paquetes con Robux vía `ProcessReceipt` (recibos deduplicados; concede tras guardar). |
| Clasificaciones globales | GlobalLeaderboardService | OrderedDataStore: global, semanal, mensual, nivel, bajas y amigos. Solo valores validados, con caché. |
| Anti-trampas | AntiExploitManager | Límites por evento (token bucket), validación de tipos, control de velocidad y teletransporte con corrección, registro de infracciones (solo UserId y motivo) y expulsión por abuso extremo. |
| Presentador | AnnouncementManager + AudioController | Cola por prioridad: Victoria > Inicio > Primera baja > Último nivel > Rachas > secundarios. Baja la música mientras habla y nunca superpone dos voces. Subtítulos. "Primera baja" una sola vez por partida. |
| Cámara | CameraController | Primera persona propia con sensibilidad X/Y, FOV, retroceso, balanceo moderado, opción de reducir movimiento, cámara de muerte, sobrevuelo de presentación, espectador y menú cinematográfico. |
| Controles | InputController | PC (teclas reasignables), mando y táctil (botones grandes con tamaño y opacidad ajustables, modo zurdo). La asistencia de apuntado solo funciona con táctil o mando. |

## 4. Mapas (generados en Blender)

| Mapa | Concepto | Piezas | Apariciones | Rasgos |
|---|---|---:|---:|---|
| MAREA NEGRA | Yate en mar abierto | 343 | 21 | Proa, popa con helipuerto, piscina central, salón acristalado, camarotes con solárium, puente de mando, cubierta superior, sala de máquinas y pasillo inferior que conecta proa y popa. Caer al mar elimina sin dar progreso. |
| PRUEBA 59 | Barrio de feria retrofuturista en el desierto | 554 | 17 | Plaza circular con torre-depósito y dos rampas, 3 casas de 2 plantas con interiores, balcones y garajes que comunican los jardines, coches de exhibición, carteles y meseta perimetral. |
| FRONTERA | Pueblo fronterizo al atardecer | 849 | 20 | Calle principal, plaza con fuente, hotel, cantina, telégrafos, tienda, mercado, viviendas, ferretería, almacén con pasarela, gasolinera, callejones, patio trasero y paso fronterizo decorativo. |

Las pruebas comprueban que cada aparición está dentro de los límites, tiene suelo y no queda tapada por ninguna pieza sólida (con caja orientada). Para editar un mapa, abre `build/blender/map_<Id>.blend` o cambia `build_maps.py` y ejecuta `build.ps1`.

## 5. Los 20 niveles (orden en `WeaponConfig.Order`)

| # | Equipamiento | Categoría | Comportamiento |
|---:|---|---|---|
| 1 | CHISPA P-1 | Ligero | Semiautomática, 3 impactos |
| 2 | AVISPA SMG | Automático | Cadencia alta, corto alcance |
| 3 | RÁFAGA K-3 | Ráfagas | 3 disparos por pulsación |
| 4 | MARTILLO C-8 | Corto alcance | 8 perdigones |
| 5 | TORNADO AR | Automático | Equilibrado |
| 6 | LINCE DMR | Precisión | Semiautomático largo alcance |
| 7 | COLIBRÍ MP | Ligero | Muy rápida, poco alcance |
| 8 | PRISMA E-2 | Energía | Mantener y soltar; atraviesa objetivos |
| 9 | BISONTE D-2 | Corto alcance | 2 cargas de 9 perdigones |
| 10 | TRUENO LMG | Automático | 75 de carga, movimiento lento |
| 11 | PULSAR | Energía | Haz continuo corto |
| 12 | HALCÓN XR | Precisión | Mira de aumento, tiro definitivo a la cabeza |
| 13 | ZUMBIDO V | Automático | Control sencillo |
| 14 | PETARDO GL | Proyectiles arcade | Arco y estallido de confeti |
| 15 | TRIDENTE B-3 | Ráfagas | Ráfaga pesada |
| 16 | NÉBULA PX | Energía | Esferas de plasma lentas |
| 17 | COBALTO .R | Ligero | Tambor pesado |
| 18 | ARPÓN RAIL | Precisión | Carga larga, atraviesa |
| 19 | BENGALA S | Ligero | Última arma de fuego |
| 20 | **PULSO FINAL** | Desafío final | Guantelete de impulso a quemarropa, con presentación dorada y aviso a todos |

Para reordenar, edita `Order`. Para añadir un equipamiento: crea su entrada en `Defs`, añádelo en `build_weapons.py` y ejecuta `build.ps1`. Las pruebas avisan si falta su modelo o su sonido.

## 6. Interfaces
Presentación y carga real · Menú principal (JUGAR, PERSONALIZACIÓN, PERFIL, DESAFÍOS, CLASIFICACIÓN, TIENDA, AJUSTES, NOTICIAS, CRÉDITOS) · Sala de espera (jugadores, estado, tiempo, mapa, votación con vistas 3D, grupo, invitar amigos) · Cuenta regresiva en blanco y negro que recupera el color desde el 5 · Pantalla de carga con progreso real (piezas recibidas / `PartCount`) · Presentación GUN GAME / JUEGO DE ARMAS · HUD · Marcador · Victoria · Resultados (recompensas, desafíos, medallas) · Pausa con ajustes · Espectador · Notificaciones con prioridad (máximo 3).

## 7. Pruebas realizadas (de verdad)
- **`tests/run.luau` (Lune): 35/35 correctas.** Cubre desempates y orden de la clasificación; las decisiones del emparejamiento (sala llena, 60 s, 1 jugador, cancelación, vacío); la votación (empates y sin votos); XP de cuenta; limpieza de ajustes (NaN, rangos, claves desconocidas); 20 niveles con el último de desafío final; parámetros por modo; un sonido por arma; prioridades del presentador; coherencia de cosméticos y desafíos; modelos con Grip, Muzzle, Fore y SightY; mapas con vista previa, KillY y PartCount; apariciones válidas en los 3 mapas.
- **luau-lsp** con las definiciones de Roblox: 0 errores de sintaxis, 0 propiedades o servicios inexistentes. Quedan solo avisos de tipos del modo estricto sin efecto en ejecución.
- **Integridad del `.rbxl`** (Lune): todas las rutas que usa el código existen. Los 9 remotos coinciden entre cliente y servidor y todos los `require` apuntan a módulos existentes.
- Errores encontrados y corregidos: escala de piezas a 1×1×1 en la exportación de Blender, colores hexadecimales cortos, `Font` frente a `FontFace` en Lune, propiedad `Shape` en WedgePart, 2 líneas con sintaxis ambigua de Luau, propiedades inexistentes en el HUD (`Visible` en UIStroke), un gatillo semiautomático que se repetía, 13 apariciones bloqueadas o sin suelo, jugadores que podían moverse durante la presentación y un tween por fotograma en la cuenta regresiva.
- **No probado todavía:** partidas reales en Studio (*Play* o *Start Server* con 2 a 10 jugadores), el tacto en móvil y el mando. No se ejecutaron en este equipo, así que no se declaran como probadas. Para probarlo: **Prueba → Servidor local, 2 a 4 jugadores**, pulsar JUGAR en cada ventana y esperar 60 s o llenar la sala.

## 8. Intervención manual pendiente
1. ~~Subir el audio~~ **Hecho el 06/12/2026:** los 66 audios están en tu cuenta de Roblox y sus ids en `src/shared/AudioIds.luau`. Roblox los revisa (moderación) antes de que suenen para todos; puede tardar desde minutos hasta horas. Si regeneras alguno, súbelo de nuevo y cambia su id.
2. Crear los *Developer Products* de créditos (opcional).
3. Revisar en Studio, con la iluminación del motor, el aspecto final de los mapas (materiales y luces).

## 9. Publicar y actualizar sin romper datos
- Publica con *Archivo → Publicar*. Para cambiar código sin tocar mapas, cambia `src/` y vuelve a compilar con Rojo, o usa `rojo serve` con el plugin de Rojo.
- **Nunca cambies `GameConfig.DataStoreName`**: crearía perfiles nuevos vacíos. Para cambiar el formato, sube `DataVersion` y añade el paso en `migrate()` de PlayerDataManager. Los perfiles antiguos se completan con valores por defecto y no se pierde nada.
- Contenido nuevo (mapas, niveles, desafíos, cosméticos, temas) se añade en los módulos `*Config` sin tocar los sistemas.
