/* audit: Inizio */

IF SCHEMA_ID('audit') IS NULL EXEC('CREATE SCHEMA audit AUTHORIZATION dbo;');
GO

/**
 * @table audit.merge_log_details
 * @description Dettaglio dei log delle istruzioni MERGE

*/

--DROP TABLE IF EXISTS audit.merge_log_details;
GO

IF OBJECT_ID('audit.merge_log_details', 'U') IS NULL
BEGIN

    SET NOCOUNT ON;

    IF OBJECT_ID('audit.merge_log_details', 'U') IS NOT NULL DROP TABLE audit.merge_log_details;

    CREATE TABLE audit.merge_log_details (
	    merge_datetime				DATETIME CONSTRAINT DFT_audit_merge_log_details_merge_datetime DEFAULT(CURRENT_TIMESTAMP) NOT NULL,
	    merge_action				NVARCHAR(10) NOT NULL,
	    full_olap_table_name		NVARCHAR(261) NOT NULL,
	    primary_key_description		NVARCHAR(1000) NOT NULL
    );

    CREATE NONCLUSTERED INDEX IX_audit_merge_log_details ON audit.merge_log_details (merge_datetime, merge_action, full_olap_table_name);

END;
GO

/**
 * @table audit.merge_log
 * @description Vista consolidata dei log delle istruzioni MERGE

*/

CREATE OR ALTER VIEW audit.merge_logView
AS
SELECT
	merge_datetime,
	full_olap_table_name,
	COALESCE([1], 0) AS inserted_rows, COALESCE([2], 0) AS updated_rows, COALESCE([3], 0) AS deleted_rows

FROM (
	SELECT
		MLD.merge_datetime,
		MLD.full_olap_table_name,
		A.merge_action_id,
		1 AS recordCount

	FROM audit.merge_log_details MLD
	INNER JOIN (
		SELECT 1 AS merge_action_id, 'INSERT' AS merge_action
		UNION ALL SELECT 2, 'UPDATE'
		UNION ALL SELECT 3, 'DELETE'
	) A ON MLD.merge_action = A.merge_action
) AS SourceTable
PIVOT (
	COUNT(SourceTable.recordCount)
	FOR merge_action_id IN ([1], [2], [3])
) AS PivotTable;
GO

CREATE OR ALTER PROCEDURE audit.usp_Create_audit_merge_log
AS
BEGIN

    SET NOCOUNT ON;

    IF OBJECT_ID('audit.merge_log', 'U') IS NOT NULL DROP TABLE audit.merge_log;

    CREATE TABLE audit.merge_log (
	    merge_datetime				DATETIME CONSTRAINT DFT_audit_merge_log_merge_datetime DEFAULT(CURRENT_TIMESTAMP) NOT NULL,
	    full_olap_table_name		NVARCHAR(261) NOT NULL,
	    inserted_rows				INT CONSTRAINT DFT_audit_merge_log_inserted_rows DEFAULT(0) NOT NULL,
	    updated_rows				INT CONSTRAINT DFT_audit_merge_log_updated_rows DEFAULT(0) NOT NULL,
	    deleted_rows				INT CONSTRAINT DFT_audit_merge_log_deleted_rows DEFAULT(0) NOT NULL,

	    CONSTRAINT PK_audit_merge_log PRIMARY KEY CLUSTERED (
		    merge_datetime,
		    full_olap_table_name
	    )
    );

END;
GO

IF OBJECT_ID('audit.merge_log', 'U') IS NULL EXEC audit.usp_Create_audit_merge_log;
GO

/**
 * @storedprocedure audit.usp_compact_merge_log
 * @description Consolidamento log delle operazione merge
*/

CREATE OR ALTER PROCEDURE audit.usp_compact_merge_log (
    @daysToKeep INT = 0
)
AS
BEGIN

    SET NOCOUNT ON;

    INSERT INTO audit.merge_log
    SELECT merge_datetime,
           full_olap_table_name,
           inserted_rows,
           updated_rows,
           deleted_rows
    FROM audit.merge_logView
    WHERE merge_datetime < DATEADD(DAY, -@daysToKeep, CONVERT(DATE, CURRENT_TIMESTAMP))
    ORDER BY merge_datetime,
	    full_olap_table_name;

    DELETE FROM audit.merge_log_details
    WHERE merge_datetime < DATEADD(DAY, -@daysToKeep, CONVERT(DATE, CURRENT_TIMESTAMP));

END;
GO

--EXEC audit.usp_compact_merge_log @daysToKeep = 7;
GO

/**
 * @table audit.EventLog
 * @description Log degli eventi (tabella master)

*/

--DROP TABLE IF EXISTS audit.EventLog;
GO

IF OBJECT_ID('audit.EventLog', 'U') IS NULL
BEGIN

    CREATE TABLE audit.EventLog
    (
	    -- Chiavi
	    PKEventLog					BIGINT NOT NULL IDENTITY(1, 1) CONSTRAINT PK_audit_EventLog PRIMARY KEY CLUSTERED,

	    -- Attributi
	    EventTimeStamp				DATETIME NOT NULL CONSTRAINT DFT_audit_EventLog_EventTimeStamp DEFAULT (CURRENT_TIMESTAMP),
	    IsElaborationStart			BIT NOT NULL CONSTRAINT DFT_audit_EventLog_IsElaborationStart DEFAULT (0),
	    PKEventSubElaboration		BIGINT,
	    LogMessage					NVARCHAR(255) NOT NULL,
	    NumberOfRows				INT,
	    TimeElapsedElaboration		INT,
	    TimeElapsedSubElaboration	INT,
	    TimeElapsedInstruction		INT
    );

    INSERT INTO audit.EventLog (LogMessage) VALUES ('audit.EventLog first record, inserted on ' + CONVERT(NVARCHAR(24), CURRENT_TIMESTAMP, 13));

END;
GO

/**
 * @table audit.EventSubElaboration
 * @description Log degli eventi (tabella dettaglio)

*/

--DROP TABLE IF EXISTS audit.EventSubElaboration;
GO

IF OBJECT_ID('audit.EventSubElaboration', 'U') IS NULL
BEGIN

    CREATE TABLE audit.EventSubElaboration
    (
	    -- Chiavi
	    PKEventSubElaboration	BIGINT NOT NULL IDENTITY(1, 1) CONSTRAINT PK_audit_EventSubElaboration PRIMARY KEY CLUSTERED,

	    -- Attributi
	    TimeStart				DATETIME NOT NULL CONSTRAINT DFT_audit_EventSubElaboration_TimeStart DEFAULT (CURRENT_TIMESTAMP)
    );

END;
GO

/**
 * @storedprocedure audit.usp_LogEvent
 * @description Scrittura di un log degli eventi

*/

CREATE OR ALTER PROCEDURE audit.usp_LogEvent
	@LogMessage				NVARCHAR(255),
	@PKEventSubElaboration	BIGINT OUTPUT,
	@IsElaborationStart		BIT = 0,
	@NumberOfRows			INT = 0
AS
BEGIN

    SET NOCOUNT ON;

    IF (@IsElaborationStart = 1 OR @PKEventSubElaboration IS NULL)
    BEGIN
	    IF (@LogMessage IS NULL)
	    BEGIN
		    SET @LogMessage = N'Inizio elaborazione ' + FORMAT(CURRENT_TIMESTAMP, N'dd/MM/yyyy hh:mm:ss');
	    END;
	    INSERT INTO audit.EventSubElaboration (TimeStart) VALUES (CURRENT_TIMESTAMP);
	    SET @PKEventSubElaboration = SCOPE_IDENTITY();
    END

    IF (@IsElaborationStart = 1)
	BEGIN
		INSERT INTO audit.EventLog (IsElaborationStart, PKEventSubElaboration, LogMessage) VALUES (1, @PKEventSubElaboration, @LogMessage);
	END;
    ELSE
	BEGIN
		WITH LastElaboration
		AS (
			SELECT TOP 1 EventTimeStamp FROM audit.EventLog WHERE IsElaborationStart = 1 ORDER BY PKEventLog DESC
		),
		LastSubElaboration
		AS (
			SELECT TOP 1 PKEventSubElaboration, TimeStart FROM audit.EventSubElaboration WHERE PKEventSubElaboration = @PKEventSubElaboration
		),
		LastEventLog
		AS (
			SELECT TOP 1 EventTimeStamp, PKEventSubElaboration FROM audit.EventLog ORDER BY PKEventLog DESC
		)
		INSERT INTO audit.EventLog (PKEventSubElaboration, LogMessage, NumberOfRows, TimeElapsedElaboration, TimeElapsedSubElaboration, TimeElapsedInstruction)
		SELECT
			@PKEventSubElaboration,
			@LogMessage AS LogMessage,
			@NumberOfRows AS NumberOfRows,
			DATEDIFF(ss, LE.EventTimeStamp, CURRENT_TIMESTAMP) AS TimeElapsedElaboration,
			DATEDIFF(ss, COALESCE(LSE.TimeStart, CURRENT_TIMESTAMP), CURRENT_TIMESTAMP) AS TimeElapsedSubElaboration,
			DATEDIFF(ss, LEL.EventTimeStamp, CURRENT_TIMESTAMP) AS TimeElapsedInstruction

		FROM LastElaboration LE
		CROSS JOIN LastEventLog LEL
		LEFT JOIN LastSubElaboration LSE ON LEL.PKEventSubElaboration = LSE.PKEventSubElaboration;
	END;
END;
GO

/**
 * @storedprocedure audit.usp_LastLog
 * @description Lettura dell'ultimo log degli eventi

*/

CREATE OR ALTER PROCEDURE audit.usp_LastLog
AS
BEGIN

    SET NOCOUNT ON;

    DECLARE @LastPKEventLog BIGINT;

    SELECT @LastPKEventLog = MAX(PKEventLog) FROM audit.EventLog (nolock) WHERE IsElaborationStart = 1;

    SELECT
	    EventTimeStamp,
	    LogMessage,
	    NumberOfRows,
	    CONVERT(NVARCHAR, DATEADD(ss, TimeElapsedInstruction, 0), 108) AS InstructionTime,
	    CONVERT(NVARCHAR, DATEADD(ss, TimeElapsedSubElaboration, 0), 108) AS SubElaborationTime,
	    CONVERT(NVARCHAR, DATEADD(ss, TimeElapsedElaboration, 0), 108) AS ElaborationTime
    FROM audit.EventLog (nolock)
    WHERE PKEventLog >= @LastPKEventLog
    ORDER BY PKEventLog DESC;

END;
GO

/**
 * @stored_procedure audit.usp_refresh_all_views
 * @description Aggiorna le views, mostrando eventuali errori

 * @source http://stackoverflow.com/questions/1177659/syntax-check-all-stored-procedures
*/

IF OBJECT_ID('audit.usp_refresh_all_views', 'P') IS NULL EXEC ('CREATE PROCEDURE audit.usp_refresh_all_views AS RETURN 0;');
GO

ALTER PROCEDURE audit.usp_refresh_all_views AS
BEGIN

	-- This sp will refresh all views in the catalog. 
	--     It enumerates all views, and runs sp_RefreshView for each of them

	DECLARE abc CURSOR FOR
	SELECT TABLE_SCHEMA + N'.' + TABLE_NAME AS ViewName
	FROM INFORMATION_SCHEMA.VIEWS
	ORDER BY TABLE_SCHEMA,
		TABLE_NAME;
	OPEN abc;

	DECLARE @viewName varchar(261);

	-- Build select string
	DECLARE @SQLString nvarchar(2048);

	FETCH NEXT FROM abc INTO @viewName;

	WHILE @@FETCH_STATUS = 0 
	BEGIN
		SET @SQLString = 'EXECUTE sp_RefreshView ''' + @viewName + '''';
		--PRINT @SQLString

		BEGIN TRY
			EXECUTE sys.sp_executesql @SQLString;

			--PRINT 'OK ==> ' + @SQLString;
		END TRY
		BEGIN CATCH
			IF (@@TRANCOUNT > 0) ROLLBACK;

			PRINT 'KO ==> ' + @SQLString;
		END CATCH

		FETCH NEXT FROM abc INTO @viewName;
	END;

	CLOSE abc;
	DEALLOCATE abc;

END;
GO

--EXEC audit.usp_refresh_all_views;
GO

/**
 * @function audit.ufn_TimestampToASCII
*/

CREATE OR ALTER FUNCTION audit.ufn_TimestampToASCII (
    @ts DATETIME = NULL
)
RETURNS NVARCHAR(40)
WITH SCHEMABINDING
AS
BEGIN
    DECLARE @ret NVARCHAR(40);

    SELECT @ret = REPLACE(LEFT(CONVERT(NVARCHAR(40), CONVERT(DATETIMEOFFSET, COALESCE(@ts, CURRENT_TIMESTAMP))), 19), N' ', N'T') + '.' + FORMAT(DATEPART(MILLISECOND, @ts), '000') + N'Z';

    RETURN @ret;
END;
GO

/**
 * @storedprocedure audit.usp_CreateScriptFromTableView
*/

CREATE OR ALTER PROCEDURE audit.usp_CreateScriptFromTableView (
    @schemaName sysname,
    @tableName sysname,
    @updatedatetimeColumn sysname = 'UpdateDatetime',
    @isDeletedColumn sysname = 'IsDeleted'
)
AS
BEGIN

    DECLARE @version VARCHAR(10) = '20260413.0';

    SET NOCOUNT ON;

    DECLARE @viewName sysname = CONCAT(@tableName, 'View');
    DECLARE @viewFullName sysname = CONCAT(@schemaName, '.', @viewName);

    IF OBJECT_ID(@viewFullName, 'V') IS NULL
    BEGIN
        RAISERROR('ERROR: view %s does not exist. Exiting', 16, 1, @viewFullName);
        RETURN;
    END;

    DROP TABLE IF EXISTS #DWHColumns;

    SELECT
        'HistoricalHashKey' AS ColumnName

    INTO #DWHColumns

    UNION ALL SELECT 'HistoricalHashKeyASCII'
    UNION ALL SELECT 'ChangeHashKey'
    UNION ALL SELECT 'ChangeHashKeyASCII'
    UNION ALL SELECT 'InsertDatetime'
    UNION ALL SELECT @updatedatetimeColumn
    UNION ALL SELECT @isDeletedColumn;

    DROP TABLE IF EXISTS #viewColumns;

    SELECT
        c.column_id,
        c.name AS ColumnName,
        ty.name AS DataType,
        c.max_length,
        c.precision,
        c.scale,
        c.is_nullable
    
    INTO #viewColumns
    FROM sys.views v
    INNER JOIN sys.schemas S ON S.schema_id = v.schema_id
        AND S.name = @schemaName
    INNER JOIN sys.columns c ON v.object_id = c.object_id
    INNER JOIN sys.types ty ON c.user_type_id = ty.user_type_id
    WHERE v.name = @viewName
    ORDER BY c.column_id;

    DECLARE @minDWHColumnID INT,
        @maxDWHColumnID INT,
        @changeHashKeyColumn NVARCHAR(128) = 'ChangeHashKey',
        @changeHashKeyColumnID INT;

    SELECT
        @minDWHColumnID = MIN(C.column_id),
        @maxDWHColumnID = MAX(C.column_id),
        @changeHashKeyColumnID = MAX(CASE WHEN C.ColumnName = @changeHashKeyColumn THEN C.column_id ELSE NULL END)

    FROM #viewColumns C
    INNER JOIN #DWHColumns DWHC ON DWHC.ColumnName = C.ColumnName;

    IF (@minDWHColumnID IS NULL)
    BEGIN
        RAISERROR('ERROR: no DWH columns in view %s. Exiting', 16, 1, @viewFullName);
        RETURN;
    END;

    IF (@changeHashKeyColumnID IS NULL)
    BEGIN
        RAISERROR('ERROR: no %s column in view %s. Exiting', 16, 1, @changeHashKeyColumn, @viewFullName);
        RETURN;
    END;

    DECLARE @targetTableSchema NVARCHAR(128) = @schemaName;
    DECLARE @targetTableName NVARCHAR(128) = @tableName;
    DECLARE @mergeSPName NVARCHAR(256) = 'usp_Merge_' + @tableName;

    DECLARE @SchemaAndName NVARCHAR(256) = @viewFullName;
    DECLARE @targetSchemaAndName NVARCHAR(256) = @targetTableSchema + '.' + @targetTableName;
    DECLARE @mergeSPSchemaAndName NVARCHAR(256) = @targetTableSchema + '.' + @mergeSPName;

    DECLARE @SQLScript NVARCHAR(MAX) = '';
    --DECLARE @ColumnDefsForTable NVARCHAR(MAX) = '';
    DECLARE @PKColumnsList NVARCHAR(MAX) = '';
    DECLARE @DWHColumnsListForUpdate NVARCHAR(MAX) = '';
    DECLARE @nonPKColumnsListForUpdate NVARCHAR(MAX) = '';
    DECLARE @PKColumnsListForLog NVARCHAR(MAX) = '';
    DECLARE @allColumnsList NVARCHAR(MAX) = '';
    DECLARE @joinCondition NVARCHAR(MAX) = '';
    DECLARE @firstPKColumn NVARCHAR(128);

    -- Genera le definizioni delle colonne per la tabella e le liste di colonne
    SELECT
        @allColumnsList = @allColumnsList + VC.ColumnName + ',',
        @firstPKColumn = CASE WHEN VC.column_id = 1 THEN VC.ColumnName ELSE @firstPKColumn END,
        @PKColumnsList = @PKColumnsList +
            CASE
                WHEN column_id < @minDWHColumnID THEN VC.ColumnName + ','
                ELSE ''
            END,
        @nonPKColumnsListForUpdate = @nonPKColumnsListForUpdate +
            CASE
                WHEN VC.column_id > @maxDWHColumnID THEN 'TGT.' + VC.ColumnName + ' = SRC.' + VC.ColumnName + ','
                ELSE ''
            END,
        @DWHColumnsListForUpdate = @DWHColumnsListForUpdate +
            CASE
                WHEN VC.column_id BETWEEN @minDWHColumnID AND @maxDWHColumnID AND (VC.ColumnName IN (@updatedatetimeColumn, @isDeletedColumn) OR LEFT(VC.ColumnName, LEN(@changeHashKeyColumn)) = @changeHashKeyColumn) THEN 'TGT.' + VC.ColumnName + ' = SRC.' + VC.ColumnName + ','
                ELSE ''
            END,
        @joinCondition = @joinCondition +
            CASE
                WHEN VC.column_id < @minDWHColumnID THEN ' SRC.' + VC.ColumnName + ' = TGT.' + VC.ColumnName + ' AND'
                ELSE ''
            END,
        @PKColumnsListForLog = @PKColumnsListForLog + CASE WHEN VC.column_id < @minDWHColumnID THEN ' + ''' + VC.ColumnName + ' = '' + CAST(COALESCE(inserted.' + VC.ColumnName + ', deleted.' + VC.ColumnName + ') AS NVARCHAR)' ELSE '' END

    FROM #viewColumns VC
    ORDER BY VC.column_id;

    SET @allColumnsList = LEFT(@allColumnsList, LEN(@allColumnsList) - 1); -- Rimuove la virgola finale
    SET @PKColumnsList = LEFT(@PKColumnsList, LEN(@PKColumnsList) - 1); -- Rimuove la virgola finale
    SET @nonPKColumnsListForUpdate = LEFT(@nonPKColumnsListForUpdate, LEN(@nonPKColumnsListForUpdate) - CASE WHEN LEN(@nonPKColumnsListForUpdate) = 0 THEN 0 ELSE 1 END); -- Rimuove la virgola finale
    SET @PKColumnsListForLog = RIGHT(@PKColumnsListForLog, LEN(@PKColumnsListForLog) - 2); -- Rimuove ', ' iniziale
    SET @joinCondition = LEFT(@joinCondition, LEN(@joinCondition) - 3); -- Rimuove ' AND' finale

    SET @SQLScript = '--DROP TABLE IF EXISTS ' + @targetSchemaAndName + ';
GO

IF OBJECT_ID(''' + @targetSchemaAndName + ''', ''U'') IS NULL
BEGIN
    SELECT TOP (0) * INTO ' + @targetSchemaAndName + ' FROM ' + @SchemaAndName + ';

    --ALTER TABLE ' + @targetSchemaAndName + ' ALTER COLUMN <nullable_column> <type> NOT NULL;

    ALTER TABLE ' + @targetSchemaAndName + ' ADD CONSTRAINT PK_' + @schemaName + '_' + @tableName + ' PRIMARY KEY CLUSTERED (' + @updatedatetimeColumn + ', ' + REPLACE(@PKColumnsList, ',', ', ') + ');

    CREATE UNIQUE NONCLUSTERED INDEX IX_' + @schemaName + '_' + @tableName + '_BusinessKey ON ' + @targetSchemaAndName + ' (' + REPLACE(@PKColumnsList, ',', ', ') + ');
    --CREATE UNIQUE NONCLUSTERED INDEX IX_' + @schemaName + '_' + @tableName + '_AlternateKey ON ' + @targetSchemaAndName + ' ();
END;
GO

CREATE OR ALTER PROCEDURE ' + @mergeSPSchemaAndName + '
AS
BEGIN
    SET NOCOUNT ON;

    MERGE INTO ' + @targetSchemaAndName + ' AS TGT
    USING ' + @SchemaAndName + ' AS SRC ON (
        ' + @joinCondition + '
    )

    WHEN MATCHED AND SRC.' + @changeHashKeyColumn + ' <> TGT.' + @changeHashKeyColumn + '
      THEN UPDATE SET ' + CASE WHEN LEN(@nonPKColumnsListForUpdate) = 0 THEN LEFT(REPLACE(@DWHColumnsListForUpdate, ',', ', '), LEN(REPLACE(@DWHColumnsListForUpdate, ',', ', ')) - 1) ELSE + REPLACE(@DWHColumnsListForUpdate, ',', ', ') + '
        ' + REPLACE(@nonPKColumnsListForUpdate, ',', ', ') END + '

    WHEN NOT MATCHED BY TARGET
      THEN INSERT (' + REPLACE(@allColumnsList, ',', ', ') + ')
        VALUES (' + REPLACE(@allColumnsList, ',', ', ') + ')

    WHEN NOT MATCHED BY SOURCE AND TGT.' + @isDeletedColumn + ' = CAST(0 AS BIT)
      THEN UPDATE SET TGT.' + @changeHashKeyColumn + ' = CONVERT(VARBINARY(32), 0),
        TGT.' + @updatedatetimeColumn + ' = CURRENT_TIMESTAMP,
        TGT.' + @isDeletedColumn + ' = CAST(1 AS BIT)
    
    OUTPUT
        CURRENT_TIMESTAMP AS merge_datetime,
        CASE WHEN Inserted.' + @isDeletedColumn + ' = CAST(1 AS BIT) THEN N''DELETE'' ELSE $action END AS merge_action,
        ''' + @targetSchemaAndName + ''' AS full_olap_table_name,
        ' + @PKColumnsListForLog + ' AS primary_key_description
    INTO audit.merge_log_details;

END
GO

EXEC ' + @mergeSPSchemaAndName + ';
GO
';

    SELECT @SQLScript AS GeneratedSyncScript;

    DROP TABLE #viewColumns;

    DROP TABLE IF EXISTS #DWHColumns;

END;
GO

CREATE OR ALTER VIEW audit.vDependencies
AS
SELECT DISTINCT
    dep_schema.name AS DependentViewSchema,
    v.name AS DependentView,
    ref_schema.name AS ReferencedTableSchema,
    ref_obj.name AS ReferencedTable

FROM sys.views v
JOIN sys.schemas dep_schema ON v.schema_id = dep_schema.schema_id
JOIN sys.sql_expression_dependencies d ON d.referencing_id = v.object_id
JOIN sys.objects ref_obj ON d.referenced_id = ref_obj.object_id
JOIN sys.schemas ref_schema ON ref_obj.schema_id = ref_schema.schema_id
WHERE ref_obj.type = 'U';
GO

/* audit: Fine */
