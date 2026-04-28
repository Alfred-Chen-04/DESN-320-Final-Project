-- =====================================================================
-- EfficientWare — Sample Queries
-- 15 queries covering all six functional areas in the project brief
-- (Product, Inventory, Order, Supplier, Warehouse, Reporting), tagged
-- with the persona who would actually run each one.
-- Run order: schema.sql -> seed.sql -> views.sql -> sample_queries.sql
-- =====================================================================

-- ---------------------------------------------------------------------
-- Q1.  PRODUCT — full catalog with category and supplier names
-- Persona: Inventory Manager
-- Business question: give me the SKU master with human-readable joins.
-- ---------------------------------------------------------------------
SELECT  p.product_id,
        p.product_name,
        c.category_name,
        s.supplier_name,
        p.price,
        p.stock_level
FROM    product   p
JOIN    category  c ON c.category_id  = p.category_id
JOIN    supplier  s ON s.supplier_id  = p.supplier_id
ORDER BY c.category_name, p.product_name;

-- ---------------------------------------------------------------------
-- Q2.  PRODUCT — top 5 most-stocked SKUs (rolled up across warehouses)
-- Persona: Inventory Manager
-- ---------------------------------------------------------------------
SELECT  p.product_id,
        p.product_name,
        SUM(i.quantity) AS total_on_hand
FROM    product   p
JOIN    inventory i ON i.product_id = p.product_id
GROUP BY p.product_id, p.product_name
ORDER BY total_on_hand DESC
LIMIT 5;

-- ---------------------------------------------------------------------
-- Q3.  INVENTORY — products at or below reorder level (uses view)
-- Persona: Inventory Manager / Auto-Reorder Agent
-- ---------------------------------------------------------------------
SELECT * FROM v_low_stock_alert
ORDER BY shortfall DESC;

-- ---------------------------------------------------------------------
-- Q4.  INVENTORY — last 30 days of stock movements for one product
-- Persona: Warehouse Operator
-- ---------------------------------------------------------------------
SELECT  it.transaction_id,
        it.transaction_type,
        it.quantity,
        w.warehouse_name,
        it.transaction_date
FROM    inventory_transaction it
JOIN    warehouse w ON w.warehouse_id = it.warehouse_id
WHERE   it.product_id = 1
  AND   it.transaction_date >= DATE_SUB(CURRENT_DATE, INTERVAL 30 DAY)
ORDER BY it.transaction_date DESC;

-- ---------------------------------------------------------------------
-- Q5.  INVENTORY — slow-moving SKUs (90+ days no outbound, uses view)
-- Persona: Executive / Finance
-- ---------------------------------------------------------------------
SELECT * FROM v_inventory_aging
WHERE  days_since_last_outbound >= 90
ORDER BY days_since_last_outbound DESC;

-- ---------------------------------------------------------------------
-- Q6.  ORDER — open orders pipeline (uses view, hides PII)
-- Persona: CSR / Ops
-- ---------------------------------------------------------------------
SELECT * FROM v_order_fulfillment_status
ORDER BY days_since_order DESC;

-- ---------------------------------------------------------------------
-- Q7.  ORDER — daily order count and revenue, last 30 days
-- Persona: Executive / Finance
-- ---------------------------------------------------------------------
SELECT  o.order_date,
        COUNT(*)               AS order_count,
        SUM(o.total_price)     AS daily_revenue
FROM    orders o
WHERE   o.order_date >= DATE_SUB(CURRENT_DATE, INTERVAL 30 DAY)
GROUP BY o.order_date
ORDER BY o.order_date;

-- ---------------------------------------------------------------------
-- Q8.  ORDER — best-selling products by units, last 90 days
-- Persona: Executive / Marketing
-- ---------------------------------------------------------------------
SELECT  p.product_id,
        p.product_name,
        SUM(oi.quantity)              AS units_sold,
        SUM(oi.quantity * oi.unit_price) AS revenue
FROM    order_items oi
JOIN    orders o  ON o.order_id   = oi.order_id
JOIN    product p ON p.product_id = oi.product_id
WHERE   o.order_date >= DATE_SUB(CURRENT_DATE, INTERVAL 90 DAY)
GROUP BY p.product_id, p.product_name
ORDER BY units_sold DESC
LIMIT 10;

-- ---------------------------------------------------------------------
-- Q9.  SUPPLIER — supplier scorecard (uses view)
-- Persona: Procurement Officer
-- ---------------------------------------------------------------------
SELECT * FROM v_supplier_performance
ORDER BY lifetime_inbound_qty DESC;

-- ---------------------------------------------------------------------
-- Q10. SUPPLIER — products without any inbound activity in 60 days
-- Persona: Procurement Officer (catches stalled suppliers)
-- ---------------------------------------------------------------------
SELECT  s.supplier_name,
        p.product_id,
        p.product_name,
        MAX(it.transaction_date) AS last_inbound_at
FROM    supplier s
JOIN    product  p  ON p.supplier_id = s.supplier_id
LEFT JOIN inventory_transaction it
    ON it.product_id       = p.product_id
   AND it.transaction_type = 'INBOUND'
GROUP BY s.supplier_name, p.product_id, p.product_name
HAVING  MAX(it.transaction_date) IS NULL
   OR   MAX(it.transaction_date) < DATE_SUB(CURRENT_DATE, INTERVAL 60 DAY);

-- ---------------------------------------------------------------------
-- Q11. WAREHOUSE — utilization snapshot (uses view)
-- Persona: Warehouse Lead / Executive
-- ---------------------------------------------------------------------
SELECT * FROM v_warehouse_utilization
ORDER BY utilization_pct DESC;

-- ---------------------------------------------------------------------
-- Q12. WAREHOUSE — bins approaching capacity (>= 80% based on SKU sum)
-- Persona: Warehouse Lead
-- ---------------------------------------------------------------------
SELECT  w.warehouse_name,
        b.bin_code,
        b.capacity                                AS bin_capacity,
        COALESCE(SUM(i.quantity), 0)              AS units_in_bin,
        ROUND(100.0 * COALESCE(SUM(i.quantity),0) / b.capacity, 1) AS pct_full
FROM    warehouse_bin b
JOIN    warehouse     w ON w.warehouse_id = b.warehouse_id
LEFT JOIN inventory   i ON i.bin_id       = b.bin_id
GROUP BY w.warehouse_name, b.bin_code, b.capacity
HAVING  pct_full >= 80
ORDER BY pct_full DESC;

-- ---------------------------------------------------------------------
-- Q13. WAREHOUSE — pending and in-transit transfers
-- Persona: Inventory Manager
-- ---------------------------------------------------------------------
SELECT  t.transfer_id,
        p.product_name,
        wf.warehouse_name AS from_warehouse,
        wt.warehouse_name AS to_warehouse,
        t.quantity,
        t.status,
        t.transfer_date
FROM    transfer t
JOIN    product   p  ON p.product_id        = t.product_id
JOIN    warehouse wf ON wf.warehouse_id     = t.from_warehouse_id
JOIN    warehouse wt ON wt.warehouse_id     = t.to_warehouse_id
WHERE   t.status IN ('PENDING','IN_TRANSIT')
ORDER BY t.transfer_date;

-- ---------------------------------------------------------------------
-- Q14. REPORTING — top customers by 12-month revenue
-- Persona: Executive / Marketing
-- ---------------------------------------------------------------------
SELECT  c.customer_id,
        c.customer_name,
        COUNT(o.order_id)            AS orders_placed,
        SUM(o.total_price)           AS lifetime_value
FROM    customer c
JOIN    orders   o ON o.customer_id = c.customer_id
WHERE   o.order_date >= DATE_SUB(CURRENT_DATE, INTERVAL 12 MONTH)
GROUP BY c.customer_id, c.customer_name
ORDER BY lifetime_value DESC
LIMIT 10;

-- ---------------------------------------------------------------------
-- Q15. REPORTING — category mix of revenue (Pareto chart input)
-- Persona: Executive / Merchandising
-- ---------------------------------------------------------------------
SELECT  cat.category_name,
        SUM(oi.quantity * oi.unit_price)                          AS category_revenue,
        ROUND(100.0 * SUM(oi.quantity * oi.unit_price)
              / SUM(SUM(oi.quantity * oi.unit_price)) OVER (), 1) AS pct_of_total
FROM    order_items oi
JOIN    product  p   ON p.product_id  = oi.product_id
JOIN    category cat ON cat.category_id = p.category_id
JOIN    orders   o   ON o.order_id    = oi.order_id
WHERE   o.order_date >= DATE_SUB(CURRENT_DATE, INTERVAL 12 MONTH)
GROUP BY cat.category_name
ORDER BY category_revenue DESC;

-- =====================================================================
-- End of sample_queries.sql
-- =====================================================================
