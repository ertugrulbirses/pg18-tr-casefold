@echo off
rem ============================================================
rem  Ortak ayarlar - kendi makinenize gore duzenleyin
rem ============================================================
rem Calisma koku: bu betiklerin bulundugu klasorun bir ustu
for %%I in ("%~dp0..") do set "KOK=%%~fI"
set "KAYNAK=%KOK%\postgresql-18.7"
set "LIBS=%KOK%\libs"
set "PREFIX=%LIBS%\prefix"
set "HEDEF=%KOK%\dist\pg18"

set "VCVARS=C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
rem Asagidakiler PATH'te ise sadece ad yeterli
set "CMAKE=cmake"
set "MESON=meson"
set "NINJA=ninja"
set "PKG_CONFIG=pkgconf"
rem win_flex / win_bison klasoru ve Strawberry Perl
set "ARACLAR=%KOK%\tools"
set "PERLBIN=C:\Strawberry\perl\bin"
