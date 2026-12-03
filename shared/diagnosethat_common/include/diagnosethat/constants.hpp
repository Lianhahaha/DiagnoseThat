#pragma once

#include <cstdint>
#include <string>

namespace diagnosethat {

constexpr const char* kProductName = "DiagnoseThat";
constexpr const char* kServiceName = "DiagnoseThatService";
constexpr const char* kServiceDisplayName = "DiagnoseThat";
constexpr const char* kPipeName = "\\\\.\\pipe\\DiagnoseThatService";
constexpr const char* kServiceVersion = "1.5.0";
constexpr const char* kAppVersion = "1.5.0";

// Framing: magic "DTHT" + uint32 LE length + protobuf payload
constexpr uint32_t kFrameMagic = 0x44544854u; // 'D' 'T' 'H' 'T' on the wire
constexpr uint32_t kMaxFramePayloadBytes = 2u * 1024u * 1024u; // 2 MB

constexpr uint32_t kProtocolVersion = 1;
// UI + status-daemon + Cursor + Claude + headroom. Exhaustion yields
// CreateFile ERROR_PIPE_BUSY (231) and DiagnoseThatMCP "IPC timeout connecting".
constexpr uint32_t kMaxPipeInstances = 32;
constexpr size_t kDefaultLiveQueueCapacity = 1000;

// Pipe SDDL from architecture doc 05
constexpr const char* kPipeSddl =
    "D:(A;;GA;;;SY)(A;;GA;;;LS)(A;;GRGW;;;BA)(A;;GRGW;;;BU)";

constexpr const char* kProgramDataRelative = "diagnosethat";
constexpr const char* kDefaultConfigFileName = "config.json";

}  // namespace diagnosethat
