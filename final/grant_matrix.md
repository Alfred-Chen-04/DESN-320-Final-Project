# GRANT / REVOKE Matrix

A single-page reference for the deck (slide ~16) and the demo script.
Source of truth: `security.sql`.

Legend:

- `R` — SELECT
- `W` — INSERT / UPDATE / DELETE (as listed)
- `—` — no access (any attempt should be **denied**)
- `R*` — column-level read (PII columns excluded by view)
- `W:cols` — UPDATE limited to the listed columns

| Object \\ Role            | warehouse_staff | inventory_manager | sales_csr | executive_readonly |
|---|---|---|---|---|
| **Base tables** |
| `customer`                | —               | —                 | —         | —                  |
| `category`                | R               | R                 | R         | —                  |
| `supplier`                | —               | R                 | —         | —                  |
| `product`                 | R               | R                 | R         | —                  |
| `warehouse`               | R               | R                 | —         | —                  |
| `warehouse_bin`           | R               | R                 | —         | —                  |
| `inventory`               | R               | R, W:`quantity`   | —         | —                  |
| `inventory_policy`        | —               | R, W              | —         | —                  |
| `inventory_transaction`   | R, W (INSERT)   | R, W (INSERT)     | —         | —                  |
| `transfer`                | R, W            | R, W              | —         | —                  |
| `orders`                  | —               | —                 | —         | —                  |
| `order_items`             | —               | —                 | —         | —                  |
| **Views** |
| `v_low_stock_alert`       | —               | R                 | —         | R                  |
| `v_order_fulfillment_status` | —            | R                 | R         | R                  |
| `v_supplier_performance`  | —               | R                 | —         | R                  |
| `v_warehouse_utilization` | R               | R                 | —         | R                  |
| `v_inventory_aging`       | —               | R                 | —         | R                  |
| `v_customer_order_history`| —               | —                 | R*        | R                  |

## Why three of the four roles read PII through views, not base tables

`customer` carries email and phone. None of `sales_csr`,
`inventory_manager`, or `executive_readonly` can `SELECT * FROM
customer`. They reach the customer name only via
`v_customer_order_history` and `v_order_fulfillment_status`, which
project a *narrower* column set on purpose.

This means a future PII addition (date of birth, billing address) does
**not** automatically leak — the security boundary is the view's column
list, not the table's.

## Demo: four "should-deny" queries to run live

Run these during slide 17 to prove the boundary works.

```sql
-- as csr_demo
SELECT * FROM customer LIMIT 1;            -- DENIED (no GRANT)
SELECT * FROM supplier LIMIT 1;            -- DENIED
SELECT * FROM inventory_transaction LIMIT 1; -- DENIED

-- as exec_demo
UPDATE inventory SET quantity = 0 WHERE inventory_id = 1; -- DENIED

-- as wh_demo
SELECT * FROM customer LIMIT 1;            -- DENIED

-- as im_demo
INSERT INTO orders (customer_id, order_date, status, total_price)
  VALUES (1, CURRENT_DATE, 'NEW', 0);      -- DENIED (no GRANT on orders)
```

If any of those *succeed*, we have a mis-grant — fix `security.sql`
before presenting.
