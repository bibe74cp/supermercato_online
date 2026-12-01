-- Dati di demo per il database `supermercato_online` (portale di statistiche) - versione T-SQL (SQL Server)
-- Traduzione di supermercato_online_dati_demo.sql (MariaDB/MySQL)
--
--   * 10 clienti, ciascuno con 1 o 2 indirizzi di spedizione in Italia
--   * 100 prodotti in 10 categorie (la categoria e' il prefisso di `descrizione`, prima di " - ")
--   * 1000 ordini con data_creazione tra il 2025-01-01 e il 2026-10-31, con relativi
--     dettaglio_ordine, pagamento e spedizione (uno per ordine)
--
-- Lo script AGGIUNGE righe senza toccare quelle esistenti: gli id nuovi partono dal MAX(id) corrente.
-- E' deterministico (i valori "casuali" derivano da MD5 dell'indice), quindi rieseguendolo su un
-- database pulito si ottengono sempre gli stessi dati. Non rieseguirlo sullo stesso database:
-- fallirebbe sul vincolo UNIQUE dell'email dei clienti.
--
-- Richiede le tabelle create da supermercato_online_full_T-SQL.sql (SQL Server 2016 o successivo).
--
-- Forma dei dati (utile per i grafici):
--   * volume ordini in leggera crescita nel tempo, con picco serale
--   * i clienti con id piu' basso ordinano di piu'; i clienti registrati nel 2025 ordinano solo dopo la registrazione
--   * alcuni prodotti sono molto piu' venduti di altri
--   * importo_totale = somma delle righe (come pagamento.importo); la spedizione e' gratuita da 40 EUR
--   * ~4% di ordini annullati, ~12% di consegne in ritardo; gli ordini degli ultimi 3 giorni sono "spedito"
--
-- Note di conversione:
--   * le variabili T-SQL non sopravvivono a GO: dopo USE tutto lo script e' un unico batch
--   * MD5(x) -> HASHBYTES('MD5', x); CONV(SUBSTR(md5, 1, 8), 16, 10) -> i primi 4 byte dell'hash come intero senza segno
--   * tabelle temporanee -> #tabelle; INSERT IGNORE -> ROW_NUMBER() per scartare i prodotti ripetuti
--     nello stesso ordine (si tiene la prima riga); LEAST/IF/DATE_ADD -> CASE/DATEADD
--   * gli id espliciti di cliente, prodotto e ordine richiedono SET IDENTITY_INSERT

USE [supermercato_online];
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRANSACTION;

DECLARE @c0 int = (SELECT COALESCE(MAX(id_cliente), 0) FROM dbo.cliente);
DECLARE @p0 int = (SELECT COALESCE(MAX(id_prodotto), 0) FROM dbo.prodotto);
DECLARE @o0 int = (SELECT COALESCE(MAX(id_ordine), 0) FROM dbo.ordine);

-- ---------------------------------------------------------------------------
-- Clienti
-- ---------------------------------------------------------------------------
SET IDENTITY_INSERT dbo.cliente ON;

INSERT INTO dbo.cliente (id_cliente, nome, cognome, email, data_registrazione) VALUES
  (@c0 + 1,  N'Giulia',    N'Ferrari',  N'giulia.ferrari@email.com',    '2024-09-14'),
  (@c0 + 2,  N'Luca',      N'Romano',   N'luca.romano@email.com',       '2024-10-02'),
  (@c0 + 3,  N'Chiara',    N'Esposito', N'chiara.esposito@email.com',   '2024-11-21'),
  (@c0 + 4,  N'Matteo',    N'Colombo',  N'matteo.colombo@email.com',    '2024-12-05'),
  (@c0 + 5,  N'Francesca', N'Ricci',    N'francesca.ricci@email.com',   '2024-12-28'),
  (@c0 + 6,  N'Davide',    N'Marino',   N'davide.marino@email.com',     '2025-03-10'),
  (@c0 + 7,  N'Sara',      N'Greco',    N'sara.greco@email.com',        '2025-06-21'),
  (@c0 + 8,  N'Stefano',   N'Bruno',    N'stefano.bruno@email.com',     '2025-09-05'),
  (@c0 + 9,  N'Elena',     N'Gallo',    N'elena.gallo@email.com',       '2024-08-19'),
  (@c0 + 10, N'Paolo',     N'Conti',    N'paolo.conti@email.com',       '2024-07-30');

SET IDENTITY_INSERT dbo.cliente OFF;

-- ---------------------------------------------------------------------------
-- Indirizzi di spedizione (il primo di ogni cliente e' quello principale)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.indirizzo_spedizione (id_cliente, via, civico, cap, citta, provincia, paese, note_consegna, principale) VALUES
  (@c0 + 1,  N'Via Torino',                N'45',  N'20123', N'Milano',   N'MI', N'Italia', N'Citofono Ferrari, 3 piano',       1),
  (@c0 + 1,  N'Via Garibaldi',             N'12',  N'10122', N'Torino',   N'TO', N'Italia', N'Consegnare in portineria',        0),
  (@c0 + 2,  N'Via Appia Nuova',           N'210', N'00183', N'Roma',     N'RM', N'Italia', NULL,                               1),
  (@c0 + 3,  N'Via Toledo',                N'156', N'80134', N'Napoli',   N'NA', N'Italia', N'Suonare due volte',               1),
  (@c0 + 3,  N'Via Posillipo',             N'33',  N'80123', N'Napoli',   N'NA', N'Italia', NULL,                               0),
  (@c0 + 4,  N'Via Indipendenza',          N'8',   N'40121', N'Bologna',  N'BO', N'Italia', N'Lasciare al vicino se assente',   1),
  (@c0 + 5,  N'Via dei Calzaiuoli',        N'20',  N'50122', N'Firenze',  N'FI', N'Italia', NULL,                               1),
  (@c0 + 5,  N'Via Roma',                  N'5',   N'52100', N'Arezzo',   N'AR', N'Italia', N'Consegna solo al mattino',        0),
  (@c0 + 6,  N'Via Maqueda',               N'101', N'90133', N'Palermo',  N'PA', N'Italia', NULL,                               1),
  (@c0 + 7,  N'Corso Vittorio Emanuele',   N'77',  N'70122', N'Bari',     N'BA', N'Italia', N'Scala B, interno 4',              1),
  (@c0 + 7,  N'Via Sparano',               N'14',  N'70121', N'Bari',     N'BA', N'Italia', NULL,                               0),
  (@c0 + 8,  N'Via XX Settembre',          N'31',  N'16121', N'Genova',   N'GE', N'Italia', NULL,                               1),
  (@c0 + 9,  N'Via Mazzini',               N'19',  N'37121', N'Verona',   N'VR', N'Italia', N'Chiamare prima della consegna',   1),
  (@c0 + 9,  N'Via Roma',                  N'60',  N'35122', N'Padova',   N'PD', N'Italia', NULL,                               0),
  (@c0 + 10, N'Via Dante',                 N'4',   N'09127', N'Cagliari', N'CA', N'Italia', NULL,                               1);

-- ---------------------------------------------------------------------------
-- Prodotti (100). Prima in una tabella di appoggio con numerazione 1..100, poi
-- in `prodotto` con id = @p0 + numero.
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS #tmp_prodotto;
DROP TABLE IF EXISTS #tmp_rnd;
DROP TABLE IF EXISTS #tmp_ordine;

CREATE TABLE #tmp_prodotto (
  seq int IDENTITY(1,1) NOT NULL PRIMARY KEY,
  nome nvarchar(100) NOT NULL,
  descrizione nvarchar(max) NULL,
  prezzo_unitario decimal(10,2) NOT NULL,
  quantita_disponibile int NOT NULL
);

INSERT INTO #tmp_prodotto (nome, descrizione, prezzo_unitario, quantita_disponibile) VALUES
  -- Frutta e verdura
  (N'Mele Golden 1 kg',                    N'Frutta e verdura - Mele Golden, vassoio da 1 kg',                 2.29, 220),
  (N'Banane 1 kg',                         N'Frutta e verdura - Banane, 1 kg circa',                           1.79, 260),
  (N'Arance da tavola 1 kg',               N'Frutta e verdura - Arance da tavola, retina da 1 kg',             1.99, 180),
  (N'Limoni 500 g',                        N'Frutta e verdura - Limoni non trattati, retina da 500 g',         1.49, 140),
  (N'Pomodori ciliegino 500 g',            N'Frutta e verdura - Pomodori ciliegino, vaschetta da 500 g',       2.49, 120),
  (N'Zucchine 1 kg',                       N'Frutta e verdura - Zucchine fresche, 1 kg circa',                 2.19, 90),
  (N'Carote 1 kg',                         N'Frutta e verdura - Carote, sacchetto da 1 kg',                    1.29, 150),
  (N'Patate 2 kg',                         N'Frutta e verdura - Patate a pasta gialla, sacco da 2 kg',         2.49, 200),
  (N'Insalata mista 250 g',                N'Frutta e verdura - Insalata mista lavata, busta da 250 g',        1.59, 100),
  (N'Fragole 500 g',                       N'Frutta e verdura - Fragole, vaschetta da 500 g',                  3.49, 60),
  -- Latticini e uova
  (N'Latte intero UHT 1 L',                N'Latticini e uova - Latte intero a lunga conservazione',           1.45, 400),
  (N'Latte parzialmente scremato 1 L',     N'Latticini e uova - Latte parzialmente scremato UHT',              1.39, 380),
  (N'Yogurt bianco 2x125 g',               N'Latticini e uova - Yogurt bianco intero, confezione da 2',        1.19, 210),
  (N'Mozzarella di vaccina 125 g',         N'Latticini e uova - Mozzarella fresca di latte vaccino',           1.19, 160),
  (N'Parmigiano Reggiano 200 g',           N'Latticini e uova - Parmigiano Reggiano stagionato 24 mesi',       4.99, 90),
  (N'Burro 250 g',                         N'Latticini e uova - Burro di centrifuga',                          2.79, 130),
  (N'Mascarpone 250 g',                    N'Latticini e uova - Mascarpone cremoso',                           2.19, 70),
  (N'Ricotta 250 g',                       N'Latticini e uova - Ricotta fresca vaccina',                       1.89, 80),
  (N'Uova fresche 6 pezzi',                N'Latticini e uova - Uova fresche categoria A, confezione da 6',    2.29, 240),
  (N'Grana Padano grattugiato 100 g',      N'Latticini e uova - Grana Padano grattugiato fresco',              2.09, 110),
  -- Carne e pesce
  (N'Petto di pollo 500 g',                N'Carne e pesce - Fesa di pollo a fette, vaschetta da 500 g',       6.49, 75),
  (N'Macinato di manzo 400 g',             N'Carne e pesce - Macinato scelto di bovino adulto',                5.99, 65),
  (N'Salsiccia 500 g',                     N'Carne e pesce - Salsiccia di suino fresca',                       5.49, 55),
  (N'Prosciutto cotto 100 g',              N'Carne e pesce - Prosciutto cotto alta qualita, vaschetta',        2.19, 140),
  (N'Prosciutto crudo 100 g',              N'Carne e pesce - Prosciutto crudo stagionato, vaschetta',          2.99, 120),
  (N'Salmone affumicato 100 g',            N'Carne e pesce - Salmone affumicato dell''Atlantico',              4.49, 60),
  (N'Tonno all''olio d''oliva 3x80 g',     N'Carne e pesce - Tonno all''olio d''oliva, confezione da 3',       4.29, 190),
  (N'Bresaola 80 g',                       N'Carne e pesce - Bresaola della Valtellina IGP',                   3.49, 70),
  (N'Filetti di merluzzo surgelati 400 g', N'Carne e pesce - Filetti di merluzzo surgelati',                   5.29, 50),
  (N'Wurstel 250 g',                       N'Carne e pesce - Wurstel di suino, confezione da 250 g',           1.89, 95),
  -- Pane e prodotti da forno
  (N'Pane casereccio 500 g',               N'Pane e prodotti da forno - Pane casereccio a lievitazione naturale', 1.89, 100),
  (N'Grissini 250 g',                      N'Pane e prodotti da forno - Grissini torinesi',                    1.59, 110),
  (N'Fette biscottate 315 g',              N'Pane e prodotti da forno - Fette biscottate classiche',           1.69, 170),
  (N'Crackers 500 g',                      N'Pane e prodotti da forno - Crackers non salati',                  1.99, 150),
  (N'Frollini 350 g',                      N'Pane e prodotti da forno - Biscotti frollini al burro',           1.79, 190),
  (N'Cornetti confezionati 6 pezzi',       N'Pane e prodotti da forno - Cornetti alla marmellata monoporzione', 2.49, 130),
  (N'Taralli pugliesi 250 g',              N'Pane e prodotti da forno - Taralli all''olio extravergine',       1.69, 85),
  (N'Pangrattato 400 g',                   N'Pane e prodotti da forno - Pangrattato fine',                     0.99, 90),
  (N'Piadine 3 pezzi',                     N'Pane e prodotti da forno - Piadine romagnole sottili',            1.99, 120),
  (N'Pan carre'' 400 g',                   N'Pane e prodotti da forno - Pan carre'' bianco in fette',          1.69, 140),
  -- Pasta, riso e cereali
  (N'Spaghetti n.5 500 g',                 N'Pasta, riso e cereali - Spaghetti di semola di grano duro',       1.19, 420),
  (N'Penne rigate 500 g',                  N'Pasta, riso e cereali - Penne rigate di semola di grano duro',    1.19, 410),
  (N'Fusilli 500 g',                       N'Pasta, riso e cereali - Fusilli di semola di grano duro',         1.19, 300),
  (N'Riso Carnaroli 1 kg',                 N'Pasta, riso e cereali - Riso Carnaroli per risotti',              2.99, 150),
  (N'Riso basmati 500 g',                  N'Pasta, riso e cereali - Riso basmati a chicco lungo',             2.79, 110),
  (N'Farina 00 1 kg',                      N'Pasta, riso e cereali - Farina di grano tenero tipo 00',          0.99, 230),
  (N'Cereali integrali 375 g',             N'Pasta, riso e cereali - Cereali integrali per colazione',         2.89, 100),
  (N'Muesli 500 g',                        N'Pasta, riso e cereali - Muesli con frutta secca',                 3.29, 80),
  (N'Polenta istantanea 500 g',            N'Pasta, riso e cereali - Farina per polenta istantanea',           1.79, 70),
  (N'Gnocchi di patate 500 g',             N'Pasta, riso e cereali - Gnocchi di patate freschi',               1.69, 95),
  -- Conserve e condimenti
  (N'Passata di pomodoro 700 g',           N'Conserve e condimenti - Passata di pomodoro in bottiglia',        1.29, 350),
  (N'Pelati 400 g',                        N'Conserve e condimenti - Pomodori pelati in succo',                0.89, 320),
  (N'Olio extravergine d''oliva 1 L',      N'Conserve e condimenti - Olio extravergine d''oliva italiano',     8.99, 120),
  (N'Olio di semi di girasole 1 L',        N'Conserve e condimenti - Olio di semi di girasole',                2.49, 140),
  (N'Aceto balsamico di Modena 250 ml',    N'Conserve e condimenti - Aceto balsamico di Modena IGP',           2.79, 75),
  (N'Sale fino 1 kg',                      N'Conserve e condimenti - Sale marino fino',                        0.69, 260),
  (N'Pesto alla genovese 190 g',           N'Conserve e condimenti - Pesto alla genovese con basilico',        2.49, 90),
  (N'Fagioli cannellini 400 g',            N'Conserve e condimenti - Fagioli cannellini lessati in scatola',   0.99, 210),
  (N'Ceci 400 g',                          N'Conserve e condimenti - Ceci lessati in scatola',                 0.99, 200),
  (N'Mais dolce 3x140 g',                  N'Conserve e condimenti - Mais dolce in scatola, confezione da 3',  2.19, 130),
  -- Bevande
  (N'Acqua naturale 6x1,5 L',              N'Bevande - Acqua minerale naturale, confezione da 6',              2.29, 500),
  (N'Acqua frizzante 6x1,5 L',             N'Bevande - Acqua minerale frizzante, confezione da 6',             2.29, 450),
  (N'Cola 1,5 L',                          N'Bevande - Bibita gassata al gusto cola',                          1.79, 280),
  (N'Aranciata 1,5 L',                     N'Bevande - Bibita gassata all''arancia',                           1.69, 240),
  (N'Succo di frutta ACE 1 L',             N'Bevande - Succo di frutta arancia, carota e limone',              1.89, 200),
  (N'Birra lager 6x33 cl',                 N'Bevande - Birra lager chiara, confezione da 6 bottiglie',         5.99, 160),
  (N'Chianti 75 cl',                       N'Bevande - Vino rosso Chianti DOCG',                               5.49, 90),
  (N'Pinot Grigio 75 cl',                  N'Bevande - Vino bianco Pinot Grigio delle Venezie',                5.99, 85),
  (N'Caffe'' in grani 1 kg',               N'Bevande - Miscela di caffe'' in grani, tostatura media',          9.99, 70),
  (N'The verde 20 filtri',                 N'Bevande - The verde in filtri, confezione da 20',                 2.19, 150),
  -- Surgelati e gelati
  (N'Pizza margherita surgelata 350 g',    N'Surgelati e gelati - Pizza margherita surgelata',                 2.49, 180),
  (N'Piselli surgelati 450 g',             N'Surgelati e gelati - Piselli fini surgelati',                     1.99, 120),
  (N'Minestrone surgelato 600 g',          N'Surgelati e gelati - Minestrone di verdure surgelato',            2.29, 110),
  (N'Patatine fritte surgelate 750 g',     N'Surgelati e gelati - Patatine fritte da forno surgelate',         2.19, 160),
  (N'Gelato alla vaniglia 500 ml',         N'Surgelati e gelati - Gelato alla vaniglia in vaschetta',          3.49, 90),
  (N'Gelato al cioccolato 500 ml',         N'Surgelati e gelati - Gelato al cioccolato in vaschetta',          3.49, 95),
  (N'Bastoncini di pesce 300 g',           N'Surgelati e gelati - Bastoncini di pesce panati surgelati',       3.19, 100),
  (N'Spinaci surgelati 450 g',             N'Surgelati e gelati - Spinaci in cubetti surgelati',               1.79, 105),
  (N'Lasagne surgelate 400 g',             N'Surgelati e gelati - Lasagne alla bolognese surgelate',           3.99, 70),
  (N'Ghiaccioli 6 pezzi',                  N'Surgelati e gelati - Ghiaccioli alla frutta, confezione da 6',    2.99, 85),
  -- Dolci e snack
  (N'Cioccolato al latte 100 g',           N'Dolci e snack - Tavoletta di cioccolato al latte',                1.49, 300),
  (N'Cioccolato fondente 70% 100 g',       N'Dolci e snack - Tavoletta di cioccolato fondente 70%',            1.99, 180),
  (N'Crema alle nocciole 400 g',           N'Dolci e snack - Crema spalmabile alle nocciole e cacao',          3.49, 150),
  (N'Merendine al cioccolato 10 pezzi',    N'Dolci e snack - Merendine al cioccolato monoporzione',            2.79, 170),
  (N'Patatine classiche 150 g',            N'Dolci e snack - Patatine fritte in busta',                        1.79, 220),
  (N'Noccioline 200 g',                    N'Dolci e snack - Arachidi tostate e salate',                       2.19, 100),
  (N'Barrette ai cereali 6 pezzi',         N'Dolci e snack - Barrette ai cereali e frutta',                    2.49, 120),
  (N'Marmellata di albicocche 350 g',      N'Dolci e snack - Marmellata extra di albicocche',                  2.19, 110),
  (N'Miele millefiori 400 g',              N'Dolci e snack - Miele millefiori italiano',                       4.99, 60),
  (N'Caramelle gommose 175 g',             N'Dolci e snack - Caramelle gommose alla frutta',                   1.39, 190),
  -- Casa e igiene
  (N'Carta igienica 12 rotoli',            N'Casa e igiene - Carta igienica a 3 veli, confezione da 12',       4.99, 260),
  (N'Carta da cucina 4 rotoli',            N'Casa e igiene - Rotoli di carta da cucina, confezione da 4',      3.49, 180),
  (N'Detersivo piatti 750 ml',             N'Casa e igiene - Detersivo liquido per piatti al limone',          1.79, 200),
  (N'Detersivo lavatrice 1,5 L',           N'Casa e igiene - Detersivo liquido per lavatrice, 30 lavaggi',     5.99, 120),
  (N'Ammorbidente 1,5 L',                  N'Casa e igiene - Ammorbidente concentrato',                        3.29, 110),
  (N'Sapone liquido mani 300 ml',          N'Casa e igiene - Sapone liquido per le mani con dosatore',         1.99, 140),
  (N'Shampoo 250 ml',                      N'Casa e igiene - Shampoo per uso frequente',                       2.79, 100),
  (N'Dentifricio 75 ml',                   N'Casa e igiene - Dentifricio protezione carie',                    1.99, 160),
  (N'Spugne cucina 3 pezzi',               N'Casa e igiene - Spugne abrasive per cucina, confezione da 3',     1.59, 130),
  (N'Sacchi spazzatura 20 pezzi',          N'Casa e igiene - Sacchi per la spazzatura da 30 L',                1.89, 150);

SET IDENTITY_INSERT dbo.prodotto ON;

INSERT INTO dbo.prodotto (id_prodotto, nome, descrizione, prezzo_unitario, quantita_disponibile)
SELECT @p0 + seq, nome, descrizione, prezzo_unitario, quantita_disponibile
FROM #tmp_prodotto
ORDER BY seq;

SET IDENTITY_INSERT dbo.prodotto OFF;

-- ---------------------------------------------------------------------------
-- Ordini: valori pseudo-casuali in [0,1) per ciascun ordine n = 1..1000
-- (primi 4 byte dell'MD5 letti come intero senza segno, diviso 2^32)
-- ---------------------------------------------------------------------------
SELECT t.n,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-cliente')),       1, 4)) AS float) / 4294967296.0 AS u_cliente,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-data')),          1, 4)) AS float) / 4294967296.0 AS u_data,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-ora')),           1, 4)) AS float) / 4294967296.0 AS u_ora,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-stato')),         1, 4)) AS float) / 4294967296.0 AS u_stato,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-metodo')),        1, 4)) AS float) / 4294967296.0 AS u_metodo,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-righe')),         1, 4)) AS float) / 4294967296.0 AS u_righe,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-statopag')),      1, 4)) AS float) / 4294967296.0 AS u_stato_pag,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-tempopag')),      1, 4)) AS float) / 4294967296.0 AS u_tempo_pag,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-indirizzo')),     1, 4)) AS float) / 4294967296.0 AS u_indirizzo,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-oresped')),       1, 4)) AS float) / 4294967296.0 AS u_ore_sped,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-prevista')),      1, 4)) AS float) / 4294967296.0 AS u_prevista,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-ritardo')),       1, 4)) AS float) / 4294967296.0 AS u_ritardo,
       CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(t.n, '-giorniritardo')), 1, 4)) AS float) / 4294967296.0 AS u_giorni_ritardo
INTO #tmp_rnd
FROM (SELECT a.d + 10 * b.d + 100 * c.d + 1 AS n
      FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) a(d)
      CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) b(d)
      CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) c(d)) t;

-- Attributi base di ogni ordine. La data cade tra max(2025-01-01, registrazione del cliente) e
-- 2026-10-31; l'esponente 0.85 la sposta verso i mesi recenti, 0.8 sposta l'orario verso la sera
-- (07:00-21:00); l'esponente 1.5 fa ordinare di piu' i clienti con id piu' basso.
SELECT s.n,
       @o0 + s.n AS id_ordine,
       s.id_cliente,
       DATEADD(SECOND, 7 * 3600 + CAST(FLOOR(50400 * POWER(s.u_ora, 0.8)) AS int),
               CAST(DATEADD(DAY, CAST(FLOOR(s.giorni * POWER(s.u_data, 0.85)) AS int), s.inizio) AS datetime2(0))) AS data_creazione,
       CAST(CASE WHEN s.u_stato < 0.04 THEN N'annullato' ELSE N'consegnato' END AS nvarchar(20)) AS stato,
       2 + CAST(FLOOR(s.u_righe * 8) AS int) AS n_righe,
       CAST(CASE WHEN s.u_metodo < 0.55 THEN N'carta_credito'
                 WHEN s.u_metodo < 0.85 THEN N'paypal'
                 WHEN s.u_metodo < 0.93 THEN N'bonifico'
                 ELSE N'altro' END AS nvarchar(20)) AS metodo_pagamento
INTO #tmp_ordine
FROM (SELECT r.*,
             c.id_cliente,
             g.inizio,
             DATEDIFF(DAY, g.inizio, CAST('2026-10-31' AS date)) + 1 AS giorni
      FROM #tmp_rnd r
      JOIN dbo.cliente c ON c.id_cliente = @c0 + 1 + CAST(FLOOR(10 * POWER(r.u_cliente, 1.5)) AS int)
      CROSS APPLY (SELECT CASE WHEN c.data_registrazione > CAST('2025-01-01' AS date)
                               THEN c.data_registrazione
                               ELSE CAST('2025-01-01' AS date) END AS inizio) g) s;

-- Gli ordini degli ultimi 3 giorni non sono ancora consegnati
UPDATE #tmp_ordine
SET stato = N'spedito'
WHERE stato = N'consegnato' AND data_creazione >= '2026-10-29 00:00:00';

SET IDENTITY_INSERT dbo.ordine ON;

INSERT INTO dbo.ordine (id_ordine, id_cliente, data_creazione, stato, importo_totale)
SELECT id_ordine, id_cliente, data_creazione, stato, 0.00
FROM #tmp_ordine
ORDER BY n;

SET IDENTITY_INSERT dbo.ordine OFF;

-- ---------------------------------------------------------------------------
-- Dettaglio ordini: 2-9 righe per ordine, quantita' 1-4, prezzo = prezzo di listino.
-- L'esponente 1.6 rende popolari i primi indici; il prodotto di 37 (coprimo con 100) distribuisce i
-- prodotti piu' venduti su tutte le categorie. ROW_NUMBER() scarta i rari prodotti ripetuti
-- nello stesso ordine (si tiene la riga con k piu' basso, come INSERT IGNORE nell'originale).
-- ---------------------------------------------------------------------------
INSERT INTO dbo.dettaglio_ordine (id_ordine, id_prodotto, quantita, prezzo_unitario)
SELECT q.id_ordine, q.id_prodotto, q.quantita, q.prezzo_unitario
FROM (SELECT x.id_ordine,
             p.id_prodotto,
             1 + CAST(FLOOR(4 * POWER(x.u_quantita, 2)) AS int) AS quantita,
             p.prezzo_unitario,
             ROW_NUMBER() OVER (PARTITION BY x.id_ordine, p.id_prodotto ORDER BY x.k) AS rn
      FROM (SELECT o.id_ordine,
                   l.k,
                   @p0 + 1 + (37 * CAST(FLOOR(100 * POWER(CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(o.n, '-', l.k, '-prodotto')), 1, 4)) AS float) / 4294967296.0, 1.6)) AS int)) % 100 AS id_prodotto,
                   CAST(CONVERT(bigint, SUBSTRING(HASHBYTES('MD5', CONCAT(o.n, '-', l.k, '-quantita')), 1, 4)) AS float) / 4294967296.0 AS u_quantita
            FROM #tmp_ordine o
            JOIN (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9)) l(k)
              ON l.k <= o.n_righe) x
      JOIN dbo.prodotto p ON p.id_prodotto = x.id_prodotto) q
WHERE q.rn = 1
ORDER BY q.id_ordine, q.id_prodotto;

UPDATE o
SET o.importo_totale = d.totale
FROM dbo.ordine o
JOIN (SELECT id_ordine, SUM(quantita * prezzo_unitario) AS totale
      FROM dbo.dettaglio_ordine
      WHERE id_ordine > @o0
      GROUP BY id_ordine) d ON d.id_ordine = o.id_ordine;

-- ---------------------------------------------------------------------------
-- Pagamenti (uno per ordine). Gli ordini annullati hanno il pagamento rifiutato o in attesa.
-- ---------------------------------------------------------------------------
INSERT INTO dbo.pagamento (id_ordine, metodo_pagamento, importo, data_pagamento, stato)
SELECT o.id_ordine,
       o.metodo_pagamento,
       ord.importo_totale,
       CASE WHEN pg.data_pag > CAST('2026-10-31 23:59:59' AS datetime2(0))
            THEN CAST('2026-10-31 23:59:59' AS datetime2(0))
            ELSE pg.data_pag END,
       CASE WHEN o.stato = N'annullato' THEN CASE WHEN r.u_stato_pag < 0.6 THEN N'rifiutato' ELSE N'in attesa' END
            ELSE N'completato' END
FROM #tmp_ordine o
JOIN #tmp_rnd r ON r.n = o.n
JOIN dbo.ordine ord ON ord.id_ordine = o.id_ordine
CROSS APPLY (SELECT DATEADD(SECOND,
                            CASE WHEN o.metodo_pagamento = N'bonifico'
                                 THEN 3600 * (2 + CAST(FLOOR(r.u_tempo_pag * 28) AS int))
                                 ELSE 60 * (1 + CAST(FLOOR(r.u_tempo_pag * 14) AS int)) END,
                            o.data_creazione) AS data_pag) pg
ORDER BY o.n;

-- ---------------------------------------------------------------------------
-- Spedizioni (una per ordine). Indirizzo secondario nel 30% dei casi, se il cliente ne ha uno.
-- Consegna prevista 2-4 giorni dopo la spedizione; ~12% in ritardo di 1-3 giorni, ~18% in anticipo di 1.
-- ---------------------------------------------------------------------------
INSERT INTO dbo.spedizione (id_ordine, id_indirizzo, codice_tracking, data_spedizione, data_consegna_prevista,
                            data_consegna_effettiva, stato_spedizione, costo_spedizione)
SELECT s.id_ordine,
       s.id_indirizzo,
       CASE WHEN s.stato = N'annullato' THEN NULL
            ELSE CONCAT('TRK', RIGHT('0000000' + CAST(s.id_ordine AS varchar(10)), 7)) END,
       CASE WHEN s.stato = N'annullato' THEN NULL ELSE s.data_sped END,
       CASE WHEN s.stato = N'annullato' THEN NULL ELSE s.prevista END,
       CASE WHEN s.stato <> N'consegnato' THEN NULL
            WHEN s.u_ritardo < 0.12 THEN DATEADD(DAY, 1 + CAST(FLOOR(s.u_giorni_ritardo * 3) AS int), s.prevista)
            WHEN s.u_ritardo < 0.30 THEN DATEADD(DAY, -1, s.prevista)
            ELSE s.prevista END,
       CASE s.stato WHEN N'annullato' THEN N'annullata'
                    WHEN N'spedito' THEN N'in transito'
                    ELSE N'consegnata' END,
       CASE WHEN s.stato = N'annullato' THEN 0.00
            WHEN s.importo_totale >= 40 THEN 0.00
            ELSE 4.90 END
FROM (SELECT b.*,
             DATEADD(DAY, 2 + CAST(FLOOR(b.u_prevista * 3) AS int), CAST(b.data_sped AS date)) AS prevista
      FROM (SELECT o.n,
                   o.id_ordine,
                   o.stato,
                   ord.importo_totale,
                   CASE WHEN r.u_indirizzo < 0.3 THEN COALESCE(a2.id_indirizzo, a1.id_indirizzo) ELSE a1.id_indirizzo END AS id_indirizzo,
                   DATEADD(HOUR, 4 + CAST(FLOOR(r.u_ore_sped * 30) AS int), o.data_creazione) AS data_sped,
                   r.u_prevista,
                   r.u_ritardo,
                   r.u_giorni_ritardo
            FROM #tmp_ordine o
            JOIN #tmp_rnd r ON r.n = o.n
            JOIN dbo.ordine ord ON ord.id_ordine = o.id_ordine
            JOIN dbo.indirizzo_spedizione a1 ON a1.id_cliente = o.id_cliente AND a1.principale = 1
            LEFT JOIN dbo.indirizzo_spedizione a2 ON a2.id_cliente = o.id_cliente AND a2.principale = 0) b) s
ORDER BY s.n;

DROP TABLE #tmp_ordine;
DROP TABLE #tmp_rnd;
DROP TABLE #tmp_prodotto;

COMMIT TRANSACTION;
GO
