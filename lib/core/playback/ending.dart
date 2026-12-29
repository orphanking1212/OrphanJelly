/// The player calls a video finished whenever nothing more arrives, also when
/// the connection broke halfway. Only the last bit of a video is its end.
bool reallyEnded(Duration at, Duration length) {
  if (length <= Duration.zero) return at > const Duration(seconds: 30);
  final slack = length * .02;
  final allowed =
      slack > const Duration(seconds: 20) ? slack : const Duration(seconds: 20);
  // A clip shorter than that still has to get past its middle.
  final from = length - allowed;
  return at >= (from > length * .5 ? from : length * .5);
}
