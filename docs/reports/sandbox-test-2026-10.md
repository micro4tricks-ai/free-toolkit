# Sandbox silent-install test — 2026-10-11 04:27

Disc: `C:\FreeToolkit-build\disc-full-personal` · networking off · one fresh sandbox per batch (runtimes tested in the first batch, not pre-installed in later ones)

- Tested: **228** · installed OK: **223** · failed/hung: **1**
- Not tested unattended (asks the user / needs internet / cannot run in a sandbox): **4**
- Installed but not recognised as installed by the UI: **0**
- Opened a window after a silent install: **8**
- Total install time: 293 min

## Failed / hung
| Program | Installer | Status | Message |
|---|---|---|---|
| MySQL | wix `/quiet /norestart CONSOLEARGS="install -type=Developer -silent"` | failed | Installer exit code 1603 |

## Opened a window after install
| Program | Window |
|---|---|
| Jan | Jan-Desktop: Jan |
| PowerToys | PowerToys.QuickAccess: PowerToys Quick Access (Preview) |
| Ollama | ollama app: Ollama |
| Playnite | Playnite.DesktopApp: Please wait while the application opens |
| HWiNFO | HWiNFO64: HWiNFO® 64 |
| RustDesk | RustDesk:  |
| Caesium | Caesium Image Compressor: Caesium Image Compressor |
| Stacher | Stacher7: Stacher |

## Slowest
| Program | Time |
|---|---|
| Python 3.14 | 1235 s |
| Veeam Agent (Free) | 916 s |
| PostgreSQL 17 | 846 s |
| .NET Desktop Runtime 8 | 493 s |
| .NET Desktop Runtime 10 | 491 s |
| XAMPP | 440 s |
| QGIS | 401 s |
| Buzz | 284 s |
| OBS Studio | 268 s |
| Scribus | 267 s |

