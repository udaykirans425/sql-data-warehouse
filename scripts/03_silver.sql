-- Full refresh inside the caller's transaction. Preserve every sale, including undated sales.
CREATE OR ALTER PROCEDURE silver.load_silver
AS
BEGIN
    SET NOCOUNT ON;
    IF DB_NAME() <> N'WarehousePortfolio_Test' OR @@TRANCOUNT = 0
        THROW 52105, 'Run the warehouse refresh in the project database.', 1;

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
        WHERE NULLIF(TRIM(cst_id),'') IS NOT NULL
    )
    INSERT silver.crm_cust_info
        (cst_id,cst_key,cst_firstname,cst_lastname,cst_marital_status,cst_gndr,cst_create_date)
    SELECT CONVERT(int,cst_id), NULLIF(TRIM(cst_key),''), TRIM(cst_firstname), TRIM(cst_lastname),
        CASE UPPER(TRIM(cst_marital_status)) WHEN 'S' THEN 'Single' WHEN 'M' THEN 'Married' ELSE 'n/a' END,
        CASE UPPER(TRIM(cst_gndr)) WHEN 'F' THEN 'Female' WHEN 'M' THEN 'Male' ELSE 'n/a' END,
        CONVERT(date,NULLIF(TRIM(cst_create_date),''),23)
    FROM ranked WHERE recency = 1; -- The primary key rejects ties at the latest date.

    ;WITH versions AS (
        SELECT CONVERT(int,prd_id) AS id, REPLACE(LEFT(prd_key,5),'-','_') AS category_id,
               NULLIF(TRIM(SUBSTRING(prd_key,7,50)),'') AS product_number,
               TRIM(prd_nm) AS product_name, ISNULL(CONVERT(int,NULLIF(TRIM(prd_cost),'')),0) AS cost,
               CASE UPPER(TRIM(prd_line)) WHEN 'M' THEN 'Mountain' WHEN 'R' THEN 'Road'
                    WHEN 'S' THEN 'Other Sales' WHEN 'T' THEN 'Touring' ELSE 'n/a' END AS product_line,
               CONVERT(date,NULLIF(TRIM(prd_start_dt),''),23) AS start_date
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
               CONVERT(int,NULLIF(TRIM(sls_sales),'')) AS amount,
               CONVERT(int,NULLIF(TRIM(sls_quantity),'')) AS qty,
               CONVERT(int,NULLIF(TRIM(sls_price),'')) AS raw_price
        FROM bronze.crm_sales_details
    ), priced AS (
        SELECT *, CASE WHEN raw_price <> 0 THEN ABS(raw_price)
                       WHEN amount > 0 AND amount % NULLIF(qty,0) = 0 THEN amount / NULLIF(qty,0)
                  END AS unit_price
        FROM typed
    )
    INSERT silver.crm_sales_details
        (sls_ord_num,sls_prd_key,sls_cust_id,sls_order_dt,sls_ship_dt,sls_due_dt,sls_sales,sls_quantity,sls_price)
    SELECT NULLIF(order_no,''),NULLIF(product_no,''),customer_id,ordered,shipped,due,
           qty * unit_price,qty,unit_price FROM priced;

    INSERT silver.erp_cust_az12 (cid,bdate,gen)
    SELECT CASE WHEN cid LIKE 'NAS%' THEN SUBSTRING(cid,4,50) ELSE TRIM(cid) END,
           CASE WHEN birth_date <= CONVERT(date,GETDATE()) THEN birth_date END,
           CASE WHEN UPPER(TRIM(gen)) IN ('F','FEMALE') THEN 'Female'
                WHEN UPPER(TRIM(gen)) IN ('M','MALE') THEN 'Male' ELSE 'n/a' END
    FROM bronze.erp_cust_az12
    CROSS APPLY (VALUES (CONVERT(date,NULLIF(TRIM(bdate),''),23))) AS parsed(birth_date);

    INSERT silver.erp_loc_a101 (cid,cntry)
    SELECT REPLACE(TRIM(cid),'-',''),
           CASE WHEN TRIM(cntry) = 'DE' THEN 'Germany'
                WHEN TRIM(cntry) IN ('USA','US') THEN 'United States'
                ELSE COALESCE(NULLIF(TRIM(cntry),''),'n/a') END
    FROM bronze.erp_loc_a101;

    INSERT silver.erp_px_cat_g1v2 (id,cat,subcat,maintenance)
    SELECT TRIM(id),TRIM(cat),TRIM(subcat),TRIM(maintenance) FROM bronze.erp_px_cat_g1v2;
END;
