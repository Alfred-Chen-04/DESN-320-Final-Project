-- =====================================================================
-- EfficientWare seed data
-- Purpose: populate every table with enough realistic rows that all six
--          views in views.sql return non-empty, plausible results.
-- Run order: schema.sql -> seed.sql -> views.sql -> security.sql
-- =====================================================================

-- Idempotent: clear existing rows first (children before parents).
DELETE FROM order_items;
DELETE FROM orders;
DELETE FROM transfer;
DELETE FROM inventory_transaction;
DELETE FROM inventory_policy;
DELETE FROM inventory;
DELETE FROM warehouse_bin;
DELETE FROM warehouse;
DELETE FROM product;
DELETE FROM supplier;
DELETE FROM category;
DELETE FROM customer;

-- ---------------------------------------------------------------------
-- customer (5 rows)
-- ---------------------------------------------------------------------
INSERT INTO customer (customer_id, customer_name, phone, email) VALUES
    (1, 'Alfred Chen',     '216-555-1001', 'alfred@example.com'),
    (2, 'Joyce Chang',     '216-555-1002', 'joyce@example.com'),
    (3, 'Justin Wang',     '216-555-1003', 'justin@example.com'),
    (4, 'Lauren Choi',     '216-555-1004', 'lauren@example.com'),
    (5, 'Riverside Co.',   '216-555-1005', 'orders@riversideco.com');

-- ---------------------------------------------------------------------
-- category (4 rows)
-- ---------------------------------------------------------------------
INSERT INTO category (category_id, category_name, description) VALUES
    (1, 'Audio',        'Headphones, earbuds, speakers'),
    (2, 'Wearables',    'Smartwatches, fitness trackers'),
    (3, 'Charging',     'Cables, adapters, power banks'),
    (4, 'Computing',    'Mice, keyboards, USB hubs');

-- ---------------------------------------------------------------------
-- supplier (3 rows)
-- ---------------------------------------------------------------------
INSERT INTO supplier (supplier_id, supplier_name, contact_name, phone, email, delivery_schedule, default_price) VALUES
    (1, 'Shenzhen Audio Co.',   'Wei Liu',     '+86-755-0001', 'wei@szaudio.cn',   'Weekly Mon',   12.50),
    (2, 'BayArea Wearables',    'Maria Lopez', '650-555-0002', 'maria@baw.com',    'Bi-weekly Wed', 45.00),
    (3, 'PowerPro Industries',  'Sam Patel',   '408-555-0003', 'sam@powerpro.com', 'Weekly Fri',    8.75);

-- ---------------------------------------------------------------------
-- product (8 rows)
-- ---------------------------------------------------------------------
INSERT INTO product (product_id, product_name, description, price, stock_level, category_id, supplier_id) VALUES
    (1, 'EW-Buds Pro',          'Wireless ANC earbuds',          129.99, 50, 1, 1),
    (2, 'EW-Boom Speaker',      'Portable BT speaker',            79.99, 30, 1, 1),
    (3, 'EW-Watch S2',          'Fitness smartwatch',            199.99, 20, 2, 2),
    (4, 'EW-Band Lite',         'Slim activity tracker',          59.99, 40, 2, 2),
    (5, 'EW-Cable USB-C 2m',    'Braided USB-C cable',            14.99,150, 3, 3),
    (6, 'EW-PowerBank 20K',     '20 000 mAh power bank',          49.99, 25, 3, 3),
    (7, 'EW-Hub 7-in-1',        'USB-C docking hub',              69.99, 35, 4, 3),
    (8, 'EW-Mouse Silent',      'Wireless silent mouse',          29.99, 60, 4, 1);

-- ---------------------------------------------------------------------
-- warehouse (2 rows)
-- ---------------------------------------------------------------------
INSERT INTO warehouse (warehouse_id, warehouse_name, location, capacity, configuration) VALUES
    (1, 'Cleveland DC',     'Cleveland, OH',   10000, 'Multi-zone w/ cold storage'),
    (2, 'Reno West DC',     'Reno, NV',         8000, 'High-velocity pick zones');

-- ---------------------------------------------------------------------
-- warehouse_bin (6 rows; 3 per warehouse)
-- ---------------------------------------------------------------------
INSERT INTO warehouse_bin (bin_id, warehouse_id, bin_code, capacity) VALUES
    (1, 1, 'CLE-A1', 500),
    (2, 1, 'CLE-A2', 500),
    (3, 1, 'CLE-B1', 800),
    (4, 2, 'RNO-A1', 400),
    (5, 2, 'RNO-A2', 400),
    (6, 2, 'RNO-B1', 700);

-- ---------------------------------------------------------------------
-- inventory (covers most product/warehouse combos; some intentionally low)
-- ---------------------------------------------------------------------
INSERT INTO inventory (inventory_id, product_id, warehouse_id, bin_id, quantity) VALUES
    -- Cleveland
    ( 1, 1, 1, 1,  30),  -- buds: healthy
    ( 2, 2, 1, 1,   8),  -- speaker: LOW
    ( 3, 3, 1, 2,  15),  -- watch
    ( 4, 4, 1, 2,  25),
    ( 5, 5, 1, 3, 100),
    ( 6, 6, 1, 3,   3),  -- powerbank: VERY LOW
    ( 7, 7, 1, 3,  20),
    ( 8, 8, 1, 1,  40),
    -- Reno
    ( 9, 1, 2, 4,  20),
    (10, 2, 2, 4,  22),
    (11, 3, 2, 5,   5),  -- watch Reno: LOW
    (12, 5, 2, 6,  50),
    (13, 6, 2, 6,  22),
    (14, 8, 2, 4,  20);

-- ---------------------------------------------------------------------
-- inventory_policy (every product/warehouse combo with stock has a policy)
-- ---------------------------------------------------------------------
INSERT INTO inventory_policy (policy_id, product_id, warehouse_id, reorder_level, reorder_quantity, lead_time_days, max_stock_level) VALUES
    ( 1, 1, 1, 15,  40, 14, 100),
    ( 2, 2, 1, 10,  30, 14,  60),
    ( 3, 3, 1, 10,  20, 21,  40),
    ( 4, 4, 1, 15,  30, 21,  60),
    ( 5, 5, 1, 50, 200,  7, 300),
    ( 6, 6, 1, 10,  30, 10,  60),
    ( 7, 7, 1, 10,  25, 10,  50),
    ( 8, 8, 1, 20,  40, 10,  80),
    ( 9, 1, 2, 12,  30, 14,  80),
    (10, 2, 2, 10,  25, 14,  50),
    (11, 3, 2, 10,  20, 21,  40),
    (12, 5, 2, 30, 100,  7, 200),
    (13, 6, 2, 10,  30, 10,  60),
    (14, 8, 2, 15,  30, 10,  60);

-- ---------------------------------------------------------------------
-- inventory_transaction (mix of inbound, outbound, adjustment, across dates)
-- ---------------------------------------------------------------------
INSERT INTO inventory_transaction (transaction_id, product_id, warehouse_id, bin_id, transaction_type, quantity, transaction_date) VALUES
    ( 1, 1, 1, 1, 'INBOUND',    50, '2026-01-05 09:00:00'),
    ( 2, 1, 1, 1, 'OUTBOUND',   20, '2026-01-15 14:30:00'),
    ( 3, 2, 1, 1, 'INBOUND',    30, '2026-01-10 10:00:00'),
    ( 4, 2, 1, 1, 'OUTBOUND',   22, '2026-02-20 11:00:00'),
    ( 5, 3, 1, 2, 'INBOUND',    25, '2026-02-01 08:00:00'),
    ( 6, 3, 1, 2, 'OUTBOUND',   10, '2026-03-01 16:00:00'),
    ( 7, 5, 1, 3, 'INBOUND',   200, '2026-01-08 09:00:00'),
    ( 8, 5, 1, 3, 'OUTBOUND',  100, '2026-04-10 13:00:00'),
    ( 9, 6, 1, 3, 'INBOUND',    50, '2026-01-12 09:00:00'),
    (10, 6, 1, 3, 'OUTBOUND',   47, '2026-04-20 17:00:00'),
    (11, 1, 2, 4, 'INBOUND',    30, '2026-01-09 09:00:00'),
    (12, 1, 2, 4, 'OUTBOUND',   10, '2026-04-15 10:00:00'),
    (13, 3, 2, 5, 'INBOUND',    20, '2026-02-03 10:00:00'),
    (14, 3, 2, 5, 'OUTBOUND',   15, '2026-04-22 09:00:00'),
    (15, 5, 2, 6, 'INBOUND',   100, '2026-01-15 09:00:00'),
    (16, 5, 2, 6, 'OUTBOUND',   50, '2026-04-25 14:00:00'),
    (17, 7, 1, 3, 'INBOUND',    25, '2026-01-20 09:00:00'),
    (18, 7, 1, 3, 'ADJUSTMENT', 5, '2026-04-01 09:00:00');  -- inventory count correction

-- ---------------------------------------------------------------------
-- transfer (a few inter-warehouse moves)
-- ---------------------------------------------------------------------
INSERT INTO transfer (transfer_id, product_id, from_warehouse_id, to_warehouse_id, from_bin_id, to_bin_id, quantity, transfer_date, status) VALUES
    (1, 5, 1, 2, 3, 6, 50, '2026-03-10 09:00:00', 'COMPLETED'),
    (2, 8, 2, 1, 4, 1, 20, '2026-04-05 11:00:00', 'COMPLETED'),
    (3, 2, 2, 1, 4, 1, 15, '2026-04-25 10:00:00', 'IN_TRANSIT');

-- ---------------------------------------------------------------------
-- orders + order_items (mix of statuses to feed v_order_fulfillment_status)
-- ---------------------------------------------------------------------
INSERT INTO orders (order_id, customer_id, order_date, status, total_price) VALUES
    (1, 1, '2026-04-20', 'DELIVERED', 144.98),
    (2, 2, '2026-04-22', 'SHIPPED',   229.97),
    (3, 3, '2026-04-24', 'PACKING',    79.99),
    (4, 4, '2026-04-25', 'PICKING',    49.99),
    (5, 1, '2026-04-26', 'NEW',       199.99),
    (6, 5, '2026-03-15', 'DELIVERED', 589.82);

INSERT INTO order_items (order_item_id, order_id, product_id, quantity, unit_price) VALUES
    -- order 1
    ( 1, 1, 1, 1, 129.99),
    ( 2, 1, 5, 1,  14.99),
    -- order 2
    ( 3, 2, 3, 1, 199.99),
    ( 4, 2, 5, 2,  14.99),
    -- order 3
    ( 5, 3, 2, 1,  79.99),
    -- order 4
    ( 6, 4, 6, 1,  49.99),
    -- order 5
    ( 7, 5, 3, 1, 199.99),
    -- order 6 (bulk)
    ( 8, 6, 5, 10, 14.99),
    ( 9, 6, 7, 5,  69.99),
    (10, 6, 8, 3,  29.99);

-- ---------------------------------------------------------------------
-- Note on stock_level vs inventory.quantity:
-- product.stock_level is a denormalized cache; inventory.quantity is the
-- authoritative per-warehouse breakdown. In production, a trigger or
-- nightly job reconciles the two. For seed data we keep both consistent.
-- ---------------------------------------------------------------------

-- =====================================================================
-- End of seed.sql
-- =====================================================================
