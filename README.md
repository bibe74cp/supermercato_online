# SupermercatoOnlineDW

Proof-of-concept di un **data warehouse** su **Microsoft SQL Server** costruito a partire da `supermercato_online`, il database di un applicativo di e-commerce per supermercato sviluppato nel corso di *Basi di dati* della Facoltà di Ingegneria dell'Università di Brescia (originariamente su MySQL/MariaDB).

Il data warehouse integra **tre sorgenti eterogenee**:

| Sorgente | Formato | Contenuto | Come entra nel DW |
|---|---|---|---|
| `supermercato_online` | Database transazionale (nato su MySQL, qui migrato su SQL Server) | Clienti, indirizzi, prodotti, ordini, righe d'ordine, pagamenti, spedizioni, corrieri | Letto direttamente dalle view di caricamento tramite nomi a tre parti (`supermercato_online.dbo.*`) |
| `costi_acquisto_prodotti.xlsx` | Foglio Excel (`Costi di acquisto`) | Storico dei costi di acquisto per prodotto, con data di validità | Tabella `dbo.costo_acquisto_prodotti` (script `100_…`) |
| `prodotto_categorie.txt` | CSV con separatore `\|` (UTF-8) | Categoria merceologica di ciascun prodotto | Tabella `dbo.prodotto_categorie` (da importare, vedi [Sorgente CSV](#sorgente-csv-categorie-dei-prodotti)) |

Il risultato è uno schema dimensionale (*star schema*) interrogabile da Power BI / Excel tramite uno strato di view dedicato (`vPOWERBI`), con il quale si possono analizzare **ricavi, costi e margini** per cliente, prodotto, categoria, città e stato dell'ordine.

---

## Indice

- [Architettura](#architettura)
- [Struttura del repository](#struttura-del-repository)
- [Sorgenti dati](#sorgenti-dati)
- [Modello dimensionale](#modello-dimensionale)
- [Pattern di caricamento (ETL)](#pattern-di-caricamento-etl)
- [Schema `audit`](#schema-audit)
- [Strato di presentazione `vPOWERBI`](#strato-di-presentazione-vpowerbi)
- [Prerequisiti](#prerequisiti)
- [Installazione passo-passo](#installazione-passo-passo)
- [Aggiornare il data warehouse](#aggiornare-il-data-warehouse)
- [Report e presentazioni](#report-e-presentazioni)
- [Note e limiti noti](#note-e-limiti-noti)

---

## Architettura

```
 ┌───────────────────────────┐
 │ supermercato_online       │  (SQL Server, stessa istanza del DW)
 │  cliente, indirizzo_sped. │──┐
 │  prodotto, ordine,        │  │
 │  dettaglio_ordine, ...    │  │
 └───────────────────────────┘  │      view *View            MERGE
                                │   ┌──────────────┐    ┌──────────────┐
 ┌───────────────────────────┐  ├──►│ Dim.*View    │───►│ Dim.*        │──┐
 │ prodotto_categorie.txt    │──┤   │ Fact.*View   │    │ Fact.*       │  │
 │ (CSV → dbo.prodotto_cat.) │  │   └──────────────┘    └──────────────┘  │
 └───────────────────────────┘  │                                         │ view
                                │                                         ▼
 ┌───────────────────────────┐  │                               ┌────────────────────┐
 │ costi_acquisto_prodotti   │──┘                               │ vPOWERBI.*         │──► Power BI / Excel
 │ .xlsx → dbo.costo_acq_... │                                  └────────────────────┘
 └───────────────────────────┘
```

Il DW risiede nel database `SupermercatoOnlineDW`, **sulla stessa istanza SQL Server** del database sorgente `supermercato_online`, in modo che le view di caricamento possano leggere dalla sorgente con query cross-database.

Schemi del database `SupermercatoOnlineDW`:

| Schema | Scopo |
|---|---|
| `dbo` | Tabelle di staging/appoggio (costi, categorie, città) e sequence per le chiavi surrogate |
| `Dim` | Tabelle delle dimensioni e relative view/stored procedure di caricamento |
| `Fact` | Tabelle dei fatti e relative view/stored procedure di caricamento |
| `audit` | Log delle operazioni di `MERGE`, log eventi e utility di generazione script |
| `vPOWERBI` | View di presentazione per gli strumenti di BI (l'unico schema esposto agli utenti di sola lettura) |

---

## Struttura del repository

```
.
├── 2026-11-14.Dump/                  Dump originali MySQL/MariaDB del DB applicativo (una tabella per file)
├── 2026-11-15.Dati demo/             Dati demo (versione MySQL e versione T-SQL) e struttura completa in T-SQL
│   ├── supermercato_online_dati_demo.sql           Dati demo – MySQL/MariaDB
│   ├── supermercato_online_dati_demo_T-SQL.sql     Dati demo – SQL Server
│   └── supermercato_online_full_T-SQL.sql          Struttura + dati di esempio – SQL Server
│
├── supermercato_online/              Progetto SSMS: database sorgente su SQL Server
│   ├── 000_create_database.sql
│   ├── 010_structure_and_sample_data.sql
│   └── 020_demo_data.sql
│
├── SupermercatoOnlineDW/             Progetto SSMS: il data warehouse
│   ├── 000_create_database.sql       Creazione del database SupermercatoOnlineDW
│   ├── 010_schemata.sql              Schemi audit, Dim, Fact, vPOWERBI
│   ├── 020_audit.sql                 Infrastruttura di audit e utility di generazione MERGE
│   ├── 030_users.sql                 Utenti di sola lettura su vPOWERBI
│   ├── 100_costo_acquisto_prodotti.sql   Sorgente Excel → dbo.costo_acquisto_prodotti
│   ├── 110_citta.sql                 Anagrafica città con coordinate geografiche
│   ├── 210_dimensions.sql            Dim.Prodotto e Dim.Cliente
│   ├── 310_fact_tables.sql           Fact.OrdiniDettaglio
│   └── 410_vPOWERBI.sql              View di presentazione
│
├── costi_acquisto_prodotti.xlsx      Sorgente Excel dei costi di acquisto
├── prodotto_categorie.txt            Sorgente CSV delle categorie dei prodotti
├── SupermercatoOnlineDW.pbix         Report Power BI
├── SupermercatoOnlineDW.xlsx         Cartella Excel con tabelle pivot sul modello dati
├── SupermercatoOnlineDW.pptx         Presentazione del progetto
├── SupermercatoOnlineDW - CodicePlastico.pptx / .pdf   Presentazione (versione CodicePlastico)
└── SupermercatoOnlineDW.slnx         Soluzione Visual Studio / SSMS che raccoglie i due progetti
```

Gli script sono numerati: vanno eseguiti **in ordine crescente** (la numerazione lascia spazio per aggiunte: `0xx` infrastruttura, `1xx` sorgenti esterne, `2xx` dimensioni, `3xx` fatti, `4xx` presentazione).

---

## Sorgenti dati

### Database applicativo `supermercato_online`

Database relazionale di un supermercato online, in lingua italiana. Il database nasce su **MySQL/MariaDB** (cartella `2026-11-14.Dump/`, dump generati con `mysqldump 8.0.43`) ed è stato convertito in **T-SQL** per poter essere letto dal DW su SQL Server.

Tabelle:

| Tabella | Descrizione |
|---|---|
| `cliente` | Anagrafica clienti (nome, cognome, e-mail univoca, data di registrazione) |
| `indirizzo_spedizione` | Indirizzi di spedizione del cliente; il flag `principale` identifica quello di riferimento |
| `prodotto` | Catalogo prodotti (nome, descrizione, prezzo unitario, quantità disponibile) |
| `ordine` | Testata dell'ordine (cliente, data, stato, importo totale) |
| `dettaglio_ordine` | Righe d'ordine (ordine, prodotto, quantità, prezzo unitario al momento dell'acquisto) |
| `pagamento` | Pagamento dell'ordine (1:1): metodo, importo, stato |
| `spedizione` | Spedizione dell'ordine: tracking, date, stato, costo |
| `corriere` | Anagrafica corrieri (nessun dato nel dump) |

Stati dell'ordine: `in preparazione`, `spedito`, `consegnato`, `annullato`.

**Note di conversione MySQL → SQL Server** (documentate nell'intestazione di `supermercato_online/010_structure_and_sample_data.sql`):

- `AUTO_INCREMENT` → `IDENTITY(1,1)`
- `bigint unsigned` → `bigint`; `tinyint(1)` → `bit`
- `enum(...)` → `nvarchar` + vincolo `CHECK`
- `text` → `nvarchar(max)`; `varchar` → `nvarchar` (per preservare il contenuto `utf8mb4`)
- `datetime` / `CURRENT_TIMESTAMP` → `datetime2(0)` / `SYSDATETIME()`
- `ON UPDATE CASCADE` omesso (le chiavi referenziate sono colonne `IDENTITY`, non aggiornabili in SQL Server)

**Dati.** La struttura include pochi dati di esempio (2 clienti, 7 prodotti, 4 ordini). Lo script dei **dati demo** aggiunge in modo deterministico (i valori "casuali" derivano da MD5 dell'indice):

- 10 clienti, ciascuno con 1 o 2 indirizzi di spedizione in Italia;
- 100 prodotti in 10 categorie;
- 1000 ordini con data tra il 2025-01-01 e il 2026-10-31, con righe, pagamento e spedizione;
- volume di ordini in leggera crescita nel tempo, prodotti con vendite molto diseguali, ~4% di ordini annullati, ~12% di consegne in ritardo.

> ⚠️ Lo script dei dati demo **non va rieseguito** sullo stesso database: fallirebbe sul vincolo `UNIQUE` dell'e-mail dei clienti.

### Costi di acquisto (Excel)

`costi_acquisto_prodotti.xlsx`, foglio **Costi di acquisto**, colonne:

| Colonna | Significato |
|---|---|
| `id_prodotto` | Chiave del prodotto in `supermercato_online` |
| `nome_prodotto` | Nome del prodotto (informativo) |
| `valido_dal` | Data da cui il costo è valido |
| `costo_acquisto` | Costo di acquisto unitario |

I costi sono uno **storico a validità temporale**: ogni riga indica il costo di un prodotto a partire da `valido_dal`, fino alla riga successiva dello stesso prodotto. Il file contiene 200 righe (prezzi iniziali al 2025-01-01 più variazioni mensili fino a ottobre 2026).

Lo script `100_costo_acquisto_prodotti.sql` crea la tabella `dbo.costo_acquisto_prodotti` (chiave primaria `id_prodotto, valido_dal`) e la popola con **i valori del foglio Excel riportati come `INSERT`** nello script: il file `.xlsx` non viene letto a runtime. Se si modifica l'Excel, occorre rigenerare/aggiornare lo script (o ricaricare la tabella).

### Sorgente CSV: categorie dei prodotti

`prodotto_categorie.txt` è un file di testo UTF-8 con separatore `|` e intestazione:

```
id_prodotto|nome|categoria
1|Cornetti|Pane e prodotti da forno
2|Brioche|Pane e prodotti da forno
3|Cappuccino|Bevande
...
```

Contiene 107 prodotti distribuiti in 10 categorie: «Bevande», «Carne e pesce», «Casa e igiene», «Conserve e condimenti», «Dolci e snack», «Frutta e verdura», «Latticini e uova», «Pane e prodotti da forno», «Pasta, riso e cereali», «Surgelati e gelati».

La view `Dim.ProdottoView` legge dalla tabella **`dbo.prodotto_categorie`** (colonne `id_prodotto`, `nome`, `categoria`). Nessuno script del repository crea questa tabella: va **importata dal CSV** (ad esempio con *Import Flat File* di SSMS o con `BULK INSERT`) prima di eseguire `210_dimensions.sql`. Vedi [Installazione](#installazione-passo-passo).

### Anagrafica città

`110_citta.sql` crea `dbo.Citta` con latitudine e longitudine di 10 città italiane (Milano, Roma, Napoli, Bologna, Firenze, Palermo, Cagliari, Genova, Verona, Bari), usata per arricchire la dimensione cliente con coordinate geografiche (mappe in Power BI).

---

## Modello dimensionale

```
            ┌──────────────┐                    ┌──────────────┐
            │ Dim.Cliente  │                    │ Dim.Prodotto │
            │──────────────│                    │──────────────│
            │ ClienteKey PK│                    │ ProdottoKey PK│
            │ ClienteID BK │                    │ ProdottoID BK │
            │ Nome, Cognome│                    │ ProdottoNome  │
            │ Email        │                    │ Descrizione   │
            │ Indirizzo,CAP│                    │ PrezzoUnitario│
            │ Citta, Prov. │                    │ Categoria     │
            └──────▲───────┘                    └───────▲───────┘
                   │                                    │
                   │      ┌──────────────────────┐      │
                   └──────│ Fact.OrdiniDettaglio │──────┘
                          │──────────────────────│
                          │ OrdiniDettaglioKey PK│
                          │ OrdineNumero  ┐ BK   │
                          │ ProdottoKey   ┘ (FK) │
                          │ ClienteKey (FK)      │
                          │ DataOrdine           │
                          │ StatoOrdine          │
                          │ ImportoRicavo        │
                          │ ImportoCosto         │
                          └──────────────────────┘
```

### `Dim.Prodotto`

- **Business key:** `ProdottoID` (`prodotto.id_prodotto`).
- **Attributi:** nome, descrizione, prezzo unitario, **categoria** (da CSV; `<???>` se il prodotto non è presente nel file).
- Fonti: `supermercato_online.dbo.prodotto` + `dbo.prodotto_categorie`.

### `Dim.Cliente`

- **Business key:** `ClienteID` (`cliente.id_cliente`).
- **Attributi:** nome, cognome, descrizione completa, e-mail, data di registrazione, indirizzo, CAP, città, provincia, nazione.
- L'indirizzo è quello **principale** (`indirizzo_spedizione.principale = 1`) del cliente.

### `Fact.OrdiniDettaglio`

- **Granularità:** una riga per **riga d'ordine** (ordine × prodotto). Business key: `(OrdineNumero, ProdottoKey)`.
- **Chiavi esterne:** `ProdottoKey` → `Dim.Prodotto`, `ClienteKey` → `Dim.Cliente`.
- **Attributi degenerati:** `OrdineNumero`, `DataOrdine`, `StatoOrdine`.
- **Misure:**
  - `ImportoRicavo` = `prezzo_unitario × quantita` (prezzo effettivamente applicato nella riga d'ordine);
  - `ImportoCosto` = `costo_acquisto × quantita`, dove il costo è quello **in vigore alla data dell'ordine**, cioè la riga di `costo_acquisto_prodotti` con il `valido_dal` più recente tra quelli `<= data_creazione`. Se per quella data non esiste alcun costo, `ImportoCosto` è `NULL` (ad es. il prodotto 1 *Cornetti* ha costi solo dal 2025-05-01).
- Il margine si calcola nel livello di BI come `ImportoRicavo − ImportoCosto`.

### Colonne tecniche (presenti in tutte le tabelle `Dim` e `Fact`)

| Colonna | Scopo |
|---|---|
| `<Tabella>Key` | Chiave surrogata, generata da una `SEQUENCE` (`dbo.seq_<Schema>_<Tabella>`) tramite `DEFAULT` |
| `HistoricalHashKey` | Hash SHA-256 della business key |
| `ChangeHashKey` | Hash SHA-256 di tutti gli attributi/misure: serve a rilevare le modifiche |
| `InsertDatetime` / `UpdateDatetime` | Timestamp di inserimento e ultima modifica |
| `IsDeleted` | Cancellazione logica (`BIT`) |

---

## Pattern di caricamento (ETL)

Ogni tabella del DW segue lo stesso schema, composto da quattro oggetti:

1. **`SEQUENCE`** `dbo.seq_<Schema>_<Tabella>` per la chiave surrogata.
2. **View `<Schema>.<Tabella>View`**: contiene la logica di estrazione e trasformazione dalle sorgenti e calcola gli hash. Le colonne sono organizzate in tre blocchi: *campi per data warehouse*, *attributi*, *misure*.
3. **Tabella `<Schema>.<Tabella>`**: creata (una sola volta, se non esiste) con `SELECT TOP (0) … INTO` a partire dalla view, quindi completata con default sulla chiave surrogata, chiave primaria, indice univoco sulla business key e chiavi esterne.
4. **Stored procedure `<Schema>.usp_Merge_<Tabella>`**: allinea la tabella alla view con un'istruzione `MERGE`:
   - `WHEN MATCHED AND ChangeHashKey <>` → **aggiorna** la riga (dimensione di tipo SCD 1: sovrascrive, senza storicizzare);
   - `WHEN NOT MATCHED BY TARGET` → **inserisce** la riga;
   - `WHEN NOT MATCHED BY SOURCE` → **cancellazione logica** (`IsDeleted = 1`), senza rimuovere fisicamente la riga;
   - la clausola `OUTPUT` scrive ogni operazione in `audit.merge_log_details`.

Le righe cancellate logicamente vengono escluse dalle view `vPOWERBI`; la view del fatto fa join solo con dimensioni non cancellate (`IsDeleted = 0`).

Gli script sono **ri-eseguibili**: view e stored procedure usano `CREATE OR ALTER`, tabelle e sequence sono create solo se mancanti, e in coda a ogni script la `usp_Merge_*` viene eseguita per popolare la tabella.

Lo scheletro di tabella + `MERGE` non è scritto a mano: viene generato da `audit.usp_CreateScriptFromTableView` (vedi sotto), come si vede dai commenti `--EXEC audit.usp_CreateScriptFromTableView …` negli script.

---

## Schema `audit`

Definito in `020_audit.sql`:

| Oggetto | Descrizione |
|---|---|
| `audit.merge_log_details` | Una riga per ogni inserimento/aggiornamento/cancellazione eseguito dai `MERGE` (data, azione, tabella, chiave) |
| `audit.merge_logView` / `audit.merge_log` | Conteggi aggregati per esecuzione e tabella (righe inserite, aggiornate, cancellate) |
| `audit.usp_compact_merge_log @daysToKeep` | Consolida il dettaglio in `merge_log` e ripulisce `merge_log_details` |
| `audit.EventLog`, `audit.EventSubElaboration` | Log degli eventi di elaborazione |
| `audit.usp_LogEvent`, `audit.usp_LastLog` | Scrittura e lettura del log eventi |
| `audit.usp_refresh_all_views` | Aggiorna i metadati di tutte le view, segnalando eventuali errori |
| `audit.ufn_TimestampToASCII` | Utility di formattazione timestamp |
| `audit.usp_CreateScriptFromTableView` | Genera lo script di creazione tabella + `usp_Merge_*` a partire da una view |
| `audit.vDependencies` | Dipendenze tra gli oggetti del database |

Esempio di consultazione dell'esito dei caricamenti:

```sql
SELECT * FROM audit.merge_logView ORDER BY merge_datetime DESC, full_olap_table_name;
```

---

## Strato di presentazione `vPOWERBI`

Le view dello schema `vPOWERBI` espongono solo le righe non cancellate, con **nomi di colonna leggibili** (con spazi) pensati per l'utente finale:

| View | Contenuto |
|---|---|
| `vPOWERBI.Prodotto` | `ProdottoKey`, ID prodotto, Nome, Descrizione, Prezzo unitario, Categoria prodotto |
| `vPOWERBI.Cliente` | `ClienteKey`, ID, Descrizione, Email, Data registrazione, Indirizzo, CAP, Città, Provincia, Nazione, **Latitudine, Longitudine** (join con `dbo.Citta`) |
| `vPOWERBI.OrdiniDettaglio` | Numero ordine, `ProdottoKey`, `ClienteKey`, Data ordine, Stato ordine, Importo ricavo, Importo costo |

L'accesso è concesso tramite `030_users.sql` agli utenti `dw_reader` e `dw_corso`, ai quali è assegnato il solo permesso `SELECT` sullo schema `vPOWERBI`.

---

## Prerequisiti

- **Microsoft SQL Server** (lo script di creazione imposta il *compatibility level* 170, ovvero SQL Server 2025; per versioni precedenti adattare il valore). L'istanza può essere anche un container Docker/Linux: i percorsi dei file del database in `000_create_database.sql` sono `/var/opt/mssql/data/…`.
- **SQL Server Management Studio (SSMS)** per aprire i progetti `.ssmssqlproj`/la soluzione `.slnx` ed eseguire gli script.
- Il database **`supermercato_online`** deve trovarsi sulla **stessa istanza** del DW.
- Due **login** a livello di server chiamati `dw_reader` e `dw_corso` (lo script `030_users.sql` crea gli *utenti* nel database, ma non i login: vedi sotto).
- *(Facoltativo)* **Power BI Desktop** per `SupermercatoOnlineDW.pbix`, **Excel** per `SupermercatoOnlineDW.xlsx`.

---

## Installazione passo-passo

### 1. Creare il database sorgente `supermercato_online`

Eseguire in ordine gli script della cartella `supermercato_online/` (oppure, in alternativa, i file in `2026-11-15.Dati demo/`):

| Ordine | `supermercato_online/` | Equivalente in `2026-11-15.Dati demo/` |
|---|---|---|
| 1 | `000_create_database.sql` | – |
| 2 | `010_structure_and_sample_data.sql` | `supermercato_online_full_T-SQL.sql` |
| 3 | `020_demo_data.sql` | `supermercato_online_dati_demo_T-SQL.sql` |

> `000_create_database.sql` esegue un `DROP DATABASE IF EXISTS` su `supermercato_online`: attenzione se il database esiste già.

> Per ripartire dall'originale MySQL/MariaDB, usare i dump in `2026-11-14.Dump/` e `supermercato_online_dati_demo.sql`.

### 2. Creare i login richiesti

```sql
CREATE LOGIN dw_reader WITH PASSWORD = '<password-robusta>';
CREATE LOGIN dw_corso  WITH PASSWORD = '<password-robusta>';
```

### 3. Creare il data warehouse

Eseguire, nell'ordine, gli script di `SupermercatoOnlineDW/`:

1. `000_create_database.sql` — **ricrea** il database (`DROP DATABASE IF EXISTS`). Controllare/adattare i percorsi dei file `.mdf`/`.ldf` e il *compatibility level*.
2. `010_schemata.sql`
3. `020_audit.sql`
4. `030_users.sql`
5. `100_costo_acquisto_prodotti.sql`
6. `110_citta.sql`
7. **Importare il CSV delle categorie** (vedi sotto).
8. `210_dimensions.sql`
9. `310_fact_tables.sql`
10. `410_vPOWERBI.sql`

### 4. Importare le categorie dei prodotti

Il passo 7 deve produrre la tabella `dbo.prodotto_categorie` nel database `SupermercatoOnlineDW`. Con `BULK INSERT`, ad esempio:

```sql
USE SupermercatoOnlineDW;
GO

CREATE TABLE dbo.prodotto_categorie (
    id_prodotto INT           NOT NULL PRIMARY KEY,
    nome        NVARCHAR(100) NULL,
    categoria   NVARCHAR(100) NOT NULL
);
GO

BULK INSERT dbo.prodotto_categorie
FROM 'C:\percorso\prodotto_categorie.txt'   -- percorso visibile dal server SQL
WITH (
    FIRSTROW        = 2,          -- salta l'intestazione
    FIELDTERMINATOR = '|',
    ROWTERMINATOR   = '0x0a',     -- usare '0x0d0a' se il file ha terminatori CRLF
    CODEPAGE        = '65001'     -- UTF-8
);
GO
```

In alternativa si può usare la procedura guidata **Importa file flat** di SSMS (clic destro sul database → *Attività* → *Importa file flat*), con delimitatore `|`.

### 5. Verifica

```sql
USE SupermercatoOnlineDW;

SELECT COUNT(*) AS prodotti FROM Dim.Prodotto;
SELECT COUNT(*) AS clienti  FROM Dim.Cliente;
SELECT COUNT(*) AS righe    FROM Fact.OrdiniDettaglio;

-- Ricavi, costi e margine per categoria
SELECT  P.[Categoria prodotto],
        SUM(O.[Importo ricavo])                        AS Ricavi,
        SUM(O.[Importo costo])                         AS Costi,
        SUM(O.[Importo ricavo] - O.[Importo costo])    AS Margine
FROM vPOWERBI.OrdiniDettaglio O
JOIN vPOWERBI.Prodotto P ON P.ProdottoKey = O.ProdottoKey
GROUP BY P.[Categoria prodotto]
ORDER BY Ricavi DESC;
```

---

## Aggiornare il data warehouse

Dopo che la sorgente cambia (nuovi ordini, clienti, prodotti, categorie) è sufficiente rieseguire le stored procedure di merge, **rispettando l'ordine dimensioni → fatti**:

```sql
EXEC Dim.usp_Merge_Prodotto;
EXEC Dim.usp_Merge_Cliente;
EXEC Fact.usp_Merge_OrdiniDettaglio;

EXEC audit.usp_compact_merge_log @daysToKeep = 7;   -- opzionale: manutenzione del log
```

Il risultato di ogni esecuzione è consultabile in `audit.merge_logView`. Le procedure possono essere pianificate con SQL Server Agent (o equivalente) come un unico job a tre step.

### Aggiungere una nuova dimensione o tabella dei fatti

1. Scrivere la view `<Schema>.<Nome>View` con i tre blocchi di colonne (campi DW, attributi, misure).
2. Generare lo script con `EXEC audit.usp_CreateScriptFromTableView @schemaName = '…', @tableName = '…';`
3. Salvare il risultato nello script `2xx`/`3xx` appropriato e aggiungere una nuova view in `vPOWERBI`.

---

## Report e presentazioni

- **`SupermercatoOnlineDW.pbix`** — report Power BI che consuma lo strato `vPOWERBI`.
- **`SupermercatoOnlineDW.xlsx`** — cartella Excel con modello dati (Power Query sulle view `vPOWERBI.Cliente`, `vPOWERBI.OrdiniDettaglio`, `vPOWERBI.Prodotto`) e tabelle pivot.
- **`SupermercatoOnlineDW.pptx`**, **`SupermercatoOnlineDW - CodicePlastico.pptx`** / **`.pdf`** — presentazione del progetto.

Per ricollegare il report o la cartella Excel alla propria istanza, aggiornare l'origine dati (server e database `SupermercatoOnlineDW`) e autenticarsi con `dw_reader` (o `dw_corso`).

---

## Note e limiti noti

Il progetto è un *proof-of-concept* e ha alcune semplificazioni volute o da tenere presenti:

- **Nessuna storicizzazione delle dimensioni** (SCD tipo 1): una modifica di un attributo sovrascrive il valore precedente.
- **Nessuna dimensione Data**: `DataOrdine` è un attributo della tabella dei fatti.
- **`310_fact_tables.sql` esegue un `DROP TABLE IF EXISTS Fact.OrdiniDettaglio`** attivo prima della creazione: ogni esecuzione dello script ricostruisce la tabella dei fatti da zero. Se non si vuole questo comportamento, commentare la riga (come fatto per `Dim.*`).
- **`110_citta.sql` non è ri-eseguibile**: `CREATE TABLE` e `INSERT` non sono protetti da controlli di esistenza.
- **`100_costo_acquisto_prodotti.sql`** carica i costi una sola volta (solo se la tabella non esiste): per aggiornarli occorre ricreare o aggiornare la tabella.
- **`dbo.prodotto_categorie` non è creata da alcuno script**: va importata manualmente dal CSV prima di `210_dimensions.sql`. Se la tabella manca, la creazione della view `Dim.ProdottoView` fallisce.
- Prodotti senza costo valido alla data dell'ordine hanno `ImportoCosto = NULL` (e quindi margine non calcolabile).
- Il DW non carica `pagamento`, `spedizione` e `corriere`: oggi il modello copre solo vendite (ricavi/costi) per cliente e prodotto.
- Gli script di creazione dei database eseguono `DROP DATABASE IF EXISTS`: non lanciarli su istanze con dati da conservare.
- I login `dw_reader`/`dw_corso` e le relative password non fanno parte del repository.
