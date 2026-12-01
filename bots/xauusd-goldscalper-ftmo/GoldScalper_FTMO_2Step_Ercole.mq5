//+------------------------------------------------------------------+
//|                             GoldScalper_FTMO_2Step_Ercole.mq5    |
//|  EA autonomo XAUUSD M15 per FTMO 2-Step: valutazione, FTMO       |
//|  Account Standard e Swing. Segnale, filtri e uscite riprodotti   |
//|  da GoldScalperM15 v1.53 (Kla1524, licenza MIT), commit          |
//|  8bf6dfcbe5cb9ea9dd466f2ac299a2700f9debd6.                       |
//|  Livello FTMO: giorno di Praga, pavimenti su equity, quote e     |
//|  budget di conto, lotti con spese, lock tra istanze, news FTMO,  |
//|  stato persistente per conto e server.                           |
//+------------------------------------------------------------------+
//
// MIT License
//
// Copyright (c) 2026 Kla1524                      (GoldScalperM15)
// Copyright (c) 2026 Ercole - WTSL-50-ercole      (livello FTMO 2-Step e modifiche)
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
//
// Modifiche rispetto all'originale (riassunto):
//  - rimossi modalita' test di sistema, pulsante Test, console PowerShell con i
//    suoi comandi, popup di verifica conto, lingua thai, ingresso con ordini stop;
//  - lotti calcolati dal budget FTMO di conto (spese comprese) invece che dal
//    rischio % dell'equity; i blocchi originali di drawdown/serie di perdite sono
//    sostituiti dai pavimenti FTMO su equity;
//  - aggiunti giorno FTMO Europe/Prague, stato persistente, lock tra istanze,
//    prenotazione del rischio, finestre news FTMO e pause di mercato > 2 ore.
//
// Uso a scopo di studio e ricerca. Non e' consulenza finanziaria.
//+------------------------------------------------------------------+
#property copyright "Copyright 2026 Kla1524 (GoldScalperM15, MIT) - FTMO 2-Step layer 2026 Ercole"
#property link      "https://github.com/Kla1524/GoldScalperM15"
#property version   "2.00"
#define   EA_VERSION "2.00"
#property description "XAUUSD M15 - breakout del range asiatico (GoldScalperM15 v1.53) con limiti FTMO 2-Step"
#property description "Giorno FTMO Europe/Prague, pavimenti su equity, quote di conto, lotti con spese."

#include <Trade\Trade.mqh>

//--- enumerazioni
enum ENUM_FTMO_PHASE
{
   PHASE_EVALUATION      = 0, // Valutazione (Challenge / Verification)
   PHASE_FUNDED_STANDARD = 1, // FTMO Account Standard (news e weekend vincolati)
   PHASE_FUNDED_SWING    = 2  // FTMO Account Swing
};

enum ENUM_SERVER_TZ
{
   TZ_GMT2_US_DST   = 0, // GMT+2 / GMT+3 con ora legale USA (server FTMO)
   TZ_GMT2_EU_DST   = 1, // GMT+2 / GMT+3 con ora legale UE
   TZ_FIXED         = 2, // Offset fisso (InpServerFixedHours)
   TZ_LIVE_MEASURED = 3  // Solo live: offset misurato TimeTradeServer - TimeGMT
};

enum ENUM_COMM_MODE
{
   COMM_UNKNOWN      = 0, // Sconosciuta: nessun nuovo ingresso
   COMM_ZERO         = 1, // Zero (verificata)
   COMM_PER_LOT_SIDE = 2, // Fissa per lotto e per lato (valuta del conto)
   COMM_PCT_NOTIONAL = 3  // Percentuale del controvalore per lato
};

//--- input
input group "=== FTMO 2-Step: conto e limiti ==="
input ENUM_FTMO_PHASE InpPhase       = PHASE_EVALUATION; // Fase del conto
input double InpInitialCapital       = 100000.0; // C: capitale iniziale (valuta del conto)
input double InpDailyPct             = 4.0;      // p: perdita giornaliera operativa, % di C (max 5)
input double InpTotalPct             = 8.0;      // q: perdita complessiva operativa, % di C (max 10, statica)
input int    InpDailyQuotas          = 4;        // N: quote giornaliere riservate sul conto (tutti i sistemi)
input double InpMaxTradePct          = 0.50;     // T: tetto di rischio per trade, % di C
input bool   InpCloseOwnOnBlock      = true;     // Al blocco: cancella i pendenti e chiudi le posizioni di questo EA
input bool   InpLiquidateAccount     = false;    // Al blocco: chiudi TUTTO il conto (ogni simbolo e magic)
input string InpResetTotalBlock      = "";       // Sblocco manuale del blocco complessivo: scrivi RESET-<login>

input group "=== Fusi orari ==="
input ENUM_SERVER_TZ InpServerTZ     = TZ_GMT2_US_DST; // Ora del server (segnale e uscite restano in ora server)
input int    InpServerFixedHours     = 2;        // Offset fisso in ore (solo con offset fisso)

input group "=== Spese stimate per 1 lotto ==="
input ENUM_COMM_MODE InpCommMode     = COMM_PCT_NOTIONAL; // Tipo di commissione del simbolo
input double InpCommValue            = 0.0014;   // Commissione per lato: valuta per lotto oppure % del controvalore
input double InpExtraFeeLot          = 0.0;      // Fee extra per lotto, andata e ritorno (valuta del conto)
input int    InpSlippagePts          = 50;       // Slippage prudente sullo stop (punti del simbolo)
input int    InpDeviationPts         = 30;       // Deviazione massima in ingresso (punti), sommata al rischio
input double InpSwapFallbackLot      = -1.0;     // Swap per lotto e notte se non calcolabile dal simbolo (-1 = sconosciuto)
input double InpOtherCommLotSide     = -1.0;     // Commissione per lotto e lato per pendenti di altri simboli senza storico (-1 = sconosciuta)
input int    InpOtherSlippagePts     = 30;       // Slippage prudente sugli stop degli altri simboli (loro punti)
input int    InpReservationTTLSec    = 300;      // Richiesta senza esito: attesa massima prima di considerarla non eseguita (s)

input group "=== Segnale originale GoldScalperM15 ==="
input ulong           InpMagic           = 20261201;   // Magic number
input ENUM_TIMEFRAMES InpTF              = PERIOD_M15; // Timeframe del segnale
input bool            InpAllowBuy        = true;       // Consenti BUY
input bool            InpAllowSell       = true;       // Consenti SELL
input int             InpMaxTradesPerDay = 1;          // Ingressi massimi di questo EA per giorno server (0 = illimitati)
input ENUM_TIMEFRAMES InpTrendTF         = PERIOD_CURRENT; // Timeframe EMA di tendenza (CURRENT = timeframe del segnale)
input int    InpTrendEMA        = 200;   // Periodo EMA di tendenza
input bool   InpUseTrend        = false; // Richiedi anche la chiusura oltre l'EMA di tendenza
input int    InpRangeStartHour  = 0;     // Inizio range (ora server)
input int    InpRangeEndHour    = 8;     // Fine range / breakout da (ora server)
input int    InpRSIPeriod       = 14;    // Periodo RSI (punteggio)
input int    InpMinConfidence   = 1;     // Punteggio minimo 0-4 (trend D1, trend H1, ADX 20-30, RSI forte; 0 = off)

input group "=== SL / TP (multipli di ATR) ==="
input int    InpATRPeriod       = 14;    // Periodo ATR
input double InpSL_ATR          = 4.0;   // SL = ATR x
input double InpTP_ATR          = 0.0;   // TP = ATR x (0 = nessun take-profit)
input double InpBE_ATR          = 0.0;   // Pareggio a profitto >= ATR x (0 = off)
input double InpTrail_ATR       = 0.0;   // Trailing ATR x (0 = off)
input double InpTrailStart_ATR  = -1;    // Avvio trailing a profitto >= ATR x (-1 = come la distanza)

input group "=== Filtri e uscite originali ==="
input int    InpStartHour       = 0;     // Inizio operativita' (ora server)
input int    InpEndHour         = 18;    // Nessun nuovo trade da (ora server)
input double InpMaxSpread       = 1.00;  // Spread massimo (unita' di prezzo)
input double InpMinATR          = 0.0;   // ATR minimo (unita' di prezzo, 0 = off)
input double InpMinDailyATRPct  = 1.6;   // ATR giornaliero minimo in % del prezzo (0 = off)
input int    InpLossCooldownMin = 20;    // Pausa dopo un trade in perdita (minuti, 0 = off)
input double InpMaxLot          = 0.0;   // Lotto massimo per trade (0 = off)
input double InpMaxExposure     = 10.0;  // Controvalore massimo come multiplo dell'equity (0 = off)
input int    InpDailyCloseHour  = 20;    // Chiusura giornaliera a quest'ora server (-1 = off)
input bool   InpCloseFriday     = true;  // Chiudi prima della chiusura del venerdi'
input int    InpFridayCloseHour = 21;    // Ora di chiusura del venerdi' (server)
input bool   InpSessionGuard    = true;  // Chiudi prima dello stop dell'oro (settimane con ora legale sfasata, festivi USA)
input int    InpCloseBufferMin  = 10;    // Session guard: minuti di anticipo sullo stop del mercato
input int    InpHolidayCloseHour = 18;   // Session guard: ora di chiusura nei festivi USA a chiusura anticipata

input group "=== News: filtro strategico originale ==="
input bool   InpNewsFilter      = true;  // Attiva il filtro news originale
input string InpNewsCurrencies  = "USD"; // Valute da osservare (separate da virgola)
input bool   InpNewsHighOnly    = true;  // true = solo alto impatto
input int    InpNewsMinsBefore  = 15;    // Nessun nuovo trade prima dell'evento (minuti)
input int    InpNewsMinsAfter   = 15;    // Nessun nuovo trade dopo l'evento (minuti)
input string InpNewsOnlyEvents  = "";    // Solo questi eventi ("" = tutti), parti del nome separate da virgola
input bool   InpNewsClosePos    = false; // Chiudi i trade all'inizio di una finestra news
input bool   InpNewsInTester    = true;  // Tester: usa il file storico esportato
input string InpNewsFile        = "";    // File storico in Common\Files ("" = GS15_news_<valute>.csv)

input group "=== News FTMO e pause (FTMO Account Standard) ==="
input string InpFtmoNewsFile      = "GSF2_ftmo_events_XAUUSD.csv"; // Eventi FTMO che riguardano XAUUSD (Common\Files, orari UTC)
input int    InpFtmoLeadMin       = 5;    // Chiudi e cancella con questi minuti di anticipo sulla finestra ufficiale -2 min
input int    InpFtmoEntryGuardMin = 15;   // Nessun nuovo ingresso per questi minuti prima della chiusura per news
input bool   InpFtmoUseMt5Calendar = true; // Live: tratta anche gli eventi USD ad alto impatto del calendario MT5 come vincolati
input bool   InpFtmoBlockOnGap    = true; // Sospendi gli ingressi se il file FTMO non copre il periodo
input int    InpBreakCloseMin     = 15;   // Chiudi questi minuti prima di una pausa di mercato > 2 ore (weekend compreso)

input group "=== Visualizzazione ==="
input bool   InpShowComment     = true;  // Pannello testuale sul grafico
input bool   InpNotifyPush      = false; // Notifiche push all'app MT5 (blocchi e trade)

//--- costanti
#define PFX            "GSF2"
#define SECS_DAY       86400
#define LONG_BREAK_SEC 7200

//--- strutture
struct CostInfo
{
   double priceLoss;    // perdita di prezzo da ingresso eseguibile a SL, 1 lotto
   double slipLoss;     // slippage prudente (stop + deviazione d'ingresso), 1 lotto
   double commOpen;     // commissione di apertura, 1 lotto
   double commClose;    // commissione di chiusura (allo SL), 1 lotto
   double extraFee;     // fee extra andata e ritorno, 1 lotto
   double swap;         // swap previsto (solo se il trade puo' superare il rollover), 1 lotto
   double total;        // somma; <= 0 = non determinabile
   string note;         // descrizione dei valori usati
};

struct RiskSnapshot
{
   bool   ok;            // false = rischio non determinabile
   string why;           // causa quando ok = false
   double R;             // rischio aperto complessivo del conto (prezzo -> SL + sole spese future)
   double ownRisk;       // parte di questo EA
   double otherRisk;     // parte di altri sistemi o manuale
   int    otherPositions;
   int    otherOrders;
   double otherLots;
   double reservedRisk;  // richieste in corso non ancora visibili
   int    reservations;
};

//--- stato globale
CTrade   trade;
int      hTrend = INVALID_HANDLE, hRSI = INVALID_HANDLE, hATR = INVALID_HANDLE, hATRD1 = INVALID_HANDLE;
int      hEmaH1 = INVALID_HANDLE, hEmaD1 = INVALID_HANDLE, hAdxH1 = INVALID_HANDLE;
bool     gTester       = false;
long     gLogin        = 0;
string   gServer       = "";
string   gStateFile    = "";
int      gStateFlags   = 0;       // FILE_COMMON live, 0 nel tester
datetime lastBarTime   = 0;

// stato FTMO
long     gDayKey        = 0;      // data di Praga AAAAMMGG del giorno FTMO corrente
double   gB             = 0;      // saldo dell'intero conto alle 00:00 di Praga
bool     gBValid        = false;
string   gBSource       = "";
long     gDailyBlockDay = 0;      // giorno FTMO con blocco giornaliero attivo
bool     gTotalBlock    = false;  // blocco complessivo persistente
string   gTotalBlockInfo = "";
long     gFillsDay      = 0;      // giorno FTMO dei contatori persistiti
int      gFillsCount    = 0;      // ingressi eseguiti sul conto nel giorno FTMO (massimo osservato)
long     gOwnDay        = 0;      // giorno server dei contatori di questo EA
int      gOwnCount      = 0;      // ingressi di questo EA nel giorno server (massimo osservato)
long     gLastSignalKey = 0;      // ultima barra di segnale gestita (ora di apertura)
long     gStoredDayKey  = 0;      // giorno FTMO del saldo salvato
double   gStoredB       = 0;      // saldo di mezzanotte salvato
datetime gBRecheckAt    = 0;      // seconda lettura di B dopo l'avvio o la mezzanotte
datetime gBRetryAt      = 0;      // nuovo tentativo se B non e' ricostruibile
datetime gCooldownUntil = 0;
long     gNowUtc        = 0;      // ultimo istante UTC calcolato
long     gServerOffset  = 0;      // ora server - UTC in secondi
bool     gTzOk          = false;
string   gSuspend       = "";     // causa di sospensione degli ingressi ("" = nessuna)
string   gLastSuspendLogged = "";
string   gLastCostNote  = "";
string   gLastBudgetNote = "";
RiskSnapshot gRisk;
datetime gRiskTime      = 0;
bool     gCommWarned    = false;

// news
datetime gStratEvents[];          // tester: eventi del filtro originale (ora server)
bool     gStratLoaded   = false;
bool     gNewsBlocked   = false;
string   gNewsBlockInfo = "";
datetime gNewsLastCheck = 0;
datetime gFtmoEvents[];           // eventi FTMO (ora server)
datetime gFtmoCovFrom   = 0, gFtmoCovTo = 0; // copertura del file (ora server)
bool     gFtmoCovInferred = false;
bool     gFtmoLoaded    = false;
datetime gFtmoLoadTime  = 0;
datetime gCalEvents[];            // live: eventi USD alto impatto dal calendario MT5 (ora server)
datetime gCalLastCheck  = 0;
bool     gCalOk         = false;

// lock tra istanze
double   gLockToken     = 0;
int      gResSeq        = 0;

//+------------------------------------------------------------------+
//| Funzioni pure (solo aritmetica). Il blocco tra i marcatori e'    |
//| compilato anche come C++ da tests/run_tests.py per verificare i  |
//| casi numerici, i cambi d'ora e la contabilita' delle quote.      |
//+------------------------------------------------------------------+
//==PURE-BEGIN==

// Giorni dal 1970-01-01 per una data del calendario gregoriano.
long DaysFromCivil(int y, int m, int d)
{
   int yy = y - ((m <= 2) ? 1 : 0);
   long era = (yy >= 0 ? yy : yy - 399) / 400;
   long yoe = yy - era * 400;
   long mp  = (m + 9) % 12;
   long doy = (153 * mp + 2) / 5 + d - 1;
   long doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
   return era * 146097 + doe - 719468;
}

// Data del calendario per un numero di giorni dal 1970-01-01.
void CivilFromDays(long z, int &y, int &m, int &d)
{
   long zz  = z + 719468;
   long era = (zz >= 0 ? zz : zz - 146096) / 146097;
   long doe = zz - era * 146097;
   long yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
   long doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
   long mp  = (5 * doy + 2) / 153;
   d = (int)(doy - (153 * mp + 2) / 5 + 1);
   m = (int)(mp < 10 ? mp + 3 : mp - 9);
   y = (int)(yoe + era * 400 + (m <= 2 ? 1 : 0));
}

long FloorDivL(long a, long b)
{
   long q = a / b;
   if((a % b != 0) && ((a < 0) != (b < 0)))
      q--;
   return q;
}

// 0 = domenica ... 6 = sabato
int WeekdayOfDays(long z)
{
   long w = (z + 4) % 7;
   if(w < 0)
      w += 7;
   return (int)w;
}

int DaysInMonth(int y, int m)
{
   if(m == 2)
      return ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0) ? 29 : 28;
   if(m == 4 || m == 6 || m == 9 || m == 11)
      return 30;
   return 31;
}

int FirstSundayOf(int y, int m)
{
   int w = WeekdayOfDays(DaysFromCivil(y, m, 1));
   return 1 + (7 - w) % 7;
}

int LastSundayOf(int y, int m)
{
   int dim = DaysInMonth(y, m);
   int w = WeekdayOfDays(DaysFromCivil(y, m, dim));
   return dim - w;
}

long UtcAt(int y, int m, int d, int h)
{
   return DaysFromCivil(y, m, d) * 86400 + (long)h * 3600;
}

int YearOfUtc(long t)
{
   int y = 0, m = 0, d = 0;
   CivilFromDays(FloorDivL(t, 86400), y, m, d);
   return y;
}

// Ora legale UE (dal 1996): ultima domenica di marzo 01:00 UTC - ultima domenica di ottobre 01:00 UTC.
// 1981-1995: fine all'ultima domenica di settembre.
bool EuDstAtUtc(long t)
{
   int y = YearOfUtc(t);
   long start = UtcAt(y, 3, LastSundayOf(y, 3), 1);
   long stop  = (y >= 1996) ? UtcAt(y, 10, LastSundayOf(y, 10), 1) : UtcAt(y, 9, LastSundayOf(y, 9), 1);
   return t >= start && t < stop;
}

// Secondi a est di UTC per Europe/Prague; -1 = regola non modellata (prima del 1981).
int PragueOffsetSec(long t)
{
   if(YearOfUtc(t) < 1981)
      return -1;
   return EuDstAtUtc(t) ? 7200 : 3600;
}

// Ora legale USA: dal 2007 seconda domenica di marzo 07:00 UTC - prima domenica di novembre 06:00 UTC;
// 1987-2006 prima domenica di aprile - ultima domenica di ottobre.
bool UsDstAtUtc(long t)
{
   int y = YearOfUtc(t);
   long start, stop;
   if(y >= 2007)
   {
      start = UtcAt(y, 3, FirstSundayOf(y, 3) + 7, 7);
      stop  = UtcAt(y, 11, FirstSundayOf(y, 11), 6);
   }
   else
   {
      start = UtcAt(y, 4, FirstSundayOf(y, 4), 7);
      stop  = UtcAt(y, 10, LastSundayOf(y, 10), 6);
   }
   return t >= start && t < stop;
}

// Modelli dell'ora server: 0 = GMT+2/+3 ora legale USA, 1 = GMT+2/+3 ora legale UE, 2 = fisso.
long ServerOffsetModelSec(int model, long tUtc, long fixedSec)
{
   if(model == 0)
      return UsDstAtUtc(tUtc) ? 10800 : 7200;
   if(model == 1)
      return EuDstAtUtc(tUtc) ? 10800 : 7200;
   return fixedSec;
}

long ServerToUtcModel(int model, long tServer, long fixedSec)
{
   if(model != 0 && model != 1)
      return tServer - fixedSec;
   long u = tServer - 10800;
   if(ServerOffsetModelSec(model, u, fixedSec) == 10800)
      return u;
   return tServer - 7200;
}

long UtcToServerModel(int model, long tUtc, long fixedSec)
{
   return tUtc + ServerOffsetModelSec(model, tUtc, fixedSec);
}

// Data di Praga AAAAMMGG per un istante UTC; 0 = non determinabile.
long PragueDayKey(long tUtc)
{
   int off = PragueOffsetSec(tUtc);
   if(off < 0)
      return 0;
   int y = 0, m = 0, d = 0;
   CivilFromDays(FloorDivL(tUtc + off, 86400), y, m, d);
   return (long)y * 10000 + (long)m * 100 + d;
}

// Istante UTC delle 00:00 di Praga per una data AAAAMMGG; -1 = non determinabile.
// La mezzanotte locale non cade mai nell'ora del cambio (01:00 UTC di domenica).
long PragueMidnightUtc(long dayKey)
{
   int y = (int)(dayKey / 10000);
   int m = (int)((dayKey / 100) % 100);
   int d = (int)(dayKey % 100);
   long local = DaysFromCivil(y, m, d) * 86400;
   int off = PragueOffsetSec(local - 3600);
   if(off < 0)
      return -1;
   return local - off;
}

long NextPragueDayKey(long dayKey)
{
   int y = (int)(dayKey / 10000);
   int m = (int)((dayKey / 100) % 100);
   int d = (int)(dayKey % 100);
   long z = DaysFromCivil(y, m, d) + 1;
   CivilFromDays(z, y, m, d);
   return (long)y * 10000 + (long)m * 100 + d;
}

// Pavimenti ufficiali FTMO 2-Step e pavimento operativo (percentuali in forma decimale).
double OfficialDailyFloor(double B, double C)
{
   return B - 0.05 * C;
}

double OfficialTotalFloor(double C)
{
   return 0.90 * C;
}

double OperatingFloor(double B, double C, double p, double q)
{
   return MathMax(B - p * C, C * (1.0 - q));
}

// Bit 1 = soglia giornaliera operativa raggiunta, bit 2 = soglia complessiva operativa raggiunta.
int FloorBreach(double E, double B, double C, double p, double q)
{
   int r = 0;
   if(E <= B - p * C)
      r = r | 1;
   if(E <= C * (1.0 - q))
      r = r | 2;
   return r;
}

double Headroom(double E, double F, double R)
{
   return MathMax(0.0, E - F - R);
}

int QuotasLeft(int N, int used)
{
   int left = N - used;
   return left > 0 ? left : 0;
}

// Budget per trade = min(p*C/N, H/N_rimaste, T*C); 0 = salta il trade.
double TradeBudget(double C, double p, int N, int nLeft, double H, double T)
{
   if(N <= 0 || nLeft <= 0 || C <= 0)
      return 0.0;
   double b = MathMin(p * C / N, H / nLeft);
   b = MathMin(b, T * C);
   return MathMax(0.0, b);
}

// Lotti = budget / perdita totale stimata per 1 lotto, arrotondati per difetto al passo.
double LotsFromBudget(double budget, double costPerLot, double step)
{
   if(budget <= 0 || costPerLot <= 0 || step <= 0)
      return 0.0;
   double n = MathFloor(budget / costPerLot / step + 1e-9);
   if(n * step * costPerLot > budget + 1e-6)
      n = n - 1;
   if(n < 0)
      n = 0;
   return n * step;
}

// Commissione per 1 lotto e per lato. mode: 0 sconosciuta, 1 zero, 2 fissa per lotto, 3 % del controvalore.
// Restituisce -1 se sconosciuta: una tariffa sconosciuta non diventa mai zero.
double CommissionPerLotSide(int mode, double value, double notionalPerLot)
{
   if(mode == 1)
      return 0.0;
   if(mode == 2)
      return value >= 0 ? value : -1.0;
   if(mode == 3)
      return (value >= 0 && notionalPerLot > 0) ? notionalPerLot * value / 100.0 : -1.0;
   return -1.0;
}

// Perdita totale stimata per 1 lotto; -1 se una componente e' sconosciuta.
double TotalCostPerLot(double priceLoss, double slipLoss, double commOpen, double commClose, double extraFee, double swapCost)
{
   if(priceLoss <= 0 || slipLoss < 0 || commOpen < 0 || commClose < 0 || extraFee < 0 || swapCost < 0)
      return -1.0;
   return priceLoss + slipLoss + commOpen + commClose + extraFee + swapCost;
}

// Rischio residuo di una posizione aperta: profitToSL e' il P/L dal prezzo di chiusura eseguibile
// attuale fino allo SL (negativo se lo SL e' in perdita). L'equity contiene gia' il flottante,
// lo swap maturato e la commissione d'ingresso: qui si sommano solo le spese future.
double OpenPositionRisk(double profitToSL, double slipLoss, double exitComm, double futureSwap)
{
   return MathMax(0.0, -profitToSL) + MathMax(0.0, slipLoss) + MathMax(0.0, exitComm) + MathMax(0.0, futureSwap);
}

// Saldo di mezzanotte: ricostruito (saldo attuale - movimenti dopo la mezzanotte) e/o salvato.
// Esito: 0 nessun dato, 1 ricostruito, 2 salvato, 3 massimo tra due valori diversi, 4 primo giorno (C).
int ResolveMidnightBalance(bool haveStored, double stored, bool haveRebuilt, double rebuilt, double C, double &B)
{
   bool firstDay = false;
   double rb = rebuilt;
   if(haveRebuilt && rb <= 0.01)
   {
      rb = C;          // conto nato dopo la mezzanotte: FTMO usa il capitale iniziale il primo giorno
      firstDay = true;
   }
   if(haveStored && haveRebuilt)
   {
      B = MathMax(stored, rb);
      if(MathAbs(stored - rb) > 0.01)
         return 3;
      return firstDay ? 4 : 1;
   }
   if(haveRebuilt)
   {
      B = rb;
      return firstDay ? 4 : 1;
   }
   if(haveStored)
   {
      B = stored;
      return 2;
   }
   B = 0.0;
   return 0;
}

// Ticket distinti (0 ignorati): i fill parziali dello stesso ordine contano una volta sola.
int CountDistinctTickets(const ulong &t[], int n)
{
   int c = 0;
   for(int i = 0; i < n; i++)
   {
      if(t[i] == 0)
         continue;
      bool seen = false;
      for(int j = 0; j < i; j++)
      {
         if(t[j] == t[i])
         {
            seen = true;
            break;
         }
      }
      if(!seen)
         c++;
   }
   return c;
}

// Notti di swap tra apertura e chiusura (ora server, rollover a mezzanotte server).
// tripleDow = giorno con swap triplo (0 = domenica ... 6 = sabato); notti di sabato e domenica = 0.
int SwapNights(long tOpenServer, long tCloseServer, int tripleDow)
{
   int nights = 0;
   long mid = (FloorDivL(tOpenServer, 86400) + 1) * 86400;
   while(mid <= tCloseServer)
   {
      int dow = WeekdayOfDays(FloorDivL(mid - 1, 86400));
      if(dow == tripleDow)
         nights += 3;
      else if(dow != 6 && dow != 0)
         nights += 1;
      mid += 86400;
   }
   return nights;
}

// Stato rispetto a un evento FTMO (tutti gli istanti in ora server, secondi):
// 0 libero, 1 nessun nuovo ingresso, 2 chiudi e cancella ora, 3 dentro la finestra ufficiale +-2 min.
int FtmoNewsPhase(long now, long tEvent, int leadMin, int guardMin)
{
   long offStart  = tEvent - 120;
   long offEnd    = tEvent + 120;
   long closeFrom = offStart - (long)leadMin * 60;
   long entryFrom = closeFrom - (long)guardMin * 60;
   if(now >= offStart && now <= offEnd)
      return 3;
   if(now >= closeFrom && now < offStart)
      return 2;
   if(now >= entryFrom && now < closeFrom)
      return 1;
   if(now > offEnd && now <= offEnd + 60)
      return 1;
   return 0;
}

//==PURE-END==

//+------------------------------------------------------------------+
//| Ciclo di vita                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   gTester = (MQLInfoInteger(MQL_TESTER) != 0);

   string bad = "";
   if(InpInitialCapital <= 0)                             bad += " C<=0;";
   if(InpDailyPct <= 0 || InpDailyPct > 5.0)              bad += " p fuori da (0, 5];";
   if(InpTotalPct <= 0 || InpTotalPct > 10.0)             bad += " q fuori da (0, 10];";
   if(InpDailyQuotas < 1)                                 bad += " N < 1;";
   if(InpMaxTradePct <= 0 || InpMaxTradePct > 5.0)        bad += " T fuori da (0, 5];";
   if(InpSL_ATR <= 0)                                     bad += " SL_ATR <= 0;";
   if(InpRangeStartHour < 0 || InpRangeEndHour > 24 || InpRangeStartHour >= InpRangeEndHour) bad += " range orario;";
   if(InpSlippagePts < 0 || InpDeviationPts < 0)          bad += " slippage o deviazione negativi;";
   if(InpCommMode != COMM_UNKNOWN && InpCommMode != COMM_ZERO && InpCommValue < 0) bad += " commissione negativa;";
   if(InpExtraFeeLot < 0)                                 bad += " fee extra negativa;";
   if(InpServerTZ == TZ_FIXED && (InpServerFixedHours < -12 || InpServerFixedHours > 14)) bad += " offset fisso;";
   if(InpFtmoLeadMin < 0 || InpFtmoEntryGuardMin < 0 || InpBreakCloseMin < 0) bad += " anticipi negativi;";
   if(bad != "")
   {
      Print("Parametri non validi:", bad);
      return INIT_PARAMETERS_INCORRECT;
   }

   if(!gTester && AnotherCopyRunning())
   {
      Alert(PFX, " ", _Symbol, ": un'altra copia di questo EA e' gia' attiva su un grafico ", _Symbol, " - ne resta una sola");
      return INIT_FAILED;
   }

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
      Print("Creazione indicatori non riuscita: ", GetLastError());
      return INIT_FAILED;
   }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDeviationPts);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetAsyncMode(false);

   gLogin      = AccountInfoInteger(ACCOUNT_LOGIN);
   gServer     = AccountInfoString(ACCOUNT_SERVER);
   gStateFlags = gTester ? 0 : FILE_COMMON;
   gStateFile  = StateFileName();
   if(gTester)
      FileDelete(gStateFile, gStateFlags);   // ogni test parte da uno stato pulito
   StateLoad();

   if(InpResetTotalBlock != "")
   {
      if(InpResetTotalBlock == "RESET-" + IntegerToString(gLogin) && gTotalBlock)
      {
         gTotalBlock     = false;
         gTotalBlockInfo = "";
         StateSave();
         Print("Blocco complessivo rimosso manualmente (", InpResetTotalBlock, "). Ricorda di riportare il campo a vuoto.");
      }
      else if(gTotalBlock)
         Print("Codice di sblocco non valido: serve RESET-", gLogin, ". Il blocco complessivo resta attivo.");
   }

   MathSrand((uint)GetTickCount());
   PrintConfiguration();
   ReportPositionsAtStart();
   GuardCheck("avvio");          // fuso, giorno FTMO e B prima di convertire gli orari degli eventi
   LoadFtmoEvents(true);
   EventSetTimer(1);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   LockRelease();
   Comment("");
   IndicatorRelease(hTrend);
   IndicatorRelease(hRSI);
   IndicatorRelease(hATR);
   IndicatorRelease(hATRD1);
   IndicatorRelease(hEmaH1);
   IndicatorRelease(hEmaD1);
   IndicatorRelease(hAdxH1);
   if(CountPositions() > 0)
      Print("EA fermato (motivo ", reason, "): la posizione aperta mantiene lo SL sul server");
}

double OnTester()
{
   double trades = TesterStatistics(STAT_TRADES);
   double profit = TesterStatistics(STAT_PROFIT);
   double pf     = TesterStatistics(STAT_PROFIT_FACTOR);
   if(trades < 150 || profit <= 0 || pf < 1.1)
      return 0;
   return TesterStatistics(STAT_RECOVERY_FACTOR);
}

void OnTimer()
{
   gRiskTime = TimeCurrent();
   ComputeRiskSnapshot(gRisk);   // rischio aperto del conto, ogni secondo (pannello e sospensione)
   GuardCheck("timer");
   ReconcileReservations();
   if(!gTester)
   {
      RefreshCalendarLive();
      NewsExportIfStale();
      if(TimeLocal() - gFtmoLoadTime >= 3600)
         LoadFtmoEvents(false);
   }
   NewsBlackout();
   UpdatePanel();
}

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD)
      return;
   GuardCheck("transazione");
   if(trans.deal > 0 && HistoryDealSelect(trans.deal))
   {
      long   entry = HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
      ulong  magic = (ulong)HistoryDealGetInteger(trans.deal, DEAL_MAGIC);
      string sym   = HistoryDealGetString(trans.deal, DEAL_SYMBOL);
      if(magic == InpMagic && sym == _Symbol && (entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY))
      {
         double pl = HistoryDealGetDouble(trans.deal, DEAL_PROFIT) + HistoryDealGetDouble(trans.deal, DEAL_SWAP)
                   + HistoryDealGetDouble(trans.deal, DEAL_COMMISSION) + HistoryDealGetDouble(trans.deal, DEAL_FEE);
         long why = HistoryDealGetInteger(trans.deal, DEAL_REASON);
         string how = why == DEAL_REASON_SL ? "SL" : why == DEAL_REASON_TP ? "TP" : "chiusura";
         Notify(StringFormat("%s %s @ %s | P/L %.2f %s", how, HistoryDealGetInteger(trans.deal, DEAL_TYPE) == DEAL_TYPE_SELL ? "BUY" : "SELL",
                             DoubleToString(HistoryDealGetDouble(trans.deal, DEAL_PRICE), _Digits), pl, AccountInfoString(ACCOUNT_CURRENCY)));
         if(pl < 0 && InpLossCooldownMin > 0)
         {
            gCooldownUntil = (datetime)((long)TimeCurrent() + (long)InpLossCooldownMin * 60);
            StateSave();
         }
      }
   }
   ReconcileReservations();
}

//+------------------------------------------------------------------+
//| OnTick: guardia, uscite originali e FTMO, segnale su barra chiusa |
//+------------------------------------------------------------------+
void OnTick()
{
   GuardCheck("tick");
   ReconcileReservations();
   ManagePositions();
   NewsBlackout();

   if(HandleExits())
      return;

   if(!IsNewBar())
      return;
   if(CountPositions() > 0)
      return;

   int signal = GetSignal();
   if(signal == 0)
      return;
   string side = signal > 0 ? "BUY" : "SELL";
   if((signal > 0 && !InpAllowBuy) || (signal < 0 && !InpAllowSell))
      return;

   long sigKey = (long)iTime(_Symbol, InpTF, 1);
   if(sigKey <= gLastSignalKey || SignalAlreadyTraded(sigKey))
   {
      Print("Segnale ", side, " della barra ", TimeToString((datetime)sigKey), " gia' gestito: nessun doppio ingresso");
      return;
   }

   string block = BlockReason();
   if(block != "")
   {
      Print("Segnale ", side, " saltato: ", block);
      return;
   }

   double atr[];
   if(!GetBuf(hATR, atr))
      return;
   double a = atr[0];
   if(a <= 0 || (InpMinATR > 0 && a < InpMinATR))
      return;

   if(InpMinConfidence > 0)
   {
      int score = ConfidenceScore(signal);
      if(score < InpMinConfidence)
      {
         PrintFormat("Segnale %s saltato: punteggio %d/4 (minimo %d)", side, score, InpMinConfidence);
         return;
      }
   }
   TryEnter(signal, a, sigKey, 0);
}

//+------------------------------------------------------------------+
//| Fusi orari: ora server (segnale) e Europe/Prague (giorno FTMO)   |
//+------------------------------------------------------------------+
long FixedOffsetSec()
{
   return (long)InpServerFixedHours * 3600;
}

long ServerNow()
{
   return gTester ? (long)TimeCurrent() : (long)MathMax((double)TimeTradeServer(), (double)TimeCurrent());
}

// Istante UTC per l'ora server attuale. false = fuso non affidabile (causa in why).
bool ResolveUtc(long nowServer, long &utc, string &why)
{
   why = "";
   if(gTester)
   {
      if(InpServerTZ == TZ_LIVE_MEASURED)
      {
         why = "nel tester l'offset misurato non esiste (TimeGMT = ora simulata): scegli un modello di ora server";
         return false;
      }
      utc = ServerToUtcModel((int)InpServerTZ, nowServer, FixedOffsetSec());
      return true;
   }
   long measured = (long)(TimeTradeServer() - TimeGMT());
   measured = (long)MathRound(measured / 900.0) * 900;
   if(InpServerTZ == TZ_LIVE_MEASURED)
   {
      utc = nowServer - measured;
      return true;
   }
   long modelUtc = ServerToUtcModel((int)InpServerTZ, nowServer, FixedOffsetSec());
   long modelOff = nowServer - modelUtc;
   if(modelOff != measured)
   {
      why = StringFormat("offset del server misurato %+.2f h, modello %+.2f h (controlla il modello e l'orologio della VPS)",
                         measured / 3600.0, modelOff / 3600.0);
      return false;
   }
   utc = modelUtc;
   return true;
}

// Ora server corrispondente a un istante UTC.
datetime UtcToServer(long utc)
{
   if(InpServerTZ == TZ_LIVE_MEASURED)
      return (datetime)(utc + gServerOffset);
   return (datetime)UtcToServerModel((int)InpServerTZ, utc, FixedOffsetSec());
}

datetime PragueMidnightServer(long dayKey)
{
   long u = PragueMidnightUtc(dayKey);
   if(u < 0)
      return 0;
   return UtcToServer(u);
}

//+------------------------------------------------------------------+
//| Guardia FTMO: tick, timer e transazioni                          |
//+------------------------------------------------------------------+
void GuardCheck(string source)
{
   string susp = "";
   long nowServer = ServerNow();
   long utc = 0;
   string tzWhy = "";
   gTzOk = ResolveUtc(nowServer, utc, tzWhy);
   if(!gTzOk)
      susp = "fuso orario non affidabile: " + tzWhy;
   else
   {
      gNowUtc = utc;
      gServerOffset = nowServer - utc;
      long key = PragueDayKey(utc);
      if(key == 0)
         susp = "giorno di Praga non determinabile per questa data";
      else if(key != gDayKey)
         RollFtmoDay(key, "nuovo giorno FTMO");
      else if(!gBValid && TimeLocal() >= gBRetryAt)
         RollFtmoDay(key, "nuovo tentativo");
      else if(gBRecheckAt > 0 && TimeLocal() >= gBRecheckAt)
      {
         gBRecheckAt = 0;
         RollFtmoDay(key, "verifica dopo l'avvio");
      }
   }
   if(susp == "" && !gBValid)
      susp = "saldo delle 00:00 di Praga non disponibile (storico o conto non pronti)";
   if(susp == "" && !gTester && TerminalInfoInteger(TERMINAL_CONNECTED) == 0)
      susp = "terminale non connesso al server";

   double E = AccountInfoDouble(ACCOUNT_EQUITY);
   if(susp == "" && E <= 0)
      susp = "equity non disponibile";
   if(susp == "" && gRiskTime > 0 && !gRisk.ok)
      susp = "rischio aperto non determinabile: " + gRisk.why;

   if(E > 0)
   {
      double C = InpInitialCapital, p = InpDailyPct / 100.0, q = InpTotalPct / 100.0;
      int br = gBValid ? FloorBreach(E, gB, C, p, q) : (E <= C * (1.0 - q) ? 2 : 0);
      if(br != 0)
         TriggerBlock(br, E);
   }
   if((gTotalBlock || (gDayKey > 0 && gDailyBlockDay == gDayKey)) && source != "avvio")
      EnforceBlock();            // le uscite partono dal primo tick o timer, non da OnInit

   SetSuspend(susp);
}

void SetSuspend(string why)
{
   gSuspend = why;
   if(why != gLastSuspendLogged)
   {
      if(why != "")
         Print("Nuovi ingressi sospesi: ", why);
      else if(gLastSuspendLogged != "")
         Print("Condizioni di dati e fuso di nuovo affidabili: ingressi consentiti dalla guardia FTMO");
      gLastSuspendLogged = why;
   }
}

// Nuovo giorno FTMO (o riavvio): B = saldo attuale - movimenti di saldo dopo le 00:00 di Praga,
// riconciliato con il valore salvato per lo stesso giorno.
void RollFtmoDay(long key, string why)
{
   datetime midServer = PragueMidnightServer(key);
   double sum = 0;
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   bool haveRebuilt = midServer > 0 && bal > 0 && SumBalanceChangesSince(midServer, sum);
   double rebuilt = bal - sum;
   bool haveStored = (gStoredDayKey == key && gStoredB > 0);
   double B = 0;
   int src = ResolveMidnightBalance(haveStored, gStoredB, haveRebuilt, rebuilt, InpInitialCapital, B);

   bool dayChanged = (key != gDayKey);
   gDayKey = key;
   if(src == 0)
   {
      gBValid   = false;
      gBRetryAt = (datetime)((long)TimeLocal() + 5);
      PrintFormat("Giorno FTMO %I64d (%s): saldo di mezzanotte non ricostruibile, nuovi ingressi sospesi", key, why);
      return;
   }
   string srcText = src == 1 ? "ricostruito dallo storico" : src == 2 ? "valore salvato (storico non disponibile)"
                  : src == 3 ? StringFormat("massimo tra salvato %.2f e ricostruito %.2f", gStoredB, haveRebuilt ? (rebuilt <= 0.01 ? InpInitialCapital : rebuilt) : 0.0)
                  : "primo giorno: capitale iniziale";
   bool changed = !gBValid || MathAbs(B - gB) > 0.005 || dayChanged;
   gB       = B;
   gBValid  = true;
   gBSource = srcText;
   gStoredDayKey = key;
   gStoredB      = B;
   if(dayChanged && gFillsDay != key)
   {
      gFillsDay   = key;
      gFillsCount = 0;
   }
   if(gBRecheckAt == 0 && why == "nuovo giorno FTMO" && !gTester)
      gBRecheckAt = (datetime)((long)TimeLocal() + 30);   // seconda lettura dopo la sincronizzazione dello storico
   StateSave();
   if(changed)
   {
      double C = InpInitialCapital;
      PrintFormat("Giorno FTMO %I64d (Praga) da %s ora server | B = %.2f (%s) | pavimento ufficiale giornaliero %.2f, complessivo %.2f | operativo F = %.2f | %s",
                  key, TimeToString(midServer, TIME_DATE | TIME_MINUTES), B, srcText, OfficialDailyFloor(B, C), OfficialTotalFloor(C),
                  OperatingFloor(B, C, InpDailyPct / 100.0, InpTotalPct / 100.0), why);
      if(gDailyBlockDay != 0 && gDailyBlockDay != key)
         Print("Blocco giornaliero del giorno ", gDailyBlockDay, " scaduto con il nuovo giorno FTMO");
   }
}

bool SumBalanceChangesSince(datetime fromServer, double &sum)
{
   sum = 0;
   datetime to = (datetime)(ServerNow() + SECS_DAY);
   if(!HistorySelect(fromServer, to))
      return false;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0)
         continue;
      if((datetime)HistoryDealGetInteger(d, DEAL_TIME) < fromServer)
         continue;
      if(HistoryDealGetInteger(d, DEAL_TYPE) == DEAL_TYPE_CREDIT)
         continue;   // il credito non e' saldo
      sum += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP)
           + HistoryDealGetDouble(d, DEAL_COMMISSION) + HistoryDealGetDouble(d, DEAL_FEE);
   }
   return true;
}

// Soglia operativa raggiunta: prima si bloccano gli ingressi (stato salvato), poi partono le uscite.
void TriggerBlock(int br, double E)
{
   bool changed = false;
   double C = InpInitialCapital;
   if((br & 2) != 0 && !gTotalBlock)
   {
      gTotalBlock     = true;
      gTotalBlockInfo = StringFormat("%s E=%.2f <= %.2f", TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), E, C * (1.0 - InpTotalPct / 100.0));
      changed = true;
      Notify(StringFormat("BLOCCO COMPLESSIVO: equity %.2f ha raggiunto il pavimento operativo %.2f (q = %.1f%%). Ingressi bloccati in modo persistente.",
                          E, C * (1.0 - InpTotalPct / 100.0), InpTotalPct), true);
   }
   if((br & 1) != 0 && gDayKey > 0 && gDailyBlockDay != gDayKey)
   {
      gDailyBlockDay = gDayKey;
      changed = true;
      Notify(StringFormat("BLOCCO GIORNALIERO: equity %.2f ha raggiunto %.2f (B %.2f - p %.1f%% di C). Ingressi bloccati fino alle 00:00 di Praga.",
                          E, gB - InpDailyPct / 100.0 * C, gB, InpDailyPct), true);
   }
   if(changed)
   {
      StateSave();
      RiskSnapshot s;
      ComputeRiskSnapshot(s);
      PrintFormat("Esposizione degli altri sistemi al blocco: %d posizioni, %d pendenti, %.2f lotti, rischio fino agli SL %.2f %s%s",
                  s.otherPositions, s.otherOrders, s.otherLots, s.otherRisk, AccountInfoString(ACCOUNT_CURRENCY),
                  InpLiquidateAccount ? " - liquidazione dell'intero conto ATTIVA" : " - non toccata (liquidazione del conto disattivata)");
   }
}

void EnforceBlock()
{
   if(InpPhase == PHASE_FUNDED_STANDARD && FtmoNewsPhaseNow((long)TimeCurrent()) == 3)
   {
      LogOnce("blocknews", "Uscite del blocco rinviate: finestra news FTMO ufficiale in corso (gli SL restano sul server)");
      return;
   }
   if(InpCloseOwnOnBlock || InpLiquidateAccount)
   {
      DeleteOwnPendings("blocco FTMO");
      if(CountPositions() > 0)
         CloseAllOwn("blocco FTMO");
   }
   if(InpLiquidateAccount)
      LiquidateAccount();
}

void LiquidateAccount()
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0)
         continue;
      ENUM_ORDER_TYPE ot = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(ot == ORDER_TYPE_BUY || ot == ORDER_TYPE_SELL || ot == ORDER_TYPE_CLOSE_BY)
         continue;
      if(!trade.OrderDelete(t))
         LogOnce("liqo" + IntegerToString((long)t), StringFormat("Liquidazione: cancellazione ordine #%I64u non riuscita: %u", t, trade.ResultRetcode()));
   }
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t > 0)
         ClosePosition(t, "liquidazione del conto");
   }
}

//+------------------------------------------------------------------+
//| Stato persistente per conto e server                             |
//+------------------------------------------------------------------+
string StateFileName()
{
   string srv = gServer;
   StringReplace(srv, " ", "_");
   StringReplace(srv, "/", "_");
   StringReplace(srv, "\\", "_");
   StringReplace(srv, ":", "_");
   StringReplace(srv, ".", "_");
   return StringFormat("%s_state_%I64d_%s%s.txt", PFX, gLogin, srv, gTester ? "_tester" : "");
}

void StateSave()
{
   string tmp = gStateFile + ".tmp";
   int f = FileOpen(tmp, FILE_WRITE | FILE_TXT | FILE_ANSI | gStateFlags);
   if(f == INVALID_HANDLE)
   {
      LogOnce("statew", "Stato non salvabile (" + tmp + "): errore " + IntegerToString(GetLastError()));
      return;
   }
   string info = gTotalBlockInfo;
   StringReplace(info, "\n", " ");
   StringReplace(info, "=", ":");
   FileWriteString(f, "version=1\n");
   FileWriteString(f, "login=" + IntegerToString(gLogin) + "\n");
   FileWriteString(f, "server=" + gServer + "\n");
   FileWriteString(f, "day_key=" + IntegerToString(gStoredDayKey) + "\n");
   FileWriteString(f, "B=" + DoubleToString(gStoredB, 2) + "\n");
   FileWriteString(f, "daily_block_day=" + IntegerToString(gDailyBlockDay) + "\n");
   FileWriteString(f, gTotalBlock ? "total_block=1\n" : "total_block=0\n");
   FileWriteString(f, "total_block_info=" + info + "\n");
   FileWriteString(f, "fills_day=" + IntegerToString(gFillsDay) + "\n");
   FileWriteString(f, "fills_count=" + IntegerToString(gFillsCount) + "\n");
   FileWriteString(f, "own_day=" + IntegerToString(gOwnDay) + "\n");
   FileWriteString(f, "own_count=" + IntegerToString(gOwnCount) + "\n");
   FileWriteString(f, "last_signal_key=" + IntegerToString(gLastSignalKey) + "\n");
   FileWriteString(f, "cooldown_until=" + IntegerToString((long)gCooldownUntil) + "\n");
   FileWriteString(f, "saved_local=" + TimeToString(TimeLocal(), TIME_DATE | TIME_SECONDS) + "\n");
   FileClose(f);
   if(!FileMove(tmp, gStateFlags, gStateFile, gStateFlags | FILE_REWRITE))
      LogOnce("statem", "Stato non aggiornato (" + gStateFile + "): errore " + IntegerToString(GetLastError()));
}

void StateLoad()
{
   if(!FileIsExist(gStateFile, gStateFlags))
   {
      Print("Nessuno stato salvato per il conto ", gLogin, " su ", gServer, ": parto da zero");
      return;
   }
   int f = FileOpen(gStateFile, FILE_READ | FILE_TXT | FILE_ANSI | FILE_SHARE_READ | gStateFlags);
   if(f == INVALID_HANDLE)
   {
      Print("Stato non leggibile (", gStateFile, "): errore ", GetLastError(), " - per prudenza resta valido solo lo storico");
      return;
   }
   string login = "", server = "";
   long dayKey = 0, dailyBlock = 0, fillsDay = 0, ownDay = 0, lastSig = 0, cool = 0;
   int fillsCount = 0, ownCount = 0;
   double b = 0;
   bool total = false;
   string totalInfo = "";
   while(!FileIsEnding(f))
   {
      string line = FileReadString(f);
      int eq = StringFind(line, "=");
      if(eq <= 0)
         continue;
      string k = StringSubstr(line, 0, eq);
      string v = StringSubstr(line, eq + 1);
      if(k == "login")                 login = v;
      else if(k == "server")           server = v;
      else if(k == "day_key")          dayKey = StringToInteger(v);
      else if(k == "B")                b = StringToDouble(v);
      else if(k == "daily_block_day")  dailyBlock = StringToInteger(v);
      else if(k == "total_block")      total = (v == "1");
      else if(k == "total_block_info") totalInfo = v;
      else if(k == "fills_day")        fillsDay = StringToInteger(v);
      else if(k == "fills_count")      fillsCount = (int)StringToInteger(v);
      else if(k == "own_day")          ownDay = StringToInteger(v);
      else if(k == "own_count")        ownCount = (int)StringToInteger(v);
      else if(k == "last_signal_key")  lastSig = StringToInteger(v);
      else if(k == "cooldown_until")   cool = StringToInteger(v);
   }
   FileClose(f);
   if(login != IntegerToString(gLogin) || server != gServer)
   {
      Print("Stato salvato di un altro conto o server (", login, "@", server, "): ignorato");
      return;
   }
   gStoredDayKey   = dayKey;
   gStoredB        = b;
   gDailyBlockDay  = dailyBlock;
   gTotalBlock     = total;
   gTotalBlockInfo = totalInfo;
   gFillsDay       = fillsDay;
   gFillsCount     = fillsCount;
   gOwnDay         = ownDay;
   gOwnCount       = ownCount;
   gLastSignalKey  = lastSig;
   gCooldownUntil  = (datetime)cool;
   PrintFormat("Stato ripreso: giorno FTMO %I64d, B %.2f, blocco giornaliero %I64d, blocco complessivo %s, ultimo segnale %s",
               dayKey, b, dailyBlock, total ? "SI (" + totalInfo + ")" : "no", lastSig > 0 ? TimeToString((datetime)lastSig) : "-");
}

//+------------------------------------------------------------------+
//| Valori monetari per simbolo                                      |
//+------------------------------------------------------------------+
// Valore (valuta del conto) di uno spostamento sfavorevole di dist dal prezzo from; -1 = non calcolabile.
double AdverseMoveValue(string sym, bool isBuy, double vol, double from, double dist)
{
   if(dist <= 0 || vol <= 0)
      return 0.0;
   double to = isBuy ? from - dist : from + dist;
   double prof = 0;
   if(!OrderCalcProfit(isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, sym, vol, from, to, prof))
      return -1.0;
   return MathAbs(prof);
}

// Controvalore di 1 lotto al prezzo dato, in valuta del conto (prezzo x valore di 1 unita' di prezzo); 0 = non calcolabile.
double NotionalPerLot(string sym, double price)
{
   if(price <= 0)
      return 0.0;
   double tick = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0)
      tick = SymbolInfoDouble(sym, SYMBOL_POINT);
   if(tick <= 0)
      return 0.0;
   double d = tick * 1000.0;
   double prof = 0;
   if(!OrderCalcProfit(ORDER_TYPE_BUY, sym, 1.0, price, price + d, prof) || prof <= 0)
      return 0.0;
   return price * prof / d;
}

string CommModeText()
{
   switch(InpCommMode)
   {
      case COMM_ZERO:         return "zero";
      case COMM_PER_LOT_SIDE: return StringFormat("%.2f per lotto e lato", InpCommValue);
      case COMM_PCT_NOTIONAL: return StringFormat("%.4f%% del controvalore per lato", InpCommValue);
      default:                break;
   }
   return "sconosciuta";
}

string Money(double v)
{
   return v < 0 ? "sconosciuta" : DoubleToString(v, 2);
}

// Commissione media per lotto e lato dagli ingressi recenti di un altro simbolo (cache 1 ora); -1 = nessun dato.
string   gCcSym[];
double   gCcVal[];
datetime gCcTime[];

double HistoryCommPerLotSide(string sym)
{
   int n = ArraySize(gCcSym);
   for(int i = 0; i < n; i++)
      if(gCcSym[i] == sym && TimeLocal() - gCcTime[i] < 3600)
         return gCcVal[i];
   double comm = 0, vol = 0;
   datetime now = (datetime)ServerNow();
   if(HistorySelect((datetime)((long)now - (long)90 * SECS_DAY), (datetime)((long)now + SECS_DAY)))
   {
      int nd = HistoryDealsTotal();
      for(int i = nd - 1; i >= 0 && vol < 50; i--)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0 || HistoryDealGetString(d, DEAL_SYMBOL) != sym)
            continue;
         long e = HistoryDealGetInteger(d, DEAL_ENTRY);
         if(e != DEAL_ENTRY_IN && e != DEAL_ENTRY_INOUT)
            continue;
         comm += MathAbs(HistoryDealGetDouble(d, DEAL_COMMISSION));
         vol  += HistoryDealGetDouble(d, DEAL_VOLUME);
      }
   }
   double v = vol > 0 ? comm / vol : -1.0;
   int k = -1;
   for(int i = 0; i < n; i++)
      if(gCcSym[i] == sym)
         k = i;
   if(k < 0)
   {
      k = n;
      ArrayResize(gCcSym, n + 1);
      ArrayResize(gCcVal, n + 1);
      ArrayResize(gCcTime, n + 1);
   }
   gCcSym[k]  = sym;
   gCcVal[k]  = v;
   gCcTime[k] = TimeLocal();
   return v;
}

// Commissione per lotto e per lato di un simbolo al prezzo dato; -1 = sconosciuta.
double CommPerLotSideFor(string sym, double price)
{
   if(sym == _Symbol)
      return CommissionPerLotSide((int)InpCommMode, InpCommValue, NotionalPerLot(sym, price));
   double h = HistoryCommPerLotSide(sym);
   if(h >= 0)
      return h;
   return InpOtherCommLotSide >= 0 ? InpOtherCommLotSide : -1.0;
}

// Commissione d'ingresso per lotto di una posizione (dalle sue operazioni IN, cache); -1 = non trovata.
long   gEcId[];
double gEcVal[];

double EntryCommPerLot(long ident)
{
   int n = ArraySize(gEcId);
   for(int i = 0; i < n; i++)
      if(gEcId[i] == ident)
         return gEcVal[i];
   if(!HistorySelectByPosition(ident))
      return -1.0;
   double comm = 0, vol = 0;
   int nd = HistoryDealsTotal();
   for(int i = 0; i < nd; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0)
         continue;
      long e = HistoryDealGetInteger(d, DEAL_ENTRY);
      if(e != DEAL_ENTRY_IN && e != DEAL_ENTRY_INOUT)
         continue;
      comm += MathAbs(HistoryDealGetDouble(d, DEAL_COMMISSION));
      vol  += HistoryDealGetDouble(d, DEAL_VOLUME);
   }
   if(vol <= 0)
      return -1.0;
   double v = comm / vol;
   if(n >= 256)
   {
      ArrayResize(gEcId, 0);
      ArrayResize(gEcVal, 0);
      n = 0;
   }
   ArrayResize(gEcId, n + 1);
   ArrayResize(gEcVal, n + 1);
   gEcId[n]  = ident;
   gEcVal[n] = v;
   return v;
}

// Commissione di chiusura futura di una posizione: modello del simbolo e/o specchio dell'ingresso; -1 = sconosciuta.
double ExitCommEstimate(string sym, long ident, double vol, double sl)
{
   double model  = (sym == _Symbol) ? CommissionPerLotSide((int)InpCommMode, InpCommValue, NotionalPerLot(sym, sl)) : -1.0;
   double mirror = EntryCommPerLot(ident);
   double per = MathMax(model, mirror);
   if(per < 0 && sym != _Symbol && InpOtherCommLotSide >= 0)
      per = InpOtherCommLotSide;
   return per < 0 ? -1.0 : per * vol;
}

// Costo di swap per lotto e per notte (>= 0); -1 = non calcolabile.
double SwapCostPerLotNight(string sym, bool isBuy, double price)
{
   long   mode = SymbolInfoInteger(sym, SYMBOL_SWAP_MODE);
   double rate = SymbolInfoDouble(sym, isBuy ? SYMBOL_SWAP_LONG : SYMBOL_SWAP_SHORT);
   double val = 0;
   bool known = true;
   if(mode == SYMBOL_SWAP_MODE_DISABLED)
      val = 0;
   else if(mode == SYMBOL_SWAP_MODE_POINTS)
   {
      double v = AdverseMoveValue(sym, true, 1.0, price, SymbolInfoDouble(sym, SYMBOL_POINT));
      if(v < 0)
         known = false;
      else
         val = rate * v;
   }
   else if(mode == SYMBOL_SWAP_MODE_CURRENCY_DEPOSIT)
      val = rate;
   else if(mode == SYMBOL_SWAP_MODE_INTEREST_CURRENT || mode == SYMBOL_SWAP_MODE_INTEREST_OPEN)
   {
      double nn = NotionalPerLot(sym, price);
      if(nn <= 0)
         known = false;
      else
         val = nn * rate / 100.0 / 360.0;
   }
   else
      known = false;
   if(!known)
      return InpSwapFallbackLot >= 0 ? InpSwapFallbackLot : -1.0;
   return MathMax(0.0, -val);
}

// Notti di swap previste per una posizione di questo EA aperta ora (0 se chiude prima del rollover).
int ExpectedNightsOwn(datetime now)
{
   int triple = (int)SymbolInfoInteger(_Symbol, SYMBOL_SWAP_ROLLOVER3DAYS);
   datetime closeT = CloseDeadline();
   if(closeT < now)
      closeT = now;
   return SwapNights((long)now, (long)closeT, triple);
}

// Spese per 1 lotto di un nuovo trade (BUY ad Ask, SELL a Bid) fino allo SL tecnico.
bool ComputeCostPerLot(bool isBuy, double entry, double sl, CostInfo &ci)
{
   ZeroMemory(ci);
   double prof = 0;
   if(!OrderCalcProfit(isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, 1.0, entry, sl, prof))
   {
      ci.total = -1;
      ci.note  = "OrderCalcProfit non disponibile (errore " + IntegerToString(GetLastError()) + ")";
      return false;
   }
   ci.priceLoss = MathMax(0.0, -prof);
   ci.slipLoss  = AdverseMoveValue(_Symbol, isBuy, 1.0, sl, (InpSlippagePts + InpDeviationPts) * _Point);
   ci.commOpen  = CommissionPerLotSide((int)InpCommMode, InpCommValue, NotionalPerLot(_Symbol, entry));
   ci.commClose = CommissionPerLotSide((int)InpCommMode, InpCommValue, NotionalPerLot(_Symbol, sl));
   ci.extraFee  = InpExtraFeeLot;
   int nights = ExpectedNightsOwn(TimeCurrent());
   if(nights == 0)
      ci.swap = 0;
   else
   {
      double per = SwapCostPerLotNight(_Symbol, isBuy, entry);
      ci.swap = per < 0 ? -1.0 : per * nights;
   }
   ci.total = TotalCostPerLot(ci.priceLoss, ci.slipLoss, ci.commOpen, ci.commClose, ci.extraFee, ci.swap);
   ci.note = StringFormat("prezzo->SL %.2f + slippage %s (%d+%d pt) + commissione apertura %s + chiusura %s [%s] + fee %.2f + swap %s (%d notti) = %s %s per lotto",
                          ci.priceLoss, Money(ci.slipLoss), InpSlippagePts, InpDeviationPts, Money(ci.commOpen), Money(ci.commClose),
                          CommModeText(), ci.extraFee, Money(ci.swap), nights,
                          ci.total > 0 ? DoubleToString(ci.total, 2) : "NON DETERMINABILE", AccountInfoString(ACCOUNT_CURRENCY));
   return ci.total > 0;
}

//+------------------------------------------------------------------+
//| Rischio aperto R dell'intero conto (tutti i simboli e magic)     |
//+------------------------------------------------------------------+
void RiskFail(RiskSnapshot &s, string why)
{
   if(s.ok)
      s.why = why;
   s.ok = false;
}

bool ComputeRiskSnapshot(RiskSnapshot &s)
{
   ZeroMemory(s);
   s.ok = true;
   datetime now = TimeCurrent();

   // Posizioni: dal prezzo di chiusura eseguibile attuale allo SL, piu' le sole spese future.
   int np = PositionsTotal();
   for(int i = 0; i < np; i++)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0)
      {
         RiskFail(s, "posizione non leggibile");
         continue;
      }
      string   sym    = PositionGetString(POSITION_SYMBOL);
      bool     isBuy  = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
      double   vol    = PositionGetDouble(POSITION_VOLUME);
      double   sl     = PositionGetDouble(POSITION_SL);
      ulong    magic  = (ulong)PositionGetInteger(POSITION_MAGIC);
      long     ident  = PositionGetInteger(POSITION_IDENTIFIER);
      bool     own    = (sym == _Symbol && magic == InpMagic);
      if(sl <= 0)
      {
         RiskFail(s, StringFormat("posizione #%I64u %s senza SL", tk, sym));
         if(!own) { s.otherPositions++; s.otherLots += vol; }
         continue;
      }
      double px = isBuy ? SymbolInfoDouble(sym, SYMBOL_BID) : SymbolInfoDouble(sym, SYMBOL_ASK);
      double prof = 0;
      if(px <= 0 || !OrderCalcProfit(isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, sym, vol, px, sl, prof))
      {
         RiskFail(s, StringFormat("rischio di #%I64u %s non calcolabile", tk, sym));
         continue;
      }
      double pt   = SymbolInfoDouble(sym, SYMBOL_POINT);
      double slip = AdverseMoveValue(sym, isBuy, vol, sl, (own ? InpSlippagePts : InpOtherSlippagePts) * pt);
      double exitComm = ExitCommEstimate(sym, ident, vol, sl);
      if(slip < 0 || exitComm < 0)
      {
         RiskFail(s, StringFormat("spese future di #%I64u %s non determinabili", tk, sym));
         continue;
      }
      int triple = (int)SymbolInfoInteger(sym, SYMBOL_SWAP_ROLLOVER3DAYS);
      int nights = own ? ExpectedNightsOwn(now) : SwapNights((long)now, (long)now + SECS_DAY, triple);
      double swapCost = 0;
      if(nights > 0)
      {
         double per = SwapCostPerLotNight(sym, isBuy, px);
         if(per < 0)
         {
            if(own)
            {
               RiskFail(s, "swap futuro della posizione di questo EA non determinabile");
               continue;
            }
            per = 0;   // altri sistemi: swap non calcolabile, segnalato nel pannello
         }
         swapCost = per * nights * vol;
      }
      double r = OpenPositionRisk(prof, slip, exitComm, swapCost);
      s.R += r;
      if(own)
         s.ownRisk += r;
      else
      {
         s.otherRisk += r;
         s.otherPositions++;
         s.otherLots += vol;
      }
   }

   // Ordini pendenti e ordini a mercato in transito: dall'ingresso previsto allo SL, con entrambe le commissioni.
   int no = OrdersTotal();
   for(int i = 0; i < no; i++)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0)
      {
         RiskFail(s, "ordine non leggibile");
         continue;
      }
      string sym   = OrderGetString(ORDER_SYMBOL);
      ENUM_ORDER_TYPE ot = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      double vol   = OrderGetDouble(ORDER_VOLUME_CURRENT);
      double sl    = OrderGetDouble(ORDER_SL);
      double price = OrderGetDouble(ORDER_PRICE_OPEN);
      ulong  magic = (ulong)OrderGetInteger(ORDER_MAGIC);
      long   posId = OrderGetInteger(ORDER_POSITION_ID);
      if(ot == ORDER_TYPE_CLOSE_BY)
         continue;
      bool isMarket = (ot == ORDER_TYPE_BUY || ot == ORDER_TYPE_SELL);
      if(isMarket && posId != 0)
         continue;   // ordine che chiude una posizione esistente
      if(ot == ORDER_TYPE_BUY_STOP_LIMIT || ot == ORDER_TYPE_SELL_STOP_LIMIT)
         price = OrderGetDouble(ORDER_PRICE_STOPLIMIT);
      bool isBuy = (ot == ORDER_TYPE_BUY || ot == ORDER_TYPE_BUY_LIMIT || ot == ORDER_TYPE_BUY_STOP || ot == ORDER_TYPE_BUY_STOP_LIMIT);
      if(isMarket || price <= 0)
         price = isBuy ? SymbolInfoDouble(sym, SYMBOL_ASK) : SymbolInfoDouble(sym, SYMBOL_BID);
      bool own = (sym == _Symbol && magic == InpMagic);
      if(!own)
      {
         s.otherOrders++;
         s.otherLots += vol;
      }
      if(sl <= 0)
      {
         RiskFail(s, StringFormat("ordine #%I64u %s senza SL", tk, sym));
         continue;
      }
      double prof = 0;
      if(price <= 0 || !OrderCalcProfit(isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, sym, vol, price, sl, prof))
      {
         RiskFail(s, StringFormat("rischio dell'ordine #%I64u %s non calcolabile", tk, sym));
         continue;
      }
      double pt   = SymbolInfoDouble(sym, SYMBOL_POINT);
      double slip = AdverseMoveValue(sym, isBuy, vol, sl, (own ? InpSlippagePts : InpOtherSlippagePts) * pt);
      double cO   = CommPerLotSideFor(sym, price);
      double cC   = CommPerLotSideFor(sym, sl);
      if(slip < 0 || cO < 0 || cC < 0)
      {
         RiskFail(s, StringFormat("spese dell'ordine #%I64u %s non determinabili (commissione sconosciuta)", tk, sym));
         continue;
      }
      double r = MathMax(0.0, -prof) + slip + (cO + cC) * vol + (sym == _Symbol ? InpExtraFeeLot * vol : 0.0);
      s.R += r;
      if(own)
         s.ownRisk += r;
      else
         s.otherRisk += r;
   }

   // Richieste in corso delle istanze del terminale, non ancora visibili come ordini o posizioni.
   long ids[];
   int nr = ReservationList(ids);
   for(int i = 0; i < nr; i++)
   {
      ulong order = (ulong)ResGet(ids[i], "o");
      if(order > 0 && TicketVisibleLive(order))
         continue;
      double r = ResGet(ids[i], "r");
      s.R += r;
      s.reservedRisk += r;
      s.reservations++;
   }
   return s.ok;
}

// Ordine attivo o posizione aperta con questo ticket (senza toccare la selezione dello storico).
bool TicketVisibleLive(ulong order)
{
   if(order == 0)
      return false;
   if(OrderSelect(order))
      return true;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(t == order || (ulong)PositionGetInteger(POSITION_IDENTIFIER) == order)
         return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Quote giornaliere del conto e ingressi di questo EA              |
//+------------------------------------------------------------------+
void AddTicket(ulong &arr[], int &n, ulong t)
{
   ArrayResize(arr, n + 1, 64);
   arr[n] = t;
   n++;
}

// Quote usate o impegnate nel giorno FTMO: ingressi eseguiti (ordini distinti, tutti i sistemi),
// pendenti attivi e richieste in corso. executed = soli ingressi eseguiti.
int QuotasUsedToday(int &executed)
{
   executed = 0;
   ulong tickets[];
   int n = 0;
   datetime mid = gDayKey > 0 ? PragueMidnightServer(gDayKey) : 0;
   if(mid > 0 && HistorySelect(mid, (datetime)(ServerNow() + SECS_DAY)))
   {
      int nd = HistoryDealsTotal();
      for(int i = 0; i < nd; i++)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0 || (datetime)HistoryDealGetInteger(d, DEAL_TIME) < mid)
            continue;
         long type  = HistoryDealGetInteger(d, DEAL_TYPE);
         long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
         if((type != DEAL_TYPE_BUY && type != DEAL_TYPE_SELL) || (entry != DEAL_ENTRY_IN && entry != DEAL_ENTRY_INOUT))
            continue;
         ulong ord = (ulong)HistoryDealGetInteger(d, DEAL_ORDER);
         AddTicket(tickets, n, ord > 0 ? ord : d);
      }
   }
   executed = CountDistinctTickets(tickets, n);

   int no = OrdersTotal();
   for(int i = 0; i < no; i++)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0)
         continue;
      ENUM_ORDER_TYPE ot = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(ot == ORDER_TYPE_CLOSE_BY)
         continue;
      if((ot == ORDER_TYPE_BUY || ot == ORDER_TYPE_SELL) && OrderGetInteger(ORDER_POSITION_ID) != 0)
         continue;
      AddTicket(tickets, n, t);
   }

   long ids[];
   int nr = ReservationList(ids);
   for(int i = 0; i < nr; i++)
   {
      ulong order = (ulong)ResGet(ids[i], "o");
      AddTicket(tickets, n, order > 0 ? order : (ulong)ids[i]);
   }

   int used = CountDistinctTickets(tickets, n);
   // Riconciliazione con il massimo osservato e salvato (storico incompleto dopo un riavvio).
   if(gFillsDay == gDayKey && gFillsCount > executed)
      used += gFillsCount - executed;
   else if(gDayKey > 0 && (gFillsDay != gDayKey || executed > gFillsCount))
   {
      gFillsDay   = gDayKey;
      gFillsCount = executed;
      StateSave();
   }
   return used;
}

// Ingressi di questo EA nel giorno server (ordini distinti) piu' le sue richieste in corso.
int OwnEntriesToday()
{
   datetime now  = TimeCurrent();
   datetime day0 = (datetime)((long)now - (long)now % SECS_DAY);
   ulong tk[];
   int n = 0;
   if(HistorySelect(day0, (datetime)((long)now + SECS_DAY)))
   {
      int nd = HistoryDealsTotal();
      for(int i = 0; i < nd; i++)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0)
            continue;
         if((ulong)HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic || HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol)
            continue;
         long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
         if(entry != DEAL_ENTRY_IN && entry != DEAL_ENTRY_INOUT)
            continue;
         ulong ord = (ulong)HistoryDealGetInteger(d, DEAL_ORDER);
         AddTicket(tk, n, ord > 0 ? ord : d);
      }
   }
   int hist = CountDistinctTickets(tk, n);
   long ids[];
   int nr = ReservationList(ids);
   for(int i = 0; i < nr; i++)
   {
      if((ulong)ResGet(ids[i], "m") != InpMagic)
         continue;
      ulong order = (ulong)ResGet(ids[i], "o");
      AddTicket(tk, n, order > 0 ? order : (ulong)ids[i]);
   }
   int c = CountDistinctTickets(tk, n);
   long dayKey = (long)day0;
   if(gOwnDay == dayKey && gOwnCount > hist)
      c += gOwnCount - hist;
   else if(gOwnDay != dayKey || hist > gOwnCount)
   {
      gOwnDay   = dayKey;
      gOwnCount = hist;
      StateSave();
   }
   return c;
}

string SignalComment(long key)
{
   return PFX + " " + IntegerToString(key);
}

// Ingresso gia' eseguito per questa barra di segnale (commento dell'ordine), anche dopo un riavvio.
bool SignalAlreadyTraded(long key)
{
   string c = SignalComment(key);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PositionGetTicket(i) > 0 && IsMine() && PositionGetString(POSITION_COMMENT) == c)
         return true;
   if(HistorySelect((datetime)(key - SECS_DAY), (datetime)(ServerNow() + SECS_DAY)))
   {
      int nd = HistoryDealsTotal();
      for(int i = 0; i < nd; i++)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d > 0 && (ulong)HistoryDealGetInteger(d, DEAL_MAGIC) == InpMagic && HistoryDealGetString(d, DEAL_SYMBOL) == _Symbol &&
            HistoryDealGetString(d, DEAL_COMMENT) == c)
            return true;
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//| Prenotazioni del rischio (variabili globali del terminale)       |
//+------------------------------------------------------------------+
string ResPrefix()
{
   return PFX + "R|" + IntegerToString(gLogin) + "|";
}

string ResName(long id, string field)
{
   return ResPrefix() + IntegerToString(id) + "|" + field;
}

double ResGet(long id, string field)
{
   string nm = ResName(id, field);
   return GlobalVariableCheck(nm) ? GlobalVariableGet(nm) : 0.0;
}

int ReservationList(long &ids[])
{
   ArrayResize(ids, 0);
   string pre = ResPrefix();
   int lp = StringLen(pre);
   int total = GlobalVariablesTotal();
   int n = 0;
   for(int i = 0; i < total; i++)
   {
      string name = GlobalVariableName(i);
      if(StringFind(name, pre) != 0)
         continue;
      int len = StringLen(name);
      if(len < lp + 3 || StringSubstr(name, len - 2) != "|r")
         continue;
      long id = StringToInteger(StringSubstr(name, lp, len - 2 - lp));
      if(id <= 0)
         continue;
      ArrayResize(ids, n + 1, 16);
      ids[n] = id;
      n++;
   }
   return n;
}

long ReservationCreate(double risk, long sigKey)
{
   long id = 0;
   for(int k = 0; k < 20 && id == 0; k++)
   {
      gResSeq++;
      long cand = (long)TimeLocal() * 100000 + (long)((MathRand() * 7 + gResSeq) % 100000);
      if(!GlobalVariableCheck(ResName(cand, "r")))
         id = cand;
   }
   if(id == 0)
      return 0;
   bool ok = GlobalVariableSet(ResName(id, "m"), (double)InpMagic) > 0;
   ok = ok && GlobalVariableSet(ResName(id, "o"), 0.0) > 0;
   ok = ok && GlobalVariableSet(ResName(id, "t"), (double)TimeLocal()) > 0;
   ok = ok && GlobalVariableSet(ResName(id, "s"), (double)ServerNow()) > 0;
   ok = ok && GlobalVariableSet(ResName(id, "k"), (double)sigKey) > 0;
   ok = ok && GlobalVariableSet(ResName(id, "r"), risk) > 0;   // ultimo: la prenotazione conta quando e' completa
   if(!ok)
   {
      ReservationDelete(id);
      return 0;
   }
   GlobalVariablesFlush();
   return id;
}

void ReservationSetOrder(long id, ulong order)
{
   if(id > 0 && GlobalVariableCheck(ResName(id, "r")))
   {
      GlobalVariableSet(ResName(id, "o"), (double)order);
      GlobalVariablesFlush();
   }
}

void ReservationDelete(long id)
{
   if(id <= 0)
      return;
   GlobalVariableDel(ResName(id, "r"));
   GlobalVariableDel(ResName(id, "o"));
   GlobalVariableDel(ResName(id, "m"));
   GlobalVariableDel(ResName(id, "t"));
   GlobalVariableDel(ResName(id, "s"));
   GlobalVariableDel(ResName(id, "k"));
   GlobalVariablesFlush();
}

// Ordine o posizione di questo EA nati dopo la richiesta (per richieste con esito incerto).
ulong FindOwnOrderSince(datetime fromSrv, long sigKey)
{
   string c = SignalComment(sigKey);
   datetime from = (datetime)((long)fromSrv - 5);
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t > 0 && (ulong)OrderGetInteger(ORDER_MAGIC) == InpMagic && OrderGetString(ORDER_SYMBOL) == _Symbol &&
         (datetime)OrderGetInteger(ORDER_TIME_SETUP) >= from)
         return t;
   }
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t > 0 && IsMine() && ((datetime)PositionGetInteger(POSITION_TIME) >= from || PositionGetString(POSITION_COMMENT) == c))
         return (ulong)PositionGetInteger(POSITION_IDENTIFIER);
   }
   if(HistorySelect((datetime)((long)fromSrv - 60), (datetime)(ServerNow() + SECS_DAY)))
   {
      int nh = HistoryOrdersTotal();
      for(int i = 0; i < nh; i++)
      {
         ulong t = HistoryOrderGetTicket(i);
         if(t > 0 && (ulong)HistoryOrderGetInteger(t, ORDER_MAGIC) == InpMagic && HistoryOrderGetString(t, ORDER_SYMBOL) == _Symbol &&
            ((datetime)HistoryOrderGetInteger(t, ORDER_TIME_SETUP) >= from || HistoryOrderGetString(t, ORDER_COMMENT) == c))
            return t;
      }
   }
   return 0;
}

// Riconcilia rifiuti, timeout e fill: una prenotazione sparisce solo quando il suo esito e' visibile
// (ordine, posizione o storico) oppure dopo il tempo massimo senza alcun ordine trovato.
void ReconcileReservations()
{
   long ids[];
   int n = ReservationList(ids);
   for(int i = 0; i < n; i++)
   {
      long     id      = ids[i];
      ulong    order   = (ulong)ResGet(id, "o");
      ulong    magic   = (ulong)ResGet(id, "m");
      datetime created = (datetime)(long)ResGet(id, "t");
      datetime srvTime = (datetime)(long)ResGet(id, "s");
      long     sigKey  = (long)ResGet(id, "k");
      if(order > 0 && (TicketVisibleLive(order) || HistoryOrderSelect(order)))
      {
         ReservationDelete(id);
         continue;
      }
      if(magic == InpMagic && order == 0)
      {
         ulong found = FindOwnOrderSince(srvTime, sigKey);
         if(found > 0)
         {
            PrintFormat("Richiesta in sospeso riconciliata: trovato l'ordine #%I64u", found);
            ReservationDelete(id);
            continue;
         }
      }
      long age = (long)TimeLocal() - (long)created;
      bool expired = (magic == InpMagic) ? age > InpReservationTTLSec : age > (long)2 * InpReservationTTLSec;
      if(expired && (gTester || TerminalInfoInteger(TERMINAL_CONNECTED) != 0))
      {
         PrintFormat("Richiesta senza esito da %I64d s e nessun ordine trovato: considerata non eseguita, prenotazione rilasciata", age);
         ReservationDelete(id);
      }
   }
}

//+------------------------------------------------------------------+
//| Lock condiviso dalle istanze del terminale (per conto)           |
//+------------------------------------------------------------------+
string LockName()
{
   return PFX + "L|" + IntegerToString(gLogin);
}

bool LockAcquire(uint timeoutMs)
{
   if(gTester)
      return true;
   string name = LockName();
   ulong start = GetTickCount64();
   while(true)
   {
      if(!GlobalVariableCheck(name))
         GlobalVariableTemp(name);
      double cur = GlobalVariableGet(name);
      double now = (double)TimeLocal();
      if(cur == 0.0 || now - MathFloor(cur) > 15.0)       // libero, oppure detentore scomparso
      {
         double token = now + (double)(MathRand() % 9999 + 1) / 10000.0;
         if(GlobalVariableSetOnCondition(name, token, cur))
         {
            gLockToken = token;
            return true;
         }
      }
      if(GetTickCount64() - start > (ulong)timeoutMs)
         return false;
      Sleep(25);
   }
   return false;
}

void LockRelease()
{
   if(gTester || gLockToken == 0)
      return;
   GlobalVariableSetOnCondition(LockName(), 0.0, gLockToken);
   gLockToken = 0;
}

//+------------------------------------------------------------------+
//| Ingresso: controlli e budget sotto lock, prenotazione, invio     |
//+------------------------------------------------------------------+
string FtmoEntryGate()
{
   if(gTotalBlock)
      return "blocco complessivo FTMO attivo (" + gTotalBlockInfo + ")";
   if(gDayKey > 0 && gDailyBlockDay == gDayKey)
      return "blocco giornaliero FTMO attivo fino alle 00:00 di Praga";
   if(gSuspend != "")
      return "ingressi sospesi: " + gSuspend;
   if(!gBValid)
      return "saldo di mezzanotte non disponibile";
   if(InpCommMode == COMM_UNKNOWN)
      return "commissione del simbolo sconosciuta: imposta InpCommMode e InpCommValue";
   if(InpPhase == PHASE_FUNDED_STANDARD)
   {
      datetime now = TimeCurrent();
      if(FtmoNewsPhaseNow((long)now) > 0)
         return "finestra news FTMO (" + FtmoNextEventText((long)now) + ")";
      string gap = FtmoCoverageGap(now);
      if(gap != "" && InpFtmoBlockOnGap)
         return "copertura degli eventi FTMO mancante: " + gap;
      datetime brk = NextLongBreakCached(now);
      if(brk > 0 && (long)now >= (long)brk - (long)InpBreakCloseMin * 60 - 60)
         return "pausa di mercato > 2 ore alle " + TimeToString(brk, TIME_DATE | TIME_MINUTES);
   }
   return "";
}

int VolumeDigitsStep(double step)
{
   int d = 0;
   double s = step;
   while(d < 8 && MathAbs(s - MathRound(s)) > 1e-9)
   {
      s *= 10.0;
      d++;
   }
   return d;
}

double FloorToStep(double v, double step)
{
   if(step <= 0)
      return v;
   return NormalizeDouble(MathFloor(v / step + 1e-9) * step, VolumeDigitsStep(step));
}

// Volume aperto e pendente su questo simbolo in una direzione (limite aggregato del broker).
double DirectionVolume(bool isBuy)
{
   double v = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PositionGetTicket(i) == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) == isBuy)
         v += PositionGetDouble(POSITION_VOLUME);
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol)
         continue;
      ENUM_ORDER_TYPE ot = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      bool b = (ot == ORDER_TYPE_BUY || ot == ORDER_TYPE_BUY_LIMIT || ot == ORDER_TYPE_BUY_STOP || ot == ORDER_TYPE_BUY_STOP_LIMIT);
      if(b == isBuy && ot != ORDER_TYPE_CLOSE_BY)
         v += OrderGetDouble(ORDER_VOLUME_CURRENT);
   }
   return v;
}

ENUM_ORDER_TYPE_FILLING FillingFor(string sym)
{
   long fm = SymbolInfoInteger(sym, SYMBOL_FILLING_MODE);
   if((fm & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
      return ORDER_FILLING_FOK;
   if((fm & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
      return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}

bool StopsOk(bool isBuy, double sl, double tp, string &why)
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double minD = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   bool ok = isBuy ? (bid - sl >= minD && (tp <= 0 || tp - bid >= minD))
                   : (sl - ask >= minD && (tp <= 0 || ask - tp >= minD));
   if(!ok)
      why = StringFormat("SL/TP troppo vicini: livello minimo %.2f (stop level %I64d punti)", minD,
                         SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL));
   return ok;
}

// Tutti i controlli dell'ingresso; chiamata sotto lock.
bool PrepareEntry(bool isBuy, double atr, long sigKey, MqlTradeRequest &req, CostInfo &ci, double &budget, double &risk, string &why)
{
   why = "";
   budget = 0;
   risk = 0;
   GuardCheck("ingresso");
   string gate = FtmoEntryGate();
   if(gate != "")
   {
      why = gate;
      return false;
   }
   if(InpMaxTradesPerDay > 0 && OwnEntriesToday() >= InpMaxTradesPerDay)
   {
      why = "raggiunto il massimo di ingressi di oggi per questo EA";
      return false;
   }
   RiskSnapshot s;
   if(!ComputeRiskSnapshot(s))
   {
      why = "rischio aperto non determinabile: " + s.why;
      return false;
   }
   int executed = 0;
   int used = QuotasUsedToday(executed);
   int N = InpDailyQuotas;
   int left = QuotasLeft(N, used);
   double C = InpInitialCapital, p = InpDailyPct / 100.0, q = InpTotalPct / 100.0, T = InpMaxTradePct / 100.0;
   double E = AccountInfoDouble(ACCOUNT_EQUITY);
   double F = OperatingFloor(gB, C, p, q);
   double H = Headroom(E, F, s.R);
   budget = TradeBudget(C, p, N, left, H, T);
   gLastBudgetNote = StringFormat("E %.2f | B %.2f | F %.2f | R %.2f | H %.2f | quote %d/%d, rimaste %d | budget = min(pC/N %.2f, H/n %.2f, TC %.2f) = %.2f",
                                  E, gB, F, s.R, H, used, N, left, p * C / N, left > 0 ? H / left : 0.0, T * C, budget);
   if(left <= 0)
   {
      why = "quote giornaliere esaurite | " + gLastBudgetNote;
      return false;
   }
   if(budget <= 0)
   {
      why = "budget nullo | " + gLastBudgetNote;
      return false;
   }

   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk) || tk.bid <= 0 || tk.ask <= 0)
   {
      why = "quotazione non disponibile";
      return false;
   }
   double price   = isBuy ? tk.ask : tk.bid;
   double minDist = MinStopDistance();
   double slDist  = MathMax(atr * InpSL_ATR, minDist);
   double tpDist  = MathMax(atr * InpTP_ATR, minDist);
   double sl = NormPrice(isBuy ? price - slDist : price + slDist);
   double tp = InpTP_ATR > 0 ? NormPrice(isBuy ? price + tpDist : price - tpDist) : 0;

   if(!ComputeCostPerLot(isBuy, price, sl, ci))
   {
      why = "spese per lotto non determinabili: " + ci.note;
      return false;
   }
   gLastCostNote = ci.note;

   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxL = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lots = LotsFromBudget(budget, ci.total, step);
   string capNote = "";
   double cap = MaxLotCap(price);
   if(cap > 0 && lots > cap)
   {
      lots = FloorToStep(cap, step);
      capNote += " (tetto lotti originale)";
   }
   if(maxL > 0 && lots > maxL)
   {
      lots = FloorToStep(maxL, step);
      capNote += " (massimo del simbolo)";
   }
   double lim = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
   if(lim > 0)
   {
      double room = lim - DirectionVolume(isBuy);
      if(lots > room)
      {
         lots = FloorToStep(MathMax(0.0, room), step);
         capNote += " (limite aggregato)";
      }
   }
   lots = FloorToStep(lots, step);
   if(lots < minL - 1e-9)
   {
      why = StringFormat("lotto %.2f sotto il minimo %.2f: budget %.2f / costo per lotto %.2f%s", lots, minL, budget, ci.total, capNote);
      return false;
   }
   if(!StopsOk(isBuy, sl, tp, why))
      return false;

   double margin = 0;
   if(!OrderCalcMargin(isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, lots, price, margin))
   {
      why = "margine non calcolabile";
      return false;
   }
   if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
   {
      why = StringFormat("margine insufficiente: servono %.2f, liberi %.2f", margin, AccountInfoDouble(ACCOUNT_MARGIN_FREE));
      return false;
   }

   ZeroMemory(req);
   req.action       = TRADE_ACTION_DEAL;
   req.symbol       = _Symbol;
   req.magic        = InpMagic;
   req.volume       = lots;
   req.type         = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   req.price        = price;
   req.sl           = sl;
   req.tp           = tp;
   req.deviation    = (ulong)InpDeviationPts;
   req.type_filling = FillingFor(_Symbol);
   req.type_time    = ORDER_TIME_GTC;
   req.comment      = SignalComment(sigKey);
   MqlTradeCheckResult cr;
   ZeroMemory(cr);
   if(!OrderCheck(req, cr))
   {
      why = StringFormat("OrderCheck rifiutato: %u %s", cr.retcode, cr.comment);
      return false;
   }
   risk = lots * ci.total;
   if(capNote != "")
      gLastBudgetNote += " | lotti ridotti" + capNote;
   return true;
}

bool IsUnknownOutcome(uint rc)
{
   return rc == 0 || rc == TRADE_RETCODE_TIMEOUT || rc == TRADE_RETCODE_CONNECTION || rc == TRADE_RETCODE_ERROR;
}

void TryEnter(int dir, double atr, long sigKey, int attempt)
{
   bool   isBuy = dir > 0;
   string side  = isBuy ? "BUY" : "SELL";
   if(!LockAcquire(3000))
   {
      Print("Segnale ", side, " saltato: lock delle istanze occupato da oltre 3 s");
      return;
   }
   MqlTradeRequest req;
   CostInfo ci;
   double budget = 0, risk = 0;
   string why = "";
   ZeroMemory(req);
   bool ok = PrepareEntry(isBuy, atr, sigKey, req, ci, budget, risk, why);
   long resId = 0;
   if(ok)
   {
      resId = ReservationCreate(risk, sigKey);
      if(resId == 0)
      {
         ok = false;
         why = "prenotazione del rischio non riuscita (variabili globali del terminale)";
      }
   }
   gLastSignalKey = sigKey;     // il segnale di questa barra e' gestito, anche dopo un riavvio
   StateSave();
   LockRelease();
   if(!ok)
   {
      Print("Segnale ", side, " saltato: ", why);
      return;
   }
   Print("Ingresso ", side, ": ", gLastBudgetNote);
   Print("Spese stimate: ", ci.note);
   PrintFormat("Lotti %.2f, rischio prenotato %.2f %s (budget %.2f)", req.volume, risk, AccountInfoString(ACCOUNT_CURRENCY), budget);

   MqlTradeResult res;
   ZeroMemory(res);
   bool sent = OrderSend(req, res);
   uint rc = res.retcode;
   if(rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL || rc == TRADE_RETCODE_PLACED)
   {
      if(res.order > 0)
         ReservationSetOrder(resId, res.order);
      VerifyFill(req, res, ci, budget);
      ReconcileReservations();
      return;
   }
   if(IsUnknownOutcome(rc))
   {
      Notify(StringFormat("Esito incerto dell'ordine %s (OrderSend %s, retcode %u %s): rischio prenotato, nessun nuovo tentativo fino alla riconciliazione",
                          side, sent ? "true" : "false", rc, res.comment), true);
      return;
   }
   ReservationDelete(resId);
   PrintFormat("Ordine %s rifiutato: retcode %u %s", side, rc, res.comment);
   if(attempt == 0 && (rc == TRADE_RETCODE_REQUOTE || rc == TRADE_RETCODE_PRICE_CHANGED || rc == TRADE_RETCODE_PRICE_OFF) && SpreadOK())
   {
      Print("Un solo nuovo tentativo al prezzo aggiornato, con tutti i controlli ripetuti sotto lock");
      TryEnter(dir, atr, sigKey, 1);
   }
}

ulong FindPositionByOrder(ulong order)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(t == order || (ulong)PositionGetInteger(POSITION_IDENTIFIER) == order)
         return t;
   }
   return 0;
}

// Verifica retcode, prezzo, volume e SL effettivi dopo l'esecuzione.
void VerifyFill(const MqlTradeRequest &req, const MqlTradeResult &res, const CostInfo &ci, double budget)
{
   bool   isBuy = (req.type == ORDER_TYPE_BUY);
   string side  = isBuy ? "BUY" : "SELL";
   ulong pos = FindPositionByOrder(res.order);
   for(int k = 0; k < 10 && pos == 0 && !gTester; k++)
   {
      Sleep(100);
      pos = FindPositionByOrder(res.order);
   }
   if(pos == 0 || !PositionSelectByTicket(pos))
   {
      PrintFormat("Ordine %s #%I64u accettato (retcode %u, volume %.2f @ %s): posizione non ancora visibile, resta prenotato fino alla riconciliazione",
                  side, res.order, res.retcode, res.volume, DoubleToString(res.price, _Digits));
      return;
   }
   double vol  = PositionGetDouble(POSITION_VOLUME);
   double open = PositionGetDouble(POSITION_PRICE_OPEN);
   double psl  = PositionGetDouble(POSITION_SL);
   double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0)
      tick = _Point;
   if(psl <= 0 || MathAbs(psl - req.sl) > tick * 0.5)
   {
      Print("SL assente o diverso da quello inviato sulla posizione #", pos, ": lo reimposto");
      if(!trade.PositionModify(pos, req.sl, req.tp))
      {
         Notify(StringFormat("SL non impostabile sulla posizione #%I64u (retcode %u): chiusura immediata per sicurezza", pos, trade.ResultRetcode()), true);
         ClosePosition(pos, "SL mancante");
         return;
      }
      psl = req.sl;
   }
   double prof = 0, actual = -1;
   if(OrderCalcProfit(req.type, _Symbol, vol, open, psl, prof))
   {
      double slip = AdverseMoveValue(_Symbol, isBuy, vol, psl, InpSlippagePts * _Point);
      actual = MathMax(0.0, -prof) + MathMax(0.0, slip) + vol * (ci.commOpen + ci.commClose + ci.extraFee + ci.swap);
   }
   string partial = (vol < req.volume - 1e-9) ? StringFormat(" | FILL PARZIALE: %.2f di %.2f", vol, req.volume) : "";
   Notify(StringFormat("Aperto %s %.2f @ %s (richiesto %s, scarto %.0f punti) | SL %s | rischio effettivo stimato %.2f su budget %.2f%s",
                       side, vol, DoubleToString(open, _Digits), DoubleToString(req.price, _Digits), MathAbs(open - req.price) / _Point,
                       DoubleToString(psl, _Digits), actual, budget, partial));
   if(actual > budget * 1.02)
      Print("ATTENZIONE: il rischio effettivo supera il budget per scostamento del prezzo di esecuzione; R lo conteggia comunque");
   if(res.deal > 0 && HistoryDealSelect(res.deal))
   {
      double c = MathAbs(HistoryDealGetDouble(res.deal, DEAL_COMMISSION));
      double modelC = ci.commOpen * HistoryDealGetDouble(res.deal, DEAL_VOLUME);
      if(c > modelC * 1.10 + 0.01)
         Notify(StringFormat("Commissione d'ingresso reale %.2f superiore al modello %.2f: aggiorna InpCommMode / InpCommValue", c, modelC), true);
   }
}

//+------------------------------------------------------------------+
//| Segnale originale GoldScalperM15 v1.53 (barre chiuse)            |
//+------------------------------------------------------------------+
// Range di oggi tra InpRangeStartHour e InpRangeEndHour (ora server); segnale alla prima
// chiusura M15 oltre il range dopo la sua formazione. +1 BUY, -1 SELL, 0 nessuno.
int GetSignal()
{
   double trend[];
   if(!GetBuf(hTrend, trend))
      return 0;
   double c = iClose(_Symbol, InpTF, 1);
   datetime barTime = iTime(_Symbol, InpTF, 1);
   MqlDateTime bt;
   TimeToStruct(barTime, bt);
   if(bt.hour < InpRangeEndHour)
      return 0;
   datetime day0 = (datetime)((long)barTime - (long)barTime % SECS_DAY);
   datetime rs = (datetime)((long)day0 + (long)InpRangeStartHour * 3600);
   datetime re = (datetime)((long)day0 + (long)InpRangeEndHour * 3600 - 1);
   double hs[], ls[];
   if(CopyHigh(_Symbol, InpTF, rs, re, hs) < 2 || CopyLow(_Symbol, InpTF, rs, re, ls) < 2)
      return 0;
   double rHigh = hs[ArrayMaximum(hs)];
   double rLow  = ls[ArrayMinimum(ls)];
   static datetime rangeLogged = 0;
   if(rangeLogged != day0)
   {
      rangeLogged = day0;
      double atrD1[];
      double c0 = iClose(_Symbol, PERIOD_D1, 1);
      string vol = (GetBuf(hATRD1, atrD1) && c0 > 0) ? StringFormat(" | ATR D1 %.2f%%", atrD1[0] / c0 * 100.0) : "";
      Print("Range di oggi: ", DoubleToString(rLow, _Digits), " - ", DoubleToString(rHigh, _Digits), vol);
   }
   double prev = iClose(_Symbol, InpTF, 2);
   if(c > rHigh && prev <= rHigh && TrendOK(1, c, trend[0]))
      return 1;
   if(c < rLow && prev >= rLow && TrendOK(-1, c, trend[0]))
      return -1;
   return 0;
}

bool TrendOK(int dir, double close, double trendEma)
{
   if(!InpUseTrend)
      return true;
   return dir > 0 ? close > trendEma : close < trendEma;
}

// Punteggio 0-4 dell'originale: trend D1 (EMA50), trend H1 (EMA200), ADX(14) H1 in 20-30, RSI(14) >= 70 nella direzione.
int ConfidenceScore(int dir)
{
   double c = iClose(_Symbol, InpTF, 1);
   double b[];
   int score = 0;
   if(GetBuf(hEmaD1, b) && (c > b[0]) == (dir > 0))
      score++;
   if(GetBuf(hEmaH1, b) && (c > b[0]) == (dir > 0))
      score++;
   if(GetBuf(hAdxH1, b) && b[0] >= 20 && b[0] < 30)
      score++;
   if(GetBuf(hRSI, b) && (dir > 0 ? b[0] : 100.0 - b[0]) >= 70)
      score++;
   return score;
}

// Motivo per cui ora non si puo' aprire ("" = consentito): limiti FTMO, poi filtri originali.
string BlockReason()
{
   string g = FtmoEntryGate();
   if(g != "")
      return g;
   if(TimeCurrent() < gCooldownUntil)
      return "pausa dopo una perdita fino alle " + TimeToString(gCooldownUntil, TIME_MINUTES);
   if(gNewsBlocked)
      return "finestra news del filtro originale: " + gNewsBlockInfo;
   if(InpMaxTradesPerDay > 0 && OwnEntriesToday() >= InpMaxTradesPerDay)
      return "raggiunto il massimo di ingressi di oggi";
   if(!InSession())
      return "fuori dall'orario di trading";
   if(TimeCurrent() >= CloseDeadline())
      return "ora di chiusura giornaliera o mercato in chiusura";
   if(!SpreadOK())
      return "spread troppo ampio";
   if(!VolatilityOK())
      return "volatilita' giornaliera bassa";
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

//+------------------------------------------------------------------+
//| Scadenza di chiusura originale (v1.53): chiusura giornaliera,    |
//| venerdi', fine sessione meno buffer, settimane con ora legale    |
//| sfasata e festivi USA a chiusura anticipata (ora server).        |
//+------------------------------------------------------------------+
datetime MakeDate(int y, int m, int d)
{
   MqlDateTime t;
   ZeroMemory(t);
   t.year = y;
   t.mon  = m;
   t.day  = d;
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
   while(last > 20)
   {
      MqlDateTime t;
      TimeToStruct(MakeDate(y, m, last), t);
      if(t.mon == m && t.day_of_week == dow)
         return last;
      last--;
   }
   return last;
}

bool IsDstMismatch(datetime day)
{
   MqlDateTime t;
   TimeToStruct(day, t);
   int y = t.year;
   datetime usStart = MakeDate(y, 3, NthDow(y, 3, 0, 2)), euStart = MakeDate(y, 3, NthDow(y, 3, 0, -1));
   datetime euEnd   = MakeDate(y, 10, NthDow(y, 10, 0, -1)), usEnd = MakeDate(y, 11, NthDow(y, 11, 0, 1));
   return (day >= usStart && day < euStart) || (day >= euEnd && day < usEnd);
}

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
      end = MathMax(end, (long)to == 0 ? 86400 : (long)to);
   cache[dow] = end > 0 ? MathMin(end, (long)86400) : 86400;
   return cache[dow];
}

datetime CloseDeadline()
{
   datetime now = TimeCurrent();
   datetime day = (datetime)((long)now - (long)now % SECS_DAY);
   MqlDateTime d;
   TimeToStruct(now, d);
   long dl = 86400;
   if(InpDailyCloseHour >= 0)               dl = MathMin(dl, (long)InpDailyCloseHour * 3600);
   if(InpCloseFriday && d.day_of_week == 5) dl = MathMin(dl, (long)InpFridayCloseHour * 3600);
   if(InpSessionGuard)
   {
      long sess = SessionEndSec(d.day_of_week);
      if(IsDstMismatch(day))
         sess = MathMin(sess, (long)23 * 3600);
      dl = MathMin(dl, sess - (long)InpCloseBufferMin * 60);
      if(IsUSEarlyClose(day))
         dl = MathMin(dl, (long)InpHolidayCloseHour * 3600);
   }
   return (datetime)((long)day + dl);
}

string CloseKind()
{
   datetime now = TimeCurrent();
   datetime day = (datetime)((long)now - (long)now % SECS_DAY);
   MqlDateTime d;
   TimeToStruct(now, d);
   if(InpSessionGuard && IsUSEarlyClose(day) && InpHolidayCloseHour * 3600 <= (InpDailyCloseHour >= 0 ? InpDailyCloseHour * 3600 : 86400))
      return "festivo USA a chiusura anticipata";
   if(InpSessionGuard && IsDstMismatch(day) && 23 * 3600 - InpCloseBufferMin * 60 < (InpDailyCloseHour >= 0 ? InpDailyCloseHour * 3600 : 86400))
      return "settimana con ora legale sfasata";
   if(InpCloseFriday && d.day_of_week == 5 && InpFridayCloseHour < (InpDailyCloseHour >= 0 ? InpDailyCloseHour : 24))
      return "chiusura del venerdi'";
   return "chiusura giornaliera";
}

//+------------------------------------------------------------------+
//| Pause di mercato > 2 ore dalla tabella delle sessioni (ora server)|
//+------------------------------------------------------------------+
datetime NextLongBreakStart(datetime now)
{
   datetime day0 = (datetime)((long)now - (long)now % SECS_DAY);
   bool started = false;
   long curEnd = 0;
   bool anySession = false;
   for(int k = -1; k < 9; k++)
   {
      long d0 = (long)day0 + (long)k * SECS_DAY;
      MqlDateTime dt;
      TimeToStruct((datetime)d0, dt);
      datetime f, t;
      for(uint i = 0; SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)dt.day_of_week, i, f, t); i++)
      {
         long fs = (long)f, ts = (long)t;
         if(ts == 0)
            ts = 86400;
         if(ts <= fs)
            continue;
         anySession = true;
         long s = d0 + fs, e = d0 + ts;
         if(!started)
         {
            if(e <= (long)now)
               continue;
            started = true;
            curEnd = e;
            continue;
         }
         if(s - curEnd > LONG_BREAK_SEC)
            return (datetime)curEnd;
         if(e > curEnd)
            curEnd = e;
      }
   }
   if(!anySession)
      LogOnce("nosess", "Tabella delle sessioni di " + _Symbol + " vuota: pause > 2 ore non rilevabili, restano chiusura giornaliera e del venerdi'");
   return 0;
}

datetime NextLongBreakCached(datetime now)
{
   static datetime at = 0, val = 0;
   if(at == 0 || (long)now - (long)at >= 60 || (val > 0 && now > val))
   {
      at  = now;
      val = NextLongBreakStart(now);
   }
   return val;
}

//+------------------------------------------------------------------+
//| Uscite: originali (orarie, venerdi', news) e FTMO Standard        |
//+------------------------------------------------------------------+
// true = nessuna nuova valutazione del segnale in questo tick (come la chiusura del venerdi' originale).
bool HandleExits()
{
   datetime now = TimeCurrent();
   bool standard = (InpPhase == PHASE_FUNDED_STANDARD);
   int  newsPh   = standard ? FtmoNewsPhaseNow((long)now) : 0;
   bool officialWindow = (newsPh == 3);

   if(InpCloseFriday && IsFridayClose())
   {
      if(CountPositions() > 0)
      {
         if(officialWindow)
            LogOnce("frinews", "Chiusura del venerdi' rinviata alla fine della finestra news FTMO (SL sul server)");
         else
            CloseAllOwn("chiusura del venerdi'");
      }
      DeleteOwnPendings("chiusura del venerdi'");
      return true;
   }

   if((InpDailyCloseHour >= 0 || InpSessionGuard) && CountPositions() > 0)
   {
      datetime today    = (datetime)((long)now - (long)now % SECS_DAY);
      datetime deadline = CloseDeadline();
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket == 0 || !IsMine())
            continue;
         bool late = (datetime)PositionGetInteger(POSITION_TIME) < today;
         if(!late && now < deadline)
            continue;
         if(officialWindow)
         {
            LogOnce("dailynews", "Chiusura giornaliera rinviata alla fine della finestra news FTMO (SL sul server)");
            continue;
         }
         PrintFormat("CLOSEAUDIT #%I64u tipo=%s scadenza=%s invio=%s", ticket, late ? "posizione di un giorno precedente" : CloseKind(),
                     TimeToString(late ? today : deadline, TIME_DATE | TIME_MINUTES), TimeToString(now, TIME_DATE | TIME_SECONDS));
         ClosePosition(ticket, "chiusura giornaliera");
      }
   }

   if(standard)
   {
      datetime brk = NextLongBreakCached(now);
      if(brk > 0 && (long)now >= (long)brk - (long)InpBreakCloseMin * 60)
      {
         DeleteOwnPendings("pausa di mercato > 2 ore");
         if(CountPositions() > 0 && !officialWindow)
            CloseAllOwn("pausa di mercato > 2 ore alle " + TimeToString(brk, TIME_DATE | TIME_MINUTES));
      }
      if(newsPh == 2)
      {
         DeleteOwnPendings("news FTMO in arrivo");
         if(CountPositions() > 0)
            CloseAllOwn("news FTMO in arrivo (" + FtmoNextEventText((long)now) + ")");
      }
      else if(officialWindow && CountPositions() > 0)
         LogOnce("inwin", "Posizione aperta dentro la finestra news FTMO: nessuna chiusura fino a +2 minuti, lo SL resta sul server");
   }

   if(gNewsBlocked && InpNewsClosePos && CountPositions() > 0 && !officialWindow)
      CloseAllOwn("finestra news del filtro originale: " + gNewsBlockInfo);
   return false;
}

// Pareggio e trailing originali (disattivati per default).
void ManagePositions()
{
   if(InpBE_ATR <= 0 && InpTrail_ATR <= 0)
      return;
   double atr[];
   if(!GetBuf(hATR, atr))
      return;
   double a = atr[0];
   double minDist = MinStopDistance();
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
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
            trade.PositionModify(ticket, target, tp);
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
            trade.PositionModify(ticket, target, tp);
      }
   }
}

//+------------------------------------------------------------------+
//| Utilita' di posizione, prezzo e lotto                            |
//+------------------------------------------------------------------+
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

bool ClosePosition(ulong ticket, string why)
{
   for(int attempt = 0; attempt < 3; attempt++)
   {
      if(!PositionSelectByTicket(ticket))
         return true;
      if(trade.PositionClose(ticket))
      {
         uint rc = trade.ResultRetcode();
         if((rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL || rc == TRADE_RETCODE_PLACED) && !PositionSelectByTicket(ticket))
            return true;
      }
      PrintFormat("Chiusura #%I64u (%s) tentativo %d non riuscita: %u %s", ticket, why, attempt + 1, trade.ResultRetcode(), trade.ResultRetcodeDescription());
      if(!gTester)
         Sleep(300);
   }
   if(!PositionSelectByTicket(ticket))
      return true;
   LogOnce("close" + IntegerToString((long)ticket),
           StringFormat("Impossibile chiudere #%I64u (%s): %u - nuovo tentativo a ogni tick, controlla MT5", ticket, why, trade.ResultRetcode()), true);
   return false;
}

void CloseAllOwn(string why)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket > 0 && IsMine())
      {
         if(ClosePosition(ticket, why))
            PrintFormat("Chiusa #%I64u: %s", ticket, why);
      }
   }
}

void DeleteOwnPendings(string why)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol || (ulong)OrderGetInteger(ORDER_MAGIC) != InpMagic)
         continue;
      ENUM_ORDER_TYPE ot = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(ot == ORDER_TYPE_BUY || ot == ORDER_TYPE_SELL || ot == ORDER_TYPE_CLOSE_BY)
         continue;
      if(trade.OrderDelete(t))
         PrintFormat("Cancellato il pendente #%I64u: %s", t, why);
      else
         LogOnce("del" + IntegerToString((long)t), StringFormat("Cancellazione del pendente #%I64u non riuscita: %u", t, trade.ResultRetcode()));
   }
}

bool IsNewBar()
{
   datetime t = iTime(_Symbol, InpTF, 0);
   if(t == 0 || t == lastBarTime)
      return false;
   lastBarTime = t;
   return true;
}

bool GetBuf(int handle, double &buf[])
{
   ArraySetAsSeries(buf, true);
   return CopyBuffer(handle, 0, 1, 1, buf) == 1;
}

double MinStopDistance()
{
   long   level  = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return level * _Point + spread;
}

double NormPrice(double price)
{
   double tick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tick <= 0)
      tick = _Point;
   return NormalizeDouble(MathRound(price / tick) * tick, _Digits);
}

// Tetti originali: InpMaxLot e controvalore <= InpMaxExposure x equity (0 = nessun tetto).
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
//| Messaggi                                                         |
//+------------------------------------------------------------------+
void Notify(string msg, bool important = false)
{
   Print(msg);
   if(InpNotifyPush && !gTester && important)
      SendNotification(StringSubstr(PFX + " " + _Symbol + ": " + msg, 0, 255));
}

string   gLogKeys[];
datetime gLogTimes[];

// Stampa un messaggio ripetitivo al massimo ogni 10 minuti per chiave.
void LogOnce(string key, string msg, bool important = false)
{
   int n = ArraySize(gLogKeys);
   int k = -1;
   for(int i = 0; i < n; i++)
      if(gLogKeys[i] == key)
         k = i;
   datetime now = TimeCurrent();
   if(k >= 0 && (long)now - (long)gLogTimes[k] < 600)
      return;
   if(k < 0)
   {
      if(n >= 200)
      {
         ArrayResize(gLogKeys, 0);
         ArrayResize(gLogTimes, 0);
         n = 0;
      }
      ArrayResize(gLogKeys, n + 1);
      ArrayResize(gLogTimes, n + 1);
      k = n;
      gLogKeys[k] = key;
   }
   gLogTimes[k] = now;
   Notify(msg, important);
}

void PrintConfiguration()
{
   string phase = InpPhase == PHASE_EVALUATION ? "valutazione" : InpPhase == PHASE_FUNDED_STANDARD ? "FTMO Account Standard" : "FTMO Account Swing";
   string tz = InpServerTZ == TZ_GMT2_US_DST ? "GMT+2/+3 con ora legale USA" : InpServerTZ == TZ_GMT2_EU_DST ? "GMT+2/+3 con ora legale UE"
             : InpServerTZ == TZ_FIXED ? StringFormat("fisso GMT%+d", InpServerFixedHours) : "misurato dal terminale";
   double C = InpInitialCapital;
   PrintFormat("GoldScalper FTMO 2-Step v%s su %s (conto %I64d, server %s, valuta %s) | fase %s | magic %I64u",
               EA_VERSION, _Symbol, gLogin, gServer, AccountInfoString(ACCOUNT_CURRENCY), phase, InpMagic);
   PrintFormat("C %.2f | p %.2f%% | q %.2f%% (statico) | N %d | T %.2f%% | pavimento complessivo ufficiale %.2f, operativo %.2f | quota piena p*C/N %.2f, tetto T*C %.2f",
               C, InpDailyPct, InpTotalPct, InpDailyQuotas, InpMaxTradePct, OfficialTotalFloor(C), C * (1.0 - InpTotalPct / 100.0),
               InpDailyPct / 100.0 * C / InpDailyQuotas, InpMaxTradePct / 100.0 * C);
   PrintFormat("Ora server: %s (segnale e uscite) | giorno FTMO: Europe/Prague | blocco: %s%s",
               tz, InpCloseOwnOnBlock ? "chiude le posizioni di questo EA" : "solo stop agli ingressi",
               InpLiquidateAccount ? " + LIQUIDAZIONE DELL'INTERO CONTO" : "");
   PrintFormat("Spese: commissione %s | fee extra %.2f per lotto | slippage stop %d pt + deviazione %d pt | swap di riserva %s | contratto %.2f, tick %s, passo lotto %.2f, minimo %.2f, massimo %.2f",
               CommModeText(), InpExtraFeeLot, InpSlippagePts, InpDeviationPts, InpSwapFallbackLot < 0 ? "sconosciuto" : DoubleToString(InpSwapFallbackLot, 2),
               SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE), DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE), _Digits),
               SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX));
   if(StringFind(_Symbol, "XAU") < 0 && StringFind(_Symbol, "GOLD") < 0)
      Print("Attenzione: il grafico non sembra XAUUSD (", _Symbol, "). L'EA e' pensato per l'oro.");
   if(InpCommMode == COMM_UNKNOWN)
      Print("Commissione sconosciuta: nessun nuovo ingresso finche' non imposti InpCommMode (zero e sconosciuta sono distinte)");
   if(gTester)
   {
      double dep = AccountInfoDouble(ACCOUNT_BALANCE);
      if(MathAbs(dep - C) > 0.01)
         PrintFormat("Attenzione: deposito del tester %.2f diverso da C %.2f - i pavimenti usano C", dep, C);
   }
}

// Riavvio con posizioni aperte: elenco, SL sul server, regole di uscita gia' attive.
void ReportPositionsAtStart()
{
   datetime now = TimeCurrent();
   datetime today = (datetime)((long)now - (long)now % SECS_DAY);
   int own = 0, other = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(IsMine())
      {
         own++;
         datetime opened = (datetime)PositionGetInteger(POSITION_TIME);
         PrintFormat("Posizione di questo EA #%I64u aperta %s, SL %s: %s", t, TimeToString(opened, TIME_DATE | TIME_MINUTES),
                     DoubleToString(PositionGetDouble(POSITION_SL), _Digits),
                     opened < today ? "di un giorno precedente, la chiude la regola giornaliera" : "gestita di nuovo dall'EA");
      }
      else
         other++;
   }
   if(own + other > 0)
      PrintFormat("All'avvio: %d posizioni di questo EA, %d di altri sistemi o manuali (tutte incluse nel rischio aperto R)", own, other);
}

//+------------------------------------------------------------------+
//| News: filtro strategico originale (calendario MT5 live, file     |
//| storico nel tester) - nessun nuovo trade +-15 minuti             |
//+------------------------------------------------------------------+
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
   string nm = name;
   StringToLower(nm);
   for(int i = 0; i < n; i++)
   {
      string p = parts[i];
      StringTrimLeft(p);
      StringTrimRight(p);
      StringToLower(p);
      if(p != "" && StringFind(nm, p) >= 0)
         return true;
   }
   return false;
}

bool NewsBlackout()
{
   if(!InpNewsFilter)
   {
      gNewsBlocked = false;
      return false;
   }
   if(gTester)
      return NewsBlackoutFromFile();

   datetime now = TimeTradeServer();
   if((long)now - (long)gNewsLastCheck < 60)
      return gNewsBlocked;
   gNewsLastCheck = now;
   bool wasBlocked = gNewsBlocked;
   gNewsBlocked   = false;
   gNewsBlockInfo = "";
   ENUM_CALENDAR_EVENT_IMPORTANCE minImp = InpNewsHighOnly ? CALENDAR_IMPORTANCE_HIGH : CALENDAR_IMPORTANCE_MODERATE;
   datetime from = (datetime)((long)now - (long)InpNewsMinsAfter * 60);
   datetime to   = (datetime)((long)now + (long)InpNewsMinsBefore * 60 + 60);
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
         if((long)now >= (long)t - InpNewsMinsBefore * 60 && (long)now <= (long)t + InpNewsMinsAfter * 60)
         {
            gNewsBlocked   = true;
            gNewsBlockInfo = TimeToString(t, TIME_MINUTES) + " " + cur[c] + " " + ev.name;
         }
      }
   }
   if(gNewsBlocked && !wasBlocked)
      Print("Finestra news (filtro originale), nessun nuovo trade: ", gNewsBlockInfo);
   if(!gNewsBlocked && wasBlocked)
      Print("Fine della finestra news (filtro originale)");
   return gNewsBlocked;
}

bool NewsBlackoutFromFile()
{
   if(!InpNewsInTester)
   {
      gNewsBlocked = false;
      return false;
   }
   if(!gStratLoaded)
   {
      gStratLoaded = true;
      datetime cf = 0, ct = 0;
      bool inf = false;
      string info = "";
      int n = LoadEventsFile(NewsFileName(), 0, gStratEvents, cf, ct, inf, info);
      if(n < 0)
         Print("File news Common\\Files\\", NewsFileName(), " non trovato: filtro news originale saltato in questo test (esportalo da un grafico live)");
      else
         PrintFormat("Filtro news originale nel tester: %d eventi da %s (%s - %s)", n, NewsFileName(),
                     n > 0 ? TimeToString(gStratEvents[0], TIME_DATE) : "-", n > 0 ? TimeToString(gStratEvents[n - 1], TIME_DATE) : "-");
   }
   int n = ArraySize(gStratEvents);
   if(n == 0)
   {
      gNewsBlocked = false;
      return false;
   }
   datetime now = TimeCurrent();
   long lo = (long)now - (long)InpNewsMinsAfter * 60;
   int a = LowerBound(gStratEvents, lo);
   gNewsBlocked   = a < n && (long)gStratEvents[a] <= (long)now + (long)InpNewsMinsBefore * 60;
   gNewsBlockInfo = gNewsBlocked ? TimeToString(gStratEvents[a], TIME_MINUTES) + " " + InpNewsCurrencies + " (file)" : "";
   return gNewsBlocked;
}

// Primo indice con ev[i] >= t (eventi ordinati).
int LowerBound(const datetime &ev[], long t)
{
   int a = 0, b = ArraySize(ev);
   while(a < b)
   {
      int mid = (a + b) / 2;
      if((long)ev[mid] < t)
         a = mid + 1;
      else
         b = mid;
   }
   return a;
}

// Esporta lo storico del calendario (GMT) per il tester, come l'originale: una volta al giorno, solo live.
void NewsExportHistory()
{
   if(gTester)
      return;
   datetime from = D'2017.12.01', to = (datetime)((long)TimeTradeServer() + (long)21 * SECS_DAY);
   string cur[];
   int nc = StringSplit(InpNewsCurrencies, ',', cur);
   string tmp = NewsFileName() + ".tmp";
   int f = FileOpen(tmp, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(f == INVALID_HANDLE)
   {
      Print("Esportazione news: impossibile scrivere ", tmp);
      return;
   }
   FileWriteString(f, "time_gmt,currency,importance,event\n");
   long offset = (long)(TimeTradeServer() - TimeGMT());   // il calendario applica l'offset odierno a ogni data
   offset = (long)MathRound(offset / 1800.0) * 1800;
   int rows = 0, fails = 0;
   for(int c = 0; c < nc; c++)
   {
      StringTrimLeft(cur[c]);
      StringTrimRight(cur[c]);
      StringToUpper(cur[c]);
      if(cur[c] == "")
         continue;
      for(datetime a = from; a < to; a = (datetime)((long)a + (long)92 * SECS_DAY))
      {
         datetime b = (datetime)MathMin((long)a + (long)92 * SECS_DAY, (long)to);
         MqlCalendarValue v[];
         if(!CalendarValueHistory(v, a, b, NULL, cur[c]))
         {
            fails++;
            continue;
         }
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
      Print("Esportazione news: il calendario non ha restituito eventi (non ancora sincronizzato?)");
      return;
   }
   FileMove(tmp, FILE_COMMON, NewsFileName(), FILE_COMMON | FILE_REWRITE);
   PrintFormat("Storico news esportato: %d eventi (%s) in Common\\Files\\%s, orari GMT%s", rows, InpNewsCurrencies, NewsFileName(),
               fails > 0 ? StringFormat(" (%d richieste fallite)", fails) : "");
}

void NewsExportIfStale()
{
   if(gTester || !InpNewsFilter)
      return;
   static datetime lastTry = 0;
   if(lastTry != 0 && (long)TimeLocal() - (long)lastTry < SECS_DAY)
      return;
   lastTry = TimeLocal();
   if(FileIsExist(NewsFileName(), FILE_COMMON) &&
      (long)TimeLocal() - (long)FileGetInteger(NewsFileName(), FILE_MODIFY_DATE, true) < SECS_DAY)
      return;
   NewsExportHistory();
}

//+------------------------------------------------------------------+
//| File di eventi (orari UTC/GMT).                                  |
//| Formato GSF2:  time_utc,instruments,event  (instruments: USD;XAU) |
//|                #coverage,AAAA.MM.GG HH:MM,AAAA.MM.GG HH:MM       |
//| Formato GS15:  time_gmt,currency,importance,event (export orig.) |
//| purpose 0 = filtro originale, 1 = eventi FTMO che toccano XAUUSD |
//+------------------------------------------------------------------+
int LoadEventsFile(string name, int purpose, datetime &out[], datetime &covFrom, datetime &covTo, bool &inferred, string &info)
{
   ArrayResize(out, 0);
   covFrom  = 0;
   covTo    = 0;
   inferred = false;
   info     = "";
   int f = FileOpen(name, FILE_READ | FILE_TXT | FILE_ANSI | FILE_COMMON | FILE_SHARE_READ);
   if(f == INVALID_HANDLE)
   {
      info = "file non trovato";
      return -1;
   }
   string curList = "," + InpNewsCurrencies + ",";
   StringReplace(curList, " ", "");
   StringToUpper(curList);
   int fmt = 0, n = 0;
   long minT = 0, maxT = 0;
   while(!FileIsEnding(f))
   {
      string line = FileReadString(f);
      StringTrimLeft(line);
      StringTrimRight(line);
      if(line == "")
         continue;
      if(StringFind(line, "#coverage") == 0)
      {
         string cp[];
         if(StringSplit(line, ',', cp) >= 3)
         {
            covFrom = UtcToServer((long)StringToTime(cp[1]));
            covTo   = UtcToServer((long)StringToTime(cp[2]));
         }
         continue;
      }
      if(StringGetCharacter(line, 0) == '#')
         continue;
      if(StringFind(line, "time_") == 0)
      {
         fmt = StringFind(line, "importance") >= 0 ? 1 : 2;
         continue;
      }
      string parts[];
      int k = StringSplit(line, ',', parts);
      if(k < 2)
         continue;
      if(fmt == 0)
         fmt = k >= 4 ? 1 : 2;
      datetime tu = StringToTime(parts[0]);
      if(tu <= 0)
         continue;
      long ts = (long)UtcToServer((long)tu);
      if(minT == 0 || ts < minT) minT = ts;
      if(ts > maxT)              maxT = ts;
      bool want = false;
      if(fmt == 1)
      {
         if(k < 4)
            continue;
         string cur = parts[1];
         StringTrimLeft(cur);
         StringTrimRight(cur);
         StringToUpper(cur);
         int imp = (int)StringToInteger(parts[2]);
         if(purpose == 0)
            want = imp >= (InpNewsHighOnly ? 3 : 2) && StringFind(curList, "," + cur + ",") >= 0 && NewsEventWanted(parts[3]);
         else
            want = imp >= 3 && (cur == "USD" || cur == "XAU");
      }
      else
      {
         string ins = parts[1];
         StringToUpper(ins);
         want = StringFind(ins, "USD") >= 0 || StringFind(ins, "XAU") >= 0 || StringFind(ins, "ALL") >= 0;
      }
      if(!want)
         continue;
      ArrayResize(out, n + 1, 1024);
      out[n] = (datetime)ts;
      n++;
   }
   FileClose(f);
   ArraySort(out);
   if(covFrom == 0 && covTo == 0 && maxT > 0)
   {
      covFrom  = (datetime)minT;
      covTo    = (datetime)maxT;
      inferred = true;
   }
   return n;
}

//+------------------------------------------------------------------+
//| News FTMO (FTMO Account Standard): chiusura e cancellazione con  |
//| anticipo, nessuna esecuzione nella finestra ufficiale +-2 min    |
//+------------------------------------------------------------------+
void LoadFtmoEvents(bool verbose)
{
   gFtmoLoadTime = TimeLocal();
   if(InpPhase != PHASE_FUNDED_STANDARD)
      return;
   string info = "";
   bool inf = false;
   int n = LoadEventsFile(InpFtmoNewsFile, 1, gFtmoEvents, gFtmoCovFrom, gFtmoCovTo, inf, info);
   gFtmoCovInferred = inf;
   bool was = gFtmoLoaded;
   gFtmoLoaded = (n >= 0);
   if(!verbose && was == gFtmoLoaded)
      return;
   if(n < 0)
      Print("News FTMO: Common\\Files\\", InpFtmoNewsFile, " non trovato - ",
            InpFtmoBlockOnGap ? "nuovi ingressi sospesi (copertura mancante)" : "si usa solo il calendario MT5 (InpFtmoBlockOnGap = false)");
   else
      PrintFormat("News FTMO: %d eventi che riguardano XAUUSD da %s, copertura %s - %s ora server%s", n, InpFtmoNewsFile,
                  TimeToString(gFtmoCovFrom, TIME_DATE | TIME_MINUTES), TimeToString(gFtmoCovTo, TIME_DATE | TIME_MINUTES),
                  gFtmoCovInferred ? " (dedotta dal primo e dall'ultimo evento: aggiungi una riga #coverage)" : "");
}

// Live: eventi USD ad alto impatto del calendario MT5 nelle prossime ore (ora server), trattati come vincolati.
void RefreshCalendarLive()
{
   if(gTester || InpPhase != PHASE_FUNDED_STANDARD || !InpFtmoUseMt5Calendar)
      return;
   datetime now = TimeTradeServer();
   if(gCalLastCheck != 0 && (long)now - (long)gCalLastCheck < 60)
      return;
   gCalLastCheck = now;
   MqlCalendarValue vals[];
   bool ok = CalendarValueHistory(vals, (datetime)((long)now - 900), (datetime)((long)now + (long)6 * 3600), NULL, "USD");
   if(ok != gCalOk)
      Print(ok ? "Calendario MT5 disponibile per le news FTMO" : "Calendario MT5 non disponibile: restano gli eventi del file FTMO");
   gCalOk = ok;
   if(!ok)
      return;
   ArrayResize(gCalEvents, 0);
   int n = 0;
   for(int i = 0; i < ArraySize(vals); i++)
   {
      MqlCalendarEvent ev;
      if(!CalendarEventById(vals[i].event_id, ev) || ev.importance < CALENDAR_IMPORTANCE_HIGH)
         continue;
      ArrayResize(gCalEvents, n + 1, 16);
      gCalEvents[n] = vals[i].time;
      n++;
   }
   ArraySort(gCalEvents);
}

int PhaseFromList(const datetime &ev[], long now)
{
   int n = ArraySize(ev);
   if(n == 0)
      return 0;
   long horizon = (long)(InpFtmoLeadMin + InpFtmoEntryGuardMin) * 60 + 180;
   int best = 0;
   for(int i = LowerBound(ev, now - 180); i < n; i++)
   {
      long t = (long)ev[i];
      if(t - now > horizon)
         break;
      int ph = FtmoNewsPhase(now, t, InpFtmoLeadMin, InpFtmoEntryGuardMin);
      if(ph > best)
         best = ph;
   }
   return best;
}

int FtmoNewsPhaseNow(long now)
{
   if(InpPhase != PHASE_FUNDED_STANDARD)
      return 0;
   int ph = PhaseFromList(gFtmoEvents, now);
   if(!gTester && InpFtmoUseMt5Calendar)
   {
      int pc = PhaseFromList(gCalEvents, now);
      if(pc > ph)
         ph = pc;
   }
   return ph;
}

string FtmoNextEventText(long now)
{
   long best = 0;
   int a = LowerBound(gFtmoEvents, now - 180);
   if(a < ArraySize(gFtmoEvents))
      best = (long)gFtmoEvents[a];
   if(!gTester && InpFtmoUseMt5Calendar)
   {
      int b = LowerBound(gCalEvents, now - 180);
      if(b < ArraySize(gCalEvents) && (best == 0 || (long)gCalEvents[b] < best))
         best = (long)gCalEvents[b];
   }
   return best > 0 ? "evento alle " + TimeToString((datetime)best, TIME_DATE | TIME_MINUTES) + " ora server" : "nessun evento noto";
}

// "" = il file FTMO copre da ora fino alla prossima chiusura dell'EA.
string FtmoCoverageGap(datetime now)
{
   if(!gFtmoLoaded)
      return "file " + InpFtmoNewsFile + " assente in Common\\Files";
   datetime until = CloseDeadline();
   if(until < now)
      until = now;
   if(gFtmoCovFrom == 0 || gFtmoCovTo == 0)
      return "il file " + InpFtmoNewsFile + " non dichiara una copertura e non contiene eventi";
   if(now < gFtmoCovFrom)
      return "il file inizia il " + TimeToString(gFtmoCovFrom, TIME_DATE | TIME_MINUTES);
   if(until > gFtmoCovTo)
      return "il file termina il " + TimeToString(gFtmoCovTo, TIME_DATE | TIME_MINUTES);
   return "";
}

void CheckCoverageLog()
{
   if(InpPhase != PHASE_FUNDED_STANDARD)
      return;
   static string last = "-";
   string gap = FtmoCoverageGap(TimeCurrent());
   if(gap != last)
   {
      if(gap != "")
         Print("Buco di copertura degli eventi FTMO: ", gap, InpFtmoBlockOnGap ? " - nuovi ingressi sospesi" : " - ingressi consentiti (InpFtmoBlockOnGap = false)");
      else if(last != "-")
         Print("Copertura degli eventi FTMO di nuovo completa");
      last = gap;
   }
}

//+------------------------------------------------------------------+
//| Pannello testuale                                                |
//+------------------------------------------------------------------+
void UpdatePanel()
{
   CheckCoverageLog();
   if(!InpShowComment || (gTester && MQLInfoInteger(MQL_VISUAL_MODE) == 0))
      return;
   double C = InpInitialCapital, p = InpDailyPct / 100.0, q = InpTotalPct / 100.0, T = InpMaxTradePct / 100.0;
   double E = AccountInfoDouble(ACCOUNT_EQUITY);
   bool rok = gRisk.ok && gRiskTime > 0;
   int executed = 0;
   int used = QuotasUsedToday(executed);
   int left = QuotasLeft(InpDailyQuotas, used);
   double F = OperatingFloor(gB, C, p, q);
   double H = rok ? Headroom(E, F, gRisk.R) : 0.0;
   double budget = rok ? TradeBudget(C, p, InpDailyQuotas, left, H, T) : 0.0;
   long praguePrint = gTzOk ? gNowUtc + PragueOffsetSec(gNowUtc) : 0;
   string phase = InpPhase == PHASE_EVALUATION ? "valutazione" : InpPhase == PHASE_FUNDED_STANDARD ? "FTMO Account Standard" : "FTMO Account Swing";
   string blocks = gTotalBlock ? "COMPLESSIVO (" + gTotalBlockInfo + ")" : "";
   if(gDayKey > 0 && gDailyBlockDay == gDayKey)
      blocks += blocks == "" ? "GIORNALIERO" : " + GIORNALIERO";
   string news = InpPhase == PHASE_FUNDED_STANDARD ? "FTMO: " + FtmoNextEventText((long)TimeCurrent()) : "FTMO: non applicato in questa fase";
   string gap  = InpPhase == PHASE_FUNDED_STANDARD ? FtmoCoverageGap(TimeCurrent()) : "";
   string txt = StringFormat("GoldScalper FTMO 2-Step v%s | %s | %s magic %I64u\n", EA_VERSION, phase, _Symbol, InpMagic);
   txt += StringFormat("Giorno FTMO %I64d (Praga %s) | server %s (UTC%+.1f)%s\n", gDayKey,
                       gTzOk ? TimeToString((datetime)praguePrint, TIME_MINUTES) : "?", TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES),
                       gServerOffset / 3600.0, gTzOk ? "" : " FUSO NON AFFIDABILE");
   txt += StringFormat("B %.2f (%s) | E %.2f | saldo %.2f\n", gB, gBValid ? gBSource : "non disponibile", E, AccountInfoDouble(ACCOUNT_BALANCE));
   txt += StringFormat("Pavimenti ufficiali: giornaliero %.2f, complessivo %.2f | operativo F %.2f (p %.2f%%, q %.2f%%)\n",
                       OfficialDailyFloor(gB, C), OfficialTotalFloor(C), F, InpDailyPct, InpTotalPct);
   txt += StringFormat("R %s (EA %.2f, altri %.2f, richieste in corso %d per %.2f) | H %.2f\n", rok ? DoubleToString(gRisk.R, 2) : "NON DETERMINABILE (" + gRisk.why + ")",
                       gRisk.ownRisk, gRisk.otherRisk, gRisk.reservations, gRisk.reservedRisk, H);
   txt += StringFormat("Quote %d/%d (eseguite %d) | budget del prossimo trade %.2f = min(%.2f, %.2f, %.2f)\n", used, InpDailyQuotas, executed, budget,
                       p * C / InpDailyQuotas, left > 0 ? H / left : 0.0, T * C);
   txt += StringFormat("Altri sistemi: %d posizioni, %d pendenti, %.2f lotti, rischio fino agli SL %.2f\n", gRisk.otherPositions, gRisk.otherOrders, gRisk.otherLots, gRisk.otherRisk);
   txt += "Blocchi: " + (blocks == "" ? "nessuno" : blocks) + " | sospensione: " + (gSuspend == "" ? "nessuna" : gSuspend) + "\n";
   txt += "News: originale " + (gNewsBlocked ? "ATTIVA " + gNewsBlockInfo : "libera") + " | " + news + (gap != "" ? " | COPERTURA: " + gap : "") + "\n";
   txt += "Ultime spese per lotto: " + (gLastCostNote == "" ? "-" : gLastCostNote);
   Comment(txt);
}
