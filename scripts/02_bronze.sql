-- Internal procedure. Run dbo.refresh_warehouse to own the transaction.
CREATE OR ALTER PROCEDURE bronze.load_bronze @folder nvarchar(1800)
AS
BEGIN
    SET NOCOUNT ON;
    IF DB_NAME() <> N'WarehousePortfolio_Test' OR @@TRANCOUNT = 0
        THROW 52102, 'Run the warehouse refresh in the project database.', 1;
    IF @folder IS NULL OR @folder NOT LIKE N'[A-Za-z]:\%' OR @folder LIKE N'%..%'
        THROW 52103, 'Use an absolute local Windows folder on the SQL Server host.', 1;
    IF RIGHT(@folder,1) <> N'\' SET @folder += N'\';

    DECLARE @sources TABLE (seq int PRIMARY KEY, target sysname, filename sysname, expected int);
    INSERT INTO @sources VALUES
        (1,'crm_cust_info','cust_info.csv',18494),
        (2,'crm_prd_info','prd_info.csv',397),
        (3,'crm_sales_details','sales_details.csv',60398),
        (4,'erp_cust_az12','CUST_AZ12.csv',18484),
        (5,'erp_loc_a101','LOC_A101.csv',18484),
        (6,'erp_px_cat_g1v2','PX_CAT_G1V2.csv',37);

    DECLARE @i int = 1, @target sysname, @file sysname, @expected int, @actual bigint,
            @sql nvarchar(max), @msg nvarchar(2048);
    WHILE @i <= 6
    BEGIN
        SELECT @target = target, @file = filename, @expected = expected FROM @sources WHERE seq = @i;
        PRINT CONCAT('Reading ', @file);
        SET @sql = N'TRUNCATE TABLE bronze.' + QUOTENAME(@target)
            + N'; BULK INSERT bronze.' + QUOTENAME(@target)
            + N' FROM ''' + REPLACE(CONVERT(nvarchar(max),@folder) + @file, '''', '''''')
            + N''' WITH (FORMAT = ''CSV'', CODEPAGE = ''65001'', FIRSTROW = 2, MAXERRORS = 0, TABLOCK);
              SELECT @n = COUNT_BIG(*) FROM bronze.' + QUOTENAME(@target) + N';';
        EXEC sys.sp_executesql @sql, N'@n bigint OUTPUT', @n=@actual OUTPUT;
        IF @actual <> @expected
        BEGIN
            SET @msg = CONCAT(@file, ' expected ', @expected, ' rows, received ', @actual, '.');
            THROW 52104, @msg, 1;
        END;
        SET @i += 1;
    END;
END;
