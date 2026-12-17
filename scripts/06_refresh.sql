-- Each run either replaces both layers together or restores their previous contents.
CREATE OR ALTER PROCEDURE dbo.refresh_warehouse @folder nvarchar(1800), @show bit = 1
AS
BEGIN
    SET NOCOUNT ON;
    IF DB_NAME() <> N'WarehousePortfolio_Test' OR @@TRANCOUNT <> 0 OR (@@OPTIONS & 2) <> 0
        THROW 52107, 'Use a fresh session in WarehousePortfolio_Test.', 1;
    SET XACT_ABORT ON;
    DECLARE @started datetime2(3) = SYSUTCDATETIME(), @lock int;
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC @lock = sys.sp_getapplock @Resource = N'portfolio_warehouse_refresh',
            @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 0;
        IF @lock < 0 THROW 52108, 'Another refresh is active.', 1;
        EXEC bronze.load_bronze @folder=@folder;
        EXEC silver.load_silver;
        EXEC dbo.check_warehouse @show=@show;
        INSERT dbo.warehouse_runs (started_utc,finished_utc,result,sales_rows,revenue,missing_dates)
        SELECT @started,SYSUTCDATETIME(),'SUCCESS',COUNT_BIG(*),SUM(CONVERT(bigint,sales_amount)),
               SUM(CASE WHEN order_date IS NULL THEN 1 ELSE 0 END)
        FROM gold.fact_sales;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        INSERT dbo.warehouse_runs (started_utc,finished_utc,result,error_number)
        VALUES (@started,SYSUTCDATETIME(),'FAILED',ERROR_NUMBER());
        THROW;
    END CATCH;
END;
