# Renovación visual y técnica — registro por etapas

Proyecto: GUN GAME: ARENA (lugar 85254119615154, repo `ssjbenja705-spec/GUN-GAME-ARENA`).
Regla de este registro: solo se anota como hecho lo que se ejecutó y se comprobó. Lo no comprobado va en "Falta".
Las capturas de referencia (juegos comerciales) se usan solo como guía de calidad: luz, desgaste, densidad
de detalle, manos con guantes, HUD discreto. No se copian modelos, logotipos, mapas ni interfaz de ningún juego.

---

## ETAPA 1 — Análisis del proyecto existente (hecho)

### Qué hay y funciona (comprobado antes en Studio, ver `docs/INFORME_PRUEBAS.md`)
| Área | Estado actual | Archivos |
|---|---|---|
| Juego Gun Game, 25 niveles, bots, rondas, resultados | Funciona (partida completa probada en PC) | `src/server/MatchManager`, `CombatManager`, `BotManager`, `src/shared/Rules` |
| Mapas | 3 mapas generados en Blender → datos → reconstruidos en el servidor (Marea Negra, Prueba 59, Frontera) | `assets/blender/*.py`, `tools/gen_map_data.luau`, `src/server/MapBuilder`, `MapService`, `MapData_*` |
| HUD PC y móvil | Minimapa con brújula, zonas, salud, killfeed, controles táctiles | `src/client/HUD`, `InputController`, `src/shared/TouchLayout` |
| Viewmodel | Brazos hechos con piezas (Parts) + arma; balanceo, retroceso, apuntado | `src/client/WeaponController`, `src/shared/WeaponRig` |
| Sonido | Audios propios subidos (disparos por arma, ambiente desierto/océano/pueblo, UI) | `src/shared/AudioIds`, `AudioConfig`, `src/client/AudioController`, `AmbienceController` |
| Iluminación | Por mapa (hora, niebla, atmósfera, corrección de color) | `src/shared/MapConfig`, `src/server/MapService` |
| Pruebas automáticas | 50 pruebas Lune | `tests/run.luau` |

### Problemas detectados (lo que separa el juego de las referencias)
1. **Geometría de bloques**: los mapas están hechos con miles de Parts (Prueba 59 ≈ 2 700, Frontera ≈ 5 500).
   Tienen buena composición, pero vagones, árboles, coches y contenedores se ven como cajas.
2. **Materiales**: solo materiales de Roblox (Concrete, Metal, Brick...) con color; no hay texturas PBR propias
   (color + normal + rugosidad), así que todas las superficies se parecen.
3. **Manos**: los brazos del viewmodel son bloques; no hay dedos, pulgar, guante ni muñeca modelados.
4. **Streaming**: `Workspace.StreamingEnabled` no se configura en el código; los mapas se crean enteros.
5. **Cosméticos**: existe un sistema de cosméticos (tarjetas, emblemas, títulos, efectos, packs de créditos)
   en `CosmeticsConfig`, `MenuScreens` (tienda/taquilla), `MatchScreens`, `WeaponController`, `CombatManager`,
   `Main.server`. El encargo pide eliminar skins y menús de apariencias. (La "skin" de mapa de Marea Negra
   no es un cosmético de jugador: son las mallas del barco; se conserva.)
6. **Ajustes gráficos**: hay `SettingsSchema`, pero sin perfiles de calidad (bajo/medio/alto) para el mapa.
7. **Sonido ambiente**: hay tres ambientes, sin capas por zona (interior/exterior), sin reverberación por sala.

### Herramientas disponibles en este equipo (comprobado)
| Herramienta | Estado |
|---|---|
| Blender 5.2 | Instalado; se ejecuta en modo consola desde los scripts (`blender -b --python ...`) |
| Roblox Studio | Instalado; control por pantalla (computer-use) ya usado para sincronizar, probar y publicar |
| Poly Haven | Web pública con API; recursos CC0 → se descargan y se registra la licencia de cada uno (Etapa 2) |
| Material Maker | **No instalado** en este equipo (ver Etapa 2) |
| Lune | Instalado (genera datos y ejecuta las pruebas) |

### Plan de etapas
| Etapa | Trabajo |
|---|---|
| 2 | Copia de seguridad (etiqueta git + zip), biblioteca de materiales Poly Haven (CC0) en `assets/materials/`, estado de Material Maker |
| 3 | Objetos 3D en Blender que sustituyen a los bloques: pinos, árboles, cisterna, vagón, contenedor, 5 vehículos (en curso) |
| 4 | Texturas: horneado de color/desgaste/oclusión + PBR de Poly Haven para suelos, paredes, metal |
| 5 | Iluminación por mapa ajustada con capturas, luces interiores, perfiles de calidad |
| 6 | Manos con dedos en Blender (esqueleto) + poses; integración en el viewmodel |
| 7 | HUD: revisión de tamaños/transparencias contra las referencias; quitar menús cosméticos |
| 8 | Sonido por zonas + reverberación interior |
| 9 | Streaming, nivel de detalle, límites de partículas |
| 10 | Pruebas en Studio (PC + simulador), corrección, publicación, informe |

---

## ETAPA 2 — Herramientas, recursos y copia de seguridad (hecho)
- Copia de seguridad: etiqueta git `respaldo-pre-renovacion` + `../respaldos/GunGame_respaldo_2026-12-10.zip` (514 archivos, 78 MB).
- Poly Haven: `tools/fetch_polyhaven.py` descargó 14 materiales PBR CC0 (color, normal OpenGL, rugosidad; 1k y 2k)
  en `assets/materials/polyhaven/`, con autor y enlace de cada uno en `LICENCIAS.md`. Las 2k no se suben a git (regenerables).
- Material Maker: **no usado**. No está instalado y la versión 1.8 no exporta por línea de comandos (comprobado en su
  código fuente: los argumentos solo abren proyectos). Requiere descargar `material_maker_1_8_windows.zip` (104 MB,
  GitHub oficial) y manejarlo por pantalla: pendiente de permiso. Los materiales procedurales se hicieron en Blender.
- Problema encontrado y resuelto: la ruta de esta carpeta supera el límite de 260 caracteres de Windows con los nombres
  largos de texturas (Blender y git fallaban). Solución: copia a ruta corta en `build_matlib.py` y `git config core.longpaths true`.

## ETAPAS 3-4 — Objetos 3D y materiales (hecho en Blender; falta Studio)
- `assets/blender/build_props.py` + `propkit.py`: pino, árbol de hoja, vagón cisterna, vagón cerrado (y abierto),
  contenedor, turismo, pickup, furgoneta, camión, autobús. Texturas horneadas con Cycles (color + óxido/churretes/suciedad
  + oclusión), 512–1024 px. Todas las mallas < 19 000 triángulos (comprobación automática). Salida `GGProps.glb`.
- Fallo corregido: en Blender 5 no se aplicaba el suavizado (`shade_smooth_by_angle` no existe); ahora se usa
  `shade_smooth()` + `set_sharp_from_angle()`. Comprobado en render.
- Mapas: 127 marcadores (GGProp/GGPropKind) en Prueba 59 y Frontera. `MapService.applyProps` coloca las mallas sobre
  ellos y deja invisibles los bloques, que conservan colisión e impactos. Matemática verificada en Lune (error < 1e-6 studs).
- `build_matlib.py` → `GGMaterials.glb` (14 placas PBR). `tools/studio/setup_materials.luau` crea las MaterialVariant y
  sustituye Concrete, Brick, CorrodedMetal, Metal, DiamondPlate, WoodPlanks, Wood, Asphalt, Pavement, Pebble, Ground, Plaster, Slate.

## ETAPA 6 — Manos (hecho en Blender y código; falta Studio)
- `assets/blender/build_hands.py`: guante (marrón coyote, protecciones de goma) con palma/dorso, puño con velcro y
  15 falanges por mano (dedos con 3 falanges, pulgar articulado); mano izquierda = reflejo. 34 mallas, 16 192 triángulos.
- Poses calculadas, no a ojo: cada articulación se cierra hasta quedar a 0,006 studs de la empuñadura. Holgura mínima
  medida: índice 0,0062 · corazón 0,0065 · anular 0,0061 · meñique 0,0061 studs. Prueba automática que lo verifica.
- `src/shared/HandRig.luau` (generado) + `WeaponController`: cinemática directa por fotograma; índice en el gatillo que
  se contrae al disparar y sale al correr, dedos que se abren en la recarga y se cierran al equipar, leve movimiento en reposo.
  Si no existen las plantillas `GGHands`, se usan las manos anteriores (nada se rompe).
- Animation Editor: no usado; las animaciones de dedos son procedurales en código (más ligeras y sin subir animaciones).

## ETAPA 7 (parcial) — Cosméticos retirados (hecho)
- `GameConfig.CosmeticsEnabled = false`: el servidor no aplica camuflajes/uniformes (ni a bots) e ignora Equip/Buy;
  el cliente no los muestra; el menú principal ya no tiene PERSONALIZACIÓN ni TIENDA. Datos guardados intactos.

## Pruebas ejecutadas
- `lune run tests/run.luau`: **53 correctas, 0 fallidas** (3 nuevas).
- Renders de comprobación en Blender (objetos y manos con empuñadura).

## Falta (no hecho ni probado todavía)
1. Studio: importar `GGProps.glb`, `GGMaterials.glb` y `GGHands.glb` (copias en `C:\Users\DOCENTE\GunGameDownloads\import\`),
   mover GGHands a `ReplicatedStorage.GunGame.Assets`, ejecutar `setup_materials.luau`, sincronizar scripts, jugar en PC
   y en el simulador, publicar. **El acceso a Studio no se concedió en esta sesión (sin respuesta), así que nada de esto
   está probado en el juego.**
2. Etapa 5 (iluminación por mapa con capturas), 8 (sonido por zonas/reverberación), 9 (StreamingEnabled, LOD), resto de 7 (HUD).
3. Material Maker (pendiente de permiso de descarga).


---

## Actualización 2026-12-10 (noche) — etapas 5, 7, 8, 9 en código + integración en Studio

### Código nuevo (commits b89270a … e022659)
- Etapa 5: en calidad baja los objetos detallados y las luces interiores dejan de proyectar sombras (AmbienceController).
- Etapa 7: ajuste "Estilo de la mira" (según arma, cruz, punto, círculo, anillo y punto, diamante) y contorno oscuro en la mira.
- Etapa 8: `SoundscapeController` — reverberación según el espacio (sala, pasillo, nave, exterior), ambiente
  exterior amortiguado bajo techo, timbre de pasos según el material del suelo.
- `setup_materials.luau`: reconoce los modelos "Scene" del importador, mueve GGHands a ReplicatedStorage.GunGame.Assets.

### Studio (place 85254119615154, hecho y comprobado)
- Importados GGMaterials, GGHands y GGProps con el Importador 3D. Manos y objetos fallaron la 1.ª vez por
  "Request timed out" de la subida; al reintentar uno a uno se importaron bien.
- setup_materials: `[GGMAT] ok props=true manos=true materiales=13 sustituciones=13`.
- Scripts sincronizados (61) a e022659.
- Prueba en PC (Frontera): `Frontera ... 104 objetos detallados`, `Prueba59 ... 23 objetos detallados`,
  `Manos: guantes 3D (34 mallas)`; sin errores de los scripts del juego. Menú sin PERSONALIZACIÓN ni TIENDA.
  Los coches/vagones/pinos aparecen con su textura (al principio blancos mientras las texturas se descargaban).

### No hecho / no verificado
- **Publicación**: bloqueada a la espera de confirmación explícita del usuario. Lo importado y sincronizado
  está en Studio pero NO en el juego publicado.
- Varias texturas de los materiales PBR dieron "NetFail/Timedout" al descargarse en este equipo; no se ha
  comprobado que los 13 materiales se vean ya bien en el suelo y paredes.
- Prueba en móvil (simulador): no repetida esta vez (el juego capturaba el ratón).
- Material Maker: descargado (zip completo y verificado), no instalado ni usado.
- Etapa 9 (StreamingEnabled/LOD) y ajuste de luz por mapa con capturas: pendientes.
