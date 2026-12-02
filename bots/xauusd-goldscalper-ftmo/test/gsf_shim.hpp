// Minimo indispensabile dell'API MQL5 per compilare in C++ la sezione
// GSF_PURE del sorgente: aritmetica, stringhe, array dinamici e variabili
// globali del terminale (una mappa condivisa, come tra istanze dello stesso terminale).
#pragma once
#include <cmath>
#include <cstdio>
#include <ctime>
#include <map>
#include <string>
#include <vector>

using string   = std::string;
using datetime = long;
using ulong    = unsigned long;
using uint     = unsigned int;
using ushort   = unsigned short;

template <class T> struct MqlArr
{
   std::vector<T> v;
   T&       operator[](int i)       { return v.at(i); }
   const T& operator[](int i) const { return v.at(i); }
};
template <class T> int  ArraySize(const MqlArr<T>& a)                 { return int(a.v.size()); }
template <class T> int  ArrayResize(MqlArr<T>& a, int n, int = 0)     { a.v.resize(n); return n; }

template <class A, class B> double MathMax(A a, B b) { return a > b ? double(a) : double(b); }
template <class A, class B> double MathMin(A a, B b) { return a < b ? double(a) : double(b); }
inline double MathFloor(double x) { return std::floor(x); }
inline double MathRound(double x) { return std::round(x); }
inline double MathAbs(double x)   { return std::fabs(x); }

inline string DoubleToString(double v, int digits)
{
   char b[64];
   std::snprintf(b, sizeof(b), "%.*f", digits, v);
   return b;
}
inline int    StringFind(const string& s, const string& t) { auto k = s.find(t); return k == string::npos ? -1 : int(k); }
inline int    StringLen(const string& s) { return int(s.size()); }
inline string StringSubstr(const string& s, int start, int len = -1)
{
   if(start < 0 || start >= int(s.size())) return "";
   return len < 0 ? s.substr(start) : s.substr(start, len);
}
inline int StringTrimLeft(string& s)  { size_t k = s.find_first_not_of(" \t\r\n"); s = k == string::npos ? "" : s.substr(k); return 0; }
inline int StringTrimRight(string& s) { size_t k = s.find_last_not_of(" \t\r\n");  s = k == string::npos ? "" : s.substr(0, k + 1); return 0; }
inline bool StringToUpper(string& s)  { for(auto& c : s) c = char(std::toupper((unsigned char)c)); return true; }
inline ushort StringGetCharacter(const string& s, int i) { return i < int(s.size()) ? ushort((unsigned char)s[i]) : 0; }
inline int StringSplit(const string& s, ushort sep, MqlArr<string>& out)
{
   out.v.clear();
   if(s.empty()) return 0;
   string cur;
   for(char c : s)
   {
      if((ushort)(unsigned char)c == sep) { out.v.push_back(cur); cur.clear(); }
      else cur += c;
   }
   out.v.push_back(cur);
   return int(out.v.size());
}
// "aaaa.mm.gg hh:mi" (anche solo data) in secondi UTC, 0 se non valida.
inline datetime StringToTime(const string& s)
{
   int y = 0, mo = 0, d = 0, h = 0, mi = 0;
   int n = std::sscanf(s.c_str(), "%d.%d.%d %d:%d", &y, &mo, &d, &h, &mi);
   if(n < 3 || y < 1970 || mo < 1 || mo > 12 || d < 1 || d > 31) return 0;
   std::tm t{};
   t.tm_year = y - 1900; t.tm_mon = mo - 1; t.tm_mday = d; t.tm_hour = h; t.tm_min = mi;
   return (datetime)timegm(&t);
}

// Variabili globali del terminale.
inline std::map<string, double>& GV() { static std::map<string, double> m; return m; }
inline bool   GlobalVariableCheck(const string& n) { return GV().count(n) > 0; }
inline double GlobalVariableGet(const string& n)   { auto it = GV().find(n); return it == GV().end() ? 0.0 : it->second; }
inline datetime GlobalVariableSet(const string& n, double v) { GV()[n] = v; return 1; }
inline bool   GlobalVariableTemp(const string& n)  { if(GV().count(n)) return false; GV()[n] = 0.0; return true; }
inline bool   GlobalVariableDel(const string& n)   { return GV().erase(n) > 0; }
inline int    GlobalVariablesTotal()               { return int(GV().size()); }
inline string GlobalVariableName(int i)            { auto it = GV().begin(); std::advance(it, i); return it->first; }
inline bool   GlobalVariableSetOnCondition(const string& n, double v, double check)
{
   auto it = GV().find(n);
   if(it == GV().end() || it->second != check) return false;
   it->second = v;
   return true;
}
