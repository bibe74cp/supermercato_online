-- =============================================================================
-- supermercato_online - full structure and data (T-SQL / SQL Server)
-- Converted from the MariaDB/MySQL dumps supermercato_online_*.sql
-- Requires SQL Server 2016 or later (DROP TABLE IF EXISTS)
--
-- Conversion notes:
--   * AUTO_INCREMENT            -> IDENTITY(1,1)
--   * bigint unsigned           -> bigint
--   * tinyint(1)                -> bit
--   * enum(...)                 -> nvarchar + CHECK constraint
--   * text                      -> nvarchar(max)
--   * varchar                   -> nvarchar (to keep utf8mb4 content)
--   * datetime / CURRENT_TIMESTAMP -> datetime2(0) / SYSDATETIME()
--   * ON UPDATE CASCADE         -> omitted: all referenced keys are IDENTITY
--                                  columns, which SQL Server can never update
--                                  (and it would cause multiple cascade paths)
-- =============================================================================

IF DB_ID(N'supermercato_online') IS NULL
    CREATE DATABASE [supermercato_online];
GO

USE [supermercato_online];
GO

-- -----------------------------------------------------------------------------
-- Drop existing tables (children first)
-- -----------------------------------------------------------------------------
DROP TABLE IF EXISTS [dbo].[spedizione];
DROP TABLE IF EXISTS [dbo].[pagamento];
DROP TABLE IF EXISTS [dbo].[dettaglio_ordine];
DROP TABLE IF EXISTS [dbo].[indirizzo_spedizione];
DROP TABLE IF EXISTS [dbo].[ordine];
DROP TABLE IF EXISTS [dbo].[corriere];
DROP TABLE IF EXISTS [dbo].[prodotto];
DROP TABLE IF EXISTS [dbo].[cliente];
GO

-- -----------------------------------------------------------------------------
-- Table structure
-- -----------------------------------------------------------------------------

CREATE TABLE [dbo].[cliente] (
    [id_cliente]         int           IDENTITY(1,1) NOT NULL,
    [nome]               nvarchar(50)  NOT NULL,
    [cognome]            nvarchar(50)  NOT NULL,
    [email]              nvarchar(100) NOT NULL,
    [data_registrazione] date          NOT NULL,
    CONSTRAINT [PK_cliente] PRIMARY KEY CLUSTERED ([id_cliente]),
    CONSTRAINT [UQ_cliente_email] UNIQUE ([email])
);
GO

CREATE TABLE [dbo].[prodotto] (
    [id_prodotto]          int            IDENTITY(1,1) NOT NULL,
    [nome]                 nvarchar(100)  NOT NULL,
    [descrizione]          nvarchar(max)  NULL,
    [prezzo_unitario]      decimal(10,2)  NOT NULL,
    [quantita_disponibile] int            NOT NULL CONSTRAINT [DF_prodotto_quantita_disponibile] DEFAULT (0),
    CONSTRAINT [PK_prodotto] PRIMARY KEY CLUSTERED ([id_prodotto])
);
GO

CREATE TABLE [dbo].[corriere] (
    [id_corriere] bigint         IDENTITY(1,1) NOT NULL,
    [nome]        nvarchar(100)  NOT NULL,
    [email]       nvarchar(100)  NULL,
    [sito_web]    nvarchar(150)  NULL,
    CONSTRAINT [PK_corriere] PRIMARY KEY CLUSTERED ([id_corriere])
);
GO

CREATE TABLE [dbo].[ordine] (
    [id_ordine]      int           IDENTITY(1,1) NOT NULL,
    [id_cliente]     int           NOT NULL,
    [data_creazione] datetime2(0)  NOT NULL CONSTRAINT [DF_ordine_data_creazione] DEFAULT (SYSDATETIME()),
    [stato]          nvarchar(20)  NOT NULL CONSTRAINT [DF_ordine_stato] DEFAULT (N'in preparazione'),
    [importo_totale] decimal(10,2) NOT NULL,
    CONSTRAINT [PK_ordine] PRIMARY KEY CLUSTERED ([id_ordine]),
    CONSTRAINT [CK_ordine_stato] CHECK ([stato] IN (N'in preparazione', N'spedito', N'consegnato', N'annullato')),
    CONSTRAINT [fk_ordine_cliente] FOREIGN KEY ([id_cliente])
        REFERENCES [dbo].[cliente] ([id_cliente]) ON DELETE NO ACTION
);
CREATE INDEX [fk_ordine_cliente] ON [dbo].[ordine] ([id_cliente]);
GO

CREATE TABLE [dbo].[indirizzo_spedizione] (
    [id_indirizzo]  bigint        IDENTITY(1,1) NOT NULL,
    [id_cliente]    int           NOT NULL,
    [via]           nvarchar(100) NOT NULL,
    [civico]        nvarchar(10)  NULL,
    [cap]           nvarchar(10)  NOT NULL,
    [citta]         nvarchar(100) NOT NULL,
    [provincia]     nvarchar(50)  NOT NULL,
    [paese]         nvarchar(50)  NOT NULL CONSTRAINT [DF_indirizzo_spedizione_paese] DEFAULT (N'Italia'),
    [note_consegna] nvarchar(255) NULL,
    [principale]    bit           NOT NULL CONSTRAINT [DF_indirizzo_spedizione_principale] DEFAULT (0),
    CONSTRAINT [PK_indirizzo_spedizione] PRIMARY KEY CLUSTERED ([id_indirizzo]),
    CONSTRAINT [fk_indirizzo_cliente] FOREIGN KEY ([id_cliente])
        REFERENCES [dbo].[cliente] ([id_cliente]) ON DELETE CASCADE
);
CREATE INDEX [fk_indirizzo_cliente] ON [dbo].[indirizzo_spedizione] ([id_cliente]);
GO

CREATE TABLE [dbo].[dettaglio_ordine] (
    [id_ordine]       int           NOT NULL,
    [id_prodotto]     int           NOT NULL,
    [quantita]        int           NOT NULL,
    [prezzo_unitario] decimal(10,2) NOT NULL,
    CONSTRAINT [PK_dettaglio_ordine] PRIMARY KEY CLUSTERED ([id_ordine], [id_prodotto]),
    CONSTRAINT [fk_dettaglio_ordine] FOREIGN KEY ([id_ordine])
        REFERENCES [dbo].[ordine] ([id_ordine]) ON DELETE CASCADE,
    CONSTRAINT [fk_dettaglio_prodotto] FOREIGN KEY ([id_prodotto])
        REFERENCES [dbo].[prodotto] ([id_prodotto]) ON DELETE NO ACTION
);
CREATE INDEX [fk_dettaglio_prodotto] ON [dbo].[dettaglio_ordine] ([id_prodotto]);
GO

CREATE TABLE [dbo].[pagamento] (
    [id_pagamento]     int           IDENTITY(1,1) NOT NULL,
    [id_ordine]        int           NOT NULL,
    [metodo_pagamento] nvarchar(20)  NOT NULL,
    [importo]          decimal(10,2) NOT NULL,
    [data_pagamento]   datetime2(0)  NOT NULL CONSTRAINT [DF_pagamento_data_pagamento] DEFAULT (SYSDATETIME()),
    [stato]            nvarchar(20)  NOT NULL CONSTRAINT [DF_pagamento_stato] DEFAULT (N'in attesa'),
    CONSTRAINT [PK_pagamento] PRIMARY KEY CLUSTERED ([id_pagamento]),
    CONSTRAINT [UQ_pagamento_id_ordine] UNIQUE ([id_ordine]),
    CONSTRAINT [CK_pagamento_metodo_pagamento] CHECK ([metodo_pagamento] IN (N'carta_credito', N'paypal', N'bonifico', N'altro')),
    CONSTRAINT [CK_pagamento_stato] CHECK ([stato] IN (N'in attesa', N'completato', N'rifiutato')),
    CONSTRAINT [fk_pagamento_ordine] FOREIGN KEY ([id_ordine])
        REFERENCES [dbo].[ordine] ([id_ordine]) ON DELETE CASCADE
);
GO

CREATE TABLE [dbo].[spedizione] (
    [id_spedizione]           bigint        IDENTITY(1,1) NOT NULL,
    [id_ordine]               int           NOT NULL,
    [id_indirizzo]            bigint        NULL,
    [codice_tracking]         nvarchar(50)  NULL,
    [data_spedizione]         datetime2(0)  NULL,
    [data_consegna_prevista]  date          NULL,
    [data_consegna_effettiva] date          NULL,
    [stato_spedizione]        nvarchar(20)  NOT NULL CONSTRAINT [DF_spedizione_stato_spedizione] DEFAULT (N'in preparazione'),
    [costo_spedizione]        decimal(10,2) NOT NULL CONSTRAINT [DF_spedizione_costo_spedizione] DEFAULT (0.00),
    CONSTRAINT [PK_spedizione] PRIMARY KEY CLUSTERED ([id_spedizione]),
    CONSTRAINT [CK_spedizione_stato_spedizione] CHECK ([stato_spedizione] IN (N'in preparazione', N'spedita', N'in transito', N'consegnata', N'ritardo', N'annullata')),
    CONSTRAINT [fk_spedizione_indirizzo] FOREIGN KEY ([id_indirizzo])
        REFERENCES [dbo].[indirizzo_spedizione] ([id_indirizzo]) ON DELETE SET NULL,
    CONSTRAINT [fk_spedizione_ordine] FOREIGN KEY ([id_ordine])
        REFERENCES [dbo].[ordine] ([id_ordine]) ON DELETE CASCADE
);
CREATE INDEX [fk_spedizione_ordine] ON [dbo].[spedizione] ([id_ordine]);
CREATE INDEX [fk_spedizione_indirizzo] ON [dbo].[spedizione] ([id_indirizzo]);
GO

-- -----------------------------------------------------------------------------
-- Data
-- -----------------------------------------------------------------------------

SET IDENTITY_INSERT [dbo].[cliente] ON;
INSERT INTO [dbo].[cliente] ([id_cliente], [nome], [cognome], [email], [data_registrazione]) VALUES
    (1, N'Andrea', N'Bianchi', N'andrea.bianchi@email.com', '2025-11-29'),
    (2, N'Mario',  N'Rossi',   N'mario.rossi@email.com',    '2025-11-29');
SET IDENTITY_INSERT [dbo].[cliente] OFF;
GO

SET IDENTITY_INSERT [dbo].[prodotto] ON;
INSERT INTO [dbo].[prodotto] ([id_prodotto], [nome], [descrizione], [prezzo_unitario], [quantita_disponibile]) VALUES
    (1, N'Cornetti',            N'Cornetti alla crema',      1.50, 100),
    (2, N'Brioche',             N'Brioche al cioccolato',    1.70,  80),
    (3, N'Cappuccino',          N'Cappuccino fresco',        2.00,  50),
    (4, N'Pane tostato',        N'Fette di pane tostato',    1.20,  60),
    (5, N'Marmellata',          N'Marmellata di arancia',    3.50,  40),
    (6, N'Caffè espresso',      N'Caffè espresso italiano',  1.00, 200),
    (7, N'Spremuta d''arancia', N'Spremuta di arance fresch', 4.00, 150);
SET IDENTITY_INSERT [dbo].[prodotto] OFF;
GO

-- corriere: no data in the source dump

SET IDENTITY_INSERT [dbo].[ordine] ON;
INSERT INTO [dbo].[ordine] ([id_ordine], [id_cliente], [data_creazione], [stato], [importo_totale]) VALUES
    (1, 1, '2025-12-02 11:42:53', N'in preparazione', 0.00),
    (2, 1, '2025-12-02 11:42:53', N'in preparazione', 0.00),
    (3, 2, '2025-12-02 11:42:53', N'in preparazione', 0.00),
    (4, 2, '2025-12-02 11:42:53', N'in preparazione', 0.00);
SET IDENTITY_INSERT [dbo].[ordine] OFF;
GO

SET IDENTITY_INSERT [dbo].[indirizzo_spedizione] ON;
INSERT INTO [dbo].[indirizzo_spedizione] ([id_indirizzo], [id_cliente], [via], [civico], [cap], [citta], [provincia], [paese], [note_consegna], [principale]) VALUES
    (1, 1, N'Via Roma',     N'10', N'00100', N'Roma',   N'RM', N'Italia', N'Suonare al campanello', 1),
    (2, 2, N'Corso Milano', N'25', N'20100', N'Milano', N'MI', N'Italia', NULL,                     1);
SET IDENTITY_INSERT [dbo].[indirizzo_spedizione] OFF;
GO

INSERT INTO [dbo].[dettaglio_ordine] ([id_ordine], [id_prodotto], [quantita], [prezzo_unitario]) VALUES
    (1, 1, 2, 1.50),
    (1, 3, 1, 2.00),
    (2, 2, 1, 1.70),
    (2, 5, 1, 3.50),
    (3, 1, 1, 1.50),
    (3, 6, 2, 1.00),
    (4, 3, 1, 2.00),
    (4, 4, 2, 1.20);
GO

SET IDENTITY_INSERT [dbo].[pagamento] ON;
INSERT INTO [dbo].[pagamento] ([id_pagamento], [id_ordine], [metodo_pagamento], [importo], [data_pagamento], [stato]) VALUES
    (1, 1, N'carta_credito', 5.00, '2025-12-02 11:42:53', N'completato'),
    (2, 2, N'paypal',        5.20, '2025-12-02 11:42:53', N'completato'),
    (3, 3, N'carta_credito', 3.50, '2025-12-02 11:42:53', N'in attesa'),
    (4, 4, N'paypal',        4.40, '2025-12-02 11:42:53', N'in attesa');
SET IDENTITY_INSERT [dbo].[pagamento] OFF;
GO

SET IDENTITY_INSERT [dbo].[spedizione] ON;
INSERT INTO [dbo].[spedizione] ([id_spedizione], [id_ordine], [id_indirizzo], [codice_tracking], [data_spedizione], [data_consegna_prevista], [data_consegna_effettiva], [stato_spedizione], [costo_spedizione]) VALUES
    (1, 1, 1, N'TRK001', '2025-11-30 09:00:00', NULL, NULL, N'in preparazione', 2.50),
    (2, 2, 1, N'TRK002', '2025-12-01 10:00:00', NULL, NULL, N'in preparazione', 2.50),
    (3, 3, 2, N'TRK003', '2025-11-30 12:00:00', NULL, NULL, N'in preparazione', 3.00),
    (4, 4, 2, N'TRK004', '2025-12-01 14:00:00', NULL, NULL, N'in preparazione', 3.00);
SET IDENTITY_INSERT [dbo].[spedizione] OFF;
GO
