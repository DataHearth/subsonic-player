import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// What [checkStream] found behind a station's link. [url] is what the player
/// can open: the link itself, or the stream a playlist file names. [problem]
/// says why it may not play; [refused] that it surely won't.
typedef StreamCheck = ({String url, String? problem, bool refused});

@visibleForTesting
http.Client Function() streamClient = http.Client.new;

const _patience = Duration(seconds: 8);

/// Enough to tell a playlist file and read its first entry.
const _peek = 4096;

const _wanted = 'Use the direct link to the stream (MP3, AAC, Ogg or HLS).';

final _youTube = RegExp(r'(^|\.)(youtube(-nocookie)?\.com|youtu\.be)$');

/// Opens [link] as the player would, to tell an audio stream from the other
/// links people have for a radio: its web page, or a .pls or .m3u file, which
/// the player can't read but which names the stream.
Future<StreamCheck> checkStream(String link) => _check(link, 3);

Future<StreamCheck> _check(String link, int hops) async {
  StreamCheck ok(String url) => (url: url, problem: null, refused: false);
  StreamCheck doubt(String why) => (url: link, problem: why, refused: false);
  StreamCheck no(String why) => (url: link, problem: why, refused: true);

  final uri = Uri.tryParse(link);
  if (uri == null ||
      !(uri.isScheme('http') || uri.isScheme('https')) ||
      uri.host.isEmpty) {
    return no('Enter an http or https stream URL');
  }
  if (_youTube.hasMatch(uri.host.toLowerCase())) {
    return no('A YouTube link is a video page, not an audio stream. $_wanted');
  }
  // A browser only reads the answers of the few stations that let any site
  // do it.
  if (kIsWeb) return ok(link);

  final client = streamClient();
  final int status;
  final String type;
  final bytes = <int>[];
  try {
    final res = await client.send(http.Request('GET', uri)).timeout(_patience);
    status = res.statusCode;
    type = (res.headers['content-type'] ?? '').split(';').first.toLowerCase();
    // A live stream never ends: only its start is read.
    await for (final chunk in res.stream.timeout(_patience)) {
      bytes.addAll(chunk);
      if (bytes.length >= _peek) break;
    }
  } on Exception {
    // Also how an old Shoutcast server ends here, which the player can read.
    return doubt('No answer from this link.');
  } finally {
    client.close();
  }
  if (status >= 400) return doubt('This link answers with HTTP $status.');

  final text = utf8.decode(bytes, allowMalformed: true).trimLeft();
  final start = text.toLowerCase();
  if (type == 'text/html' ||
      start.startsWith('<!doctype html') ||
      start.startsWith('<html')) {
    return no('This is a web page, not an audio stream. $_wanted');
  }

  final String? entry;
  if (start.startsWith('[playlist]')) {
    entry = RegExp(
      r'^\s*file\d+\s*=\s*(\S+)',
      multiLine: true,
      caseSensitive: false,
    ).firstMatch(text)?[1];
  } else if (start.startsWith('#extm3u') ||
      type.endsWith('mpegurl') ||
      uri.path.toLowerCase().endsWith('.m3u')) {
    if (text.contains('#EXT-X-')) {
      // just_audio knows HLS by the extension only, of the path or else of
      // the fragment, which is never sent.
      return ok(
        uri.path.toLowerCase().endsWith('.m3u8')
            ? link
            : '${uri.replace(fragment: 'live.m3u8')}',
      );
    }
    entry = const LineSplitter()
        .convert(text)
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .firstOrNull;
  } else {
    final audio =
        type.isEmpty ||
        type.startsWith('audio/') ||
        type.startsWith('video/') ||
        const {
          'application/ogg',
          'application/octet-stream',
          'application/dash+xml',
        }.contains(type);
    return audio
        ? ok(link)
        : doubt('This link gives $type, which may not be audio.');
  }
  final next = entry == null ? null : Uri.tryParse(entry);
  if (next == null || hops == 0) {
    return no('This playlist file names no stream. $_wanted');
  }
  return _check('${uri.resolveUri(next)}', hops - 1);
}
