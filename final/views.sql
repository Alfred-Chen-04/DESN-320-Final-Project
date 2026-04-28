-- =====================================================================
-- EfficientWare Business Views
-- Purpose: provide a stable, role-appropriate read API for end users.
--          Each view answers a real persona question and (in several
--          cases) doubles as a security boundary that hides PII or
--          commercial data on the underlying tables.
-- Run order: schema.sql -> seed.sql -> views.sql -> security.sql
-- =====================================================================
-- Why views at all? (instructor's question: "did you need to add views?")
--   1. Stable contract for app/agent consumers — base tables can evolve
--      under the hood without breaking dashboards or AI agents.
--   2. Security boundary — CSRs can read order status without seeing
--      customer PII or supplier pricing.
--   3. Pre-joined business logic — analysts get the right join shape
--      and date math up front, eliminating ad-hoc query mistakes.
-- =====================================================================

DROP VIEW IF EXISTS v_low_stock_alert;
DROP VIEW IF EXISTS v_order_fulfillment_status;
DROP VIEW IF EXISTS v_supplier_performance;
DROP VIEW IF EXISTS v_warehouse_utilization;
DROP VIEW IF EXISTS v_inventory_aging;
DROP VIEW IF EXISTS v_customer_order_history;

-- ---------------------------------------------------------------------
-- 1. v_low_stock_alert
-- Persona: Inventory Manager
-- Business question: which (product, warehouse) pairs are at or below
--                    reorder level and need a purchase order today?
-- Hides: nothing sensitive — open to managers and the auto-reorder agent.
-- ---------------------------------------------------------------------
CREATE VIEW v_low_stock_alert AS
SELECT
    p.product_id,
    p.product_name,
    w.warehouse_id,
    w.warehouse_name,
    i.quantity                              AS current_qty,
    ip.reorder_level,
    ip.reorder_quantity                     AS suggested_order_qty,
    ip.lead_time_days,
    s.supplier_id,
    s.supplier_name,
    (ip.reorder_level - i.quantity)         AS shortfall
FROM inventory i
JOIN inventory_policy ip
    ON ip.product_id = i.product_id
   AND ip.warehouse_id = i.warehouse_id
JOIN product p   ON p.product_id   = i.product_id
JOIN warehouse w ON w.warehouse_id = i.warehouse_id
JOIN supplier  s ON s.supplier_id  = p.supplier_id
WHERE i.quantity <= ip.reorder_level;

-- ---------------------------------------------------------------------
-- 2. v_order_fulfillment_status
-- Persona: CSR / Ops
-- Business question: where is each open order in the pick/pack/ship flow?
-- Hides: customer email/phone (PII). CSR sees only the customer name.
-- ---------------------------------------------------------------------
CREATE VIEW v_order_fulfillment_status AS
SELECT
    o.order_id,
    o.order_date,
    o.status,
    c.customer_id,
    c.customer_name,            -- name only; PII columns intentionally omitted
    COUNT(oi.order_item_id)     AS line_count,
    SUM(oi.quantity)            AS total_units,
    o.total_price,
    DATEDIFF(CURRENT_DATE, o.order_date) AS days_since_order
FROM orders o
JOIN customer c       ON c.customer_id = o.customer_id
LEFT JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.status IN ('NEW','PICKING','PACKING','SHIPPED')
GROUP BY o.order_id, o.order_date, o.status,
         c.customer_id, c.customer_name, o.total_price;

-- ---------------------------------------------------------------------
-- 3. v_supplier_performance
-- Persona: Procurement Officer
-- Business question: who delivers reliably and in volume? Lifetime
--                    inbound volume + average daily inbound rate.
-- Hides: nothing sensitive at this aggregation level (no per-PO cost).
-- ---------------------------------------------------------------------
CREATE VIEW v_supplier_performance AS
SELECT
    s.supplier_id,
    s.supplier_name,
    COUNT(DISTINCT p.product_id)                 AS skus_supplied,
    COALESCE(SUM(CASE WHEN it.transaction_type = 'INBOUND'
                      THEN it.quantity END), 0)  AS lifetime_inbound_qty,
    COUNT(CASE WHEN it.transaction_type = 'INBOUND'
               THEN it.transaction_id END)       AS inbound_events,
    MIN(it.transaction_date)                     AS first_inbound_at,
    MAX(it.transaction_date)                     AS last_inbound_at
FROM supplier s
LEFT JOIN product p
    ON p.supplier_id = s.supplier_id
LEFT JOIN inventory_transaction it
    ON it.product_id = p.product_id
GROUP BY s.supplier_id, s.supplier_name;

-- ---------------------------------------------------------------------
-- 4. v_warehouse_utilization
-- Persona: Warehouse Lead / Executive
-- Business question: how full is each warehouse and each bin?
-- Hides: nothing — operational visibility is intentionally broad.
-- ---------------------------------------------------------------------
CREATE VIEW v_warehouse_utilization AS
SELECT
    w.warehouse_id,
    w.warehouse_name,
    w.capacity                                  AS warehouse_capacity,
    COALESCE(SUM(i.quantity), 0)                AS units_on_hand,
    ROUND(100.0 * COALESCE(SUM(i.quantity), 0) / w.capacity, 1)
                                                AS utilization_pct,
    COUNT(DISTINCT b.bin_id)                    AS bin_count,
    COUNT(DISTINCT i.product_id)                AS distinct_skus
FROM warehouse w
LEFT JOIN warehouse_bin b ON b.warehouse_id = w.warehouse_id
LEFT JOIN inventory i     ON i.warehouse_id = w.warehouse_id
GROUP BY w.warehouse_id, w.warehouse_name, w.capacity;

-- ---------------------------------------------------------------------
-- 5. v_inventory_aging
-- Persona: Executive / Finance
-- Business question: which inventory hasn't moved (no outbound) in 90+
--                    days? Slow movers tie up working capital.
-- Hides: nothing.
-- ---------------------------------------------------------------------
CREATE VIEW v_inventory_aging AS
SELECT
    i.inventory_id,
    p.product_id,
    p.product_name,
    w.warehouse_id,
    w.warehouse_name,
    i.quantity,
    last_out.last_outbound_at,
    CASE
        WHEN last_out.last_outbound_at IS NULL THEN 9999
        ELSE DATEDIFF(CURRENT_DATE, last_out.last_outbound_at)
    END AS days_since_last_outbound
FROM inventory i
JOIN product   p ON p.product_id = i.product_id
JOIN warehouse w ON w.warehouse_id = i.warehouse_id
LEFT JOIN (
    SELECT product_id, warehouse_id,
           MAX(transaction_date) AS last_outbound_at
    FROM inventory_transaction
    WHERE transaction_type = 'OUTBOUND'
    GROUP BY product_id, warehouse_id
) last_out
    ON last_out.product_id   = i.product_id
   AND last_out.warehouse_id = i.warehouse_id
WHERE i.quantity > 0;

-- ---------------------------------------------------------------------
-- 6. v_customer_order_history
-- Persona: CSR / Marketing
-- Business question: a customer's last 12 months of orders + line totals.
-- Hides: customer email and phone — CSR sees the name and order facts
--        only; full PII requires elevated role.
-- ---------------------------------------------------------------------
CREATE VIEW v_customer_order_history AS
SELECT
    c.customer_id,
    c.customer_name,                -- PII (email, phone) intentionally omitted
    o.order_id,
    o.order_date,
    o.status,
    o.total_price,
    COUNT(oi.order_item_id) AS line_count,
    SUM(oi.quantity)        AS total_units
FROM customer c
JOIN orders o      ON o.customer_id = c.customer_id
LEFT JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.order_date >= DATE_SUB(CURRENT_DATE, INTERVAL 12 MONTH)
GROUP BY c.customer_id, c.customer_name,
         o.order_id, o.order_date, o.status, o.total_price;

-- =====================================================================
-- End of views.sql
-- =====================================================================
