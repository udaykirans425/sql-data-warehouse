"""Generate one SSMS batch without SQLCMD, hardcoded user paths or embedded data."""
from pathlib import Path
import re
root = Path(__file__).resolve().parents[1]
def batches(path):
    return [s.strip() for s in re.split(r'(?im)^GO[ \t]*$', path.read_text(encoding='utf-8')) if s.strip()]
def invoke(batch, extra=''):
    return "    EXEC [WarehousePortfolio_Test].sys.sp_executesql N'" + batch.replace("'", "''") + "'" + extra + ';\n'
text = (root/'tools/header.sql.in').read_text()
for p in sorted((root/'scripts').glob('*.sql')):
    text += '\n    -- '+p.name+'\n'
    for sql in batches(p):
        if p.name=='01_tables.sql':
            text += '    IF @install = 1\n    BEGIN\n'+invoke(sql)+'    END;\n'
        else:
            text += invoke(sql)
text += """
    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

-- Fresh transactions are used for the two loads below.
"""
text += invoke((root/'tests/verify_reload.sql').read_text(), ", N'@folder nvarchar(1800)', @folder=@folder")
(root/'Run_Warehouse.sql').write_text(text,encoding='utf-8-sig')
