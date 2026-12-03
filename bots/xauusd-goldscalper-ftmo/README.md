# XAUUSD · GoldScalper FTMO 2-Step

[GoldScalper_FTMO_2Step_Ercole.mq5](GoldScalper_FTMO_2Step_Ercole.mq5) è un Expert Advisor MQL5 autonomo per XAUUSD M15. Il segnale e le uscite vengono da [GoldScalperM15 v1.53](https://github.com/Kla1524/GoldScalperM15/blob/8bf6dfcbe5cb9ea9dd466f2ac299a2700f9debd6/GoldScalperM15.mq5) di Kla1524, licenza MIT ([LICENSE](LICENSE)). La gestione del conto segue le regole FTMO 2-Step. L'EA lavora sul conto e sul simbolo del grafico, anche con suffisso del broker, senza DLL, Python o collegamenti tra conti.

## Strategia (dall'originale)

- Range asiatico dalle 00:00 alle 08:00 ora server. Ingresso alla prima chiusura M15 oltre il massimo (BUY) o il minimo (SELL), dalle 08:00 alle 18:00 server.
- Filtri originali: ATR(14) D1 ≥ 1,6% del prezzo, punteggio direzionale ≥ 1 su 4 (EMA50 D1, EMA200 H1, ADX(14) H1 tra 20 e 30, RSI(14) M15 ≥ 70 nella direzione), spread ≤ 1,00, pausa di 20 minuti dopo una perdita, filtro news USD ad alto impatto ±15 minuti.
- Stop iniziale sul server a 4 × ATR(14) M15 della barra chiusa. TP, pareggio e trailing sono spenti per default.
- Uscite originali: chiusura giornaliera alle 20:00 server, venerdì alle 21:00, session guard (settimane con ora legale USA/UE sfasata, festivi USA con chiusura anticipata). In più l'EA chiude 10 minuti prima di ogni pausa di mercato oltre 2 ore letta dalla tabella sessioni del broker.
- Un ingresso al giorno server. La barra del segnale viene salvata prima dell'invio, quindi lo stesso segnale non riparte dopo un riavvio.

Sono stati tolti pannello a pulsanti, console PowerShell, ordini di prova (`InpTestMode` e pulsante Test), modalità stop-entry, blocchi per drawdown e serie di perdite e limite giornaliero del 3%. Al loro posto agiscono le regole FTMO descritte sotto.

## Regole FTMO

Le regole sono state verificate il 01/12/2026 sulle pagine ufficiali FTMO: [Trading Objectives](https://ftmo.com/en/trading-objectives/), [news](https://ftmo.com/en/faq/can-i-trade-news/) e [weekend](https://ftmo.com/en/faq/can-i-hold-positions-overnight-or-over-the-weekend/).

| Grandezza | Formula nell'EA |
|---|---|
| Giorno FTMO | Da mezzanotte a mezzanotte Europe/Prague, con l'ora legale UE storica (dal 1981). È separato dall'ora server del segnale. |
| B | Saldo dell'intero conto alle 00:00 di Praga. Si ricostruisce dal saldo attuale meno i movimenti successivi alla mezzanotte, poi si confronta col valore salvato e, se differiscono, prevale il maggiore. |
| Pavimenti ufficiali | B − 0,05 × C (giornaliero) e 0,90 × C (complessivo, statico) |
| Pavimento operativo | F = max(B − p × C, C × (1 − q)), con p = 4% e q = 8% per default (massimi 5% e 10%) |
| R | Rischio di posizioni e ordini fino allo SL, prenotazioni delle altre istanze e solo le spese future, su tutti i simboli e magic |
| H | max(0, E − F − R), dove E è `ACCOUNT_EQUITY` |
| Budget | min(p × C / N, H / N_rimaste, T × C), con N = 4 quote e T = 0,50% di C per default |
| Lotti | budget / costo per 1 lotto, arrotondato per difetto a `SYMBOL_VOLUME_STEP` |

Il costo per 1 lotto è la somma di queste voci:

- perdita da `OrderCalcProfit` tra l'ingresso eseguibile (BUY all'Ask, SELL al Bid) e lo SL;
- slippage prudente allo SL e all'ingresso (30 punti ciascuno per default);
- commissione di apertura e di chiusura;
- fee extra;
- swap previsto, se la posizione può superare il rollover (con le uscite originali non succede).

La commissione può essere sconosciuta, zero, fissa per lotto e lato, oppure una percentuale del controvalore per lato. Con tariffa sconosciuta l'EA usa una riserva prudente, mai zero, oppure sospende gli ingressi se `InpUnknownCostAction` lo chiede. Ogni tentativo scrive nel Journal tutte le voci usate.

Le spese già contabilizzate nell'equity non si contano due volte:

- spread e swap maturato sono già nell'equity;
- per le posizioni aperte si aggiunge solo il lato di chiusura, perché la commissione di apertura è già nel saldo.

Quando E scende fino a una soglia operativa, l'EA blocca prima gli ingressi e poi avvia le uscite. Per default cancella i pendenti e chiude le posizioni di questo EA. La liquidazione dell'intero conto richiede `InpLiquidateAccountOnBlock = true`. Il blocco giornaliero dura fino alla mezzanotte di Praga. Quello complessivo resta salvato per conto e server finché non lo rimuovi con `InpResetTotalBlock`.

L'EA sospende i nuovi ingressi, con la causa nel Journal, quando:

- mancano dati;
- il fuso misurato non coincide col modello;
- il saldo di mezzanotte non è ricostruibile;
- sul conto ci sono posizioni o ordini senza SL.

### Fasi

| Fase | News FTMO | Pause oltre 2 ore |
|---|---|---|
| Valutazione (Challenge e Verification) | Nessuna restrizione FTMO, resta il filtro strategico | Uscite originali più la chiusura prima delle pause |
| Finanziato Standard | Chiusura e cancellazione 5 minuti prima della finestra ufficiale ±2 minuti (evento − 7 min). Nessun nuovo ingresso nei 30 minuti precedenti la chiusura. Nessuna esecuzione dentro la finestra | Chiusura obbligatoria prima della pausa |
| Finanziato Swing | Nessuna restrizione FTMO | Uscite originali più la chiusura prima delle pause |

Gli eventi FTMO stanno nel file `Common\Files\GSF_ftmo_news_XAUUSD.csv`, con orari UTC (modello in [dati](dati/GSF_ftmo_news_XAUUSD_modello.csv)). Lo stesso file vale nel live e nel tester, quindi gli orari sono riproducibili. La riga `#coverage_utc` dichiara il periodo controllato. Fuori da quel periodo l'EA segnala il buco di copertura e, per default, sospende gli ingressi. Gli eventi USD ad alto impatto del calendario MT5 si aggiungono come riserva.

## MetaEditor (F7)

1. In MT5 apri **File → Apri cartella dati** e copia il `.mq5` in `MQL5\Experts\`.
2. Apri il file in MetaEditor e premi **F7**. La scheda *Errori* deve mostrare 0 errori. Annota build, errori e warning.
3. Trascina l'EA su un grafico XAUUSD (anche con suffisso) e abilita *Algo Trading*.

## Strategy Tester con tick reali

1. Esporta lo storico news da un grafico live: l'EA scrive `Common\Files\GS15_news_USD.csv` al primo avvio, nello stesso formato dell'originale. Per la fase Standard prepara anche `GSF_ftmo_news_XAUUSD.csv`.
2. Usa questa configurazione: simbolo XAUUSD del broker, periodo M15, modello **Ogni tick basato su tick reali**, deposito 100000 USD (uguale a `InpInitialCapital`), ritardo reale o 100 ms.
3. Imposta `InpServerTz`: GMT+2/+3 con ora legale USA per FTMO e per la maggior parte dei broker. Nel tester l'ora GMT non esiste, quindi Praga e news si calcolano con questo modello storico.
4. Imposta commissioni reali del conto (`InpCommissionMode` e valori) e controlla nel Journal le righe "Budget" e "Eseguito".
5. Per ogni backtest registra versione del codice, simbolo, periodo, modello di tick, costi e numero di operazioni.

## Verifiche

`python3 bots/xauusd-goldscalper-ftmo/test/run.py`, dalla radice del repository, estrae dal `.mq5` la sezione `GSF_PURE` e la compila in C++ con [test/gsf_shim.hpp](test/gsf_shim.hpp). Le funzioni provate sono quindi quelle dell'EA. Esito attuale: **93 verifiche superate, 0 fallite**.

`python3 bots/xauusd-goldscalper-ftmo/test/check_compile.py` compila in C++ l'intero sorgente con le dichiarazioni tipizzate dell'API MQL5 in [test/mql5_api.hpp](test/mql5_api.hpp). Controlla anche i `StringFormat`/`PrintFormat` (specificatori e argomenti) e le strutture passate per valore. Esito attuale: nessun errore né warning. È un controllo di sintassi e tipi, non sostituisce F7 in MetaEditor.

| Caso | Risultato |
|---|---|
| B = 102000 | pavimento giornaliero ufficiale 97000 |
| budget 1000, costo 1031 per lotto, passo 0,01 | 0,96 lotti |
| B 100000, E 97900, p 4%, q 8%, R 400, due quote rimaste | F 96000, H 1500, quota da H 750; budget finale 500 con T = 0,50% |
| conto flat 100k, N = 4 | 1000 per quota; budget 500 con T = 0,50%, 1000 con T = 1% |
| cambio d'ora | Praga a marzo e ottobre 2026; mezzanotte di Praga in ora server nelle settimane sfasate USA/UE; regole USA prima del 2007; andata e ritorno server ↔ UTC per tutto il 2026 |
| riavvio e mezzanotte offline | ricostruzione di B dopo chiusure e commissioni; primo deposito; riconciliazione; segnale già gestito |
| fill parziali | tre fill e resto attivo dello stesso ordine contano una quota |
| richieste contemporanee | lock condiviso, prenotazione vista dall'altra istanza, lock e prenotazioni scaduti |
| news FTMO e pause | sequenza dei minuti attorno all'evento, lettura del file e copertura, pausa del weekend e pausa infrasettimanale |

Da eseguire su MT5, perché richiedono il terminale:

- compilazione F7 con build, errori e warning;
- backtest con tick reali e confronto dei segnali con l'originale sullo stesso periodo;
- riavvio del terminale con una posizione aperta e durante un invio;
- due grafici di simboli diversi con questo EA per il lock condiviso;
- fill parziali su un conto che li produce;
- blocco giornaliero e complessivo su demo con soglie p e q ridotte;
- fase Standard con un evento del file.

## Limiti noti

- Gli eventi FTMO vanno copiati dal calendario FTMO. Nessuna API MT5 li fornisce.
- Le festività senza tick non compaiono nella tabella sessioni. Le copre la chiusura giornaliera delle 20:00.
- Per posizioni di altri simboli lo slippage allo SL non viene stimato. La commissione di chiusura si stima uguale a quella di apertura.
- `InpServerTz` deve corrispondere al broker. Nel live l'EA confronta il modello col fuso misurato e sospende gli ingressi se differiscono.
