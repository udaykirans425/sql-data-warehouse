/*
    Run the entire file once in SSMS on Windows, SQL Server 2022 or later.
    This generated batch uses only WarehousePortfolio_Test for project objects.
    By default copy the datasets folder into the instance's Backup directory.
    You may set @folder below to a different, readable local CSV directory.
    Only a project database created by this installer can be refreshed.
    A successful run keeps the test database and its final snapshot.
    Regenerate this file with python tools/build.py after changing modules.
*/
USE [master];
SET NOCOUNT ON;
IF @@TRANCOUNT <> 0 OR (@@OPTIONS & 2) <> 0
BEGIN
    RAISERROR('Start a fresh query session with implicit transactions off.',16,1);
    RETURN;
END;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;

DECLARE @folder nvarchar(1800) = NULL;
IF @folder IS NULL
BEGIN
    SET @folder = CONVERT(nvarchar(1500),SERVERPROPERTY('InstanceDefaultBackupPath'));
    IF NULLIF(@folder,'') IS NULL THROW 52112, 'Set the dataset folder manually.', 1;
    SET @folder = @folder + CASE WHEN RIGHT(@folder,1)=N'\' THEN N'' ELSE N'\' END + N'datasets';
END;
PRINT CONCAT('Reading files from ', @folder);
DECLARE @install bit = 0;
IF DB_ID(N'WarehousePortfolio_Test') IS NULL
BEGIN
    EXEC(N'CREATE DATABASE [WarehousePortfolio_Test];');
    EXEC [WarehousePortfolio_Test].sys.sp_addextendedproperty
        @name=N'warehouse_project_id', @value=N'uk-sales-warehouse-v1';
END;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC [WarehousePortfolio_Test].sys.sp_executesql N'
        IF DB_NAME() <> N''WarehousePortfolio_Test'' THROW 52113, ''Unexpected target database.'', 1;
        DECLARE @lock int;
        EXEC @lock = sys.sp_getapplock @Resource=N''portfolio_warehouse_refresh'',
            @LockMode=''Exclusive'', @LockOwner=''Transaction'', @LockTimeout=0;
        IF @lock < 0 THROW 52114, ''A setup or refresh is active.'', 1;
        IF NOT EXISTS (
            SELECT 1 FROM sys.extended_properties
            WHERE class=0 AND name=N''warehouse_project_id''
                AND CONVERT(nvarchar(128),value)=N''uk-sales-warehouse-v1''
        )
            THROW 52115, ''A different database already uses this name. No objects were changed.'', 1;
        SET @new = CASE WHEN OBJECT_ID(N''dbo.warehouse_runs'',N''U'') IS NULL THEN 1 ELSE 0 END;',
        N'@new bit OUTPUT', @new=@install OUTPUT;

    -- 01_tables.sql
    IF @install = 1
    BEGIN
    EXEC [WarehousePortfolio_Test].sys.sp_executesql N'-- Create only in a new project database. Existing schema is never dropped.
IF DB_NAME() <> N''WarehousePortfolio_Test'' OR @@TRANCOUNT = 0
    THROW 52101, ''Use the project installer in the dedicated database.'', 1;

EXEC(N''CREATE SCHEMA bronze AUTHORIZATION dbo;'');
EXEC(N''CREATE SCHEMA silver AUTHORIZATION dbo;'');
EXEC(N''CREATE SCHEMA gold AUTHORIZATION dbo;'');';
    END;
    IF @install = 1
    BEGIN
    EXEC [WarehousePortfolio_Test].sys.sp_executesql N'-- Retain text values until Silver so malformed dates can be counted.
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
);';
    END;

    -- 02_bronze.sql
    EXEC [WarehousePortfolio_Test].sys.sp_executesql N'-- Internal procedure. Run dbo.refresh_warehouse to own the transaction.
CREATE OR ALTER PROCEDURE bronze.load_bronze @folder nvarchar(1800)
AS
BEGIN
    SET NOCOUNT ON;
    IF DB_NAME() <> N''WarehousePortfolio_Test'' OR @@TRANCOUNT = 0
        THROW 52102, ''Run the warehouse refresh in the project database.'', 1;
    IF @folder IS NULL OR @folder NOT LIKE N''[A-Za-z]:\%'' OR @folder LIKE N''%..%''
        THROW 52103, ''Use an absolute local Windows folder on the SQL Server host.'', 1;
    IF RIGHT(@folder,1) <> N''\'' SET @folder += N''\'';

    DECLARE @sources TABLE (seq int PRIMARY KEY, target sysname, filename sysname, expected int);
    INSERT INTO @sources VALUES
        (1,''crm_cust_info'',''cust_info.csv'',18494),
        (2,''crm_prd_info'',''prd_info.csv'',397),
        (3,''crm_sales_details'',''sales_details.csv'',60398),
        (4,''erp_cust_az12'',''CUST_AZ12.csv'',18484),
        (5,''erp_loc_a101'',''LOC_A101.csv'',18484),
        (6,''erp_px_cat_g1v2'',''PX_CAT_G1V2.csv'',37);

    DECLARE @i int = 1, @target sysname, @file sysname, @expected int, @actual bigint,
            @sql nvarchar(max), @msg nvarchar(2048);
    WHILE @i <= 6
    BEGIN
        SELECT @target = target, @file = filename, @expected = expected FROM @sources WHERE seq = @i;
        PRINT CONCAT(''Reading '', @file);
        SET @sql = N''TRUNCATE TABLE bronze.'' + QUOTENAME(@target)
            + N''; BULK INSERT bronze.'' + QUOTENAME(@target)
            + N'' FROM '''''' + REPLACE(CONVERT(nvarchar(max),@folder) + @file, '''''''', '''''''''''')
            + N'''''' WITH (FORMAT = ''''CSV'''', CODEPAGE = ''''65001'''', FIRSTROW = 2, MAXERRORS = 0, TABLOCK);
              SELECT @n = COUNT_BIG(*) FROM bronze.'' + QUOTENAME(@target) + N'';'';
        EXEC sys.sp_executesql @sql, N''@n bigint OUTPUT'', @n=@actual OUTPUT;
        IF @actual <> @expected
        BEGIN
            SET @msg = CONCAT(@file, '' expected '', @expected, '' rows, received '', @actual, ''.'');
            THROW 52104, @msg, 1;
        END;
        SET @i += 1;
    END;
END;';

    -- 03_silver.sql
    EXEC [WarehousePortfolio_Test].sys.sp_executesql N'-- Full refresh inside the caller''s transaction. Preserve every sale, including undated sales.
CREATE OR ALTER PROCEDURE silver.load_silver
AS
BEGIN
    SET NOCOUNT ON;
    IF DB_NAME() <> N''WarehousePortfolio_Test'' OR @@TRANCOUNT = 0
        THROW 52105, ''Run the warehouse refresh in the project database.'', 1;

    TRUNCATE TABLE silver.crm_cust_info;
    TRUNCATE TABLE silver.crm_prd_info;
    TRUNCATE TABLE silver.crm_sales_details;
    TRUNCATE TABLE silver.erp_cust_az12;
    TRUNCATE TABLE silver.erp_loc_a101;
    TRUNCATE TABLE silver.erp_px_cat_g1v2;

    -- Four source records have no ID. Six more are older versions.
    ;WITH ranked AS (
        SELECT *, DENSE_RANK() OVER (
            PARTITION BY CONVERT(int,cst_id)
            ORDER BY CONVERT(date,cst_create_date,23) DESC
        ) AS recency
        FROM bronze.crm_cust_info
        WHERE NULLIF(TRIM(cst_id),'''') IS NOT NULL
    )
    INSERT silver.crm_cust_info
        (cst_id,cst_key,cst_firstname,cst_lastname,cst_marital_status,cst_gndr,cst_create_date)
    SELECT CONVERT(int,cst_id), NULLIF(TRIM(cst_key),''''), TRIM(cst_firstname), TRIM(cst_lastname),
        CASE UPPER(TRIM(cst_marital_status)) WHEN ''S'' THEN ''Single'' WHEN ''M'' THEN ''Married'' ELSE ''n/a'' END,
        CASE UPPER(TRIM(cst_gndr)) WHEN ''F'' THEN ''Female'' WHEN ''M'' THEN ''Male'' ELSE ''n/a'' END,
        CONVERT(date,NULLIF(TRIM(cst_create_date),''''),23)
    FROM ranked WHERE recency = 1; -- The primary key rejects ties at the latest date.

    ;WITH versions AS (
        SELECT CONVERT(int,prd_id) AS id, REPLACE(LEFT(prd_key,5),''-'',''_'') AS category_id,
               NULLIF(TRIM(SUBSTRING(prd_key,7,50)),'''') AS product_number,
               TRIM(prd_nm) AS product_name, ISNULL(CONVERT(int,NULLIF(TRIM(prd_cost),'''')),0) AS cost,
               CASE UPPER(TRIM(prd_line)) WHEN ''M'' THEN ''Mountain'' WHEN ''R'' THEN ''Road''
                    WHEN ''S'' THEN ''Other Sales'' WHEN ''T'' THEN ''Touring'' ELSE ''n/a'' END AS product_line,
               CONVERT(date,NULLIF(TRIM(prd_start_dt),''''),23) AS start_date
        FROM bronze.crm_prd_info
    )
    INSERT silver.crm_prd_info (prd_id,cat_id,prd_key,prd_nm,prd_cost,prd_line,prd_start_dt,prd_end_dt)
    SELECT id, category_id, product_number, product_name, cost, product_line, start_date,
           DATEADD(day,-1,LEAD(start_date) OVER (PARTITION BY product_number ORDER BY start_date,id))
    FROM versions;

    -- In this sample, negative prices are input errors. Reject ambiguous inferred prices.
    ;WITH typed AS (
        SELECT TRIM(sls_ord_num) AS order_no, TRIM(sls_prd_key) AS product_no,
               CONVERT(int,sls_cust_id) AS customer_id,
               CASE WHEN LEN(TRIM(sls_order_dt)) = 8 THEN TRY_CONVERT(date,TRIM(sls_order_dt),112) END AS ordered,
               CASE WHEN LEN(TRIM(sls_ship_dt)) = 8 THEN TRY_CONVERT(date,TRIM(sls_ship_dt),112) END AS shipped,
               CASE WHEN LEN(TRIM(sls_due_dt)) = 8 THEN TRY_CONVERT(date,TRIM(sls_due_dt),112) END AS due,
               CONVERT(int,NULLIF(TRIM(sls_sales),'''')) AS amount,
               CONVERT(int,NULLIF(TRIM(sls_quantity),'''')) AS qty,
               CONVERT(int,NULLIF(TRIM(sls_price),'''')) AS raw_price
        FROM bronze.crm_sales_details
    ), priced AS (
        SELECT *, CASE WHEN raw_price <> 0 THEN ABS(raw_price)
                       WHEN amount > 0 AND amount % NULLIF(qty,0) = 0 THEN amount / NULLIF(qty,0)
                  END AS unit_price
        FROM typed
    )
    INSERT silver.crm_sales_details
        (sls_ord_num,sls_prd_key,sls_cust_id,sls_order_dt,sls_ship_dt,sls_due_dt,sls_sales,sls_quantity,sls_price)
    SELECT NULLIF(order_no,''''),NULLIF(product_no,''''),customer_id,ordered,shipped,due,
           qty * unit_price,qty,unit_price FROM priced;

    INSERT silver.erp_cust_az12 (cid,bdate,gen)
    SELECT CASE WHEN cid LIKE ''NAS%'' THEN SUBSTRING(cid,4,50) ELSE TRIM(cid) END,
           CASE WHEN birth_date <= CONVERT(date,GETDATE()) THEN birth_date END,
           CASE WHEN UPPER(TRIM(gen)) IN (''F'',''FEMALE'') THEN ''Female''
                WHEN UPPER(TRIM(gen)) IN (''M'',''MALE'') THEN ''Male'' ELSE ''n/a'' END
    FROM bronze.erp_cust_az12
    CROSS APPLY (VALUES (CONVERT(date,NULLIF(TRIM(bdate),''''),23))) AS parsed(birth_date);

    INSERT silver.erp_loc_a101 (cid,cntry)
    SELECT REPLACE(TRIM(cid),''-'',''''),
           CASE WHEN TRIM(cntry) = ''DE'' THEN ''Germany''
                WHEN TRIM(cntry) IN (''USA'',''US'') THEN ''United States''
                ELSE COALESCE(NULLIF(TRIM(cntry),''''),''n/a'') END
    FROM bronze.erp_loc_a101;

    INSERT silver.erp_px_cat_g1v2 (id,cat,subcat,maintenance)
    SELECT TRIM(id),TRIM(cat),TRIM(subcat),TRIM(maintenance) FROM bronze.erp_px_cat_g1v2;
END;';

    -- 04_gold.sql
    EXEC [WarehousePortfolio_Test].sys.sp_executesql N'-- Use the current product version when reporting sales. Keys are local to a snapshot.
CREATE OR ALTER VIEW gold.dim_customers AS
SELECT
    ROW_NUMBER() OVER (ORDER BY cst_id) AS customer_key, -- Snapshot key
    ci.cst_id                          AS customer_id,
    ci.cst_key                         AS customer_number,
    ci.cst_firstname                   AS first_name,
    ci.cst_lastname                    AS last_name,
    la.cntry                           AS country,
    ci.cst_marital_status              AS marital_status,
    CASE 
        WHEN ci.cst_gndr != ''n/a'' THEN ci.cst_gndr -- CRM is the primary source for gender
        ELSE COALESCE(ca.gen, ''n/a'')  			   -- Fallback to ERP data
    END                                AS gender,
    ca.bdate                           AS birthdate,
    ci.cst_create_date                 AS create_date
FROM silver.crm_cust_info ci
LEFT JOIN silver.erp_cust_az12 ca
    ON ci.cst_key = ca.cid
LEFT JOIN silver.erp_loc_a101 la
    ON ci.cst_key = la.cid;';
    EXEC [WarehousePortfolio_Test].sys.sp_executesql N'CREATE OR ALTER VIEW gold.dim_products AS
SELECT
    ROW_NUMBER() OVER (ORDER BY pn.prd_start_dt, pn.prd_key) AS product_key, -- Snapshot key
    pn.prd_id       AS product_id,
    pn.prd_key      AS product_number,
    pn.prd_nm       AS product_name,
    pn.cat_id       AS category_id,
    pc.cat          AS category,
    pc.subcat       AS subcategory,
    pc.maintenance  AS maintenance,
    pn.prd_cost     AS cost,
    pn.prd_line     AS product_line,
    pn.prd_start_dt AS start_date
FROM silver.crm_prd_info pn
LEFT JOIN silver.erp_px_cat_g1v2 pc
    ON pn.cat_id = pc.id
WHERE pn.prd_end_dt IS NULL; -- Filter out all historical data';
    EXEC [WarehousePortfolio_Test].sys.sp_executesql N'CREATE OR ALTER VIEW gold.fact_sales AS
SELECT
    sd.sls_ord_num  AS order_number,
    pr.product_key  AS product_key,
    cu.customer_key AS customer_key,
    sd.sls_order_dt AS order_date,
    sd.sls_ship_dt  AS shipping_date,
    sd.sls_due_dt   AS due_date,
    sd.sls_sales    AS sales_amount,
    sd.sls_quantity AS quantity,
    sd.sls_price    AS price
FROM silver.crm_sales_details sd
LEFT JOIN gold.dim_products pr
    ON sd.sls_prd_key = pr.product_number
LEFT JOIN gold.dim_customers cu
    ON sd.sls_cust_id = cu.customer_id;';

    -- 05_quality.sql
    EXEC [WarehousePortfolio_Test].sys.sp_executesql N'-- Checks for the supplied teaching snapshot. Warnings are explicit and bounded.
CREATE OR ALTER PROCEDURE dbo.check_warehouse @show bit = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @checks TABLE (
        id int PRIMARY KEY, metric varchar(80), observed bigint, expected bigint,
        review_when_matched bit DEFAULT 0
    );
    DECLARE @n bigint, @sales bigint, @order_count bigint, @units bigint, @undated bigint, @excluded bigint;
    SELECT @n = COUNT_BIG(*), @sales = SUM(CONVERT(bigint,sales_amount)),
           @order_count = COUNT(DISTINCT order_number), @units = SUM(CONVERT(bigint,quantity)),
           @undated = SUM(CASE WHEN order_date IS NULL THEN 1 ELSE 0 END),
           @excluded = SUM(CASE WHEN order_date IS NULL THEN sales_amount ELSE 0 END)
    FROM gold.fact_sales;

    INSERT @checks (id,metric,observed,expected)
    VALUES
    (1,''Bronze sales rows'',(SELECT COUNT_BIG(*) FROM bronze.crm_sales_details),60398),
    (2,''Silver sales rows'',(SELECT COUNT_BIG(*) FROM silver.crm_sales_details),60398),
    (3,''Gold sales rows'',@n,60398),
    (4,''Customers'',(SELECT COUNT_BIG(*) FROM gold.dim_customers),18484),
    (5,''Product versions'',(SELECT COUNT_BIG(*) FROM silver.crm_prd_info),397),
    (6,''Current products'',(SELECT COUNT_BIG(*) FROM gold.dim_products),295),
    (7,''Current business keys'',(SELECT COUNT(DISTINCT product_number) FROM gold.dim_products),295),
    (8,''Orders'',@order_count,27659),
    (9,''Units'',@units,60423),
    (10,''Revenue'',@sales,29356250),
    (11,''Dated revenue'',@sales-@excluded,29351258),
    (12,''Excluded revenue'',@excluded,4992),
    (13,''Unmatched sales'',(SELECT COUNT_BIG(*) FROM gold.fact_sales
        WHERE customer_key IS NULL OR product_key IS NULL),0),
    (14,''Silver revenue'',(SELECT SUM(CONVERT(bigint,sls_sales)) FROM silver.crm_sales_details),@sales),
    (15,''Product numbers sold'',(SELECT COUNT(DISTINCT product_key) FROM gold.fact_sales),130),
    (16,''Customers with dated sales'',(SELECT COUNT(DISTINCT customer_key) FROM gold.fact_sales
         WHERE order_date IS NOT NULL),18482),
    (17,''Unresolved ERP customer IDs'',(SELECT COUNT_BIG(*) FROM silver.crm_cust_info AS c
         LEFT JOIN silver.erp_cust_az12 AS e ON c.cst_key=e.cid
         LEFT JOIN silver.erp_loc_a101 AS l ON c.cst_key=l.cid WHERE e.cid IS NULL OR l.cid IS NULL),0),
    (18,''Products missing other categories'',(SELECT COUNT_BIG(*) FROM gold.dim_products
         WHERE category IS NULL AND category_id <> ''CO_PE''),0),
    (19,''Gold sales arithmetic failures'',(SELECT COUNT_BIG(*) FROM gold.fact_sales
         WHERE sales_amount <> CONVERT(bigint,quantity)*price),0),
    (20,''Silver rows without matching customer or product'',(SELECT COUNT_BIG(*) FROM silver.crm_sales_details d
         LEFT JOIN silver.crm_prd_info p ON p.prd_key=d.sls_prd_key AND p.prd_end_dt IS NULL
         LEFT JOIN silver.crm_cust_info c ON d.sls_cust_id=c.cst_id
         WHERE p.prd_key IS NULL OR c.cst_id IS NULL),0);
    INSERT @checks
    SELECT 21,''Repeated order and product pairs'',COUNT_BIG(*),0,0
    FROM (SELECT order_number,product_key FROM gold.fact_sales
          GROUP BY order_number,product_key HAVING COUNT_BIG(*)>1) AS dup;
    INSERT @checks VALUES
        (22,''Sales without a valid order date'',@undated,19,1),
        (23,''Current CO_PE products without an ERP category'',
            (SELECT COUNT_BIG(*) FROM gold.dim_products WHERE category_id=''CO_PE'' AND category IS NULL),7,1);

    IF @show = 1 OR EXISTS (SELECT 1 FROM @checks WHERE observed IS NULL OR expected IS NULL OR observed<>expected)
        SELECT id,metric,observed,expected,
               CASE WHEN observed IS NULL OR expected IS NULL OR observed<>expected THEN ''FAIL''
                    WHEN review_when_matched=1 THEN ''REVIEW'' ELSE ''PASS'' END AS result
        FROM @checks ORDER BY id;
    IF EXISTS (SELECT 1 FROM @checks WHERE observed IS NULL OR expected IS NULL OR observed<>expected)
        THROW 52106, ''Warehouse checks failed. Review the failed rows.'', 1;
END;';

    -- 06_refresh.sql
    EXEC [WarehousePortfolio_Test].sys.sp_executesql N'-- Each run either replaces both layers together or restores their previous contents.
CREATE OR ALTER PROCEDURE dbo.refresh_warehouse @folder nvarchar(1800), @show bit = 1
AS
BEGIN
    SET NOCOUNT ON;
    IF DB_NAME() <> N''WarehousePortfolio_Test'' OR @@TRANCOUNT <> 0 OR (@@OPTIONS & 2) <> 0
        THROW 52107, ''Use a fresh session in WarehousePortfolio_Test.'', 1;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3) = SYSUTCDATETIME(), @lock int;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC @lock = sys.sp_getapplock @Resource = N''portfolio_warehouse_refresh'',
            @LockMode = ''Exclusive'', @LockOwner = ''Transaction'', @LockTimeout = 0;
        IF @lock < 0 THROW 52108, ''Another refresh is active.'', 1;
        EXEC bronze.load_bronze @folder=@folder;
        EXEC silver.load_silver;
        EXEC dbo.check_warehouse @show=@show;
        INSERT dbo.warehouse_runs (started_utc,finished_utc,result,sales_rows,revenue,missing_dates)
        SELECT @started,SYSUTCDATETIME(),''SUCCESS'',COUNT_BIG(*),SUM(CONVERT(bigint,sales_amount)),
               SUM(CASE WHEN order_date IS NULL THEN 1 ELSE 0 END)
        FROM gold.fact_sales;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        INSERT dbo.warehouse_runs (started_utc,finished_utc,result,error_number)
        VALUES (@started,SYSUTCDATETIME(),''FAILED'',ERROR_NUMBER());
        THROW;
    END CATCH;
END;';

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

-- Fresh transactions are used for the two loads below.
    EXEC [WarehousePortfolio_Test].sys.sp_executesql N'-- Run in WarehousePortfolio_Test. The installer passes @folder to this batch.
-- Compare Gold rows across two independent loads after enforcing uniqueness.
IF DB_NAME() <> N''WarehousePortfolio_Test'' OR @@TRANCOUNT <> 0
    THROW 52109, ''Use a fresh query in the project test database.'', 1;
PRINT ''First snapshot refresh'';
EXEC dbo.refresh_warehouse @folder=@folder, @show=0;
SELECT * INTO #first_customers FROM gold.dim_customers;
SELECT * INTO #first_products FROM gold.dim_products;
SELECT * INTO #first_sales FROM gold.fact_sales;
PRINT ''Second snapshot refresh'';
EXEC dbo.refresh_warehouse @folder=@folder, @show=1;

-- The checks enforce unique customer and product keys and unique order/product pairs.
IF EXISTS (SELECT * FROM #first_customers EXCEPT SELECT * FROM gold.dim_customers)
 OR EXISTS (SELECT * FROM gold.dim_customers EXCEPT SELECT * FROM #first_customers)
 OR EXISTS (SELECT * FROM #first_products EXCEPT SELECT * FROM gold.dim_products)
 OR EXISTS (SELECT * FROM gold.dim_products EXCEPT SELECT * FROM #first_products)
 OR EXISTS (SELECT * FROM #first_sales EXCEPT SELECT * FROM gold.fact_sales)
 OR EXISTS (SELECT * FROM gold.fact_sales EXCEPT SELECT * FROM #first_sales)
    THROW 52110, ''Gold changed on the second refresh.'', 1;

-- Try a different ID and start date to isolate the current-product constraint.
-- The test insert is always rolled back, including when the guard is absent.
DECLARE @blocked bit=0;
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT silver.crm_prd_info (prd_id,cat_id,prd_key,prd_nm,prd_cost,prd_line,prd_start_dt,prd_end_dt)
    SELECT TOP (1) -1,cat_id,prd_key,prd_nm,prd_cost,prd_line,''20991231'',NULL
    FROM silver.crm_prd_info WHERE prd_end_dt IS NULL ORDER BY prd_id;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() NOT IN (2601,2627) OR ERROR_MESSAGE() NOT LIKE ''%ux_current_product%''
        THROW;
    SET @blocked=1;
END CATCH;
IF @blocked=0 THROW 52111, ''A duplicate active product was accepted.'', 1;
SELECT ''PASS'' AS reload_test, ''BLOCKED'' AS duplicate_product,
       DB_NAME() AS database_name, COUNT_BIG(*) AS sales_rows,
       SUM(CONVERT(bigint,sales_amount)) AS revenue,
       SUM(CASE WHEN order_date IS NULL THEN 1 ELSE 0 END) AS undated_rows
FROM gold.fact_sales;
PRINT ''PASS - Both loads matched. The duplicate current product was blocked.'';
', N'@folder nvarchar(1800)', @folder=@folder;
