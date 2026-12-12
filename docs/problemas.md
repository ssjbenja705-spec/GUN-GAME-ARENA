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
1. **El recorrido de Studio podría haber quedado activado en el place guardado.** El 12-12 a las 18:09 se guardó antes de que se ejecutara el comando para apagarlo. Al repetirlo, Studio respondió «No se detectaron cambios», así que no se puede confirmar cómo quedó. Solo afecta a Studio (`RunService:IsStudio`), no a los jugadores. Si al pulsar Probar aparece la etiqueta «TOUR …», ejecutar `workspace:SetAttribute("GGDebugTour", nil)` y guardar.
2. **Lanzacohetes:** la mano izquierda ya agarra en puño bajo el tubo, aunque con un pequeño hueco. Se puede afinar con `WeaponHold.Petardo.Fore`.
3. **Lighting.Technology** no se puede leer ni escribir desde la barra de comandos (falta la capacidad RobloxScript). Se reemplazaría con LightingStyle (prompt 15).
4. **Reglas que faltan frente a la investigación** (prompts 2 y 10):
   - Matar a alguien recién aparecido sí da nivel.
   - No hay detección de pares que se matan entre sí para subir (granjeo).
   - Caer del mapa no baja de arma: es una decisión de diseño (`SuicideDemotes = false`).
5. **Sin comprobar todavía:** deslizamiento, venganza y resumen de muerte, emulador móvil, y las asistencias en una partida real.
