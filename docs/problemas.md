# Problemas conocidos (auditoría del 12-12-2026)

Revisión del código con `grep` y lectura de los gestores del servidor.

## Lo que se comprobó y está bien
- No hay `wait()`, `spawn()` ni `delay()` antiguos: todo usa `task.*`.
- No hay BodyVelocity, BodyGyro, BodyPosition ni BodyForce.
- Nadie escribe `Health` directamente: el daño usa `TakeDamage`, que respeta el ForceField.
- Remotes:
  - `Fire`, `Action` y `Request` están dentro de `pcall`.
  - Todos tienen límite de frecuencia (`AntiExploit.Allow`).
  - Los argumentos se validan por tipo.
- Disparo (`CombatManager.onFire`), comprobaciones en el servidor:
  - nivel y arma;
  - secuencia;
  - origen a 7 studs o menos de la cabeza;
  - vectores unitarios;
  - munición y cadencia;
  - ángulo con tolerancia;
  - posición del objetivo con margen por ping;
  - línea de vista;
  - alcance.

  Cada rechazo suma `Strike`, y con muchos el jugador es expulsado (Kick).
- La velocidad se valida en el servidor (`AntiExploitManager`).
- Spawns: puntaje por distancia al rival, rivales que ven el punto y muertes recientes (`SpawnManager`).

## Pendiente, por gravedad
1. ~~El recorrido de Studio podía haber quedado activado en el place guardado.~~ **Resuelto:** a las 18:19 se puso a `nil` junto con la sincronización, la prueba de juego no mostró la etiqueta «TOUR» y se guardó a las 18:27.
2. **Lanzacohetes:** la mano izquierda ya agarra en puño bajo el tubo, aunque con un pequeño hueco. Se puede afinar con `WeaponHold.Petardo.Fore`.
3. **Lighting.Technology** no se puede leer ni escribir desde la barra de comandos (falta la capacidad RobloxScript). Se reemplazaría con LightingStyle (prompt 15).
4. **Reglas que faltan frente a la investigación** (prompts 2 y 10):
   - Matar a alguien recién aparecido sí da nivel.
   - No hay detección de pares que se matan entre sí para subir (granjeo).
   - Caer del mapa no baja de arma: es una decisión de diseño (`SuicideDemotes = false`).
5. **Sin comprobar todavía:** deslizamiento, venganza y resumen de muerte, emulador móvil, y las asistencias en una partida real (se jugaron unos 4 min con bots sin errores, pero no se vio ningún aviso de asistencia).

## Prompts 4–6 (12-12-2026)
- **Ya existía:**
  - viewmodel que se retrae ante paredes (`wallPose`);
  - balanceo, bob e inclinación;
  - ADS y FOV por arma;
  - retroceso aprendible por arma;
  - sonidos de impacto, cabeza y eliminación distintos;
  - hitmarker blanco, amarillo a la cabeza y rojo al matar;
  - flechas de daño;
  - sprint, deslizamiento y velocidad por arma (`MoveMult`);
  - pasos por material;
  - validación de velocidad en el servidor.
- **Añadido:**
  - números de daño junto a la mira (6 etiquetas reutilizadas);
  - vibración en mando al acertar y al matar;
  - al matar, la música y el ambiente bajan un instante (`DuckPulse(0.7)`).
- **Sin comprobar:** no conseguí acertar a un bot durante la prueba, así que no vi en pantalla los números de daño ni noté la vibración. La partida corrió unos 3 minutos sin errores.

## Prompt 7: auditoría de mapas (12-12-2026)
- Herramienta: `lune run tools/audit_maps.luau`. Con `--fix` recalcula `src/server/MapFixes.luau`; hay que repetirlo varias veces hasta que se estabilice. El informe queda en `docs/auditoria_mapas.txt`.
- **Piezas sin anclar:** 0 en los 4 mapas. MapBuilder ancla todo.
- **Caras del mismo plano con distinto color (parpadeo):** había 3.335; quedan 122.
  - Arreglo: la pieza más pequeña de cada par crece entre 0,02 y 0,08 studs.
  - Lo que queda son, sobre todo, umbrales contra marcos de puerta y cornisas contra paredes. Ahí las dos piezas ya están en el tope de 4 escalones.
- **Decoración sin colisión:** antes las balas y las líneas de vista chocaban con ella (unas 9.500 piezas: hojas, molduras, flores). Ahora tiene `CanQuery = false` y la atraviesan.
  - Esto también cierra un hueco del servidor: `blocked()` daba por libre un disparo cuya primera pieza tocada era decoración, aunque hubiera una pared detrás.
- **Piezas bajo KillY en Mirador:** 292. Son pinos y el valle del decorado, fuera de la zona de juego. No es un error.
- **No se han comprobado** (necesitan física o búsqueda de rutas en Studio):
  - puertas y escaleras sin salida;
  - conexión entre apariciones;
  - huecos para caerse;
  - Decals y CollisionFidelity: no aplica, los mapas solo usan Part y WedgePart.

## Prompt 8: mapa de tres carriles (12-12-2026)
- **MIRADOR ya era el mapa de tres carriles** (commit 631ff54). Se revisó con los criterios del prompt en lugar de crear otro mapa:

| Criterio | Estado |
|---|---|
| 3 carriles unidos por pasos transversales | Calle alta, plaza y mirador, unidos por el café, el hostal, la escalinata y los accesos laterales. Cumple. |
| Tamaño de 150 a 200 studs | 224 × 168 studs: se pasa 24 en X. |
| 3 alturas | Calle, terraza a 10,5 y planta alta. Cumple. |
| Hitos y volumen de caída | Torre del reloj, glorieta, fuente y monumento; KillY -12. Cumple. |
| Líneas de visión de 120 studs como máximo | Antes: 167 rayos (4,6 %), con un máximo de 216 a lo largo de toda la terraza sur. |

- **Arreglo de las líneas de visión:** monumento y quiosco en cada mitad de la terraza, en zigzag y con pasos de al menos 12 studs.
  - Quedan 62 rayos (2,1 %), sueltos.
  - El máximo es de 208 studs, mirando desde encima de las cajas del acceso a lo largo del mercado.
- **Herramienta nueva:** `lune run tools/sightlines.luau [Id]`. Lanza 16 rayos a la altura de los ojos y solo toma como obstáculo las piezas alineadas a ejes, así que la cifra que da es un máximo.
- **Medición de los otros mapas (sin tocar):**
  - Frontera: 8,2 % (máximo 338 studs).
  - Prueba59: 11,7 % (máximo 221).
  - MareaNegra: 13,2 % (máximo 380).
- **No comprobado:** la grilla de 5 studs y el máximo de 3 entradas por zona; requiere revisión manual.

## Líneas de visión largas en los otros mapas (12-12-2026)
- `tools/sightlines.luau` ahora mide solo la vista útil: termina en el último punto pisable. Antes también contaba el mar y el valle.
- **Herramienta nueva:** `lune run tools/place_cover.luau <Id> [n]`.
  - Elige, con un algoritmo voraz, dónde poner pilas de cajas de 9,2 × 4,6 × 9 studs.
  - Condiciones: suelo plano, 6 studs libres alrededor y más de 12 studs de las apariciones.
  - Guarda los puntos en `assets/blender/cover/<Id>.json`. Blender los construye con `cover_from_json`; en MareaNegra son taquillas de cubierta.
  - Cada ejecución añade puntos a los que ya hay. Hay que reconstruir en Blender entre una ronda y la siguiente.

| Mapa | Rayos de más de 120 studs, antes | Después | Coberturas |
|---|---|---|---|
| Frontera | 7,7 % | 5,5 % | 24 |
| Prueba59 | 11,2 % | 4,4 % | 22 |
| MareaNegra | 5,3 % | 4,9 % | 2 |
| Mirador | 0,9 % | sin cambios | — |

- **Lo que queda:** pasillos estrechos donde no caben coberturas con paso libre alrededor:
  - Frontera: carriles entre trenes y la calle larga de 316 studs.
  - MareaNegra: cubiertas laterales del yate.
  - Cortarlos exigiría rediseñar la planta.
- **No comprobado:** si los bots rodean bien las cajas nuevas.

## Prompt 9: interfaz y flujo de partida (12-12-2026)
**Ya existía:**
- HUD con nivel X/25 y la siguiente arma, líder, munición, vida y mira.
- Feed de 4 bajas y flechas de daño.
- Tabla de puntuación.
- Resumen de muerte: arma, distancia y si fue a la cabeza.
- Cámara que mira al rival durante los 3 s de reaparición.
- Podio con los 3 primeros, XP y créditos.
- Votación de mapa.
- Partida de 6 min (el límite es 8).

**Añadido:**
- Resumen de muerte:
  - Vida que le quedó al rival (`hp`).
  - Marca de venganza («MARCADO para venganza»; la bonificación de venganza ya existía).
- Cámara de la baja final:
  - Sigue al ganador durante 2,5 s con el aviso «BAJA FINAL» y luego muestra la pantalla de victoria.
  - No es una repetición grabada; eso quedaría para más adelante.
- Anuncios de primera sangre y de victoria en el chat, con `TextChannel:DisplaySystemMessage` (solo en el cliente).

**Sin cambios:**
- La interfaz usa tamaños de texto fijos con `UIScale` en lugar de `TextScaled`.
- `ResetOnSpawn=false` ya está en todas las pantallas.

**No visto en pantalla:**
- El resumen de muerte nuevo (en la prueba morí, pero la captura no cayó en esos 3 s).
- La cámara de la baja final.
- El mensaje del chat.
- Sí se comprobó que no hubo errores al morir.

## Prompt 10: que nadie se rinda (13-12-2026)
- **Líder:**
  - Un único `Highlight` dorado, solo de contorno, que no atraviesa paredes. Se reutiliza y sigue al líder.
  - Solo hay líder si es el único con el nivel más alto y está por encima del 1 (`Rules.IsLeader`).
  - Matarlo da +50 puntos, la medalla «Líder eliminado» y +50 % de XP de una baja. Esa XP se suma en MatchManager.
  - La pantalla de resultados no tiene una línea aparte para esa XP: va incluida en el total.
- **Némesis:**
  - Quien te eliminó 3 veces. Recibes un aviso cuando pasa.
  - Eliminarlo da +25 de vida durante 15 s, +50 puntos y reaparecer 1 s antes la próxima vez (`TakeQuickRespawn`).
- **Baja al aparecer:** si la víctima apareció hace menos de 3 s, la baja no sube arma (`Rules.IsSpawnKill`).
- **Anti-granjeo:** a partir de la 5.ª baja mutua en 60 s, la baja no cuenta: ni nivel, ni puntos, ni bajas (`Rules.IsFarming`).
- **Cuchillo (último nivel):**
  - Aparece en el radar de todos cada 30 s.
  - Tiene doble salto en el cliente: 42 studs/s; el anticheat permite hasta 80.
  - El golpe cuerpo a cuerpo ya mataba de un golpe (`MeleeDamage` = 100) desde cualquier ángulo, así que no hizo falta una regla especial para la espalda.
- **Pruebas:** 3 nuevas (64 en total).
- **Studio:** unos 4 minutos de partida sin errores.
- **No visto en pantalla:**
  - el contorno del líder;
  - el doble salto;
  - el aviso del cuchillo en el radar;
  - los avisos de némesis y de granjeo.

## Prompt 11 — progresión (13-12)
- Hecho: prestigio al nivel 50 (máx. 10; reinicia XP y conserva desbloqueos por nivel), racha de días jugados (premio = día × 100 XP y 15 créditos, tope 7), diarios con uno fácil, uno medio y uno difícil (nuevos D_Win1 y D_Kills40), `LogEconomyEvent` en partida, desafíos, tienda, racha y paquetes.
- Decisiones: se mantiene el guardado propio (DataStore con bloqueo de sesión, reintentos, autoguardado y BindToClose) en vez de ProfileStore, porque cambiar de sistema obliga a migrar perfiles ya guardados. Autoguardado sigue cada 90 s (más frecuente que 2 min). Se mantienen 3 semanales en lugar de 1 para no quitar contenido. La pantalla final ya tenía barras y anillo de XP animados.
- Los créditos solo se ganan jugando; los paquetes de créditos tienen ProductId 0 (desactivados) hasta el prompt 12.

## Prompt 12 — tienda y pase (13-12)
- Cosméticos reactivados a petición del dueño (`CosmeticsEnabled = true`): vuelven PERSONALIZACIÓN y TIENDA al menú.
- Pase de temporada 1 (`SeasonPassConfig`, `SeasonPassService`): 30 días desde el 13-12-2026, 30 niveles de 1.000 XP (la misma XP de cuenta). Pista gratis (créditos y 3 cosméticos) y premium (créditos y 4 cosméticos). Reclamar se valida en el servidor.
- Premium sin venta: `PremiumPassId = 0`. Para venderlo hay que crear el GamePass (lo hace el dueño) y poner su id.
- Ya cumplido antes: tienda solo cosmética, `ProcessReceipt` idempotente con registro de recibos, sin cajas de azar ni urgencia falsa. Paquetes de créditos con ProductId 0.

## Prompt 13 — jugar con amigos (13-12)
- Ya existía: botón INVITAR AMIGOS (`PromptGameInvite`) en la sala, grupos del juego, rankings global, semanal, mensual, de nivel, bajas y amigos.
- Nuevo: premio por amigo referido con `GetJoinData().ReferredByPlayerId`. El invitado cobra una sola vez por cuenta (300 XP, 100 créditos). Quien invita cobra 150 créditos solo si está en el mismo servidor, una vez por amigo y hasta 20 amigos.
- Nuevo: quien entra con un grupo de Roblox (`Player.PartyId`) se une solo al grupo del juego de sus compañeros (máx. `MaxPartySize`).
- Decisiones: el ranking semanal sigue en OrderedDataStore con clave por semana (ya funciona; MemoryStore no aporta ahora). No hay texto libre de jugadores (sin nombres de grupo ni chat propio; el chat de Roblox ya filtra), así que `FilterStringAsync` no hace falta todavía.
- Sin probar: el referido y `PartyId` necesitan invitaciones reales en el servidor publicado; Studio no las simula.

## Prompt 14 — móvil y rendimiento (13-12)
- Ya existía: botones táctiles propios con escala por pantalla, tamaño/opacidad/zurdo en AJUSTES; asistencia de apuntado propia (táctil y mando); `UIScale` global; decoración sin colisión ni consultas (prompt 7).
- Medido en Studio (cliente, partida con bots en Frontera, 12 min): workspace estable en partida (7.778 → 7.819), total del juego estable (≈41.450) y estable tras volver al menú. No crece con el tiempo.
- Arreglado (c2f5165): la pantalla de carga guardaba una copia del mapa (4.493 instancias) toda la partida → ahora se libera (queda en 21; total en partida ≈37.030). Las vistas previas de mapas de la sala (10.464 instancias) movían su cámara 30 veces/s también en partida → ahora se pausan con la sala oculta.
- No hecho: migrar a Input Action System (las entradas actuales funcionan en PC, móvil y mando; reescribirlas es riesgo alto). `ScreenInsets`: los botones táctiles calculan su posición con el tamaño de pantalla y el toque se detecta a mano; cambiar los márgenes sin un teléfono con muesca para probar puede romperlos.
- No medido: draw calls y FPS en el emulador de teléfono (Shift+F2 no mostró estadísticas en Studio). Texturas de armas, manos y props a 1024 px (ya subidas); bajarlas a 512 exige volver a subir los recursos.
- Aviso: al reactivar cosméticos se aplicó el camuflaje que tenías equipado (pistola amarilla). Se cambia en PERSONALIZACIÓN → CAMUFLAJES → Original.

## Prompt 15 — audio y luz (13-12)
- Ya existía: grupos de volumen (Música, Ambiente, Interfaz, Presentador, Efectos), reverberación distinta dentro/fuera y amortiguación del ambiente en interiores (SoundscapeController), agudos que se pierden con la distancia en disparos, viñeta con poca vida.
- Nuevo: pasos de rivales (los bots no tenían) en el grupo GG_EnemySteps con alcance 6–70 studs; agachado/caminando suena muy bajo. Cola lejana en los disparos de otros a más de 80 studs (grave, con reverb y retraso por distancia). Tinte rojo y menos color por debajo de 30 de vida. Sin profundidad de campo en partida. `PrioritizeLightingQuality = false` (con pcall). Atmósfera limitada a 0,35 de densidad.
- No hecho: pasar todo el audio a la API nueva (AudioPlayer/Wire/AudioEmitter); el sistema actual funciona y la migración es grande. `LightingStyle` no se toca (no se cambia el aspecto de los mapas sin verlo).

## Prompt 16 — embudos (13-12)
- Nuevo `FunnelService`: embudo de primera vez con `LogOnboardingFunnelStepEvent` (entró → apareció → primer disparo → primera baja → arma 5 → terminó la partida → empezó otra; el último paso se guarda en el perfil como `Onboard`, así cada paso cuenta una vez por cuenta; los veteranos quedan fuera). Embudo por partida con `LogFunnelStepEvent("Partida", GUID)`: cola → apareció → primera baja → arma 10 → último nivel → terminó.
- Bienvenida: 3 avisos al aparecer por primera vez. El premio de la primera partida ya existía (desafío permanente P_FirstMatch: +300 XP, +100 créditos).
- Los datos se ven en el Creator Dashboard → Analytics → Funnels (tarda horas en aparecer y solo con el juego publicado).

## Prompt 17 — tercera persona y muerte (13-12)
- Ya existía: hacia dónde mira cada jugador por UnreliableRemoteEvent "Look" (hasta 12,5 veces/s; el servidor inclina el torso y la cabeza con WeaponRig.Pose, y se replica a todos); arma en tercera persona soldada a la mano (WeaponRig/Combat.Equip); ragdoll con BallSocketConstraint al morir, que desaparece al reaparecer (3 s).
- Nuevo: chasquido al encajar el cargador en el 74 % de la recarga, sincronizado con el golpe de la animación procedimental. No se usa `GetMarkerReachedSignal` porque las recargas no son animaciones con marcadores sino movimiento calculado en el cliente.

## Prompt 18 — antitrampas por puntaje (13-12)
- `AntiExploit.Strike` ahora es un puntaje de sospecha que baja 0,05/s. Escalada: registrar (aviso + DataStore `GunGameAntiCheat`, cada 15 puntos) → corregir (lo hace quien llama: disparo rechazado, posición devuelta) → expulsar a 80 → `BanAsync` 24 h solo si hay 3 expulsiones en 7 días.
- **`BanEnabled = false`**: decisión razonable mientras no se revise el registro en el juego publicado (evita banear por falsos positivos). Activarlo en `GameConfig.AntiCheat`.
- Nuevas señales: flotar más de 3 s (en el aire sin velocidad vertical, sin trepar/nadar), cadencia robótica (16 disparos semiautomáticos con desviación < 4 ms), 12 impactos seguidos en la cabeza a más de 25 studs, señuelo `AdminGiveWeapon` (25 puntos).
- Ya existían: disparos rechazados (ángulo, origen, posición objetivo…), velocidad imposible y límite de frecuencia en todos los RemoteEvent (Fire, Action, Request, Query, Look).
- Un test comprueba que ninguna detección aislada llega a expulsar.
