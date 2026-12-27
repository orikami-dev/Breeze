import 'package:meta/meta.dart';

import 'pages/watch_page.dart';

/// Breeze 3.3: what the player API needs from a watch page: who asks
/// (visitor id, cookies) and the player's timestamp. None of it belongs to
/// one video, so one page (about 1 MB) serves the songs of the next hours
/// instead of one page per song: faster starts, and far fewer requests
/// before YouTube limits them.
@internal
class WatchSession {
  WatchSession({
    required this.visitorData,
    required this.signatureTimestamp,
    required this.cookieString,
    required this.at,
    required this.videoId,
  });

  factory WatchSession.of(WatchPage page, DateTime at) => WatchSession(
        visitorData: page.ytCfg['INNERTUBE_CONTEXT']?['client']?['visitorData']
            as String?,
        signatureTimestamp: page.ytCfg['STS']?.toString(),
        cookieString: page.cookieString,
        at: at,
        videoId: page.videoId.value,
      );

  /// How long one page serves.
  static const keptFor = Duration(hours: 2);

  final String? visitorData;
  final String? signatureTimestamp;
  final String cookieString;
  final DateTime at;

  /// The video whose page it was.
  final String videoId;

  bool isFresh(DateTime now) => now.difference(at) < keptFor;

  /// Breeze 3.4.1: the page was asked for this very song, just now. If
  /// YouTube refuses the song all the same, another page changes nothing.
  bool isNewFor(String video, DateTime now) =>
      videoId == video && now.difference(at) < const Duration(minutes: 2);
}
