# Placeholder: run when protoc is installed.
# protoc --cpp_out=... --dart_out=... shared/diagnosethat_protocol/proto/diagnosethat.proto
#
# Bootstrap uses hand-maintained diagnosethat_wire codecs that match field numbers in diagnosethat.proto.
Write-Host "protoc codegen not required for TASK-001 (wire codec is checked in)."
