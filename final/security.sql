-- =====================================================================
-- EfficientWare Security & Role Segmentation
-- Purpose: enforce least-privilege access matching the four real job
--          functions on the EfficientWare team. Combined with the views
--          in views.sql, base tables stay locked while users still get
--          everything they need to do their jobs.
-- Run order: schema.sql -> seed.sql -> views.sql -> security.sql
-- Target dialect: MySQL 8 / MariaDB. Postgres syntax is similar; Oracle
--                 uses CREATE ROLE + GRANT but no separate user objects
--                 by default. Adjust at port time.
-- =====================================================================
-- Role design rationale (instructor's question: "how will you ensure
-- security and segmentation across job functions?"):
--
--   warehouse_staff      — physical operators on the floor
--   inventory_manager    — replenishment + transfer planning
--   sales_csr            — customer-facing rep, order status & history
--   executive_readonly   — finance / leadership reporting
--
-- Principle: CSR and Executives talk to the database ONLY through views.
-- This protects PII (customer email/phone) and commercial data
-- (supplier pricing) from over-privileged access.
-- =====================================================================

-- Clean slate (idempotent re-runs).
DROP ROLE IF EXISTS 'warehouse_staff';
DROP ROLE IF EXISTS 'inventory_manager';
DROP ROLE IF EXISTS 'sales_csr';
DROP ROLE IF EXISTS 'executive_readonly';

CREATE ROLE 'warehouse_staff';
CREATE ROLE 'inventory_manager';
CREATE ROLE 'sales_csr';
CREATE ROLE 'executive_readonly';

-- ---------------------------------------------------------------------
-- warehouse_staff: floor operators (receivers, pickers, packers)
-- Reads:  inventory, warehouse_bin, product (lookups), inventory_transaction
-- Writes: inventory_transaction (logging movements), transfer
-- Denied: customer, orders (no PII), supplier (no commercial), security tables
-- ---------------------------------------------------------------------
GRANT SELECT ON inventory             TO 'warehouse_staff';
GRANT SELECT ON warehouse_bin         TO 'warehouse_staff';
GRANT SELECT ON warehouse             TO 'warehouse_staff';
GRANT SELECT ON product               TO 'warehouse_staff';
GRANT SELECT ON category              TO 'warehouse_staff';
GRANT SELECT, INSERT ON inventory_transaction TO 'warehouse_staff';
GRANT SELECT, INSERT, UPDATE ON transfer       TO 'warehouse_staff';
-- Operational views the floor needs:
GRANT SELECT ON v_warehouse_utilization TO 'warehouse_staff';

-- ---------------------------------------------------------------------
-- inventory_manager: superset of warehouse + replenishment authority
-- Reads:  everything operational, all views
-- Writes: inventory_policy (set reorder rules), inventory (manual adjust),
--         transfer
-- Denied: customer PII columns (mitigated by view-only access pattern
--         enforced in the application), payroll/finance tables (none yet)
-- ---------------------------------------------------------------------
GRANT SELECT ON inventory             TO 'inventory_manager';
GRANT SELECT ON warehouse_bin         TO 'inventory_manager';
GRANT SELECT ON warehouse             TO 'inventory_manager';
GRANT SELECT ON product               TO 'inventory_manager';
GRANT SELECT ON category              TO 'inventory_manager';
GRANT SELECT ON supplier              TO 'inventory_manager';
GRANT SELECT, INSERT ON inventory_transaction TO 'inventory_manager';
GRANT SELECT, INSERT, UPDATE, DELETE ON inventory_policy TO 'inventory_manager';
GRANT SELECT, INSERT, UPDATE ON transfer       TO 'inventory_manager';
GRANT UPDATE (quantity) ON inventory  TO 'inventory_manager';
-- All views:
GRANT SELECT ON v_low_stock_alert         TO 'inventory_manager';
GRANT SELECT ON v_warehouse_utilization   TO 'inventory_manager';
GRANT SELECT ON v_supplier_performance    TO 'inventory_manager';
GRANT SELECT ON v_inventory_aging         TO 'inventory_manager';
GRANT SELECT ON v_order_fulfillment_status TO 'inventory_manager';

-- ---------------------------------------------------------------------
-- sales_csr: customer service reps — *view-only* access pattern
-- Reads:  ONLY the two CSR-facing views (which mask PII columns)
-- Denied: customer base table (PII), supplier (commercial),
--         inventory_transaction (operational noise), inventory_policy
-- ---------------------------------------------------------------------
GRANT SELECT ON v_order_fulfillment_status TO 'sales_csr';
GRANT SELECT ON v_customer_order_history   TO 'sales_csr';
GRANT SELECT ON product                    TO 'sales_csr';   -- catalog browsing
GRANT SELECT ON category                   TO 'sales_csr';
-- NOTE: deliberately no GRANT on customer / orders / order_items / supplier.
-- The view layer is the only path. Demo: a SELECT on customer should fail.

-- ---------------------------------------------------------------------
-- executive_readonly: finance / leadership dashboards
-- Reads:  all views ONLY (no base-table access at all)
-- Writes: none
-- Rationale: protect against accidental or malicious changes from
--            high-privilege accounts; force everything through the
--            curated semantic layer.
-- ---------------------------------------------------------------------
GRANT SELECT ON v_low_stock_alert          TO 'executive_readonly';
GRANT SELECT ON v_order_fulfillment_status TO 'executive_readonly';
GRANT SELECT ON v_supplier_performance     TO 'executive_readonly';
GRANT SELECT ON v_warehouse_utilization    TO 'executive_readonly';
GRANT SELECT ON v_inventory_aging          TO 'executive_readonly';
GRANT SELECT ON v_customer_order_history   TO 'executive_readonly';

-- ---------------------------------------------------------------------
-- Example users (one per role) for the live demo
-- ---------------------------------------------------------------------
DROP USER IF EXISTS 'wh_demo'@'%';
DROP USER IF EXISTS 'im_demo'@'%';
DROP USER IF EXISTS 'csr_demo'@'%';
DROP USER IF EXISTS 'exec_demo'@'%';

CREATE USER 'wh_demo'@'%'   IDENTIFIED BY 'demo_pw_change_me';
CREATE USER 'im_demo'@'%'   IDENTIFIED BY 'demo_pw_change_me';
CREATE USER 'csr_demo'@'%'  IDENTIFIED BY 'demo_pw_change_me';
CREATE USER 'exec_demo'@'%' IDENTIFIED BY 'demo_pw_change_me';

GRANT 'warehouse_staff'    TO 'wh_demo'@'%';
GRANT 'inventory_manager'  TO 'im_demo'@'%';
GRANT 'sales_csr'          TO 'csr_demo'@'%';
GRANT 'executive_readonly' TO 'exec_demo'@'%';

-- MySQL 8 requires explicit default-role activation, otherwise the
-- granted role is dormant until SET ROLE is called.
SET DEFAULT ROLE 'warehouse_staff'    TO 'wh_demo'@'%';
SET DEFAULT ROLE 'inventory_manager'  TO 'im_demo'@'%';
SET DEFAULT ROLE 'sales_csr'          TO 'csr_demo'@'%';
SET DEFAULT ROLE 'executive_readonly' TO 'exec_demo'@'%';

FLUSH PRIVILEGES;

-- =====================================================================
-- LIVE DEMO SCRIPT (run during the presentation, slide ~17)
-- =====================================================================
-- A) Show CSR can see status but NOT PII tables
--    Connect as csr_demo and run:
--       SELECT * FROM v_order_fulfillment_status LIMIT 5;   -- works
--       SELECT * FROM customer LIMIT 1;                     -- DENIED
--       SELECT * FROM supplier LIMIT 1;                     -- DENIED
--
-- B) Show executive_readonly cannot write
--    Connect as exec_demo and run:
--       SELECT * FROM v_inventory_aging LIMIT 5;            -- works
--       UPDATE inventory SET quantity = 0 WHERE inventory_id = 1; -- DENIED
--
-- C) Show warehouse_staff can log a transaction but cannot see customers
--    Connect as wh_demo and run:
--       INSERT INTO inventory_transaction
--         (product_id, warehouse_id, bin_id, transaction_type, quantity)
--       VALUES (1, 1, 1, 'OUTBOUND', 1);                    -- works
--       SELECT * FROM customer;                             -- DENIED
--
-- D) Show inventory_manager can change reorder policy
--    Connect as im_demo and run:
--       UPDATE inventory_policy SET reorder_level = 25
--         WHERE product_id = 1 AND warehouse_id = 1;        -- works
--       INSERT INTO orders(customer_id, order_date, status, total_price)
--         VALUES (1, CURRENT_DATE, 'NEW', 0);               -- DENIED
-- =====================================================================
