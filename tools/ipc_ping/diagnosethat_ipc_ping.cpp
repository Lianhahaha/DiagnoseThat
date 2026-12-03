#include "diagnosethat_wire.hpp"
#include "diagnosethat/constants.hpp"

#include <chrono>
#include <iostream>
#include <string>
#include <vector>

#define WIN32_LEAN_AND_MEAN
#include <Windows.h>

namespace {

int64_t NowMs() {
  using namespace std::chrono;
  return duration_cast<milliseconds>(system_clock::now().time_since_epoch()).count();
}

bool ReadExact(HANDLE pipe, void* buffer, size_t size) {
  auto* bytes = static_cast<uint8_t*>(buffer);
  size_t got = 0;
  while (got < size) {
    DWORD read = 0;
    if (!ReadFile(pipe, bytes + got, static_cast<DWORD>(size - got), &read, nullptr)) {
      return false;
    }
    if (read == 0) return false;
    got += read;
  }
  return true;
}

bool WriteExact(HANDLE pipe, const void* buffer, size_t size) {
  const auto* bytes = static_cast<const uint8_t*>(buffer);
  size_t sent = 0;
  while (sent < size) {
    DWORD written = 0;
    if (!WriteFile(pipe, bytes + sent, static_cast<DWORD>(size - sent), &written,
                   nullptr)) {
      return false;
    }
    if (written == 0) return false;
    sent += written;
  }
  return true;
}

}  // namespace

int wmain() {
  HANDLE pipe = CreateFileW(L"\\\\.\\pipe\\DiagnoseThatService", GENERIC_READ | GENERIC_WRITE, 0,
                            nullptr, OPEN_EXISTING, 0, nullptr);
  if (pipe == INVALID_HANDLE_VALUE) {
    std::wcerr << L"CreateFile failed: " << GetLastError()
               << L" (is DiagnoseThatService --console running?)\n";
    return 1;
  }

  diagnosethat::ipc::Envelope hello;
  hello.request_id = 1;
  hello.body = diagnosethat::ipc::ClientHello{diagnosethat::kProtocolVersion, "diagnosethat_ipc_ping",
                                       diagnosethat::kAppVersion};
  std::vector<uint8_t> payload;
  diagnosethat::ipc::EncodeEnvelope(hello, &payload);
  std::vector<uint8_t> frame;
  diagnosethat::ipc::EncodeFrame(payload, &frame);
  if (!WriteExact(pipe, frame.data(), frame.size())) return 2;

  std::vector<uint8_t> buffer;
  uint8_t temp[4096];
  auto read_one = [&](diagnosethat::ipc::Envelope* out) -> bool {
    while (true) {
      DWORD read = 0;
      if (!ReadFile(pipe, temp, sizeof(temp), &read, nullptr)) return false;
      buffer.insert(buffer.end(), temp, temp + read);
      std::vector<uint8_t> pl;
      size_t consumed = 0;
      std::string err;
      if (!diagnosethat::ipc::TryDecodeFrame(buffer.data(), buffer.size(), &pl, &consumed, &err)) {
        if (!err.empty()) return false;
        continue;
      }
      buffer.erase(buffer.begin(),
                   buffer.begin() + static_cast<std::ptrdiff_t>(consumed));
      return diagnosethat::ipc::DecodeEnvelope(pl.data(), pl.size(), out);
    }
  };

  diagnosethat::ipc::Envelope reply;
  if (!read_one(&reply) || !std::holds_alternative<diagnosethat::ipc::ServerHello>(reply.body)) {
    std::wcerr << L"Expected ServerHello\n";
    return 3;
  }
  std::wcout << L"ServerHello OK\n";

  diagnosethat::ipc::Envelope ping;
  ping.request_id = 2;
  ping.body = diagnosethat::ipc::Ping{99, NowMs()};
  diagnosethat::ipc::EncodeEnvelope(ping, &payload);
  diagnosethat::ipc::EncodeFrame(payload, &frame);
  if (!WriteExact(pipe, frame.data(), frame.size())) return 4;
  if (!read_one(&reply) || !std::holds_alternative<diagnosethat::ipc::Pong>(reply.body)) {
    std::wcerr << L"Expected Pong\n";
    return 5;
  }
  const auto& pong = std::get<diagnosethat::ipc::Pong>(reply.body);
  std::wcout << L"Pong OK nonce=" << pong.nonce << L" version="
             << pong.service_version.c_str() << L"\n";
  if (pong.nonce != 99) {
    CloseHandle(pipe);
    return 6;
  }

  // Mirror DiagnoseThat UI: handshake uses request_id=1; snapshot uses a separate id
  // (>=1000) so ServerHello cannot be mistaken for TimelineSnapshot.
  constexpr uint64_t kSnapshotRequestId = 1000;
  diagnosethat::ipc::Envelope snap_req;
  snap_req.request_id = kSnapshotRequestId;
  snap_req.body = diagnosethat::ipc::GetTimelineSnapshot{100, "System"};
  diagnosethat::ipc::EncodeEnvelope(snap_req, &payload);
  diagnosethat::ipc::EncodeFrame(payload, &frame);
  if (!WriteExact(pipe, frame.data(), frame.size())) {
    CloseHandle(pipe);
    return 7;
  }
  if (!read_one(&reply)) {
    std::wcerr << L"Failed to read TimelineSnapshot reply\n";
    CloseHandle(pipe);
    return 8;
  }
  if (std::holds_alternative<diagnosethat::ipc::ServerHello>(reply.body)) {
    std::wcerr << L"Expected TimelineSnapshot, got ServerHello (request_id collision)\n";
    CloseHandle(pipe);
    return 9;
  }
  if (!std::holds_alternative<diagnosethat::ipc::TimelineSnapshot>(reply.body)) {
    std::wcerr << L"Expected TimelineSnapshot\n";
    CloseHandle(pipe);
    return 10;
  }
  if (reply.request_id != kSnapshotRequestId) {
    std::wcerr << L"TimelineSnapshot request_id mismatch\n";
    CloseHandle(pipe);
    return 11;
  }
  const auto& snap = std::get<diagnosethat::ipc::TimelineSnapshot>(reply.body);
  std::wcout << L"TimelineSnapshot OK events=" << snap.events.size()
             << L" limit=" << snap.requested_limit << L"\n";
  CloseHandle(pipe);
  return snap.events.empty() ? 12 : 0;
}
