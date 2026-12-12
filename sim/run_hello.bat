@echo off
echo Running Hello World Simulation...
echo changing directory to sim
cd /d %~dp0
echo running simulation...
call xvlog -sv ..\tb\directed\tb_hello.sv
call xelab tb_hello -s hello_sim
call xsim hello_sim -R
echo Simulation completed.