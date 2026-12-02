// Verifiche della sezione GSF_PURE di GoldScalper_FTMO_2Step_Ercole.mq5.
// Il sorgente MQL5 viene incluso così com'è (solo gli array dinamici sono
// riscritti da run.py come MqlArr<T>), quindi si prova lo stesso codice dell'EA.
#include "gsf_shim.hpp"
#include "pure_body.hpp"

#include <cstdlib>
#include <iostream>

static int g_fail = 0, g_pass = 0;

static void ok(bool cond, const string& what)
{
   if(cond) { g_pass++; std::cout << "  OK   " << what << "\n"; }
   else     { g_fail++; std::cout << "  FAIL " << what << "\n"; }
}
static void near(double got, double want, const string& what, double tol = 1e-9)
{
   char b[256];
   std::snprintf(b, sizeof(b), "%s = %.6f (atteso %.6f)", what.c_str(), got, want);
   ok(std::fabs(got - want) <= tol, b);
}
static string ts(datetime t)
{
   std::tm tm{};
   time_t x = (time_t)t;
   gmtime_r(&x, &tm);
   char b[32];
   std::strftime(b, sizeof(b), "%Y.%m.%d %H:%M:%S", &tm);
   return b;
}
static datetime T(int y, int m, int d, int h = 0, int mi = 0, int s = 0)
{
   return GsfMakeTime(y, m, d, h, mi) + s;
}
static void eqTime(datetime got, datetime want, const string& what)
{
   ok(got == want, what + " = " + ts(got) + " (atteso " + ts(want) + ")");
}

int main()
{
   std::cout << "== Casi numerici richiesti ==\n";
   near(GsfOfficialDailyFloor(102000, 100000), 97000, "pavimento giornaliero ufficiale con B=102000, C=100000");
   near(GsfLotsFromBudget(1000, 1031, 0.01, 0.01, 100), 0.96, "lotti con budget 1000, costo 1031 per lotto, passo 0.01");
   {
      double C = 100000, B = 100000, E = 97900, p = 0.04, q = 0.08, R = 400;
      double F = GsfOpFloor(B, C, p, q);
      double H = GsfHeadroom(E, F, R);
      near(F, 96000, "F = max(B - pC, C(1-q)) con B=100000, p=4%, q=8%");
      near(H, 1500, "H = max(0, E - F - R) con E=97900, R=400");
      near(H / 2, 750, "quota da H con due quote rimaste (prima degli altri tetti)");
      near(GsfBudget(C, p, 4, 2, H, 0.005), 500, "budget finale con T=0,50% (min(1000, 750, 500))");
      near(GsfBudget(C, p, 4, 2, H, 0.010), 750, "budget finale con T=1% (min(1000, 750, 1000))");
   }
   {
      double C = 100000, F = GsfOpFloor(100000, C, 0.04, 0.08), H = GsfHeadroom(100000, F, 0);
      near(0.04 * C / 4, 1000, "conto flat 100k, budget 4%, N=4: riserva per quota");
      near(GsfBudget(C, 0.04, 4, 4, H, 0.005), 500, "conto flat, T=0,50%: budget effettivo");
      near(GsfBudget(C, 0.04, 4, 4, H, 0.010), 1000, "conto flat, T=1%: budget effettivo");
      near(GsfBudget(C, 0.04, 4, 0, H, 0.010), 0, "zero quote rimaste: budget nullo, trade saltato");
      near(GsfBudget(C, 0.04, 4, 3, 0.0, 0.010), 0, "H = 0: budget nullo, trade saltato");
   }

   std::cout << "== Pavimenti FTMO (esempi della pagina ufficiale) ==\n";
   near(GsfOfficialDailyFloor(100000, 100000), 95000, "giorno 1, B=100000");
   near(GsfOfficialDailyFloor(101000, 100000), 96000, "giorno 3, B=101000");
   near(GsfOfficialTotalFloor(100000), 90000, "Maximum Loss statico");
   near(GsfOpFloor(103000, 100000, 0.04, 0.08), 99000, "F operativo quando prevale il giornaliero");
   near(GsfOpFloor(95000, 100000, 0.04, 0.08), 92000, "F operativo quando prevale il totale statico");

   std::cout << "== Lotti e costi ==\n";
   {
      // Esempio XAUUSD: SL a 10,00 USD (1000 USD/lotto da 100 oz), slippage SL 30 pt (30 USD),
      // commissione fissa 0,50 per lato -> 1031 USD per lotto.
      bool k1 = false, k2 = false;
      double co = GsfCommissionSide(2, 0.50, 0, 265000, 5, k1);
      double cc = GsfCommissionSide(2, 0.50, 0, 264000, 5, k2);
      double tot = GsfTotalCostPerLot(1000, 30, 0, co, cc, 0, 0);
      near(tot, 1031, "costo per lotto = SL 1000 + slippage 30 + commissioni 0,50 x 2");
      ok(k1 && k2, "tariffa fissa: nota");
      near(GsfLotsFromBudget(500, tot, 0.01, 0.01, 100), 0.48, "budget 500 con lo stesso costo -> 0,48 lotti");
      near(GsfLotsFromBudget(5, tot, 0.01, 0.01, 100), 0, "sotto il lotto minimo -> 0 (salta)");
      near(GsfLotsFromBudget(100000, tot, 0.01, 0.01, 50), 50, "oltre il massimo del simbolo -> massimo");
      near(GsfLotsFromBudget(1000, 1000, 0.1, 0.1, 100), 1.0, "rapporto esatto non perde un passo (1.0)");
      bool kz = false, ku = true;
      near(GsfCommissionSide(1, 9, 9, 265000, 5, kz), 0, "tariffa zero");
      ok(kz, "tariffa zero: nota");
      near(GsfCommissionSide(0, 0, 0, 265000, 5, ku), 5, "tariffa sconosciuta: riserva prudente, non zero");
      ok(!ku, "tariffa sconosciuta: segnalata come non nota");
      bool kp = false;
      near(GsfCommissionSide(3, 0, 0.002, 265000, 5, kp), 5.3, "percentuale 0,002% del controvalore 265000 per lato", 1e-9);
   }

   std::cout << "== Cambio d'ora: Praga (UE) e server (GMT+2/+3 con DST USA) ==\n";
   {
      bool okf = true;
      ok(GsfMakeTime(2026, 3, 29, 1, 0) == StringToTime("2026.03.29 01:00"), "GsfMakeTime coerente con il calendario");
      ok(GsfPragueOffset(T(2026, 3, 29, 0, 59, 59), okf) == 3600 && GsfPragueOffset(T(2026, 3, 29, 1), okf) == 7200,
         "Praga passa a CEST il 29/03/2026 alle 01:00 UTC");
      ok(GsfPragueOffset(T(2026, 10, 25, 0, 59, 59), okf) == 7200 && GsfPragueOffset(T(2026, 10, 25, 1), okf) == 3600,
         "Praga torna a CET il 25/10/2026 alle 01:00 UTC");
      bool okr = true;
      long d29 = GsfPragueDayId(T(2026, 3, 29, 12), okr);
      eqTime(GsfPragueDayStartUtc(d29, okr), T(2026, 3, 28, 23), "mezzanotte di Praga del 29/03/2026 (giorno del cambio) in UTC");
      eqTime(GsfPragueDayStartUtc(d29 + 1, okr), T(2026, 3, 29, 22), "mezzanotte di Praga del 30/03/2026 in UTC");
      long d25 = GsfPragueDayId(T(2026, 10, 25, 12), okr);
      eqTime(GsfPragueDayStartUtc(d25, okr), T(2026, 10, 24, 22), "mezzanotte di Praga del 25/10/2026 in UTC");
      eqTime(GsfPragueDayStartUtc(d25 + 1, okr), T(2026, 10, 25, 23), "mezzanotte di Praga del 26/10/2026 in UTC");
      ok(GsfPragueDayId(T(2026, 3, 28, 22, 59, 59), okr) == d29 - 1 && GsfPragueDayId(T(2026, 3, 28, 23), okr) == d29,
         "il giorno FTMO cambia esattamente alla mezzanotte di Praga");

      // Mezzanotte di Praga espressa in ora server (modello 0: GMT+2, GMT+3 con DST USA).
      struct Case { int y, m, d, hs; const char* why; };
      Case cs[] = {
         {2026, 1, 15, 1, "inverno: Praga UTC+1, server UTC+2"},
         {2026, 3, 10, 2, "settimane sfasate di marzo: DST USA attiva, UE no"},
         {2026, 7, 1, 1, "estate: Praga UTC+2, server UTC+3"},
         {2026, 10, 27, 2, "settimana sfasata di ottobre: UE già in CET, USA ancora in DST"},
         {2026, 11, 2, 1, "novembre dopo il cambio USA"},
         {2005, 3, 30, 0, "2005, regole USA precedenti al 2007: UE in CEST, USA non ancora"},
         {2005, 4, 5, 1, "2005, dopo il cambio USA del 3 aprile"},
      };
      for(const Case& c : cs)
      {
         bool o1 = true, o2 = true;
         long day = GsfPragueDayId(T(c.y, c.m, c.d, 12), o1);
         datetime srv = GsfUtcToServer(0, 0, GsfPragueDayStartUtc(day, o1), o2);
         eqTime(srv, T(c.y, c.m, c.d, c.hs), string("mezzanotte di Praga in ora server, ") + c.why);
      }
      bool ou = true;
      ok(GsfUsDst(T(2026, 3, 8, 6, 59, 59), ou) == false && GsfUsDst(T(2026, 3, 8, 7), ou) == true,
         "DST USA 2026 dall'08/03 07:00 UTC");
      ok(GsfUsDst(T(2026, 11, 1, 5, 59, 59), ou) == true && GsfUsDst(T(2026, 11, 1, 6), ou) == false,
         "DST USA 2026 fino all'01/11 06:00 UTC");
      ok(GsfEuDst(T(1995, 10, 1, 12), ou) == false && GsfEuDst(T(1995, 9, 20, 12), ou) == true,
         "1995: l'ora legale UE finiva a settembre");
      bool bad = true;
      GsfEuDst(T(1975, 6, 1), bad);
      ok(!bad, "anni non coperti dalle regole: fuso dichiarato non affidabile");

      // Andata e ritorno server <-> UTC ogni 30 minuti per tutto il 2026 (esclusa l'ora doppia di novembre).
      int errors = 0, checked = 0;
      for(datetime u = T(2026, 1, 1); u < T(2027, 1, 1); u += 1800)
      {
         bool a = true, b = true;
         datetime s = GsfUtcToServer(0, 0, u, a);
         datetime back = GsfServerToUtc(0, 0, s, b);
         bool ambiguous = (u >= T(2026, 11, 1, 5) && u < T(2026, 11, 1, 6)) || (u >= T(2026, 11, 1, 6) && u < T(2026, 11, 1, 7));
         if(ambiguous) continue;
         checked++;
         if(back != u) errors++;
      }
      ok(errors == 0, "ora server -> UTC -> ora server coerente per " + std::to_string(checked) + " istanti del 2026");
   }

   std::cout << "== Riavvio e mezzanotte offline: ricostruzione di B ==\n";
   {
      near(GsfDayStartBalance(101500, 1500, true, 0), 100000, "riavvio a metà giornata dopo una chiusura +1500");
      near(GsfDayStartBalance(99293, -707, true, 0), 100000,
           "mezzanotte offline: SL -700 e commissione -7 dopo la mezzanotte, EA riavviato al mattino");
      near(GsfDayStartBalance(100250, 100250, false, 100000), 100000, "conto nuovo o inizio test: primo deposito");
      int st = -1;
      near(GsfReconcileB(true, 100000, 99950, 0.01, st), 100000, "riconciliazione salvato/ricostruito diversi: vale il maggiore");
      ok(st == 2, "riconciliazione: differenza segnalata");
      near(GsfReconcileB(true, 100000, 100000.004, 0.01, st), 100000.004, "riconciliazione: valori coincidenti");
      ok(st == 1, "riconciliazione: coincidono");
      ok(GsfSignalHandled(1764590400, 1, 1764590400, 1), "riavvio durante l'invio: lo stesso segnale non riparte");
      ok(GsfSignalHandled(1764590400, 2, 1764590400, 1), "segnale già eseguito: nessun secondo ingresso");
      ok(!GsfSignalHandled(1764590400, 2, 1764591300, 1), "segnale di una nuova barra: consentito");
      ok(!GsfSignalHandled(1764590400, 0, 1764590400, 2), "secondo tentativo dopo requote riconciliato: consentito");
   }

   std::cout << "== Fill parziali e quote ==\n";
   {
      MqlArr<ulong> ids;
      ulong dealOrders[] = {101, 101, 101, 102};   // tre fill parziali dello stesso ordine 101
      ulong activeOrders[] = {103, 101};           // pendente nuovo e resto ancora attivo di 101
      for(ulong o : dealOrders) GsfAddUnique(ids, o);
      for(ulong o : activeOrders) GsfAddUnique(ids, o);
      ok(ArraySize(ids) == 3, "ordini 101 (3 fill + resto attivo), 102, 103 -> 3 quote");
      ok(GsfSlotsLeft(4, 3) == 1 && GsfSlotsLeft(4, 5) == 0, "N_rimaste = N - usate, mai negativo");
   }

   std::cout << "== Richieste contemporanee: lock e prenotazioni condivise ==\n";
   {
      string lock = "GSF_LOCK_123", pre = "GSF_RES_123_";
      double A = 11, Bt = 22, now = 1000;
      ok(GsfLockTry(lock, A, now, 30), "istanza A prende il lock");
      ok(!GsfLockTry(lock, Bt, now + 1, 30), "istanza B trova il lock occupato");
      ok(GsfLockTry(lock, A, now + 2, 30), "A può rinnovare il proprio lock");
      GsfReserve(pre, A, 500, now + 2);
      GsfLockRelease(lock, A);
      ok(GsfLockTry(lock, Bt, now + 3, 30), "dopo il rilascio B prende il lock");
      int cnt = 0;
      double res = GsfReservations(pre, now + 3, 120, cnt);
      near(res, 500, "B vede il rischio prenotato da A");
      ok(cnt == 1, "B conta la quota impegnata da A");
      double C = 100000, F = GsfOpFloor(100000, C, 0.04, 0.08);
      double H = GsfHeadroom(100000, F, res);
      int left = GsfSlotsLeft(4, cnt);
      near(H, 3500, "H di B con la prenotazione di A inclusa");
      near(GsfBudget(C, 0.04, 4, left, H, 0.005), 500, "budget di B: min(1000, 3500/3, 500)");
      GsfLockRelease(lock, Bt);
      ok(GsfLockTry(lock, A, now + 4, 30), "A riprende il lock");
      ok(!GsfLockTry(lock, Bt, now + 20, 30), "lock di A ancora valido dopo 16 s");
      ok(GsfLockTry(lock, Bt, now + 40, 30), "lock abbandonato da oltre 30 s: B lo recupera");
      res = GsfReservations(pre, now + 200, 120, cnt);
      ok(res == 0 && cnt == 0, "prenotazione non rinnovata da oltre 120 s ignorata");
      GsfReserveTouch(pre, A, now + 190);
      res = GsfReservations(pre, now + 200, 120, cnt);
      ok(res == 500 && cnt == 1, "prenotazione rinnovata durante la riconciliazione resta valida");
      GsfUnreserve(pre, A);
      res = GsfReservations(pre, now + 200, 120, cnt);
      ok(res == 0 && cnt == 0 && GsfReservationOf(pre, A) == 0, "prenotazione cancellata dopo la verifica del fill");
   }

   std::cout << "== News FTMO (finanziato Standard) ==\n";
   {
      datetime ev = T(2026, 12, 4, 13, 30);
      auto act = [&](int mm, int ss) { return GsfFtmoNewsAction(ev + mm * 60 + ss, ev, 2, 5, 30, 1); };
      ok(act(-37, -1) == 0, "evento - 37:01: nulla");
      ok(act(-37, 0) == 1, "evento - 37:00: niente nuovi ingressi");
      ok(act(-7, -1) == 1, "evento - 7:01: ancora solo blocco ingressi");
      ok(act(-7, 0) == 2, "evento - 7:00: chiusura e cancellazione (5 min prima della finestra)");
      ok(act(-2, -1) == 2, "evento - 2:01: chiusura ancora consentita");
      ok(act(-2, 0) == 3 && act(0, 0) == 3 && act(2, 0) == 3, "finestra ufficiale ±2 min: nessuna esecuzione");
      ok(act(2, 1) == 1 && act(3, 0) == 1, "dopo la finestra: 1 minuto di margine");
      ok(act(3, 1) == 0, "evento + 3:01: operatività normale");
      datetime t, a, b;
      ok(GsfParseFtmoNewsLine("2026.12.04 13:30,USD,Non-Farm Employment Change", "XAU,USD,ALL", t, a, b) == 1 && t == ev,
         "riga evento USD: riguarda XAUUSD");
      ok(GsfParseFtmoNewsLine("2026.12.04 13:30,EUR,Main Refinancing Rate", "XAU,USD,ALL", t, a, b) == 0,
         "riga evento EUR: non riguarda XAUUSD");
      ok(GsfParseFtmoNewsLine("#coverage_utc,2026.01.01 00:00,2026.12.31 23:59", "XAU,USD,ALL", t, a, b) == 2 &&
         a == T(2026, 1, 1) && b == T(2026, 12, 31, 23, 59), "riga di copertura");
      ok(GsfParseFtmoNewsLine("time_utc,instrument,event", "XAU,USD,ALL", t, a, b) == 0, "intestazione ignorata");
   }

   std::cout << "== Pause di mercato oltre 2 ore ==\n";
   {
      // Lun 30/11/2026 ... ven 04/12/2026: sessioni 01:00-24:00, venerdì fino alle 23:55; lunedì 07/12 dalle 01:05.
      MqlArr<datetime> s, e;
      int n = 0;
      auto add = [&](datetime a, datetime b) { ArrayResize(s, n + 1); ArrayResize(e, n + 1); s[n] = a; e[n] = b; n++; };
      for(int d = 30; d <= 34; d++)
      {
         int dd = d > 30 ? d - 30 : 30, mm = d > 30 ? 12 : 11;
         add(T(2026, mm, dd, 1), T(2026, mm, dd, 0) + 86400 - (d == 34 ? 300 : 0));
      }
      add(T(2026, 12, 7, 1, 5), T(2026, 12, 8, 0));
      GsfMergeSessions(s, e, n, 60);
      ok(n == 6, "sessioni separate dalla pausa giornaliera di 1 ora restano distinte");
      eqTime(GsfNextLongPause(T(2026, 12, 2, 10), s, e, n, 7200), T(2026, 12, 4, 23, 55),
             "mercoledì: la prossima pausa > 2 h è il weekend (venerdì 23:55)");
      eqTime(GsfNextLongPause(T(2026, 12, 5, 12), s, e, n, 7200), T(2026, 12, 4, 23, 55),
             "sabato: già dentro la pausa, inizio nel passato");
      ok(GsfNextLongPause(T(2026, 12, 7, 12), s, e, n, 7200) == 0, "lunedì successivo: nessuna pausa nota nella tabella");
      MqlArr<datetime> s2, e2;
      int n2 = 0;
      auto add2 = [&](datetime a, datetime b) { ArrayResize(s2, n2 + 1); ArrayResize(e2, n2 + 1); s2[n2] = a; e2[n2] = b; n2++; };
      add2(T(2026, 12, 1, 0), T(2026, 12, 2, 0));
      add2(T(2026, 12, 2, 0), T(2026, 12, 2, 16));
      add2(T(2026, 12, 2, 19), T(2026, 12, 3, 0));
      GsfMergeSessions(s2, e2, n2, 60);
      ok(n2 == 2, "sessioni contigue a mezzanotte unite");
      eqTime(GsfNextLongPause(T(2026, 12, 1, 12), s2, e2, n2, 7200), T(2026, 12, 2, 16),
             "pausa infrasettimanale di 3 ore (es. festivo) rilevata");
   }

   std::cout << "\n" << g_pass << " verifiche superate, " << g_fail << " fallite\n";
   return g_fail == 0 ? 0 : 1;
}
