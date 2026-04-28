# Presentation Demo Script — 30 minutes, 4 presenters

Audience: instructor + classmates. Tone: educate, do not lecture.
Goal: address every Checkpoint 2 feedback item explicitly, with
time-boxed segments.

> **Roles** Alfred Chen · Joyce Chang · Justin Wang · Lauren Choi
> **Total** 27 min content + 3 min Q&A buffer.

---

## 0. Cold open (Lauren) — 0:00–2:00

> "EfficientWare ships a thousand orders a day from two warehouses with
> 8 SKUs and 5 customers. Today we'll show you how a 12-table database,
> 6 views, and 4 roles let warehouse, inventory, customer service, and
> finance each do their job — without stepping on each other."

Slide 1: title. Slide 2: the four personas (Maya / Devin / Priya / Bart).

---

## 1. Model recap (Alfred) — 2:00–6:00

Slide 3: ERD (carry over from Checkpoint 2 with the snake_case fixes
called out in red).
Slide 4: 12 tables grouped — *Identity* (customer, supplier),
*Catalog* (category, product), *Locations* (warehouse, warehouse_bin),
*State* (inventory, inventory_policy), *Movement* (inventory_transaction,
transfer), *Sales* (orders, order_items).
Slide 5: what changed since Checkpoint 2 — naming unified, FKs corrected,
audit columns added, partition clause moved to a comment for the DBA.

> **Talk track.** "The instructor's first feedback was that the SQL
> needed to actually run. We'll show that on slide 19. The other three
> pieces of feedback shape the rest of the talk."

---

## 2. Data utilization story (Joyce + Justin) — 6:00–12:00

Six minutes is the centerpiece. One slide per persona; speaker hands off.

- **Slide 6 (Justin) — Maya.** Live walk-through of the warehouse_staff
  flow from `data_story.md` Persona 1. Show a screenshot of the
  inventory_transaction insert.
- **Slide 7 (Justin) — Devin.** Open `v_low_stock_alert`. "This is the
  thing the manager looks at first thing in the morning."
- **Slide 8 (Joyce) — Priya.** Demonstrate that CSR sees the *view* and
  the base table is unreachable. (We'll do the actual denial at slide
  17, here we just narrate it.)
- **Slide 9 (Joyce) — Bart.** Read-only executive on view layer only.

---

## 3. Views — why we needed them (Joyce) — 12:00–16:00

- **Slide 10.** "The instructor asked: did we need views? Yes, for
  three reasons." Stable consumer contract, security boundary,
  pre-joined business logic.
- **Slide 11.** Table of all six views, who consumes each, what each
  hides. (Reuse the table from `views.sql` header.)
- **Slide 12.** Live: connect to the sandbox and run

  ```sql
  SELECT * FROM v_low_stock_alert ORDER BY shortfall DESC;
  ```
  showing that `EW-PowerBank 20K` and `EW-Boom Speaker` are both flagged
  in Cleveland, and `EW-Watch S2` in Reno.

---

## 4. Security & role segmentation (Justin) — 16:00–20:00

- **Slide 13.** The four-role design + GRANT matrix from
  `grant_matrix.md`.
- **Slide 14.** "PII is not protected by trust. It's protected by the
  absence of GRANT."
- **Slide 15 (live).** Connect as `csr_demo` and run the denials from
  `security.sql` § LIVE DEMO. Show:
  - `SELECT * FROM v_order_fulfillment_status LIMIT 5` ✅
  - `SELECT * FROM customer LIMIT 1` ❌ DENIED
  - `SELECT * FROM supplier LIMIT 1` ❌ DENIED
- **Slide 16.** Connect as `exec_demo` and try the UPDATE. ❌ DENIED.

> **Backup plan if the live demo breaks.** Pre-recorded screenshots in
> `final/demo_screenshots/` (TODO before rehearsal).

---

## 5. Live SQL demo (Alfred) — 20:00–23:00

- **Slide 17.** Run the full bundle on the sandbox in front of the
  audience.
  ```bash
  mysql -u root < schema.sql
  mysql -u root efficientware < seed.sql
  mysql -u root efficientware < views.sql
  mysql -u root efficientware < security.sql
  mysql -u root efficientware < sample_queries.sql
  ```
- Show the row counts (12 tables populated).
- Pick three queries from `sample_queries.sql` and run them: Q3, Q11,
  Q15 (revenue Pareto).

---

## 6. Future evolution + Agentic AI (Lauren) — 23:00–27:00

- **Slide 18.** Future evolution roadmap (from `future_evolution.md`):
  RMA, lot/serial, multi-currency, demand forecasting, audit log.
- **Slide 19.** "The schema is also our agent contract."
  - Auto-Reorder Agent — reads `v_low_stock_alert`, writes only via
    insert.
  - Anomaly Detection Agent — reads `inventory_transaction` ledger.
  - Natural-Language Query Agent for CSR — only sees views, not base
    tables.
- **Slide 20.** The four design principles that make us agent-ready
  (stable IDs, audit timestamps, view-as-API, append-only ledgers).

> **Talk track.** "We did not change the schema *for* AI. We designed a
> schema that an AI can use *because* good database design and good
> agent contracts are the same thing."

---

## 7. Q&A buffer — 27:00–30:00

Anticipated questions + crisp answers:

- *"Why MySQL?"* — Defaults of the class sandbox; the dialect-specific
  bits (`AUTO_INCREMENT`, `ON UPDATE CURRENT_TIMESTAMP`) are documented
  in the `schema.sql` header for portability.
- *"Why no purchase_order yet?"* — Listed as gap #1 in
  `future_evolution.md`. Today supplier inbound is inferred from
  `inventory_transaction.transaction_type='INBOUND'`.
- *"Why is `executive_readonly` denied on base tables?"* — Defense in
  depth. View layer is the contract; base tables are private. A drift
  in column names (e.g., adding `date_of_birth` to `customer`) does
  not silently leak.
- *"What about row-level security?"* — Today we do object-level (table
  + view) GRANT. Row-level (e.g., per-warehouse staff) is in scope for
  the audit_log + RLS pass discussed in `future_evolution.md`.

---

## Pre-presentation checklist (Day 7 — dress rehearsal)

- [ ] Sandbox connection works from each presenter's laptop.
- [ ] `schema.sql` runs zero-error, screenshot saved.
- [ ] Each `csr_demo` / `exec_demo` / `wh_demo` / `im_demo` actually
      authenticates.
- [ ] All six views return rows on the seed data.
- [ ] Slide deck is ≤ 30 min when run end-to-end.
- [ ] Demo backup screenshots exist in `final/demo_screenshots/`.
- [ ] Each presenter can answer one question outside their own segment.
