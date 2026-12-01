// Test delle funzioni pure dell'EA (blocco ==PURE-BEGIN== / ==PURE-END==), compilate come C++.
// Eseguito da run_tests.py, che genera pure_body.hpp dal sorgente .mq5 e tz_cases.txt da zoneinfo.
#include <cmath>
#include <cstdio>
#include <fstream>
#include <string>
#include <vector>

#include <sys/types.h>   // ulong e uint (64 e 32 bit su Linux, come in MQL5)
template<class A, class B> auto MathMax(A a, B b) -> decltype(a + b) { return a > b ? a : b; }
template<class A, class B> auto MathMin(A a, B b) -> decltype(a + b) { return a < b ? a : b; }
inline double MathFloor(double v) { return std::floor(v); }
inline double MathAbs(double v) { return std::fabs(v); }
inline double MathRound(double v) { return std::round(v); }

#include "pure_body.hpp"

static int g_fail = 0, g_pass = 0;

static void check(bool ok, const std::string &name, const std::string &detail = "")
{
   if(ok) g_pass++;
   else { g_fail++; std::printf("FALLITO: %s %s\n", name.c_str(), detail.c_str()); }
}

static bool near(double a, double b, double eps = 1e-9) { return std::fabs(a - b) <= eps; }

static std::string f2(double v) { char b[64]; std::snprintf(b, sizeof b, "%.6f", v); return b; }

static void section(const char *s) { std::printf("\n== %s ==\n", s); }

int main()
{
   const double C = 100000.0;

   section("Casi numerici richiesti");
   {
      double fl = OfficialDailyFloor(102000.0, C);
      std::printf("B=102000, C=100000 -> pavimento giornaliero ufficiale %.2f\n", fl);
      check(near(fl, 97000.0), "pavimento ufficiale 97000", f2(fl));

      double lots = LotsFromBudget(1000.0, 1031.0, 0.01);
      std::printf("budget 1000, costo 1031 per lotto, passo 0.01 -> %.2f lotti\n", lots);
      check(near(lots, 0.96), "lotti 0.96", f2(lots));

      double F = OperatingFloor(100000.0, C, 0.04, 0.08);
      double H = Headroom(97900.0, F, 400.0);
      int left = QuotasLeft(4, 2);
      double fromH = H / left;
      std::printf("B=100000, E=97900, p=4%%, q=8%%, R=400 -> F %.2f, H %.2f, quote rimaste %d, quota da H %.2f\n", F, H, left, fromH);
      check(near(F, 96000.0), "F 96000", f2(F));
      check(near(H, 1500.0), "H 1500", f2(H));
      check(near(fromH, 750.0), "quota da H 750", f2(fromH));
      double b05 = TradeBudget(C, 0.04, 4, left, H, 0.005);
      double b10 = TradeBudget(C, 0.04, 4, left, H, 0.010);
      std::printf("  budget finale con T=0.50%% %.2f (tetto T), con T=1%% %.2f (vincola H/n)\n", b05, b10);
      check(near(b05, 500.0), "budget T 0.5% = 500", f2(b05));
      check(near(b10, 750.0), "budget T 1% = 750", f2(b10));
   }

   section("Conto flat 100k, budget 4%, N=4");
   {
      double H = Headroom(100000.0, OperatingFloor(100000.0, C, 0.04, 0.08), 0.0);
      double quota = 0.04 * C / 4;
      double t05 = TradeBudget(C, 0.04, 4, 4, H, 0.005);
      double t10 = TradeBudget(C, 0.04, 4, 4, H, 0.010);
      std::printf("quota riservata %.2f | T=0.50%% -> %.2f | T=1%% -> %.2f\n", quota, t05, t10);
      check(near(quota, 1000.0), "quota 1000");
      check(near(t05, 500.0), "T 0.5% -> 500", f2(t05));
      check(near(t10, 1000.0), "T 1% -> 1000", f2(t10));
      check(near(TradeBudget(C, 0.04, 4, 0, H, 0.01), 0.0), "zero quote -> budget 0");
      check(near(TradeBudget(C, 0.04, 4, 2, 0.0, 0.01), 0.0), "H nullo -> budget 0");
   }

   section("Soglie operative");
   {
      check(FloorBreach(96000.0, 100000.0, C, 0.04, 0.08) == 1, "E = B - pC -> blocco giornaliero");
      check(FloorBreach(96000.01, 100000.0, C, 0.04, 0.08) == 0, "E appena sopra -> nessun blocco");
      check(FloorBreach(92000.0, 100000.0, C, 0.04, 0.08) == 3, "E = C(1-q) -> giornaliero e complessivo");
      check(FloorBreach(91999.0, 90000.0, C, 0.04, 0.08) == 2, "solo complessivo (B basso)");
      check(near(OperatingFloor(93000.0, C, 0.04, 0.08), 92000.0), "F = max(B-pC, C(1-q)) usa il complessivo");
      check(near(OfficialTotalFloor(C), 90000.0), "pavimento complessivo ufficiale 90000 (statico)");
   }

   section("Spese e lotti");
   {
      check(near(CommissionPerLotSide(0, 5.0, 400000.0), -1.0), "commissione sconosciuta -> -1 (mai zero)");
      check(near(CommissionPerLotSide(1, 5.0, 400000.0), 0.0), "commissione zero");
      check(near(CommissionPerLotSide(2, 3.5, 400000.0), 3.5), "fissa per lotto e lato");
      check(near(CommissionPerLotSide(3, 0.0014, 400000.0), 5.6), "0.0014% di 400000 = 5.6");
      check(near(TotalCostPerLot(1000, 80, -1, 5, 0, 0), -1.0), "componente sconosciuta -> costo non determinabile");
      double cost = TotalCostPerLot(1000.0, 80.0, 5.6, CommissionPerLotSide(3, 0.0014, 399000.0), 0.0, 0.0);
      double lots = LotsFromBudget(500.0, cost, 0.01);
      std::printf("XAUUSD 4000, SL 10$, 100 oz: costo per lotto %.3f -> budget 500 = %.2f lotti (rischio %.2f)\n", cost, lots, lots * cost);
      check(near(cost, 1091.186, 1e-6), "costo per lotto esempio", f2(cost));
      check(near(lots, 0.45), "lotti esempio 0.45", f2(lots));
      check(lots * cost <= 500.0, "rischio entro il budget");
      check(near(LotsFromBudget(1000.0, 1000.0, 0.01), 1.0), "1000/1000 = 1.00 (nessun errore di virgola mobile)");
      check(near(LotsFromBudget(0.1, 1.0, 0.01), 0.1), "0.1/0.01 non scende a 0.09");
      check(near(LotsFromBudget(4.0, 1031.0, 0.01), 0.0), "sotto il passo -> 0");
   }

   section("Posizione aperta: nessun doppio conteggio");
   {
      // BUY 0.5 lotti aperta a 4020, Bid 4010, SL 4000, 100 oz: flottante -500 gia' in equity.
      double profitToSL = (4000.0 - 4010.0) * 0.5 * 100.0;
      double r = OpenPositionRisk(profitToSL, 0.0, 0.0, 0.0);
      double floating = (4010.0 - 4020.0) * 0.5 * 100.0;
      std::printf("flottante %.2f (in E) + rischio residuo R %.2f = perdita totale allo SL %.2f\n", floating, r, -floating + r);
      check(near(r, 500.0), "R dal prezzo eseguibile attuale", f2(r));
      check(near(-floating + r, 1000.0), "flottante + R = perdita dall'ingresso");
      check(near(OpenPositionRisk(250.0, 10.0, 3.0, 0.0), 13.0), "SL in profitto: restano solo spese future");
   }

   section("Saldo di mezzanotte dopo riavvio");
   {
      double B = 0;
      int src = ResolveMidnightBalance(true, 101000.0, true, 100500.0, C, B);
      check(src == 3 && near(B, 101000.0), "salvato e ricostruito diversi -> massimo (prudente)");
      src = ResolveMidnightBalance(true, 101000.0, true, 101000.0, C, B);
      check(src == 1 && near(B, 101000.0), "valori uguali");
      src = ResolveMidnightBalance(false, 0.0, true, 0.0, C, B);
      check(src == 4 && near(B, C), "conto nato dopo la mezzanotte -> capitale iniziale");
      src = ResolveMidnightBalance(true, 99000.0, false, 0.0, C, B);
      check(src == 2 && near(B, 99000.0), "storico assente -> valore salvato");
      src = ResolveMidnightBalance(false, 0.0, false, 0.0, C, B);
      check(src == 0, "nessun dato -> sospensione");
   }

   section("Quote: fill parziali e pendenti");
   {
      // deal dello stesso ordine 101 (due fill parziali), ordine 102 eseguito e ancora attivo per il resto,
      // pendente 103, prenotazione con ordine noto 103 e prenotazione senza ordine (id 900000000001).
      std::vector<ulong> t = {101, 101, 102, 102, 103, 103, 900000000001ULL, 0};
      int used = CountDistinctTickets(t, (int)t.size());
      std::printf("ticket %zu -> quote usate o impegnate %d\n", t.size(), used);
      check(used == 4, "fill parziali raggruppati per ordine", std::to_string(used));
   }

   section("Richieste contemporanee (sequenza sotto lock)");
   {
      // Stato: E 97900, B 100000, R 400, N 4, quote usate 2. Ogni richiesta prenota rischio e una quota.
      const double Tv[2] = {0.005, 0.010};
      for(int k = 0; k < 2; k++)
      {
         double R = 400.0, total = 0.0;
         int used = 2;
         std::printf("T = %.2f%%:", Tv[k] * 100);
         for(int req = 0; req < 3; req++)
         {
            double F = OperatingFloor(100000.0, C, 0.04, 0.08);
            double H = Headroom(97900.0, F, R);
            int left = QuotasLeft(4, used);
            double b = TradeBudget(C, 0.04, 4, left, H, Tv[k]);
            std::printf("  richiesta %d budget %.2f (H %.2f, rimaste %d)", req + 1, b, H, left);
            if(b > 0) { R += b; total += b; used++; }
         }
         std::printf("\n");
         check(total <= Headroom(97900.0, 96000.0, 400.0) + 1e-9, "le prenotazioni non superano H iniziale");
         check(QuotasLeft(4, used) == 0, "la terza richiesta trova zero quote");
      }
   }

   section("Swap previsto");
   {
      long tue10 = UtcAt(2026, 12, 1, 10), tue20 = UtcAt(2026, 12, 1, 20);
      long wed10 = UtcAt(2026, 12, 2, 10), thu10 = UtcAt(2026, 12, 3, 10);
      long fri10 = UtcAt(2026, 12, 4, 10), mon10 = UtcAt(2026, 12, 7, 10);
      check(SwapNights(tue10, tue20, 3) == 0, "chiusura alle 20 -> nessuna notte");
      check(SwapNights(wed10, thu10, 3) == 3, "notte del mercoledi' tripla");
      check(SwapNights(fri10, mon10, 3) == 1, "weekend: solo la notte del venerdi'");
   }

   section("Finestre news FTMO (anticipo 5, guardia 15)");
   {
      long T = 1000000;
      check(FtmoNewsPhase(T - 22 * 60 - 1, T, 5, 15) == 0, "prima della guardia");
      check(FtmoNewsPhase(T - 22 * 60, T, 5, 15) == 1, "guardia: niente nuovi ingressi");
      check(FtmoNewsPhase(T - 7 * 60, T, 5, 15) == 2, "-7 min: chiudi e cancella");
      check(FtmoNewsPhase(T - 120, T, 5, 15) == 3, "-2 min: finestra ufficiale");
      check(FtmoNewsPhase(T + 120, T, 5, 15) == 3, "+2 min: finestra ufficiale");
      check(FtmoNewsPhase(T + 121, T, 5, 15) == 1, "+2 min 1 s: margine");
      check(FtmoNewsPhase(T + 181, T, 5, 15) == 0, "+3 min 1 s: libero");
   }

   section("Fusi orari contro il database tz (zoneinfo)");
   {
      std::ifstream in("tz_cases.txt");
      std::string kind;
      long n1 = 0, bad1 = 0, n2 = 0, bad2 = 0, n3 = 0, bad3 = 0, n4 = 0, bad4 = 0;
      while(in >> kind)
      {
         if(kind == "P")          // istante UTC, offset di Praga atteso
         {
            long t; int off; in >> t >> off; n1++;
            if(PragueOffsetSec(t) != off) { if(bad1++ < 5) std::printf("  Praga t=%ld atteso %d ottenuto %d\n", t, off, PragueOffsetSec(t)); }
         }
         else if(kind == "S")     // istante UTC, offset server atteso (New York + 7 h)
         {
            long t; int off; in >> t >> off; n2++;
            long got = ServerOffsetModelSec(0, t, 0);
            long back = ServerToUtcModel(0, t + off, 0);
            if(got != off) { if(bad2++ < 5) std::printf("  server t=%ld atteso %d ottenuto %ld\n", t, off, got); }
            else if(back != t && !(off == 7200 && ServerOffsetModelSec(0, t + off - 10800, 0) == 10800))
            { if(bad2++ < 5) std::printf("  ritorno server->UTC t=%ld ottenuto %ld\n", t, back); }
         }
         else if(kind == "D")     // data di Praga, mezzanotte UTC attesa, mezzanotte in ora server attesa
         {
            long key, mid, srv; in >> key >> mid >> srv; n3++;
            long gm = PragueMidnightUtc(key);
            bool ok = gm == mid && PragueDayKey(mid) == key && PragueDayKey(mid - 1) != key && NextPragueDayKey(PragueDayKey(mid - 1)) == key;
            if(!ok) { if(bad3++ < 5) std::printf("  giorno %ld mezzanotte attesa %ld ottenuta %ld\n", key, mid, gm); }
            if(srv != 0)
            {
               n4++;
               long gs = UtcToServerModel(0, mid, 0);
               if(gs != srv) { if(bad4++ < 5) std::printf("  giorno %ld in ora server atteso %ld ottenuto %ld\n", key, srv, gs); }
            }
         }
      }
      std::printf("offset di Praga: %ld istanti, %ld errori\n", n1, bad1);
      std::printf("modello server GMT+2/+3 ora legale USA: %ld istanti, %ld errori\n", n2, bad2);
      std::printf("giorni di Praga (mezzanotte, chiave, giorno successivo): %ld giorni, %ld errori\n", n3, bad3);
      std::printf("mezzanotte di Praga in ora server FTMO: %ld giorni, %ld errori\n", n4, bad4);
      check(n1 > 0 && bad1 == 0, "offset Europe/Prague");
      check(n2 > 0 && bad2 == 0, "ora server GMT+2/+3 USA");
      check(n3 > 0 && bad3 == 0, "giorni e mezzanotti di Praga");
      check(n4 > 0 && bad4 == 0, "mezzanotte di Praga in ora server");

      // Settimane con ora legale sfasata nel 2026: la mezzanotte di Praga cade alle 02:00 server invece che alle 01:00.
      struct Ex { long key; int hh; } ex[] = {{20260308, 1}, {20260309, 2}, {20260328, 2}, {20260329, 2}, {20260330, 1},
                                             {20261025, 1}, {20261026, 2}, {20261101, 2}, {20261102, 1}};
      for(const Ex &e : ex)
      {
         long srv = UtcToServerModel(0, PragueMidnightUtc(e.key), 0);
         int hh = (int)((srv % 86400) / 3600);
         std::printf("  %ld: 00:00 Praga = %02d:00 server\n", e.key, hh);
         check(hh == e.hh, "mezzanotte di Praga " + std::to_string(e.key));
      }
   }

   std::printf("\nRisultato: %d verifiche superate, %d fallite\n", g_pass, g_fail);
   return g_fail == 0 ? 0 : 1;
}
