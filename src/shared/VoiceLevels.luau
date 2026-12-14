--!strict
-- A volume multiplier per voice clip so they all sit at the same loudness
-- (measured peak loudness in Studio, 14 Dec 2026; the clips differ by up to
-- eight times as recorded). A clip that is not listed plays at 1.

local Levels: { [number]: number } = {
	[9125652443] = 0.60, -- peak 467
	[9125653559] = 0.71, -- peak 311
	[9125652427] = 1.85, -- peak 119
	[9125652662] = 0.96, -- peak 228
	[9125651364] = 1.11, -- peak 198
	[9125652666] = 0.90, -- peak 245
	[9125652675] = 1.15, -- peak 192
	[9125652432] = 0.81, -- peak 271
	[9125652963] = 2.50, -- peak 76
	[9125651079] = 0.60, -- peak 376
	[9125652466] = 1.08, -- peak 204
	[9125652683] = 1.63, -- peak 135
	[9125651408] = 0.66, -- peak 334
	[9116454870] = 1.77, -- peak 124
	[9116455270] = 1.83, -- peak 120
	[9114029889] = 0.88, -- peak 250
	[9125572953] = 2.50, -- peak 84
	[9125573322] = 1.38, -- peak 159
	[9125652949] = 1.22, -- peak 180
	[9125650883] = 0.60, -- peak 375
	[9125651373] = 1.26, -- peak 174
	[9125651635] = 1.00, -- peak 219
	[9125652147] = 1.36, -- peak 162
	[9125651083] = 0.71, -- peak 308
	[9125652676] = 2.47, -- peak 89
	[9116454961] = 2.50, -- peak 64
	[9116455473] = 2.50, -- peak 58
}

return Levels
