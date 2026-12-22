# kiro-secure-starter

[English](README.md)

Kit para programar con Kiro de forma más segura. Incluye:

- **Steering** (`.kiro/steering/`): reglas de seguridad para el agente, cada una con su fuente (OWASP 2025 o CWE).
- **Hooks** (`.kiro/hooks/`): cuando el agente escribe un archivo, corren gitleaks (secretos), bandit (análisis estático) y pip-audit (dependencias) y devuelven sus hallazgos al agente.
- **demo-app/**: una app Flask **vulnerable a propósito**, para ver cómo las herramientas detectan los fallos.
- **scripts/verify.sh**: un comando que comprueba que el kit funciona.
- **scripts/check.sh**: un comando que revisa tu propio proyecto después de editar a mano.

> **Aviso:** `demo-app` es vulnerable a propósito. Úsala solo en tu máquina. Escucha solo en `127.0.0.1`. No la publiques.

Este es un proyecto personal de aprendizaje. No es un producto oficial de AWS ni de Kiro.

## Requisitos (Kali Linux)

- Python 3.11 o más reciente (la demo-app se ejecutó en 3.14.10)
- `python3`, `python3-venv` y `pip` (`sudo apt install python3 python3-venv python3-pip`)
- `curl`, `tar` y `sha256sum`
- Acceso a internet (pip-audit consulta PyPI/OSV)
- Kiro (IDE o CLI) para usar hooks y steering

## Instalación paso a paso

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

### 3. Instalar gitleaks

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

### 4. Probar la demo-app (opcional)

```bash
python3 -m venv $HOME/.local/share/kss-demo-venv
$HOME/.local/share/kss-demo-venv/bin/pip install -r demo-app/requirements.txt
$HOME/.local/share/kss-demo-venv/bin/python demo-app/app.py &
sleep 2
curl "http://127.0.0.1:5000/search?name=ana"   # {"results":[[1,"ana"]]}
kill %1
```

### 5. Comprobar todo

```bash
bash scripts/verify.sh
```

Termina con código 0 solo si: bandit encuentra B608 en `demo-app`, pip-audit reporta al menos una vulnerabilidad en `demo-app/requirements.txt`, gitleaks detecta un secreto falso aleatorio creado en una carpeta temporal (y borrado), y gitleaks no encuentra nada en el repo. Si falta una herramienta, imprime instrucciones y termina con código distinto de 0.

## Usar el kit en tu proyecto

Copia solo los hooks, el steering y los scripts que necesitan. No copies las specs del kit. Los archivos con el mismo nombre en tu proyecto se sobrescriben.

```bash
PROJECT=/ruta/a/tu/proyecto
mkdir -p "$PROJECT/.kiro" "$PROJECT/scripts"
cp -r .kiro/hooks .kiro/steering "$PROJECT/.kiro/"
cp -r scripts/hooks scripts/check.sh "$PROJECT/scripts/"
```

Los hooks llaman a `scripts/hooks/*.sh` desde la raíz del proyecto, y esos scripts usan `scripts/hooks/lib.sh`, por eso hace falta toda la carpeta `scripts/hooks`. Se espera que Kiro cargue los hooks al iniciar la sesión.

## Revisar tu proyecto después de editar a mano

Los hooks reaccionan a archivos que escribe el agente, no a tus guardados manuales. Después de editar a mano, ejecuta desde la raíz de tu proyecto:

```bash
bash scripts/check.sh
```

Corre gitleaks, bandit y pip-audit sobre todo el proyecto. Códigos de salida: 0 limpio, 1 hallazgos, 2 error de herramienta o de red, o algo sin auditar (no es un hallazgo). Puedes pasar una carpeta: `bash scripts/check.sh /ruta/a/proyecto`.

## Hooks: límites importantes

- Los hooks usan el formato `.kiro/hooks/*.json` con `"version": "v1"`, trigger `PostToolUse`, matcher `write` y acción `command`.
- En nuestras pruebas con Kiro IDE 1.7.61, los hooks `command` con `PostFileSave` se ejecutaron pero su salida nunca llegó al agente. Un hook `PostToolUse` que termina en 0 e imprime JSON con `decision` `block` y un `reason` sí llegó. El kit usa esa forma. Cuando una revisión está limpia, los hooks de secretos y de análisis estático informan al agente "ran: no findings.". El hook de dependencias queda en silencio si está limpio o si `requirements.txt` no cambió.
- El `reason` indica si es un hallazgo real o un error de herramienta (herramienta ausente, fallo de red).
- `PostToolUse` corre en cada escritura, así que pip-audit corre solo cuando cambió el checksum de un `requirements.txt` desde la última revisión exitosa. Los checksums se guardan fuera del repo, en `${XDG_STATE_HOME:-$HOME/.local/state}/kiro-secure-starter/`. Un error no guarda el checksum, así que la siguiente escritura lo reintenta.
- **Dependencias: en este kit, pip-audit nunca instala ni compila nada.** `pip-audit -r` puede ejecutar código de los paquetes (por ejemplo un `setup.py`) al resolver dependencias; su modelo de seguridad dice "If you wouldn't pip install it, you should not pip audit it". Como el hook corre solo, usa `--disable-pip --no-deps`. Consecuencias:
  - Cada línea de `requirements.txt` debe fijar una versión exacta (`nombre==versión`). Las líneas sin fijar dan un mensaje de "pin exact versions".
  - Los requisitos por URL, ruta o editables no se pueden auditar. Toda dependencia que pip-audit omite se reporta como **no auditada** (not audited), nunca como limpia.
  - **Las dependencias transitivas no están cubiertas.** Solo se revisan los paquetes que tú listas. Para cubrirlas, lista el conjunto resuelto completo con versiones fijas (por ejemplo generado con `pip-compile`).
- **Secretos en archivos ignorados por git:** dentro de un repo git, los hallazgos de gitleaks en archivos que `git check-ignore` marca como ignorados (por ejemplo un `.env` local) se omiten. Un `.env` que no está ignorado, o que está versionado, se sigue reportando. Sin repo git, se reporta todo.
- **Los archivos creados con comandos de shell no activaron ningún hook** en la prueba del IDE (el matcher es `write`). Los hooks revisan todo el proyecto, así que la siguiente escritura de un archivo debería detectarlos. Se observó con secretos y no se probó con bandit. Ejecuta `bash scripts/check.sh` después de esos cambios.
- Dentro del repo del kit, el análisis estático y la revisión de dependencias excluyen `demo-app` porque sus fallos son intencionales. Tu proyecto copiado no excluye nada.

## Estado de verificación

Ejecutado el 2026-12-22 en Kali GNU/Linux Rolling con Python 3.14.10, bandit 1.9.4, pip-audit 2.10.1 y gitleaks 8.30.1:

- `bash scripts/verify.sh` termina con código 0 (bandit encuentra B608, pip-audit reporta vulnerabilidades, gitleaks encuentra 0 secretos en el repo y detecta un secreto falso temporal).
- `pip-audit` reporta 17 hallazgos en `demo-app/requirements.txt` (Flask 3.0.0 y Werkzeug 3.0.0), que son **10 IDs de vulnerabilidad únicos** (contados desde la salida JSON).
- La demo-app arrancó con Flask 3.0.0 y Werkzeug 3.0.0 en Python 3.14.10, y `/search?name=ana` devolvió `{"results":[[1,"ana"]]}`.
- Los tres scripts de hooks y `scripts/check.sh` se ejecutaron a mano con y sin hallazgos. Un paquete local inofensivo cuyo `setup.py` escribe un archivo marcador se revisó con el hook: el marcador no se creó. Detalle en [docs/test-plan.md](docs/test-plan.md).
- El bloque de instalación de gitleaks se ejecutó tal cual (con `X.Y.Z` reemplazado por `8.30.1`) en bash y zsh: checksum `OK` y la shell quedó en el mismo directorio.

- Nueva prueba el 2026-12-22 en Kiro IDE 1.7.61 sobre Kali (Python 3.14.10, modelo Auto): los tres hooks `PostToolUse` se ejecutan al escribir archivos y sus hallazgos llegan al agente (bandit B608, gitleaks `github-pat` con el valor oculto, pip-audit PYSEC-2026-2151). El steering se carga (el IDE muestra "Included Steering").

**No verificado:** el texto completo de las páginas CWE. Ver [docs/sources.md](docs/sources.md): 20 URLs abren, 17 apoyan su regla y 3 solo en parte (A03:2025 para la regla de fijar versiones, Secrets Management, CWE-668).

## Licencia

MIT, Brenda Mendoza. Ver [LICENSE](LICENSE).
