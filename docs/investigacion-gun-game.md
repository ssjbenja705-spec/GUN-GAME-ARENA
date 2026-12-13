# Investigación para mejorar GUN GAME: ARENA

Material de referencia recibido el 12-12-2026 desde otra sesión de Claude (3 mensajes). Si algo choca con lo que ya funciona en el juego, se mantiene lo existente y se anota aquí.

## Estado respecto al juego actual (anotado al recibirlo)

Revisado contra el código del repo; nada de esta tabla se ha probado todavía.

| Prompt | Estado |
|---|---|
| 1 Disparos validados en servidor | En gran parte existe: el servidor cuenta la munición, limita la cadencia (`FireRate`), hace raycast de línea de vista y da margen por ping. Falta el atributo Sospecha y comprobar el ángulo y el origen. |
| 2 Reglas del Gun Game | En gran parte existe: 25 niveles, cuchillo, protección de 2 s y partida de 6 min. No hay asistencias. Caer del mapa o suicidarse no da progreso a nadie, pero tampoco baja un arma. |
| 4 Sensación de disparo | Parcial: retroceso aprendible por arma, ADS por arma, FOV por arma. |
| 5 Respuesta al impacto | Parcial: hitmarker, feed y avisos. |
| 6 Sprint y deslizamiento | Deslizamiento añadido (0,6 s, ×1,3); validación de velocidad en servidor pendiente. |
| 9 Interfaz y flujo | Parcial: resumen de muerte, venganza, votación de mapa y «JUGAR OTRA VEZ». |
| 15 Lighting.Technology | No se puede cambiar desde la barra de comandos (capacidad RobloxScript). |
| 12 Tienda y pase | Prohibido publicar productos o gastar Robux sin que Ssbenja lo pida. |

## Prompts (ordenados por impacto)

Antes de empezar: conectar el MCP de Studio, guardar una copia del place y usar el modo plan en los prompts 1, 2, 8 y 11. No pasar al siguiente prompt hasta cumplir sus criterios de prueba.

### 0. Preparar el proyecto (sin cambios)
- Crear un CLAUDE.md corto con:
  - dónde está cada sistema;
  - las reglas del juego;
  - cómo probar.
- Hacer una lista de problemas ordenada por gravedad, con archivo y línea:
  - daño calculado en el cliente;
  - RemoteEvents sin validar;
  - `wait()` o BodyVelocity obsoletos;
  - errores en consola;
  - partes sin anclar.
- No editar scripts en este paso.

### 1. Disparos validados en el servidor
- El cliente hace el raycast desde la cámara (ViewportPointToRay), dibuja el disparo al instante y envía origen, dirección, objetivo y parte impactada.
- El servidor descarta el disparo en silencio si falla cualquiera de estas comprobaciones, en este orden:
  1. El arma es la del nivel actual del jugador.
  2. Cadencia: tiempo desde el último disparo ≥ 60/RPM − 10 %.
  3. Munición contada en el servidor.
  4. Origen a 6 studs o menos de la cabeza del tirador.
  5. Ángulo hacia el objetivo dentro de una tolerancia.
  6. Impacto a 10 studs + margen por ping de la posición del objetivo, y dentro del alcance del arma.
  7. Raycast del servidor sin paredes en medio.
- El servidor calcula el daño (cuerpo, cabeza, caída por distancia) y lo aplica con `Humanoid:TakeDamage`.
- Los trazadores de otros jugadores van por UnreliableRemoteEvent.
- Cada disparo rechazado suma 1 al atributo "Sospecha".

**Criterios de prueba:**
- Los disparos normales hacen daño.
- 100 disparos en 1 s solo aplican los que permite la cadencia.
- Un disparo a través de una pared no hace daño.

### 2. Reglas del Gun Game
- Escalera fija de armas: pistolas → escopetas → subfusiles → rifles → ametralladoras → francotiradores → especiales → cuchillo dorado.
- Bajas:
  - Cada baja sube 1 arma; varias bajas a la vez cuentan como una.
  - Una asistencia (25 % o más del daño a alguien que murió en los últimos 5 s) cuenta como media baja.
- Retrocesos:
  - Matar con cuchillo baja 1 arma a la víctima y el atacante no sube.
  - Caer del mapa o suicidarse baja 1 arma.
- Fin de partida:
  - Gana la primera baja con el cuchillo dorado.
  - A los 8 min gana el nivel más alto; si hay empate, quien tenga menos muertes.
- Protección de 2,5 s al aparecer, que se cancela al disparar.
- Quien entra a mitad de partida empieza con el arma del último lugar.

### 3. Spawns inteligentes
- Puntaje de cada spawn:
  - suma la distancia al enemigo más cercano;
  - −500 si un enemigo tiene línea de vista;
  - −700 si alguien murió ahí en los últimos 7 s, recuperando 100 por segundo.
- Se elige al azar entre los 3 mejores.
- Cada spawn mira hacia un camino, no hacia una pared.
- Añadir spawns neutrales en el centro.

**Criterios de prueba:**
- En 50 apariciones, ningún spawn elegido tiene línea de vista a un enemigo a menos de 30 studs.
- Nadie aparece mirando a una pared a menos de 5 studs.

### 4. Sensación de disparo
- Viewmodel:
  - Dentro de la cámara, sin colisión ni sombra.
  - Se retrae si un raycast de 2 studs toca una pared.
- Resortes (módulo Spring), creados una sola vez:
  - uno de cámara y uno de viewmodel, con ejes separados.
- Retroceso:
  - Patrón por número de bala, que se reinicia tras 0,5 s sin disparar, más un poco de ruido.
- Balanceo y bob:
  - Balanceo con el ratón: dx/200 y dy/200.
  - Bob al caminar multiplicado por dt×60.
- Apuntar:
  - Transición de 0,2 s con curva Quart Out.
  - FOV de 70 a 58, y de 70 a 20 con francotirador.
- La cámara se actualiza con `BindToRenderStep` en `RenderPriority.Camera`.

### 5. Respuesta al impacto y a la eliminación
- Hitmarker blanco; rojo y más grande al matar.
- Tres sonidos distintos: impacto, cabeza y eliminación. Al matar, el resto baja un 30 % durante 0,3 s.
- Números de daño pequeños, amarillos en la cabeza.
- Efectos en la superficie según el material, y casquillo eyectado.
- Disparo:
  - Fogonazo con `ParticleEmitter:Emit` y una luz breve.
  - Tono del sonido ±5 %.
- Sacudida de pantalla leve.
- Avisos:
  - "+1 ARMA" con el ícono de la siguiente arma.
  - Anunciador para: primera sangre, arma final y "queda 1 baja".
- Vibración (HapticEffect) en móvil y mando.
- Los emisores se crean una vez y se reutilizan; el número de instancias debe quedarse estable.

### 6. Sprint y deslizamiento
- Velocidades:
  - Caminar 16, correr 23 y agachado 8.
  - FOV de 70 a 80 al correr.
- Deslizar:
  - LinearVelocity a 1,35 × la velocidad de carrera.
  - Decae en 0,7 s con v = v·k^(dt·60), y tiene 0,8 s de espera.
  - En subida frena y en bajada acelera.
  - Saltar mientras se desliza mantiene la velocidad horizontal.
- Velocidad según el arma: cuchillo +10 %, francotirador −20 %, ametralladora −15 %.
- Cámara:
  - Se inclina al girar, como máximo 5°.
  - Se hunde un poco al aterrizar.
- Comprobar el techo con un raycast antes de dejar de agacharse.
- Pasos según `FloorMaterial`, audibles en 3D.
- En el servidor:
  - Medir la velocidad horizontal media cada segundo contra el máximo + 35 %.
  - Si se pasa, devolver al jugador a la última posición válida y sumar sospecha.

### 7. Auditar y arreglar el mapa
- Listar:
  1. Partes sin anclar.
  2. Caras superpuestas en el mismo plano (z-fighting), buscadas con GetPartBoundsInBox.
  3. Partes por debajo del límite de caída.
  4. Decals en caras de más de 8×8 studs.
  5. Props pequeños con CollisionFidelity Default o Precise.
  6. Decoración con CanQuery activado.
  7. Puertas y escaleras sin salida.
  8. Spawns que no se conectan entre sí.
  9. Huecos por los que se cae del mapa.
- Arreglar lo que sea seguro:
  - Anclar las partes sueltas.
  - Poner CanQuery=false en la decoración.
  - Mover 0,01 studs las caras coplanares.
  - Cambiar los Decals grandes por Texture.
  - Poner CollisionFidelity Box o Hull en los props.
- Puertas o escaleras falsas: quitarlas o convertirlas en accesos reales.

### 8. Mapa de tres carriles
- Estructura:
  - 3 carriles (interior, medio y exterior) unidos por carriles cruzados.
  - Como máximo 3 entradas por zona, y ninguna zona con una sola salida.
- Medidas:
  - De 150 a 200 studs por lado.
  - Pasillos de 10 studs o más de ancho y paredes de 10 studs o más de alto.
  - Grilla de 5 studs con ángulos de 90°.
- 3 alturas, con escaleras que siempre llevan a algún sitio.
- Cobertura:
  - Baja (3–4 studs) en las zonas abiertas.
  - Suelta en el centro.
  - Una esquina de emboscada junto a cada punto alto.
- Un punto de referencia visual por zona.
- Volumen de muerte bajo el mapa.
- Ninguna línea de visión de más de 120 studs.

### 9. Interfaz y flujo de partida
- HUD:
  - "Arma 7/20" con el ícono de la siguiente arma.
  - Quién va primero.
  - Mira, munición y vida.
  - Feed de eliminaciones.
  - Flechas que indican de dónde viene el daño.
- Configuración de la interfaz:
  - `ResetOnSpawn=false`.
  - `TextScaled` con un tamaño mínimo de 9.
- Tabla de puntuación con Tab, ordenada por arma.
- Resumen de muerte:
  - Asesino, arma, distancia, vida que le quedó y marca de venganza.
  - La cámara sigue al asesino 2,5 s.
- Ciclo de partida:
  1. Partida de 8 min como máximo.
  2. Repetición de la eliminación ganadora.
  3. Podio con los 3 primeros, MVP, XP y monedas.
  4. Votación de mapa.
- Anuncios en el chat con `DisplaySystemMessage`.

### 10. Que nadie se rinda
- Líder:
  - Lleva un Highlight reutilizado, visible para todos.
  - Matar al líder da +50 % de XP.
- Némesis (quien te mató 3 veces): matarlo da 25 de vida extra temporal y aparecer 1 s antes.
- Cuchillo dorado:
  - Quien lo lleva aparece en el minimapa de todos cada 30 s.
  - Da doble salto y mata de un golpe por la espalda.
- Matar a alguien que apareció hace menos de 3 s no sube arma.
- Granjeo: si dos jugadores se matan entre sí más de 4 veces en 60 s, sus bajas mutuas dejan de contar.

### 11. Progresión que engancha
- Guardado con ProfileStore, solo desde el repositorio oficial.
- Experiencia y monedas:
  - XP con una curva suave.
  - Prestigio al nivel 50.
  - Monedas que solo se ganan jugando.
- Misiones:
  - 3 diarias (fácil, media y difícil) y 1 semanal.
  - Racha de días con premio creciente.
- Pantalla final con barras animadas.
- Guardar al salir, cada 2 minutos y en BindToClose.
- Registrar la economía con `LogEconomyEvent`.

### 12. Tienda y pase de temporada éticos
- Solo cosméticos.
- Compras:
  - `ProcessReceipt` idempotente.
  - Nada de cajas aleatorias pagadas.
  - Nada de urgencia ni descuentos falsos.
- Pase de 30 días con pista gratis y premium.
- **No publicar productos ni pases reales sin que Ssbenja lo pida.**

### 13. Jugar con amigos
- Botón de invitar (`PromptGameInvite`).
- Premio por amigo referido (`ReferredByPlayerId`), una sola vez.
- Grupos (`PartyId`).
- Rankings:
  - Global con OrderedDataStore.
  - Semanal con MemoryStore.
- Filtrar el texto de los jugadores con `FilterStringAsync`.

### 14. Móvil y rendimiento
- Controles:
  - Input Action System.
  - Botones al alcance del pulgar.
  - AimAssistController.
- Pantalla:
  - `ScreenInsets` y `UIScale`.
- Rendimiento:
  - Decoración sin colisión ni consultas.
  - Texturas de 512 px como máximo.
- Metas:
  - Menos de 1.000 draw calls.
  - 60 FPS en el emulador de teléfono.
  - Número de instancias estable tras 10 min.

### 15. Audio y luz que ayudan a jugar
- Audio:
  - API nueva (AudioPlayer, Wire, AudioEmitter, AudioListener).
  - Disparo cercano + cola lejana para cada arma.
  - Grupos de volumen, con prioridad para los pasos enemigos.
  - Reverb distinto dentro y fuera.
- Luz:
  - LightingStyle con `PrioritizeLightingQuality=false`.
  - Atmosphere poco densa.
  - Sin DepthOfField en partida.
  - Tinte rojo con menos de 30 de vida.

### 16. Medir dónde se van los jugadores
- Embudo de primera vez: entró → apareció → primer disparo → primera baja → arma 5 → terminó la partida → empezó otra.
- Embudo por partida, con un GUID.
- Bienvenida con 3 indicaciones y un premio al terminar la primera partida.

### 17. Tercera persona y muerte
- Hacia dónde mira cada jugador:
  - Se envía 8 veces/s por UnreliableRemoteEvent.
  - Los demás clientes giran el cuello (Neck) y la cintura (Waist).
- Arma en tercera persona con BodyAttach.
- Ragdoll con BallSocketConstraint, que se limpia a los 5 s.
- Sonidos de recarga con `GetMarkerReachedSignal`.

### 18. Detección de trampas con puntaje
- Qué suma sospecha:
  - Disparos rechazados.
  - Velocidad imposible.
  - Más de 3 s en el aire sin motivo.
  - Cadencia robótica.
  - Rachas de disparos a la cabeza idénticos.
- Escalada: registrar → corregir → Kick → BanAsync. Nunca un ban por una sola detección.
- Un RemoteEvent trampa que el juego nunca usa.
- Límite de frecuencia por RemoteEvent.
- Registro en un DataStore.

### 19. Modos y contenido nuevo
- Escaleras de armas como datos:
  - Normal.
  - Solo pistolas.
  - Rotación cada 20 s.
  - Aleatoria.
- Votación de modo y mapa.
- Evento de fin de semana con doble XP.
- Registro de cambios dentro del juego.

**Estado (13-12-2026, commit 2af94fe): hecho.**
- Escaleras en `src/shared/Ladders.luau`: Clásico (25), Solo pistolas (Chispa, Víbora, Cobalto y Bengala ×3 + cuchillos = 13), Rotación (todas menos los cuchillos avanzan un puesto cada 20 s) y Aleatoria (barajado por partida).
- El servidor publica la escalera en el atributo `Ladder` y `WeaponConfig.SetLadder` la aplica igual en servidor y clientes. Una lista inválida vuelve a la clásica.
- Voto de modo en la sala; sin votos gana el Clásico.
- Doble XP sábado y domingo (hora de Chile). Lo decide el servidor en `PlayerData.AddXP`; la sala muestra el aviso y la pantalla de recompensas, el ×2.
- Registro de cambios en MENÚ → NOTICIAS (`src/shared/Changelog.luau`).
- Probado en Studio: aparecen los botones de modo y el aviso de doble XP; la rotación cambia el arma del nivel 1 (Halcón XR → Zumbido V) con aviso; NOTICIAS muestra la versión 1.9. 76 pruebas.
- Sin probar: los modos Solo pistolas y Aleatoria en partida, el voto con clic (en la prueba el modo estaba forzado) y la lista de cambios desplazada hasta abajo.

## Investigación de respaldo (resumen)

### Puntos clave
- Studio trae un servidor MCP para:
  - leer y editar scripts;
  - ejecutar Luau;
  - lanzar pruebas;
  - leer la consola y capturar la pantalla.

  Guía: https://create.roblox.com/docs/en-us/studio/mcp
- El servidor decide el daño y el cliente solo dibuja: https://create.roblox.com/docs/scripting/security/security-tactics
- La sensación de un arma está sobre todo en la reacción al impacto (Naughty Dog, GDC 2024).
- Mapas de 3 carriles y spawns que no te matan al aparecer: https://create.roblox.com/docs/tutorials/curriculums/environmental-art/greybox-your-environment
- Móvil:
  - Cerca del 65 % de los jugadores usa Android, y el 60 % de esos teléfonos tiene 2–4 GB de RAM.
  - Meta: 60 FPS y menos de 1.000 draw calls.
  - Guía: https://create.roblox.com/docs/performance-optimization/test-on-hardware
- Algoritmo de Roblox:
  - Desde junio de 2026 mira 28 días.
  - Premia terminar la primera partida y jugar con amigos.
- Monetización: solo cosméticos.
- No usar kits de la Toolbox. Knit y Red están archivados.

### Sensación de disparo
- Viewmodel:
  - Se clona en la cámara y se anima contra weaponRootPart.
  - Animaciones con `Play(0)`.
- Resortes: se crean una vez. Damper 1 = sin rebote.
- Retroceso: separar la patada de cámara del retroceso visual del viewmodel. Patrón por tabla, aprendible como en CS o Valorant.
- Apuntar:
  - Valorant usa ×1,25 ≈ FOV 58, y ×3–4 con francotirador.
  - Entrar en 0,15–0,25 s se siente ágil.
- Valores de referencia de Valorant:
  - Vandal: 160 a la cabeza y 40 al cuerpo.
  - Phantom: 39 al cuerpo hasta 15 m.
- Hitmarker de Call of Duty: es una señal aprendida, así que no hay que cambiar el sonido.
- Sacudida de pantalla: en dirección contraria al disparo (Vlambeer).

### Registro de impactos y trampas
- TakeDamage respeta el ForceField; escribir Health directamente se lo salta.
- Compensación de latencia:
  - Buffer de 1 s de CFrames.
  - Rebobinar como máximo 200–250 ms.
  - Empezar sin rebobinado y con tolerancias amplias.
- Canales:
  - Impactos por RemoteEvent normal.
  - Lo cosmético por UnreliableRemoteEvent: menos de 1.000 bytes y unos 500 mensajes/s como máximo.
- Raycast:
  - `workspace:Raycast` llega a 15.000 studs.
  - RespectCanCollide es false por defecto.
- FastCast2 es la versión mantenida, solo para proyectiles.
- Server Authority todavía no está maduro: mejor el modelo clásico con validación.

### Movimiento
- WalkSpeed lo controla el cliente.
- BodyVelocity y similares están obsoletos; usar LinearVelocity, AlignOrientation, AlignPosition y VectorForce.
- Deslizar:
  - Con decaimiento dependiente de dt.
  - Raycast a la normal del suelo.
- Agacharse bajando HipHeight vuelve inestable al personaje.
- Validar en el servidor la velocidad media en XZ, con tolerancia del 25–40 %.
- Animaciones:
  - Una animación solo carga si el dueño del juego también es dueño de la animación.
  - Ragdoll con BallSocketConstraint.

### Mapas
- Tamaño FFA: 180–240 studs por lado, o unos 150–200 para 6–12 jugadores.
- Cobertura baja mejor que alta; cobertura suelta en el centro.
- Spawns:
  - Peso base 1000; −500 con un enemigo cerca; −700 si alguien murió hace poco.
  - Elegir entre los 3 mejores.
- Errores típicos:
  - z-fighting: mover 0,01 studs.
  - Decal grande: cambiarlo por Texture.
  - Paredes invisibles: CollisionFidelity Box o Hull.

### Audio y luz
- Lighting.Technology es de solo lectura; se reemplaza por LightingStyle y PrioritizeLightingQuality.
- Highlight:
  - El primero es el más caro.
  - Reutilizarlo cambiando Enabled.
  - AlwaysOnTop solo para el líder o el némesis.
- Audio:
  - API AudioPlayer → Wire → AudioEmitter.
  - Subida gratuita de 2.000 archivos cada 30 días con cuenta verificada.
  - Overwatch sube el volumen de las amenazas cercanas y de los pasos enemigos.

### Rendimiento y móvil
- Texturas:
  - 512 px como máximo, y la mayoría de menos de 256.
  - Transparencia 0 o 1.
- Partículas: crearlas una vez y lanzar con `:Emit()`.
- Herramientas:
  - Medir con Shift+F2 (estadísticas de render) y Ctrl+F6 (MicroProfiler).
  - Vigilar LuaHeap y el número de instancias.
- Probar en un teléfono real durante 10–15 min.
- Controles:
  - ContextActionService ya no se recomienda; usar el Input Action System.
  - `ScreenInsets = CoreUISafeInsets`.

### Retención y monetización
- D1, D7 y D30: diversión en 5 min o menos; actualizaciones pequeñas cada 2–4 semanas.
- AnalyticsService: solo funciona en el servidor y en juegos publicados. Funciones de embudo, economía y eventos personalizados (máximo 100 nombres).
- Creator Rewards: 5 Robux por cada Active Spender, y 35 % de las primeras compras de quien llega por un enlace compartido.
- Video recompensado: siempre opcional.
- Pase de temporada: de un mes y con 10 niveles.
- Límites de DataStore: 60 + 40 por jugador por minuto.

### Juegos del género
| Juego | Armas | Detalles |
|---|---|---|
| CoD | 20 | La víctima baja 1 arma |
| CS Arms Race | 16–17 | Cuchillo dorado al final |
| Krunker | 20 | Partidas de 4 min |
| Arsenal | ~32 | Asistencias que suben de arma, curación al matar, pistola y cuchillo dorados |
| RIVALS | — | Misiones por arma y campo de tiro |

### Interfaz y social
- Interfaz:
  - El jugador debe saber en qué arma va, quién va primero y por qué murió.
  - Repetición solo de la eliminación ganadora.
  - Quien entra a mitad de partida empieza con el arma del último lugar.
- Social:
  - Invitaciones con datos de entrada de hasta 200 caracteres.
  - Grupos de hasta 6.
  - Servidores reservados con TeleportAsync.
  - Notificaciones solo para mayores de 13 que las aceptan, como máximo 1 al día.

### Herramientas
- Activar el MCP de Studio: Assistant → Manage MCP Servers. El servidor `studio-rust-mcp-server` está archivado.
- Herramientas que sí usar:
  - Rojo 7.7, Rokit, Selene, StyLua y luau-lsp.
  - RbxUtil, Nevermore Spring, ProfileStore, Zap o Blink, FastCast2 e Iris.
- No usar:
  - Knit, Red, Aftman, FastCast original y Packet.
  - Kits de armas de la Toolbox.
  - Copias de Moon Animator.
- Señales de alarma en modelos de la Toolbox: `require(número)`, `getfenv`, `setfenv`, `loadstring` y texto codificado.
