# Data Utilization Story — How real users use these structures

The instructor's Checkpoint 2 feedback explicitly asked: *"from your ERD,
dictionary and tables, tell the story of how the data user actually
utilizes the structures."* This is that story.

Four personas walk through a normal day at EfficientWare. Each section
calls out the **tables**, **views**, and **queries** they touch, and the
**business decision** that flows from each interaction. Slides 13–18 in
the deck animate this narrative.

---

## Persona 1 — Maya, Warehouse Operator (Cleveland DC)

**Role.** Floor associate. Receives inbound trucks, picks orders, packs.
**DB role.** `warehouse_staff` — read inventory, write transactions.

| Time of day | What Maya does | DB action | Where it lands |
|---|---|---|---|
| 07:00 | Scans an inbound pallet from supplier 1 | `INSERT INTO inventory_transaction (..., 'INBOUND', qty)` | `inventory_transaction` row, then a trigger / nightly job updates `inventory.quantity` |
| 11:00 | Picks order #3 | `INSERT INTO inventory_transaction (..., 'OUTBOUND', qty)` | Same ledger; orders move from PICKING → PACKING in `orders` |
| 15:00 | Discovers a 2-unit miscount during cycle-count | `INSERT INTO inventory_transaction (..., 'ADJUSTMENT', qty)` | Audit trail preserved; finance can reconcile |
| 17:00 | Eyeballs end-of-shift utilization | `SELECT * FROM v_warehouse_utilization` | Decides whether to call for help tomorrow |

**Why this matters.** Without `inventory_transaction` as an append-only
ledger, Maya's miscount adjustment would silently overwrite the on-hand
count and we would never know shrinkage happened.

---

## Persona 2 — Devin, Inventory Manager

**Role.** Plans replenishment, fires transfers, sets reorder rules.
**DB role.** `inventory_manager` — broad read, write to policy & transfer.

| Time of day | What Devin does | DB action | Where it lands |
|---|---|---|---|
| 08:30 | Opens the daily low-stock alert | `SELECT * FROM v_low_stock_alert ORDER BY shortfall DESC` | Same data the auto-reorder agent reads |
| 09:00 | Sees Reno is short on Watch S2 while Cleveland has slack | `SELECT * FROM v_warehouse_utilization` | Decides on a transfer |
| 09:15 | Files a transfer | `INSERT INTO transfer (...)` | Visible to floor in Q13 |
| 14:00 | Tightens reorder level for cables (Q4 demand spike) | `UPDATE inventory_policy SET reorder_level = ...` | Auto-reorder agent now triggers earlier |
| 16:30 | Reviews supplier lead-times | `SELECT * FROM v_supplier_performance` | Updates `lead_time_days` in policy if a supplier slipped |

**Why this matters.** Devin is the human in the auto-reorder loop. The
view layer is what makes that loop *possible* — he sees the same picture
as the agent and can step in before any PO is sent.

---

## Persona 3 — Priya, Customer Service Rep

**Role.** Answers phone and chat about orders.
**DB role.** `sales_csr` — *view only*, no base-table reads, no PII access.

| Time of day | What Priya does | DB action | Where it lands |
|---|---|---|---|
| 09:00 | Customer asks "where is my order?" | `SELECT * FROM v_order_fulfillment_status WHERE order_id = ?` | Sees status + days_since_order; never sees customer email/phone in the result |
| 11:00 | Customer asks for past purchases | `SELECT * FROM v_customer_order_history WHERE customer_id = ?` | Sees order list and totals; PII columns deliberately not in the view |
| 13:00 | Tries to query `customer` directly out of habit | `SELECT * FROM customer` | **DENIED** — proves the boundary works |
| 15:00 | Browses the catalog while chatting | `SELECT * FROM product` | Allowed; product data is non-sensitive |

**Why this matters.** This is the headline answer to the instructor's
security question. PII is not protected by *trust* — it is protected by
*the absence of GRANT*. The same query Priya knows how to write is
rejected by the database when she runs it.

---

## Persona 4 — Bart, Finance Executive

**Role.** Weekly board updates, working-capital decisions.
**DB role.** `executive_readonly` — view-only on every view, no base
tables.

| Time of day | What Bart does | DB action | Where it lands |
|---|---|---|---|
| Mon 08:00 | Pulls inventory aging | `SELECT * FROM v_inventory_aging WHERE days_since_last_outbound >= 90` | Identifies $X tied up in dead stock |
| Mon 09:00 | Reviews supplier mix | `SELECT * FROM v_supplier_performance` | Flags single-source risk on Audio category |
| Wed 14:00 | Updates board deck with utilization | `SELECT * FROM v_warehouse_utilization` | Justifies opening a 3rd DC or not |
| Fri 16:00 | Pulls top customers | Q14 in `sample_queries.sql` | Drives loyalty-program tier thresholds |

**Why this matters.** Bart is the highest-trust user in the org by
hierarchy, and the lowest-privileged user in the database — by design.
A read-only executive cannot accidentally truncate a table during a
late-night dashboard build, and we do not need to audit every action
he takes because he literally cannot mutate state.

---

## How the four personas compose

```
   warehouse_staff   --writes-->   inventory_transaction (ledger)
                                         |
                                         v
   inventory_manager --reads-->    v_low_stock_alert  --feeds-->  Auto-Reorder Agent
   inventory_manager --writes-->   inventory_policy / transfer
                                         |
                                         v
   sales_csr         --reads-->    v_order_fulfillment_status (PII-masked)
                                   v_customer_order_history    (PII-masked)
                                         |
                                         v
   executive_readonly--reads-->    every view, no writes
```

The schema is the same for everyone; the **views + GRANTs** are what
turn it into four distinct user experiences. That is the answer to the
instructor's question about segmentation.
