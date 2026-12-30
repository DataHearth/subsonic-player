import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'sheets.dart';
import 'subsonic.dart';
import 'theme.dart';
import 'widgets.dart';

/// Asks at which level [hit] is added to Streamline. True once a request
/// went through, whether it was added or only asked for.
Future<bool?> showAddSheet(BuildContext context, Outside hit) =>
    showUtSheet<bool>(
      context,
      title: 'Add to Streamline',
      builder: (_) => _AddBody(hit),
    );

/// Asks for what a page of the library lacks: the rest of [artist], and of
/// [album] when given. Both need an outside id.
Future<void> showAddMoreSheet(
  BuildContext context,
  FutureOr<Artist> artist, [
  Album? album,
]) {
  final hit = _outsideOf(artist, album);
  return showUtSheet(
    context,
    title: 'Add to Streamline',
    builder: (_) =>
        Loader<Outside>(future: hit, builder: (_, hit) => _AddBody(hit)),
  );
}

Future<Outside> _outsideOf(FutureOr<Artist> of, Album? album) async {
  final artist = await of;
  final artistId = artist.outsideId;
  if (artistId == null) {
    throw SubsonicError('Streamline cannot add this artist.');
  }
  final state = await app.api!.musicState(artistId, album?.outsideId);
  return album == null
      ? Outside.artist({
          'id': artistId,
          'name': artist.name,
          'state': state.artist,
        })
      : Outside.album({
          'id': album.outsideId,
          'name': album.name,
          'artistId': artistId,
          'artist': artist.name,
          'artistState': state.artist,
          'year': album.year,
          'state': state.album,
        });
}

class _Level {
  const _Level(this.kind, this.label, this.detail, this.state);
  final String kind, label, detail, state;
  bool get pickable => state == 'none';

  /// An artist is `library` once all its releases are wanted, on disk or not.
  String get said => switch (state) {
    'library' => kind == 'artist' ? 'Followed' : 'In your library',
    _ => 'Requested',
  };
}

class _AddBody extends StatefulWidget {
  const _AddBody(this.hit);
  final Outside hit;

  @override
  State<_AddBody> createState() => _AddBodyState();
}

class _AddBodyState extends State<_AddBody> {
  late final List<_Level> _levels = [
    if (widget.hit.kind == 'song')
      _Level('track', 'This track', widget.hit.title, widget.hit.state),
    if (widget.hit.kind != 'artist')
      _Level(
        'album',
        'The album',
        [widget.hit.album, ?widget.hit.year].join(' · '),
        widget.hit.albumState,
      ),
    _Level(
      'artist',
      'The artist',
      '${widget.hit.artist} · albums, EPs and singles',
      widget.hit.artistState,
    ),
  ];
  late String? _kind = _levels.first.pickable ? _levels.first.kind : null;
  bool _busy = false;
  String? _error;

  Future<void> _add() async {
    final hit = widget.hit;
    final kind = _kind!;
    setState(() {
      _busy = true;
      _error = null;
    });
    final String outcome;
    try {
      outcome = await app.api!.addMusic(
        kind: kind,
        id: switch (kind) {
          'track' => hit.id,
          'album' => hit.albumId!,
          _ => hit.artistId,
        },
        title: switch (kind) {
          'track' => hit.title,
          'album' => hit.album!,
          _ => hit.artist,
        },
        artistId: kind == 'artist' ? null : hit.artistId,
        artistName: kind == 'artist' ? null : hit.artist,
        albumId: kind == 'track' ? hit.albumId : null,
      );
    } on SubsonicError catch (e) {
      final message = e is ServerFault
          ? '${e.message} Your request may already be saved.'
          : e.message;
      if (!mounted) return toast(message);
      return setState(() {
        _busy = false;
        _error = message;
      });
    }
    toast(outcome == 'added' ? 'Added to Streamline' : 'Request sent');
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final t = UT.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final l in _levels)
          Opacity(
            opacity: l.pickable ? 1 : 0.5,
            child: Tap(
              onTap: l.pickable && !_busy
                  ? () => setState(() => _kind = l.kind)
                  : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Row(
                  children: [
                    UtRadioDot(on: _kind == l.kind),
                    const SizedBox(width: 16),
                    Expanded(
                      child: TwoLine(
                        l.label,
                        l.pickable ? l.detail : '${l.said} · ${l.detail}',
                        weight: 500,
                        subColor: t.tx3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: ts(13, 500, color: danger(t), height: 1.4),
            ),
          ),
        const SizedBox(height: 16),
        PillButton(
          _busy ? 'Adding…' : 'Add',
          onTap: _busy || _kind == null ? null : _add,
        ),
      ],
    );
  }
}
