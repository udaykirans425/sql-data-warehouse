# Warehouse data catalog

## Source to Silver

All six Bronze tables store source values as text. Silver uses integer amounts and ISO dates. Each refresh processes the entire teaching snapshot.

| CSV | Table name in Bronze and Silver | Rule |
|---|---|---|
| cust_info.csv | crm_cust_info | Keep the latest creation date per valid customer ID. Four rows lack IDs and six older rows are superseded. Reject a tie at the newest date. |
| prd_info.csv | crm_prd_info | Split the five-character category prefix and the product number. Two missing costs default to zero. Derive end dates from successive starts. |
| sales_details.csv | crm_sales_details | Preserve all order lines. Parse eight-digit dates. Invalid order dates remain null. Reject invalid shipping and due dates. |
| CUST_AZ12.csv | erp_cust_az12 | Remove the NAS prefix, normalize gender and suppress future birthdates relative to the server date. |
| LOC_A101.csv | erp_loc_a101 | Remove hyphens from IDs. Normalize US, USA and DE and set empty countries to n/a. |
| PX_CAT_G1V2.csv | erp_px_cat_g1v2 | Trim labels. Enforce unique category IDs. |

For this sample, negative prices are input errors. Silver takes the absolute nonzero unit price or infers it from a positive amount evenly divisible by quantity. It then computes sales as units times unit price. This changes 23 amounts and 12 prices. Reject zero quantities and ambiguous prices. This rule would need revision for a source with legitimate returns.

## Gold views

Both dimension keys are generated with `ROW_NUMBER()` and are local to the current snapshot. Use the business identifiers when comparing different source versions. The physical constraints are in Silver.

### gold.dim_customers

One row per customer ID. ERP joins use the normalized customer number. CRM takes precedence for known gender values.

| Columns | SQL type | Meaning |
|---|---|---|
| customer_key | bigint | Customer snapshot key ordered by CRM ID |
| customer_id | int | CRM identifier |
| customer_number | nvarchar(50) | Business key shared with ERP |
| first_name, last_name | nvarchar(100) | Trimmed CRM names |
| country, marital_status, gender | nvarchar(50) | Standardized attributes |
| birthdate, create_date | date | ERP birthdate and CRM record creation date |

### gold.dim_products

One row per current product number. A left join retains products without a category match.

| Columns | SQL type | Meaning |
|---|---|---|
| product_key | bigint | Snapshot key ordered by start date and number |
| product_id | int | Source ID of the active version |
| product_number, category_id | nvarchar(50) | Sales lookup key and ERP category lookup key |
| product_name, category, subcategory | nvarchar(100) | Product description and nullable ERP labels |
| maintenance, product_line | nvarchar(50) | ERP maintenance flag and decoded CRM line |
| cost | int | Current unit cost in source units |
| start_date | date | Effective start of the current version |

### gold.fact_sales

One row per source sales line. In this sample an order/product pair occurs once. Orders may have multiple products. Use distinct order numbers to count purchases.

| Columns | SQL type | Meaning |
|---|---|---|
| order_number | nvarchar(50) | Source order reference |
| product_key, customer_key | bigint | Links to snapshot dimensions |
| order_date, shipping_date, due_date | date | Order date can be missing. Shipment and due dates are required. |
| sales_amount, quantity, price | int | Line revenue, unit count and unit price |

## Audit log

`dbo.warehouse_runs` stores a run identifier, UTC timestamps, success or failure, sales count, revenue, missing-date count and SQL error number. Setup and the deliberate duplicate-insert test are outside the refresh log.
