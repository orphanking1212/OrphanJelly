import 'dart:io';

typedef LiveSocket = WebSocket;

Future<LiveSocket> openSocket(String url, Map<String, String> headers) =>
    WebSocket.connect(url, headers: headers);

const String browserName = '';
const String pageOrigin = '';
bool browserPlays(String type) => false;
void browserFullscreen(bool on) {}
void guardBack(void Function() onBack) {}
