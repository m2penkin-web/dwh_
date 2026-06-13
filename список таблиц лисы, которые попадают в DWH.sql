WITH proc_refs AS (
    SELECT DISTINCT referenced_schema_name, referenced_entity_name
    FROM sys.dm_sql_referenced_entities('dbo.p_DimCreate', 'OBJECT')
    WHERE referenced_server_name = 'SRV-SQL'
      AND referenced_database_name = 'Gpartner'
    UNION
    SELECT DISTINCT referenced_schema_name, referenced_entity_name
    FROM sys.dm_sql_referenced_entities('dbo.p_GetFact', 'OBJECT')
    WHERE referenced_server_name = 'SRV-SQL'
      AND referenced_database_name = 'Gpartner'
    UNION
    SELECT DISTINCT referenced_schema_name, referenced_entity_name
    FROM sys.dm_sql_referenced_entities('dbo.p_RestRecalc', 'OBJECT')
    WHERE referenced_server_name = 'SRV-SQL'
      AND referenced_database_name = 'Gpartner'
    UNION
    SELECT DISTINCT referenced_schema_name, referenced_entity_name
    FROM sys.dm_sql_referenced_entities('dbo.p_RestRecalcWhole', 'OBJECT')
    WHERE referenced_server_name = 'SRV-SQL'
      AND referenced_database_name = 'Gpartner'
)
SELECT
    r.referenced_schema_name AS TABLE_SCHEMA,
    r.referenced_entity_name AS TABLE_NAME,
    t.TABLE_TYPE
FROM proc_refs r
JOIN [srv-sql].[Gpartner].INFORMATION_SCHEMA.TABLES t
    ON  t.TABLE_SCHEMA COLLATE Cyrillic_General_CI_AS = r.referenced_schema_name
    AND t.TABLE_NAME   COLLATE Cyrillic_General_CI_AS = r.referenced_entity_name
WHERE t.TABLE_TYPE = 'BASE TABLE'
ORDER BY r.referenced_schema_name, r.referenced_entity_name;
