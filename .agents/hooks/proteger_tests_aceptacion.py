#!/usr/bin/env python3
"""Hook PreToolUse de Antigravity: separa los roles del SDD (constitución, principio 7).

Adaptado del hook de Claude Code (.claude/hooks/proteger_tests_aceptacion.py) al contrato
de hooks de Google Antigravity (.agents/hooks.json):
- Entrada JSON por stdin: `toolCall.name`, `toolCall.args`, `cwd`, `workspacePaths`, etc.
- Salida JSON por stdout con código de salida 0:
  {"decision": "allow"} o {"decision": "deny", "reason": "..."}.

Reglas impuestas:
- QA (`qa-aceptacion` o SDD_ROL=qa): solo escribe tests dentro de la carpeta de una spec
  (`test/acceptance/NNN-nombre/*.dart` o `functions/test/acceptance/NNN-nombre/*.ts`),
  solo con herramientas de edición, y no lee la implementación (`lib/` ni `functions/src/`).
- Validador (`validador` o SDD_ROL=validador): no escribe nada.
- PM (`pm` o SDD_ROL=pm): no escribe código ni tests (`lib/`, `test/`, `functions/src/`, `functions/test/`).
- Dev (`dev`) y cualquier otro (sesión normal, worker de Orca): no escribe en las carpetas
  de aceptación (`test/acceptance/`, `functions/test/acceptance/`).
- Solo el PM lanza al subagente `qa-aceptacion` (`invoke_subagent`).
- Nadie despliega ni borra en Firebase (`firebase deploy|firestore:delete|functions:delete`).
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

ESCRITURA = {
    'edit_file',
    'write_file',
    'replace_file_content',
    'multi_replace_file_content',
    'write_to_file',
}
LANZAR_AGENTE = {'invoke_subagent'}
LECTURA = {'read_file', 'view_file', 'grep_search', 'find_by_name'}
TERMINAL = {'run_command'}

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
COMANDO_QA = re.compile(
    r'^\s*(?:cd\s+functions\s*&&\s*)?'
    r'(flutter\s+(test|analyze)\b'
    r'|npm\s+(--prefix\s+functions\s+)?(test|run\s+build)\b'
    r'|node\s+--test\b'
    r'|dart\s+format\s+((\./)?test/acceptance/\d{3}-[a-z0-9-]+/?\S*\s*)+$'
    r'|orca\s+orchestration\s+(worker-done|send|ask|check)\b)'
)
TUBERIA_LECTURA = re.compile(r'\|\s*(tail|head|grep)\b[^|;&<>`$]*')
ACEPTACION_RE = r'(functions/)?test/acceptance\b'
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
    limpia = ruta.lstrip('./')
    return any(limpia == c or limpia.startswith(c + '/') or ('/' + c + '/') in ruta for c in carpetas)


def escribe(comando: str) -> bool:
    return bool(ESCRITURA_BASH.search(REDIRECCION_INOFENSIVA.sub(' ', comando)))


def comando_qa_permitido(comando: str) -> bool:
    limpio = REDIRECCION_INOFENSIVA.sub(' ', comando).strip()
    limpio = TUBERIA_LECTURA.sub(' ', limpio).strip()
    sin_cd = re.sub(r'^\s*cd\s+functions\s*&&', ' ', limpio)
    if re.search(r'[;&|<>`]|\$\(', sin_cd):
        return False
    return bool(COMANDO_QA.match(limpio))


def dart_fix_sin_ruta_segura(comando: str) -> bool:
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


def permitir() -> None:
    print(json.dumps({'decision': 'allow'}))
    sys.exit(0)


def bloquear(mensaje: str) -> None:
    print(json.dumps({'decision': 'deny', 'reason': mensaje}))
    sys.exit(0)


CABECERA_ORCA_QA = re.compile(
    r'(?m)^\s*Eres el rol QA\.\s+Lee\s+\.agents/agents/qa-aceptacion/agent\.md\b'
)
CABECERA_ORCA_VALIDADOR = re.compile(
    r'(?m)^\s*Eres el Validador\.\s+Lee\s+\.agents/agents/validador/agent\.md\b'
)


def primer_mensaje_transcript(datos: dict) -> str:
    ruta = str(datos.get('transcriptPath') or '').strip()
    if not ruta or not os.path.isfile(ruta):
        return ''
    try:
        with open(ruta, 'r', encoding='utf-8') as f:
            primera = f.readline()
        if not primera:
            return ''
        evento = json.loads(primera)
        return str(evento.get('content') or '')
    except Exception:
        return ''


def rol_actual(datos: dict) -> str:
    candidatos = (
        datos.get('agentName'),
        datos.get('agentType'),
        datos.get('agent_type'),
        datos.get('subagentName'),
        datos.get('agent'),
        os.environ.get('SDD_ROL'),
    )
    for c in candidatos:
        nombre = (c or '').strip().lower()
        if nombre in ROLES_QA:
            return 'qa'
        if nombre in ROLES_VALIDADOR:
            return 'validador'
        if nombre in ROLES_PM:
            return 'pm'
    # Respaldo para workers de Orca lanzados con `--agent antigravity --model ...`:
    # Orca antepone su preámbulo antes de nuestra `--spec`, por eso buscamos la cabecera
    # en cualquier línea de `lastUserInput` o del primer mensaje de `transcriptPath`.
    for texto in (str(datos.get('lastUserInput') or ''), primer_mensaje_transcript(datos)):
        if CABECERA_ORCA_QA.search(texto):
            return 'qa'
        if CABECERA_ORCA_VALIDADOR.search(texto):
            return 'validador'
    return 'otro'


def extraer_ruta_escritura(args: dict) -> str:
    for k in ('Path', 'TargetFile', 'file_path', 'path'):
        if args.get(k):
            return str(args[k])
    return ''


def extraer_rutas_lectura(args: dict) -> list:
    rutas = []
    for k in ('Path', 'AbsolutePath', 'SearchPath', 'SearchDirectory', 'Pattern', 'Includes', 'path', 'file_path'):
        v = args.get(k)
        if isinstance(v, str) and v:
            rutas.append(v)
        elif isinstance(v, list):
            rutas.extend(str(x) for x in v if x)
    return rutas


def resolver_raiz(datos: dict) -> str:
    ws = datos.get('workspacePaths')
    if isinstance(ws, list) and ws:
        return str(ws[0])
    return str(datos.get('cwd') or os.getcwd())


def main() -> None:
    try:
        datos = json.load(sys.stdin)
    except Exception as exc:
        bloquear(f'Error al leer payload del hook de protección SDD: {exc}')

    tool_call = datos.get('toolCall') or {}
    herramienta = str(tool_call.get('name') or datos.get('toolName') or '').strip()
    args = tool_call.get('args') or {}
    raiz = resolver_raiz(datos)
    rol = rol_actual(datos)

    if herramienta in LANZAR_AGENTE:
        tipo = str(args.get('TypeName') or args.get('subagent_type') or '').strip().lower()
        if tipo in ROLES_QA and rol != 'pm':
            bloquear(
                'Bloqueado: solo el PM (agy --agent pm) lanza al subagente qa-aceptacion. '
                'Si un test de aceptación te parece incorrecto, devuélvelo como pregunta al PM.'
            )
        permitir()

    if herramienta in ESCRITURA:
        ruta = extraer_ruta_escritura(args)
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
        permitir()

    if herramienta in LECTURA and rol == 'qa':
        rutas = extraer_rutas_lectura(args)
        for ruta in rutas:
            if dentro(ruta, raiz, CODIGO) or menciona(ruta, CODIGO):
                bloquear(
                    'Bloqueado: QA no lee la implementación (lib/, functions/src/). Usa la sección '
                    '"Interfaces para los tests" de plan.md; si falta una firma, dilo en tu informe.'
                )
        if herramienta == 'grep_search' and not args.get('SearchPath'):
            bloquear(
                'Bloqueado: QA debe indicar SearchPath en grep_search (specs/, docs/, test/helpers/, '
                'test/fixtures/ o las de aceptación), nunca buscar en todo el proyecto.'
            )
        permitir()

    if herramienta in TERMINAL:
        comando = str(args.get('CommandLine') or args.get('command') or '')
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
                    'write_file/edit_file; en la terminal solo flutter test, flutter analyze, dart format '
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
        permitir()

    permitir()


if __name__ == '__main__':
    try:
        main()
    except SystemExit:
        raise
    except Exception as exc:
        print(json.dumps({'decision': 'deny', 'reason': f'Error interno en hook SDD: {exc}'}))
        sys.exit(0)
