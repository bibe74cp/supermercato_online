/**
 * @table Fact.OrdiniDettaglio
 
 * @depends Dim.Cliente
 * @depends Dim.Prodotto
*/

IF OBJECT_ID('dbo.seq_Fact_OrdiniDettaglio', 'SO') IS NULL
BEGIN

    CREATE SEQUENCE dbo.seq_Fact_OrdiniDettaglio START WITH 1;

END;
GO

CREATE OR ALTER VIEW Fact.OrdiniDettaglioView
AS
WITH data_creazione_id_prodotto
AS (
    SELECT DISTINCT
        O.data_creazione,
        DO.id_prodotto
    FROM supermercato_online.dbo.dettaglio_ordine DO
    INNER JOIN supermercato_online.dbo.ordine O ON O.id_ordine = DO.id_ordine
),
data_creazione_id_prodotto_costo_unitario
AS (
    SELECT
        DCIP.data_creazione,
        DCIP.id_prodotto,
        CAP.costo_acquisto,
        ROW_NUMBER() OVER (PARTITION BY DCIP.data_creazione, CAP.id_prodotto ORDER BY CAP.valido_dal DESC) AS rn

    FROM data_creazione_id_prodotto DCIP
    INNER JOIN dbo.costo_acquisto_prodotti CAP ON CAP.id_prodotto = DCIP.id_prodotto
        AND CAP.valido_dal <= DCIP.data_creazione
)
SELECT
    DO.id_ordine AS OrdineNumero,
    P.ProdottoKey,

	-- Campi per data warehouse
	CONVERT(VARBINARY(32), HASHBYTES('SHA2_256', CONCAT(
        DO.id_ordine,
        P.ProdottoKey,
		' '
	))) AS HistoricalHashKey,
	CONVERT(VARBINARY(32), HASHBYTES('SHA2_256', CONCAT(
        C.ClienteKey,
        O.data_creazione,
        O.stato,
        DO.prezzo_unitario,
        DO.quantita,
        DCIPCU.costo_acquisto,
		' '
	))) AS ChangeHashKey,
    CURRENT_TIMESTAMP AS InsertDatetime,
    CURRENT_TIMESTAMP AS UpdateDatetime,
    CAST(0 AS BIT) AS IsDeleted,
	
	-- Attributi
    C.ClienteKey,
    O.data_creazione AS DataOrdine,
    O.stato AS StatoOrdine,

    -- Misure
    DO.prezzo_unitario * DO.quantita AS ImportoRicavo,
    DCIPCU.costo_acquisto * DO.quantita AS ImportoCosto

FROM supermercato_online.dbo.dettaglio_ordine DO
INNER JOIN supermercato_online.dbo.ordine O ON O.id_ordine = DO.id_ordine
INNER JOIN Dim.Cliente C ON C.ClienteID = O.id_cliente
    AND C.IsDeleted = CAST(0 AS BIT)
INNER JOIN Dim.Prodotto P ON P.ProdottoID = DO.id_prodotto
    AND P.IsDeleted = CAST(0 AS BIT)
LEFT JOIN data_creazione_id_prodotto_costo_unitario DCIPCU ON DCIPCU.data_creazione = O.data_creazione AND DCIPCU.id_prodotto = DO.id_prodotto
    AND DCIPCU.rn = 1;
GO

--EXEC audit.usp_CreateScriptFromTableView @schemaName = 'Fact', @tableName = 'OrdiniDettaglio';
GO

DROP TABLE IF EXISTS Fact.OrdiniDettaglio;
GO

IF OBJECT_ID('Fact.OrdiniDettaglio', 'U') IS NULL
BEGIN

    SELECT TOP (0) 0 AS OrdiniDettaglioKey, * INTO Fact.OrdiniDettaglio FROM Fact.OrdiniDettaglioView;

    --ALTER TABLE Fact.OrdiniDettaglio ALTER COLUMN <nullable_column> <type> NOT NULL;

    ALTER TABLE Fact.OrdiniDettaglio ADD CONSTRAINT DFT_Fact_OrdiniDettaglio_OrdiniDettaglioKey DEFAULT (NEXT VALUE FOR dbo.seq_Fact_OrdiniDettaglio) FOR OrdiniDettaglioKey;

    ALTER TABLE Fact.OrdiniDettaglio ADD CONSTRAINT PK_Fact_OrdiniDettaglio PRIMARY KEY CLUSTERED (OrdiniDettaglioKey);

    CREATE UNIQUE NONCLUSTERED INDEX IX_Fact_OrdiniDettaglio_BusinessKey ON Fact.OrdiniDettaglio (OrdineNumero, ProdottoKey);
    --CREATE UNIQUE NONCLUSTERED INDEX IX_Fact_OrdiniDettaglio_AlternateKey ON Fact.OrdiniDettaglio ();

    ALTER TABLE Fact.OrdiniDettaglio ADD CONSTRAINT FK_Fact_OrdiniDettaglio_ProdottoKey FOREIGN KEY (ProdottoKey) REFERENCES Dim.Prodotto (ProdottoKey);
    ALTER TABLE Fact.OrdiniDettaglio ADD CONSTRAINT FK_Fact_OrdiniDettaglio_ClienteKey FOREIGN KEY (ClienteKey) REFERENCES Dim.Cliente (ClienteKey);

END;
GO

CREATE OR ALTER PROCEDURE Fact.usp_Merge_OrdiniDettaglio
AS
BEGIN
    SET NOCOUNT ON;

    MERGE INTO Fact.OrdiniDettaglio AS TGT
    USING Fact.OrdiniDettaglioView AS SRC ON (
         SRC.OrdineNumero = TGT.OrdineNumero AND SRC.ProdottoKey = TGT.ProdottoKey 
    )

    WHEN MATCHED AND SRC.ChangeHashKey <> TGT.ChangeHashKey
      THEN UPDATE SET TGT.ChangeHashKey = SRC.ChangeHashKey, TGT.UpdateDatetime = SRC.UpdateDatetime, TGT.IsDeleted = SRC.IsDeleted, 
        TGT.ClienteKey = SRC.ClienteKey, TGT.DataOrdine = SRC.DataOrdine, TGT.StatoOrdine = SRC.StatoOrdine, TGT.ImportoRicavo = SRC.ImportoRicavo, TGT.ImportoCosto = SRC.ImportoCosto

    WHEN NOT MATCHED BY TARGET
      THEN INSERT (OrdineNumero, ProdottoKey, HistoricalHashKey, ChangeHashKey, InsertDatetime, UpdateDatetime, IsDeleted, ClienteKey, DataOrdine, StatoOrdine, ImportoRicavo, ImportoCosto)
        VALUES (OrdineNumero, ProdottoKey, HistoricalHashKey, ChangeHashKey, InsertDatetime, UpdateDatetime, IsDeleted, ClienteKey, DataOrdine, StatoOrdine, ImportoRicavo, ImportoCosto)

    WHEN NOT MATCHED BY SOURCE AND TGT.IsDeleted = CAST(0 AS BIT)
      THEN UPDATE SET TGT.ChangeHashKey = CONVERT(VARBINARY(32), 0),
        TGT.UpdateDatetime = CURRENT_TIMESTAMP,
        TGT.IsDeleted = CAST(1 AS BIT)
    
    OUTPUT
        CURRENT_TIMESTAMP AS merge_datetime,
        CASE WHEN Inserted.IsDeleted = CAST(1 AS BIT) THEN N'DELETE' ELSE $action END AS merge_action,
        'Fact.OrdiniDettaglio' AS full_olap_table_name,
        'OrdineNumero = ' + CAST(COALESCE(inserted.OrdineNumero, deleted.OrdineNumero) AS NVARCHAR)
            + ', ProdottoKey = ' + CAST(COALESCE(inserted.ProdottoKey, deleted.ProdottoKey) AS NVARCHAR) AS primary_key_description
    INTO audit.merge_log_details;

END
GO

EXEC Fact.usp_Merge_OrdiniDettaglio;
GO
