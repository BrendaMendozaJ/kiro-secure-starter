# kiro-secure-starter

[English](README.md)

Kit para programar con Kiro de forma más segura. Incluye:

- **Steering** (`.kiro/steering/`): reglas de seguridad para el agente, cada una con su fuente (OWASP 2025 o CWE).
- **Hooks** (`.kiro/hooks/`): cuando el agente escribe un archivo, corren gitleaks (secretos), análisis estático (bandit para Python, Semgrep para JavaScript/TypeScript) y revisión de dependencias (pip-audit para `requirements.txt`, `npm audit` para `package-lock.json`) y devuelven sus hallazgos al agente.
- **demo-app/**: una app Flask **vulnerable a propósito**, para ver cómo las herramientas detectan los fallos.
- **install.sh**: instala las herramientas en tu carpeta personal y copia las revisiones a tu proyecto (ver [Instalar](#instalar-recomendado)). `scripts/test-install.sh` lo prueba.
- **scripts/verify.sh**: un comando que comprueba que el kit funciona.
- **scripts/check.sh**: un comando que revisa tu propio proyecto después de editar a mano.
- **scripts/install-git-hook.sh**: hook opcional de git (pre-commit) que revisa los archivos en el área de preparación (ver [Opcional: hook pre-commit de git](#opcional-hook-pre-commit-de-git)). `scripts/test-hooks.sh` lo prueba.
- **scripts/test-student-install.sh**: ejecuta los comandos de copia del README sobre proyectos temporales y comprueba que las revisiones copiadas funcionan.

> **Aviso:** `demo-app` es vulnerable a propósito. Úsala solo en tu máquina. Escucha solo en `127.0.0.1`. No la publiques.

Este es un proyecto personal de aprendizaje. No es un producto oficial de AWS ni de Kiro.

## Instalar (recomendado)

```bash
git clone https://github.com/BrendaMendozaJ/kiro-secure-starter.git
cd kiro-secure-starter
bash install.sh /ruta/a/tu/proyecto --with-js --with-git-hook
```

Ejecuta antes `bash install.sh /ruta/a/tu/proyecto --dry-run` para ver qué haría; no descarga ni escribe nada. Lee `install.sh` antes de ejecutarlo: es un script normal, y nada en este README te pide pasar una descarga a un shell por una tubería.

```
bash install.sh /ruta/al/proyecto [--with-js] [--with-git-hook] [--dry-run] [--force]
```

- **Necesita:** Linux (probado solo en x86_64), Python 3.11 o más reciente con `venv` (en Debian, Ubuntu y Kali: `sudo apt install python3-venv python3-pip`, que ejecutas tú), `curl`, `tar`, `sha256sum` e internet. El script nunca usa `sudo`.
- **Las herramientas van a tu carpeta personal,** con versiones exactas: bandit 1.9.4 y pip-audit 2.10.1 en `~/.local/share/kss-venv`, gitleaks 8.30.1 en `~/.local/bin` y, con `--with-js`, Semgrep 1.190.0 en `~/.local/share/kss-semgrep-venv`. pip corre con `--only-binary=:all:`, así que ningún paquete ejecuta código de instalación. Solo se fijan estos paquetes de primer nivel; los paquetes de los que dependen no se verifican con hash.
- **gitleaks** se descarga de la release oficial. Su SHA-256 para x64 y para arm64 está guardado dentro de `install.sh` (tomado de `gitleaks_8.30.1_checksums.txt`, el archivo oficial). Si la descarga no coincide, el script se detiene antes de extraer o instalar nada.
- **Node.js y npm nunca se instalan.** Con `--with-js` el script los busca y explica qué falta: sin npm, `npm audit` no puede correr y un `package-lock.json` se informa como NO AUDITADO, nunca como limpio. Instala Node.js tú si lo necesitas.
- **Archivos del proyecto:** copia solo `.kiro/hooks`, `.kiro/steering`, `scripts/hooks`, `scripts/rules`, `scripts/check.sh`, `scripts/install-git-hook.sh` y `.semgrepignore`. No copia las specs, `demo-app`, `docs`, `tests` ni los scripts de prueba del kit.
- **Conflictos:** si un archivo de tu proyecto existe y difiere del del kit, el script se detiene antes de cambiar nada (tampoco instala herramientas) y lista los archivos. `--force` mueve cada uno a `.kss-backup-<fecha>-<hora>/` dentro del proyecto y luego lo reemplaza. Después de `--force`, revisa la carpeta `.kss-backup-*` y bórrala antes de hacer commit.
- **Ejecutarlo dos veces es seguro:** los archivos idénticos y las herramientas que ya están en la versión fijada no se tocan. Funcionan las rutas con espacios.
- `--with-git-hook` también ejecuta `scripts/install-git-hook.sh` en el proyecto (ver [Opcional: hook pre-commit de git](#opcional-hook-pre-commit-de-git)). Si la carpeta no es un repositorio git, o ya existe un hook `pre-commit`, el script lo dice y termina con código 1 después de instalar el resto.
- Al terminar: `cd /ruta/a/tu/proyecto && bash scripts/check.sh`.

`bash scripts/test-install.sh` prueba el instalador con un `HOME` temporal (descarga de PyPI y GitHub y tarda unos minutos).

## Copiar los archivos a mano (lo que copia install.sh)

`install.sh` hace esta copia por ti. Para hacerla a mano, copia solo los hooks, el steering y los scripts que necesitan. No copies las specs del kit. Los archivos con el mismo nombre en tu proyecto se sobrescriben.

```bash
PROJECT=/ruta/a/tu/proyecto
mkdir -p "$PROJECT/.kiro" "$PROJECT/scripts"
cp -r .kiro/hooks .kiro/steering "$PROJECT/.kiro/"
cp -r scripts/hooks scripts/rules scripts/check.sh scripts/install-git-hook.sh "$PROJECT/scripts/"
cp .semgrepignore "$PROJECT/"
```

Los hooks llaman a `scripts/hooks/*.sh` desde la raíz del proyecto, y esos scripts usan `scripts/hooks/lib.sh`, por eso hace falta toda la carpeta `scripts/hooks`. `scripts/rules` contiene solo `javascript.yml`, las reglas que ejecuta Semgrep; los ejemplos inseguros que prueban las reglas están en `tests/rules/` del kit y no se copian. Se espera que Kiro cargue los hooks al iniciar la sesión. En tu proyecto no se excluye nada salvo `.git`, `.venv`, `venv` y `node_modules`: tus propias carpetas `scripts/` y `tests/` se analizan, y el código inseguro que haya ahí se reporta. `.semgrepignore` importa para eso: sin él, Semgrep omite en silencio `test/`, `tests/` y `*.min.js` (su lista interna por defecto); con él, se analizan.

Para comprobar que estos mismos comandos dejan una instalación que funciona, ejecuta `bash scripts/test-student-install.sh` (o pásale `README.es.md`). Extrae los comandos del README, los ejecuta sobre proyectos temporales y comprueba que un proyecto limpio de Python + JavaScript pasa, y que se reportan el JavaScript inseguro (en la raíz, en `scripts/` y en `tests/`) y el Python inseguro. Necesita bandit, Semgrep y gitleaks, y no necesita red.

## Revisar tu proyecto después de editar a mano

Los hooks reaccionan a archivos que escribe el agente, no a tus guardados manuales. Después de editar a mano, ejecuta desde la raíz de tu proyecto:

```bash
bash scripts/check.sh
```

Corre gitleaks, bandit (si hay archivos Python), Semgrep (si hay archivos JavaScript/TypeScript), pip-audit y `npm audit` sobre todo el proyecto. Códigos de salida: 0 limpio, 1 hallazgos, 2 error de herramienta o de red, o algo sin auditar (no es un hallazgo). Puedes pasar una carpeta: `bash scripts/check.sh /ruta/a/proyecto`.

## Opcional: hook pre-commit de git

Los hooks de Kiro solo reaccionan a archivos que escribe el agente. Un hook pre-commit de git revisa lo que vas a confirmar, lo haya escrito quien lo haya escrito. Es opcional. Instálalo desde la raíz de tu proyecto (un repositorio git):

```bash
bash scripts/install-git-hook.sh
```

El instalador respeta `core.hooksPath` y nunca sobrescribe un hook `pre-commit` que ya exista: si hay uno, no cambia nada e imprime la línea que debes añadirle. Para quitar el hook, borra el archivo que indica el instalador.

Qué hace en cada `git commit`:

- Revisa el **contenido preparado** (el índice), no tu carpeta de trabajo: escribe el índice en una carpeta temporal con `git checkout-index` y ejecuta las revisiones allí. Un archivo que corregiste en disco pero no añadiste con `git add` se revisa tal como está en el índice. Los scripts y `scripts/rules` salen de tu kit instalado, nunca de copias preparadas.
- **Secretos (gitleaks) y análisis estático (bandit, Semgrep) bloquean el commit** si encuentran algo. También bloquean si la herramienta falta o falla, y el mensaje da los pasos de instalación, porque una revisión que no corrió no puede aprobar un commit. Bandit y Semgrep corren solo si el índice tiene archivos Python o JavaScript/TypeScript.
- **Dependencias** (pip-audit, `npm audit`) corren solo cuando hay un `requirements.txt`, `package.json` o `package-lock.json` preparado. El hook audita la versión preparada y la versión de `HEAD` y las compara (mismo archivo, paquete e ID de aviso). Las vulnerabilidades antiguas no bloquean el commit, así que puedes confirmar un cambio que las reduce.
  - **Bloquea** solo si la versión preparada añade un aviso que `HEAD` no tiene. Se muestran solo los nuevos.
  - **Advierte y deja pasar el commit** si todos los avisos ya estaban en `HEAD`: un resumen corto por severidad, y cuántos corrige este commit si corrige alguno. pip-audit no da severidad, así que las entradas de pip dicen "with no severity given".
  - **Advierte, sin bloquear,** cuando no hay una versión anterior con la que comparar (primer commit, o un archivo de dependencias nuevo en este commit): un resumen y los críticos. También solo advierte si falla la auditoría de `HEAD` y la preparada funciona ("comparison not possible"), y si la auditoría preparada no puede correr (sin red, sin lockfile, requisito sin versión fija).
  - Secretos y análisis estático siguen bloqueando, como antes.
- Las revisiones de secretos y de análisis estático miran todo el índice, no solo los archivos cambiados, así que un hallazgo antiguo en un archivo sin cambios también bloquea.

Límites:

- **`git commit --no-verify` omite el hook.** Cualquiera puede usarlo, y un hook que no está instalado en un clon no hace nada.
- **Los comentarios pueden ocultar hallazgos:** `# nosec` (bandit), `// nosemgrep` (Semgrep) y `gitleaks:allow` (gitleaks) hacen que las herramientas ignoren una línea. Un `.gitleaks.toml` o `.gitleaksignore` preparado también puede permitir hallazgos. Revísalos en la revisión de código.
- El análisis estático encuentra formas de código conocidas, no todos los fallos, y un resultado limpio no significa "seguro" (ver los límites más abajo).

`bash scripts/test-hooks.sh` prueba el hook en repositorios git temporales (necesita bandit, Semgrep, gitleaks e internet).

## Requisitos (Kali Linux)

- Python 3.11 o más reciente (la demo-app se ejecutó en 3.14.10)
- `python3`, `python3-venv` y `pip` (`sudo apt install python3 python3-venv python3-pip`)
- `curl`, `tar` y `sha256sum`
- Acceso a internet (pip-audit consulta PyPI/OSV; `npm audit` consulta el registro de npm; instalar las herramientas descarga desde PyPI)
- Opcional, solo para proyectos JavaScript/TypeScript: Node.js y npm (se recomienda npm 12 o más reciente) y Semgrep (paso 3). Un proyecto solo de Python no necesita ninguno.
- Kiro (IDE o CLI) para usar hooks y steering

## Instalación manual (sin install.sh)

Usa esto solo si no puedes ejecutar `install.sh`. Estos pasos hacen lo mismo a mano, pero no fijan versiones: `install.sh` fija bandit 1.9.4, pip-audit 2.10.1, Semgrep 1.190.0 y gitleaks 8.30.1, instala con `pip --only-binary=:all:` y compara el SHA-256 de gitleaks con un valor guardado en el script.

### 1. Clonar el kit

```bash
git clone https://github.com/BrendaMendozaJ/kiro-secure-starter.git
cd kiro-secure-starter
```

### 2. Instalar bandit y pip-audit

El entorno virtual va **fuera del repo** para no subirlo por accidente.

```bash
python3 -m venv $HOME/.local/share/kss-venv
$HOME/.local/share/kss-venv/bin/pip install bandit pip-audit
$HOME/.local/share/kss-venv/bin/bandit --version
$HOME/.local/share/kss-venv/bin/pip-audit --version
```

### 3. Instalar Semgrep (opcional, para JavaScript/TypeScript)

Semgrep va en su propio entorno virtual, también **fuera del repo**:

```bash
python3 -m venv $HOME/.local/share/kss-semgrep-venv
$HOME/.local/share/kss-semgrep-venv/bin/pip install semgrep
$HOME/.local/share/kss-semgrep-venv/bin/semgrep --version
```

Los scripts del kit buscan en esa carpeta. Ejecutan Semgrep con `--metrics=off --disable-version-check` (y `SEMGREP_SEND_METRICS=off`, `SEMGREP_ENABLE_VERSION_CHECK=0`) y **solo** con `scripts/rules/javascript.yml`, nuestras 7 reglas propias. No se descargan ni se copian reglas del registro. No agregues `--config auto` ni ejecutes `semgrep login`: hablan con los servidores de Semgrep.

### 4. Instalar gitleaks

Descárgalo **solo** de los [releases oficiales](https://github.com/gitleaks/gitleaks/releases). Elige la última versión y reemplaza `X.Y.Z` en los comandos (probado con 8.30.1; los archivos `gitleaks_X.Y.Z_linux_x64.tar.gz` y `gitleaks_X.Y.Z_checksums.txt` existen en esa versión). Los comandos corren en un subshell y en una carpeta temporal, así que tu directorio actual no cambia:

```bash
(
  set -e
  VERSION=X.Y.Z
  WORK="$(mktemp -d)"
  trap 'rm -rf "$WORK"' EXIT
  cd "$WORK"
  curl -LO "https://github.com/gitleaks/gitleaks/releases/download/v${VERSION}/gitleaks_${VERSION}_linux_x64.tar.gz"
  curl -LO "https://github.com/gitleaks/gitleaks/releases/download/v${VERSION}/gitleaks_${VERSION}_checksums.txt"
  sha256sum -c --ignore-missing "gitleaks_${VERSION}_checksums.txt"   # debe decir: OK
  mkdir -p ~/.local/bin
  tar -xzf "gitleaks_${VERSION}_linux_x64.tar.gz" -C ~/.local/bin gitleaks
)
gitleaks version
```

Si `sha256sum` no dice `OK`, el subshell se detiene antes de extraer: **no uses el archivo**. Si no se encuentra `gitleaks`, agrega `~/.local/bin` a tu `PATH`. Los scripts del kit ya buscan en `~/.local/bin` y `~/.local/share/kss-venv/bin`.

### 5. Probar la demo-app (opcional)

```bash
python3 -m venv $HOME/.local/share/kss-demo-venv
$HOME/.local/share/kss-demo-venv/bin/pip install -r demo-app/requirements.txt
$HOME/.local/share/kss-demo-venv/bin/python demo-app/app.py &
sleep 2
curl "http://127.0.0.1:5000/search?name=ana"   # {"results":[[1,"ana"]]}
kill %1
```

### 6. Comprobar todo

```bash
bash scripts/verify.sh
```

Termina con código 0 solo si: bandit encuentra B608 en `demo-app`, pip-audit reporta al menos una vulnerabilidad en `demo-app/requirements.txt`, gitleaks detecta un secreto falso aleatorio creado en una carpeta temporal (y borrado), y gitleaks no encuentra nada en el repo. Si falta una herramienta, imprime instrucciones y termina con código distinto de 0. Si faltan Semgrep o npm, las comprobaciones de JavaScript/TypeScript imprimen `[SKIP]` y la última línea dice que se omitieron (código 0, para que una máquina solo de Python pueda verificar la parte de Python). Con Semgrep instalado también ejecuta `semgrep --test --config scripts/rules` sobre `tests/rules` (cada regla marca su ejemplo inseguro e ignora el seguro), y con npm ejecuta `npm audit` sobre un lockfile temporal con un paquete vulnerable conocido (necesita internet).

## Hooks: límites importantes

- Los hooks usan el formato `.kiro/hooks/*.json` con `"version": "v1"`, trigger `PostToolUse`, matcher `write` y acción `command`.
- En nuestras pruebas con Kiro IDE 1.7.61, los hooks `command` con `PostFileSave` se ejecutaron pero su salida nunca llegó al agente. Un hook `PostToolUse` que termina en 0 e imprime JSON con `decision` `block` y un `reason` sí llegó. El kit usa esa forma. Cuando una revisión está limpia, los hooks de secretos y de análisis estático informan al agente "ran: no findings.". El hook de dependencias queda en silencio si está limpio o si `requirements.txt` no cambió.
- El `reason` indica si es un hallazgo real o un error de herramienta (herramienta ausente, fallo de red).
- **Cómo se cuentan las vulnerabilidades.** Todos los scripts y el hook pre-commit dicen "N distinct advisories affecting M packages" (N avisos distintos que afectan a M paquetes). N cuenta cada ID de aviso una vez por lockfile (o archivo de requisitos) y los totales por severidad se basan en esos avisos distintos. M cuenta paquetes. Un paquete que es vulnerable solo a través de una dependencia cuenta con los avisos de esa dependencia, así que M es el número de paquetes vulnerables que informa `npm audit`. El mismo lockfile da el mismo N y M en `check.sh` y en el hook pre-commit. Las decisiones de bloqueo y advertencia no cambian: siguen comparando avisos por paquete e ID con `HEAD`.
- **Listas largas.** El `reason` que llega al agente está limitado a 2500 caracteres. Cada herramienta empieza con una línea de totales (por severidad si la herramienta la da) y luego lista los hallazgos de más a menos graves (npm: critical, high, moderate, low; bandit: HIGH, MEDIUM, LOW; pip-audit no da severidad, así que su lista va por nombre de paquete). En `npm audit`, los paquetes vulnerables solo a través de una dependencia, o que repiten un aviso ya listado, se agrupan en una línea con su cantidad (nombra como máximo 10), y un aviso repetido se lista una sola vez. Si el texto sigue siendo largo, se quitan los hallazgos menos graves en un límite de línea completa y la última línea dice cuántos faltan y que ejecutes `bash scripts/check.sh`, que imprime la lista completa en el mismo orden. Cuando npm sugiere una corrección que es una versión más antigua que la instalada, el texto dice "review manually" en lugar de recomendarla.
- `PostToolUse` corre en cada escritura, así que pip-audit corre solo cuando cambió el checksum de un `requirements.txt` desde la última revisión exitosa. Los checksums se guardan fuera del repo, en `${XDG_STATE_HOME:-$HOME/.local/state}/kiro-secure-starter/`. Un error no guarda el checksum, así que la siguiente escritura lo reintenta.
- **Dependencias: en este kit, pip-audit nunca instala ni compila nada.** `pip-audit -r` puede ejecutar código de los paquetes (por ejemplo un `setup.py`) al resolver dependencias; su modelo de seguridad dice "If you wouldn't pip install it, you should not pip audit it". Como el hook corre solo, usa `--disable-pip --no-deps`. Consecuencias:
  - Cada línea de `requirements.txt` debe fijar una versión exacta (`nombre==versión`). Las líneas sin fijar dan un mensaje de "pin exact versions".
  - Los requisitos por URL, ruta o editables no se pueden auditar. Toda dependencia que pip-audit omite se reporta como **no auditada** (not audited), nunca como limpia.
  - **Las dependencias transitivas no están cubiertas.** Solo se revisan los paquetes que tú listas. Para cubrirlas, lista el conjunto resuelto completo con versiones fijas (por ejemplo generado con `pip-compile`).
- **Secretos en archivos ignorados por git:** dentro de un repo git, los hallazgos de gitleaks en archivos que `git check-ignore` marca como ignorados (por ejemplo un `.env` local) se omiten. Un `.env` que no está ignorado, o que está versionado, se sigue reportando. Sin repo git, se reporta todo.
- **Los archivos creados con comandos de shell no activaron ningún hook** en la prueba del IDE (el matcher es `write`). Los hooks revisan todo el proyecto, así que la siguiente escritura de un archivo debería detectarlos. Se observó con secretos y no se probó con bandit. Ejecuta `bash scripts/check.sh` después de esos cambios.
- **Análisis estático por lenguaje.** bandit corre solo si el proyecto tiene archivos `.py`. Semgrep corre solo si tiene archivos `.js .jsx .mjs .cjs .ts .tsx .mts .cts`. Una herramienta ausente es un error (nunca "limpio") solo para un lenguaje que el proyecto usa, así que un proyecto solo de Python funciona sin Node ni Semgrep, y uno solo de JavaScript funciona sin bandit ni pip-audit. Si falta Semgrep en un proyecto con archivos JS/TS, el hook dice "Semgrep is not installed ... NOT analyzed".
- **Reglas de Semgrep** (`scripts/rules/javascript.yml`, 7 reglas, cada una con enlace a su CWE): `eval`, `new Function`, comandos dinámicos de `child_process`, SQL armado con texto, `innerHTML`/`outerHTML`/`insertAdjacentHTML` dinámicos, `document.write` dinámico y verificación TLS desactivada. La mayoría reconoce formas de código. La regla de SQL sigue los datos dentro de una función (`const q = `SELECT ... ${id}`; db.query(q)` se detecta), no entre funciones ni archivos. Un resultado limpio significa "ninguna de estas formas", no "seguro". La detección de procesos hijos sigue `require`/`import` de `child_process`; los imports con alias como `import { execSync as run }` no se detectan.
- **npm: el kit nunca ejecuta `npm install`, `npm ci`, `npm update` ni `npm audit fix`.** Pueden ejecutar scripts `preinstall`/`postinstall` de los paquetes. El único comando de npm es `npm audit --package-lock-only --json`, que corre solo cuando cambió el checksum de un `package-lock.json` desde la última auditoría que corrió sin error de herramienta (`check.sh` audita todos los lockfiles). Los checksums se guardan fuera del repo, junto a los de pip (`*.npm.sha256`). Una auditoría fallida no guarda el checksum, así que la siguiente escritura reintenta.
- **`package.json` sin `package-lock.json` es "no auditado" (not audited), nunca limpio.** Los hooks lo reportan una vez, y de nuevo solo cuando ese `package.json` cambia (el checksum se guarda junto a los demás, `*.npm-nolock.sha256`), así que no se repite en cada escritura. `scripts/check.sh` siempre lo reporta. `yarn.lock` y `pnpm-lock.yaml` tampoco se auditan. Un `package.json` en una subcarpeta queda cubierto por un `package-lock.json` en una carpeta superior (workspaces).
- **Qué puede y qué no puede hacer `npm audit`.** Solo encuentra vulnerabilidades ya conocidas (avisos del registro). No encuentra fallos desconocidos ni un paquete malicioso que nadie haya reportado. Envía datos de las dependencias al registro: la documentación de npm dice que "submits a description of the dependencies configured in your project to your default registry"; en la práctica son los nombres y versiones del lockfile (no verificamos los campos exactos). El registro es `registry.npmjs.org`, salvo que tu propia configuración de npm (`.npmrc` de usuario o global, variables de entorno) indique otro, así que los nombres de paquetes privados llegan a ese registro. **El `.npmrc` del proyecto no se usa:** un `.npmrc` de proyecto puede definir `registry=http://host/${SECRET}/`, y npm expandiría la variable de entorno y la enviaría a ese host. Por eso el kit copia solo `package.json` y `package-lock.json` a una carpeta temporal y audita allí (probado con un servidor HTTP local: no recibió ninguna petición). Sin red, el hook informa "NOT AUDITED ... tool error", nunca limpio.
- **Semgrep no hace ninguna petición de red en los scripts del kit** (archivo de reglas local, métricas y chequeo de versión desactivados). También se ejecutó en un espacio de red sin red y dio los mismos hallazgos.
- Dentro del repo del kit, el análisis estático y la revisión de dependencias excluyen `demo-app` y `tests/rules` (los ejemplos inseguros de las reglas) porque sus fallos son intencionales. Tu proyecto copiado no tiene esa exclusión, y no tiene esas carpetas.

## Lo que este kit no hace

Un resultado limpio no es una prueba de que tu proyecto sea seguro. El kit no:

- encuentra fallos que nadie ha reportado, ni fallos de lógica, control de acceso roto o errores de diseño. gitleaks, bandit, Semgrep (7 reglas nuestras), pip-audit y `npm audit` buscan solo formas de código conocidas o avisos conocidos;
- sigue datos entre funciones o archivos (la regla de SQL solo los sigue dentro de una función; ver la nota de las reglas de Semgrep arriba), ni revisa código en lenguajes distintos de Python y JavaScript/TypeScript;
- audita dependencias transitivas de Python, `yarn.lock` ni `pnpm-lock.yaml`, ni verifica con hash los paquetes que pip instala para las propias herramientas;
- impide `git commit --no-verify`, un clon sin el hook, un comentario `# nosec` o `// nosemgrep`, ni un archivo que el agente no escribió con una llamada de escritura (usa `bash scripts/check.sh`);
- te dice qué avisos se pueden explotar de verdad en tu código. "N distinct advisories affecting M packages" cuenta lo que listan los registros, no lo que es alcanzable.

## Estado de verificación

**Ejecución final, 2026-12-22, Kali GNU/Linux Rolling x86_64, Python 3.14.10, Node.js v24.24.0, npm 12.2.3** (detalle y salida real en [docs/test-plan.md](docs/test-plan.md)):

- `bash scripts/verify.sh`: 6 `[OK]`, `ALL CHECKS PASSED.`, código 0.
- `bash scripts/test-hooks.sh`: 74 pasaron, 0 fallaron. `bash scripts/test-student-install.sh`: 24 pasaron, 0 fallaron. `bash scripts/check.sh` sobre el kit: todo limpio, código 0.
- `bash scripts/test-install.sh` (`HOME` temporal, descargas reales): 34 pasaron, 0 fallaron. Cubre un proyecto nuevo, una segunda ejecución que no cambia nada, un conflicto que no cambia nada, `--force` con copia de respaldo, `--dry-run` que no escribe nada, una ruta con espacios, un checksum incorrecto (no se instala nada), un proyecto solo de Python, `--with-js` sin Node en el `PATH` y un commit bloqueado por el hook instalado.
- Redacción: un lockfile real de Next.js (`next@9.0.0`, `react@16.9.0`, `react-dom@16.9.0`, creado hoy con `npm install --package-lock-only --ignore-scripts`; npm informa 42 paquetes vulnerables) da **"41 distinct advisories affecting 42 packages (2 critical, 15 high, 16 moderate, 8 low)"** en `check.sh` (repetido tras el cambio; el recuento anterior por paquete en un lockfile parecido era 142). El hook pre-commit usa el mismo código de recuento y se probó con un lockfile sintético. El proyecto anterior que daba "92 known vulnerabilities" y "41 vulnerable packages" no estaba disponible, así que ese lockfile exacto **no** se volvió a probar. No se reprodujo un proyecto con exactamente 41 paquetes vulnerables.
- `demo-app/requirements.txt`: "10 distinct advisories affecting 2 packages".
- **No verificado:** arm64 (el SHA-256 de arm64 está guardado, pero la descarga de arm64 nunca se ejecutó); distribuciones distintas de Kali; instalar con `--with-git-hook` en un repositorio que ya tiene otro hook `pre-commit` solo se probó mediante la negativa propia de `install-git-hook.sh` (código 1), no a través de `install.sh`.

Ejecuciones anteriores, conservadas como historial:

Ejecutado el 2026-12-22 en Kali GNU/Linux Rolling con Python 3.14.10, bandit 1.9.4, pip-audit 2.10.1 y gitleaks 8.30.1:

- `bash scripts/verify.sh` termina con código 0 (bandit encuentra B608, pip-audit reporta vulnerabilidades, gitleaks encuentra 0 secretos en el repo y detecta un secreto falso temporal).
- `pip-audit` reporta 17 hallazgos en `demo-app/requirements.txt` (Flask 3.0.0 y Werkzeug 3.0.0), que son **10 IDs de vulnerabilidad únicos** (contados desde la salida JSON).
- La demo-app arrancó con Flask 3.0.0 y Werkzeug 3.0.0 en Python 3.14.10, y `/search?name=ana` devolvió `{"results":[[1,"ana"]]}`.
- Los tres scripts de hooks y `scripts/check.sh` se ejecutaron a mano con y sin hallazgos. Un paquete local inofensivo cuyo `setup.py` escribe un archivo marcador se revisó con el hook: el marcador no se creó. Detalle en [docs/test-plan.md](docs/test-plan.md).
- El bloque de instalación de gitleaks se ejecutó tal cual (con `X.Y.Z` reemplazado por `8.30.1`) en bash y zsh: checksum `OK` y la shell quedó en el mismo directorio.

- **Verificado** el 2026-12-22 (Kiro IDE 1.7.61, Kali): las revisiones de JavaScript/TypeScript dentro de Kiro IDE. Esta prueba encontró un caso que la regla de SQL anterior no detectaba: `const query = `SELECT ... ${x}`; db.query(query)`. La regla se reescribió en modo taint y los casos están en `tests/rules/javascript.js` y `.ts`.
- Nueva prueba el 2026-12-22 en Kiro IDE 1.7.61 sobre Kali (Python 3.14.10, modelo Auto): los tres hooks `PostToolUse` se ejecutan al escribir archivos y sus hallazgos llegan al agente (bandit B608, gitleaks `github-pat` con el valor oculto, pip-audit PYSEC-2026-2151). El steering se carga (el IDE muestra "Included Steering").

**Soporte para JavaScript/TypeScript** (agregado y probado el 2026-12-22 en Kali con Node.js v24.24.0, npm 12.2.3 y Semgrep 1.190.0; detalle y salida real en [docs/test-plan.md](docs/test-plan.md)):

- `semgrep --test --config scripts/rules tests/rules`: 7/7 reglas pasan; cada una tiene un ejemplo inseguro y uno seguro en `tests/rules/javascript.js` y `javascript.ts`. El hook sobre una copia con los 17 ejemplos inseguros reportó 17 hallazgos, y con los 17 seguros no reportó ninguno (esa prueba se hizo antes de agregar los ejemplos de SQL con variables y no se repitió). Caso que se escapa, visto en Kiro IDE: no se reporta una función que solo devuelve el texto SQL, si la consulta se ejecuta en otro lugar.
- Un proyecto con lockfile y scripts `preinstall`/`install`/`postinstall`/`prepare` en la raíz y en una dependencia `file:`: el hook no creó ningún archivo marcador ni `node_modules`. Un `npm` espía registró una sola llamada: `npm audit --package-lock-only --json`.
- Proyecto solo de Python con `node`, `npm` y `semgrep` fuera del `PATH`: `check.sh` y los dos hooks funcionaron (código 0 limpio, o hallazgos de bandit).
- Sin red (`unshare -rn`): el hook y `check.sh` informan `NOT AUDITED ... tool error` (código 2) y no guardan checksum.
- **No verificado:** los campos exactos que `npm audit` envía al registro; antes del 2026-12-22 los hooks de JavaScript solo se ejecutaron a mano con `</dev/null` (ahora también se revisaron en Kiro IDE, ver arriba). Semgrep se instaló con `pip`, que descargó sus dependencias de PyPI sin verificar hashes.

**No verificado:** el texto completo de las páginas CWE. Ver [docs/sources.md](docs/sources.md): en las secciones de Python, web y base, 20 URLs abren, 17 apoyan su regla y 3 solo en parte (A03:2025 para la regla de fijar versiones, Secrets Management, CWE-668). En la sección de JavaScript/TypeScript, 9 URLs abren, 8 apoyan su regla y 1 solo en parte (CWE-295, que no menciona `rejectUnauthorized`). Una URL puede aparecer en ambas secciones.

## Licencia

MIT, Brenda Mendoza. Ver [LICENSE](LICENSE).
