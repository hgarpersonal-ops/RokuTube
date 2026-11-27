# 📺 RokuTube by wastrike

RokuTube es un cliente alternativo, ligero y de código abierto de YouTube diseñado para dispositivos Roku. Pensado para ejecutarse a través del Modo Desarrollador (Developer Mode), ofrece una experiencia de reproducción fluida, interfaz minimalista en rojo/obsidiana, ajustes in-player y completamente libre de anuncios.

## ⚠️ Descargo de responsabilidad (Disclaimer)

- **Sin afiliación oficial:** RokuTube es un proyecto independiente y no oficial. No está afiliado, asociado, autorizado, respaldado ni conectado de ninguna manera con YouTube, Google LLC ni Roku, Inc.
- **Marcas registradas:** Los nombres YouTube y Roku, así como sus respectivos logotipos, son marcas comerciales registradas de sus respectivos propietarios.
- **Uso personal y educativo:** Este software se proporciona "tal cual", únicamente con fines educativos, de investigación y de uso personal. El desarrollador no se hace responsable del mal uso de esta aplicación ni de posibles incumplimientos de los Términos de Servicio de terceros.
- **Sin distribución en tienda oficial:** Debido a las políticas de plataforma, esta aplicación no está disponible en la Roku Channel Store y debe instalarse manualmente mediante sideloading.

## ✨ Características principales

- 🚫 **Sin anuncios:** Disfruta de tus videos favoritos sin interrupciones publicitarias y con integración de SponsorBlock.
- ⚡ **Ligero y rápido:** Optimizado en BrightScript / SceneGraph para funcionar con fluidez incluso en dispositivos Roku de gama de entrada.
- 🎨 **Interfaz limpia:** Diseño minimalista en rojo carmesí y obsidiana con animaciones fluidas y menú de ajustes en el reproductor (calidad, subtítulos, audio, velocidad).
- 🔍 **Búsqueda directa:** Encuentra canales y videos rápidamente desde tu televisor.
- 🔄 **Actualizaciones OTA:** Actualización automática de la librería desde GitHub Releases al iniciar la app.

## 🛠️ Requisitos previos

- Un dispositivo Roku o Roku TV conectado a la misma red Wi-Fi que tu computadora.
- Tener activado el Modo Desarrollador (Developer Mode) en tu Roku.
- El archivo empaquetado [`RokuTube-by-wastrike.zip`](RokuTube-by-wastrike.zip) (también disponible en la sección de [Releases](https://github.com/hgarpersonal-ops/RokuTube/releases/latest)).

## 🚀 Instalación (Sideloading)

Sigue estos pasos para instalar RokuTube en tu dispositivo:

### 1. Activar el Modo Desarrollador en Roku
1. Toma el control remoto de tu Roku y presiona la siguiente secuencia de botones:
   - **Inicio (Home)** 3 veces
   - **Arriba** 2 veces
   - **Derecha, Izquierda, Derecha, Izquierda, Derecha**
2. En pantalla aparecerá el menú de configuración de desarrollador. Anota la dirección IP que se muestra (por ejemplo: `192.168.1.50`).
3. Selecciona **Habilitar instalador y reiniciar** (*Enable installer and restart*).
4. Acepta los términos y crea una contraseña de desarrollador cuando se te solicite.

### 2. Cargar la aplicación
1. Abre un navegador web en tu computadora e ingresa la dirección IP de tu Roku (ej. `http://192.168.1.50`).
2. Inicia sesión usando el usuario `rokudev` y la contraseña que creaste en el paso anterior.
3. En la sección **Development Application Installer**, haz clic en **Upload** y selecciona el archivo [`RokuTube-by-wastrike.zip`](RokuTube-by-wastrike.zip).
4. Haz clic en **Install**. La aplicación se instalará y se abrirá automáticamente en tu televisor.

> **Nota:** Roku solo permite tener una aplicación cargada en modo desarrollador a la vez. Si instalas otra app mediante este método, reemplazará a RokuTube.

## 🔄 Actualizaciones OTA (Over-The-Air)

Esta app separa el **shell base** (`manifest`, `images/`, `videos/`, `BootstrapScene`) de la **librería principal** (`lib_source/` → `playlet-lib.zip`):

1. Al abrir la app en la TV, `BootstrapScene` descarga automáticamente la última librería desde:
   `https://github.com/hgarpersonal-ops/RokuTube/releases/latest/download/playlet-lib.zip`
2. Mientras se reproduce la intro, la TV descarga y compila la actualización en segundo plano.
3. Si no hay conexión o falla la descarga, arranca al instante usando el `playlet-lib.zip` embebido.

Para publicar un nuevo Release OTA:

```bash
git add .
git commit -m "Mejora o cambio"
git push
git tag v1.0.2
git push origin v1.0.2
```

## 🙏 Créditos y Copyright

- **Playlet (Proyecto base):** Copyright © 2025 **Brahim Hadriche** ([github.com/iBicha/playlet](https://github.com/iBicha/playlet)) — Todo el mérito del motor original, cliente Invidious/InnerTube, servidor web local y base SceneGraph corresponde a Playlet y sus contribuidores.
- **RokuTube by wastrike:** Personalización de interfaz, branding, menú de ajustes in-player, intro y soporte OTA por **wastrike** (`hgarpersonal-ops`).
- **SponsorBlock / Invidious / QRCode:** Basado en los proyectos e integraciones de código abierto incluidos en Playlet.

## 📄 Licencia

Este proyecto está distribuido bajo la licencia **GNU Affero General Public License v3.0 (AGPL-3.0)**, al igual que el proyecto original Playlet. Consulta el archivo [`LICENSE`](LICENSE) para conocer los términos completos.
