--!strict
-- HandRig: GENERADO por assets/blender/build_hands.py (no editar a mano).
-- Cadenas de articulaciones de la mano DERECHA en espacio de la mano (studs; -Z delante, +Y arriba,
-- +X fuera). La izquierda es su reflejo en X. Cada cadena: Base = {pos, X, Y, Z} del marco de la
-- primera articulación; Len = longitud de cada falange; Mesh = sufijo de la malla HandR_/HandL_.
-- Poses en radianes (giro sobre el eje Y local de cada articulación; positivo = cerrar).
-- Grip se calculó cerrando cada articulación hasta 0.006 studs de la empuñadura (elipse 0.110 x 0.160).
return {
	Grip = { Center = { 0.02, 0 }, Axes = { 0.055, 0.08 } },
	Chains = {
		{ Name = "I", Base = { 0.118, 0.13, -0.088, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, Len = { 0.105, 0.064, 0.054 }, Mesh = { "I1", "I2", "I3" } },
		{ Name = "M", Base = { 0.122, 0.045, -0.09, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, Len = { 0.115, 0.072, 0.058 }, Mesh = { "M1", "M2", "M3" } },
		{ Name = "R", Base = { 0.12, -0.045, -0.088, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, Len = { 0.108, 0.068, 0.055 }, Mesh = { "R1", "R2", "R3" } },
		{ Name = "P", Base = { 0.112, -0.128, -0.082, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, Len = { 0.085, 0.054, 0.047 }, Mesh = { "P1", "P2", "P3" } },
		{ Name = "T", Base = { 0, 0.14, 0.12, -0.8604, 0.16985, 0.48048, -0.09804, -0.98038, 0.171, 0.5001, 0.10002, 0.86017 }, Len = { 0.085, 0.068, 0.056 }, Mesh = { "T1", "T2", "T3" } },
	},
	Poses = {
		Grip = { I = { 1.09956, 0.92502, 0.48869 }, M = { 1.11701, 0.99484, 0.5236 }, R = { 1.11701, 0.90757, 0.57596 }, P = { 1.0472, 0.69813, 0.61087 }, T = { 0.20944, 0.31416, 0.20944 } },
		Trigger = { I = { 1.0821, 0.66323, 0.31416 } },
		Relax = { I = { 0.60476, 0.50876, 0.26878 }, M = { 0.61436, 0.54716, 0.28798 }, R = { 0.61436, 0.49916, 0.31678 }, P = { 0.57596, 0.38397, 0.33598 }, T = { 0.11519, 0.17279, 0.11519 } },
	},
}
