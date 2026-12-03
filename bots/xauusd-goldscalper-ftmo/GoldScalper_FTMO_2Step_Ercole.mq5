//+------------------------------------------------------------------+
//|                          GoldScalper_FTMO_2Step_Ercole.mq5        |
//|  XAUUSD M15. Segnale e uscite di GoldScalperM15 v1.53 (Kla1524).  |
//|  Gestione FTMO 2-Step: giorno di Praga, pavimenti di equity,      |
//|  quote giornaliere sul conto, lotti con stop, commissioni e       |
//|  slippage, news FTMO e pause di mercato per il finanziato Standard.|
//+------------------------------------------------------------------+
//
// Sorgente di partenza (strategia, indicatori, filtri e uscite), versione esatta:
//   https://github.com/Kla1524/GoldScalperM15/blob/8bf6dfcbe5cb9ea9dd466f2ac299a2700f9debd6/GoldScalperM15.mq5
//
// ------------------------------------------------------------------
// MIT License
//
// Copyright (c) 2026 Kla1524
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.
// ------------------------------------------------------------------
// Le modifiche per FTMO 2-Step (2026, progetto WTSL-50-ercole) sono distribuite
// con la stessa licenza MIT. Solo a scopo di studio e ricerca: non è un consiglio
// di investimento. Provare prima su conto demo.
//+------------------------------------------------------------------+
#property copyright "Copyright 2026 Kla1524 - MIT License (GoldScalperM15); adattamento FTMO 2-Step 2026"
#property link      "https://github.com/Kla1524/GoldScalperM15"
#property version   "1.01"
#define   GSF_VERSION "1.01"
#property description "XAUUSD M15 - breakout del range asiatico (GoldScalperM15 v1.53) con regole FTMO 2-Step."
#property description "Pavimenti di equity sul giorno di Praga, quote di rischio sul conto, lotti con costi."

#include <Trade\Trade.mqh>

//--- enumerazioni
enum ENUM_GSF_PHASE
{
   GSF_PHASE_EVALUATION      = 0,  // Valutazione (Challenge / Verification)
   GSF_PHASE_FUNDED_STANDARD = 1,  // Finanziato Standard (news FTMO e pause > 2 h)
   GSF_PHASE_FUNDED_SWING    = 2   // Finanziato Swing
};

enum ENUM_GSF_SERVER_TZ
{
   GSF_TZ_GMT2_US_DST   = 0,  // Server GMT+2, GMT+3 con ora legale USA (FTMO e molti broker)
   GSF_TZ_GMT2_EU_DST   = 1,  // Server GMT+2, GMT+3 con ora legale UE
   GSF_TZ_FIXED         = 2,  // Offset fisso (InpServerFixedOffsetH)
   GSF_TZ_MEASURED_LIVE = 3   // Solo live: offset misurato TimeTradeServer - TimeGMT
};

enum ENUM_GSF_COMMISSION
{
   GSF_COMM_UNKNOWN       = 0,  // Sconosciuta: riserva prudente (mai trattata come zero)
   GSF_COMM_ZERO          = 1,  // Zero (tariffa nota e nulla)
   GSF_COMM_FIXED_PER_LOT = 2,  // Fissa per lotto e per lato (valuta del conto)
   GSF_COMM_PCT_NOTIONAL  = 3   // Percentuale del controvalore per lato
};

enum ENUM_GSF_UNKNOWN_COST
{
   GSF_UNKNOWN_USE_RESERVE = 0,  // Usa la riserva prudente e segnalala
   GSF_UNKNOWN_BLOCK       = 1   // Sospendi gli ingressi finché la tariffa non è configurata
};

//--- input
input group "=== Fase FTMO e conto ==="
input ENUM_GSF_PHASE InpPhase            = GSF_PHASE_EVALUATION; // Fase del conto
input double InpInitialCapital           = 100000.0; // C: capitale iniziale (valuta del conto)
input string InpAccountCurrency          = "USD";    // Valuta attesa del conto (C e soglie sono in questa valuta)
input double InpDailyLossPct             = 4.0;      // p: limite giornaliero operativo % di C (max 5)
input double InpMaxLossPct               = 8.0;      // q: limite complessivo operativo % di C (max 10, statico)
input bool   InpCloseOwnOnBlock          = true;     // Al blocco: cancella i pendenti e chiudi le posizioni di questo EA
input bool   InpLiquidateAccountOnBlock  = false;    // Al blocco: liquida l'INTERO conto (tutti i simboli e magic)
input bool   InpResetTotalBlock          = false;    // Rimuove il blocco complessivo salvato (rimettere a false dopo l'uso)

input group "=== Quote di rischio giornaliere ==="
input int    InpMaxSignalsPerDay         = 1;     // Massimo segnali/ingressi di questo EA per giorno server (originale: 1)
input int    InpDailySlots               = 4;     // N: quote giornaliere riservate sul conto (tutti i sistemi)
input double InpMaxTradeRiskPct          = 0.50;  // T: tetto per trade, % di C
input double InpMaxRiskPct               = 5.0;   // Tetto originale: salta se lo SL perde oltre questa % dell'equity (0 = off)
input double InpMaxExposure              = 10.0;  // Tetto originale: controvalore massimo / equity (0 = off)
input double InpMaxLot                   = 0.0;   // Lotto massimo per trade (0 = off)
input bool   InpTrimExcessAfterFill      = true;  // Dopo il fill: riduce il volume se il rischio effettivo supera il budget

input group "=== Costi per il calcolo dei lotti ==="
input ENUM_GSF_COMMISSION   InpCommissionMode    = GSF_COMM_UNKNOWN;        // Tariffa commissioni
input double InpCommissionPerLotSide            = 0.0;   // Commissione fissa per lotto e per lato (valuta del conto)
input double InpCommissionPctSide               = 0.0;   // Commissione % del controvalore per lato (es. 0.002)
input ENUM_GSF_UNKNOWN_COST InpUnknownCostAction = GSF_UNKNOWN_USE_RESERVE; // Con tariffa sconosciuta
input double InpUnknownCommissionReserve        = 5.0;   // Riserva per tariffa sconosciuta, per lotto e per lato
input double InpExtraFeePerLotSide              = 0.0;   // Fee extra per lotto e per lato (valuta del conto)
input int    InpSlippagePts                     = 30;    // Slippage prudente allo SL (punti; originale: 30)
input int    InpEntrySlippagePts                = 30;    // Slippage prudente e deviazione massima all'ingresso (punti)
input bool   InpSwapIfApplicable                = true;  // Aggiunge lo swap previsto se la posizione può superare il rollover

input group "=== Orari: server (segnale) e Praga (giorno FTMO) ==="
input ENUM_GSF_SERVER_TZ InpServerTz   = GSF_TZ_GMT2_US_DST; // Modello del fuso del server (anche nel tester)
input int    InpServerFixedOffsetH     = 2;   // Offset fisso in ore (solo con modello fisso)
input int    InpTzToleranceMin         = 5;   // Live: scarto massimo tra fuso misurato e modello (minuti)

input group "=== Segnale (GoldScalperM15 originale) ==="
input ulong           InpMagic           = 20261201;   // Magic number
input ENUM_TIMEFRAMES InpTF              = PERIOD_M15; // Timeframe del segnale
input bool            InpAllowBuy        = true;       // Consenti BUY
input bool            InpAllowSell       = true;       // Consenti SELL
input ENUM_TIMEFRAMES InpTrendTF         = PERIOD_CURRENT; // Timeframe EMA trend (CURRENT = timeframe del segnale)
input int    InpTrendEMA        = 200;   // Periodo EMA trend
input bool   InpUseTrend        = false; // Richiedi anche la chiusura oltre l'EMA trend
input int    InpRangeStartHour  = 0;     // Inizio range (ora server)
input int    InpRangeEndHour    = 8;     // Fine range / breakout da (ora server)
input int    InpRSIPeriod       = 14;    // Periodo RSI (punteggio)
input int    InpATRPeriod       = 14;    // Periodo ATR
input double InpSL_ATR          = 4.0;   // SL = ATR x
input double InpTP_ATR          = 0.0;   // TP = ATR x (0 = nessun TP)
input double InpBE_ATR          = 0.0;   // Pareggio a profitto >= ATR x (0 = off)
input double InpTrail_ATR       = 0.0;   // Trailing ATR x (0 = off)
input double InpTrailStart_ATR  = -1;    // Avvio trailing a profitto >= ATR x (-1 = come la distanza)
input int    InpStartHour       = 0;     // Inizio ingressi (ora server)
input int    InpEndHour         = 18;    // Nessun nuovo ingresso da (ora server)
input double InpMaxSpread       = 1.00;  // Spread massimo (unità di prezzo)
input double InpMinATR          = 0.0;   // ATR minimo (unità di prezzo, 0 = off)
input double InpMinDailyATRPct  = 1.6;   // ATR giornaliero minimo in % del prezzo (0 = off)
input int    InpMinConfidence   = 1;     // Punteggio direzionale minimo 0-4 (D1, H1, ADX 20-30, RSI forte)
input int    InpLossCooldownMin = 20;    // Pausa dopo una perdita (minuti, 0 = off)

input group "=== Uscite originali e pause di mercato ==="
input int    InpDailyCloseHour   = 20;   // Chiusura giornaliera (ora server, -1 = off)
input bool   InpCloseFriday      = true; // Chiusura prima del venerdì sera
input int    InpFridayCloseHour  = 21;   // Ora di chiusura del venerdì (server)
input bool   InpSessionGuard     = true; // Chiusura prima dello stop dell'oro (settimane DST sfasate, festivi USA)
input int    InpCloseBufferMin   = 10;   // Anticipo sulla fine della sessione o della pausa (minuti)
input int    InpHolidayCloseHour = 18;   // Festivi USA con chiusura anticipata: chiudi da quest'ora (server)
input bool   InpPauseGuard       = true; // Chiudi prima di pause di mercato più lunghe di InpPauseMinHours
input int    InpPauseMinHours    = 2;    // Durata minima della pausa da evitare (ore)

input group "=== Filtro news strategico (originale) ==="
input bool   InpNewsFilter      = true;   // Filtro news del calendario MT5
input string InpNewsCurrencies  = "USD";  // Valute (separate da virgola)
input bool   InpNewsHighOnly    = true;   // Solo impatto alto
input int    InpNewsMinsBefore  = 15;     // Nessun ingresso prima dell'evento (minuti)
input int    InpNewsMinsAfter   = 15;     // Nessun ingresso dopo l'evento (minuti)
input string InpNewsOnlyEvents  = "";     // Solo questi eventi ("" = tutti), parti del nome separate da virgola
input bool   InpNewsClosePos    = false;  // Chiudi le posizioni quando inizia una finestra news
input bool   InpNewsInTester    = true;   // Tester: usa il file esportato in Common\Files
input string InpNewsFile        = "";     // File news in Common\Files ("" = GS15_news_<valute>.csv)

input group "=== News FTMO (solo finanziato Standard) ==="
input string InpFtmoNewsFile        = "GSF_ftmo_news_XAUUSD.csv"; // Eventi FTMO riservati (ora UTC) in Common\Files
input string InpFtmoNewsMatch       = "XAU,USD,ALL";  // Strumenti del file che riguardano XAUUSD
input int    InpFtmoNewsWindowMin   = 2;     // Finestra ufficiale: minuti prima e dopo l'evento
input int    InpFtmoNewsCloseLeadMin = 5;    // Chiudi e cancella con questo anticipo sull'inizio della finestra (minuti)
input int    InpFtmoNewsNoEntryMin  = 30;    // Nessun nuovo ingresso nei minuti che precedono la chiusura
input int    InpFtmoNewsResumeMin   = 1;     // Margine dopo la fine della finestra prima di nuovi ingressi
input bool   InpFtmoNewsUseCalendar = true;  // Aggiungi gli eventi USD ad alto impatto del calendario MT5
input bool   InpFtmoNewsGapBlocks   = true;  // Copertura del file mancante: sospendi gli ingressi

input group "=== Pannello e notifiche ==="
input bool   InpShowPanel   = true;   // Pannello sul grafico (Comment)
input bool   InpNotifyPush  = false;  // Notifiche push per blocchi, ingressi e anomalie

//==================== GSF_PURE_BEGIN ====================
// Funzioni senza accesso al mercato. Usano solo aritmetica e, per lock e
// prenotazioni, le variabili globali del terminale. test/run.py le estrae e
// le compila in C++ per verificare i casi numerici e le transizioni d'ora.

#define GSF_DAY_SEC 86400

long GsfFloorDiv(long a, long b)
{
   long q = a / b;
   if((a % b) != 0 && ((a < 0) != (b < 0)))
      q--;
   return q;
}

// Minimo e massimo tra interi senza passare da double (MathMin/MathMax lavorano in double).
long GsfLMin(long a, long b) { return a < b ? a : b; }
long GsfLMax(long a, long b) { return a > b ? a : b; }

// Giorni dal 1970-01-01 per una data del calendario gregoriano.
long GsfDaysFromCivil(int y, int m, int d)
{
   long yy  = (long)y - (m <= 2 ? 1 : 0);
   long era = (yy >= 0 ? yy : yy - 399) / 400;
   long yoe = yy - era * 400;
   long mp  = (m + 9) % 12;
   long doy = (153 * mp + 2) / 5 + d - 1;
   long doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
   return era * 146097 + doe - 719468;
}

void GsfCivilFromDays(long z, int &y, int &m, int &d)
{
   z += 719468;
   long era = (z >= 0 ? z : z - 146096) / 146097;
   long doe = z - era * 146097;
   long yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
   long doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
   long mp  = (5 * doy + 2) / 153;
   d = (int)(doy - (153 * mp + 2) / 5 + 1);
   m = (int)(mp < 10 ? mp + 3 : mp - 9);
   y = (int)(yoe + era * 400 + (m <= 2 ? 1 : 0));
}

// 0 = domenica ... 6 = sabato, dal numero di giorni dal 1970-01-01 (un giovedì).
int GsfWeekday(long days)
{
   return (int)(((days % 7) + 11) % 7);
}

datetime GsfMakeTime(int y, int m, int d, int hh, int mi)
{
   return (datetime)(GsfDaysFromCivil(y, m, d) * GSF_DAY_SEC + (long)hh * 3600 + (long)mi * 60);
}

int GsfYearOf(datetime t)
{
   int y = 0, m = 0, d = 0;
   GsfCivilFromDays(GsfFloorDiv((long)t, GSF_DAY_SEC), y, m, d);
   return y;
}

int GsfDaysInMonth(int y, int m)
{
   if(m == 2)
      return ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0) ? 29 : 28;
   if(m == 4 || m == 6 || m == 9 || m == 11)
      return 30;
   return 31;
}

// Giorno del mese dell'n-esima domenica (n >= 1) o dell'ultima (n = -1).
int GsfNthSunday(int y, int m, int n)
{
   if(n > 0)
   {
      int w1 = GsfWeekday(GsfDaysFromCivil(y, m, 1));
      return 1 + (7 - w1) % 7 + (n - 1) * 7;
   }
   int dim = GsfDaysInMonth(y, m);
   int wl  = GsfWeekday(GsfDaysFromCivil(y, m, dim));
   return dim - wl;
}

// Ora legale UE (Europe/Prague): ultima domenica di marzo 01:00 UTC -> ultima
// domenica di ottobre 01:00 UTC dal 1996; dal 1981 al 1995 fine a settembre.
bool GsfEuDst(datetime utc, bool &ok)
{
   int y = GsfYearOf(utc);
   ok = (y >= 1981 && y <= 2099);
   if(!ok)
      return false;
   int endMonth = (y >= 1996) ? 10 : 9;
   datetime start = GsfMakeTime(y, 3, GsfNthSunday(y, 3, -1), 1, 0);
   datetime end   = GsfMakeTime(y, endMonth, GsfNthSunday(y, endMonth, -1), 1, 0);
   return utc >= start && utc < end;
}

// Ora legale USA (New York): dal 2007 seconda domenica di marzo 07:00 UTC ->
// prima domenica di novembre 06:00 UTC; 1987-2006 aprile -> ultima di ottobre.
bool GsfUsDst(datetime utc, bool &ok)
{
   int y = GsfYearOf(utc);
   ok = (y >= 1987 && y <= 2099);
   if(!ok)
      return false;
   datetime start, end;
   if(y >= 2007)
   {
      start = GsfMakeTime(y, 3, GsfNthSunday(y, 3, 2), 7, 0);
      end   = GsfMakeTime(y, 11, GsfNthSunday(y, 11, 1), 6, 0);
   }
   else
   {
      start = GsfMakeTime(y, 4, GsfNthSunday(y, 4, 1), 7, 0);
      end   = GsfMakeTime(y, 10, GsfNthSunday(y, 10, -1), 6, 0);
   }
   return utc >= start && utc < end;
}

int GsfPragueOffset(datetime utc, bool &ok)
{
   bool dst = GsfEuDst(utc, ok);
   return dst ? 7200 : 3600;
}

datetime GsfUtcToPrague(datetime utc, bool &ok)
{
   return (datetime)((long)utc + GsfPragueOffset(utc, ok));
}

// Numero del giorno FTMO: giorni locali di Praga dal 1970-01-01.
long GsfPragueDayId(datetime utc, bool &ok)
{
   return GsfFloorDiv((long)GsfUtcToPrague(utc, ok), GSF_DAY_SEC);
}

// Istante UTC della mezzanotte di Praga del giorno dayId. La mezzanotte non cade
// mai nell'ora del cambio (01:00 UTC): vale l'offset di un'ora prima.
datetime GsfPragueDayStartUtc(long dayId, bool &ok)
{
   long localMidnight = dayId * GSF_DAY_SEC;
   int  off = GsfPragueOffset((datetime)(localMidnight - 3600), ok);
   return (datetime)(localMidnight - off);
}

// Offset del server (secondi) in un istante UTC. model: 0 = GMT+2/+3 con DST USA,
// 1 = GMT+2/+3 con DST UE, 2 = fisso.
int GsfServerOffsetAtUtc(int model, int fixedOffsetSec, datetime utc, bool &ok)
{
   ok = true;
   if(model == 0)
   {
      bool d = GsfUsDst(utc, ok);
      return d ? 10800 : 7200;
   }
   if(model == 1)
   {
      bool d = GsfEuDst(utc, ok);
      return d ? 10800 : 7200;
   }
   return fixedOffsetSec;
}

datetime GsfUtcToServer(int model, int fixedOffsetSec, datetime utc, bool &ok)
{
   return (datetime)((long)utc + GsfServerOffsetAtUtc(model, fixedOffsetSec, utc, ok));
}

datetime GsfServerToUtc(int model, int fixedOffsetSec, datetime server, bool &ok)
{
   if(model != 0 && model != 1)
   {
      ok = true;
      return (datetime)((long)server - fixedOffsetSec);
   }
   bool ok3 = true, ok2 = true;
   datetime u3 = (datetime)((long)server - 10800);
   datetime u2 = (datetime)((long)server - 7200);
   int o3 = GsfServerOffsetAtUtc(model, fixedOffsetSec, u3, ok3);
   int o2 = GsfServerOffsetAtUtc(model, fixedOffsetSec, u2, ok2);
   ok = ok3 && ok2;
   if(o3 == 10800)
      return u3;
   if(o2 == 7200)
      return u2;
   return u2;   // ora saltata al cambio di primavera: non esiste nell'ora server
}

// Pavimenti FTMO ufficiali e operativi (percentuali in forma decimale).
double GsfOfficialDailyFloor(double B, double C)      { return B - 0.05 * C; }
double GsfOfficialTotalFloor(double C)                { return 0.90 * C; }
double GsfOpDailyFloor(double B, double C, double p)  { return B - p * C; }
double GsfOpTotalFloor(double C, double q)            { return C * (1.0 - q); }
double GsfOpFloor(double B, double C, double p, double q)
{
   return MathMax(GsfOpDailyFloor(B, C, p), GsfOpTotalFloor(C, q));
}

// H = max(0, E - F - R)
double GsfHeadroom(double E, double F, double R)
{
   return MathMax(0.0, E - F - R);
}

int GsfSlotsLeft(int N, int used)
{
   int left = N - used;
   return left > 0 ? left : 0;
}

// budget = min(p*C/N, H/N_rimaste, T*C); zero se non restano quote.
double GsfBudget(double C, double p, int N, int nLeft, double H, double T)
{
   if(N <= 0 || nLeft <= 0 || C <= 0.0)
      return 0.0;
   double b = MathMin(p * C / N, H / nLeft);
   b = MathMin(b, T * C);
   return MathMax(0.0, b);
}

// Volume arrotondato per difetto al passo; 0 = sotto il lotto minimo.
double GsfFloorToStep(double lots, double step)
{
   if(step <= 0.0 || lots <= 0.0)
      return 0.0;
   double v = MathFloor(lots / step + 1e-9) * step;
   return MathRound(v * 1e8) / 1e8;
}

double GsfLotsFromBudget(double budget, double costPerLot, double step, double minLot, double maxLot)
{
   if(budget <= 0.0 || costPerLot <= 0.0 || step <= 0.0)
      return 0.0;
   double lots = GsfFloorToStep(budget / costPerLot, step);
   if(maxLot > 0.0 && lots > maxLot)
      lots = GsfFloorToStep(maxLot, step);
   if(lots < minLot - 1e-12)
      return 0.0;
   return lots;
}

// Commissione di UN lato per 1 lotto. mode: 0 sconosciuta, 1 zero, 2 fissa per lotto,
// 3 percentuale del controvalore. known = false quando la tariffa non è nota.
double GsfCommissionSide(int mode, double fixedPerLot, double pctPerSide, double notionalPerLot,
                         double unknownReserve, bool &known)
{
   known = true;
   if(mode == 1)
      return 0.0;
   if(mode == 2)
      return MathMax(0.0, fixedPerLot);
   if(mode == 3)
      return MathMax(0.0, pctPerSide) / 100.0 * MathMax(0.0, notionalPerLot);
   known = false;
   return MathMax(0.0, unknownReserve);
}

double GsfTotalCostPerLot(double lossSL, double slipSL, double slipEntry, double commOpen,
                          double commClose, double fees, double swapCost)
{
   return MathMax(0.0, lossSL) + MathMax(0.0, slipSL) + MathMax(0.0, slipEntry) +
          MathMax(0.0, commOpen) + MathMax(0.0, commClose) + MathMax(0.0, fees) + MathMax(0.0, swapCost);
}

// Saldo alle 00:00 di Praga dal saldo attuale e dai movimenti successivi. Senza
// storico prima della mezzanotte (conto nuovo o inizio del test) vale il primo deposito.
double GsfDayStartBalance(double balanceNow, double movesSinceMidnight, bool hasHistoryBefore, double firstDeposit)
{
   if(!hasHistoryBefore && firstDeposit > 0.0)
      return firstDeposit;
   return balanceNow - movesSinceMidnight;
}

// status: 0 = solo ricostruito, 1 = coincidono, 2 = diversi (si usa il maggiore, più prudente)
double GsfReconcileB(bool hasSaved, double saved, double rebuilt, double tol, int &status)
{
   if(!hasSaved)
   {
      status = 0;
      return rebuilt;
   }
   if(MathAbs(saved - rebuilt) <= tol)
   {
      status = 1;
      return rebuilt;
   }
   status = 2;
   return MathMax(saved, rebuilt);
}

// Doppio ingresso: la barra del segnale già inviata (stato salvato 1, 2 o 3) non riparte
// al primo tentativo, nemmeno dopo un riavvio. I tentativi successivi (requote, esito
// riconciliato come non eseguito) passano solo dal ramo di riconciliazione.
bool GsfSignalHandled(long savedKey, int savedState, long key, int attempt)
{
   return attempt == 1 && savedKey == key && savedState != 0;
}

// Aggiunge id se assente: raggruppa i fill parziali dello stesso ordine.
bool GsfAddUnique(ulong &ids[], ulong id)
{
   int n = ArraySize(ids);
   for(int i = 0; i < n; i++)
      if(ids[i] == id)
         return false;
   ArrayResize(ids, n + 1);
   ids[n] = id;
   return true;
}

// News FTMO. 0 = nulla, 1 = niente nuovi ingressi, 2 = chiudi e cancella ora,
// 3 = dentro la finestra ufficiale: nessuna operazione.
int GsfFtmoNewsAction(datetime now, datetime ev, int windowMin, int leadMin, int noEntryMin, int resumeMin)
{
   long n = (long)now, e = (long)ev;
   long w = (long)windowMin * 60;
   long lead = (long)leadMin * 60;
   if(n >= e - w && n <= e + w)
      return 3;
   if(n >= e - w - lead && n < e - w)
      return 2;
   if(n >= e - w - lead - (long)noEntryMin * 60 && n < e - w - lead)
      return 1;
   if(n > e + w && n <= e + w + (long)resumeMin * 60)
      return 1;
   return 0;
}

// Unisce sessioni ordinate che si toccano (fine e inizio entro tolSec).
void GsfMergeSessions(datetime &s[], datetime &e[], int &n, long tolSec)
{
   if(n <= 1)
      return;
   int k = 0;
   for(int i = 1; i < n; i++)
   {
      if((long)s[i] <= (long)e[k] + tolSec)
      {
         if((long)e[i] > (long)e[k])
            e[k] = e[i];
      }
      else
      {
         k++;
         s[k] = s[i];
         e[k] = e[i];
      }
   }
   n = k + 1;
}

// Inizio della prossima pausa lunga almeno minGapSec (fine della sessione che la
// precede); 0 se nessuna nota. Se ora è già dentro la pausa, restituisce il suo inizio.
datetime GsfNextLongPause(datetime now, const datetime &s[], const datetime &e[], int n, long minGapSec)
{
   for(int i = 0; i + 1 < n; i++)
   {
      long gap = (long)s[i + 1] - (long)e[i];
      if(gap < minGapSec)
         continue;
      if((long)s[i + 1] <= (long)now)
         continue;
      return e[i];
   }
   return 0;
}

// Lock condiviso tra le istanze del terminale (variabile globale atomica).
bool GsfLockTry(string name, double token, double nowSec, double staleSec)
{
   if(!GlobalVariableCheck(name))
      GlobalVariableTemp(name);
   string ts = name + "_T";
   double cur = GlobalVariableGet(name);
   if(cur == token)
   {
      GlobalVariableSet(ts, nowSec);
      return true;
   }
   if(cur != 0.0)
   {
      double since = GlobalVariableCheck(ts) ? GlobalVariableGet(ts) : 0.0;
      if(nowSec - since < staleSec)
         return false;
   }
   if(!GlobalVariableSetOnCondition(name, token, cur))
      return false;
   GlobalVariableSet(ts, nowSec);
   return true;
}

void GsfLockRelease(string name, double token)
{
   if(GlobalVariableCheck(name) && GlobalVariableGet(name) == token)
      GlobalVariableSetOnCondition(name, 0.0, token);
}

// Prenotazioni di rischio: una variabile per istanza con il rischio in valuta del conto.
string GsfResName(string prefix, double token)
{
   return prefix + DoubleToString(token, 0);
}

void GsfReserve(string prefix, double token, double risk, double nowSec)
{
   string n = GsfResName(prefix, token);
   GlobalVariableSet(n, risk);
   GlobalVariableSet(n + "_T", nowSec);
}

void GsfReserveTouch(string prefix, double token, double nowSec)
{
   string n = GsfResName(prefix, token);
   if(GlobalVariableCheck(n))
      GlobalVariableSet(n + "_T", nowSec);
}

void GsfUnreserve(string prefix, double token)
{
   string n = GsfResName(prefix, token);
   GlobalVariableDel(n);
   GlobalVariableDel(n + "_T");
}

double GsfReservationOf(string prefix, double token)
{
   string n = GsfResName(prefix, token);
   return GlobalVariableCheck(n) ? GlobalVariableGet(n) : 0.0;
}

// Somma delle prenotazioni vive (quelle non rinnovate da staleSec sono ignorate).
double GsfReservations(string prefix, double nowSec, double staleSec, int &count)
{
   count = 0;
   double sum = 0.0;
   int total = GlobalVariablesTotal();
   for(int i = 0; i < total; i++)
   {
      string n = GlobalVariableName(i);
      if(StringFind(n, prefix) != 0)
         continue;
      int len = StringLen(n);
      if(len >= 2 && StringSubstr(n, len - 2, 2) == "_T")
         continue;
      double t = GlobalVariableCheck(n + "_T") ? GlobalVariableGet(n + "_T") : 0.0;
      if(nowSec - t > staleSec)
         continue;
      sum += MathMax(0.0, GlobalVariableGet(n));
      count++;
   }
   return sum;
}

// Riga del file eventi FTMO: "aaaa.mm.gg hh:mi,STRUMENTO,evento" (ora UTC) oppure
// "#coverage_utc,aaaa.mm.gg hh:mi,aaaa.mm.gg hh:mi". Ritorna 0 ignorata, 1 evento
// che riguarda XAUUSD, 2 intervallo di copertura.
int GsfParseFtmoNewsLine(string line, string matchList, datetime &t, datetime &covFrom, datetime &covTo)
{
   StringTrimLeft(line);
   StringTrimRight(line);
   if(StringLen(line) < 10)
      return 0;
   string parts[];
   int n = StringSplit(line, ',', parts);
   if(n < 2)
      return 0;
   for(int i = 0; i < n; i++)
   {
      StringTrimLeft(parts[i]);
      StringTrimRight(parts[i]);
   }
   if(StringFind(parts[0], "#coverage") == 0)
   {
      if(n < 3)
         return 0;
      covFrom = StringToTime(parts[1]);
      covTo   = StringToTime(parts[2]);
      return (covFrom > 0 && covTo > covFrom) ? 2 : 0;
   }
   ushort c0 = StringGetCharacter(parts[0], 0);
   if(c0 < '0' || c0 > '9')
      return 0;
   t = StringToTime(parts[0]);
   if(t <= 0)
      return 0;
   string instr = parts[1];
   StringToUpper(instr);
   string tokens[];
   int k = StringSplit(matchList, ',', tokens);
   for(int j = 0; j < k; j++)
   {
      string tok = tokens[j];
      StringTrimLeft(tok);
      StringTrimRight(tok);
      StringToUpper(tok);
      if(tok != "" && StringFind(instr, tok) >= 0)
         return 1;
   }
   return 0;
}
//==================== GSF_PURE_END ====================

//--- strutture
struct GsfSnap
{
   double E, bal, B, C, Fd, Ft, F, offD, offT;
   double rOwn, rOthers, rPend, rRes, R, H;
   int    used, nLeft, resCount;
   int    noSL, unknown;
   int    othPos, othOrd;
   double othVol, othPL, othRisk;
   string why;
};

struct GsfCost
{
   double lossSL, slipSL, slipEntry, commOpen, commClose, fee, swap, total;
   bool   commKnown, swapApplies;
   string note;
};

struct GsfReq
{
   bool     active;
   int      phase;        // 1 = verifica del fill, 2 = esito sconosciuto da riconciliare
   long     sigKey;
   int      dir, attempt;
   string   comment;
   datetime sent;         // ora server dell'invio
   double   sentSec;      // NowSec() dell'invio
   ulong    order;
   double   reqLots, reqPrice, budget, sl, tp, atr;
   uint     retcode;
};

struct GsfQueued
{
   bool     active;
   int      dir, attempt;
   long     sigKey;
   double   atr;
   datetime bar;
   double   until;
};

//--- globali della strategia (come l'originale)
CTrade    g_trade;
int       hTrend = INVALID_HANDLE, hRSI = INVALID_HANDLE, hATR = INVALID_HANDLE, hATRD1 = INVALID_HANDLE;
int       hEmaH1 = INVALID_HANDLE, hEmaD1 = INVALID_HANDLE, hAdxH1 = INVALID_HANDLE;
double    orbHigh = 0, orbLow = 0;
datetime  lastBarTime   = 0;
datetime  cooldownUntil = 0;

//--- news strategiche (originale)
datetime newsLastCheck   = 0;
datetime newsFileT[];                  // tester: eventi in ora server
datetime newsFileUtc[];                // tester: stessi eventi in UTC (proxy FTMO)
bool     newsFileLoaded  = false;
bool     newsExportPending = false;
bool     newsBlocked     = false;
string   newsBlockInfo   = "";
string   newsNextInfo    = "";

//--- conto, fuso, giorno FTMO
double   g_C = 0, g_p = 0, g_q = 0, g_T = 0;
long     g_login = 0;
bool     g_idOk = false;      // conto e server identificati (nel tester il login può valere 0)
string   g_serverName = "";
uint     g_srvHash = 0;
string   g_identityWhy = "conto non ancora inizializzato";
string   g_currencyWhy = "";
bool     g_tzOk = false;
string   g_tzWhy = "fuso non ancora verificato";
long     g_measuredOffset = 0;
bool     g_measuredOk = false;
double   g_lastTzCheck = -1000;
long     g_dayId = -1;
bool     g_dayReady = false;
string   g_dayWhy = "saldo di mezzanotte non ancora ricostruito";
double   g_B = 0;
datetime g_dayStartSrv = 0;
double   g_lastBRecheck = 0;
bool     g_utcFail = false;
long     g_savedDayId = -1;     // ultimo giorno FTMO salvato su file
double   g_savedB = 0;          // B salvato per quel giorno

//--- blocchi
long     g_dailyBlockDay = -1;
bool     g_totalBlock = false;
string   g_totalBlockWhy = "";
double   g_lastBlockExit = -1000;

//--- persistenza, lock, prenotazioni, segnali
string   g_acctFile = "", g_instFile = "";
string   g_lockName = "", g_resPrefix = "";
double   g_token = 1;
long     g_sigKey = 0;
int      g_sigState = 0;      // 0 libero, 1 invio in corso, 2 eseguito, 3 non eseguito
int      g_sigAttempt = 0;
datetime g_sigTime = 0;
GsfReq   g_req;
GsfQueued g_queue;
ulong    g_trimPosId = 0;
double   g_trimUntil = 0;
double   g_observedComm = 0;  // commissione osservata nello storico, per lotto e lato

//--- news FTMO
datetime g_fnEv[];
datetime g_fnCovA[], g_fnCovB[];
bool     g_fnLoaded = false;
double   g_fnLoadedAt = -100000;
string   g_fnInfo = "";
datetime g_fnProxy[];
double   g_fnProxyAt = -100000;
int      g_ftmoAction = 0;
string   g_ftmoInfo = "";
bool     g_ftmoGap = false;
string   g_ftmoGapInfo = "";
double   g_ftmoLastUpdate = -1000;

//--- varie
string   g_lastExposureSig = "";
datetime g_pauseCacheAt = 0;
datetime g_pauseStart = 0;

#define GSF_LOCK_STALE_SEC 30.0
#define GSF_RES_STALE_SEC  120.0

//+------------------------------------------------------------------+
//| Avvio                                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpInitialCapital <= 0)
   {
      Print("InpInitialCapital deve essere > 0");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpDailyLossPct <= 0 || InpDailyLossPct > 5.0)
   {
      Print("InpDailyLossPct (p) deve essere > 0 e <= 5 (limite FTMO giornaliero)");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpMaxLossPct <= 0 || InpMaxLossPct > 10.0)
   {
      Print("InpMaxLossPct (q) deve essere > 0 e <= 10 (limite FTMO complessivo)");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpDailySlots < 1 || InpMaxTradeRiskPct <= 0 || InpMaxTradeRiskPct > 5.0 || InpMaxSignalsPerDay < 0)
   {
      Print("Quote non valide: InpDailySlots >= 1, 0 < InpMaxTradeRiskPct <= 5, InpMaxSignalsPerDay >= 0");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpSlippagePts < 0 || InpEntrySlippagePts < 0 || InpCommissionPerLotSide < 0 || InpCommissionPctSide < 0 ||
      InpExtraFeePerLotSide < 0 || InpUnknownCommissionReserve < 0)
   {
      Print("I costi non possono essere negativi");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpFtmoNewsWindowMin < 2 || InpFtmoNewsCloseLeadMin < 0 || InpPauseMinHours < 1)
   {
      Print("News FTMO: la finestra deve essere almeno 2 minuti; pause: almeno 1 ora");
      return INIT_PARAMETERS_INCORRECT;
   }

   g_C = InpInitialCapital;
   g_p = InpDailyLossPct / 100.0;
   g_q = InpMaxLossPct / 100.0;
   g_T = InpMaxTradeRiskPct / 100.0;

   // Due copie su grafici dello stesso simbolo raddoppierebbero i segnali (originale).
   if(!MQLInfoInteger(MQL_TESTER) && AnotherCopyRunning())
   {
      Alert("GoldScalper FTMO " + _Symbol + ": un'altra copia è già attiva su questo simbolo - tienine una sola");
      return INIT_FAILED;
   }

   // Indicatori esattamente come nell'originale (valori della barra chiusa, shift 1).
   ENUM_TIMEFRAMES trendTF = (InpTrendTF == PERIOD_CURRENT) ? InpTF : InpTrendTF;
   hTrend = iMA(_Symbol, trendTF, InpTrendEMA, 0, MODE_EMA, PRICE_CLOSE);
   hRSI   = iRSI(_Symbol, InpTF, InpRSIPeriod, PRICE_CLOSE);
   hATR   = iATR(_Symbol, InpTF, InpATRPeriod);
   hATRD1 = iATR(_Symbol, PERIOD_D1, 14);
   hEmaH1 = iMA(_Symbol, PERIOD_H1, 200, 0, MODE_EMA, PRICE_CLOSE);
   hEmaD1 = iMA(_Symbol, PERIOD_D1, 50, 0, MODE_EMA, PRICE_CLOSE);
   hAdxH1 = iADX(_Symbol, PERIOD_H1, 14);
   if(hTrend == INVALID_HANDLE || hRSI == INVALID_HANDLE || hATR == INVALID_HANDLE || hATRD1 == INVALID_HANDLE ||
      hEmaH1 == INVALID_HANDLE || hEmaD1 == INVALID_HANDLE || hAdxH1 == INVALID_HANDLE)
   {
      Print("Creazione indicatori fallita: ", GetLastError());
      return INIT_FAILED;
   }

   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints(InpEntrySlippagePts);
   g_trade.SetTypeFillingBySymbol(_Symbol);

   ZeroMemory(g_req);
   ZeroMemory(g_queue);
   g_token = (double)(MathAbs((double)(ChartID() % 1000000000000)) + 1.0);

   string ccy = AccountInfoString(ACCOUNT_CURRENCY);
   if(StringFind(_Symbol, "XAU") < 0 && StringFind(_Symbol, "GOLD") < 0)
      Print("ATTENZIONE: il simbolo ", _Symbol, " non sembra oro (XAUUSD). La strategia è stata scritta per XAUUSD M15.");
   PrintFormat("GoldScalper FTMO 2-Step v%s su %s | fase %s | C=%.2f %s p=%.2f%% q=%.2f%% | N=%d T=%.2f%% | segnali EA/giorno=%d | magic %I64u",
               GSF_VERSION, _Symbol, PhaseText(), g_C, InpAccountCurrency, InpDailyLossPct, InpMaxLossPct,
               InpDailySlots, InpMaxTradeRiskPct, InpMaxSignalsPerDay, InpMagic);
   PrintFormat("Costi: %s | fee extra %.2f/lotto/lato | slippage SL %d pt, ingresso %d pt | swap %s | valuta conto %s",
               CommissionText(), InpExtraFeePerLotSide, InpSlippagePts, InpEntrySlippagePts,
               InpSwapIfApplicable ? "se applicabile" : "ignorato", ccy);
   PrintFormat("Fuso server (segnale): %s | giorno FTMO: mezzanotte Europe/Prague con ora legale storica",
               EnumToString(InpServerTz));

   EnsureIdentity();
   TzCheck(true);
   RefreshFtmoDay(true);
   CheckOwnPositionsOnStart();
   newsExportPending = true;
   EventSetTimer(1);
   UpdatePanel();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(g_idOk && !g_req.active)
      GsfUnreserve(g_resPrefix, g_token);
   if(g_idOk && !MQLInfoInteger(MQL_TESTER))
      GsfLockRelease(g_lockName, g_token);
   if(reason == REASON_REMOVE || reason == REASON_CLOSE || reason == REASON_ACCOUNT)
      Print("EA fermato", CountPositions() > 0 ? ": la posizione aperta mantiene lo SL sul server" : "");
   Comment("");
   IndicatorRelease(hTrend);
   IndicatorRelease(hRSI);
   IndicatorRelease(hATR);
   IndicatorRelease(hATRD1);
   IndicatorRelease(hEmaH1);
   IndicatorRelease(hEmaD1);
   IndicatorRelease(hAdxH1);
}

//+------------------------------------------------------------------+
//| Eventi                                                           |
//+------------------------------------------------------------------+
void OnTick()
{
   if(!EnsureIdentity())
      return;
   TzCheck(false);
   RefreshFtmoDay(false);
   GuardCheck("tick");
   FtmoNewsUpdate(false);
   NewsBlackout();
   ManagePositions();
   ProcessExits();
   RequestStep();
   QueueStep();

   if(!IsNewBar())
      return;

   if(CountPositions() > 0)
      return;
   int tradesToday = TodayEntriesServerDay();
   string block = BlockReason(tradesToday);
   if(block != "")
   {
      SkipLog("", block);
      return;
   }
   double atr[];
   if(!GetBuf(hATR, atr))
      return;
   double a = atr[0];
   if(InpMinATR > 0 && a < InpMinATR)
      return;

   int signal = GetSignal();
   if(signal == 0)
      return;
   if(InpMinConfidence > 0)
   {
      int score = ConfidenceScore(signal);
      if(score < InpMinConfidence)
      {
         PrintFormat("Segnale %s saltato: punteggio direzionale %d/4 (minimo %d)", signal > 0 ? "BUY" : "SELL", score, InpMinConfidence);
         return;
      }
   }
   if((signal > 0 && !InpAllowBuy) || (signal < 0 && !InpAllowSell))
      return;
   long key = (long)iTime(_Symbol, InpTF, 1);   // la barra chiusa che ha dato il segnale
   StartEntry(signal, a, key, 1);
}

void OnTimer()
{
   if(!EnsureIdentity())
   {
      UpdatePanel();
      return;
   }
   TzCheck(false);
   RefreshFtmoDay(false);
   GuardCheck("timer");
   FtmoNewsUpdate(false);
   NewsBlackout();
   NewsExportIfStale();
   ProcessExits();
   RequestStep();
   QueueStep();
   EnsureOwnStops();
   ExposureJournal();
   UpdatePanel();
}

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
{
   if(g_idOk)
      GuardCheck("transazione");
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD)
      return;
   if(!HistoryDealSelect(trans.deal))
      return;
   if((ulong)HistoryDealGetInteger(trans.deal, DEAL_MAGIC) != InpMagic ||
      HistoryDealGetString(trans.deal, DEAL_SYMBOL) != _Symbol)
      return;

   long entry = HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
   if(entry == DEAL_ENTRY_IN)
   {
      if(g_req.active)
         RequestStep();
      return;
   }
   if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY)
      return;

   double price = HistoryDealGetDouble(trans.deal, DEAL_PRICE);
   double pl    = HistoryDealGetDouble(trans.deal, DEAL_PROFIT) + HistoryDealGetDouble(trans.deal, DEAL_SWAP) +
                  HistoryDealGetDouble(trans.deal, DEAL_COMMISSION) + HistoryDealGetDouble(trans.deal, DEAL_FEE);
   long   why   = HistoryDealGetInteger(trans.deal, DEAL_REASON);
   ulong  posId = (ulong)HistoryDealGetInteger(trans.deal, DEAL_POSITION_ID);
   string side  = HistoryDealGetInteger(trans.deal, DEAL_TYPE) == DEAL_TYPE_SELL ? "BUY" : "SELL";
   string how   = why == DEAL_REASON_TP ? "TP" : why == DEAL_REASON_SL ? "SL" : "chiusura";
   bool   trim  = (posId == g_trimPosId && NowSec() <= g_trimUntil);
   PrintFormat("%s %s %.2f @ %s | P/L %.2f %s%s", how, side, HistoryDealGetDouble(trans.deal, DEAL_VOLUME),
               DoubleToString(price, _Digits), pl, AccountInfoString(ACCOUNT_CURRENCY), trim ? " (riduzione volume)" : "");
   // Pausa dopo una perdita (originale), non per le riduzioni di volume dopo il fill.
   if(pl < 0 && !trim && InpLossCooldownMin > 0)
   {
      cooldownUntil = TimeCurrent() + InpLossCooldownMin * 60;
      SaveInstanceState();
   }
}

//+------------------------------------------------------------------+
//| Segnale (GoldScalperM15 originale, barra chiusa di InpTF)        |
//+------------------------------------------------------------------+
int GetSignal()
{
   double trend[];
   if(!GetBuf(hTrend, trend))
      return 0;

   // Range di oggi tra InpRangeStartHour e InpRangeEndHour (ora server); segnale
   // alla prima chiusura oltre il range dopo che si è formato.
   double c = iClose(_Symbol, InpTF, 1);
   datetime barTime = iTime(_Symbol, InpTF, 1);
   MqlDateTime bt;
   TimeToStruct(barTime, bt);
   if(bt.hour < InpRangeEndHour)
      return 0;
   datetime day0 = barTime - (barTime % 86400);
   datetime rs = day0 + InpRangeStartHour * 3600;
   datetime re = day0 + InpRangeEndHour * 3600 - 1;
   double hs[], ls[];
   if(CopyHigh(_Symbol, InpTF, rs, re, hs) < 2 || CopyLow(_Symbol, InpTF, rs, re, ls) < 2)
      return 0;
   double rHigh = hs[ArrayMaximum(hs)];
   double rLow  = ls[ArrayMinimum(ls)];
   orbHigh = rHigh;
   orbLow  = rLow;
   static datetime rangeLogged = 0;
   if(rangeLogged != day0)
   {
      rangeLogged = day0;
      double atrD1[];
      double c0 = iClose(_Symbol, PERIOD_D1, 1);
      string vol = (GetBuf(hATRD1, atrD1) && c0 > 0) ? StringFormat(" | ATR D1 %.2f%%", atrD1[0] / c0 * 100.0) : "";
      PrintFormat("Range di oggi (server %s): %s - %s%s", TimeToString(day0, TIME_DATE),
                  DoubleToString(rLow, _Digits), DoubleToString(rHigh, _Digits), vol);
   }
   double prev = iClose(_Symbol, InpTF, 2);
   if(c > rHigh && prev <= rHigh && TrendOK(1, c, trend[0]))  return 1;
   if(c < rLow  && prev >= rLow  && TrendOK(-1, c, trend[0])) return -1;
   return 0;
}

bool TrendOK(int dir, double close, double trendEma)
{
   if(!InpUseTrend)
      return true;
   return dir > 0 ? close > trendEma : close < trendEma;
}

// Punteggio 0-4: trend D1 (EMA50), trend H1 (EMA200), ADX(14) H1 tra 20 e 30, RSI(14) M15 >= 70 nella direzione.
int ConfidenceScore(int dir)
{
   double c = iClose(_Symbol, InpTF, 1);
   double b[];
   int score = 0;
   if(GetBuf(hEmaD1, b) && (c > b[0]) == (dir > 0)) score++;
   if(GetBuf(hEmaH1, b) && (c > b[0]) == (dir > 0)) score++;
   if(GetBuf(hAdxH1, b) && b[0] >= 20 && b[0] < 30) score++;
   if(GetBuf(hRSI, b) && (dir > 0 ? b[0] : 100.0 - b[0]) >= 70) score++;
   return score;
}

// Perché ora non si può aprire ("" = consentito). Prima le regole FTMO, poi i filtri originali.
string BlockReason(int tradesToday)
{
   string f = FtmoEntryBlock();
   if(f != "")                                   return f;
   if(TimeCurrent() < cooldownUntil)             return "Pausa dopo perdita fino alle " + TimeToString(cooldownUntil, TIME_MINUTES);
   if(newsBlocked)                               return "Finestra news strategica: " + newsBlockInfo;
   if(InpMaxSignalsPerDay > 0 && tradesToday >= InpMaxSignalsPerDay)
                                                 return "Ingressi dell'EA per oggi esauriti";
   if(!InSession())                              return "Fuori orario di ingresso";
   if(TimeCurrent() >= ExitDeadline())           return "Chiusura giornaliera o mercato in chiusura";
   if(!SpreadOK())                               return "Spread troppo ampio";
   if(!VolatilityOK())                           return "Volatilità bassa (ATR D1)";
   return "";
}

bool InSession()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(InpStartHour <= InpEndHour)
      return dt.hour >= InpStartHour && dt.hour < InpEndHour;
   return dt.hour >= InpStartHour || dt.hour < InpEndHour;
}

bool IsFridayClose()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   return dt.day_of_week == 5 && dt.hour >= InpFridayCloseHour;
}

// ATR giornaliero (ultima barra D1 chiusa) in % del prezzo.
bool VolatilityOK()
{
   if(InpMinDailyATRPct <= 0)
      return true;
   double d1[];
   double price = iClose(_Symbol, InpTF, 1);
   return GetBuf(hATRD1, d1) && price > 0 && d1[0] / price * 100.0 >= InpMinDailyATRPct;
}

bool SpreadOK()
{
   double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return spread <= InpMaxSpread;
}

// Valore della barra chiusa (shift 1) in buf[0].
bool GetBuf(int handle, double &buf[])
{
   ArraySetAsSeries(buf, true);
   return CopyBuffer(handle, 0, 1, 1, buf) == 1;
}

double MinStopDistance()
{
   long   level  = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long   freeze = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return MathMax(level, freeze) * _Point + spread;
}

double NormPrice(double price)
{
   double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0)
      tick = _Point;
   return NormalizeDouble(MathRound(price / tick) * tick, _Digits);
}

bool IsMine()
{
   return PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic;
}

int CountPositions()
{
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PositionGetTicket(i) > 0 && IsMine())
         n++;
   return n;
}

bool IsNewBar()
{
   datetime t = iTime(_Symbol, InpTF, 0);
   if(t == 0 || t == lastBarTime)
      return false;
   lastBarTime = t;
   return true;
}

// Ingressi di questo EA nel giorno server corrente (fill parziali raggruppati per ordine).
int TodayEntriesServerDay()
{
   datetime dayStart = TimeCurrent() - (TimeCurrent() % 86400);
   ulong ids[];
   ArrayResize(ids, 0);
   if(HistorySelect(dayStart, TimeCurrent() + 86400))
   {
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
      {
         ulong deal = HistoryDealGetTicket(i);
         if(deal == 0 || HistoryDealGetString(deal, DEAL_SYMBOL) != _Symbol ||
            (ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) != InpMagic)
            continue;
         long e = HistoryDealGetInteger(deal, DEAL_ENTRY);
         if(e != DEAL_ENTRY_IN && e != DEAL_ENTRY_INOUT)
            continue;
         ulong ord = (ulong)HistoryDealGetInteger(deal, DEAL_ORDER);
         GsfAddUnique(ids, ord > 0 ? ord : deal);
      }
   }
   return ArraySize(ids);
}

// Pareggio e trailing (spenti per default, come l'originale).
void ManagePositions()
{
   if(InpBE_ATR <= 0 && InpTrail_ATR <= 0)
      return;
   if(!CanTradeNow())
      return;
   double atr[];
   if(!GetBuf(hATR, atr))
      return;
   double a       = atr[0];
   double minDist = MinStopDistance();
   double bid     = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask     = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double trailStart = InpTrailStart_ATR < 0 ? InpTrail_ATR : InpTrailStart_ATR;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !IsMine())
         continue;
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      long   type = PositionGetInteger(POSITION_TYPE);
      double target = 0;
      if(type == POSITION_TYPE_BUY)
      {
         double gain = bid - open;
         if(InpBE_ATR > 0 && gain >= a * InpBE_ATR)
            target = open + a * 0.1;
         if(InpTrail_ATR > 0 && gain >= a * trailStart)
            target = MathMax(target, bid - a * InpTrail_ATR);
         if(target <= 0)
            continue;
         target = NormPrice(MathMin(target, bid - minDist));
         if(target > sl + _Point)
            g_trade.PositionModify(ticket, target, tp);
      }
      else
      {
         double gain = open - ask;
         if(InpBE_ATR > 0 && gain >= a * InpBE_ATR)
            target = open - a * 0.1;
         if(InpTrail_ATR > 0 && gain >= a * trailStart)
            target = (target > 0) ? MathMin(target, ask + a * InpTrail_ATR) : ask + a * InpTrail_ATR;
         if(target <= 0)
            continue;
         target = NormPrice(MathMax(target, ask + minDist));
         if(sl == 0 || target < sl - _Point)
            g_trade.PositionModify(ticket, target, tp);
      }
   }
}

// Tetto originale: controvalore <= InpMaxExposure x equity, e InpMaxLot.
double MaxLotCap(double price)
{
   double cap = InpMaxLot > 0 ? InpMaxLot : 0;
   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(InpMaxExposure > 0 && tickVal > 0 && tickSize > 0 && price > 0)
   {
      double valuePerLot = price / tickSize * tickVal;
      double expCap = AccountInfoDouble(ACCOUNT_EQUITY) * InpMaxExposure / valuePerLot;
      cap = cap > 0 ? MathMin(cap, expCap) : expCap;
   }
   return cap;
}

bool AnotherCopyRunning()
{
   string me = MQLInfoString(MQL_PROGRAM_NAME);
   for(long c = ChartFirst(); c >= 0; c = ChartNext(c))
      if(c != ChartID() && ChartSymbol(c) == _Symbol && ChartGetString(c, CHART_EXPERT_NAME) == me)
         return true;
   return false;
}

//+------------------------------------------------------------------+
//| Uscite orarie e del venerdì (originale v1.53) + pause > 2 h      |
//+------------------------------------------------------------------+
datetime MakeDate(int y, int m, int d)
{
   MqlDateTime t;
   ZeroMemory(t);
   t.year = y; t.mon = m; t.day = d;
   return StructToTime(t);
}

int NthDow(int y, int m, int dow, int n)
{
   if(n > 0)
   {
      MqlDateTime t;
      TimeToStruct(MakeDate(y, m, 1), t);
      return 1 + (dow - t.day_of_week + 7) % 7 + (n - 1) * 7;
   }
   int last = 31;
   while(last > 27)
   {
      MqlDateTime t;
      TimeToStruct(MakeDate(y, m, last), t);
      if(t.mon == m && t.day_of_week == dow)
         return last;
      last--;
   }
   return last;
}

// Settimane in cui l'ora legale USA e quella UE sono sfasate (oro fermo ~23:00 server).
bool IsDstMismatch(datetime day)
{
   MqlDateTime t;
   TimeToStruct(day, t);
   int y = t.year;
   datetime usStart = MakeDate(y, 3, NthDow(y, 3, 0, 2)), euStart = MakeDate(y, 3, NthDow(y, 3, 0, -1));
   datetime euEnd   = MakeDate(y, 10, NthDow(y, 10, 0, -1)), usEnd = MakeDate(y, 11, NthDow(y, 11, 0, 1));
   return (day >= usStart && day < euStart) || (day >= euEnd && day < usEnd);
}

// Festivi USA con chiusura anticipata dell'oro.
bool IsUSEarlyClose(datetime day)
{
   MqlDateTime t;
   TimeToStruct(day, t);
   int y = t.year, m = t.mon, d = t.day, w = t.day_of_week;
   if(m == 1 && d == NthDow(y, 1, 1, 3))  return true;
   if(m == 2 && d == NthDow(y, 2, 1, 3))  return true;
   if(m == 5 && d == NthDow(y, 5, 1, -1)) return true;
   if(m == 9 && d == NthDow(y, 9, 1, 1))  return true;
   if(m == 11 && (d == NthDow(y, 11, 4, 4) || d == NthDow(y, 11, 4, 4) + 1)) return true;
   if(m == 12 && (d == 24 || d == 31) && w >= 1 && w <= 5) return true;
   if(m == 7 && ((d == 4 && w >= 1 && w <= 5) || (d == 3 && w == 5) || (d == 5 && w == 1))) return true;
   if(y >= 2022 && m == 6 && ((d == 19 && w >= 1 && w <= 5) || (d == 18 && w == 5) || (d == 20 && w == 1))) return true;
   return false;
}

long SessionEndSec(int dow)
{
   static long cache[7] = {-1, -1, -1, -1, -1, -1, -1};
   if(cache[dow] >= 0)
      return cache[dow];
   long end = 0;
   datetime from, to;
   for(uint i = 0; SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)dow, i, from, to); i++)
      end = GsfLMax(end, (long)to == 0 ? (long)86400 : (long)to);
   cache[dow] = end > 0 ? GsfLMin(end, (long)86400) : (long)86400;
   return cache[dow];
}

// Scadenza originale: chiusura giornaliera, del venerdì e session guard.
datetime CloseDeadline()
{
   datetime now = TimeCurrent(), day = now - now % 86400;
   MqlDateTime d;
   TimeToStruct(now, d);
   long dl = 86400;
   if(InpDailyCloseHour >= 0)                dl = GsfLMin(dl, (long)InpDailyCloseHour * 3600);
   if(InpCloseFriday && d.day_of_week == 5)  dl = GsfLMin(dl, (long)InpFridayCloseHour * 3600);
   if(InpSessionGuard)
   {
      long sess = SessionEndSec(d.day_of_week);
      if(IsDstMismatch(day))
         sess = GsfLMin(sess, (long)23 * 3600);
      dl = GsfLMin(dl, sess - (long)InpCloseBufferMin * 60);
      if(IsUSEarlyClose(day))
         dl = GsfLMin(dl, (long)InpHolidayCloseHour * 3600);
   }
   return day + (datetime)dl;
}

string CloseKind()
{
   datetime now = TimeCurrent(), day = now - now % 86400;
   MqlDateTime d;
   TimeToStruct(now, d);
   if(InpSessionGuard && IsUSEarlyClose(day) && InpHolidayCloseHour * 3600 <= (InpDailyCloseHour >= 0 ? InpDailyCloseHour * 3600 : 86400))
      return "festivo USA, chiusura anticipata";
   if(InpSessionGuard && IsDstMismatch(day) && 23 * 3600 - InpCloseBufferMin * 60 < (InpDailyCloseHour >= 0 ? InpDailyCloseHour * 3600 : 86400))
      return "settimana con ora legale sfasata";
   if(InpCloseFriday && d.day_of_week == 5 && InpFridayCloseHour < (InpDailyCloseHour >= 0 ? InpDailyCloseHour : 24))
      return "chiusura del venerdì";
   return "chiusura giornaliera";
}

// Prossima pausa di mercato lunga almeno InpPauseMinHours dalla tabella sessioni del broker.
bool NextLongPauseStart(datetime &pauseStart)
{
   datetime now = TimeCurrent();
   if(g_pauseCacheAt > 0 && now >= g_pauseCacheAt && now - g_pauseCacheAt < 600)
   {
      pauseStart = g_pauseStart;
      return pauseStart > 0;
   }
   datetime s[], e[];
   ArrayResize(s, 0);
   ArrayResize(e, 0);
   int n = 0;
   datetime day0 = now - now % 86400;
   for(int k = -1; k < 9; k++)
   {
      datetime d = day0 + k * 86400;
      int dow = GsfWeekday(GsfFloorDiv((long)d, GSF_DAY_SEC));
      datetime from, to;
      for(uint i = 0; SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)dow, i, from, to); i++)
      {
         long f = (long)from;
         long t = (long)to;
         if(t == 0 || t > 86400)
            t = 86400;
         if(t <= f)
            continue;
         ArrayResize(s, n + 1);
         ArrayResize(e, n + 1);
         s[n] = d + (datetime)f;
         e[n] = d + (datetime)t;
         n++;
      }
   }
   GsfMergeSessions(s, e, n, 60);
   g_pauseStart = (n > 0) ? GsfNextLongPause(now, s, e, n, (long)InpPauseMinHours * 3600) : (datetime)0;
   g_pauseCacheAt = now;
   static bool warned = false;
   if(n == 0 && !warned)
   {
      warned = true;
      Print("Tabella sessioni del broker non disponibile: la protezione pause > ", InpPauseMinHours,
            " h usa solo le chiusure originali (giornaliera, venerdì, festivi)");
   }
   pauseStart = g_pauseStart;
   return pauseStart > 0;
}

// Scadenza effettiva: la più vicina tra le regole originali e l'inizio della prossima pausa lunga.
datetime ExitDeadline()
{
   datetime dl = CloseDeadline();
   if(InpPauseGuard)
   {
      datetime ps;
      if(NextLongPauseStart(ps))
      {
         datetime d2 = ps - InpCloseBufferMin * 60;
         if(d2 < dl)
            dl = d2;
      }
   }
   return dl;
}

void ProcessExits()
{
   if(!CanTradeNow())
      return;    // dentro la finestra news FTMO ufficiale: nessuna esecuzione

   if(InpCloseFriday && IsFridayClose())
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0 || !IsMine())
            continue;
         PrintFormat("CLOSEAUDIT #%I64u tipo=venerdì scadenza=%02d:00 inviato=%s", ticket, InpFridayCloseHour,
                     TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS));
         ClosePosition(ticket, "chiusura del venerdì");
      }
      DeleteOwnOrders("chiusura del venerdì");
      return;
   }

   if(CountPositions() > 0)
   {
      datetime today = TimeCurrent() - (TimeCurrent() % 86400);
      datetime deadline = ExitDeadline();
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0 || !IsMine())
            continue;
         bool late = (datetime)PositionGetInteger(POSITION_TIME) < today;
         if(!late && TimeCurrent() < deadline)
            continue;
         string kind = late ? "DA UN GIORNO PRECEDENTE" : (deadline < CloseDeadline() ? "pausa di mercato" : CloseKind());
         PrintFormat("CLOSEAUDIT #%I64u tipo=%s scadenza=%s inviato=%s", ticket, kind,
                     TimeToString(late ? today : deadline, TIME_DATE | TIME_MINUTES), TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS));
         ClosePosition(ticket, kind);
      }
   }

   // News FTMO (finanziato Standard): uscita prima della finestra ufficiale.
   if(g_ftmoAction == 2)
   {
      if(CountPositions() > 0)
         CloseOwnPositions("news FTMO: " + g_ftmoInfo);
      DeleteOwnOrders("news FTMO");
   }

   // Filtro strategico originale (spento per default).
   if(InpNewsClosePos && newsBlocked && CountPositions() > 0)
      CloseOwnPositions("finestra news strategica: " + newsBlockInfo);
}

bool ClosePosition(ulong ticket, string why)
{
   for(int attempt = 0; attempt < 3; attempt++)
   {
      if(!PositionSelectByTicket(ticket))
         return true;
      if(g_trade.PositionClose(ticket))
      {
         uint rc = g_trade.ResultRetcode();
         if(rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL || rc == TRADE_RETCODE_PLACED)
            if(!PositionSelectByTicket(ticket))
               return true;
      }
      PrintFormat("Chiusura #%I64u (%s) tentativo %d fallita: %u %s", ticket, why, attempt + 1,
                  g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription());
      if(!MQLInfoInteger(MQL_TESTER))
         Sleep(300);
   }
   if(!PositionSelectByTicket(ticket))
      return true;
   static double lastAlert = -100000;
   if(NowSec() - lastAlert >= 600)
   {
      lastAlert = NowSec();
      Notify(StringFormat("Impossibile chiudere #%I64u (%s): %u %s - nuovo tentativo al prossimo tick",
                          ticket, why, g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription()));
   }
   return false;
}

void CloseOwnPositions(string why)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0 && IsMine())
         ClosePosition(ticket, why);
   }
}

void DeleteOwnOrders(string why)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol || (ulong)OrderGetInteger(ORDER_MAGIC) != InpMagic)
         continue;
      if(OrderDirOf((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE)) == 0 || IsMarketType((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE)))
         continue;
      if(g_trade.OrderDelete(t))
         PrintFormat("Pendente #%I64u cancellato (%s)", t, why);
   }
}

// Liquidazione dell'intero conto: solo con InpLiquidateAccountOnBlock = true.
void LiquidateAccount(string why)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0 || IsMarketType((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE)))
         continue;
      string sym = OrderGetString(ORDER_SYMBOL);
      if(g_trade.OrderDelete(t))
         PrintFormat("Liquidazione: pendente #%I64u %s cancellato (%s)", t, sym, why);
   }
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(!g_trade.PositionClose(t))
         PrintFormat("Liquidazione: chiusura #%I64u fallita %u %s", t, g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription());
   }
}

int OrderDirOf(ENUM_ORDER_TYPE t)
{
   if(t == ORDER_TYPE_BUY || t == ORDER_TYPE_BUY_LIMIT || t == ORDER_TYPE_BUY_STOP || t == ORDER_TYPE_BUY_STOP_LIMIT)
      return 1;
   if(t == ORDER_TYPE_SELL || t == ORDER_TYPE_SELL_LIMIT || t == ORDER_TYPE_SELL_STOP || t == ORDER_TYPE_SELL_STOP_LIMIT)
      return -1;
   return 0;
}

bool IsMarketType(ENUM_ORDER_TYPE t)
{
   return t == ORDER_TYPE_BUY || t == ORDER_TYPE_SELL;
}

// Ordine selezionato: richiesta di mercato in corso che chiude o riduce una posizione esistente.
// I pendenti (anche parzialmente eseguiti) restano esposizione e quota impegnata.
bool IsCloseRequest(ENUM_ORDER_TYPE t)
{
   if(!IsMarketType(t))
      return false;
   return OrderGetInteger(ORDER_POSITION_ID) != 0 || OrderGetInteger(ORDER_POSITION_BY_ID) != 0;
}

//+------------------------------------------------------------------+
//| Conto, fuso orario e giorno FTMO                                 |
//+------------------------------------------------------------------+
double NowSec()
{
   return MQLInfoInteger(MQL_TESTER) ? (double)TimeCurrent() : (double)TimeLocal();
}

string SafeName(string s)
{
   string out = "";
   int n = StringLen(s);
   for(int i = 0; i < n; i++)
   {
      ushort c = StringGetCharacter(s, i);
      bool ok = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '-' || c == '_' || c == '.';
      out += ok ? ShortToString(c) : "_";
   }
   return out;
}

uint HashStr(string s)
{
   uint h = (uint)2166136261;
   int n = StringLen(s);
   for(int i = 0; i < n; i++)
   {
      h ^= (uint)StringGetCharacter(s, i);
      h *= 16777619;
   }
   return h;
}

string PhaseText()
{
   if(InpPhase == GSF_PHASE_FUNDED_STANDARD) return "finanziato Standard";
   if(InpPhase == GSF_PHASE_FUNDED_SWING)    return "finanziato Swing";
   return "valutazione";
}

string CommissionText()
{
   if(InpCommissionMode == GSF_COMM_ZERO)          return "commissione zero (tariffa nota)";
   if(InpCommissionMode == GSF_COMM_FIXED_PER_LOT) return StringFormat("commissione fissa %.2f/lotto/lato", InpCommissionPerLotSide);
   if(InpCommissionMode == GSF_COMM_PCT_NOTIONAL)  return StringFormat("commissione %.4f%% del controvalore/lato", InpCommissionPctSide);
   return StringFormat("commissione SCONOSCIUTA: %s %.2f/lotto/lato", InpUnknownCostAction == GSF_UNKNOWN_BLOCK ? "ingressi sospesi, riserva" : "riserva prudente",
                       UnknownReserve());
}

double UnknownReserve()
{
   return MathMax(InpUnknownCommissionReserve, g_observedComm);
}

bool EnsureIdentity()
{
   if(g_idOk)
      return true;
   long login = AccountInfoInteger(ACCOUNT_LOGIN);
   string srv = AccountInfoString(ACCOUNT_SERVER);
   bool tester = (MQLInfoInteger(MQL_TESTER) != 0);
   if(tester)
   {
      // Nel tester login e server possono mancare: lo stato resta in memoria.
      if(login < 0)
         login = 0;
      if(srv == "")
         srv = "tester";
   }
   else if(login <= 0 || srv == "")
   {
      g_identityWhy = "conto non ancora disponibile (login/server)";
      return false;
   }
   g_idOk       = true;
   g_login      = login;
   g_serverName = srv;
   g_srvHash    = HashStr(srv);
   g_lockName   = "GSF_LOCK_" + IntegerToString(login);
   g_resPrefix  = "GSF_RES_" + IntegerToString(login) + "_";
   g_acctFile   = "GSF_state_" + IntegerToString(login) + "_" + SafeName(srv) + ".txt";
   g_instFile   = "GSF_inst_" + IntegerToString(login) + "_" + SafeName(srv) + "_" + SafeName(_Symbol) + "_" +
                  IntegerToString((long)InpMagic) + ".txt";
   string ccy = AccountInfoString(ACCOUNT_CURRENCY);
   g_currencyWhy = (ccy != InpAccountCurrency) ?
                   "valuta del conto " + ccy + " diversa da " + InpAccountCurrency + " (C e soglie sono in " + InpAccountCurrency + ")" : "";
   if(g_currencyWhy != "")
      Print("INGRESSI SOSPESI: ", g_currencyWhy);
   GsfUnreserve(g_resPrefix, g_token);    // eventuale prenotazione rimasta da un'esecuzione precedente
   ObserveCommission();
   LoadStates();
   SetupRestartReconcile();
   g_identityWhy = "";
   PrintFormat("Conto %s su %s: stato in Common\\Files\\%s", MaskedLogin(), g_serverName, g_acctFile);
   return true;
}

string MaskedLogin()
{
   string s = IntegerToString(g_login);
   return StringLen(s) > 4 ? "..." + StringSubstr(s, StringLen(s) - 4) : s;
}

// Verifica del fuso: nel live confronta l'offset misurato con il modello.
void TzCheck(bool force)
{
   if(!force && NowSec() - g_lastTzCheck < 60)
      return;
   g_lastTzCheck = NowSec();
   bool was = g_tzOk;
   string wasWhy = g_tzWhy;
   if(MQLInfoInteger(MQL_TESTER))
   {
      // Nel tester TimeGMT() coincide con l'ora server: vale solo il modello storico.
      g_tzOk  = (InpServerTz != GSF_TZ_MEASURED_LIVE);
      g_tzWhy = g_tzOk ? "" : "nel tester serve un modello del fuso server (non il fuso misurato)";
   }
   else if(!TerminalInfoInteger(TERMINAL_CONNECTED))
   {
      g_tzOk  = false;
      g_tzWhy = "terminale non connesso: ora server non aggiornata";
   }
   else
   {
      datetime srv = TimeTradeServer(), gmt = TimeGMT();
      long meas = (long)MathRound((double)(srv - gmt) / 900.0) * 900;
      g_measuredOffset = meas;
      g_measuredOk = true;
      if(InpServerTz == GSF_TZ_MEASURED_LIVE)
      {
         g_tzOk = true;
         g_tzWhy = "";
      }
      else
      {
         bool ok = true;
         int model = GsfServerOffsetAtUtc((int)InpServerTz, InpServerFixedOffsetH * 3600, gmt, ok);
         if(!ok)
         {
            g_tzOk = false;
            g_tzWhy = "anno fuori dalle regole di ora legale supportate";
         }
         else if(MathAbs((double)(meas - model)) > InpTzToleranceMin * 60)
         {
            g_tzOk = false;
            g_tzWhy = StringFormat("fuso server misurato GMT%+.2f diverso dal modello GMT%+.2f: controlla InpServerTz e l'orologio del VPS",
                                   (double)meas / 3600.0, (double)model / 3600.0);
         }
         else
         {
            g_tzOk = true;
            g_tzWhy = "";
         }
      }
   }
   if(g_tzOk != was || g_tzWhy != wasWhy)
      Print(g_tzOk ? "Fuso orario verificato: ingressi consentiti dal punto di vista dell'ora" : "INGRESSI SOSPESI: " + g_tzWhy);
}

bool ServerToUtc(datetime srv, datetime &utc)
{
   if(InpServerTz == GSF_TZ_MEASURED_LIVE)
   {
      if(MQLInfoInteger(MQL_TESTER) || !g_measuredOk)
         return false;
      utc = (datetime)((long)srv - g_measuredOffset);
      return true;
   }
   bool ok = true;
   utc = GsfServerToUtc((int)InpServerTz, InpServerFixedOffsetH * 3600, srv, ok);
   return ok;
}

bool UtcToServer(datetime utc, datetime &srv)
{
   if(InpServerTz == GSF_TZ_MEASURED_LIVE)
   {
      if(MQLInfoInteger(MQL_TESTER) || !g_measuredOk)
         return false;
      srv = (datetime)((long)utc + g_measuredOffset);
      return true;
   }
   bool ok = true;
   srv = GsfUtcToServer((int)InpServerTz, InpServerFixedOffsetH * 3600, utc, ok);
   return ok;
}

// Saldo dell'intero conto alle 00:00 di Praga, ricostruito da saldo e movimenti effettivi.
bool RebuildDayStartBalance(datetime dayStartSrv, double &B, string &info)
{
   if(!HistorySelect(dayStartSrv, TimeTradeServer() + 86400))
   {
      info = "storico operazioni non disponibile (HistorySelect)";
      return false;
   }
   double moves = 0;
   int    n = HistoryDealsTotal();
   int    counted = 0;
   double firstDeposit = 0;
   datetime firstDepositTime = 0;
   for(int i = 0; i < n; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0)
         continue;
      datetime t = (datetime)HistoryDealGetInteger(d, DEAL_TIME);
      if(t < dayStartSrv)
         continue;
      long type = HistoryDealGetInteger(d, DEAL_TYPE);
      if(type == DEAL_TYPE_CREDIT)
         continue;                      // il credito non entra nel saldo
      double mv = HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP) +
                  HistoryDealGetDouble(d, DEAL_COMMISSION) + HistoryDealGetDouble(d, DEAL_FEE);
      moves += mv;
      counted++;
      if(type == DEAL_TYPE_BALANCE && mv > 0 && (firstDepositTime == 0 || t < firstDepositTime))
      {
         firstDeposit = mv;
         firstDepositTime = t;
      }
   }
   bool before = false;
   if(HistorySelect(0, dayStartSrv - 1))
      before = HistoryDealsTotal() > 0;
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   B = GsfDayStartBalance(balance, moves, before, firstDeposit);
   info = StringFormat("saldo attuale %.2f - %d movimenti dalla mezzanotte (%.2f)%s", balance, counted, moves,
                       (!before && firstDeposit > 0) ? StringFormat(" | conto senza storico precedente: primo deposito %.2f", firstDeposit) : "");
   if(B <= 0)
   {
      info = "saldo di mezzanotte ricostruito non valido: " + info;
      return false;
   }
   return true;
}

void RefreshFtmoDay(bool force)
{
   if(!g_idOk)
      return;
   datetime srvNow = TimeTradeServer();
   datetime utc;
   if(!ServerToUtc(srvNow, utc))
   {
      if(!g_utcFail)
         Print("Giorno FTMO non determinabile: ora UTC non disponibile (", g_tzWhy, ")");
      g_utcFail = true;
      g_dayWhy = "ora UTC non determinabile";
      return;    // si conserva l'ultimo B noto per i controlli di equity; gli ingressi restano sospesi
   }
   if(g_utcFail)
   {
      g_utcFail = false;
      force = true;     // ora di nuovo affidabile: si ricostruisce e si riconcilia B
   }
   bool ok = true;
   long day = GsfPragueDayId(utc, ok);
   if(!ok)
   {
      g_dayReady = false;
      g_dayWhy = "anno fuori dalle regole di ora legale di Praga supportate";
      return;
   }
   bool newDay = (day != g_dayId);
   bool recheck = (NowSec() - g_lastBRecheck >= 300);
   if(!newDay && !force && !recheck && g_dayReady)
      return;
   g_lastBRecheck = NowSec();

   datetime startUtc = GsfPragueDayStartUtc(day, ok);
   datetime startSrv;
   if(!UtcToServer(startUtc, startSrv))
   {
      g_dayReady = false;
      g_dayWhy = "conversione della mezzanotte di Praga in ora server non possibile";
      Print("INGRESSI SOSPESI: ", g_dayWhy);
      return;
   }
   double rebuilt;
   string info;
   if(!RebuildDayStartBalance(startSrv, rebuilt, info))
   {
      g_dayReady = false;
      g_dayWhy = info;
      Print("INGRESSI SOSPESI: ", info);
      return;
   }

   bool hasSaved = false;
   double saved = 0;
   if(newDay)
   {
      hasSaved = (g_savedDayId == day && g_savedB > 0);
      saved = g_savedB;
   }
   else
   {
      hasSaved = g_dayReady;
      saved = g_B;
   }
   int status = 0;
   double B = GsfReconcileB(hasSaved, saved, rebuilt, 0.01, status);
   if(status == 2)
      PrintFormat("RICONCILIAZIONE B: salvato %.2f, ricostruito %.2f (%s) - uso il maggiore %.2f (più prudente)",
                  saved, rebuilt, info, B);

   bool changed = newDay || !g_dayReady || MathAbs(B - g_B) > 0.005;
   g_dayId = day;
   g_dayStartSrv = startSrv;
   g_B = B;
   g_dayReady = true;
   g_dayWhy = "";
   g_savedDayId = day;
   g_savedB = B;
   if(changed)
   {
      PrintFormat("Giorno FTMO %s (Praga) dalle %s server: B=%.2f [%s] | pavimento ufficiale giornaliero %.2f, totale %.2f | operativo giornaliero %.2f, totale %.2f",
                  TimeToString((datetime)(day * GSF_DAY_SEC), TIME_DATE), TimeToString(startSrv, TIME_DATE | TIME_MINUTES), B,
                  status == 0 ? info : (status == 1 ? "ricostruito = salvato" : "riconciliato"),
                  GsfOfficialDailyFloor(B, g_C), GsfOfficialTotalFloor(g_C), GsfOpDailyFloor(B, g_C, g_p), GsfOpTotalFloor(g_C, g_q));
      SaveAccountState();
   }
}

bool DailyBlocked()
{
   return g_dayReady && g_dailyBlockDay == g_dayId;
}

// Controllo dell'equity dell'intero conto contro i pavimenti operativi (tick, timer, transazioni).
void GuardCheck(string source)
{
   if(!g_idOk)
      return;
   double E = AccountInfoDouble(ACCOUNT_EQUITY);
   if(E <= 0)
      return;
   double Ft = GsfOpTotalFloor(g_C, g_q);
   if(!g_totalBlock && E <= Ft)
   {
      TriggerBlock(true, E, Ft, source);
      return;
   }
   if(g_dayReady && !g_totalBlock && !DailyBlocked())
   {
      double Fd = GsfOpDailyFloor(g_B, g_C, g_p);
      if(E <= Fd)
      {
         TriggerBlock(false, E, Fd, source);
         return;
      }
   }
   if(g_totalBlock || DailyBlocked())
      BlockExits(false);
}

void TriggerBlock(bool total, double E, double level, string source)
{
   // 1) prima si bloccano gli ingressi, in memoria e nello stato salvato...
   string msg;
   if(total)
   {
      g_totalBlock = true;
      g_totalBlockWhy = StringFormat("equity %.2f <= pavimento operativo totale %.2f (C x (1 - q)) il %s server", E, level,
                                     TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES));
      msg = "BLOCCO COMPLESSIVO (persistente per il conto): " + g_totalBlockWhy;
   }
   else
   {
      g_dailyBlockDay = g_dayId;
      msg = StringFormat("BLOCCO GIORNALIERO fino alla mezzanotte di Praga: equity %.2f <= pavimento operativo %.2f (B %.2f - p x C) [%s]",
                         E, level, g_B, source);
   }
   SaveAccountState();
   Notify(msg);
   // 2) ...poi partono le uscite.
   BlockExits(true);
}

void BlockExits(bool force)
{
   if(!force && NowSec() - g_lastBlockExit < 1.0)
      return;
   bool need = (InpCloseOwnOnBlock && (CountPositions() > 0 || CountOwnPending() > 0)) ||
               (InpLiquidateAccountOnBlock && (PositionsTotal() > 0 || OrdersTotal() > 0));
   if(!need)
      return;
   g_lastBlockExit = NowSec();
   if(!CanTradeNow())
   {
      static double warned = -100000;
      if(NowSec() - warned > 60)
      {
         warned = NowSec();
         Print("Uscite del blocco rinviate: finestra news FTMO ufficiale in corso (", g_ftmoInfo, ")");
      }
      return;
   }
   if(InpCloseOwnOnBlock)
   {
      DeleteOwnOrders("blocco FTMO");
      CloseOwnPositions("blocco FTMO");
   }
   if(InpLiquidateAccountOnBlock)
      LiquidateAccount("blocco FTMO");
}

int CountOwnPending()
{
   int n = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && (ulong)OrderGetInteger(ORDER_MAGIC) == InpMagic &&
         !IsMarketType((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE)))
         n++;
   }
   return n;
}

// Ragioni FTMO e di affidabilità dei dati che sospendono i nuovi ingressi.
string FtmoEntryBlock()
{
   if(g_identityWhy != "")   return "Sospeso: " + g_identityWhy;
   if(g_totalBlock)          return "BLOCCO COMPLESSIVO attivo: " + g_totalBlockWhy;
   if(DailyBlocked())        return "Blocco giornaliero FTMO fino alla mezzanotte di Praga";
   if(!g_tzOk)               return "Sospeso: fuso non affidabile (" + g_tzWhy + ")";
   if(!g_dayReady || g_dayWhy != "") return "Sospeso: saldo di mezzanotte non disponibile (" + g_dayWhy + ")";
   if(g_currencyWhy != "")   return "Sospeso: " + g_currencyWhy;
   if(!MQLInfoInteger(MQL_TESTER) && !TerminalInfoInteger(TERMINAL_CONNECTED))
                             return "Sospeso: terminale non connesso";
   if(InpPhase == GSF_PHASE_FUNDED_STANDARD)
   {
      if(g_ftmoAction != 0)  return "News FTMO: " + g_ftmoInfo;
      if(g_ftmoGap && InpFtmoNewsGapBlocks)
                             return "Sospeso: calendario news FTMO senza copertura (" + g_ftmoGapInfo + ")";
   }
   if(g_req.active)          return "Richiesta precedente in riconciliazione";
   return "";
}

// false dentro la finestra news FTMO ufficiale (finanziato Standard): nessuna esecuzione.
bool CanTradeNow()
{
   return !(InpPhase == GSF_PHASE_FUNDED_STANDARD && g_ftmoAction == 3);
}

//+------------------------------------------------------------------+
//| Esposizione dell'intero conto e budget                           |
//+------------------------------------------------------------------+
double NotionalPerLot(string sym, double price)
{
   double tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0 || ts <= 0 || price <= 0)
      return 0;
   return price / ts * tv;
}

// Perdita in valuta del conto per vol lotti tra due prezzi (>= 0), false se non calcolabile.
bool LossBetween(string sym, int dir, double vol, double from, double to, double &loss)
{
   double pr = 0;
   loss = 0;
   if(vol <= 0 || from <= 0 || to <= 0)
      return false;
   if(!OrderCalcProfit(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, sym, vol, from, to, pr))
   {
      SymbolSelect(sym, true);
      if(!OrderCalcProfit(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, sym, vol, from, to, pr))
         return false;
   }
   loss = MathMax(0.0, -pr);
   return true;
}

// Spese future di una posizione già aperta: solo lato di chiusura (l'apertura è già nel saldo).
double FuturePositionCosts(string sym, int dir, double vol, double sl, long posId)
{
   double openComm = 0;
   if(HistorySelectByPosition(posId))
   {
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0 || HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_IN)
            continue;
         openComm += MathAbs(HistoryDealGetDouble(d, DEAL_COMMISSION)) + MathAbs(HistoryDealGetDouble(d, DEAL_FEE));
      }
   }
   double closeComm = openComm;         // stessa tariffa sul lato di chiusura
   double extra = 0;
   if(sym == _Symbol)
   {
      bool known = true;
      double cfg = GsfCommissionSide((int)InpCommissionMode, InpCommissionPerLotSide, InpCommissionPctSide,
                                     NotionalPerLot(sym, sl), UnknownReserve(), known) * vol;
      closeComm = MathMax(closeComm, cfg);
      double slip = 0;
      if(InpSlippagePts > 0)
         LossBetween(sym, dir, vol, sl, dir > 0 ? sl - InpSlippagePts * _Point : sl + InpSlippagePts * _Point, slip);
      extra = InpExtraFeePerLotSide * vol + slip;
   }
   return closeComm + extra;
}

// Spese di un ordine non ancora eseguito: entrambi i lati (non ancora nell'equity).
double PendingCosts(string sym, int dir, double vol, double entry, double sl)
{
   if(sym != _Symbol)
      return 0;
   bool k1 = true, k2 = true;
   double c = (GsfCommissionSide((int)InpCommissionMode, InpCommissionPerLotSide, InpCommissionPctSide, NotionalPerLot(sym, entry), UnknownReserve(), k1) +
               GsfCommissionSide((int)InpCommissionMode, InpCommissionPerLotSide, InpCommissionPctSide, NotionalPerLot(sym, sl), UnknownReserve(), k2)) * vol;
   double slip = 0;
   if(InpSlippagePts > 0)
      LossBetween(sym, dir, vol, sl, dir > 0 ? sl - InpSlippagePts * _Point : sl + InpSlippagePts * _Point, slip);
   return c + 2.0 * InpExtraFeePerLotSide * vol + slip;
}

// Rischio di tutte le posizioni e degli ordini del conto (tutti i simboli e magic).
void ExposureScan(GsfSnap &s)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      string sym = PositionGetString(POSITION_SYMBOL);
      int    dir = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
      double vol = PositionGetDouble(POSITION_VOLUME);
      double sl  = PositionGetDouble(POSITION_SL);
      long   pid = PositionGetInteger(POSITION_IDENTIFIER);
      bool   own = (sym == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic);
      if(!own)
      {
         s.othPos++;
         s.othVol += vol;
         s.othPL  += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      }
      if(sl <= 0)
      {
         s.noSL++;
         continue;
      }
      MqlTick t;
      if(!SymbolInfoTick(sym, t))
      {
         SymbolSelect(sym, true);
         if(!SymbolInfoTick(sym, t))
         {
            s.unknown++;
            continue;
         }
      }
      double px = dir > 0 ? t.bid : t.ask;   // quotazione eseguibile di chiusura (spread già nell'equity)
      double loss = 0;
      if(!LossBetween(sym, dir, vol, px, sl, loss))
      {
         s.unknown++;
         continue;
      }
      double risk = loss + FuturePositionCosts(sym, dir, vol, sl, pid);
      if(own)
         s.rOwn += risk;
      else
      {
         s.rOthers += risk;
         s.othRisk += risk;
      }
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0)
         continue;
      ENUM_ORDER_TYPE ot = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(IsCloseRequest(ot))
         continue;                              // richiesta di mercato che chiude una posizione esistente
      int dir = OrderDirOf(ot);
      if(dir == 0)
         continue;
      string sym = OrderGetString(ORDER_SYMBOL);
      bool   own = (sym == _Symbol && (ulong)OrderGetInteger(ORDER_MAGIC) == InpMagic);
      if(!own)
         s.othOrd++;
      double vol = OrderGetDouble(ORDER_VOLUME_CURRENT);
      double sl  = OrderGetDouble(ORDER_SL);
      if(sl <= 0)
      {
         s.noSL++;
         continue;
      }
      double entry = OrderGetDouble(ORDER_PRICE_OPEN);
      if(ot == ORDER_TYPE_BUY_STOP_LIMIT || ot == ORDER_TYPE_SELL_STOP_LIMIT)
         entry = OrderGetDouble(ORDER_PRICE_STOPLIMIT);
      if(IsMarketType(ot) || entry <= 0)
      {
         MqlTick t;
         if(!SymbolInfoTick(sym, t))
         {
            s.unknown++;
            continue;
         }
         entry = dir > 0 ? t.ask : t.bid;       // richiesta di mercato in corso
      }
      double loss = 0;
      if(!LossBetween(sym, dir, vol, entry, sl, loss))
      {
         s.unknown++;
         continue;
      }
      double risk = loss + PendingCosts(sym, dir, vol, entry, sl);
      s.rPend += risk;
      if(!own)
         s.othRisk += risk;
   }
}

// Quote usate nel giorno FTMO: ingressi eseguiti e ordini impegnati, un'unica volta per ordine.
int CountUsedSlots()
{
   ulong ids[];
   ArrayResize(ids, 0);
   if(HistorySelect(g_dayStartSrv, TimeTradeServer() + 86400))
   {
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0)
            continue;
         if((datetime)HistoryDealGetInteger(d, DEAL_TIME) < g_dayStartSrv)
            continue;
         long type = HistoryDealGetInteger(d, DEAL_TYPE);
         if(type != DEAL_TYPE_BUY && type != DEAL_TYPE_SELL)
            continue;
         long e = HistoryDealGetInteger(d, DEAL_ENTRY);
         if(e != DEAL_ENTRY_IN && e != DEAL_ENTRY_INOUT)
            continue;
         ulong ord = (ulong)HistoryDealGetInteger(d, DEAL_ORDER);
         GsfAddUnique(ids, ord > 0 ? ord : d);
      }
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0)
         continue;
      ENUM_ORDER_TYPE ot = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(OrderDirOf(ot) == 0 || IsCloseRequest(ot))
         continue;
      GsfAddUnique(ids, tk);   // un pendente parzialmente eseguito ha lo stesso numero dei suoi deal
   }
   return ArraySize(ids);
}

// Fotografia del conto: E, B, pavimenti, R (posizioni, ordini, richieste prenotate), quote.
bool TakeSnapshot(GsfSnap &s, bool includeOwnReservation)
{
   ZeroMemory(s);
   s.C   = g_C;
   s.E   = AccountInfoDouble(ACCOUNT_EQUITY);
   s.bal = AccountInfoDouble(ACCOUNT_BALANCE);
   if(!g_dayReady)
   {
      s.why = "saldo di mezzanotte (B) non disponibile: " + g_dayWhy;
      return false;
   }
   s.B    = g_B;
   s.offD = GsfOfficialDailyFloor(s.B, g_C);
   s.offT = GsfOfficialTotalFloor(g_C);
   s.Fd   = GsfOpDailyFloor(s.B, g_C, g_p);
   s.Ft   = GsfOpTotalFloor(g_C, g_q);
   s.F    = GsfOpFloor(s.B, g_C, g_p, g_q);
   ExposureScan(s);
   int cnt = 0;
   double res = GsfReservations(g_resPrefix, NowSec(), GSF_RES_STALE_SEC, cnt);
   double own = GsfReservationOf(g_resPrefix, g_token);
   if(!includeOwnReservation && own > 0)
   {
      res -= own;
      cnt--;
   }
   s.rRes     = MathMax(0.0, res);
   s.resCount = cnt > 0 ? cnt : 0;
   s.used     = CountUsedSlots() + s.resCount;
   s.nLeft    = GsfSlotsLeft(InpDailySlots, s.used);
   s.R        = s.rOwn + s.rOthers + s.rPend + s.rRes;
   s.H        = GsfHeadroom(s.E, s.F, s.R);
   if(s.noSL > 0)
      s.why = StringFormat("%d posizioni/ordini del conto senza SL: rischio non limitato", s.noSL);
   else if(s.unknown > 0)
      s.why = StringFormat("%d posizioni/ordini con rischio non determinabile (quotazione o OrderCalcProfit)", s.unknown);
   return true;
}

// Costo totale stimato per 1 lotto: perdita allo SL + slippage + commissioni + fee + swap.
bool EntryCostPerLot(int dir, double entry, double sl, GsfCost &c)
{
   ZeroMemory(c);
   double loss = 0;
   if(!LossBetween(_Symbol, dir, 1.0, entry, sl, loss) || loss <= 0)
   {
      c.note = "perdita allo SL non calcolabile con OrderCalcProfit";
      return false;
   }
   c.lossSL = loss;
   double slAdj = dir > 0 ? sl - InpSlippagePts * _Point : sl + InpSlippagePts * _Point;
   double slipSL = 0, slipIn = 0;
   if(InpSlippagePts > 0 && !LossBetween(_Symbol, dir, 1.0, sl, slAdj, slipSL))
   {
      c.note = "slippage allo SL non calcolabile";
      return false;
   }
   if(InpEntrySlippagePts > 0)
   {
      double worse = dir > 0 ? entry + InpEntrySlippagePts * _Point : entry - InpEntrySlippagePts * _Point;
      if(!LossBetween(_Symbol, dir, 1.0, worse, entry, slipIn))
      {
         c.note = "slippage di ingresso non calcolabile";
         return false;
      }
   }
   c.slipSL    = slipSL;
   c.slipEntry = slipIn;
   bool k1 = true, k2 = true;
   c.commOpen  = GsfCommissionSide((int)InpCommissionMode, InpCommissionPerLotSide, InpCommissionPctSide,
                                   NotionalPerLot(_Symbol, entry), UnknownReserve(), k1);
   c.commClose = GsfCommissionSide((int)InpCommissionMode, InpCommissionPerLotSide, InpCommissionPctSide,
                                   NotionalPerLot(_Symbol, slAdj), UnknownReserve(), k2);
   c.commKnown = k1 && k2;
   if((InpCommissionMode == GSF_COMM_PCT_NOTIONAL) && NotionalPerLot(_Symbol, entry) <= 0)
   {
      c.note = "controvalore per lotto non calcolabile per la commissione percentuale";
      return false;
   }
   if(!c.commKnown && InpUnknownCostAction == GSF_UNKNOWN_BLOCK)
   {
      c.note = "tariffa commissioni sconosciuta: imposta zero, fissa o percentuale";
      return false;
   }
   c.fee = 2.0 * InpExtraFeePerLotSide;
   c.swapApplies = SwapApplies();
   double swapCost = 0;
   if(c.swapApplies && InpSwapIfApplicable && !SwapCostPerLot(dir, swapCost))
   {
      c.note = "swap previsto non determinabile (modalità di swap non gestita)";
      return false;
   }
   c.swap = swapCost;
   c.total = GsfTotalCostPerLot(c.lossSL, c.slipSL, c.slipEntry, c.commOpen, c.commClose, c.fee, c.swap);
   return c.total > 0;
}

// Lo swap si applica solo se la posizione può restare aperta oltre il rollover del server.
bool SwapApplies()
{
   datetime now = TimeCurrent();
   datetime nextMidnight = now - now % 86400 + 86400;
   return ExitDeadline() >= nextMidnight;
}

bool SwapCostPerLot(int dir, double &cost)
{
   cost = 0;
   ENUM_SYMBOL_SWAP_MODE mode = (ENUM_SYMBOL_SWAP_MODE)SymbolInfoInteger(_Symbol, SYMBOL_SWAP_MODE);
   double sw = dir > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_SWAP_LONG) : SymbolInfoDouble(_Symbol, SYMBOL_SWAP_SHORT);
   MqlDateTime d;
   TimeToStruct(TimeCurrent(), d);
   int nights = (d.day_of_week == (int)SymbolInfoInteger(_Symbol, SYMBOL_SWAP_ROLLOVER3DAYS)) ? 3 : 1;
   double perNight = 0;
   if(mode == SYMBOL_SWAP_MODE_DISABLED)
      return true;
   if(mode == SYMBOL_SWAP_MODE_POINTS)
   {
      double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      if(tv <= 0 || ts <= 0)
         return false;
      perNight = sw * _Point / ts * tv;
   }
   else if(mode == SYMBOL_SWAP_MODE_CURRENCY_DEPOSIT)
      perNight = sw;
   else
      return false;
   cost = MathMax(0.0, -perNight * nights);
   return true;
}

// Commissione per lotto e lato osservata negli ingressi recenti su questo simbolo.
void ObserveCommission()
{
   g_observedComm = 0;
   datetime now = TimeTradeServer();
   if(!HistorySelect(now - 60 * 86400, now + 86400))
      return;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0 || HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol || HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_IN)
         continue;
      double v = HistoryDealGetDouble(d, DEAL_VOLUME);
      if(v <= 0)
         continue;
      double c = (MathAbs(HistoryDealGetDouble(d, DEAL_COMMISSION)) + MathAbs(HistoryDealGetDouble(d, DEAL_FEE))) / v;
      g_observedComm = MathMax(g_observedComm, c);
   }
   if(g_observedComm > 0)
      PrintFormat("Commissione osservata negli ingressi su %s degli ultimi 60 giorni: %.2f per lotto e lato%s", _Symbol, g_observedComm,
                  InpCommissionMode == GSF_COMM_UNKNOWN ? " (usata se maggiore della riserva)" : " (solo informativa)");
}

double DirectionalVolume(int dir)
{
   double v = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionGetTicket(i) == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) == (dir > 0))
         v += PositionGetDouble(POSITION_VOLUME);
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol)
         continue;
      if(OrderDirOf((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE)) == dir)
         v += OrderGetDouble(ORDER_VOLUME_CURRENT);
   }
   return v;
}

//+------------------------------------------------------------------+
//| Ingresso: lock, prenotazione, doppio controllo, invio            |
//+------------------------------------------------------------------+
string BuildComment(long sigKey, int attempt)
{
   return "GSF " + IntegerToString(sigKey) + "-" + IntegerToString(attempt);
}

// Motivo di un ingresso mancato nel Journal: lo stesso motivo al massimo una volta all'ora.
void SkipLog(string side, string why)
{
   static string last = "";
   static double lastAt = -100000;
   string key = side + "|" + why;
   if(key == last && NowSec() - lastAt < 3600)
      return;
   last = key;
   lastAt = NowSec();
   Print(side == "" ? "Nessun ingresso: " : "Ingresso " + side + " saltato: ", why);
}

bool LockTry()
{
   if(MQLInfoInteger(MQL_TESTER))
      return true;
   return GsfLockTry(g_lockName, g_token, NowSec(), GSF_LOCK_STALE_SEC);
}

void LockRelease()
{
   if(!MQLInfoInteger(MQL_TESTER))
      GsfLockRelease(g_lockName, g_token);
}

void StartEntry(int dir, double atr, long sigKey, int attempt)
{
   string side = dir > 0 ? "BUY" : "SELL";
   if(GsfSignalHandled(g_sigKey, g_sigState, sigKey, attempt))
   {
      SkipLog(side, "segnale della barra " + TimeToString((datetime)sigKey, TIME_DATE | TIME_MINUTES) + " già gestito (anche dopo un riavvio)");
      return;
   }
   if(g_req.active)
   {
      SkipLog(side, "richiesta precedente in riconciliazione");
      return;
   }
   if(!LockTry())
   {
      // Un'altra istanza sta calcolando o inviando: si riprova per 30 secondi sulla stessa barra.
      g_queue.active  = true;
      g_queue.dir     = dir;
      g_queue.atr     = atr;
      g_queue.sigKey  = sigKey;
      g_queue.attempt = attempt;
      g_queue.bar     = iTime(_Symbol, InpTF, 0);
      g_queue.until   = NowSec() + 30;
      SkipLog(side, "lock condiviso occupato da un'altra istanza - nuovo tentativo a breve");
      return;
   }
   EntryUnderLock(dir, atr, sigKey, attempt);
   LockRelease();
}

void QueueStep()
{
   if(!g_queue.active)
      return;
   if(iTime(_Symbol, InpTF, 0) != g_queue.bar || NowSec() > g_queue.until)
   {
      g_queue.active = false;
      Print("Tentativo di ingresso in coda scaduto (barra cambiata o 30 s trascorsi)");
      return;
   }
   if(g_req.active)
      return;
   string block = FtmoEntryBlock();
   if(block != "" || !SpreadOK() || TimeCurrent() >= ExitDeadline())
      return;
   GsfQueued q = g_queue;
   g_queue.active = false;
   StartEntry(q.dir, q.atr, q.sigKey, q.attempt);
}

bool EntryUnderLock(int dir, double atr, long sigKey, int attempt)
{
   string side = dir > 0 ? "BUY" : "SELL";
   string why = FtmoEntryBlock();
   if(why != "")
   {
      SkipLog(side, why);
      return false;
   }
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk) || tk.ask <= 0 || tk.bid <= 0)
   {
      SkipLog(side, "nessuna quotazione valida");
      return false;
   }
   double entry   = dir > 0 ? tk.ask : tk.bid;      // BUY all'Ask, SELL al Bid
   double minDist = MinStopDistance();
   double slDist  = MathMax(atr * InpSL_ATR, minDist);
   double tpDist  = MathMax(atr * InpTP_ATR, minDist);
   double sl      = NormPrice(dir > 0 ? entry - slDist : entry + slDist);
   double tp      = InpTP_ATR > 0 ? NormPrice(dir > 0 ? entry + tpDist : entry - tpDist) : 0.0;
   // Stop level e tick size: dopo l'arrotondamento al tick lo SL resta oltre la distanza minima.
   double tick    = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0)
      tick = _Point;
   double lvl     = (double)MathMax(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL), SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL)) * _Point;
   if(MathAbs(entry - sl) < lvl + tick * 0.5)
      sl = NormPrice(dir > 0 ? sl - tick : sl + tick);

   GsfSnap s;
   if(!TakeSnapshot(s, false))
   {
      SkipLog(side, s.why);
      return false;
   }
   if(s.noSL > 0 || s.unknown > 0)
   {
      SkipLog(side, s.why);
      return false;
   }
   double capP = g_p * g_C / InpDailySlots;
   double capH = s.nLeft > 0 ? s.H / s.nLeft : 0.0;
   double capT = g_T * g_C;
   double budget = GsfBudget(g_C, g_p, InpDailySlots, s.nLeft, s.H, g_T);
   if(s.nLeft <= 0 || budget <= 0)
   {
      SkipLog(side, StringFormat("nessun budget: quote usate %d/%d, H %.2f (E %.2f - F %.2f - R %.2f)", s.used, InpDailySlots, s.H, s.E, s.F, s.R));
      return false;
   }

   GsfCost c;
   if(!EntryCostPerLot(dir, entry, sl, c))
   {
      SkipLog(side, c.note);
      return false;
   }
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lots = GsfLotsFromBudget(budget, c.total, step, minL, maxL);

   PrintFormat("Budget %s: C %.2f | B %.2f | E %.2f | F = max(B - pC %.2f, C(1-q) %.2f) = %.2f | R %.2f (EA %.2f, altri %.2f, ordini %.2f, prenotazioni %.2f) | H %.2f | quote %d/%d, rimaste %d",
               side, g_C, s.B, s.E, s.Fd, s.Ft, s.F, s.R, s.rOwn, s.rOthers, s.rPend, s.rRes, s.H, s.used, InpDailySlots, s.nLeft);
   PrintFormat("Budget %s = min(pC/N %.2f, H/N_rimaste %.2f, TC %.2f) = %.2f | per 1 lotto: SL %.2f + slip SL %.2f + slip ingresso %.2f + comm. apertura %.2f + chiusura %.2f%s + fee %.2f + swap %.2f%s = %.2f | lotti %.2f (passo %.2f, min %.2f)",
               side, capP, capH, capT, budget, c.lossSL, c.slipSL, c.slipEntry, c.commOpen, c.commClose,
               c.commKnown ? "" : " [tariffa sconosciuta: riserva]", c.fee, c.swap, c.swapApplies ? "" : " (non applicabile)", c.total, lots, step, minL);

   if(lots <= 0)
   {
      SkipLog(side, StringFormat("lotto sotto il minimo %.2f (budget %.2f / costo %.2f per lotto)", minL, budget, c.total));
      return false;
   }
   double cap = MaxLotCap(entry);
   if(cap > 0 && lots > cap)
   {
      lots = GsfFloorToStep(cap, step);
      Print("Lotto ridotto dal tetto originale di esposizione a ", DoubleToString(lots, 2));
   }
   double lim = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
   if(lim > 0)
   {
      double cur = DirectionalVolume(dir);
      if(cur + lots > lim)
      {
         lots = GsfFloorToStep(lim - cur, step);
         Print("Lotto ridotto dal limite aggregato del simbolo a ", DoubleToString(lots, 2));
      }
   }
   if(lots < minL - 1e-12)
   {
      SkipLog(side, "lotto sotto il minimo dopo i limiti di volume");
      return false;
   }
   double riskMoney = lots * c.total;
   if(InpMaxRiskPct > 0 && riskMoney > s.E * InpMaxRiskPct / 100.0)
   {
      SkipLog(side, StringFormat("rischio %.2f oltre il tetto originale del %.1f%% dell'equity", riskMoney, InpMaxRiskPct));
      return false;
   }
   ENUM_ORDER_TYPE type = dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double margin = 0;
   if(!OrderCalcMargin(type, _Symbol, lots, entry, margin))
   {
      SkipLog(side, "margine non calcolabile");
      return false;
   }
   if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
   {
      SkipLog(side, StringFormat("margine insufficiente: servono %.2f, liberi %.2f", margin, AccountInfoDouble(ACCOUNT_MARGIN_FREE)));
      return false;
   }

   // Prenotazione del rischio, poi controllo ripetuto con la prenotazione inclusa.
   GsfReserve(g_resPrefix, g_token, riskMoney, NowSec());
   GsfSnap s2, s3;
   ZeroMemory(s2);
   ZeroMemory(s3);
   bool ok2 = TakeSnapshot(s2, false) && TakeSnapshot(s3, true);
   double budget2 = ok2 ? GsfBudget(g_C, g_p, InpDailySlots, s2.nLeft, s2.H, g_T) : 0.0;
   if(!ok2 || s2.noSL > 0 || s2.unknown > 0 || riskMoney > budget2 + 0.01 ||
      s3.used > InpDailySlots || s3.E - s3.F - s3.R < -0.01)
   {
      GsfUnreserve(g_resPrefix, g_token);
      SkipLog(side, StringFormat("il secondo controllo dopo la prenotazione non conferma: rischio %.2f, budget %.2f, quote %d/%d, margine dopo %.2f",
                                 riskMoney, budget2, s3.used, InpDailySlots, s3.E - s3.F - s3.R));
      return false;
   }

   MqlTradeRequest rq;
   MqlTradeCheckResult ck;
   MqlTradeResult rs;
   ZeroMemory(rq);
   ZeroMemory(ck);
   ZeroMemory(rs);
   rq.action       = TRADE_ACTION_DEAL;
   rq.symbol       = _Symbol;
   rq.volume       = lots;
   rq.type         = type;
   rq.price        = entry;
   rq.sl           = sl;
   rq.tp           = tp;
   rq.deviation    = (ulong)InpEntrySlippagePts;
   rq.magic        = InpMagic;
   rq.comment      = BuildComment(sigKey, attempt);
   rq.type_filling = EntryFilling();
   rq.type_time    = ORDER_TIME_GTC;
   if(!OrderCheck(rq, ck))
   {
      GsfUnreserve(g_resPrefix, g_token);
      SkipLog(side, StringFormat("OrderCheck rifiuta: %u %s", ck.retcode, ck.comment));
      return false;
   }

   // Stato "invio in corso" salvato PRIMA dell'invio: dopo un riavvio lo stesso segnale non riparte.
   g_sigKey = sigKey;
   g_sigState = 1;
   g_sigAttempt = attempt;
   g_sigTime = TimeCurrent();
   SaveInstanceState();

   ZeroMemory(g_req);
   g_req.active   = true;
   g_req.sigKey   = sigKey;
   g_req.dir      = dir;
   g_req.attempt  = attempt;
   g_req.comment  = rq.comment;
   g_req.sent     = TimeCurrent();
   g_req.sentSec  = NowSec();
   g_req.reqLots  = lots;
   g_req.reqPrice = entry;
   g_req.budget   = budget;
   g_req.sl       = sl;
   g_req.tp       = tp;
   g_req.atr      = atr;

   ResetLastError();
   bool sentOk = OrderSend(rq, rs);
   g_req.retcode = rs.retcode;
   g_req.order   = rs.order;
   PrintFormat("Invio %s %.2f @ %s SL %s TP %s [%s]: %s retcode %u %s | eseguito %.2f @ %s | ordine #%I64u deal #%I64u",
               side, lots, DoubleToString(entry, _Digits), DoubleToString(sl, _Digits), DoubleToString(tp, _Digits), rq.comment,
               sentOk ? "ok" : "fallito", rs.retcode, rs.comment, rs.volume, DoubleToString(rs.price, _Digits), rs.order, rs.deal);

   uint rc = rs.retcode;
   if(rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL || rc == TRADE_RETCODE_PLACED)
   {
      g_req.phase = 1;          // verifica di prezzo, volume e SL effettivi
      RequestStep();
      return true;
   }
   if(rc == TRADE_RETCODE_REQUOTE || rc == TRADE_RETCODE_PRICE_CHANGED || rc == TRADE_RETCODE_PRICE_OFF)
   {
      // Non eseguito per definizione; si controlla comunque che non esista un fill prima di ritentare.
      ulong found = 0;
      if(FindOwnExecution(g_req.comment, g_req.sent, found))
      {
         g_req.order = found;
         g_req.phase = 1;
         RequestStep();
         return true;
      }
      FinishRequest(false, "requote/prezzo cambiato");
      g_sigState = 0;
      SaveInstanceState();
      if(attempt < 2 && SpreadOK())
      {
         Print("Requote: un solo nuovo tentativo con prezzo, budget e lotti ricalcolati");
         return EntryUnderLock(dir, atr, sigKey, attempt + 1);
      }
      return false;
   }
   if(rc == TRADE_RETCODE_TIMEOUT || rc == TRADE_RETCODE_ERROR || rc == 0)
   {
      g_req.phase = 2;          // esito sconosciuto: riconciliazione prima di qualunque nuovo tentativo
      Print("Esito dell'invio sconosciuto: riconciliazione con posizioni, ordini e storico prima di ritentare");
      return true;
   }
   FinishRequest(false, StringFormat("rifiutato %u %s", rc, rs.comment));
   return false;
}

ENUM_ORDER_TYPE_FILLING EntryFilling()
{
   long fm = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fm & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
      return ORDER_FILLING_FOK;
   if((fm & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
      return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}

// Cerca un'esecuzione di questa richiesta (commento) tra ordini attivi, posizioni e storico.
bool FindOwnExecution(string comment, datetime sent, ulong &order)
{
   order = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t > 0 && (ulong)OrderGetInteger(ORDER_MAGIC) == InpMagic && OrderGetString(ORDER_SYMBOL) == _Symbol &&
         OrderGetString(ORDER_COMMENT) == comment)
      {
         order = t;
         return true;
      }
   }
   if(HistorySelect(sent - 120, TimeTradeServer() + 86400))
   {
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0 || (ulong)HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic || HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol)
            continue;
         if(HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_IN)
            continue;
         if(HistoryDealGetString(d, DEAL_COMMENT) == comment || (datetime)HistoryDealGetInteger(d, DEAL_TIME) >= sent - 5)
         {
            order = (ulong)HistoryDealGetInteger(d, DEAL_ORDER);
            return order > 0;
         }
      }
   }
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t > 0 && IsMine() && (PositionGetString(POSITION_COMMENT) == comment || (datetime)PositionGetInteger(POSITION_TIME) >= sent - 5))
      {
         // posizione senza deal ancora visibile nello storico: si verifica dalla posizione
         if(HistorySelectByPosition(PositionGetInteger(POSITION_IDENTIFIER)))
            for(int k = 0; k < HistoryDealsTotal(); k++)
            {
               ulong d = HistoryDealGetTicket(k);
               if(d > 0 && HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_IN)
               {
                  order = (ulong)HistoryDealGetInteger(d, DEAL_ORDER);
                  return order > 0;
               }
            }
      }
   }
   return false;
}

void FinishRequest(bool executed, string why)
{
   GsfUnreserve(g_resPrefix, g_token);
   g_sigState = executed ? 2 : 3;
   SaveInstanceState();
   g_req.active = false;
   PrintFormat("Richiesta %s chiusa: %s", g_req.comment, why);
}

// Riconciliazione dopo l'invio: fill (anche parziali), SL effettivo, rischio reale, esiti sconosciuti.
void RequestStep()
{
   if(!g_req.active)
      return;
   GsfReserveTouch(g_resPrefix, g_token, NowSec());
   double age = NowSec() - g_req.sentSec;

   if(g_req.phase == 2)
   {
      ulong found = 0;
      if(FindOwnExecution(g_req.comment, g_req.sent, found))
      {
         Print("Riconciliazione: trovata l'esecuzione della richiesta ", g_req.comment, " (ordine #", found, ")");
         g_req.order = found;
         g_req.phase = 1;
      }
      else
      {
         if(age < 60)
            return;
         long key = g_req.sigKey;
         int  dir = g_req.dir, att = g_req.attempt;
         double atr = g_req.atr;
         FinishRequest(false, "nessuna esecuzione trovata dopo 60 s");
         // Un solo nuovo tentativo, sulla stessa barra del segnale, con tutti i controlli ripetuti.
         if(att < 2 && atr > 0 && iTime(_Symbol, InpTF, 1) == (datetime)key)
         {
            g_sigState = 0;
            SaveInstanceState();
            StartEntry(dir, atr, key, att + 1);
         }
         return;
      }
   }

   // phase 1: fill e posizione
   double vol = 0, pxv = 0;
   long posId = 0;
   if(g_req.order > 0 && HistorySelect(g_req.sent - 300, TimeTradeServer() + 86400))
   {
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0 || (ulong)HistoryDealGetInteger(d, DEAL_ORDER) != g_req.order)
            continue;
         if(HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_IN)
            continue;
         double v = HistoryDealGetDouble(d, DEAL_VOLUME);
         vol += v;
         pxv += v * HistoryDealGetDouble(d, DEAL_PRICE);
         posId = HistoryDealGetInteger(d, DEAL_POSITION_ID);
      }
   }
   bool orderAlive = (g_req.order > 0 && OrderSelect(g_req.order));
   if(orderAlive)
   {
      if(age < 5)
         return;
      if(g_trade.OrderDelete(g_req.order))
         PrintFormat("Parte non eseguita dell'ordine #%I64u cancellata (fill parziale)", g_req.order);
      return;
   }
   if(vol <= 0)
   {
      if(age < 10)
         return;
      FinishRequest(false, "nessun volume eseguito per l'ordine");
      return;
   }
   double avg = pxv / vol;
   if(!PositionSelectByTicket((ulong)posId))
   {
      if(age < 10)
         return;
      FinishRequest(true, StringFormat("eseguiti %.2f lotti @ %s, posizione già chiusa", vol, DoubleToString(avg, _Digits)));
      return;
   }
   double psl  = PositionGetDouble(POSITION_SL);
   double ptp  = PositionGetDouble(POSITION_TP);
   double pvol = PositionGetDouble(POSITION_VOLUME);
   if(g_req.dir == 0)
      g_req.dir = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
   if(psl <= 0)
   {
      // Lo SL deve stare sul server: si imposta ora, altrimenti la posizione si chiude.
      double want = g_req.sl > 0 ? g_req.sl : EmergencyStop(g_req.dir, avg);
      if(want <= 0 || !g_trade.PositionModify((ulong)posId, want, g_req.tp))
      {
         Notify(StringFormat("SL non accettato sulla posizione #%I64d (%u %s): chiusura", posId, g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription()));
         ClosePosition((ulong)posId, "SL mancante");
      }
      return;
   }
   GsfCost c;
   double allowed = pvol;
   double actualRisk = 0;
   if(EntryCostPerLot(g_req.dir, avg, psl, c))
   {
      actualRisk = pvol * c.total;
      double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
      allowed = GsfLotsFromBudget(g_req.budget * 1.0001, c.total, step, SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN),
                                  SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX));
      // Budget sconosciuto (riavvio durante l'invio) o tentativi esauriti: nessuna riduzione automatica.
      if(InpTrimExcessAfterFill && g_req.budget > 0 && age < 60 && pvol > allowed + step * 0.5)
      {
         g_trimPosId = (ulong)posId;
         g_trimUntil = NowSec() + 60;
         if(allowed <= 0)
         {
            Notify(StringFormat("Rischio effettivo %.2f oltre il budget %.2f e lotto minimo non compatibile: chiusura #%I64d", actualRisk, g_req.budget, posId));
            ClosePosition((ulong)posId, "rischio effettivo oltre il budget");
         }
         else
         {
            double excess = GsfFloorToStep(pvol - allowed, step);
            if(excess > 0 && g_trade.PositionClosePartial((ulong)posId, excess))
               PrintFormat("Volume ridotto di %.2f: rischio effettivo %.2f oltre il budget %.2f con il prezzo reale", excess, actualRisk, g_req.budget);
         }
         return;    // si ricontrolla al passo successivo
      }
   }
   double slipPts = (g_req.dir > 0 ? avg - g_req.reqPrice : g_req.reqPrice - avg) / _Point;
   string msg = StringFormat("Eseguito %s %.2f/%.2f lotti @ %s (richiesto %s, slippage %.0f pt) | SL %s TP %s | rischio effettivo %.2f su budget %.2f | posizione #%I64d",
                             g_req.dir > 0 ? "BUY" : "SELL", pvol, g_req.reqLots, DoubleToString(avg, _Digits), DoubleToString(g_req.reqPrice, _Digits),
                             slipPts, DoubleToString(psl, _Digits), DoubleToString(ptp, _Digits), actualRisk, g_req.budget, posId);
   Notify(msg);
   FinishRequest(true, "verificata");
}

// Riavvio con posizioni aperte: le posizioni dell'EA restano gestite dalle uscite orarie;
// quelle senza SL ricevono lo stop originale 4 x ATR dal prezzo di apertura.
void CheckOwnPositionsOnStart()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0 || !IsMine())
         continue;
      datetime opened = (datetime)PositionGetInteger(POSITION_TIME);
      PrintFormat("Posizione dell'EA trovata all'avvio: #%I64u %s %.2f aperta %s, SL %s - gestita dalle uscite orarie",
                  t, PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? "BUY" : "SELL", PositionGetDouble(POSITION_VOLUME),
                  TimeToString(opened, TIME_DATE | TIME_MINUTES), DoubleToString(PositionGetDouble(POSITION_SL), _Digits));
   }
   EnsureOwnStops();
}

void EnsureOwnStops()
{
   static double last = -100000;
   if(NowSec() - last < 30)
      return;
   last = NowSec();
   if(!CanTradeNow())
      return;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0 || !IsMine() || PositionGetDouble(POSITION_SL) > 0)
         continue;
      if(g_req.active && g_req.phase == 1)
         continue;                      // la verifica del fill imposta lo SL della richiesta
      double sl = EmergencyStop(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1,
                                PositionGetDouble(POSITION_PRICE_OPEN));
      if(sl <= 0)
      {
         Print("ATR non disponibile: SL di emergenza non ancora impostato su #", t, " (ingressi sospesi: esposizione senza SL)");
         continue;
      }
      if(g_trade.PositionModify(t, sl, PositionGetDouble(POSITION_TP)))
         PrintFormat("SL di emergenza (4 x ATR) impostato su #%I64u: %s", t, DoubleToString(sl, _Digits));
      else
         PrintFormat("SL di emergenza su #%I64u rifiutato: %u %s", t, g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription());
   }
}

double EmergencyStop(int dir, double open)
{
   double atr[];
   if(!GetBuf(hATR, atr) || atr[0] <= 0 || open <= 0)
      return 0;
   double dist = MathMax(atr[0] * InpSL_ATR, MinStopDistance());
   return NormPrice(dir > 0 ? open - dist : open + dist);
}

// L'EA si è fermato durante un invio: si riconcilia prima di qualunque nuovo ingresso.
void SetupRestartReconcile()
{
   if(g_sigState != 1 || g_sigKey <= 0 || g_req.active)
      return;
   ZeroMemory(g_req);
   g_req.active  = true;
   g_req.phase   = 2;
   g_req.sigKey  = g_sigKey;
   g_req.attempt = 2;         // nessun nuovo tentativo automatico dopo un riavvio
   g_req.comment = BuildComment(g_sigKey, g_sigAttempt);
   g_req.sent    = g_sigTime;
   g_req.sentSec = NowSec();
   g_req.dir     = 0;         // ricavata dalla posizione, se esiste
   g_req.budget  = 0;         // sconosciuto: nessuna riduzione automatica del volume
   Print("Riavvio durante un invio (", g_req.comment, "): riconciliazione con posizioni, ordini e storico");
}

//+------------------------------------------------------------------+
//| Filtro news strategico (originale)                               |
//+------------------------------------------------------------------+
bool NewsBlackout()
{
   if(!InpNewsFilter)
      return false;
   if(MQLInfoInteger(MQL_TESTER))
      return NewsBlackoutFromFile();

   datetime now = TimeTradeServer();
   if(now - newsLastCheck < 60)
      return newsBlocked;
   newsLastCheck = now;

   bool     wasBlocked = newsBlocked;
   datetime nextTime   = 0;
   newsBlocked   = false;
   newsBlockInfo = "";
   newsNextInfo  = "";
   ENUM_CALENDAR_EVENT_IMPORTANCE minImp = InpNewsHighOnly ? CALENDAR_IMPORTANCE_HIGH : CALENDAR_IMPORTANCE_MODERATE;
   datetime from = now - InpNewsMinsAfter * 60;
   datetime to   = now + 24 * 3600;
   string cur[];
   int n = StringSplit(InpNewsCurrencies, ',', cur);
   for(int c = 0; c < n; c++)
   {
      StringTrimLeft(cur[c]);
      StringTrimRight(cur[c]);
      StringToUpper(cur[c]);
      if(cur[c] == "")
         continue;
      MqlCalendarValue vals[];
      if(!CalendarValueHistory(vals, from, to, NULL, cur[c]))
         continue;
      for(int i = 0; i < ArraySize(vals); i++)
      {
         MqlCalendarEvent ev;
         if(!CalendarEventById(vals[i].event_id, ev) || ev.importance < minImp || !NewsEventWanted(ev.name))
            continue;
         datetime t = vals[i].time;
         string label = TimeToString(t, TIME_MINUTES) + " " + cur[c] + " " + ev.name;
         if(now >= t - InpNewsMinsBefore * 60 && now <= t + InpNewsMinsAfter * 60)
         {
            newsBlocked   = true;
            newsBlockInfo = label;
         }
         if(t >= now && (nextTime == 0 || t < nextTime))
         {
            nextTime     = t;
            newsNextInfo = label;
         }
      }
   }
   if(newsBlocked && !wasBlocked)
      Print("Finestra news strategica: nessun nuovo ingresso - ", newsBlockInfo);
   if(!newsBlocked && wasBlocked)
      Print("Finestra news strategica terminata");
   return newsBlocked;
}

string NewsFileName()
{
   if(InpNewsFile != "")
      return InpNewsFile;
   string n = "GS15_news_" + InpNewsCurrencies + ".csv";
   StringReplace(n, ",", "_");
   StringReplace(n, " ", "");
   return n;
}

bool NewsEventWanted(string name)
{
   if(InpNewsOnlyEvents == "")
      return true;
   string parts[];
   int n = StringSplit(InpNewsOnlyEvents, ',', parts);
   StringToLower(name);
   for(int i = 0; i < n; i++)
   {
      string p = parts[i];
      StringTrimLeft(p);
      StringTrimRight(p);
      StringToLower(p);
      if(p != "" && StringFind(name, p) >= 0)
         return true;
   }
   return false;
}

// Live: esporta la storia del calendario (GMT) in Common\Files, stesso formato dell'originale.
void NewsExportHistory()
{
   if(MQLInfoInteger(MQL_TESTER))
      return;
   datetime from = D'2017.12.01', to = TimeTradeServer() + 21 * 86400;
   string cur[];
   int nc = StringSplit(InpNewsCurrencies, ',', cur);
   string tmp = NewsFileName() + ".tmp";
   int f = FileOpen(tmp, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(f == INVALID_HANDLE)
      return;
   FileWriteString(f, "time_gmt,currency,importance,event\n");
   long offset = (long)(TimeTradeServer() - TimeGMT());     // il calendario applica l'offset di oggi a ogni data
   offset = (long)MathRound((double)offset / 1800.0) * 1800;
   int rows = 0;
   for(int c = 0; c < nc; c++)
   {
      StringTrimLeft(cur[c]);
      StringTrimRight(cur[c]);
      StringToUpper(cur[c]);
      if(cur[c] == "")
         continue;
      for(datetime a = from; a < to; a += 92 * 86400)
      {
         datetime b = (datetime)MathMin((long)a + 92 * 86400, (long)to);
         MqlCalendarValue v[];
         if(!CalendarValueHistory(v, a, b, NULL, cur[c]))
            continue;
         for(int i = 0; i < ArraySize(v); i++)
         {
            MqlCalendarEvent ev;
            if(!CalendarEventById(v[i].event_id, ev) || ev.importance < CALENDAR_IMPORTANCE_MODERATE)
               continue;
            string nm = ev.name;
            StringReplace(nm, ",", " ");
            FileWriteString(f, StringFormat("%s,%s,%d,%s\n", TimeToString((datetime)((long)v[i].time - offset), TIME_DATE | TIME_MINUTES),
                                            cur[c], (int)ev.importance, nm));
            rows++;
         }
      }
   }
   FileClose(f);
   if(rows == 0)
   {
      FileDelete(tmp, FILE_COMMON);
      return;
   }
   FileDelete(NewsFileName(), FILE_COMMON);
   FileMove(tmp, FILE_COMMON, NewsFileName(), FILE_COMMON | FILE_REWRITE);
   PrintFormat("Storia news esportata: %d eventi in Common\\Files\\%s (GMT)", rows, NewsFileName());
}

void NewsExportIfStale()
{
   if(MQLInfoInteger(MQL_TESTER) || !InpNewsFilter)
      return;
   static double lastTry = -100000;
   if(!newsExportPending && NowSec() - lastTry < 86400)
      return;
   lastTry = NowSec();
   newsExportPending = false;
   if(FileIsExist(NewsFileName(), FILE_COMMON) &&
      TimeLocal() - (datetime)FileGetInteger(NewsFileName(), FILE_MODIFY_DATE, true) < 86400)
      return;
   NewsExportHistory();
}

// Tester: stesse finestre del live dal file esportato (GMT convertito con il modello del server).
bool NewsBlackoutFromFile()
{
   if(!InpNewsInTester)
      return false;
   LoadNewsFileOnce();
   int n = ArraySize(newsFileT);
   if(n == 0)
      return false;
   datetime now = TimeCurrent();
   datetime lo = now - InpNewsMinsAfter * 60;
   int a = 0, b = n;
   while(a < b)
   {
      int mid = (a + b) / 2;
      if(newsFileT[mid] < lo)
         a = mid + 1;
      else
         b = mid;
   }
   newsBlocked = a < n && newsFileT[a] <= now + InpNewsMinsBefore * 60;
   newsBlockInfo = newsBlocked ? TimeToString(newsFileT[a], TIME_MINUTES) + " " + InpNewsCurrencies + " (file)" : "";
   return newsBlocked;
}

void LoadNewsFileOnce()
{
   if(newsFileLoaded)
      return;
   newsFileLoaded = true;
   ArrayResize(newsFileT, 0);
   ArrayResize(newsFileUtc, 0);
   int f = FileOpen(NewsFileName(), FILE_READ | FILE_TXT | FILE_ANSI | FILE_COMMON | FILE_SHARE_READ);
   if(f == INVALID_HANDLE)
   {
      Print("File news Common\\Files\\", NewsFileName(), " non trovato: filtro news strategico assente in questo test (esportalo da un grafico live)");
      return;
   }
   int minImp = InpNewsHighOnly ? 3 : 2, n = 0, m = 0;
   bool gmt = StringFind(FileReadString(f), "time_gmt") == 0;
   while(!FileIsEnding(f))
   {
      string parts[];
      if(StringSplit(FileReadString(f), ',', parts) < 4)
         continue;
      int imp = (int)StringToInteger(parts[2]);
      datetime t = StringToTime(parts[0]);
      datetime srv = t, utc = t;
      if(gmt)
      {
         if(!UtcToServer(t, srv))
            continue;
      }
      else if(!ServerToUtc(t, utc))
         continue;
      if(imp >= 3 && StringFind(parts[1], "USD") >= 0)
      {
         ArrayResize(newsFileUtc, m + 1, 4096);
         newsFileUtc[m++] = utc;            // proxy per le news FTMO (USD ad alto impatto)
      }
      if(imp < minImp)
         continue;
      if(StringFind("," + InpNewsCurrencies + ",", "," + parts[1] + ",") < 0)
         continue;
      if(!NewsEventWanted(parts[3]))
         continue;
      ArrayResize(newsFileT, n + 1, 4096);
      newsFileT[n++] = srv;
   }
   FileClose(f);
   ArraySort(newsFileT);
   ArraySort(newsFileUtc);
   PrintFormat("Filtro news nel tester: %d eventi da %s (%s - %s)", n, NewsFileName(),
               n > 0 ? TimeToString(newsFileT[0], TIME_DATE) : "-", n > 0 ? TimeToString(newsFileT[n - 1], TIME_DATE) : "-");
}

//+------------------------------------------------------------------+
//| News FTMO (finanziato Standard): file riproducibile + calendario |
//+------------------------------------------------------------------+
void FtmoNewsLoad()
{
   bool tester = MQLInfoInteger(MQL_TESTER);
   if(g_fnLoaded && (tester || NowSec() - g_fnLoadedAt < 600))
      return;
   g_fnLoaded = true;
   g_fnLoadedAt = NowSec();
   ArrayResize(g_fnEv, 0);
   ArrayResize(g_fnCovA, 0);
   ArrayResize(g_fnCovB, 0);
   int f = FileOpen(InpFtmoNewsFile, FILE_READ | FILE_TXT | FILE_ANSI | FILE_COMMON | FILE_SHARE_READ);
   if(f == INVALID_HANDLE)
   {
      g_fnInfo = "file Common\\Files\\" + InpFtmoNewsFile + " assente";
      Print("News FTMO: ", g_fnInfo, " - con fase Standard gli ingressi restano sospesi (InpFtmoNewsGapBlocks)");
      return;
   }
   int n = 0, k = 0;
   datetime minT = 0, maxT = 0;
   while(!FileIsEnding(f))
   {
      string line = FileReadString(f);
      datetime t = 0, a = 0, b = 0;
      int kind = GsfParseFtmoNewsLine(line, InpFtmoNewsMatch, t, a, b);
      if(kind == 1)
      {
         ArrayResize(g_fnEv, n + 1, 1024);
         g_fnEv[n++] = t;
         if(minT == 0 || t < minT) minT = t;
         if(t > maxT) maxT = t;
      }
      else if(kind == 2)
      {
         ArrayResize(g_fnCovA, k + 1);
         ArrayResize(g_fnCovB, k + 1);
         g_fnCovA[k] = a;
         g_fnCovB[k] = b;
         k++;
      }
   }
   FileClose(f);
   ArraySort(g_fnEv);
   if(k == 0 && n > 0)
   {
      // Nessuna riga #coverage_utc: copertura dal giorno del primo al giorno dell'ultimo evento.
      ArrayResize(g_fnCovA, 1);
      ArrayResize(g_fnCovB, 1);
      g_fnCovA[0] = minT - minT % 86400;
      g_fnCovB[0] = maxT - maxT % 86400 + 86399;
      k = 1;
      Print("News FTMO: manca la riga #coverage_utc, copertura dedotta dagli eventi");
   }
   g_fnInfo = StringFormat("%d eventi XAUUSD, %d intervalli di copertura", n, k);
   PrintFormat("News FTMO da Common\\Files\\%s: %s", InpFtmoNewsFile, g_fnInfo);
}

bool FtmoCovered(datetime utc)
{
   for(int i = 0; i < ArraySize(g_fnCovA); i++)
      if(utc >= g_fnCovA[i] && utc <= g_fnCovB[i])
         return true;
   return false;
}

// Eventi USD ad alto impatto del calendario MT5 come riserva (live) o dal file esportato (tester).
void FtmoProxyEvents(datetime nowUtc, datetime &out[])
{
   ArrayResize(out, 0);
   if(!InpFtmoNewsUseCalendar)
      return;
   if(MQLInfoInteger(MQL_TESTER))
   {
      LoadNewsFileOnce();
      int n = ArraySize(newsFileUtc), k = 0;
      for(int i = 0; i < n; i++)
         if(MathAbs((double)(newsFileUtc[i] - nowUtc)) <= 6 * 3600)
         {
            ArrayResize(out, k + 1);
            out[k++] = newsFileUtc[i];
         }
      return;
   }
   if(NowSec() - g_fnProxyAt >= 60)
   {
      g_fnProxyAt = NowSec();
      ArrayResize(g_fnProxy, 0);
      datetime srv = TimeTradeServer();
      long off = (long)MathRound((double)(srv - TimeGMT()) / 1800.0) * 1800;
      MqlCalendarValue v[];
      if(CalendarValueHistory(v, srv - 6 * 3600, srv + 6 * 3600, NULL, "USD"))
      {
         int k = 0;
         for(int i = 0; i < ArraySize(v); i++)
         {
            MqlCalendarEvent ev;
            if(!CalendarEventById(v[i].event_id, ev) || ev.importance < CALENDAR_IMPORTANCE_HIGH)
               continue;
            ArrayResize(g_fnProxy, k + 1);
            g_fnProxy[k++] = (datetime)((long)v[i].time - off);
         }
      }
   }
   ArrayCopy(out, g_fnProxy);
}

void FtmoNewsUpdate(bool force)
{
   if(InpPhase != GSF_PHASE_FUNDED_STANDARD)
   {
      g_ftmoAction = 0;
      g_ftmoGap = false;
      return;
   }
   if(!force && NowSec() - g_ftmoLastUpdate < 1.0)
      return;
   g_ftmoLastUpdate = NowSec();
   int    wasAction = g_ftmoAction;
   bool   wasGap = g_ftmoGap;
   g_ftmoAction = 0;
   g_ftmoInfo = "";
   g_ftmoGap = false;
   g_ftmoGapInfo = "";
   datetime nowUtc;
   if(!ServerToUtc(TimeTradeServer(), nowUtc))
   {
      g_ftmoGap = true;
      g_ftmoGapInfo = "ora UTC non disponibile";
   }
   else
   {
      FtmoNewsLoad();
      long ahead = (long)(InpFtmoNewsWindowMin + InpFtmoNewsCloseLeadMin + InpFtmoNewsNoEntryMin) * 60;
      if(!FtmoCovered(nowUtc) || !FtmoCovered((datetime)((long)nowUtc + ahead)))
      {
         g_ftmoGap = true;
         g_ftmoGapInfo = (ArraySize(g_fnCovA) == 0 ? g_fnInfo : "UTC " + TimeToString(nowUtc, TIME_DATE | TIME_MINUTES) + " fuori dagli intervalli del file");
      }
      int best = 0;
      datetime bestEv = 0;
      int n = ArraySize(g_fnEv);
      for(int i = 0; i < n; i++)
      {
         if(MathAbs((double)(g_fnEv[i] - nowUtc)) > 6 * 3600)
            continue;
         int a = GsfFtmoNewsAction(nowUtc, g_fnEv[i], InpFtmoNewsWindowMin, InpFtmoNewsCloseLeadMin, InpFtmoNewsNoEntryMin, InpFtmoNewsResumeMin);
         if(a > best)
         {
            best = a;
            bestEv = g_fnEv[i];
         }
      }
      datetime px[];
      FtmoProxyEvents(nowUtc, px);
      for(int i = 0; i < ArraySize(px); i++)
      {
         int a = GsfFtmoNewsAction(nowUtc, px[i], InpFtmoNewsWindowMin, InpFtmoNewsCloseLeadMin, InpFtmoNewsNoEntryMin, InpFtmoNewsResumeMin);
         if(a > best)
         {
            best = a;
            bestEv = px[i];
         }
      }
      g_ftmoAction = best;
      if(best > 0)
         g_ftmoInfo = StringFormat("evento UTC %s: %s", TimeToString(bestEv, TIME_DATE | TIME_MINUTES),
                                   best == 3 ? "finestra ufficiale ±2 min, nessuna esecuzione" :
                                   best == 2 ? "chiusura dell'esposizione e cancellazione dei pendenti" : "nessun nuovo ingresso");
   }
   if(g_ftmoAction != wasAction)
      Print(g_ftmoAction == 0 ? "News FTMO: operatività normale" : "News FTMO: " + g_ftmoInfo);
   if(g_ftmoGap && !wasGap)
      Print("BUCO DI COPERTURA news FTMO: ", g_ftmoGapInfo, InpFtmoNewsGapBlocks ? " - ingressi sospesi" : " - solo calendario MT5");
   if(!g_ftmoGap && wasGap)
      Print("Copertura news FTMO ripristinata");
}

//+------------------------------------------------------------------+
//| Persistenza: per conto e server, e per istanza                  |
//+------------------------------------------------------------------+
bool StateLoad(string file, string &keys[], string &vals[])
{
   ArrayResize(keys, 0);
   ArrayResize(vals, 0);
   if(MQLInfoInteger(MQL_TESTER) || file == "" || !FileIsExist(file, FILE_COMMON))
      return false;
   int f = FileOpen(file, FILE_READ | FILE_TXT | FILE_ANSI | FILE_COMMON | FILE_SHARE_READ);
   if(f == INVALID_HANDLE)
      return false;
   int n = 0;
   while(!FileIsEnding(f))
   {
      string line = FileReadString(f);
      int p = StringFind(line, "=");
      if(p <= 0)
         continue;
      ArrayResize(keys, n + 1);
      ArrayResize(vals, n + 1);
      keys[n] = StringSubstr(line, 0, p);
      vals[n] = StringSubstr(line, p + 1);
      n++;
   }
   FileClose(f);
   return n > 0;
}

string StateGet(string &keys[], string &vals[], string key, string def)
{
   for(int i = ArraySize(keys) - 1; i >= 0; i--)
      if(keys[i] == key)
         return vals[i];
   return def;
}

bool StateSave(string file, string &keys[], string &vals[])
{
   if(MQLInfoInteger(MQL_TESTER) || file == "")
      return false;
   string tmp = file + ".tmp";
   int f = FileOpen(tmp, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(f == INVALID_HANDLE)
   {
      Print("Stato non salvato (", file, "): errore ", GetLastError());
      return false;
   }
   for(int i = 0; i < ArraySize(keys); i++)
      FileWriteString(f, keys[i] + "=" + vals[i] + "\r\n");
   FileClose(f);
   return FileMove(tmp, FILE_COMMON, file, FILE_COMMON | FILE_REWRITE);
}

void KV(string &keys[], string &vals[], string k, string v)
{
   int n = ArraySize(keys);
   ArrayResize(keys, n + 1);
   ArrayResize(vals, n + 1);
   keys[n] = k;
   vals[n] = v;
}

string GvBase()
{
   return "GSF_" + IntegerToString(g_login) + "_" + IntegerToString((long)(g_srvHash % 1000000));
}

void LoadStates()
{
   string k[], v[];
   bool tester = MQLInfoInteger(MQL_TESTER);
   if(StateLoad(g_acctFile, k, v))
   {
      g_savedDayId    = StringToInteger(StateGet(k, v, "day_id", "-1"));
      g_savedB        = StringToDouble(StateGet(k, v, "day_B", "0"));
      g_dailyBlockDay = StringToInteger(StateGet(k, v, "daily_block_day", "-1"));
      g_totalBlock    = StateGet(k, v, "total_block", "0") == "1";
      g_totalBlockWhy = StateGet(k, v, "total_block_reason", "");
      PrintFormat("Stato del conto ripreso: giorno %I64d B %.2f, blocco giornaliero giorno %I64d, blocco complessivo %s",
                  g_savedDayId, g_savedB, g_dailyBlockDay, g_totalBlock ? "SI" : "no");
   }
   if(!tester)
   {
      // Copia di sicurezza nelle variabili globali del terminale: vale la più restrittiva.
      string gb = GvBase();
      if(GlobalVariableCheck(gb + "_TB") && GlobalVariableGet(gb + "_TB") > 0)
      {
         if(!g_totalBlock)
            g_totalBlockWhy = "ripristinato dalle variabili globali del terminale";
         g_totalBlock = true;
      }
      if(GlobalVariableCheck(gb + "_DB"))
         g_dailyBlockDay = (long)MathMax((double)g_dailyBlockDay, GlobalVariableGet(gb + "_DB"));
   }
   if(InpResetTotalBlock && g_totalBlock)
   {
      Print("Blocco complessivo rimosso su richiesta (InpResetTotalBlock). Rimetti l'input a false.");
      g_totalBlock = false;
      g_totalBlockWhy = "";
      if(!tester)
         GlobalVariableDel(GvBase() + "_TB");
      SaveAccountState();
   }
   string k2[], v2[];
   if(StateLoad(g_instFile, k2, v2))
   {
      g_sigKey     = StringToInteger(StateGet(k2, v2, "sig_key", "0"));
      g_sigState   = (int)StringToInteger(StateGet(k2, v2, "sig_state", "0"));
      g_sigAttempt = (int)StringToInteger(StateGet(k2, v2, "sig_attempt", "0"));
      g_sigTime    = (datetime)StringToInteger(StateGet(k2, v2, "sig_time", "0"));
      cooldownUntil = (datetime)StringToInteger(StateGet(k2, v2, "cooldown_until", "0"));
      PrintFormat("Stato dell'istanza ripreso: ultimo segnale %s stato %d, pausa dopo perdita fino a %s",
                  g_sigKey > 0 ? TimeToString((datetime)g_sigKey, TIME_DATE | TIME_MINUTES) : "-", g_sigState,
                  cooldownUntil > 0 ? TimeToString(cooldownUntil, TIME_DATE | TIME_MINUTES) : "-");
   }
}

void SaveAccountState()
{
   if(!g_idOk)
      return;
   string k[], v[];
   KV(k, v, "version", GSF_VERSION);
   KV(k, v, "login", IntegerToString(g_login));
   KV(k, v, "server", g_serverName);
   KV(k, v, "day_id", IntegerToString(g_dayId));
   KV(k, v, "day_prague", g_dayId >= 0 ? TimeToString((datetime)(g_dayId * GSF_DAY_SEC), TIME_DATE) : "");
   KV(k, v, "day_start_server", TimeToString(g_dayStartSrv, TIME_DATE | TIME_SECONDS));
   KV(k, v, "day_B", DoubleToString(g_B, 2));
   KV(k, v, "daily_block_day", IntegerToString(g_dailyBlockDay));
   KV(k, v, "total_block", g_totalBlock ? "1" : "0");
   KV(k, v, "total_block_reason", g_totalBlockWhy);
   KV(k, v, "saved_at_server", TimeToString(TimeTradeServer(), TIME_DATE | TIME_SECONDS));
   StateSave(g_acctFile, k, v);
   if(!MQLInfoInteger(MQL_TESTER))
   {
      string gb = GvBase();
      if(g_totalBlock)
         GlobalVariableSet(gb + "_TB", 1);
      GlobalVariableSet(gb + "_DB", (double)g_dailyBlockDay);
   }
}

void SaveInstanceState()
{
   if(!g_idOk)
      return;
   string k[], v[];
   KV(k, v, "version", GSF_VERSION);
   KV(k, v, "symbol", _Symbol);
   KV(k, v, "magic", IntegerToString((long)InpMagic));
   KV(k, v, "sig_key", IntegerToString(g_sigKey));
   KV(k, v, "sig_state", IntegerToString(g_sigState));
   KV(k, v, "sig_attempt", IntegerToString(g_sigAttempt));
   KV(k, v, "sig_time", IntegerToString((long)g_sigTime));
   KV(k, v, "cooldown_until", IntegerToString((long)cooldownUntil));
   StateSave(g_instFile, k, v);
}

//+------------------------------------------------------------------+
//| Pannello, esposizione degli altri sistemi, notifiche             |
//+------------------------------------------------------------------+
void Notify(string msg)
{
   Print(msg);
   if(InpNotifyPush && !MQLInfoInteger(MQL_TESTER))
      SendNotification("GSF " + _Symbol + ": " + msg);
}

void ExposureJournal()
{
   static double last = -100000;
   if(NowSec() - last < 10)
      return;
   last = NowSec();
   GsfSnap s;
   if(!TakeSnapshot(s, true))
      return;
   string sig = StringFormat("%d|%d|%.2f|%d", s.othPos, s.othOrd, s.othVol, s.noSL);
   if(sig == g_lastExposureSig)
      return;
   g_lastExposureSig = sig;
   PrintFormat("Esposizione di altri sistemi sul conto: %d posizioni (%.2f lotti, P/L %.2f), %d ordini, rischio allo SL %.2f%s",
               s.othPos, s.othVol, s.othPL, s.othOrd, s.othRisk, s.noSL > 0 ? StringFormat(" | %d SENZA SL: ingressi sospesi", s.noSL) : "");
}

void UpdatePanel()
{
   if(!InpShowPanel)
      return;
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE))
      return;
   static double last = -100000;
   if(NowSec() - last < 1.0)
      return;
   last = NowSec();
   string t = StringFormat("GoldScalper FTMO 2-Step v%s | %s | fase %s\n", GSF_VERSION, _Symbol, PhaseText());
   if(!g_idOk)
   {
      Comment(t + g_identityWhy);
      return;
   }
   datetime srv = TimeTradeServer(), utc = 0;
   string prague = "-";
   if(ServerToUtc(srv, utc))
   {
      bool ok = true;
      prague = TimeToString(GsfUtcToPrague(utc, ok), TIME_DATE | TIME_MINUTES);
   }
   t += "Server " + TimeToString(srv, TIME_DATE | TIME_MINUTES) + " (segnale) | Praga " + prague + " (giorno FTMO)" +
        (g_tzOk ? "" : " | FUSO NON AFFIDABILE: " + g_tzWhy) + "\n";
   GsfSnap s;
   if(TakeSnapshot(s, true))
   {
      t += StringFormat("C %.0f | B %.2f | E %.2f | pavimenti ufficiali %.2f / %.2f | operativo F %.2f\n", g_C, s.B, s.E, s.offD, s.offT, s.F);
      t += StringFormat("R %.2f (EA %.2f, altri %.2f, ordini %.2f, prenot. %.2f) | H %.2f | quote %d/%d\n",
                        s.R, s.rOwn, s.rOthers, s.rPend, s.rRes, s.H, s.used, InpDailySlots);
      int nl = s.nLeft;
      t += StringFormat("Budget prossimo trade %.2f (pC/N %.2f, H/N_rim %.2f, TC %.2f)\n",
                        GsfBudget(g_C, g_p, InpDailySlots, nl, s.H, g_T), g_p * g_C / InpDailySlots, nl > 0 ? s.H / nl : 0.0, g_T * g_C);
      t += StringFormat("Altri sistemi: %d pos. %.2f lotti P/L %.2f, %d ordini, rischio %.2f%s\n",
                        s.othPos, s.othVol, s.othPL, s.othOrd, s.othRisk, s.noSL > 0 ? StringFormat(", %d SENZA SL", s.noSL) : "");
   }
   else
      t += "Conto: " + s.why + "\n";
   t += CommissionText() + StringFormat(" | slip SL %d pt, ingresso %d pt\n", InpSlippagePts, InpEntrySlippagePts);
   string block = BlockReason(TodayEntriesServerDay());
   t += "Stato: " + (block == "" ? "pronto, in attesa di una chiusura M15 oltre il range" : block) + "\n";
   t += "Prossima chiusura " + TimeToString(ExitDeadline(), TIME_DATE | TIME_MINUTES) +
        (InpPhase == GSF_PHASE_FUNDED_STANDARD ? " | news FTMO: " + (g_ftmoAction == 0 ? "ok" : g_ftmoInfo) + (g_ftmoGap ? " | COPERTURA MANCANTE" : "") : "") +
        (newsNextInfo != "" ? " | news " + newsNextInfo : "");
   Comment(t);
}
//+------------------------------------------------------------------+
