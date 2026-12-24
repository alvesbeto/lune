# Upstream sync playbook (OpenBot)

Keeps **Luni** aligned with [anomalyco/rune](https://github.com/anomalyco/rune) (primary twin) and selectively adopts ideas from [DEEIX-AI/cpui](https://github.com/DEEIX-AI/cpui) (CPU-rendered desktop UI, secondary inspiration). Goal: a complete **native GPU/software UI framework for Free Pascal** — not Lazarus LCL.

## Pascal-first (mandatory)

Rune and cpui are **reference only**. Every **PORT** is **Free Pascal** in this repo:

- **Framework code**: `src/luni_*.pas` and integrated units under `src/**` — `{$mode objfpc}{$H+}`, zero LCL, no Rust/Go modules in the product tree.
- **Behavioural ports**: `pascal/<unit>_pas/src/port.pas` + `harness.lpr`, then merge into `src/` after `pascal-anything gate`.
- **cpui ideas** are re-authored as Pascal types and procedures in the right `luni_*` package — never copied Rust sources or FFI to cpui.
- **Shell/Python** (`scripts/*`, parity compare) are golden-image or CI oracles only; new UI/runtime/CLI behaviour goes to Pascal (`src/cli/luni_cli.lpr` for flags, `luni_tooling` for headless).
- **One capability, one language**: if Rune and cpui both have a widget, port Rune semantics in Pascal; borrow cpui only for naming/ergonomics that do not fork a second code path.

## Repository

- Path: `/home/beto/Documentos/dev/Repositorios/lune`
- Remote: `origin` → `git@github.com:alvesbeto/lune.git`
- Branch: `main` unless `git status` shows another tracking branch; push that branch.
- Local Rune checkout (preferred for deep reads): `/home/beto/Documentos/dev/Repositorios/rune`

## Governance (read every run)

1. `AGENTS.md`, `.agents/rules/index.md`, `.agents/rules/workflow.md`, `.agents/rules/projeto.md`
2. `.agents/rules/specs/00-master-roadmap-and-crate-mapping.md` and `09-parity-matrix-and-pascal-anything-gates.md`
3. `PLAN.md` and `pascal/RULES.md`

**Non-negotiable:** zero LCL; `{$mode objfpc}{$H+}`; behaviour changes go through `pascal-anything` gate when a bridge exists.

## Trackers

| File | Upstream |
| --- | --- |
| `docs/upstream-anomalyco-rune.json` | `anomalyco/rune` |
| `docs/upstream-deeix-cpui.json` | `DEEIX-AI/cpui` |

Update `lastSeenSha`, `lastSeenMessage`, `lastCheckedAt` (UTC ISO), `notes` / `lastSyncNotes`, and append to `ported` / `skip` / `defer` as needed.

## Sync mirrors

```bash
UP=/tmp/lune-upstream
mkdir -p "$UP"
for pair in rune:https://github.com/anomalyco/rune.git \
            cpui:https://github.com/DEEIX-AI/cpui.git; do
  name="${pair%%:*}"; url="${pair#*:}"
  if [ -d "$UP/$name/.git" ]; then git -C "$UP/$name" fetch --depth=300 origin
  else git clone --depth=300 "$url" "$UP/$name"; fi
done
# Also: git -C /home/beto/Documentos/dev/Repositorios/rune pull --ff-only when .git exists
```

## Phase A — New Rune commits

1. `lastSeenSha` from `docs/upstream-anomalyco-rune.json`.
2. `git -C "$UP/rune" log --oneline "${lastSeenSha}..HEAD"` (and/or local `rune` mirror).
3. Oldest-first, classify each commit:
   - **PORT**: crates mapped in `00-master-roadmap`, runtime/el/motion/render/kit/text/platform/tooling, parity scripts, `tests/test_luni.lpr`, agent specs.
   - **SKIP**: unrelated CI, deps-only, site, legal, non-UI Rust services.
   - **DEFER**: needs new spec/ADR or large crate; record reason.
4. **PORT workflow:**
   - Update or add spec in `.agents/rules/specs/` when behaviour is new.
   - Use `pascal-anything bridge` → `record`/`--inputs` → `port.pas` → `gate` for the affected unit; then integrate into `src/luni_*.pas`.
   - Deduplicate: extend `luni_core_*`, `luni_runtime`, or shared helpers instead of copying logic into kit/examples.
5. Refresh `pascal-anything analyze` / `PLAN.md` when crate inventory shifts materially.

## Phase B — Rune feature gap scan

Compare upstream `crates/*` and public API (`rune/src/lib.rs`, `llms.txt` if present) against:

- `src/` tree and parity matrix `09`
- CLI/tooling flags in `src/cli/luni_cli.lpr` vs `rune-cli`
- Headless tooling (`--snap`, `--tree`) per ADR-0004

Small gaps: implement. Large gaps: `defer` + bullet in `PLAN.md` or spec.

## Phase C — cpui (selective reuse)

1. Walk commits since `docs/upstream-deeix-cpui.json` → `lastSeenSha`.
2. **PORT** when cpui adds a pattern Luni lacks and Rune does not already cover—e.g. input affixes, counters, calendar widgets—implemented in `luni_kit` / `luni_edit` / runtime input with Pascal types and gates.
3. **SKIP** when the same capability exists in Rune (port from Rune, not cpui) or would duplicate an existing `luni_*` module.
4. Document intentional cpui-derived APIs in an ADR or spec addendum; cite inspiration, not affiliation.

## Validation (when anything changed)

```bash
cd /home/beto/Documentos/dev/Repositorios/lune
./build.sh
./bin/test_luni   # or run tests binary produced by build.sh
```

For every touched `pascal/*_pas`: `pascal-anything gate` on that crate.

When `src/kit`, `src/render`, or `src/gpu` changed, run `./scripts/luni-kit-gallery-gate.sh` if Rune kit-gallery binary is available (`RUNE_KIT_GALLERY` or `../rune/target/release/kit-gallery`).

## Finish trackers

Set each upstream `HEAD` in trackers; write concise run notes.

## Git publish

1. `git pull --rebase origin main` (done at start; rebase again if needed).
2. English commit message summarizing PORT/SKIP/DEFER. Trailer:

```
Co-authored-by: OpenBot <335604065+openbotgit[bot]@users.noreply.github.com>
```

3. `git push origin HEAD`
4. Thread report: commit hash or no-op, gates run, parity impact.

## OpenBot

- No changes: `openbot.routine_no_update` (no user text).
- Hard failure: `openbot.routine_report_failure` after retries.