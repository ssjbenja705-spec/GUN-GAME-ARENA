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
