/**
 * @view vPOWERBI.Prodotto
*/

CREATE OR ALTER VIEW vPOWERBI.Prodotto
AS
SELECT
    P.ProdottoKey,
    P.ProdottoID AS [ID prodotto],
    P.ProdottoNome AS [Nome prodotto],
    P.ProdottoDescrizione AS [Descrizione prodotto],
    P.PrezzoUnitario AS [Prezzo unitario],
    P.Categoria AS [Categoria prodotto]

FROM Dim.Prodotto P
WHERE P.IsDeleted = CAST(0 AS BIT);
GO

/**
 * @view vPOWERBI.Cliente
*/

CREATE OR ALTER VIEW vPOWERBI.Cliente
AS
SELECT
    C.ClienteKey,
    C.ClienteID AS [ID Cliente],
    C.ClienteDescrizione AS [Descrizione Cliente],
    C.Email,
    C.DataRegistrazione AS [Data registrazione],
    C.Indirizzo,
    C.CAP,
    C.Citta,
    C.Provincia,
    C.Nazione,
    CI.Latitudine,
    CI.Longitudine

FROM Dim.Cliente C
LEFT JOIN dbo.Citta CI ON CI.Nome = C.Citta
WHERE C.IsDeleted = CAST(0 AS BIT);
GO

/**
 * @view vPOWERBI.OrdiniDettaglio
*/

CREATE OR ALTER VIEW vPOWERBI.OrdiniDettaglio
AS
SELECT
    --OD.OrdiniDettaglioKey,
    OD.OrdineNumero AS [Numero ordine],
    OD.ProdottoKey,
    OD.ClienteKey,
    OD.DataOrdine AS [Data ordine],
    OD.StatoOrdine AS [Stato ordine],
    OD.ImportoRicavo AS [Importo ricavo],
    OD.ImportoCosto AS [Importo costo]

FROM Fact.OrdiniDettaglio OD
WHERE OD.IsDeleted = CAST(0 AS BIT);
GO
