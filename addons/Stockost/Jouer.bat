@echo off
rem ---------------------------------------------------------------------
rem  Stockost : rassemble les persos de tous tes comptes, puis lance Octo.
rem  Ce fichier reste dans Interface\AddOns\Stockost : il s'en sert pour
rem  trouver le jeu. Fais-en un raccourci sur le Bureau.
rem  Il LIT tes sauvegardes, il ne les modifie jamais. Rien sur Internet.
rem ---------------------------------------------------------------------
setlocal EnableExtensions DisableDelayedExpansion
title Stockost
set "LANCEUR=%ProgramFiles%\OctoLauncher\OctoLauncher.exe"

set "ICI=%~dp0"
for %%I in ("%ICI%..\..\..") do set "JEU=%%~fI"
set "COMPTES=%JEU%\WTF\Account"
set "T=%TEMP%\Stockost_%RANDOM%%RANDOM%"
set /a N=0

if not exist "%COMPTES%\" goto pasdejeu
mkdir "%T%" || goto rate

>"%T%\debut.txt" echo local _, ns = ...
>>"%T%\debut.txt" echo ns.others = {}
>"%T%\avant.txt" echo do local StockostDB, BagshuiDB
>"%T%\apres.txt" echo.
>>"%T%\apres.txt" echo ns.others[#ns.others + 1] = StockostDB end
copy /b "%T%\debut.txt" "%T%\tout.lua" >nul || goto rate

for /d %%A in ("%COMPTES%\*") do if exist "%%A\SavedVariables\Stockost.lua" call :ajoute "%%A\SavedVariables\Stockost.lua"

copy /b /y "%T%\tout.lua" "%ICI%Accounts.lua" >nul || goto rate
rmdir /s /q "%T%"
echo Stockost : %N% compte(s) rassemble(s).
goto lance

:ajoute
copy /b "%T%\tout.lua"+"%T%\avant.txt"+"%~1"+"%T%\apres.txt" "%T%\suite.lua" >nul || exit /b 1
move /y "%T%\suite.lua" "%T%\tout.lua" >nul || exit /b 1
set /a N+=1
exit /b 0

:pasdejeu
echo Je ne trouve pas le dossier WTF\Account du jeu.
echo Ce fichier doit rester dans Interface\AddOns\Stockost.
echo Pour le Bureau : clic droit, Envoyer vers, Bureau (creer un raccourci).
pause
goto lance

:rate
echo Les persos des autres comptes n'ont pas pu etre rassembles.
echo Le jeu va se lancer normalement.
pause

:lance
if exist "%LANCEUR%" goto ok
echo Lanceur introuvable : "%LANCEUR%"
echo Ouvre ce fichier avec le Bloc-notes et corrige la ligne "set LANCEUR".
pause
exit /b 1

:ok
start "" /d "%ProgramFiles%\OctoLauncher" "%LANCEUR%"
exit /b 0
