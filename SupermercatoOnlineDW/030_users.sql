IF USER_ID('dw_reader') IS NULL
BEGIN

    CREATE USER dw_reader FOR LOGIN dw_reader;

    GRANT SELECT ON SCHEMA :: vPOWERBI TO dw_reader;

END;
GO

IF USER_ID('dw_corso') IS NULL
BEGIN

    CREATE USER dw_corso FOR LOGIN dw_corso;

    GRANT SELECT ON SCHEMA :: vPOWERBI TO dw_corso;

END;
GO
