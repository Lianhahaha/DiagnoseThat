/// Shared Dart constants matching diagnosethat/constants.hpp

const String kProductName = 'DiagnoseThat';
const String kServiceName = 'DiagnoseThatService';
const String kPipeName = r'\\.\pipe\DiagnoseThatService';
const String kAppVersion = '1.5.0';
const String kServiceVersionExpected = '1.5.0';
const int kProtocolVersion = 1;
const int kMaxFramePayloadBytes = 2 * 1024 * 1024;
const int kFrameMagic0 = 0x44; // D
const int kFrameMagic1 = 0x54; // T
const int kFrameMagic2 = 0x48; // H
const int kFrameMagic3 = 0x54; // T
