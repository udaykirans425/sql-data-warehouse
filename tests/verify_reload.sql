-- Run in WarehousePortfolio_Test. The installer passes @folder to this batch.
-- Compare Gold rows across two independent loads after enforcing uniqueness.
IF DB_NAME() <> N'WarehousePortfolio_Test' OR @@TRANCOUNT <> 0
    THROW 52109, 'Use a fresh query in the project test database.', 1;
PRINT 'First snapshot refresh';
EXEC dbo.refresh_warehouse @folder=@folder, @show=0;
SELECT * INTO #first_customers FROM gold.dim_customers;
SELECT * INTO #first_products FROM gold.dim_products;
SELECT * INTO #first_sales FROM gold.fact_sales;
PRINT 'Second snapshot refresh';
EXEC dbo.refresh_warehouse @folder=@folder, @show=1;

-- The checks enforce unique customer and product keys and unique order/product pairs.
IF EXISTS (SELECT * FROM #first_customers EXCEPT SELECT * FROM gold.dim_customers)
 OR EXISTS (SELECT * FROM gold.dim_customers EXCEPT SELECT * FROM #first_customers)
 OR EXISTS (SELECT * FROM #first_products EXCEPT SELECT * FROM gold.dim_products)
 OR EXISTS (SELECT * FROM gold.dim_products EXCEPT SELECT * FROM #first_products)
 OR EXISTS (SELECT * FROM #first_sales EXCEPT SELECT * FROM gold.fact_sales)
 OR EXISTS (SELECT * FROM gold.fact_sales EXCEPT SELECT * FROM #first_sales)
    THROW 52110, 'Gold changed on the second refresh.', 1;

-- Try a different ID and start date to isolate the current-product constraint.
-- The test insert is always rolled back, including when the guard is absent.
DECLARE @blocked bit=0;
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT silver.crm_prd_info (prd_id,cat_id,prd_key,prd_nm,prd_cost,prd_line,prd_start_dt,prd_end_dt)
    SELECT TOP (1) -1,cat_id,prd_key,prd_nm,prd_cost,prd_line,'20991231',NULL
    FROM silver.crm_prd_info WHERE prd_end_dt IS NULL ORDER BY prd_id;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() NOT IN (2601,2627) OR ERROR_MESSAGE() NOT LIKE '%ux_current_product%'
        THROW;
    SET @blocked=1;
END CATCH;
IF @blocked=0 THROW 52111, 'A duplicate active product was accepted.', 1;
SELECT 'PASS' AS reload_test, 'BLOCKED' AS duplicate_product,
       DB_NAME() AS database_name, COUNT_BIG(*) AS sales_rows,
       SUM(CONVERT(bigint,sales_amount)) AS revenue,
       SUM(CASE WHEN order_date IS NULL THEN 1 ELSE 0 END) AS undated_rows
FROM gold.fact_sales;
PRINT 'PASS - Both loads matched. The duplicate current product was blocked.';
