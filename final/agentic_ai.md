# Adapting the Schema for Agentic AI

The instructor asked: *"how will you adapt the data or use it with
emerging solutions like say Agentic AI?"*

This document gives three concrete agent use cases that ride on top of
the schema **as it stands today**, plus four schema design principles
that make agents safer and more useful. The goal is not to bolt AI onto
the database — it is to show that the structures we already have are
ready to be consumed by autonomous software.

---

## What "agentic" means in this context

An agent is an LLM-powered process that:

1. **Observes** state via SELECTs (usually against views, never base tables).
2. **Decides** what to do, often multi-step.
3. **Acts** by calling a small set of well-typed tools (insert / update
   on whitelisted tables) — and stops to ask a human when uncertain.

The database's job is to give the agent **a clean read surface, a
narrow write surface, and a perfect audit trail.** Our schema does all
three.

---

## Use case 1 — Auto-Reorder Agent

**Goal.** Eliminate the manual step Devin (Inventory Manager) does
every morning: "scan the low-stock report, decide which lines deserve a
PO, draft them in the supplier portal."

**How it consumes the schema.**

```text
LOOP every 30 min:
    rows = SELECT * FROM v_low_stock_alert WHERE shortfall > 0
    for r in rows:
        if r.shortfall > 0.3 * r.reorder_level:
            draft_po = build_po(supplier=r.supplier_id,
                                product=r.product_id,
                                quantity=r.suggested_order_qty)
            await human_approval(draft_po)
            if approved:
                INSERT INTO purchase_order (...)              -- future table
                INSERT INTO inventory_transaction (...)       -- on receipt
```

**Why this works on our schema.**
- `v_low_stock_alert` already pre-joins everything the agent needs.
- The agent's *only* write path is `inventory_transaction` (after the
  PO arrives). It cannot edit `inventory.quantity` directly — the
  ledger is the source of truth.
- `inventory_policy.lead_time_days` lets the agent compute "do I have
  time to wait or do I need to expedite?"

**Safety rail.** The agent cannot exceed `inventory_policy.max_stock_level`;
the CHECK constraints reject negative quantities; a human approves
every PO above a threshold.

---

## Use case 2 — Anomaly Detection Agent

**Goal.** Catch shrinkage, theft, or process bugs before they show up on
the quarterly report.

**How it consumes the schema.** The agent runs unsupervised over
`inventory_transaction` — the append-only ledger we built specifically
for this purpose.

```text
nightly:
    flagged = SELECT product_id, warehouse_id,
                     SUM(CASE WHEN type='OUTBOUND' THEN qty END) outbound,
                     SUM(CASE WHEN type='ADJUSTMENT' THEN qty END) adj
              FROM inventory_transaction
              WHERE transaction_date >= NOW() - INTERVAL 1 DAY
              GROUP BY product_id, warehouse_id
              HAVING ABS(adj) > 0.1 * outbound;
    for f in flagged:
        page_oncall(f, summary=llm_explain(f))
```

**Why the schema is ready.** Append-only ledger + `transaction_type IN
('INBOUND','OUTBOUND','ADJUSTMENT')` is exactly the shape the agent
needs. No new tables required.

---

## Use case 3 — Natural-Language Query Agent for CSR

**Goal.** Priya (CSR) types "show me Mr. Chen's last three orders and
whether anything is delayed" instead of writing SQL.

**How it consumes the schema.** A retrieval-augmented LLM that has been
given **only the view definitions** (not the base tables) as its
semantic layer. Function-calling exposes:

```text
list_customer_orders(customer_id) -> rows from v_customer_order_history
order_status(order_id) -> row from v_order_fulfillment_status
catalog_search(name) -> rows from product
```

**Why the schema is ready.**
- Views named after business concepts (`v_low_stock_alert`,
  `v_order_fulfillment_status`) are LLM-prompt-readable.
- PII is masked at the view layer — even if the agent leaks a query, it
  cannot leak email or phone.
- The CSR's database role (`sales_csr`) only has SELECT on those views,
  so the agent's blast radius is bounded by GRANT.

---

## Schema design principles that make us agent-ready

### 1. Stable, predictable identifiers

snake_case + singular table names + `*_id` PKs. Agents pattern-match on
this. Random renames break agent caches.

### 2. `created_at` / `updated_at` on every table

Agents need to sync incrementally. Without these columns, every sync is
a full-table scan; with them, the agent can pull only deltas.

### 3. Views as the read API

We never let an agent talk to base tables. View names are the public
contract; base tables are private implementation. This is also what
lets us refactor the schema without re-prompting the agent.

### 4. Append-only ledgers for sensitive state

`inventory_transaction` is append-only by convention. Agent writes are
forward-only inserts; mistakes are visible and reversible. We extend
this principle to future tables (`purchase_order`, `return_request`)
rather than mutating in place.

---

## What we will *not* let an agent do (yet)

- Run arbitrary SQL. Tool-calling whitelist only.
- Write to `customer`, `supplier`, `inventory_policy` directly. These
  are intentionally left to humans.
- Auto-approve a PO above a configurable dollar threshold.
- Operate without an `audit_log` (see `future_evolution.md` §6) once
  agents go beyond demo scale.

The point of designing for agents is not to give them maximum freedom.
It is to give them *exactly enough* surface area to be useful, and
*exactly the right* shape so a human can review what they did.
