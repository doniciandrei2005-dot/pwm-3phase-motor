@echo off
rem Runs the pwm_timebase directed test.
rem   run_timebase.bat        -> batch run, output in the terminal
rem   run_timebase.bat gui    -> same, but opens the XSim waveform viewer
cd /d %~dp0

call xvlog -sv ..\rtl\pwm_timebase.sv ..\tb\directed\tb_pwm_timebase.sv
if errorlevel 1 goto :fail

call xelab tb_pwm_timebase -debug typical -s timebase_sim
if errorlevel 1 goto :fail

if /i "%1"=="gui" (
    call xsim timebase_sim -gui
) else (
    call xsim timebase_sim -R
)
goto :eof

:fail
echo *** Compile or elaborate failed, see the messages above ***
exit /b 1
