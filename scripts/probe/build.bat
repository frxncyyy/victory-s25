@echo off
call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul
set DXC="C:\Program Files (x86)\Windows Kits\10\bin\10.0.26100.0\x64\dxc.exe"
%DXC% -nologo -T ms_6_5 -E ms_main -Fh ms.h -Vn g_ms mesh.hlsl || exit /b 1
%DXC% -nologo -T ps_6_5 -E ps_main -Fh ps.h -Vn g_ps mesh.hlsl || exit /b 1
copy /b ms.h + ps.h ms_bytecode.h >nul
cl /nologo /O2 /EHsc /MT d3d12probe.cpp /link d3d12.lib dxgi.lib || exit /b 1
d3d12probe.exe
