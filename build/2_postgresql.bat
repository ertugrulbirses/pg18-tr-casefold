@echo off
rem PostgreSQL 18.7 + tr-casefold yamasi -> %HEDEF%
rem Kullanim: 2_postgresql.bat setup   (bir kez)
rem           2_postgresql.bat build
setlocal
call "%~dp0ayarlar.bat"
set "PKG_CONFIG_PATH=%PREFIX:\=/%/lib/pkgconfig"
call "%VCVARS%" >nul || goto novc
rem Git'in MSYS perl'u /nologo gibi argumanlari yola cevirip linkeri bozuyor -> kapat
set "MSYS2_ARG_CONV_EXCL=*"
set "MSYS_NO_PATHCONV=1"
set "PATH=%ARACLAR%;%PERLBIN%;%PATH%"
cd /d "%KAYNAK%" || goto nosrc

if "%1"=="setup" goto setup
if "%1"=="build" goto build
echo Kullanim: 2_postgresql.bat [setup^|build]
exit /b 1

:setup
"%MESON%" setup build-zx --prefix="%HEDEF%" -Dzlib=enabled -Dlz4=enabled -Dzstd=enabled -Dlibxml=enabled -Dssl=none -Dicu=disabled -Dreadline=disabled -Dlibxslt=disabled -Dnls=disabled -Dplperl=disabled -Dplpython=disabled -Dpltcl=disabled -Ddocs=disabled -Dtap_tests=disabled -Dgssapi=disabled -Dldap=disabled -Duuid=none -Dbonjour=disabled -Dselinux=disabled -Dsystemd=disabled -Dpam=disabled
exit /b %errorlevel%

:build
"%NINJA%" -C build-zx || exit /b 1
"%MESON%" install -C build-zx
exit /b %errorlevel%

:novc
echo HATA: vcvars64.bat bulunamadi
exit /b 1
:nosrc
echo HATA: kaynak klasoru yok: %KAYNAK%
exit /b 1
