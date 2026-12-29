import 'dart:io';

typedef LiveSocket = WebSocket;

Future<LiveSocket> openSocket(String url, Map<String, String> headers) =>
    WebSocket.connect(url, headers: headers);

const String browserName = '';
const String pageOrigin = '';
const bool inShell = false;
bool browserPlays(String type) => false;
void browserFullscreen(bool on) {}
void guardBack(void Function() onBack) {}
void browserPrepare(int player) {}
void browserEnhance(int player, int video, int voice, bool even) {}
void browserEnhanceEnd(int player) {}
bool get browserHasPip => false;
Future<void> browserPip(int player) async {}
