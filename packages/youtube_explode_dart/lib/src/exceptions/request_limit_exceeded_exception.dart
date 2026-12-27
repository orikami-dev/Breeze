import 'package:http/http.dart';

import 'youtube_explode_exception.dart';

/// Exception thrown when a fatal failure occurs.
class RequestLimitExceededException extends YoutubeExplodeException {
  /// Initializes an instance of [RequestLimitExceededException]
  RequestLimitExceededException(super.message);

  /// Initializes an instance of [RequestLimitExceeded] with a [Response]
  RequestLimitExceededException.httpRequest(BaseResponse response) : super('''
Failed to perform an HTTP request to YouTube because of rate limiting.
This error indicates that YouTube thinks there were too many requests made from this IP and considers it suspicious.
To resolve this error, please wait some time and try again -or- try injecting an HttpClient that has cookies for an authenticated user.
Unfortunately, there's nothing the library can do to work around this error.
Request: ${response.request}
Response: $response
''');
}

/// Breeze 3.3: YouTube limits its watch pages for this address, or asks it
/// to prove « not a bot ». The player API has its own limit and may still
/// answer without a page.
class WatchPageRefusedException extends RequestLimitExceededException {
  /// Initializes an instance of [WatchPageRefusedException]
  WatchPageRefusedException({this.hint = 'limit'})
      : super('YouTube limits its watch pages.');

  /// Breeze 3.4.1: what YouTube answered, for the logs: `bot-check` or
  /// `limit` (too many requests).
  final String hint;
}

/// Breeze 3.4.1: YouTube gave a stream address and refuses it (HTTP 403).
class StreamRefusedException extends YoutubeExplodeException {
  /// Initializes an instance of [StreamRefusedException]
  StreamRefusedException(super.message, {required this.worthAnotherTry});

  /// Whether the next try has something new to offer (a new watch page).
  /// Asking again for the same thing only brings YouTube's limit closer.
  final bool worthAnotherTry;
}
