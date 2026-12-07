import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

/// The app's cache folder, which the OS may empty and "Clear cache" does.
/// Not the temp folder: on Android that one is wiped by every app update.
/// Set by [initCache]; unused on web.
late final Directory _root;

Future<void> initCache() async {
  if (kIsWeb) return;
  _root = await getApplicationCacheDirectory();
  // Downloads the last run left unfinished; none is running yet.
  for (final kind in ['audio', 'covers']) {
    final dir = cacheDir(kind);
    if (!dir.existsSync()) continue;
    for (final f in dir.listSync()) {
      if (f.path.endsWith('.part')) f.deleteSync();
    }
  }
}

const coverCacheBytes = 200 * 1024 * 1024;

Directory cacheDir(String kind) => Directory('${_root.path}/undertone/$kind');

/// A stable file for [key]; the key never reaches the file system as is.
File cacheFile(String kind, String key) =>
    File('${cacheDir(kind).path}/${md5.convert(utf8.encode(key))}');

/// Creates the folder and deletes the oldest files beyond [maxBytes], except
/// those whose path starts with [keep] (the track being played). Returns the
/// bytes freed.
// ponytail: oldest written goes first, not least recently played; track
// reads if that ever matters.
Future<int> trimCache(Directory dir, int maxBytes, {String? keep}) async {
  await dir.create(recursive: true);
  final files = [
    await for (final f in dir.list())
      if (f is File) (f, await f.stat()),
  ]..sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
  var total = 0, freed = 0;
  for (final (file, stat) in files) {
    total += stat.size;
    if (total <= maxBytes || keep != null && file.path.startsWith(keep)) {
      continue;
    }
    await file.delete();
    freed += stat.size;
  }
  return freed;
}

/// The most asked of the server in one request. Reverse proxies cap the size
/// of an answer: the test server's public route answers 500 above 32 MiB,
/// which a lossless track exceeds.
const rangePiece = 8 * 1024 * 1024;

/// The bytes of [url] from [start] to [end] (exclusive), fetched in ranges of
/// [rangePiece]. [onHead] gets the full length, if the server tells it.
Stream<List<int>> fetchRanged(
  Uri url, {
  int start = 0,
  int? end,
  void Function(int? total)? onHead,
}) async* {
  final client = HttpClient();
  try {
    var at = start;
    int? total;
    while (at < (end ?? total ?? at + 1)) {
      final stop = min(at + rangePiece, end ?? total ?? at + rangePiece);
      final req = await client.getUrl(url);
      req.headers.set(HttpHeaders.rangeHeader, 'bytes=$at-${stop - 1}');
      final res = await req.close();
      final type = res.headers.contentType?.mimeType ?? '';
      // The URL stays out of the errors: it carries the credentials.
      // Subsonic reports its own errors as a 200 with a JSON or XML body.
      if (type.startsWith('text/') || type.endsWith('json')) {
        throw const HttpException('The server sent no audio');
      }
      if (res.statusCode == HttpStatus.ok && at == 0) {
        // No range support: the whole file comes in this one answer.
        onHead?.call(res.contentLength < 0 ? null : res.contentLength);
        yield* res;
        return;
      }
      if (res.statusCode != HttpStatus.partialContent) {
        throw HttpException('HTTP ${res.statusCode}');
      }
      total = int.tryParse(
        (res.headers.value(HttpHeaders.contentRangeHeader) ?? '')
            .split('/')
            .last,
      );
      if (total == null) throw const HttpException('Unknown length');
      onHead?.call(total);
      await for (final bytes in res) {
        at += bytes.length;
        yield bytes;
      }
    }
  } finally {
    client.close(force: true);
  }
}

final _downloads = <String, Download>{};

/// The download of [url] into [file], started by the first call.
Download download(Uri url, File file) =>
    _downloads[file.path] ??= Download._(url, file);

/// Stops the downloads into any cache file but [paths]; those into other
/// folders (the offline downloads) go on.
void keepDownloads(Set<String> paths) {
  final cache = cacheDir('audio').path;
  _downloads.removeWhere((path, d) {
    if (paths.contains(path) || !path.startsWith(cache)) return false;
    d._cancelled = true;
    return true;
  });
}

/// A file being fetched, readable while it arrives.
class Download {
  Download._(Uri url, this.file) {
    done = _run(url);
  }

  static var _count = 0;

  final File file;

  /// Each attempt writes its own file: a cancelled one may still be cleaning
  /// up when the next starts.
  late final _part = File('${file.path}.${_count++}.part');

  int received = 0;
  int? total;
  Object? error;
  var _cancelled = false;
  final _head = Completer<void>();
  final _grew = StreamController<void>.broadcast();

  /// Completes when the length is known or the download failed.
  Future<void> get ready => _head.future;

  /// Completes when it ends, with [error] set if it failed.
  late final Future<void> done;

  Future<void> _run(Uri url) async {
    RandomAccessFile? out;
    try {
      await file.parent.create(recursive: true);
      out = await _part.open(mode: FileMode.write);
      final bytes = fetchRanged(
        url,
        onHead: (t) {
          total = t;
          if (!_head.isCompleted) _head.complete();
        },
      );
      await for (final b in bytes) {
        if (_cancelled) throw const HttpException('Cancelled');
        await out.writeFrom(b);
        received += b.length;
        _grew.add(null);
      }
      await out.close();
      out = null;
      await _part.rename(file.path);
      total = received;
    } on Object catch (e) {
      error = e;
      await out?.close();
      if (_part.existsSync()) _part.deleteSync();
    } finally {
      if (_downloads[file.path] == this) _downloads.remove(file.path);
      if (!_head.isCompleted) _head.complete();
      _grew.add(null);
    }
  }

  /// The bytes from [start] to [end] (exclusive), as they arrive.
  Stream<List<int>> read(int start, int? end) async* {
    await ready;
    if (error != null) throw error!;
    RandomAccessFile raf;
    try {
      raf = await _part.open();
    } on FileSystemException {
      // Finished in the meantime.
      raf = await file.open();
    }
    try {
      var at = start;
      while (true) {
        if (error != null) throw error!;
        final stop = min(received, end ?? received);
        final last = end ?? total;
        if (at < stop) {
          await raf.setPosition(at);
          final b = await raf.read(min(stop - at, 64 * 1024));
          at += b.length;
          yield b;
        } else if (last != null && at >= last) {
          break;
        } else {
          await _grew.stream.first;
        }
      }
    } finally {
      await raf.close();
    }
  }
}

/// Cover art kept on disk: [key] names it there, [url] fetches it once.
ImageProvider coverImage(String url, String key) =>
    kIsWeb ? NetworkImage(url) : _DiskImage(url, key);

class _DiskImage extends ImageProvider<_DiskImage> {
  const _DiskImage(this.url, this.key);
  final String url, key;

  @override
  Future<_DiskImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_DiskImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final file = cacheFile('covers', key);
    Uint8List bytes;
    if (await file.exists()) {
      bytes = await file.readAsBytes();
    } else {
      final res = await http.get(Uri.parse(url));
      // Subsonic reports errors as a 200 with a JSON or XML body.
      if (res.statusCode != 200 ||
          !(res.headers['content-type'] ?? '').startsWith('image/')) {
        throw Exception('No cover art (${res.statusCode})');
      }
      bytes = res.bodyBytes;
      // Renamed into place so a half-written file is never read as a cover.
      final part = File('${file.path}.part');
      await part.writeAsBytes(bytes);
      await part.rename(file.path);
    }
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) => other is _DiskImage && other.key == key;

  @override
  int get hashCode => key.hashCode;
}
