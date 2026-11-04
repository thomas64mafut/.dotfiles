---
name: codex-delegate
description: Delega una tarea de implementación acotada a Codex CLI en un worktree aislado y revisa el resultado antes de entregarlo. Usar con "delegale a codex", "que lo haga codex", "codex-delegate", y proactivamente cuando la tarea cumple los criterios de delegación de ~/.config/agents/CLAUDE-rules.md.
---

# codex-delegate

Codex hereda la config local: `~/.codex/AGENTS.md` (caveman, ponytail, Rex), plugins y `~/.agents/skills`, que `~/.config/agents/sync-skills.sh` mantiene alineado con `~/.claude/skills`.

## Reglas

- Codex no ve esta conversación: el brief tiene que ser autocontenido.
- Codex nunca hace push, PR, deploy ni toca secretos (`.env*`, keys). El sandbox `workspace-write` ya corta la red; no lo abras sin que el usuario lo apruebe.
- El reporte de Codex no prueba nada: revisá el diff y corré la verificación vos.
- Codex no commitea: su sandbox deja `.git` en solo lectura. Deja los cambios sin commitear en su worktree, y la rama y el commit los hacés vos después de revisar.
- El merge lo decide el usuario. Nunca mergees automáticamente.
- No delegues: cambios de 1–2 archivos, diseño todavía en discusión, contexto que no entra en un brief, infra/prod, acciones irreversibles.

## Flujo

### 1. Precondiciones
1. `~/.config/agents/sync-skills.sh --check`. Si hay DRIFT que afecte la tarea (codex ausente, plugin faltante, modos faltantes), frená y mostrá la corrección.
2. El repo es git y tiene al menos un commit. Si hay cambios sin commitear, avisá: Codex parte de `HEAD` y no los ve.
3. Identificá el comando de verificación (tests/typecheck/lint del proyecto). Sin verificación posible, no delegues.

### 2. Brief
Escribilo en el scratchpad (o `$TMPDIR`) como `codex-brief-<slug>.md`:

```markdown
# Tarea: <objetivo en una línea>

## Contexto
<qué es el proyecto, por qué este cambio; leer: <archivos/docs, p.ej. PLAN.md>>

## Hecho cuando
- <criterio verificable 1>
- `<comando de verificación>` pasa

## Restricciones
- Alcance cerrado: solo <archivos/módulos>. Nada fuera de eso.
- Sin dependencias nuevas salvo justificadas en el reporte.
- Skills útiles: <nombres, si aplica>.
- Prohibido: git push, crear PR, deploy, leer o escribir secretos/.env*, editar fuera del repo.

## Entrega
- No hagas commits ni crees ramas: dejá los cambios sin commitear en el worktree.
- Reporte final: qué hiciste, qué no, qué verificaste (con output), dudas abiertas.
```

### 3. Ejecutar
Anunciá en una línea: `Delego a Codex: <objetivo>`. Corré en background (`run_in_background: true`):

```bash
codex exec --worktree -C <repo> -s workspace-write \
  -o <scratch>/codex-last-<slug>.md - < <scratch>/codex-brief-<slug>.md
```

Si la tarea necesita red (por ejemplo `bun install`), pedí permiso y agregá `-c sandbox_workspace_write.network_access=true`. Mientras tanto seguí con otra cosa; no hagas polling.

### 4. Revisar (obligatorio)
1. Leé `codex-last-<slug>.md`.
2. Ubicá el worktree (`git -C <repo> worktree list`; es el que está en detached HEAD, bajo `~/.codex/worktrees/`).
3. `git -C <wt> status --short` y `git -C <wt> diff`. Los archivos nuevos se revisan leyéndolos.
4. Corré la verificación dentro del worktree.
5. Si el diff no es trivial, revisalo con `code-review-and-quality` y `ponytail:ponytail-review`.
6. Si está aprobado: `git -C <wt> switch -c codex/<slug>`, `git add` **solo de los archivos revisados** (nunca `-A`: arrastra caches o builds) y un commit Conventional.

### 5. Cerrar
- Reportá al usuario: el resumen del cambio, la rama o el worktree, el resultado de la verificación y los problemas encontrados.
- Si hay que corregir: si es menor, arreglalo vos en el worktree; si es grande, `codex exec resume --last` con el feedback, en el mismo worktree.
- Ofrecé el merge (`git merge codex/<slug>`) y la limpieza (`git worktree remove <path>`), pero solo los ejecutás si el usuario los confirma.
