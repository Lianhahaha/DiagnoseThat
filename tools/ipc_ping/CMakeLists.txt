# C++ Ping client for IPC validation (TASK-001)
cmake_minimum_required(VERSION 3.25)
project(DiagnoseThatIpcPing LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(diagnosethat_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../..")
add_executable(diagnosethat_ipc_ping diagnosethat_ipc_ping.cpp
  "${diagnosethat_ROOT}/shared/diagnosethat_protocol/cpp/diagnosethat_wire.cpp")
target_include_directories(diagnosethat_ipc_ping PRIVATE
  "${diagnosethat_ROOT}/shared/diagnosethat_protocol/cpp"
  "${diagnosethat_ROOT}/shared/diagnosethat_common/include")
target_link_libraries(diagnosethat_ipc_ping PRIVATE)
