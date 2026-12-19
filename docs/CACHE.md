# KioskKhata — Token-Saving Cache & State (`CACHE.md`)

> Single rolling memory/index file. Keep under **120 lines**. Overwrite the snapshot; never grow into a log.
> **Token ROI:** ~500 tokens to read vs ~8,000+ tokens for `KioskKhata.html` (>15× saved).

## Active State
- **Phase:** Spec & architecture locked (`docs/` complete); prototype untouched.
- **Target Stack & CI:** **Flutter (mobile app + Flutter Web)** — ALL installs, builds, analysis & tests run in **GitHub Actions only** (no local Flutter/SDK tasks).
- **Schema Version:** `v1.0` (canonical SQLite DDL + Web adapter mapping in [ARCHITECTURE.md](ARCHITECTURE.md)).
- **Prototype:** [KioskKhata.html](../KioskKhata.html) (207 lines, 33,128 bytes, single-file `localStorage['kk']`, still has deprecated face-scan flows).
- **Deferred Scope:** Staff payments/payroll, billing, receipts, revenue reports, charts, cloud sync.
- **Next Step:** Scaffold Flutter project + `.github/workflows/` CI (analyze, test, APK, Web build) so everything runs on GitHub Actions.

## Key Invariants (Quick Ref)
- **Service Tree:** Unlimited depth. Leaf (`has_children = 0`) = bookable + priced + time rule. Branch (`has_children = 1`) = display only; `same_price = 1` sets `common_price` inherited by its direct children/leaves. Sibling names unique (case-insensitive).
- **Price:** `effectivePrice(leaf) = parent.same_price ? parent.common_price : leaf.own_price` (walk up if ancestor inherits, or enforce on direct parent).
- **Duration `[best, worst]` (min):** Fixed → `[dur, dur]`. Dynamic → `[min, max + buffer]`.
- **Permissions:** Stored ONLY as `(staff_id, leaf_node_id)`. Branch states (`checked` / `unchecked` / `mixed`) are derived.
- **Presence:** `present = (attendance == 'in') AND (not weekly off-day) AND (shiftStart <= now < shiftEnd)` where blank shift falls back to business hours.
- **Eligibility:** `present` staff who have `leaf_node_id`, filtered to `preferred_staff_id` if chosen.
- **ETA Engine:** Token-ordered greedy assignment. Pick eligible staff with smallest `[worstEnd, bestEnd]`. Advance staff availability by `[bestDur, worstDur]`. If no eligible staff → `no_eligible_staff`.
- **Running Late:** Active service where `now > start_time + worstDur`.
- **Dashboard Equality:** `present == busy + free`. `waiting`, `active`, `done`, `left` are mutually exclusive statuses (no double-counting).

## Schema Quick-List (`v1.0`, see [ARCHITECTURE.md](ARCHITECTURE.md))
| Table | PK | Key Columns / FKs |
|---|---|---|
| `businesses` | `id` | `name, location, phone, open_time, close_time, off_days_json, is_live` |
| `owners` | `id` | `business_id→businesses, name, phone, email, address, pin_hash, is_primary, staff_id→staff?` |
| `staff` | `id` | `business_id→businesses, name, phone, shift_start?, shift_end?, provides_all, attendance_status` |
| `service_nodes` | `id` | `business_id→businesses, parent_id→service_nodes?, name, has_children, same_price, common_price, own_price, time_type, duration_min, min_min, max_min, buffer_min, sort_order` |
| `staff_service_permissions` | `(staff_id, service_node_id)` | Junction strictly to leaf nodes |
| `queue_customers` | `id` | `business_id, service_date, token_number, token_code, name, service_node_id, preferred_staff_id?, assigned_staff_id?, status, registered_at, started_at, completed_at, left_at` |
| `daily_counters` | `(business_id, service_date)` | `last_token_number` |
| `schema_migrations` | `version` | `applied_at, note` |

## Line-Map: `KioskKhata.html` (207 lines)
| Lines | Contents |
|---|---|
| `1–6` | HTML head, **Google Fonts CDN (offline bug)** |
| `7–46` | CSS variables (light/dark), layout styles |
| `48–56` | Constants (`DAYS`, `TEL`), `localStorage['kk']` load/save, `get`/`put` helpers |
| `57–72` | Tree helpers: `find`, `leaves`, `LV`, `number`, `mk`, `pr`, `tm`, `nodeErr`, `done` |
| `73–76` | Readiness check `chk()` (includes deprecated face check) |
| `77–87` | Validation rules `ER` (`biz`, `owner`, `face`, `services`, `node`, `staff`, `sform`, `faces`, `preview`, `live`) |
| `88–97` | UI builders: `F`, `SG`, `prev`, `allBr`, `FV` (face), `PVS` (preview) |
| `98–116` | Wizard views `V`: `welcome`, `biz`, `owner`, `face`, `owners`, `services`, `node`, `staff`, `sform`, `sassign`, `faces`, `preview`, `live` |
| `117–129` | Queue/time engine: `now`, `T`, `HM`, `dur`, `full`, `here`, `act`, `addC`, **`est()`**, `rng`, `rel`, `wt` |
| `130–150` | Dashboard `DASH()` (counts, staff floor, waiting queue, attendance, reg flow) |
| `151–153` | Navigation maps `NX`, `BK`, seed helpers `L`, `B`, `link`, `un` |
| `154–198` | Action handlers `A` (`set`, `wk`, `next`, `back`, `sample`, `sstaff`, `tg`, `scan`, `start`, `done`, `left`, `pres`, `demo`, `reset`) |
| `199–206` | Step progress index `IDX`, render loop `R()`, click/input/change listeners, 20s tick |

## Open P0 Blockers (see [ERRORS_REMAINING.md](ERRORS_REMAINING.md))
- `E-001` Face scan still present (deprecated by spec).
- `E-002` Missing customer name input & `T-001` token formatting.
- `E-003` Owner PIN plaintext & unverified on go-live (`ER.live`).

## Session Memory (Rolling, max 5 bullets)
- `2026-12-19`: Created `AGENTS.md` + `docs/` suite (8 files) from user spec & `KioskKhata.html` audit.
- `2026-12-19`: Skipped separate `PROJECT_STATE.md`/`CHAT_MEMORY.md` to avoid duplicate-token overhead; `CACHE.md` covers both.
- `2026-12-19`: Added **Flutter + Flutter Web** target & **GitHub Actions-only** build/test/install rule (`SC-005`).
- `2026-12-19`: Added **New-Chat Guard** rule to `AGENTS.md` + copy-paste bootstrap prompt below.

## New-Chat Handoff Prompt (Copy-Paste Into Fresh Chat)
```text
Resume KioskKhata in g:\My Drive\Kiosk.
Follow AGENTS.md strictly:
1. Read ONLY docs/CACHE.md first (do NOT read KioskKhata.html or the append-only logs in full).
2. Read docs/CONTEXT.md, docs/ARCHITECTURE.md, or docs/ERRORS_REMAINING.md only if my task needs them.
3. Flutter + Flutter Web builds/tests/SDK installs run ONLY in GitHub Actions (never on my laptop).
4. Log any concept/workflow/DB change in docs/STRUCTURAL_CHANGES.md, docs/UPDATES.md, and refresh docs/CACHE.md.
5. Warn me and stop when this chat grows large (~15+ heavy turns or after a milestone) so I can open a new chat.

Task: <write your next task here>
```
