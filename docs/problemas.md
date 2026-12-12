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
