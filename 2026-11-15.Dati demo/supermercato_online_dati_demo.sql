-- Dati di demo per il database `supermercato_online` (portale di statistiche)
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
-- Forma dei dati (utile per i grafici):
--   * volume ordini in leggera crescita nel tempo, con picco serale
--   * i clienti con id piu' basso ordinano di piu'; i clienti registrati nel 2025 ordinano solo dopo la registrazione
--   * alcuni prodotti sono molto piu' venduti di altri
--   * importo_totale = somma delle righe (come pagamento.importo); la spedizione e' gratuita da 40 EUR
--   * ~4% di ordini annullati, ~12% di consegne in ritardo; gli ordini degli ultimi 3 giorni sono "spedito"

SET NAMES utf8mb4;
USE supermercato_online;

START TRANSACTION;

SET @c0 := (SELECT COALESCE(MAX(id_cliente), 0) FROM cliente);
SET @p0 := (SELECT COALESCE(MAX(id_prodotto), 0) FROM prodotto);
SET @o0 := (SELECT COALESCE(MAX(id_ordine), 0) FROM ordine);

-- ---------------------------------------------------------------------------
-- Clienti
-- ---------------------------------------------------------------------------
INSERT INTO cliente (id_cliente, nome, cognome, email, data_registrazione) VALUES
  (@c0 + 1,  'Giulia',    'Ferrari',  'giulia.ferrari@email.com',    '2024-09-14'),
  (@c0 + 2,  'Luca',      'Romano',   'luca.romano@email.com',       '2024-10-02'),
  (@c0 + 3,  'Chiara',    'Esposito', 'chiara.esposito@email.com',   '2024-11-21'),
  (@c0 + 4,  'Matteo',    'Colombo',  'matteo.colombo@email.com',    '2024-12-05'),
  (@c0 + 5,  'Francesca', 'Ricci',    'francesca.ricci@email.com',   '2024-12-28'),
  (@c0 + 6,  'Davide',    'Marino',   'davide.marino@email.com',     '2025-03-10'),
  (@c0 + 7,  'Sara',      'Greco',    'sara.greco@email.com',        '2025-06-21'),
  (@c0 + 8,  'Stefano',   'Bruno',    'stefano.bruno@email.com',     '2025-09-05'),
  (@c0 + 9,  'Elena',     'Gallo',    'elena.gallo@email.com',       '2024-08-19'),
  (@c0 + 10, 'Paolo',     'Conti',    'paolo.conti@email.com',       '2024-07-30');

-- ---------------------------------------------------------------------------
-- Indirizzi di spedizione (il primo di ogni cliente e' quello principale)
-- ---------------------------------------------------------------------------
INSERT INTO indirizzo_spedizione (id_cliente, via, civico, cap, citta, provincia, paese, note_consegna, principale) VALUES
  (@c0 + 1,  'Via Torino',                '45',  '20123', 'Milano',  'MI', 'Italia', 'Citofono Ferrari, 3 piano',          1),
  (@c0 + 1,  'Via Garibaldi',             '12',  '10122', 'Torino',  'TO', 'Italia', 'Consegnare in portineria',          0),
  (@c0 + 2,  'Via Appia Nuova',           '210', '00183', 'Roma',    'RM', 'Italia', NULL,                                1),
  (@c0 + 3,  'Via Toledo',                '156', '80134', 'Napoli',  'NA', 'Italia', 'Suonare due volte',                 1),
  (@c0 + 3,  'Via Posillipo',             '33',  '80123', 'Napoli',  'NA', 'Italia', NULL,                                0),
  (@c0 + 4,  'Via Indipendenza',          '8',   '40121', 'Bologna', 'BO', 'Italia', 'Lasciare al vicino se assente',     1),
  (@c0 + 5,  'Via dei Calzaiuoli',        '20',  '50122', 'Firenze', 'FI', 'Italia', NULL,                                1),
  (@c0 + 5,  'Via Roma',                  '5',   '52100', 'Arezzo',  'AR', 'Italia', 'Consegna solo al mattino',          0),
  (@c0 + 6,  'Via Maqueda',               '101', '90133', 'Palermo', 'PA', 'Italia', NULL,                                1),
  (@c0 + 7,  'Corso Vittorio Emanuele',   '77',  '70122', 'Bari',    'BA', 'Italia', 'Scala B, interno 4',                1),
  (@c0 + 7,  'Via Sparano',               '14',  '70121', 'Bari',    'BA', 'Italia', NULL,                                0),
  (@c0 + 8,  'Via XX Settembre',          '31',  '16121', 'Genova',  'GE', 'Italia', NULL,                                1),
  (@c0 + 9,  'Via Mazzini',               '19',  '37121', 'Verona',  'VR', 'Italia', 'Chiamare prima della consegna',     1),
  (@c0 + 9,  'Via Roma',                  '60',  '35122', 'Padova',  'PD', 'Italia', NULL,                                0),
  (@c0 + 10, 'Via Dante',                 '4',   '09127', 'Cagliari','CA', 'Italia', NULL,                                1);

-- ---------------------------------------------------------------------------
-- Prodotti (100). Prima in una tabella di appoggio con numerazione 1..100, poi
-- in `prodotto` con id = @p0 + numero.
-- ---------------------------------------------------------------------------
CREATE TEMPORARY TABLE tmp_prodotto (
  seq INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  nome VARCHAR(100) NOT NULL,
  descrizione TEXT,
  prezzo_unitario DECIMAL(10,2) NOT NULL,
  quantita_disponibile INT NOT NULL
);

INSERT INTO tmp_prodotto (nome, descrizione, prezzo_unitario, quantita_disponibile) VALUES
  -- Frutta e verdura
  ('Mele Golden 1 kg',                    'Frutta e verdura - Mele Golden, vassoio da 1 kg',                 2.29, 220),
  ('Banane 1 kg',                         'Frutta e verdura - Banane, 1 kg circa',                           1.79, 260),
  ('Arance da tavola 1 kg',               'Frutta e verdura - Arance da tavola, retina da 1 kg',             1.99, 180),
  ('Limoni 500 g',                        'Frutta e verdura - Limoni non trattati, retina da 500 g',         1.49, 140),
  ('Pomodori ciliegino 500 g',            'Frutta e verdura - Pomodori ciliegino, vaschetta da 500 g',       2.49, 120),
  ('Zucchine 1 kg',                       'Frutta e verdura - Zucchine fresche, 1 kg circa',                 2.19, 90),
  ('Carote 1 kg',                         'Frutta e verdura - Carote, sacchetto da 1 kg',                    1.29, 150),
  ('Patate 2 kg',                         'Frutta e verdura - Patate a pasta gialla, sacco da 2 kg',         2.49, 200),
  ('Insalata mista 250 g',                'Frutta e verdura - Insalata mista lavata, busta da 250 g',        1.59, 100),
  ('Fragole 500 g',                       'Frutta e verdura - Fragole, vaschetta da 500 g',                  3.49, 60),
  -- Latticini e uova
  ('Latte intero UHT 1 L',                'Latticini e uova - Latte intero a lunga conservazione',           1.45, 400),
  ('Latte parzialmente scremato 1 L',     'Latticini e uova - Latte parzialmente scremato UHT',              1.39, 380),
  ('Yogurt bianco 2x125 g',               'Latticini e uova - Yogurt bianco intero, confezione da 2',        1.19, 210),
  ('Mozzarella di vaccina 125 g',         'Latticini e uova - Mozzarella fresca di latte vaccino',           1.19, 160),
  ('Parmigiano Reggiano 200 g',           'Latticini e uova - Parmigiano Reggiano stagionato 24 mesi',       4.99, 90),
  ('Burro 250 g',                         'Latticini e uova - Burro di centrifuga',                          2.79, 130),
  ('Mascarpone 250 g',                    'Latticini e uova - Mascarpone cremoso',                           2.19, 70),
  ('Ricotta 250 g',                       'Latticini e uova - Ricotta fresca vaccina',                       1.89, 80),
  ('Uova fresche 6 pezzi',                'Latticini e uova - Uova fresche categoria A, confezione da 6',    2.29, 240),
  ('Grana Padano grattugiato 100 g',      'Latticini e uova - Grana Padano grattugiato fresco',              2.09, 110),
  -- Carne e pesce
  ('Petto di pollo 500 g',                'Carne e pesce - Fesa di pollo a fette, vaschetta da 500 g',       6.49, 75),
  ('Macinato di manzo 400 g',             'Carne e pesce - Macinato scelto di bovino adulto',                5.99, 65),
  ('Salsiccia 500 g',                     'Carne e pesce - Salsiccia di suino fresca',                       5.49, 55),
  ('Prosciutto cotto 100 g',              'Carne e pesce - Prosciutto cotto alta qualita, vaschetta',        2.19, 140),
  ('Prosciutto crudo 100 g',              'Carne e pesce - Prosciutto crudo stagionato, vaschetta',          2.99, 120),
  ('Salmone affumicato 100 g',            'Carne e pesce - Salmone affumicato dell''Atlantico',              4.49, 60),
  ('Tonno all''olio d''oliva 3x80 g',     'Carne e pesce - Tonno all''olio d''oliva, confezione da 3',       4.29, 190),
  ('Bresaola 80 g',                       'Carne e pesce - Bresaola della Valtellina IGP',                   3.49, 70),
  ('Filetti di merluzzo surgelati 400 g', 'Carne e pesce - Filetti di merluzzo surgelati',                   5.29, 50),
  ('Wurstel 250 g',                       'Carne e pesce - Wurstel di suino, confezione da 250 g',           1.89, 95),
  -- Pane e prodotti da forno
  ('Pane casereccio 500 g',               'Pane e prodotti da forno - Pane casereccio a lievitazione naturale', 1.89, 100),
  ('Grissini 250 g',                      'Pane e prodotti da forno - Grissini torinesi',                    1.59, 110),
  ('Fette biscottate 315 g',              'Pane e prodotti da forno - Fette biscottate classiche',           1.69, 170),
  ('Crackers 500 g',                      'Pane e prodotti da forno - Crackers non salati',                  1.99, 150),
  ('Frollini 350 g',                      'Pane e prodotti da forno - Biscotti frollini al burro',           1.79, 190),
  ('Cornetti confezionati 6 pezzi',       'Pane e prodotti da forno - Cornetti alla marmellata monoporzione', 2.49, 130),
  ('Taralli pugliesi 250 g',              'Pane e prodotti da forno - Taralli all''olio extravergine',       1.69, 85),
  ('Pangrattato 400 g',                   'Pane e prodotti da forno - Pangrattato fine',                     0.99, 90),
  ('Piadine 3 pezzi',                     'Pane e prodotti da forno - Piadine romagnole sottili',            1.99, 120),
  ('Pan carre'' 400 g',                   'Pane e prodotti da forno - Pan carre'' bianco in fette',          1.69, 140),
  -- Pasta, riso e cereali
  ('Spaghetti n.5 500 g',                 'Pasta, riso e cereali - Spaghetti di semola di grano duro',       1.19, 420),
  ('Penne rigate 500 g',                  'Pasta, riso e cereali - Penne rigate di semola di grano duro',    1.19, 410),
  ('Fusilli 500 g',                       'Pasta, riso e cereali - Fusilli di semola di grano duro',         1.19, 300),
  ('Riso Carnaroli 1 kg',                 'Pasta, riso e cereali - Riso Carnaroli per risotti',              2.99, 150),
  ('Riso basmati 500 g',                  'Pasta, riso e cereali - Riso basmati a chicco lungo',             2.79, 110),
  ('Farina 00 1 kg',                      'Pasta, riso e cereali - Farina di grano tenero tipo 00',          0.99, 230),
  ('Cereali integrali 375 g',             'Pasta, riso e cereali - Cereali integrali per colazione',         2.89, 100),
  ('Muesli 500 g',                        'Pasta, riso e cereali - Muesli con frutta secca',                 3.29, 80),
  ('Polenta istantanea 500 g',            'Pasta, riso e cereali - Farina per polenta istantanea',           1.79, 70),
  ('Gnocchi di patate 500 g',             'Pasta, riso e cereali - Gnocchi di patate freschi',               1.69, 95),
  -- Conserve e condimenti
  ('Passata di pomodoro 700 g',           'Conserve e condimenti - Passata di pomodoro in bottiglia',        1.29, 350),
  ('Pelati 400 g',                        'Conserve e condimenti - Pomodori pelati in succo',                0.89, 320),
  ('Olio extravergine d''oliva 1 L',      'Conserve e condimenti - Olio extravergine d''oliva italiano',     8.99, 120),
  ('Olio di semi di girasole 1 L',        'Conserve e condimenti - Olio di semi di girasole',                2.49, 140),
  ('Aceto balsamico di Modena 250 ml',    'Conserve e condimenti - Aceto balsamico di Modena IGP',           2.79, 75),
  ('Sale fino 1 kg',                      'Conserve e condimenti - Sale marino fino',                        0.69, 260),
  ('Pesto alla genovese 190 g',           'Conserve e condimenti - Pesto alla genovese con basilico',        2.49, 90),
  ('Fagioli cannellini 400 g',            'Conserve e condimenti - Fagioli cannellini lessati in scatola',   0.99, 210),
  ('Ceci 400 g',                          'Conserve e condimenti - Ceci lessati in scatola',                 0.99, 200),
  ('Mais dolce 3x140 g',                  'Conserve e condimenti - Mais dolce in scatola, confezione da 3',  2.19, 130),
  -- Bevande
  ('Acqua naturale 6x1,5 L',              'Bevande - Acqua minerale naturale, confezione da 6',              2.29, 500),
  ('Acqua frizzante 6x1,5 L',             'Bevande - Acqua minerale frizzante, confezione da 6',             2.29, 450),
  ('Cola 1,5 L',                          'Bevande - Bibita gassata al gusto cola',                          1.79, 280),
  ('Aranciata 1,5 L',                     'Bevande - Bibita gassata all''arancia',                           1.69, 240),
  ('Succo di frutta ACE 1 L',             'Bevande - Succo di frutta arancia, carota e limone',              1.89, 200),
  ('Birra lager 6x33 cl',                 'Bevande - Birra lager chiara, confezione da 6 bottiglie',         5.99, 160),
  ('Chianti 75 cl',                       'Bevande - Vino rosso Chianti DOCG',                               5.49, 90),
  ('Pinot Grigio 75 cl',                  'Bevande - Vino bianco Pinot Grigio delle Venezie',                5.99, 85),
  ('Caffe'' in grani 1 kg',               'Bevande - Miscela di caffe'' in grani, tostatura media',          9.99, 70),
  ('The verde 20 filtri',                 'Bevande - The verde in filtri, confezione da 20',                 2.19, 150),
  -- Surgelati e gelati
  ('Pizza margherita surgelata 350 g',    'Surgelati e gelati - Pizza margherita surgelata',                 2.49, 180),
  ('Piselli surgelati 450 g',             'Surgelati e gelati - Piselli fini surgelati',                     1.99, 120),
  ('Minestrone surgelato 600 g',          'Surgelati e gelati - Minestrone di verdure surgelato',            2.29, 110),
  ('Patatine fritte surgelate 750 g',     'Surgelati e gelati - Patatine fritte da forno surgelate',         2.19, 160),
  ('Gelato alla vaniglia 500 ml',         'Surgelati e gelati - Gelato alla vaniglia in vaschetta',          3.49, 90),
  ('Gelato al cioccolato 500 ml',         'Surgelati e gelati - Gelato al cioccolato in vaschetta',          3.49, 95),
  ('Bastoncini di pesce 300 g',           'Surgelati e gelati - Bastoncini di pesce panati surgelati',       3.19, 100),
  ('Spinaci surgelati 450 g',             'Surgelati e gelati - Spinaci in cubetti surgelati',               1.79, 105),
  ('Lasagne surgelate 400 g',             'Surgelati e gelati - Lasagne alla bolognese surgelate',           3.99, 70),
  ('Ghiaccioli 6 pezzi',                  'Surgelati e gelati - Ghiaccioli alla frutta, confezione da 6',    2.99, 85),
  -- Dolci e snack
  ('Cioccolato al latte 100 g',           'Dolci e snack - Tavoletta di cioccolato al latte',                1.49, 300),
  ('Cioccolato fondente 70% 100 g',       'Dolci e snack - Tavoletta di cioccolato fondente 70%',            1.99, 180),
  ('Crema alle nocciole 400 g',           'Dolci e snack - Crema spalmabile alle nocciole e cacao',          3.49, 150),
  ('Merendine al cioccolato 10 pezzi',    'Dolci e snack - Merendine al cioccolato monoporzione',            2.79, 170),
  ('Patatine classiche 150 g',            'Dolci e snack - Patatine fritte in busta',                        1.79, 220),
  ('Noccioline 200 g',                    'Dolci e snack - Arachidi tostate e salate',                       2.19, 100),
  ('Barrette ai cereali 6 pezzi',         'Dolci e snack - Barrette ai cereali e frutta',                    2.49, 120),
  ('Marmellata di albicocche 350 g',      'Dolci e snack - Marmellata extra di albicocche',                  2.19, 110),
  ('Miele millefiori 400 g',              'Dolci e snack - Miele millefiori italiano',                       4.99, 60),
  ('Caramelle gommose 175 g',             'Dolci e snack - Caramelle gommose alla frutta',                   1.39, 190),
  -- Casa e igiene
  ('Carta igienica 12 rotoli',            'Casa e igiene - Carta igienica a 3 veli, confezione da 12',       4.99, 260),
  ('Carta da cucina 4 rotoli',            'Casa e igiene - Rotoli di carta da cucina, confezione da 4',      3.49, 180),
  ('Detersivo piatti 750 ml',             'Casa e igiene - Detersivo liquido per piatti al limone',          1.79, 200),
  ('Detersivo lavatrice 1,5 L',           'Casa e igiene - Detersivo liquido per lavatrice, 30 lavaggi',     5.99, 120),
  ('Ammorbidente 1,5 L',                  'Casa e igiene - Ammorbidente concentrato',                        3.29, 110),
  ('Sapone liquido mani 300 ml',          'Casa e igiene - Sapone liquido per le mani con dosatore',         1.99, 140),
  ('Shampoo 250 ml',                      'Casa e igiene - Shampoo per uso frequente',                       2.79, 100),
  ('Dentifricio 75 ml',                   'Casa e igiene - Dentifricio protezione carie',                    1.99, 160),
  ('Spugne cucina 3 pezzi',               'Casa e igiene - Spugne abrasive per cucina, confezione da 3',     1.59, 130),
  ('Sacchi spazzatura 20 pezzi',          'Casa e igiene - Sacchi per la spazzatura da 30 L',                1.89, 150);

INSERT INTO prodotto (id_prodotto, nome, descrizione, prezzo_unitario, quantita_disponibile)
SELECT @p0 + seq, nome, descrizione, prezzo_unitario, quantita_disponibile
FROM tmp_prodotto
ORDER BY seq;

-- ---------------------------------------------------------------------------
-- Ordini: valori pseudo-casuali in [0,1) per ciascun ordine n = 1..1000
-- ---------------------------------------------------------------------------
CREATE TEMPORARY TABLE tmp_rnd AS
SELECT t.n,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-cliente')),    1, 8), 16, 10) / 4294967296 AS u_cliente,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-data')),       1, 8), 16, 10) / 4294967296 AS u_data,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-ora')),        1, 8), 16, 10) / 4294967296 AS u_ora,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-stato')),      1, 8), 16, 10) / 4294967296 AS u_stato,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-metodo')),     1, 8), 16, 10) / 4294967296 AS u_metodo,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-righe')),      1, 8), 16, 10) / 4294967296 AS u_righe,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-statopag')),   1, 8), 16, 10) / 4294967296 AS u_stato_pag,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-tempopag')),   1, 8), 16, 10) / 4294967296 AS u_tempo_pag,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-indirizzo')),  1, 8), 16, 10) / 4294967296 AS u_indirizzo,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-oresped')),    1, 8), 16, 10) / 4294967296 AS u_ore_sped,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-prevista')),   1, 8), 16, 10) / 4294967296 AS u_prevista,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-ritardo')),    1, 8), 16, 10) / 4294967296 AS u_ritardo,
       CONV(SUBSTR(MD5(CONCAT(t.n, '-giorniritardo')), 1, 8), 16, 10) / 4294967296 AS u_giorni_ritardo
FROM (SELECT a.d + 10 * b.d + 100 * c.d + 1 AS n
      FROM (SELECT 0 AS d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
            UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) a
      CROSS JOIN (SELECT 0 AS d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
            UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) b
      CROSS JOIN (SELECT 0 AS d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
            UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) c) t;

-- Attributi base di ogni ordine. La data cade tra max(2025-01-01, registrazione del cliente) e
-- 2026-10-31; l'esponente 0.85 la sposta verso i mesi recenti, 0.8 sposta l'orario verso la sera
-- (07:00-21:00); l'esponente 1.5 fa ordinare di piu' i clienti con id piu' basso.
CREATE TEMPORARY TABLE tmp_ordine AS
SELECT s.n,
       @o0 + s.n AS id_ordine,
       s.id_cliente,
       DATE_ADD(DATE_ADD(s.inizio, INTERVAL FLOOR(s.giorni * POW(s.u_data, 0.85)) DAY),
                INTERVAL 7 * 3600 + FLOOR(50400 * POW(s.u_ora, 0.8)) SECOND) AS data_creazione,
       CASE WHEN s.u_stato < 0.04 THEN 'annullato' ELSE 'consegnato' END AS stato,
       2 + FLOOR(s.u_righe * 8) AS n_righe,
       CASE WHEN s.u_metodo < 0.55 THEN 'carta_credito'
            WHEN s.u_metodo < 0.85 THEN 'paypal'
            WHEN s.u_metodo < 0.93 THEN 'bonifico'
            ELSE 'altro' END AS metodo_pagamento
FROM (SELECT r.*,
             c.id_cliente,
             GREATEST(DATE('2025-01-01'), c.data_registrazione) AS inizio,
             DATEDIFF(DATE('2026-10-31'), GREATEST(DATE('2025-01-01'), c.data_registrazione)) + 1 AS giorni
      FROM tmp_rnd r
      JOIN cliente c ON c.id_cliente = @c0 + 1 + CAST(FLOOR(10 * POW(r.u_cliente, 1.5)) AS UNSIGNED)) s;

-- Gli ordini degli ultimi 3 giorni non sono ancora consegnati
UPDATE tmp_ordine
SET stato = 'spedito'
WHERE stato = 'consegnato' AND data_creazione >= '2026-10-29 00:00:00';

INSERT INTO ordine (id_ordine, id_cliente, data_creazione, stato, importo_totale)
SELECT id_ordine, id_cliente, data_creazione, stato, 0.00
FROM tmp_ordine
ORDER BY n;

-- ---------------------------------------------------------------------------
-- Dettaglio ordini: 2-9 righe per ordine, quantita' 1-4, prezzo = prezzo di listino.
-- L'esponente 1.6 rende popolari i primi indici; il prodotto di 37 (coprimo con 100) distribuisce i
-- prodotti piu' venduti su tutte le categorie. INSERT IGNORE scarta i rari prodotti ripetuti
-- nello stesso ordine.
-- ---------------------------------------------------------------------------
INSERT IGNORE INTO dettaglio_ordine (id_ordine, id_prodotto, quantita, prezzo_unitario)
SELECT x.id_ordine,
       p.id_prodotto,
       1 + FLOOR(4 * POW(x.u_quantita, 2)),
       p.prezzo_unitario
FROM (SELECT o.id_ordine,
             @p0 + 1 + MOD(37 * CAST(FLOOR(100 * POW(CONV(SUBSTR(MD5(CONCAT(o.n, '-', l.k, '-prodotto')), 1, 8), 16, 10) / 4294967296, 1.6)) AS UNSIGNED), 100) AS id_prodotto,
             CONV(SUBSTR(MD5(CONCAT(o.n, '-', l.k, '-quantita')), 1, 8), 16, 10) / 4294967296 AS u_quantita
      FROM tmp_ordine o
      JOIN (SELECT 1 AS k UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5
            UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) l
        ON l.k <= o.n_righe) x
JOIN prodotto p ON p.id_prodotto = x.id_prodotto;

UPDATE ordine o
JOIN (SELECT id_ordine, SUM(quantita * prezzo_unitario) AS totale
      FROM dettaglio_ordine
      WHERE id_ordine > @o0
      GROUP BY id_ordine) d ON d.id_ordine = o.id_ordine
SET o.importo_totale = d.totale;

-- ---------------------------------------------------------------------------
-- Pagamenti (uno per ordine). Gli ordini annullati hanno il pagamento rifiutato o in attesa.
-- ---------------------------------------------------------------------------
INSERT INTO pagamento (id_ordine, metodo_pagamento, importo, data_pagamento, stato)
SELECT o.id_ordine,
       o.metodo_pagamento,
       ord.importo_totale,
       LEAST(DATE_ADD(o.data_creazione,
                      INTERVAL IF(o.metodo_pagamento = 'bonifico',
                                  3600 * (2 + FLOOR(r.u_tempo_pag * 28)),
                                  60 * (1 + FLOOR(r.u_tempo_pag * 14))) SECOND),
             CAST('2026-10-31 23:59:59' AS DATETIME)),
       CASE WHEN o.stato = 'annullato' THEN IF(r.u_stato_pag < 0.6, 'rifiutato', 'in attesa')
            ELSE 'completato' END
FROM tmp_ordine o
JOIN tmp_rnd r ON r.n = o.n
JOIN ordine ord ON ord.id_ordine = o.id_ordine
ORDER BY o.n;

-- ---------------------------------------------------------------------------
-- Spedizioni (una per ordine). Indirizzo secondario nel 30% dei casi, se il cliente ne ha uno.
-- Consegna prevista 2-4 giorni dopo la spedizione; ~12% in ritardo di 1-3 giorni, ~18% in anticipo di 1.
-- ---------------------------------------------------------------------------
INSERT INTO spedizione (id_ordine, id_indirizzo, codice_tracking, data_spedizione, data_consegna_prevista,
                        data_consegna_effettiva, stato_spedizione, costo_spedizione)
SELECT s.id_ordine,
       s.id_indirizzo,
       IF(s.stato = 'annullato', NULL, CONCAT('TRK', LPAD(s.id_ordine, 7, '0'))),
       IF(s.stato = 'annullato', NULL, s.data_sped),
       IF(s.stato = 'annullato', NULL, s.prevista),
       CASE WHEN s.stato <> 'consegnato' THEN NULL
            WHEN s.u_ritardo < 0.12 THEN DATE_ADD(s.prevista, INTERVAL 1 + FLOOR(s.u_giorni_ritardo * 3) DAY)
            WHEN s.u_ritardo < 0.30 THEN DATE_SUB(s.prevista, INTERVAL 1 DAY)
            ELSE s.prevista END,
       CASE s.stato WHEN 'annullato' THEN 'annullata'
                    WHEN 'spedito' THEN 'in transito'
                    ELSE 'consegnata' END,
       IF(s.stato = 'annullato', 0.00, IF(s.importo_totale >= 40, 0.00, 4.90))
FROM (SELECT b.*,
             DATE_ADD(DATE(b.data_sped), INTERVAL 2 + FLOOR(b.u_prevista * 3) DAY) AS prevista
      FROM (SELECT o.n,
                   o.id_ordine,
                   o.stato,
                   ord.importo_totale,
                   IF(r.u_indirizzo < 0.3, COALESCE(a2.id_indirizzo, a1.id_indirizzo), a1.id_indirizzo) AS id_indirizzo,
                   DATE_ADD(o.data_creazione, INTERVAL 4 + FLOOR(r.u_ore_sped * 30) HOUR) AS data_sped,
                   r.u_prevista,
                   r.u_ritardo,
                   r.u_giorni_ritardo
            FROM tmp_ordine o
            JOIN tmp_rnd r ON r.n = o.n
            JOIN ordine ord ON ord.id_ordine = o.id_ordine
            JOIN indirizzo_spedizione a1 ON a1.id_cliente = o.id_cliente AND a1.principale = 1
            LEFT JOIN indirizzo_spedizione a2 ON a2.id_cliente = o.id_cliente AND a2.principale = 0) b) s
ORDER BY s.n;

DROP TEMPORARY TABLE tmp_ordine;
DROP TEMPORARY TABLE tmp_rnd;
DROP TEMPORARY TABLE tmp_prodotto;

COMMIT;
