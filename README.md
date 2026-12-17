# SQL Server warehouse for retail sales

Six CRM and ERP files feed a sales model with **60,398 sales lines, 27,659 orders and 18,484 customers**. A second full load must reproduce the same three reporting views. The installer tests this by comparing rows in both directions and attempting a duplicate product insert.

[Run the project](#run-the-project) · [SQL modules](scripts/) · [Data catalog](docs/data_catalog.md) · [Tests](tests/)

## Why product history matters

During development, 60,398 sales lines became 120,796 after a join. Two current rows matched each product number. A generated key gave each copy a different value, so checking that key alone missed the duplication.

The source has 397 product versions covering 295 product numbers. Silver derives each version's end date from the next start date. A filtered unique index allows at most one open version per product number. Gold uses only those open versions. This reports sales against the current catalog, including historical transactions.

```mermaid
flowchart LR
    A[CRM and ERP CSVs] --> B[Bronze source text]
    B --> C[Silver typed records]
    C --> D[Gold reporting views]
    D --> E[23 quality checks]
    E --> F[Commit or roll back]
```

## Run the project

Use SQL Server 2022 or later on Windows and SQL Server Management Studio (SSMS). The installer requires permission to create a test database and bulk load local files. The SQL Server service needs read access to the CSV folder.

1. Download and extract the repository. Keep the six files in [datasets](datasets/) together. The files use UTF-8 with Windows line endings.
2. On the SQL Server computer, copy the **datasets** folder inside the instance's default backup folder. To find that folder, run the query below. If that name is already in use, choose a separate readable directory and set `@folder` near the top of the installer to the folder containing the CSVs. Keep local paths out of commits.
3. Open [Run_Warehouse.sql](Run_Warehouse.sql) in a new SSMS query tab and execute the whole file. No SQLCMD mode or Python installation is needed.
4. Look for **PASS** and **BLOCKED** in the last results grid. The first grid should show 21 passes, two reviews and zero failures.

```sql
SELECT SERVERPROPERTY('InstanceDefaultBackupPath') AS backup_folder;
```

The installer creates and retains `WarehousePortfolio_Test`. It refuses an existing database without its project marker. Every run replaces the project views and procedures and runs two full refreshes of the test tables. Use a dedicated instance or keep unrelated objects out of this database. The installer never drops a database or writes to the separate analytics warehouse.

Each refresh has its own transaction, a lock to prevent overlapping loads, and an entry in `dbo.warehouse_runs`. A load or quality failure rolls back that refresh. The cross-run comparison happens after both commits. If setup fails before the marker is saved, the empty database may remain. Inspect it before retrying. If a file cannot be opened, check the folder, server identity and file names first.

## Expected results for these files

| Metric | Expected |
|---|---:|
| Customers after resolving missing and repeated IDs | 18,484 |
| Product versions / current products | 397 / 295 |
| Orders / sales lines / units | 27,659 / 60,398 / 60,423 |
| All revenue | 29,356,250 |
| Revenue from 60,379 dated lines | 29,351,258 |
| Revenue on 19 undated lines | 4,992 |
| Current products missing a category match | 7 |

The quality checks deliberately track this fixed snapshot. Counts outside the expected values fail the refresh. Nineteen malformed order dates become null. Seven products lack a matching ERP category for `CO_PE`. Both groups remain visible for review. The companion [SQL analytics project](https://github.com/udaykirans425/sql-data-analytics) uses dated sales for time-based reports.

## Inspect and test

```sql
USE WarehousePortfolio_Test;
EXEC dbo.check_warehouse;
SELECT TOP (5) * FROM dbo.warehouse_runs ORDER BY run_id DESC;
SELECT category_id, COUNT(*) AS products_without_category
FROM gold.dim_products WHERE category IS NULL GROUP BY category_id;
```

- [Tables](scripts/01_tables.sql), [Bronze](scripts/02_bronze.sql), [Silver](scripts/03_silver.sql) and [Gold](scripts/04_gold.sql) define the model.
- [Quality checks](scripts/05_quality.sql) and [refresh procedure](scripts/06_refresh.sql) control publication. The [reload test](tests/verify_reload.sql) is included in the installer.
- Run `python tests/check_snapshot.py` with Python 3.10+ for an independent source check. This uses the standard library and does not connect to SQL Server.
- Edit the SQL modules, then run `python tools/build.py` to regenerate the single SSMS batch. The modules require the installer's database and transaction context. Schema changes require a separate migration.
- Editable diagrams cover [architecture](docs/architecture.drawio), [data flow](docs/data_flow.drawio), [integration](docs/integration_model.drawio) and the [star schema](docs/star_schema.drawio).

## Project background

Based on Baraa Khatib Salkini's [Data With Baraa SQL Data Warehouse project](https://github.com/DataWithBaraa/sql-data-warehouse-project). This version adds a dedicated test database, transaction controls, a current-product uniqueness check, automated reconciliation and repeat-load tests. The included sample files contain customer attributes. Use only approved sample data in a public copy. See the [MIT license](LICENSE).
