> **VIctory 9060 XT — by wiles** is a personal fork of
> **[ByBogdy/victory-bogdy](https://github.com/ByBogdy/victory-bogdy)** — Bogdy's
> compatibility layer that runs the title on PC. All credit for the engine
> itself belongs to Bogdy and the upstream project; this fork only tunes and
> re-skins Bogdy's work for one specific rig, under the same GPL-3.0 license
> (`LICENSE`). For upstream releases, issues and pull requests, see the
> original repository linked above.
>
> This branch (`victory-9060xt`) carries, on top of upstream:
> - a tuned build for the **RX 9060 XT 16 GB + Ryzen 5 7600X** (`znver4`,
>   `scripts/BUILD_AMD.ps1 -CpuTarget znver4`; launch pins in
>   `scripts/PLAY_9060XT.ps1`),
> - the **VIctory 9060 XT Control Deck** launcher (`launcher/`) — Bogdy's
>   launcher forked, restyled and diverged for the same rig,
> - the electric-blue VI rebrand (game window/taskbar icon and headers).
>
> Upstream README (Bogdy's, Spanish) follows below.

# VIctory Bogdy

Capa de compatibilidad para ejecutar el titulo en Windows x64 con tarjetas AMD (camino principal) y NVIDIA (camino propio, separado).
Se usa con el launcher de VIctory Bogdy (`victory-amd.exe`, `scripts\PLAY_AMD.ps1`, `scripts\PREPARE_AMD.ps1`).

- Compilar: `scripts\BUILD_AMD.ps1` (perfil `amd`, LTO fat).
- Licencia: GPL-3.0 (`LICENSE`). Avisos de terceros: `NOTICE.md`.
