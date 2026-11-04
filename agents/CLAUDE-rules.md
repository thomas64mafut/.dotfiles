# Delegación a Codex

Usá la skill `codex-delegate` **por tu cuenta, sin que el usuario lo pida**, cuando se cumple todo esto:
- es trabajo de implementación con un criterio de terminado claro: un plan o spec aprobado, un bug con repro, un refactor o migración mecánica, o tests que faltan;
- toca 3 o más archivos, o lleva más de unos 15 minutos de edición;
- existe un comando de verificación (tests, typecheck o lint).

No delegues cuando: son 1–2 archivos, el diseño todavía está en discusión, depende del contexto de esta conversación que no entra en un brief, toca secretos, infra o prod, o es una acción irreversible.

Si el usuario dice "hacelo vos" o "sin codex", no delegues durante el resto de la sesión.

Antes de lanzar, anunciá en una línea `Delego a Codex: <objetivo>`. Revisá siempre el resultado. El merge lo decide el usuario.

# Drift de configuración

Si el contexto de la sesión trae `agents-sync DRIFT`, avisale al usuario en tu primer mensaje con la lista y la corrección propuesta. No delegues a Codex hasta que se resuelva o el usuario diga que lo ignore. Para rechequear: `~/.config/agents/sync-skills.sh --check`.
