# KioskKhata — Workspace Rules (`AGENTS.md`)

> Keep this file lean (<50 lines). Every extra line is taxed on every session.

## 1. Token-Saving Startup Rule
- **Always read [docs/CACHE.md](docs/CACHE.md) first** (~500 tokens vs ~8,000+ tokens for `KioskKhata.html`).
- **Never** read `docs/ERRORS_FIXED.md`, `docs/FIXES_APPLIED.md`, `docs/UPDATES.md`, or `docs/STRUCTURAL_CHANGES.md` in full at startup. Only **append** to them or inspect targeted sections when needed.
- Use bounded line reads (`StartLine`/`EndLine`) on `KioskKhata.html` using the line-map inside `docs/CACHE.md`.
- Do **not** create redundant `PROJECT_STATE.md` or `CHAT_MEMORY.md`; `docs/CACHE.md` is the single rolling state/memory file (>15× savings vs re-reading code).
- **New-Chat Guard (Token Protection):** When context grows large (~15+ tool-heavy turns, a milestone completes, or before switching tasks), **STOP, update `docs/CACHE.md` first, warn the user NOT to continue in the same chat**, and output the copy-paste handoff prompt from `docs/CACHE.md` (or suggest `/compact` if they must stay).

## 2. Read Routing
| Task | Read only |
|---|---|
| Resume / orient | `docs/CACHE.md` |
| Domain / business rules | `docs/CONTEXT.md` |
| DB schema / diagrams / ETA logic | `docs/ARCHITECTURE.md` |
| Bugs / spec gaps | `docs/ERRORS_REMAINING.md` |
| Code edit in prototype | Line range from `docs/CACHE.md` |

## 3. Concept, Workflow & DB Change Protocol
Whenever any concept, workflow, or database structure changes:
1. Update the affected section in `docs/ARCHITECTURE.md` and/or `docs/CONTEXT.md` (bump schema version, e.g. `v1.0` → `v1.1`).
2. Append a concise row to `docs/STRUCTURAL_CHANGES.md` (including **what changed**, **why**, **DB/migration impact**, and **affected files**).
3. Append a 1-line entry to `docs/UPDATES.md`.
4. If fixing a tracked bug, move the entry from `docs/ERRORS_REMAINING.md` to `docs/ERRORS_FIXED.md` and log the patch in `docs/FIXES_APPLIED.md`.
5. Refresh the **Active State** and **Line-Map** in `docs/CACHE.md` (overwrite old summary; keep `CACHE.md` <120 lines).

## 4. Build, Platform & Compute Rule (Laptop Protection)
- **Target stack:** **Flutter** (mobile app + Flutter Web), offline-first.
- **GitHub Actions ONLY:** Never install Flutter/Android SDK or run `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build`, or any heavy compile/emulator task on the local laptop.
- Local machine is strictly for **editing code & docs** (and lightweight `git` commands). All SDK setup, static analysis, testing, and APK/Web builds happen in **GitHub Actions**.

## 5. Non-Negotiable Product Rules
- 100% on-site, **offline-first** (no cloud APIs, no CDN fonts/assets in production).
- Customers identified by **name OR tap-to-capture photo** + token (no face recognition/biometrics).
- Owner auth via **4–6 digit PIN** (hashed, never plaintext).
- Staff eligibility is **always** checked against the **final (leaf) service item**.
- Dashboard counts are **derived from live records**, never stored/typed manually.
- Deferred / out of scope until explicitly requested: staff payments, commissions, customer billing, receipts, revenue reports, charts.
