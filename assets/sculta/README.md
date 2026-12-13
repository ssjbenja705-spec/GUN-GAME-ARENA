# Props hechos con Sculta
- `farol.sp`: farol de calle. Se genera con `npx sculta-3d eval --scene --no-strict --out farol.glb farol.sp`. Unidades en metros: en Studio hay que escalar ×3,5 (1 stud ≈ 0,28 m).
- El importador 3D de Studio no aplica los colores ni los materiales PBR del GLB: todas las piezas llegan como plástico gris. Hay que asignar Material y Color por pieza desde código.
- Importado como prueba en ServerStorage/GGPropsSculta/farol (13 MeshParts) el 13-12-2026.
- `props.sp`: farola (StreetLamp), banco (Bench) y barril (Barrel) con geometría real, en studs, con la convención de GGProps (`<Tipo>_O/_X/_U` + piezas por material: Iron, Brass, Wood, Steel, Paint, Neon). Se importa `GGPropsSculta.glb` en `ServerStorage/GGPropsSculta`; MapService usa estas versiones en lugar de las de Blender.
