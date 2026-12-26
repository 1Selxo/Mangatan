@echo off
setlocal
pushd "%~dp0.." || exit /b 1
if not exist lib\models\proto mkdir lib\models\proto
for %%f in (proto\*.proto) do (
  protoc --experimental_allow_proto3_optional --proto_path=proto --dart_out=lib/models/proto "%%f" || exit /b 1
)
popd
