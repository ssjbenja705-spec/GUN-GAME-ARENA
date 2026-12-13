# Props hechos con Sculta
- `farol.sp`: farol de calle. Se genera con `npx sculta-3d eval --scene --no-strict --out farol.glb farol.sp`. Unidades en metros: en Studio hay que escalar ×3,5 (1 stud ≈ 0,28 m).
- El importador 3D de Studio no aplica los colores ni los materiales PBR del GLB: todas las piezas llegan como plástico gris. Hay que asignar Material y Color por pieza desde código.
- Importado como prueba en ServerStorage/GGPropsSculta/farol (13 MeshParts) el 13-12-2026.
- `props.sp`: farola (StreetLamp), banco (Bench) y barril (Barrel) con geometría real, en studs, con la convención de GGProps (`<Tipo>_O/_X/_U` + piezas por material: Iron, Brass, Wood, Steel, Paint, Neon). Se importa `GGPropsSculta.glb` en `ServerStorage/GGPropsSculta`; MapService usa estas versiones en lugar de las de Blender.
- Importante al importar: el importador 3D de Studio fusiona mallas idénticas (todas las cajas simples) bajo un solo nombre. Por eso los cubos de referencia son prismas con distinto número de lados.
- 13-12-2026: kit importado en `ServerStorage/GGPropsSculta/Kit` (16 piezas), probado en Mirador (`mirador_ingame.jpg`) y guardado en Roblox.
- 13-12-2026 (2): kit con contenedor y puesto de mercado (27 piezas). El importador volvió a fusionar el octógono de la linterna con `Bench_O`; se renombró a mano por tamaño. Próxima vez: que ninguna pieza comparta forma base (mismo nº de lados) con otra.
- Frontera probado en partida (`frontera_ingame.jpg`) y guardado en Roblox.
