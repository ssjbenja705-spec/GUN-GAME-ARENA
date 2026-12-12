# Auditoría con la Skill "roblox-game-design" (modo B, level-up)

Fecha: 2026-12-11. Skill: `jestermaxdelta/roblox-building-skill`, instalada en `~/.claude/skills/roblox-game-design`
(más 13 skills enfocadas `roblox-*`). Método: `references/audit-existing-game.md` (§3 tarjeta de 10 dimensiones,
§4 triaje, §6 prioridad, deuda de reglas de la casa).

**Alcance y límites (honesto):** auditoría estática, leyendo el repositorio. Sin panel de analíticas (no hay
D1/D7/PTR), sin prueba en móvil real y sin Studio MCP. Por eso cada dimensión que depende de métricas queda con
tope 3, y todo hallazgo va marcado "estático, no medido" salvo que diga otra cosa.

## Tarjeta (0–5)

| # | Dimensión | Nota | Evidencia (estático salvo indicación) |
|---|---|---|---|
| 1 | Primera sesión | 2 | Menú y lobby antes de jugar (`LobbyScreen`, botón JUGAR); sin eventos de embudo |
| 2 | Bucle principal | 3 | Gun Game de 25 niveles con bots, partida completa probada antes en PC (`docs/INFORME_PRUEBAS.md`) |
| 3 | Progresión | 2 | `ProgressionManager` existe; sin números de nivel ni de abandono |
| 4 | Retención | 2 | Desafíos (`ChallengeService`); sin calendario de actualizaciones medido |
| 5 | Monetización | 2 | `StoreService` existe; no auditado a fondo (no es el objetivo pedido) |
| 6 | UI/UX | 3 | Controles táctiles completos en `TouchLayout`; calculé las distancias entre centros y ningún par de botones se solapa. La captura de móvil con "Letal/Táctico/Cambiar" no corresponde a este código (no existen esos botones aquí) |
| 7 | Arte y reglas de la casa | **1** | ~11 500 Parts primitivas visibles en los mapas (Frontera 5 486, Prueba 59 2 696, Marea Negra 1 346). La regla "todo desde Blender" se incumple → tope 1. Mallas Blender ya presentes: armas reales, manos MPFB, props GGProps, casco del barco |
| 8 | Rendimiento | 2 | `StreamingEnabled` no se configura; mapas de miles de piezas creados enteros; sin perfiles de calidad para el mapa |
| 9 | Seguridad | 3 | Daño y combate en servidor (`CombatManager`), `AntiExploitManager`; `loadstring` solo en `tools/studio` (herramientas de editor, no se publican) |
| 10 | Descubrimiento | 1 | Sin acceso a la página del juego ni a miniaturas: no evaluado |

Total 21/50 (solo para comparar en la próxima auditoría).

## Triaje

No hay números, así que el árbol §4 no puede elegir por métricas. Sin bloqueos T0 conocidos (sin pérdida de datos,
compras ni geometría atravesable comprobada). Lo siguiente es T2 (rendimiento en móvil) y la **deuda de reglas de
la casa** (arte), que el objetivo del dueño —presentación tipo Black Ops 2— pone en primer plano.

Decisión: **sprint de mejoras rápidas**, no reconstrucción (la regla §6: el bucle funciona; la deuda de arte nunca
justifica reconstruir por sí sola).

## Plan priorizado (Prioridad = Impacto × Confianza ÷ Esfuerzo)

| # | Acción | Imp. | Conf. | Esfuerzo | Estado |
|---|---|---|---|---|---|
| 1 | Viewmodel: mano derecha cerrada en la empuñadura con el **índice en el gatillo**, mano izquierda de apoyo, encuadre más cercano, sin mangas gigantes | 4 | 0.7 | 6 h | Hecho (f18bb0c, 911e54a): pistola y rifles comprobados en Blender con las cuentas del juego; mano izquierda bajo el guardamanos y antebrazo completo. Falta importar `GGHands.glb` |
| 2 | Retículas propias al apuntar: visor telescópico (Precisión), holográfica (Rifles, Ráfagas), punto rojo (Automático, Subfusiles), anillo de energía (Energía) | 3 | 0.7 | 4 h | Hecho en código (`src/client/ReticleController.luau`) |
| 3 | Botones táctiles que se solapan | – | – | – | Descartado: el código actual no tiene solapes (comprobado por cálculo) |
| 4 | Rendimiento móvil | 5 | 0.4 | 6 h | Parcial: piezas del mapa sin eventos de contacto y ~1 000 piezas pequeñas sin sombra. `StreamingEnabled` NO se activa: la pantalla de carga cuenta las piezas del mapa y el minimapa las lee; con streaming esperaría hasta el tiempo límite y el minimapa saldría incompleto. El modo de bajo rendimiento ya existe |
| 5 | Deuda de arte, por visibilidad: 1) vistas desde los puntos de aparición, 2) camino principal, 3) periferia. Un kit cada vez, con la misma huella y colisión | 3 | 0.7 | 10 h por mapa | Parcial: 5 modelos nuevos de Blender con textura horneada (farola, banco, barril, puesto del mercado, fuente) sustituyen a sus piezas en los 4 mapas (Frontera 18+10+8, Prueba 59 8+2+2, Mirador 20+4+4+8+1), además de pinos, árboles, vagones, contenedores y coches. Los edificios siguen siendo piezas; ver `docs/props_nuevos.png` |
| 6 | Mapa nuevo **original** de arena compacta (barrio de dos casas, tres carriles) inspirado en la escala de los mapas de Black Ops 2, hecho entero en Blender | 3 | 0.4 | 30 h | Hecho: MIRADOR (pueblo de montaña de tres carriles, simetría especular, torre del reloj como hito, terraza elevada conectada con la 2.ª planta del hostal); 3 371 piezas, `assets/blender/map_mirador.py`, vista `docs/mirador_vista.png`. Falta probarlo en Roblox |
| 7 | Iluminación por mapa con clave, relleno y contorno (`lighting-and-atmosphere.md`) | 3 | 0.7 | 4 h | Hecho (4d6d854): clave cálida (`ColorShift_Top`), rebote frío (`ColorShift_Bottom`), sol inclinado (`GeographicLatitude`), saturación de Frontera dentro del rango seguro (−0.18) |

Nota sobre Nuketown, Standoff e Hijacked: son diseños de Activision. No se copian su trazado, sus nombres ni sus
recursos. Se toma lo que los hace buenos (mapas pequeños de tres carriles, líneas de visión cortas, un punto de
referencia fuerte en el centro, mucho detalle de props) y se aplica a mapas propios. Marea Negra ya sigue la idea
de "combate en un barco".

## Reglas de la casa que se aplican a lo nuevo

- Todo modelo visible sale de Blender; nada generado ni de la Toolbox.
- Todo lo que el jugador pisa o toca tiene colisión; el viewmodel no.
- Compatibilidad PC y móvil; nada de configuración crítica solo en el cliente.

## Qué no se verificó

- Nada de este sprint se probó dentro de Roblox (por petición del dueño: trabajar sin controlar la pantalla).
- Las retículas se comprobaron compilando (`--!strict`) y revisando el código; falta verlas en pantalla en PC y móvil.
- La pose de la mano se comprobó en Blender, reproduciendo las mismas cuentas del juego (`vmview.py`), no en Roblox.

## Prueba manual pendiente (cuando se agregue a Roblox)

1. Importar `C:\Users\DOCENTE\GunGameDownloads\import\GGHands.glb`, ejecutar `setup_materials` y sincronizar.
2. Jugar con CHISPA (pistola): el índice debe entrar al guardamonte y la mano envolver la empuñadura.
3. Apuntar con LINCE (Precisión): visor negro con lente. Con RÁFAGA: holográfica. Con AVISPA: punto rojo.
4. Repetir en el emulador de móvil: las retículas deben quedar centradas y del mismo tamaño relativo.


## Pasos para pasarlo a Roblox (actualizado)

1. En Studio, con el Importador 3D, importar desde `C:\Users\DOCENTE\GunGameDownloads\import\`: `GGHands.glb` y `GGProps.glb` (sustituir los anteriores).
2. Ejecutar `tools/studio/setup_materials.luau` en la barra de comandos (mueve las manos a `ReplicatedStorage.GunGame.Assets` y los objetos a `ServerStorage.GGProps`).
3. Ejecutar `tools/studio/sync_from_github.luau` para traer los scripts del último commit (mapa MIRADOR incluido).
4. Probar en PC y móvil: manos y retículas al apuntar, los 4 mapas en la votación y MIRADOR completo.
5. Publicar solo cuando tú lo confirmes.
## Audio y sensación de disparo (skill vfx-and-audio)

- Diagnóstico: los impactos de bala eran mudos (el sonido `Impact` estaba subido pero ningún script lo reproducía); sin límite de voces las armas automáticas apilaban copias; distancias de sonido iguales para todo; los disparos lejanos sonaban igual que los cercanos.
- Cambios (solo cliente, sin audios nuevos): impacto con tono por superficie (metal agudo, madera/tierra grave) y también para balas ajenas que pegan cerca; distancia por categoría con InverseTapered y puerta de distancia; tope por sonido (corta la copia más antigua) y global (16 táctil / 24 PC); variación de tono ±4 % y volumen en sonidos frecuentes; disparos ajenos a 0,75 y con agudos atenuados a partir de 60 studs; la música y el ambiente bajan ~4 dB 0,4 s con explosiones cercanas.
- Pendiente de verificar en partida real: balance en altavoz de móvil con el servidor lleno.
