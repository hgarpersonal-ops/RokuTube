# RokuTube by wastrike (Sin Anuncios)

Cliente alternativo y de código abierto de YouTube para dispositivos Roku (instalación vía Developer Mode), sin anuncios, con SponsorBlock, intro animada, diseño minimalista en rojo carmesí/obsidiana, menú de ajustes in-player y soporte de actualizaciones OTA.

## Instalación en Roku (Developer Mode)

Descarga [`RokuTube-by-wastrike.zip`](RokuTube-by-wastrike.zip) (o desde [Releases](https://github.com/hgarpersonal-ops/RokuTube/releases/latest)) e instálalo desde la interfaz web de Developer Mode de tu TV Roku (`http://<IP-DE-TU-ROKU>`).

## Actualizaciones OTA (Over-The-Air)

Esta app separa el **shell base** (`manifest`, `images/`, `videos/`, `BootstrapScene`) de la **librería principal** (`lib_source/` → `playlet-lib.zip`):

1. Al abrir la app en la TV, `BootstrapScene` descarga automáticamente la última librería desde:
   `https://github.com/hgarpersonal-ops/RokuTube/releases/latest/download/playlet-lib.zip`
2. Mientras se reproduce la intro de 10 segundos, la TV descarga y compila la actualización en segundo plano.
3. Si no hay conexión o falla la descarga, arranca al instante usando el `playlet-lib.zip` embebido.

> **Nota:** Cambios en interfaz, reproductor, menús, ajustes o traducciones (`lib_source/`) se actualizan **100% por OTA** sin conectar la PC a la TV. Cambios en el póster de inicio de Roku o en `videos/intro.mp4` requieren reinstalar `RokuTube-by-wastrike.zip`.

## Cómo publicar un Release OTA

```bash
git add .
git commit -m "Mejora o cambio"
git push
git tag v1.0.1
git push origin v1.0.1
```

El workflow `.github/workflows/release.yml` compilará automáticamente `playlet-lib.zip` y `RokuTube-by-wastrike.zip` y publicará el Release en GitHub.

## Compilación manual local

```bash
python build.py
```

Genera `dist/playlet-lib.zip` y `dist/RokuTube-by-wastrike.zip`.

## Créditos y Copyright

- **Playlet (Proyecto base):** Copyright © 2025 **Brahim Hadriche** ([github.com/iBicha/playlet](https://github.com/iBicha/playlet)) — Todo el mérito del motor original, cliente Invidious/InnerTube, servidor web y base SceneGraph corresponde a Playlet y sus contribuidores.
- **RokuTube by wastrike:** Personalización de interfaz, branding, menú de ajustes in-player, intro y flujo OTA por **wastrike** (`hgarpersonal-ops`).
- **SponsorBlock / Invidious / QRCode:** Basado en los proyectos e integraciones de código abierto incluidos en Playlet.

## Licencia

Este proyecto está distribuido bajo la licencia **GNU Affero General Public License v3.0 (AGPL-3.0)**, al igual que el proyecto original Playlet. Consulta el archivo [`LICENSE`](LICENSE) para conocer los términos completos.
