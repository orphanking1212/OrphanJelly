import 'dart:math';
import '../api/device_identity.dart';
import 'jellyfin_api.dart';

Map<String, String> _common(Session s, String itemId, int startTicks,
        {int? audioIndex, int? subtitleIndex}) =>
    {
      'DeviceId': DeviceIdentity.id,
      'MediaSourceId': itemId,
      'VideoCodec': 'h264',
      'AudioCodec': 'aac',
      'MaxStreamingBitrate': '20000000',
      'TranscodingMaxAudioChannels': '2',
      'h264-profile': 'high,main,baseline,constrainedbaseline',
      'h264-level': '41',
      'PlaySessionId': Random().nextInt(1 << 30).toRadixString(16),
      'ApiKey': s.token,
      if (startTicks > 0) 'StartTimeTicks': '$startTicks',
      if (audioIndex != null) 'AudioStreamIndex': '$audioIndex',
      if (subtitleIndex != null) ...{
        'SubtitleStreamIndex': '$subtitleIndex',
        'SubtitleMethod': 'Encode',
      },
    };

/// Plays on almost anything with a video player (Chromecast, Roku).
/// The server converts it to H.264 + AAC so the TV never has to cope with
/// the original file.
String castHlsUrl(Session s, String itemId,
        {int startTicks = 0, int? audioIndex, int? subtitleIndex}) =>
    Uri.parse('${s.baseUrl}/Videos/$itemId/master.m3u8').replace(
      queryParameters: {
        ..._common(s, itemId, startTicks,
            audioIndex: audioIndex, subtitleIndex: subtitleIndex),
        'SegmentContainer': 'ts',
        'MinSegments': '1',
        'BreakOnNonKeyFrames': 'true',
      },
    ).toString();

/// Plain MP4 stream, which most DLNA televisions prefer over HLS.
String castMp4Url(Session s, String itemId,
        {int startTicks = 0, int? audioIndex, int? subtitleIndex}) =>
    Uri.parse('${s.baseUrl}/Videos/$itemId/stream.mp4').replace(
      queryParameters: _common(s, itemId, startTicks,
          audioIndex: audioIndex, subtitleIndex: subtitleIndex),
    ).toString();
