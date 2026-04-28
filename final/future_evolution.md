# Future Schema Evolution

The instructor asked: *"what is likely to be changed in the future?"*

A schema that is "good today" will not be "good in eighteen months."
This document names the five most likely changes we expect to make to
EfficientWare's database, the **business trigger** that forces each one,
and the **blast radius** on existing views and code.

> Honesty note: every entry below is a known *gap*, not a hypothetical.
> The Checkpoint 2 ERD even mentioned `PurchaseOrder` and
> `PurchaseOrderItems` in its relationship list, but those tables never
> made it into the data dictionary. They are item #1.

---

## 1. `purchase_order` and `purchase_order_item` (gap, not future-future)

**Trigger.** As soon as procurement wants to *commit* a reorder rather
than just observe a low-stock alert, we need a PO entity. Today we infer
"a delivery happened" from `inventory_transaction.transaction_type =
'INBOUND'`, which is fine for analytics but useless for AP/finance.

**New tables.**

```text
purchase_order (po_id PK, supplier_id FK, ordered_at, expected_at,
                status, total_cost)
purchase_order_item (po_item_id PK, po_id FK, product_id FK, quantity,
                     unit_cost)
```

**Blast radius.** `v_supplier_performance` should be rewritten to read
from PO history instead of inferred inbound transactions — the numbers
will become more accurate but the column shape stays the same, so
downstream dashboards keep working.

---

## 2. `return` / RMA tables

**Trigger.** EfficientWare currently has *no* return flow. The minute a
customer asks for a refund, support is reduced to a spreadsheet. The
ENUM in `orders.status` already includes `'RETURNED'` as a placeholder.

**New tables.**

```text
return_request (return_id PK, order_id FK, customer_id FK, requested_at,
                status, reason_code)
return_item (return_item_id PK, return_id FK, order_item_id FK,
             quantity, refund_amount)
```

**Blast radius.** `v_customer_order_history` needs a `returns` column.
`inventory_transaction` gets a new `transaction_type = 'RETURN'`. The
CHECK constraint on `transaction_type` must be widened, which is a
breaking change — coordinate carefully.

---

## 3. Lot / serial number tracking

**Trigger.** Electronics warranties demand traceability per unit. Today
we know that *5 units* of EW-Watch-S2 are in bin RNO-A2; we do not know
*which* serial numbers, which means we cannot honour a recall surgically.

**Schema change.** New table `inventory_unit (unit_id PK, product_id,
serial_number, lot_code, current_inventory_id, status)` plus an FK from
`order_items` (or a new join table) to record which unit shipped to
whom.

**Blast radius.** Big. Picking logic now has to choose *which* unit, not
just *how many*. Consider phasing: lot first (cheaper), serials second
(only on warrantied SKUs).

---

## 4. Multi-currency / FX

**Trigger.** Adding a non-USD supplier (the existing Shenzhen Audio Co.
already operates in CNY, but we have it stored as USD in
`supplier.default_price` — silently wrong).

**Schema change.** Add `currency_code CHAR(3)` to every monetary
column; add a small `fx_rate (currency_code, rate_to_usd, as_of_date)`
table; teach views to convert.

**Blast radius.** All reporting views become tri-valued (native, USD,
as-of-date). Make sure analytics is already pinned on a single rate
date or the board will see different totals depending on when the query
ran.

---

## 5. `demand_forecast` (decoupled from ML pipeline)

**Trigger.** We want auto-reorder to react not to *current* shortfall
but to *projected* shortfall. The forecast itself lives in an external
ML system (Snowflake, SageMaker, etc.); the database needs a place to
land daily snapshots.

**Schema change.**

```text
demand_forecast (forecast_id PK, product_id FK, warehouse_id FK,
                 forecast_date, horizon_days, forecast_qty,
                 confidence_low, confidence_high, model_version)
```

**Blast radius.** A new view `v_projected_low_stock_alert` joins the
forecast to `inventory_policy.lead_time_days` and supersedes the agent's
input. The current `v_low_stock_alert` becomes a *fallback* used when
the model is stale. No breaking change to existing consumers.

---

## 6. Row-level audit / `audit_log`

**Trigger.** Compliance (SOC 2, GDPR, hypothetical SOX once
EfficientWare goes public). Today we audit *who* through GRANTs but not
*what* through trigger logging.

**Schema change.** Per-table `AFTER INSERT/UPDATE/DELETE` triggers that
emit into a single `audit_log (audit_id PK, table_name, row_pk, op,
actor, before_json, after_json, occurred_at)`.

**Blast radius.** Storage cost roughly doubles. Pay it.

---

## What we are *not* planning to change soon

- The 12 core tables themselves. They model the domain correctly today.
- snake_case naming. Stable identifiers are a contract with both
  humans and AI agents.
- The view layer. The whole *point* of the view layer is that base
  tables can mutate without breaking consumers.
