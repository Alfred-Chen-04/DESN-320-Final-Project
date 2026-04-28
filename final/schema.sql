-- =====================================================================
-- EfficientWare Inventory Management System
-- Schema DDL — Final Version (post Checkpoint 2 feedback)
-- Target dialect: MySQL 8 / MariaDB 10+ (portable subset, see notes below)
-- Authors: Alfred Chen, Joyce Chang, Justin Wang, Lauren Choi
-- =====================================================================
-- Changes from Checkpoint 2:
--   * Naming unified to snake_case (was a mix of PascalCase / camelCase / snake_case)
--   * Fixed broken indexes referencing nonexistent columns:
--       - idx_customer_phone now references customer.phone (was PhoneNumber)
--       - idx_category_name now references category.category_name (was Name)
--       - idx_supplier_name now references supplier.supplier_name (was Name)
--       - idx_orderitem_order now references order_items (was OrderItem singular)
--   * Removed Oracle/PostgreSQL-only TABLESPACE clauses (DBA concern, not schema)
--   * Removed PARTITION BY RANGE clause referencing nonexistent column
--     (partitioning strategy moved to a comment for the DBA)
--   * inventory and inventory_transaction now correctly join to warehouse_bin
--   * transfer table now carries product_id and quantity (was missing)
--   * Added created_at / updated_at to every table (audit + agent-friendly sync)
-- =====================================================================
-- Portability note:
--   * AUTO_INCREMENT is MySQL-specific. For PostgreSQL replace with SERIAL
--     (or BIGSERIAL); for Oracle replace with GENERATED ALWAYS AS IDENTITY.
--   * `ON UPDATE CURRENT_TIMESTAMP` is MySQL-specific. PostgreSQL/Oracle
--     require a trigger; add one if porting.
--   * ENGINE=InnoDB / CHARSET=utf8mb4 are MySQL-specific; safely droppable.
-- =====================================================================

-- Drop in reverse-dependency order so the script is idempotent.
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS transfer;
DROP TABLE IF EXISTS inventory_transaction;
DROP TABLE IF EXISTS inventory_policy;
DROP TABLE IF EXISTS inventory;
DROP TABLE IF EXISTS warehouse_bin;
DROP TABLE IF EXISTS warehouse;
DROP TABLE IF EXISTS product;
DROP TABLE IF EXISTS supplier;
DROP TABLE IF EXISTS category;
DROP TABLE IF EXISTS customer;

-- ---------------------------------------------------------------------
-- 1. customer
-- Stores end-customer profiles for the EfficientWare e-commerce site.
-- ---------------------------------------------------------------------
CREATE TABLE customer (
    customer_id     INT             NOT NULL AUTO_INCREMENT,
    customer_name   VARCHAR(100)    NOT NULL,
    phone           VARCHAR(20),
    email           VARCHAR(100)    NOT NULL,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP
                                    ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (customer_id),
    UNIQUE KEY uk_customer_email (email),
    UNIQUE KEY uk_customer_phone (phone)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 2. category
-- Product groupings used for browsing, reporting, and merchandising.
-- ---------------------------------------------------------------------
CREATE TABLE category (
    category_id     INT             NOT NULL AUTO_INCREMENT,
    category_name   VARCHAR(100)    NOT NULL,
    description     TEXT,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP
                                    ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (category_id),
    UNIQUE KEY uk_category_name (category_name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 3. supplier
-- Vendor companies that fulfill purchase orders for SKUs we sell.
-- ---------------------------------------------------------------------
CREATE TABLE supplier (
    supplier_id         INT             NOT NULL AUTO_INCREMENT,
    supplier_name       VARCHAR(100)    NOT NULL,
    contact_name        VARCHAR(100),
    phone               VARCHAR(20),
    email               VARCHAR(100),
    delivery_schedule   VARCHAR(100),
    default_price       DECIMAL(10,2),
    created_at          TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at          TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP
                                        ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (supplier_id),
    INDEX idx_supplier_name (supplier_name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 4. product
-- Catalog of SKUs sold on the platform; references category and supplier.
-- ---------------------------------------------------------------------
CREATE TABLE product (
    product_id      INT             NOT NULL AUTO_INCREMENT,
    product_name    VARCHAR(100)    NOT NULL,
    description     TEXT,
    price           DECIMAL(10,2)   NOT NULL,
    stock_level     INT             NOT NULL DEFAULT 0,
    category_id     INT             NOT NULL,
    supplier_id     INT             NOT NULL,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP
                                    ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (product_id),
    INDEX idx_product_category (category_id),
    INDEX idx_product_supplier (supplier_id),
    CONSTRAINT fk_product_category
        FOREIGN KEY (category_id) REFERENCES category(category_id),
    CONSTRAINT fk_product_supplier
        FOREIGN KEY (supplier_id) REFERENCES supplier(supplier_id),
    CONSTRAINT chk_product_price_nonneg CHECK (price >= 0),
    CONSTRAINT chk_product_stock_nonneg CHECK (stock_level >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 5. warehouse
-- Distribution centers and storage locations operated by EfficientWare.
-- ---------------------------------------------------------------------
CREATE TABLE warehouse (
    warehouse_id    INT             NOT NULL AUTO_INCREMENT,
    warehouse_name  VARCHAR(100)    NOT NULL,
    location        VARCHAR(100)    NOT NULL,
    capacity        INT             NOT NULL,
    configuration   TEXT,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP
                                    ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (warehouse_id),
    UNIQUE KEY uk_warehouse_name (warehouse_name),
    CONSTRAINT chk_warehouse_capacity_pos CHECK (capacity > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 6. warehouse_bin
-- Individual bins/slots within a warehouse for fine-grained put-away.
-- ---------------------------------------------------------------------
CREATE TABLE warehouse_bin (
    bin_id          INT             NOT NULL AUTO_INCREMENT,
    warehouse_id    INT             NOT NULL,
    bin_code        VARCHAR(50)     NOT NULL,
    capacity        INT             NOT NULL,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP
                                    ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (bin_id),
    UNIQUE KEY uk_bin_warehouse_code (warehouse_id, bin_code),
    INDEX idx_bin_warehouse (warehouse_id),
    CONSTRAINT fk_bin_warehouse
        FOREIGN KEY (warehouse_id) REFERENCES warehouse(warehouse_id),
    CONSTRAINT chk_bin_capacity_pos CHECK (capacity > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 7. inventory
-- Current on-hand quantity of a product in a specific warehouse/bin.
-- ---------------------------------------------------------------------
CREATE TABLE inventory (
    inventory_id    INT             NOT NULL AUTO_INCREMENT,
    product_id      INT             NOT NULL,
    warehouse_id    INT             NOT NULL,
    bin_id          INT,
    quantity        INT             NOT NULL DEFAULT 0,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP
                                    ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (inventory_id),
    UNIQUE KEY uk_inventory_product_warehouse_bin (product_id, warehouse_id, bin_id),
    INDEX idx_inventory_warehouse (warehouse_id),
    CONSTRAINT fk_inventory_product
        FOREIGN KEY (product_id) REFERENCES product(product_id),
    CONSTRAINT fk_inventory_warehouse
        FOREIGN KEY (warehouse_id) REFERENCES warehouse(warehouse_id),
    CONSTRAINT fk_inventory_bin
        FOREIGN KEY (bin_id) REFERENCES warehouse_bin(bin_id),
    CONSTRAINT chk_inventory_qty_nonneg CHECK (quantity >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 8. inventory_policy
-- Per-product, per-warehouse replenishment rules (reorder logic).
-- ---------------------------------------------------------------------
CREATE TABLE inventory_policy (
    policy_id           INT     NOT NULL AUTO_INCREMENT,
    product_id          INT     NOT NULL,
    warehouse_id        INT     NOT NULL,
    reorder_level       INT     NOT NULL,
    reorder_quantity    INT     NOT NULL,
    lead_time_days      INT,
    max_stock_level     INT,
    created_at          TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at          TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP
                                    ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (policy_id),
    UNIQUE KEY uk_policy_product_warehouse (product_id, warehouse_id),
    CONSTRAINT fk_policy_product
        FOREIGN KEY (product_id) REFERENCES product(product_id),
    CONSTRAINT fk_policy_warehouse
        FOREIGN KEY (warehouse_id) REFERENCES warehouse(warehouse_id),
    CONSTRAINT chk_policy_reorder_nonneg CHECK (reorder_level >= 0),
    CONSTRAINT chk_policy_reorder_qty_pos CHECK (reorder_quantity > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 9. inventory_transaction
-- Append-only ledger of every stock movement (inbound, outbound, adjust).
-- DBA note: in production, partition by RANGE(transaction_date) yearly.
-- ---------------------------------------------------------------------
CREATE TABLE inventory_transaction (
    transaction_id      INT             NOT NULL AUTO_INCREMENT,
    product_id          INT             NOT NULL,
    warehouse_id        INT             NOT NULL,
    bin_id              INT,
    transaction_type    VARCHAR(20)     NOT NULL,
    quantity            INT             NOT NULL,
    transaction_date    TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    created_at          TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (transaction_id),
    INDEX idx_txn_product (product_id),
    INDEX idx_txn_warehouse (warehouse_id),
    INDEX idx_txn_date (transaction_date),
    CONSTRAINT fk_txn_product
        FOREIGN KEY (product_id) REFERENCES product(product_id),
    CONSTRAINT fk_txn_warehouse
        FOREIGN KEY (warehouse_id) REFERENCES warehouse(warehouse_id),
    CONSTRAINT fk_txn_bin
        FOREIGN KEY (bin_id) REFERENCES warehouse_bin(bin_id),
    CONSTRAINT chk_txn_type
        CHECK (transaction_type IN ('INBOUND','OUTBOUND','ADJUSTMENT')),
    CONSTRAINT chk_txn_qty_pos CHECK (quantity > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 10. transfer
-- Inter-warehouse stock moves (one row per product moved per transfer).
-- ---------------------------------------------------------------------
CREATE TABLE transfer (
    transfer_id         INT             NOT NULL AUTO_INCREMENT,
    product_id          INT             NOT NULL,
    from_warehouse_id   INT             NOT NULL,
    to_warehouse_id     INT             NOT NULL,
    from_bin_id         INT,
    to_bin_id           INT,
    quantity            INT             NOT NULL,
    transfer_date       TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status              VARCHAR(20)     NOT NULL DEFAULT 'PENDING',
    created_at          TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at          TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP
                                        ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (transfer_id),
    INDEX idx_transfer_from (from_warehouse_id),
    INDEX idx_transfer_to (to_warehouse_id),
    INDEX idx_transfer_product (product_id),
    CONSTRAINT fk_transfer_product
        FOREIGN KEY (product_id) REFERENCES product(product_id),
    CONSTRAINT fk_transfer_from_wh
        FOREIGN KEY (from_warehouse_id) REFERENCES warehouse(warehouse_id),
    CONSTRAINT fk_transfer_to_wh
        FOREIGN KEY (to_warehouse_id) REFERENCES warehouse(warehouse_id),
    CONSTRAINT fk_transfer_from_bin
        FOREIGN KEY (from_bin_id) REFERENCES warehouse_bin(bin_id),
    CONSTRAINT fk_transfer_to_bin
        FOREIGN KEY (to_bin_id) REFERENCES warehouse_bin(bin_id),
    CONSTRAINT chk_transfer_status
        CHECK (status IN ('PENDING','IN_TRANSIT','COMPLETED','CANCELLED')),
    CONSTRAINT chk_transfer_qty_pos CHECK (quantity > 0),
    CONSTRAINT chk_transfer_diff_wh CHECK (from_warehouse_id <> to_warehouse_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 11. orders
-- Customer-facing sales orders (one row per order header).
-- ---------------------------------------------------------------------
CREATE TABLE orders (
    order_id        INT             NOT NULL AUTO_INCREMENT,
    customer_id     INT             NOT NULL,
    order_date      DATE            NOT NULL,
    status          VARCHAR(50)     NOT NULL DEFAULT 'NEW',
    total_price     DECIMAL(10,2)   NOT NULL DEFAULT 0,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP
                                    ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (order_id),
    INDEX idx_orders_customer (customer_id),
    INDEX idx_orders_date (order_date),
    INDEX idx_orders_status (status),
    CONSTRAINT fk_orders_customer
        FOREIGN KEY (customer_id) REFERENCES customer(customer_id),
    CONSTRAINT chk_orders_status
        CHECK (status IN ('NEW','PICKING','PACKING','SHIPPED','DELIVERED','CANCELLED','RETURNED')),
    CONSTRAINT chk_orders_total_nonneg CHECK (total_price >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------------
-- 12. order_items
-- Line items belonging to an order; UnitPrice frozen at purchase time.
-- ---------------------------------------------------------------------
CREATE TABLE order_items (
    order_item_id   INT             NOT NULL AUTO_INCREMENT,
    order_id        INT             NOT NULL,
    product_id      INT             NOT NULL,
    quantity        INT             NOT NULL,
    unit_price      DECIMAL(10,2)   NOT NULL,
    created_at      TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (order_item_id),
    INDEX idx_orderitem_order (order_id),
    INDEX idx_orderitem_product (product_id),
    CONSTRAINT fk_orderitem_order
        FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE,
    CONSTRAINT fk_orderitem_product
        FOREIGN KEY (product_id) REFERENCES product(product_id),
    CONSTRAINT chk_orderitem_qty_pos CHECK (quantity > 0),
    CONSTRAINT chk_orderitem_price_nonneg CHECK (unit_price >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- =====================================================================
-- End of schema.sql
-- =====================================================================
