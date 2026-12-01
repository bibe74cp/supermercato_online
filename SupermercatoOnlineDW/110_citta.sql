-- Creazione tabella
CREATE TABLE dbo.Citta
(
    Id INT IDENTITY(1,1) PRIMARY KEY,
    Nome NVARCHAR(50) NOT NULL,
    Latitudine DECIMAL(9,6) NOT NULL,
    Longitudine DECIMAL(9,6) NOT NULL
);

-- Inserimento dati
INSERT INTO dbo.Citta (Nome, Latitudine, Longitudine)
VALUES
    ('Milano',   45.464200,  9.190000),
    ('Roma',     41.902800, 12.496400),
    ('Napoli',   40.851800, 14.268100),
    ('Bologna',  44.494900, 11.342600),
    ('Firenze',  43.769600, 11.255800),
    ('Palermo',  38.115700, 13.361500),
    ('Cagliari', 39.223800,  9.121700),
    ('Genova',   44.405600,  8.946300),
    ('Verona',   45.438400, 10.991600),
    ('Bari',     41.117100, 16.871900);
GO
