/**
 * @table Dim.Prodotto
*/

IF OBJECT_ID('dbo.seq_Dim_Prodotto', 'SO') IS NULL
BEGIN

    CREATE SEQUENCE dbo.seq_Dim_Prodotto START WITH 1;

END;
GO

CREATE OR ALTER VIEW Dim.ProdottoView
AS
SELECT
    0+P.id_prodotto AS ProdottoID,

	-- Campi per data warehouse
	CONVERT(VARBINARY(32), HASHBYTES('SHA2_256', CONCAT(
        P.id_prodotto,
		' '
	))) AS HistoricalHashKey,
	CONVERT(VARBINARY(32), HASHBYTES('SHA2_256', CONCAT(
        P.nome,
        P.descrizione,
        P.prezzo_unitario,
        P.quantita_disponibile,
        PC.categoria,
		' '
	))) AS ChangeHashKey,
    CURRENT_TIMESTAMP AS InsertDatetime,
    CURRENT_TIMESTAMP AS UpdateDatetime,
    CAST(0 AS BIT) AS IsDeleted,
	
	-- Attributi
    P.nome AS ProdottoNome,
    P.descrizione AS ProdottoDescrizione,
    P.prezzo_unitario AS PrezzoUnitario,
    COALESCE(PC.categoria, '<???>') AS Categoria

FROM supermercato_online.dbo.prodotto P
LEFT JOIN dbo.prodotto_categorie PC ON PC.id_prodotto = P.id_prodotto;
GO

--EXEC audit.usp_CreateScriptFromTableView @schemaName = 'Dim', @tableName = 'Prodotto';
GO

--DROP TABLE IF EXISTS Dim.Prodotto;
GO

IF OBJECT_ID('Dim.Prodotto', 'U') IS NULL
BEGIN
    SELECT TOP (0) 0 AS ProdottoKey, * INTO Dim.Prodotto FROM Dim.ProdottoView;

    --ALTER TABLE Dim.Prodotto ALTER COLUMN <nullable_column> <type> NOT NULL;

    ALTER TABLE Dim.Prodotto ADD CONSTRAINT DFT_Dim_Prodotto_ProdottoKey DEFAULT (NEXT VALUE FOR dbo.seq_Dim_Prodotto) FOR ProdottoKey;

    ALTER TABLE Dim.Prodotto ADD CONSTRAINT PK_Dim_Prodotto PRIMARY KEY CLUSTERED (ProdottoKey);

    CREATE UNIQUE NONCLUSTERED INDEX IX_Dim_Prodotto_BusinessKey ON Dim.Prodotto (ProdottoID);
    --CREATE UNIQUE NONCLUSTERED INDEX IX_Dim_Prodotto_AlternateKey ON Dim.Prodotto ();
END;
GO

CREATE OR ALTER PROCEDURE Dim.usp_Merge_Prodotto
AS
BEGIN
    SET NOCOUNT ON;

    MERGE INTO Dim.Prodotto AS TGT
    USING Dim.ProdottoView AS SRC ON (
         SRC.ProdottoID = TGT.ProdottoID 
    )

    WHEN MATCHED AND SRC.ChangeHashKey <> TGT.ChangeHashKey
      THEN UPDATE SET TGT.ChangeHashKey = SRC.ChangeHashKey, TGT.UpdateDatetime = SRC.UpdateDatetime, TGT.IsDeleted = SRC.IsDeleted, 
        TGT.ProdottoNome = SRC.ProdottoNome, TGT.ProdottoDescrizione = SRC.ProdottoDescrizione, TGT.PrezzoUnitario = SRC.PrezzoUnitario, TGT.Categoria = SRC.Categoria

    WHEN NOT MATCHED BY TARGET
      THEN INSERT (ProdottoID, HistoricalHashKey, ChangeHashKey, InsertDatetime, UpdateDatetime, IsDeleted, ProdottoNome, ProdottoDescrizione, PrezzoUnitario, Categoria)
        VALUES (ProdottoID, HistoricalHashKey, ChangeHashKey, InsertDatetime, UpdateDatetime, IsDeleted, ProdottoNome, ProdottoDescrizione, PrezzoUnitario, Categoria)

    WHEN NOT MATCHED BY SOURCE AND TGT.IsDeleted = CAST(0 AS BIT)
      THEN UPDATE SET TGT.ChangeHashKey = CONVERT(VARBINARY(32), 0),
        TGT.UpdateDatetime = CURRENT_TIMESTAMP,
        TGT.IsDeleted = CAST(1 AS BIT)
    
    OUTPUT
        CURRENT_TIMESTAMP AS merge_datetime,
        CASE WHEN Inserted.IsDeleted = CAST(1 AS BIT) THEN N'DELETE' ELSE $action END AS merge_action,
        'Dim.Prodotto' AS full_olap_table_name,
        'ProdottoID = ' + CAST(COALESCE(inserted.ProdottoID, deleted.ProdottoID) AS NVARCHAR) AS primary_key_description
    INTO audit.merge_log_details;

END
GO

EXEC Dim.usp_Merge_Prodotto;
GO

/**
 * @table Dim.Cliente
*/

IF OBJECT_ID('dbo.seq_Dim_Cliente', 'SO') IS NULL
BEGIN

    CREATE SEQUENCE dbo.seq_Dim_Cliente START WITH 1;

END;
GO

CREATE OR ALTER VIEW Dim.ClienteView
AS
SELECT
    0+C.id_cliente AS ClienteID,

	-- Campi per data warehouse
	CONVERT(VARBINARY(32), HASHBYTES('SHA2_256', CONCAT(
        C.id_cliente,
		' '
	))) AS HistoricalHashKey,
	CONVERT(VARBINARY(32), HASHBYTES('SHA2_256', CONCAT(
        C.nome,
        C.cognome,
        C.email,
        C.data_registrazione,
		' '
	))) AS ChangeHashKey,
    CURRENT_TIMESTAMP AS InsertDatetime,
    CURRENT_TIMESTAMP AS UpdateDatetime,
    CAST(0 AS BIT) AS IsDeleted,
	
	-- Attributi
    C.nome AS Nome,
    C.cognome AS Cognome,
    CONCAT(C.nome, ' ', C.cognome) AS ClienteDescrizione,
    C.email AS Email,
    C.data_registrazione AS DataRegistrazione,
    CONCAT(I.via, ' ', I.civico) AS Indirizzo,
    I.cap AS CAP,
    I.citta AS Citta,
    I.provincia AS Provincia,
    I.paese AS Nazione

FROM supermercato_online.dbo.cliente C
LEFT JOIN supermercato_online.dbo.indirizzo_spedizione I ON I.id_cliente = C.id_cliente
    AND I.principale = CAST(1 AS BIT);
GO

--EXEC audit.usp_CreateScriptFromTableView @schemaName = 'Dim', @tableName = 'Cliente';
GO

--DROP TABLE IF EXISTS Dim.Cliente;
GO

IF OBJECT_ID('Dim.Cliente', 'U') IS NULL
BEGIN
    SELECT TOP (0) 0 AS ClienteKey, * INTO Dim.Cliente FROM Dim.ClienteView;

    --ALTER TABLE Dim.Cliente ALTER COLUMN <nullable_column> <type> NOT NULL;

    ALTER TABLE Dim.Cliente ADD CONSTRAINT DFT_Dim_Cliente_ClienteKey DEFAULT (NEXT VALUE FOR dbo.seq_Dim_Cliente) FOR ClienteKey;

    ALTER TABLE Dim.Cliente ADD CONSTRAINT PK_Dim_Cliente PRIMARY KEY CLUSTERED (ClienteKey);

    CREATE UNIQUE NONCLUSTERED INDEX IX_Dim_Cliente_BusinessKey ON Dim.Cliente (ClienteID);
    --CREATE UNIQUE NONCLUSTERED INDEX IX_Dim_Cliente_AlternateKey ON Dim.Cliente ();
END;
GO

CREATE OR ALTER PROCEDURE Dim.usp_Merge_Cliente
AS
BEGIN
    SET NOCOUNT ON;

    MERGE INTO Dim.Cliente AS TGT
    USING Dim.ClienteView AS SRC ON (
         SRC.ClienteID = TGT.ClienteID 
    )

    WHEN MATCHED AND SRC.ChangeHashKey <> TGT.ChangeHashKey
      THEN UPDATE SET TGT.ChangeHashKey = SRC.ChangeHashKey, TGT.UpdateDatetime = SRC.UpdateDatetime, TGT.IsDeleted = SRC.IsDeleted, 
        TGT.Nome = SRC.Nome, TGT.Cognome = SRC.Cognome, TGT.ClienteDescrizione = SRC.ClienteDescrizione, TGT.Email = SRC.Email, TGT.DataRegistrazione = SRC.DataRegistrazione, TGT.Indirizzo = SRC.Indirizzo, TGT.CAP = SRC.CAP, TGT.Citta = SRC.Citta, TGT.Provincia = SRC.Provincia, TGT.Nazione = SRC.Nazione

    WHEN NOT MATCHED BY TARGET
      THEN INSERT (ClienteID, HistoricalHashKey, ChangeHashKey, InsertDatetime, UpdateDatetime, IsDeleted, Nome, Cognome, ClienteDescrizione, Email, DataRegistrazione, Indirizzo, CAP, Citta, Provincia, Nazione)
        VALUES (ClienteID, HistoricalHashKey, ChangeHashKey, InsertDatetime, UpdateDatetime, IsDeleted, Nome, Cognome, ClienteDescrizione, Email, DataRegistrazione, Indirizzo, CAP, Citta, Provincia, Nazione)

    WHEN NOT MATCHED BY SOURCE AND TGT.IsDeleted = CAST(0 AS BIT)
      THEN UPDATE SET TGT.ChangeHashKey = CONVERT(VARBINARY(32), 0),
        TGT.UpdateDatetime = CURRENT_TIMESTAMP,
        TGT.IsDeleted = CAST(1 AS BIT)
    
    OUTPUT
        CURRENT_TIMESTAMP AS merge_datetime,
        CASE WHEN Inserted.IsDeleted = CAST(1 AS BIT) THEN N'DELETE' ELSE $action END AS merge_action,
        'Dim.Cliente' AS full_olap_table_name,
        'ClienteID = ' + CAST(COALESCE(inserted.ClienteID, deleted.ClienteID) AS NVARCHAR) AS primary_key_description
    INTO audit.merge_log_details;

END
GO

EXEC Dim.usp_Merge_Cliente;
GO
