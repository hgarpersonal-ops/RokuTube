# RokuTube by wastrike (Sin Anuncios)

Cliente de YouTube para Roku sin anuncios, con SponsorBlock, intro animada, diseño minimalista en rojo y menú de ajustes in-player.

## Actualizaciones OTA (Over-The-Air)

Esta app separa el **shell base** (`manifest`, `images/`, `videos/`, `BootstrapScene`) de la **librería principal** (`lib_source/` → `playlet-lib.zip`):

1. Al abrir la app en la TV, `BootstrapScene` intenta descargar automáticamente la última librería desde:
   `https://github.com/<usuario>/<repo>/releases/latest/download/playlet-lib.zip`
2. Mientras se reproduce la intro de 10 segundos, la TV descarga y compila la actualización en segundo plano.
3. Si no hay conexión o aún no hay un Release publicado en GitHub, arranca al instante usando el `playlet-lib.zip` embebido.

> **Nota:** Cambios en interfaz, reproductor, menús, ajustes o traducciones (`lib_source/`) se actualizan **100% por OTA** sin conectar la PC a la TV. Cambios en el póster de inicio de Roku o en `videos/intro.mp4` requieren reinstalar el ZIP completo.

## Cómo publicar un Release OTA

Cada vez que hagas cambios en `lib_source/` y los subas a GitHub, crea un tag de versión:

```bash
git add .
git commit -m "Mejora o cambio"
git push
git tag v1.0.1
git push origin v1.0.1
```

El workflow `.github/workflows/release.yml` compilará automáticamente `playlet-lib.zip` y `RokuTube-by-wastrike.zip` y publicará el Release. La próxima vez que abras el canal en tu Roku TV, se actualizará solo.

## Compilación manual local

```bash
python build.py
```

Genera `dist/playlet-lib.zip` y `dist/RokuTube-by-wastrike.zip`.
