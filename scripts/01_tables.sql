-- Create only in a new project database. Existing schema is never dropped.
IF DB_NAME() <> N'WarehousePortfolio_Test' OR @@TRANCOUNT = 0
    THROW 52101, 'Use the project installer in the dedicated database.', 1;

EXEC(N'CREATE SCHEMA bronze AUTHORIZATION dbo;');
EXEC(N'CREATE SCHEMA silver AUTHORIZATION dbo;');
EXEC(N'CREATE SCHEMA gold AUTHORIZATION dbo;');
GO

-- Retain text values until Silver so malformed dates can be counted.
CREATE TABLE bronze.crm_cust_info (
    cst_id nvarchar(50), cst_key nvarchar(50), cst_firstname nvarchar(100),
    cst_lastname nvarchar(100), cst_marital_status nvarchar(50),
    cst_gndr nvarchar(50), cst_create_date nvarchar(50)
);
CREATE TABLE bronze.crm_prd_info (
    prd_id nvarchar(50), prd_key nvarchar(50), prd_nm nvarchar(100),
    prd_cost nvarchar(50), prd_line nvarchar(50),
    prd_start_dt nvarchar(50), prd_end_dt nvarchar(50)
);
CREATE TABLE bronze.crm_sales_details (
    sls_ord_num nvarchar(50), sls_prd_key nvarchar(50), sls_cust_id nvarchar(50),
    sls_order_dt nvarchar(50), sls_ship_dt nvarchar(50), sls_due_dt nvarchar(50),
    sls_sales nvarchar(50), sls_quantity nvarchar(50), sls_price nvarchar(50)
);
CREATE TABLE bronze.erp_cust_az12 (cid nvarchar(50), bdate nvarchar(50), gen nvarchar(50));
CREATE TABLE bronze.erp_loc_a101 (cid nvarchar(50), cntry nvarchar(50));
CREATE TABLE bronze.erp_px_cat_g1v2 (
    id nvarchar(50), cat nvarchar(100), subcat nvarchar(100), maintenance nvarchar(50)
);

CREATE TABLE silver.crm_cust_info (
    cst_id int PRIMARY KEY, cst_key nvarchar(50) NOT NULL UNIQUE,
    cst_firstname nvarchar(100), cst_lastname nvarchar(100),
    cst_marital_status nvarchar(50) NOT NULL, cst_gndr nvarchar(50) NOT NULL,
    cst_create_date date NOT NULL
);
CREATE TABLE silver.crm_prd_info (
    prd_id int PRIMARY KEY, cat_id nvarchar(50) NOT NULL, prd_key nvarchar(50) NOT NULL,
    prd_nm nvarchar(100) NOT NULL, prd_cost int NOT NULL CHECK (prd_cost >= 0),
    prd_line nvarchar(50) NOT NULL, prd_start_dt date NOT NULL, prd_end_dt date,
    UNIQUE (prd_key, prd_start_dt),
    CHECK (prd_end_dt IS NULL OR prd_end_dt >= prd_start_dt)
);
-- Permit historical versions but never two current rows for the same sale key.
CREATE UNIQUE INDEX ux_current_product ON silver.crm_prd_info(prd_key)
    WHERE prd_end_dt IS NULL;
CREATE TABLE silver.crm_sales_details (
    sls_ord_num nvarchar(50) NOT NULL, sls_prd_key nvarchar(50) NOT NULL,
    sls_cust_id int NOT NULL, sls_order_dt date, sls_ship_dt date NOT NULL, sls_due_dt date NOT NULL,
    sls_sales int NOT NULL, sls_quantity int NOT NULL CHECK (sls_quantity > 0),
    sls_price int NOT NULL CHECK (sls_price > 0),
    CHECK (sls_sales = CONVERT(bigint,sls_quantity) * sls_price),
    CHECK (sls_order_dt IS NULL OR (sls_order_dt <= sls_ship_dt AND sls_order_dt <= sls_due_dt))
);
CREATE TABLE silver.erp_cust_az12 (cid nvarchar(50) PRIMARY KEY, bdate date, gen nvarchar(50) NOT NULL);
CREATE TABLE silver.erp_loc_a101 (cid nvarchar(50) PRIMARY KEY, cntry nvarchar(50) NOT NULL);
CREATE TABLE silver.erp_px_cat_g1v2 (
    id nvarchar(50) PRIMARY KEY, cat nvarchar(100), subcat nvarchar(100), maintenance nvarchar(50)
);
CREATE TABLE dbo.warehouse_runs (
    run_id bigint IDENTITY PRIMARY KEY, started_utc datetime2(3) NOT NULL,
    finished_utc datetime2(3) NOT NULL, result varchar(10) NOT NULL,
    sales_rows bigint, revenue bigint, missing_dates bigint, error_number int
);
