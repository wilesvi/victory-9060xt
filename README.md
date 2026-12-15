> **VIctory 9060 XT — by wiles.** A tuned build on the Bogdy core — Bogdy's
> compatibility layer ([ByBogdy/victory-bogdy](https://github.com/ByBogdy/victory-bogdy))
> that runs the title on PC. The core engine is Bogdy's work, kept under its
> GPL-3.0 license (`LICENSE`); everything in this repo on top of that core is
> fitted for one specific rig:
> - the **RX 9060 XT 16 GB + Ryzen 5 7600X** profile (`znver4` build via
>   `scripts/BUILD_AMD.ps1 -CpuTarget znver4`; launch pins in
>   `scripts/PLAY_9060XT.ps1`), and
> - the **VIctory 9060 XT Control Deck** launcher (`launcher/`), plus the
>   electric-blue VI rebrand (game window/taskbar icon and headers).
>
> The core project's own README (Bogdy's, Spanish) follows below.

# VIctory Bogdy

Capa de compatibilidad para ejecutar el titulo en Windows x64 con tarjetas AMD (camino principal) y NVIDIA (camino propio, separado).
Se usa con el launcher de VIctory Bogdy (`victory-amd.exe`, `scripts\PLAY_AMD.ps1`, `scripts\PREPARE_AMD.ps1`).

- Compilar: `scripts\BUILD_AMD.ps1` (perfil `amd`, LTO fat).
- Licencia: GPL-3.0 (`LICENSE`). Avisos de terceros: `NOTICE.md`.
