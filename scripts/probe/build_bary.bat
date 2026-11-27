@echo off
call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul
set DXC="C:\Program Files (x86)\Windows Kits\10\bin\10.0.26100.0\x64\dxc.exe"
%DXC% -nologo -T vs_6_1 -E vs_main -Fh vs1.h -Vn g_vs bary.hlsl || exit /b 1
%DXC% -nologo -T ps_6_1 -E ps_main -Fh ps1.h -Vn g_ps bary.hlsl || exit /b 1
copy /b vs1.h + ps1.h bary_bytecode.h >nul
cl /nologo /O2 /EHsc /MT baryprobe.cpp /link d3d12.lib dxgi.lib || exit /b 1
baryprobe.exe
