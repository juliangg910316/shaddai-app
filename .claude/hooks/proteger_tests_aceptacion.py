#!/usr/bin/env python3
"""Hook PreToolUse de Claude Code: separa los roles del SDD (constitución, principio 7).

Adaptado del de Rueda Viva (SpinStreak) a Studio Shaddai, que tiene dos sitios de tests de aceptación:
la app (`test/acceptance/NNN-nombre/*_test.dart`) y las Cloud Functions
(`functions/test/acceptance/NNN-nombre/*.test.ts`).

El rol sale del campo `agent_type` de la entrada del hook (nombre del subagente o del agente de sesión)
o, en una sesión lanzada a mano, de la variable de entorno SDD_ROL:

- QA (subagente `qa-aceptacion` o SDD_ROL=qa): solo escribe tests dentro de la carpeta de una spec
  (test/acceptance/NNN-nombre/ o functions/test/acceptance/NNN-nombre/), solo con Write/Edit, y no lee
  la implementación (lib/ ni functions/src/).
- Validador (subagente `validador` o SDD_ROL=validador): no escribe nada.
- PM (agente de sesión `pm`, con claude --agent pm, o SDD_ROL=pm): no escribe código ni tests
  (lib/, test/, functions/src/, functions/test/).
- Dev (subagente `dev`) y cualquier otro (sesión normal, worker de Orca): no escribe en las carpetas
  de aceptación.
- Solo el PM lanza al subagente `qa-aceptacion` (herramienta Agent/Task).
- Nadie despliega (`firebase deploy`): el orden funciones → app → reglas lo sigue el autor.

Edit/Write/MultiEdit/NotebookEdit y Read/Grep/Glob se comprueban por ruta. En Bash la comprobación
es aproximada (patrones de escritura o lectura); la revisión del validador cubre el resto.
Exit code 2 = bloquear; el mensaje de stderr le llega a Claude.
"""
import json
import os
import re
import sys

ACEPTACION = ('test/acceptance', 'functions/test/acceptance')
CODIGO = ('lib', 'functions/src')
TESTS = ('test', 'functions/test')
ROLES_QA = {'qa-aceptacion', 'qa'}
ROLES_VALIDADOR = {'validador'}
ROLES_PM = {'pm'}

ESCRITURA = ('Edit', 'Write', 'MultiEdit', 'NotebookEdit')
LANZAR_AGENTE = ('Agent', 'Task')
LECTURA = ('Read', 'Grep', 'Glob')

CARPETA_SPEC = re.compile(
    r'^(test/acceptance/\d{3}-[a-z0-9-]+/.+\.dart'
    r'|functions/test/acceptance/\d{3}-[a-z0-9-]+/.+\.ts)$'
)
ESCRITURA_BASH = re.compile(
    r'(>|\btee\b|\brm\b|\bmv\b|\bcp\b|\btouch\b|\bmkdir\b|\bsed\s+-i|\bperl\s+-[a-z]*i|'
    r'\bgit\s+(add|commit|checkout|switch|restore|rm|mv|apply|stash|reset|merge|rebase|push|pull|clean)\b|'
    r'\bdart\s+(format|fix)\b|\bbuild_runner\b|\bpub\s+(get|add|upgrade|remove)\b|\bgen-l10n\b|'
    r'\bnpm\s+(ci|install|i|uninstall|update)\b|\bpython3?\b|\bnode\s+-e\b)'
)
LECTURA_CODIGO_BASH = re.compile(r'(^|[\s"\'=/])(lib|functions/src|src)/')
REDIRECCION_INOFENSIVA = re.compile(r'\d?>&\d|\d?>\s*/dev/null')
# Comandos que QA puede ejecutar: ejecutar tests, analizar y formatear su carpeta.
COMANDO_QA = re.compile(
    r'^\s*(?:cd\s+functions\s*&&\s*)?'
    r'(flutter\s+(test|analyze)\b'
    r'|npm\s+(--prefix\s+functions\s+)?(test|run\s+build)\b'
    r'|node\s+--test\b'
    r'|dart\s+format\s+((\./)?test/acceptance/\d{3}-[a-z0-9-]+/?\S*\s*)+$)'
)
# Lo que puede seguir a un comando permitido: una tubería a tail/head/grep.
TUBERIA_LECTURA = re.compile(r'\|\s*(tail|head|grep)\b[^|;&<>`$]*')
ACEPTACION_RE = r'(functions/)?test/acceptance\b'
# Comandos que escriben con una ruta de aceptación como destino (no basta con mencionarla).
ESCRIBE_EN_ACEPTACION = re.compile(
    r'(>>?\s*["\']?(\./)?' + ACEPTACION_RE +
    r'|\b(rm|mv|cp|touch|tee|mkdir|rmdir|truncate|ln)\b[^|;&]*' + ACEPTACION_RE +
    r'|\bsed\s+-i[^|;&]*' + ACEPTACION_RE +
    r'|\bperl\s+-[a-z]*i[^|;&]*' + ACEPTACION_RE +
    r'|\bgit\s+(checkout|restore|rm|mv|reset|clean)\b[^|;&]*' + ACEPTACION_RE + r')'
)
CODIGO_O_TESTS_RE = r'(lib|test|functions/src|functions/test)/'
ESCRIBE_EN_CODIGO = re.compile(
    r'(>>?\s*["\']?(\./)?' + CODIGO_O_TESTS_RE +
    r'|\b(rm|mv|cp|touch|tee|mkdir|rmdir|truncate|ln)\b[^|;&]*\b' + CODIGO_O_TESTS_RE +
    r'|\bsed\s+-i[^|;&]*\b' + CODIGO_O_TESTS_RE +
    r'|\bgit\s+(checkout|restore|rm|mv|reset|clean)\b[^|;&]*\b' + CODIGO_O_TESTS_RE + r')'
)
DART_FIX = re.compile(r'\bdart\s+fix\b([^|;&]*)')
DESPLIEGUE = re.compile(r'\bfirebase\s+(deploy|firestore:delete|functions:delete)\b')


def relativa(ruta: str, raiz: str) -> str:
    absoluta = os.path.normpath(os.path.join(raiz, ruta))
    return os.path.relpath(absoluta, raiz).replace(os.sep, '/')


def dentro(ruta: str, raiz: str, carpetas) -> bool:
    if not ruta:
        return False
    rel = relativa(ruta, raiz)
    return any(rel == c or rel.startswith(c + '/') for c in carpetas)


def menciona(ruta: str, carpetas) -> bool:
    """Para patrones de Glob/Grep, que pueden no ser rutas reales."""
    limpia = ruta.lstrip('./')
    return any(limpia == c or limpia.startswith(c + '/') or ('/' + c + '/') in ruta for c in carpetas)


def escribe(comando: str) -> bool:
    """Patrón de escritura, sin contar redirecciones como 2>&1 o >/dev/null."""
    return bool(ESCRITURA_BASH.search(REDIRECCION_INOFENSIVA.sub(' ', comando)))


def comando_qa_permitido(comando: str) -> bool:
    """Un único comando de la lista de QA, como mucho seguido de | tail/head/grep."""
    limpio = REDIRECCION_INOFENSIVA.sub(' ', comando).strip()
    limpio = TUBERIA_LECTURA.sub(' ', limpio).strip()
    sin_cd = re.sub(r'^\s*cd\s+functions\s*&&', ' ', limpio)
    if re.search(r'[;&|<>`]|\$\(', sin_cd):
        return False
    return bool(COMANDO_QA.match(limpio))


def dart_fix_sin_ruta_segura(comando: str) -> bool:
    """`dart fix --apply` sin rutas (todo el proyecto) o con una ruta que incluye test/acceptance/."""
    for m in DART_FIX.finditer(comando):
        argumentos = m.group(1).split()
        if '--apply' not in argumentos:
            continue
        rutas = [a.strip('"\'') for a in argumentos if not a.startswith('-')]
        if not rutas:
            return True
        for r in rutas:
            r = r.rstrip('/')
            if r in ('', '.', './', 'test', './test') or r.lstrip('./').startswith('test/acceptance'):
                return True
    return False


def bloquear(mensaje: str) -> None:
    print(mensaje, file=sys.stderr)
    sys.exit(2)


def rol_actual(datos: dict) -> str:
    agente = (datos.get('agent_type') or '').strip().lower()
    entorno = os.environ.get('SDD_ROL', '').strip().lower()
    nombre = agente or entorno
    if nombre in ROLES_QA:
        return 'qa'
    if nombre in ROLES_VALIDADOR:
        return 'validador'
    if nombre in ROLES_PM:
        return 'pm'
    return 'otro'


def rutas_de_lectura(herramienta: str, entrada: dict) -> list:
    if herramienta == 'Read':
        return [entrada.get('file_path', '')]
    rutas = [entrada.get('path', '')]
    if herramienta == 'Glob':
        rutas.append(entrada.get('pattern', ''))
    if herramienta == 'Grep':
        rutas.append(entrada.get('glob', ''))
    return [r for r in rutas if r]


def main() -> None:
    try:
        datos = json.load(sys.stdin)
    except (json.JSONDecodeError, ValueError):
        return
    herramienta = datos.get('tool_name', '')
    entrada = datos.get('tool_input') or {}
    raiz = os.environ.get('CLAUDE_PROJECT_DIR') or datos.get('cwd') or os.getcwd()
    rol = rol_actual(datos)

    if herramienta in LANZAR_AGENTE:
        tipo = (entrada.get('subagent_type') or '').strip().lower()
        if tipo in ROLES_QA and rol != 'pm':
            bloquear(
                'Bloqueado: solo el PM (claude --agent pm) lanza al subagente qa-aceptacion. '
                'Si un test de aceptación te parece incorrecto, devuélvelo como pregunta al PM.'
            )
        return

    if herramienta in ESCRITURA:
        ruta = entrada.get('file_path') or entrada.get('notebook_path') or ''
        if rol == 'validador':
            bloquear('Bloqueado: el validador no modifica archivos. Informa de lo que encuentres.')
        if rol == 'qa' and not CARPETA_SPEC.match(relativa(ruta, raiz) if ruta else ''):
            bloquear(
                'Bloqueado: QA solo escribe tests dentro de la carpeta de una spec: '
                'test/acceptance/NNN-nombre/*.dart o functions/test/acceptance/NNN-nombre/*.ts. '
                'No modifiques lib/, functions/src/, specs/, los README ni otros archivos.'
            )
        if rol == 'pm' and dentro(ruta, raiz, CODIGO + TESTS):
            bloquear(
                'Bloqueado: el PM no escribe código ni tests (lib/, test/, functions/src/, functions/test/). '
                'Lanza el subagente dev para el código o qa-aceptacion para los tests de aceptación.'
            )
        if rol == 'otro' and dentro(ruta, raiz, ACEPTACION):
            bloquear(
                'Bloqueado: los tests de aceptación (test/acceptance/, functions/test/acceptance/) solo los '
                'escribe el rol QA (constitución, principio 7). Si uno te parece incorrecto, para y dilo.'
            )

    elif herramienta in LECTURA and rol == 'qa':
        for ruta in rutas_de_lectura(herramienta, entrada):
            if dentro(ruta, raiz, CODIGO) or menciona(ruta, CODIGO):
                bloquear(
                    'Bloqueado: QA no lee la implementación (lib/, functions/src/). Usa la sección '
                    '"Interfaces para los tests" de plan.md; si falta una firma, dilo en tu informe.'
                )
        if herramienta == 'Grep' and not entrada.get('path'):
            bloquear(
                'Bloqueado: QA debe indicar la carpeta en Grep (specs/, docs/, test/helpers/, test/fixtures/ '
                'o las de aceptación), nunca buscar en todo el proyecto.'
            )

    elif herramienta == 'Bash':
        comando = entrada.get('command', '')
        sin_inofensivas = REDIRECCION_INOFENSIVA.sub(' ', comando)
        if DESPLIEGUE.search(comando):
            bloquear(
                'Bloqueado: los agentes no despliegan ni borran en Firebase. El autor despliega '
                '(funciones → app → reglas) desde su terminal; deja los pasos en el informe.'
            )
        if rol == 'validador' and escribe(comando):
            bloquear(
                'Bloqueado: el validador solo ejecuta flutter test, flutter analyze, npm test (en functions/) '
                'y comandos de lectura (git diff, git log, git status, ls).'
            )
        if rol == 'qa' and not comando_qa_permitido(comando):
            if LECTURA_CODIGO_BASH.search(comando):
                bloquear('Bloqueado: QA no lee lib/ ni functions/src/ desde la terminal. Usa las interfaces del plan.')
            if escribe(comando) or re.search(r'[;&]|\$\(|`', sin_inofensivas):
                bloquear(
                    'Bloqueado: QA no escribe desde la terminal ni encadena comandos. Crea y edita los tests con '
                    'Write/Edit; en la terminal solo flutter test, flutter analyze, dart format '
                    'test/acceptance/NNN-nombre/ y npm test en functions/ (cada uno por separado).'
                )
        if rol == 'pm' and ESCRIBE_EN_CODIGO.search(sin_inofensivas):
            bloquear('Bloqueado: el PM no escribe en lib/, test/ ni functions/ desde la terminal. Lanza el subagente dev.')
        if rol in ('otro', 'pm') and dart_fix_sin_ruta_segura(comando):
            bloquear(
                'Bloqueado: "dart fix --apply" sin ruta (o con test/) también cambiaría test/acceptance/. '
                'Indica las carpetas: p. ej. "dart fix --apply lib test/features test/core". '
                'Los cambios en test/acceptance/ los hace QA (adaptación mecánica, encargo 4).'
            )
        if rol in ('otro', 'pm') and ESCRIBE_EN_ACEPTACION.search(sin_inofensivas):
            bloquear(
                'Bloqueado: este comando parece modificar los tests de aceptación, que solo toca el rol QA '
                '(constitución, principio 7). Para ejecutarlos usa "flutter test" o "npm test".'
            )


if __name__ == '__main__':
    main()
