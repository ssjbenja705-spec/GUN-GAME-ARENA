# Informe de pruebas — GUN GAME: ARENA

Fecha: 09/12/2026. Solo figura como **probado** lo que se ejecutó de verdad en este equipo.

## 1. Pruebas automáticas (`lune run tests/run.luau`)
Resultado: **50 correctas, 0 fallidas**.

Qué comprueban:
- Reglas: clasificación y desempates, emparejamiento, votación, XP, limpieza de ajustes.
- Armas: 25 niveles; el último es CUCHILLOS DOBLES; cada arma tiene modelo, Grip, Muzzle y sonido.
- Presentador: prioridades.
- Cosméticos y desafíos: coherencia.
- Mapas (los 3):
  - vista previa, KillY y PartCount;
  - al menos 12 apariciones válidas (dentro de los límites, con suelo y sin piezas sólidas encima);
  - la reconstrucción desde `MapData_<Id>` coincide con Blender en número de piezas, luces, KillY, apariciones y vista previa;
  - ningún script supera los 200 000 caracteres que permite Roblox.
- Controles táctiles: los botones caben en la pantalla en varios tamaños, no se solapan y dejan libre la zona de la cámara y la de munición.

## 2. Generación de mapas (Blender 5.2 → Lune)
- `build_maps.py` se ejecutó sin errores: Marea Negra 1346 piezas, Prueba 59 2663 y Frontera 5382. También exporta `.blend`, `.glb` y `.fbx` de cada mapa en `build/blender/`.
- `gen_map_data.luau` verificó cada pieza reconstruida frente al JSON de Blender. Error máximo: posición 0,0000; giro 0,00006.
- Errores encontrados y corregidos:
  - Piezas verticales con bloqueo de cardán. Arreglado con vigas verticales sin giro y conversión de ángulos con atan2.
  - Frontera superaba el límite de 200 000 caracteres por script. Ahora se reparte en fragmentos `MapPart_<Id>_<n>`.
  - 3 apariciones de Prueba 59 estaban bloqueadas o sin suelo. Recolocadas.

## 3. Pruebas en Roblox Studio (Play, 1 jugador + bots)
| Prueba | Resultado |
|---|---|
| Sincronización del código desde GitHub (57 scripts) | Correcta |
| El servidor reconstruye los 3 mapas desde datos (registro: MareaNegra, Frontera y Prueba59 «reconstruido desde datos») | Correcta |
| Menú principal → JUGAR → sala con votación de los 3 mapas con vista 3D | Correcta |
| Partida completa en Prueba 59 en PC: aparición, combate de bots, marcador, temporizador, final y vuelta al menú | Correcta |
| Interiores de Prueba 59 (escalera a la 2.ª planta, barandilla, lámpara, ventanas) | Comprobados a la vista |
| HUD en PC: barra superior TÚ/LÍDER/tiempo, munición y nivel arriba a la derecha, minimapa con brújula (N/E/S/O), zona actual («CASA OESTE»), ayudas de teclado, tabla y barra de salud | Correcto, salvo el fallo indicado debajo |
| Fallo encontrado: en PC, los botones de Roblox tapaban el minimapa | Corregido y comprobado: el panel queda debajo de la barra de Roblox en PC y en móvil |
| Simulador iPhone 17 Pro en Prueba 59: botones con texto (Disparar, Apuntar, Saltar, Recargar, Cuchillo, Correr, Abajo, Tabla, Menú), joystick, minimapa arriba a la izquierda, munición arriba a la derecha, marcador arriba en el centro y salud abajo | Correcto a la vista |
| Frontera en partida (mapa fijado con `GGForceMap`, solo en Studio): interior del almacén de ladrillo, reaparición junto al hotel, taller con coche dentro, gasolinera; zonas del minimapa («HOTEL LA RAYA», «TALLER»); bots combatiendo | Correcto |
| Publicación: Archivo → Publicar | «Publish succeeded for placeId 85254119615154» (10/12/2026 02:42 UTC) |

## 4. No probado (no se declara como probado)
- Partidas con varios jugadores reales (servidor local de 2 a 10 jugadores).
- Un móvil físico: solo se usó el simulador de dispositivos de Studio.
- Mando.
- Marea Negra no se jugó en esta sesión. Sus datos no cambiaron y la prueba automática de reconstrucción la cubre.
- Rendimiento en móviles de gama baja: las piezas se recortan por streaming, pero no se ha medido en un dispositivo real.
