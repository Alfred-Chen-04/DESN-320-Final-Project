# Business Purpose Narrative — Why each table exists

The instructor's Checkpoint 2 feedback asked us to "think of the business
purpose applied to the technology" and to "educate the audience on why
these elements are needed." This document gives one paragraph per table,
following the template:

> *the business problem it solves · the business decision it enables ·
> what would break if it did not exist*

These twelve paragraphs map 1:1 to slides 8–11 in the deck.

---

## 1. `customer`

**Problem solved.** EfficientWare's e-commerce platform needs a single
authoritative record of who has ever placed an order, so that orders,
returns, and marketing all attach to the same identity. **Decision
enabled.** Loyalty-tier promotion, fraud screening, repeat-rate
analysis. **Without it.** Orders would float without an owner; we
could not honour returns, send shipping notifications, or compute
customer lifetime value.

## 2. `category`

**Problem solved.** A flat product list with thousands of SKUs is
unbrowsable; categories give the catalog a navigable taxonomy and
reporting groupings. **Decision enabled.** Merchandising decisions
("we are over-indexed on Audio"), category-level promotions,
search-result faceting. **Without it.** Reporting would have to text-match
on product names, which is brittle and culturally biased.

## 3. `supplier`

**Problem solved.** Every SKU needs a sourcing record so procurement
can place purchase orders and finance can pay invoices. Supplier
performance also drives the make-vs-replace conversation. **Decision
enabled.** Vendor consolidation, dual-sourcing critical SKUs, lead-time
budgeting. **Without it.** We could not raise a PO; replenishment becomes
a manual, error-prone task.

## 4. `product`

**Problem solved.** The SKU master is the spine of every other process —
listing, pricing, picking, returning, accounting. **Decision enabled.**
Pricing changes, deletions/EOL, range expansion. **Without it.** Every
other table loses its anchor; the database collapses to disconnected
fragments.

## 5. `warehouse`

**Problem solved.** EfficientWare runs multiple distribution centers;
the system must know which physical building holds which stock so the
right unit ships from the closest hub. **Decision enabled.** Regional
stocking, capacity planning, lease-vs-build tradeoffs. **Without it.**
Inventory becomes a single bucket; we lose the ability to optimise
shipping cost or absorb a single-site outage.

## 6. `warehouse_bin`

**Problem solved.** A 10 000-unit warehouse is unpickable without
fine-grained location codes. Bins let pickers find a SKU in seconds and
let put-away balance load across aisles. **Decision enabled.** Slotting
optimisation, cycle-counts, ergonomic floor design. **Without it.**
Pick times and error rates climb; receiving becomes a free-for-all.

## 7. `inventory`

**Problem solved.** This is the truth of "how much do we have, and
where." Every customer-facing promise (in stock, ships tomorrow)
ultimately reads this table. **Decision enabled.** Order acceptance,
backorder routing, transfer planning. **Without it.** We oversell,
underdeliver, and lose customers.

## 8. `inventory_policy`

**Problem solved.** Reorder behaviour must be expressible per (product,
warehouse) pair, not as a global rule — coastal demand differs from the
interior. **Decision enabled.** Automated reordering, capital allocation,
service-level commitments. **Without it.** Either we run out (lost sales)
or we overstock (working capital tied up).

## 9. `inventory_transaction`

**Problem solved.** An append-only ledger of every stock movement makes
the on-hand quantity *auditable*. Mistakes become explainable; insurance
claims and tax reporting have a reliable source. **Decision enabled.**
Shrinkage analysis, fraud detection, throughput KPIs. **Without it.**
Stock counts mysteriously drift, and there is nothing to reconcile against.

## 10. `transfer`

**Problem solved.** When demand spikes in Reno but stock is in
Cleveland, we need a structured way to move units, with a paper trail
for both ends. **Decision enabled.** Network rebalancing, expedited
fulfillment, intra-company logistics costing. **Without it.** Transfers
happen "in WhatsApp"; nobody knows what is in transit and double-shipping
becomes routine.

## 11. `orders`

**Problem solved.** The customer's commitment is captured at this header
level: who, when, status, money owed. Every downstream system (warehouse,
finance, support) joins from here. **Decision enabled.** Revenue
recognition, fulfillment routing, return-window enforcement. **Without it.**
There is no business — orders are the output of the platform.

## 12. `order_items`

**Problem solved.** A single order contains many line items at distinct
prices; line-level data drives picking, taxation, and product-level
analytics. **Decision enabled.** Bundle pricing, partial-shipment logic,
SKU-level profitability. **Without it.** Returns become impossible to
process line-by-line, and product-level reporting is wrong.

---

## How this connects to the rest of the design

* The 12 tables above carry the **operational truth.**
* The 6 views in `views.sql` carry the **business questions** users
  actually ask, in stable shapes that hide schema churn from consumers.
* The 4 roles in `security.sql` carry the **trust boundaries** between
  job functions.
* The narratives in `data_story.md`, `future_evolution.md`, and
  `agentic_ai.md` show how all three layers come together for a real
  user, today and tomorrow.
