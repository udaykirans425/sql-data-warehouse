-- Checks for the supplied teaching snapshot. Warnings are explicit and bounded.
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
    (1,'Bronze sales rows',(SELECT COUNT_BIG(*) FROM bronze.crm_sales_details),60398),
    (2,'Silver sales rows',(SELECT COUNT_BIG(*) FROM silver.crm_sales_details),60398),
    (3,'Gold sales rows',@n,60398),
    (4,'Customers',(SELECT COUNT_BIG(*) FROM gold.dim_customers),18484),
    (5,'Product versions',(SELECT COUNT_BIG(*) FROM silver.crm_prd_info),397),
    (6,'Current products',(SELECT COUNT_BIG(*) FROM gold.dim_products),295),
    (7,'Current business keys',(SELECT COUNT(DISTINCT product_number) FROM gold.dim_products),295),
    (8,'Orders',@order_count,27659),
    (9,'Units',@units,60423),
    (10,'Revenue',@sales,29356250),
    (11,'Dated revenue',@sales-@excluded,29351258),
    (12,'Excluded revenue',@excluded,4992),
    (13,'Unmatched sales',(SELECT COUNT_BIG(*) FROM gold.fact_sales
        WHERE customer_key IS NULL OR product_key IS NULL),0),
    (14,'Silver revenue',(SELECT SUM(CONVERT(bigint,sls_sales)) FROM silver.crm_sales_details),@sales),
    (15,'Product numbers sold',(SELECT COUNT(DISTINCT product_key) FROM gold.fact_sales),130),
    (16,'Customers with dated sales',(SELECT COUNT(DISTINCT customer_key) FROM gold.fact_sales
         WHERE order_date IS NOT NULL),18482),
    (17,'Unresolved ERP customer IDs',(SELECT COUNT_BIG(*) FROM silver.crm_cust_info AS c
         LEFT JOIN silver.erp_cust_az12 AS e ON c.cst_key=e.cid
         LEFT JOIN silver.erp_loc_a101 AS l ON c.cst_key=l.cid WHERE e.cid IS NULL OR l.cid IS NULL),0),
    (18,'Products missing other categories',(SELECT COUNT_BIG(*) FROM gold.dim_products
         WHERE category IS NULL AND category_id <> 'CO_PE'),0),
    (19,'Gold sales arithmetic failures',(SELECT COUNT_BIG(*) FROM gold.fact_sales
         WHERE sales_amount <> CONVERT(bigint,quantity)*price),0),
    (20,'Silver rows without matching customer or product',(SELECT COUNT_BIG(*) FROM silver.crm_sales_details d
         LEFT JOIN silver.crm_prd_info p ON p.prd_key=d.sls_prd_key AND p.prd_end_dt IS NULL
         LEFT JOIN silver.crm_cust_info c ON d.sls_cust_id=c.cst_id
         WHERE p.prd_key IS NULL OR c.cst_id IS NULL),0);
    INSERT @checks
    SELECT 21,'Repeated order and product pairs',COUNT_BIG(*),0,0
    FROM (SELECT order_number,product_key FROM gold.fact_sales
          GROUP BY order_number,product_key HAVING COUNT_BIG(*)>1) AS dup;
    INSERT @checks VALUES
        (22,'Sales without a valid order date',@undated,19,1),
        (23,'Current CO_PE products without an ERP category',
            (SELECT COUNT_BIG(*) FROM gold.dim_products WHERE category_id='CO_PE' AND category IS NULL),7,1);

    IF @show = 1 OR EXISTS (SELECT 1 FROM @checks WHERE observed IS NULL OR expected IS NULL OR observed<>expected)
        SELECT id,metric,observed,expected,
               CASE WHEN observed IS NULL OR expected IS NULL OR observed<>expected THEN 'FAIL'
                    WHEN review_when_matched=1 THEN 'REVIEW' ELSE 'PASS' END AS result
        FROM @checks ORDER BY id;
    IF EXISTS (SELECT 1 FROM @checks WHERE observed IS NULL OR expected IS NULL OR observed<>expected)
        THROW 52106, 'Warehouse checks failed. Review the failed rows.', 1;
END;
