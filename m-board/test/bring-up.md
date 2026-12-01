# Bring-up

Before power: continuity between every supply and ground reads open; the polarity of every polarised part
checked against the fab drawing; no solder bridges under magnification.

| Step | Do | Expect | Record in |
| --- | --- | --- | --- |
| 1 | Current-limited supply at the board's input, limit 100 mA | current within the design's estimate, no heating | `measurements/` |
| 2 | Each regulator output | its nominal voltage within tolerance | `measurements/` |
| 3 | Clocks | the crystal runs at its frequency on a scope | `measurements/` |
| 4 | Each interface in turn, per `procedures.md` | the function's expected sign of life | `procedures.md` |

generated_by: claude-fable-5-1, 2026-10-24
