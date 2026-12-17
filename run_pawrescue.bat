@echo off
cd /d "%~dp0"
where flutter >nul 2>&1
if errorlevel 1 (
  echo Flutter was not found. Add Flutter to PATH first.
  pause
  exit /b 1
)
echo Launching Paw Rescue in connected mode...
call flutter run --dart-define=SUPABASE_URL="https://ohoogbclzpsevrvlarcz.supabase.co" --dart-define=SUPABASE_KEY="sb_publishable_MERl_tGd2kCD_EtR5lq_lQ_LR1lHCsr" %*
if errorlevel 1 pause
