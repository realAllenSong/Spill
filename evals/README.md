# Evals

Every number in the README comes from a script here, with its raw result in `results/`.

## Footprint: memory and idle CPU

```sh
evals/footprint.sh 300     # measures the running Spill for 300 s; leave the menu bar alone meanwhile
```

It reads `phys_footprint` with `footprint(1)` (the figure Activity Monitor calls Memory) and the CPU time from `ps`
before and after the wait, and writes `results/footprint-<date>.json`.

| Date | Machine | Menu bar items | Memory | Idle CPU | File |
|---|---|---|---|---|---|
| 2026-12-25 | 16-inch MacBook Pro, M3 Max, macOS 15.6, Spill 0.2.7 | 29 | 15 MB | 0.33% (1.00 s of CPU in 300 s) | [footprint-2026-12-25.json](results/footprint-2026-12-25.json) |
| 2026-11-30 | 16-inch MacBook Pro, M3 Max, macOS 15.6 | 27 | 29 MB | 0.17% (0.50 s of CPU in 300 s) | [footprint-2026-11-30.json](results/footprint-2026-11-30.json) |

Most of the memory is AppKit and SwiftUI themselves. The idle CPU is the 8-second menu bar check, which compares
the window list (a few milliseconds) and does nothing more when nothing moved.
