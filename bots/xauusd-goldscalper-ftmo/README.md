# XAUUSD · GoldScalper FTMO 2-Step (Ercole)

Expert Advisor MQL5 autonomo per XAUUSD M15 su MT5, pensato per una VPS Windows. Usa il conto del grafico, anche con il suffisso del broker, e non richiede Python, DLL, credenziali o collegamenti tra conti.

| File | Contenuto |
|---|---|
| [GoldScalper_FTMO_2Step_Ercole.mq5](GoldScalper_FTMO_2Step_Ercole.mq5) | Sorgente completo dell'EA |
| [LICENSE](LICENSE) | Licenza MIT con il copyright originale di Kla1524 |
| [GSF2_ftmo_events_XAUUSD.template.csv](GSF2_ftmo_events_XAUUSD.template.csv) | Modello del file eventi FTMO per il finanziato Standard |
| [tests/](tests/) | Test di logica e controllo g++ eseguibili senza MetaTrader |

## Strategia riprodotta

Segnale, filtri e uscite provengono da [GoldScalperM15 v1.53](https://github.com/Kla1524/GoldScalperM15/blob/8bf6dfcbe5cb9ea9dd466f2ac299a2700f9debd6/GoldScalperM15.mq5) (commit `8bf6dfc`, licenza MIT).

- Range asiatico 00:00–08:00 **ora server**, segnale alla prima chiusura M15 oltre il massimo (BUY) o il minimo (SELL), con la chiusura precedente ancora dentro il range.
- Filtro ATR(14) giornaliero ≥ 1,6% del prezzo e punteggio direzionale 0–4 (EMA50 D1, EMA200 H1, ADX(14) H1 tra 20 e 30, RSI(14) ≥ 70 nella direzione), minimo 1.
- Stop iniziale sul server a 4 × ATR(14) M15. TP, pareggio e trailing sono disattivati per default.
- Nessun nuovo trade dalle 18:00 server; chiusura giornaliera alle 20:00, il venerdì alle 21:00; session guard originale (settimane con ora legale sfasata e festivi USA a chiusura anticipata).
- Un ingresso al giorno server per default (`InpMaxTradesPerDay`), filtri di spread, orario, pausa di 20 minuti dopo una perdita e filtro news originale ±15 minuti sugli eventi USD ad alto impatto.

Rispetto all'originale sono stati tolti la modalità test di sistema, il pulsante Test, la console PowerShell con i suoi comandi, il popup di verifica del conto e l'ingresso con ordini stop. Il dimensionamento a rischio % dell'equity e i blocchi originali di drawdown e serie di perdite sono sostituiti dal livello FTMO descritto sotto.

## Livello FTMO 2-Step

**Giorno FTMO.** Va da mezzanotte a mezzanotte Europe/Prague con le regole storiche dell'ora legale, anche nel tester. Il segnale e le uscite restano in ora server. Il modello dell'ora server predefinito è GMT+2/GMT+3 con ora legale USA, quello del server FTMO; nelle settimane sfasate di marzo e ottobre la mezzanotte di Praga cade alle 02:00 server invece che all'01:00.

**Pavimenti.** Con C capitale iniziale, B saldo dell'intero conto alle 00:00 di Praga ed E equity corrente:

- ufficiali FTMO: giornaliero `B − 0,05·C`, complessivo statico `0,90·C`;
- operativo: `F = max(B − p·C, C·(1 − q))`, con p = 4% e q = 8% per default (massimi 5% e 10%).

Quando E raggiunge `B − p·C` scatta un blocco giornaliero fino alla mezzanotte di Praga. Quando raggiunge `C·(1 − q)` scatta un blocco complessivo che resta salvato per il conto. Il blocco ferma prima gli ingressi e salva lo stato, poi cancella i pendenti e chiude le posizioni di questo EA. La liquidazione dell'intero conto richiede `InpLiquidateAccount = true`. Il blocco complessivo si rimuove solo scrivendo `RESET-<login>` in `InpResetTotalBlock`.

**Budget.** N quote giornaliere sul conto (default 4) sono distinte dal massimo di ingressi dell'EA (default 1). Le quote contano una sola volta ogni ordine d'ingresso eseguito nel giorno FTMO (fill parziali raggruppati), ogni pendente attivo e ogni richiesta in corso, per tutti i sistemi del conto.

```
R = rischio da prezzo eseguibile a SL (posizioni) + da ingresso previsto a SL (pendenti)
    + sole spese future + richieste in corso, su tutti i simboli
H = max(0, E − F − R)
budget = min(p·C / N, H / N_rimaste, T·C)        T = 0,50% di C per default
lotti  = budget / perdita totale stimata per 1 lotto, arrotondati per difetto al passo
```

La perdita per 1 lotto somma `OrderCalcProfit` dall'ingresso eseguibile (BUY Ask, SELL Bid) allo SL, slippage prudente sullo stop e deviazione d'ingresso, commissioni di apertura e chiusura, fee extra e swap previsto quando il trade può superare il rollover. La commissione può essere fissa per lotto e lato oppure in percentuale del controvalore per lato. Una commissione **sconosciuta** blocca gli ingressi, mentre zero è un valore esplicito. Lo spread non viene sommato due volte, perché l'ingresso è già al prezzo eseguibile. Per le posizioni aperte si sommano solo le spese future, dato che flottante, swap maturato e commissione d'ingresso sono già nell'equity. Prima dell'invio l'EA ripete tutti i controlli sotto un lock condiviso dalle istanze del terminale e prenota il rischio. Verifica poi retcode, prezzo, volume e SL effettivi, e riconcilia rifiuti, timeout e fill prima di un nuovo tentativo.

**Sospensioni.** Gli ingressi si fermano, con la causa scritta nel Journal, quando il fuso misurato non coincide con il modello, B non è ricostruibile, il terminale è disconnesso, una posizione o un pendente del conto non ha SL, oppure il rischio di un simbolo non è calcolabile.

**Persistenza.** In `Common\Files\GSF2_state_<login>_<server>.txt` restano B, giorno FTMO, blocchi, ingressi osservati, ultimo segnale gestito e pausa dopo perdita. Dopo un riavvio o una mezzanotte passata offline, B viene ricostruito dal saldo attuale meno i movimenti successivi alla mezzanotte e riconciliato con il valore salvato, usando il maggiore dei due. Le richieste in corso sono variabili globali del terminale `GSF2R|<login>|…`.

## Fasi

| Fase (`InpPhase`) | News FTMO | Weekend e pause > 2 ore |
|---|---|---|
| Valutazione | non vincolate | non vincolati |
| FTMO Account Standard | chiude ed elimina i pendenti 5 min prima della finestra −2/+2 min; nessun ingresso 15 min prima; nessuna esecuzione dell'EA dentro la finestra | chiude 15 min prima della pausa |
| FTMO Account Swing | non vincolate | non vincolati |

In tutte le fasi restano le uscite orarie e del venerdì della strategia originale.

Il calendario FTMO non è leggibile da MQL5. Sul finanziato Standard l'EA usa il file `Common\Files\GSF2_ftmo_events_XAUUSD.csv`, con orari UTC e una riga `#coverage`. Vedi il [modello](GSF2_ftmo_events_XAUUSD.template.csv). Live aggiunge, per prudenza, gli eventi USD ad alto impatto del calendario MT5. Se il file non copre il periodo fino alla prossima chiusura, gli ingressi restano sospesi e il Journal indica il buco di copertura. Come approssimazione storica si può indicare in `InpFtmoNewsFile` l'esportazione `GS15_news_USD.csv`, che l'EA scrive dal calendario MT5 su un grafico live; ne usa solo gli eventi USD ad alto impatto.

Regole consultate il 2026-12-01 dagli estratti delle pagine ufficiali: [Trading Objectives](https://ftmo.com/en/trading-objectives/), [news](https://ftmo.com/en/faq/can-i-trade-news/), [overnight e weekend](https://ftmo.com/en/faq/can-i-hold-positions-overnight-or-over-the-weekend/). Prima dell'uso ricontrollale e verifica il calendario degli eventi riservati.

## Compilazione in MetaEditor (F7)

1. Copia `GoldScalper_FTMO_2Step_Ercole.mq5` in `MQL5\Experts\` della cartella dati del terminale (File → Apri cartella dati).
2. Aprilo in MetaEditor e premi **F7**. La libreria `Trade\Trade.mqh` è quella standard di MT5.
3. Nel terminale abilita il trading algoritmico e trascina l'EA su un grafico XAUUSD M15. Il Journal mostra la configurazione, B e i pavimenti.

## Strategy Tester con tick reali

1. Expert `GoldScalper_FTMO_2Step_Ercole`, simbolo XAUUSD del broker, timeframe M15.
2. Modello **Ogni tick basato su tick reali**, deposito 100000 USD (uguale a `InpInitialCapital`), leva del conto reale.
3. `InpServerTZ`: GMT+2/+3 con ora legale USA per FTMO. Nel tester l'offset misurato non esiste e l'EA si sospende se lo scegli.
4. Per il filtro news originale serve `Common\Files\GS15_news_USD.csv`, esportato automaticamente da un grafico live. Per il finanziato Standard serve anche il file eventi FTMO del periodo.
5. Imposta `InpCommMode` e `InpCommValue` secondo la specifica del simbolo del broker. Il default `0,0014%` del controvalore per lato è una stima prudente da verificare: dopo il primo trade l'EA confronta la commissione reale con il modello e avvisa se la sottostima.

## Test

```
python3 bots/xauusd-goldscalper-ftmo/tests/run_tests.py
```

Il runner richiede Python 3.9 o successivo con zoneinfo e g++. Compila come C++ il blocco di funzioni pure dell'EA e lo confronta con il database tz. Poi controlla l'intero EA con g++ su uno strato MT5 fittizio, verificando identificatori, tipi e gruppi di proprietà, oltre agli argomenti di ogni `StringFormat` e `PrintFormat`.

**Eseguiti in questo repository (2026-12-01):** 65 verifiche superate, 0 fallite.

- B = 102000 → pavimento giornaliero ufficiale 97000.
- Budget 1000, costo 1031 per lotto, passo 0,01 → 0,96 lotti.
- B = 100000, E = 97900, p = 4%, q = 8%, R = 400, due quote rimaste → F 96000, H 1500, quota da H 750 USD. Il budget finale è 500 con T = 0,50% e 750 con T = 1%.
- Conto flat da 100k con N = 4 → quota 1000; budget 500 con T = 0,50% e 1000 con T = 1%.
- Cambio d'ora: offset di Praga su circa 500 000 istanti dal 1981 al 2037, ora server GMT+2/+3 USA su circa 447 000 istanti dal 1987 al 2037, mezzanotti di Praga in UTC e in ora server per ogni giorno, tutti senza errori. Le settimane sfasate del 2026 danno 02:00 server.
- Riavvio: riconciliazione di B (salvato e ricostruito, primo giorno, storico assente). Sulle posizioni aperte, flottante più R danno la perdita dall'ingresso senza doppio conteggio.
- Fill parziali e pendenti raggruppati per ordine.
- Richieste contemporanee simulate in sequenza sotto lock: la somma delle prenotazioni non supera H e la terza richiesta trova zero quote.
- Swap previsto, soglie operative, finestre news FTMO.
- Controllo g++ dell'intero EA: 0 errori, 0 warning; formati: 0 discrepanze.

**Da eseguire su MT5:**

- [ ] compilazione F7 in MetaEditor, con build, errori e warning;
- [ ] backtest con tick reali;
- [ ] riavvio del terminale su demo con una posizione aperta;
- [ ] fill parziali reali (dipendono dal server);
- [ ] due istanze o due EA sullo stesso conto che inviano insieme;
- [ ] weekend del cambio d'ora live con il controllo dell'offset;
- [ ] finestra news FTMO su demo Standard.

## Limiti noti

- Il lock coordina le istanze dello **stesso terminale**. Gli EA di altri terminali sullo stesso conto sono contati tramite posizioni e pendenti, ma non le loro richieste in transito.
- Le regole dei fusi sono modellate per Praga dal 1981 e per l'ora legale USA dal 1987. Per date precedenti l'EA si sospende.
- Per gli swap con modalità diverse da punti, valuta del deposito o interesse serve `InpSwapFallbackLot`. Con la chiusura giornaliera alle 20:00 lo swap previsto dell'EA è zero.
- Uno SL può subire slippage o gap oltre la stima prudente: il rischio effettivo può superare il budget.
