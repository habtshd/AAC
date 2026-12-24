import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_file_open.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';

/// Devices that use the app without a registered account.
class AdminDevicesView extends StatefulWidget {
  const AdminDevicesView({super.key, required this.api});

  final AccountApi api;

  @override
  State<AdminDevicesView> createState() => _AdminDevicesViewState();
}

class _AdminDevicesViewState extends State<AdminDevicesView> {
  static const _pageSize = 25;

  List<Map<String, dynamic>> _devices = const [];
  int _total = 0;
  int _page = 1;
  Map<String, dynamic> _totals = const {};
  String _status = '';
  String _query = '';
  bool _loading = true;
  String? _error;
  int _gen = 0;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final gen = ++_gen;
    setState(() => _loading = true);
    try {
      final r = await widget.api.adminGet('/api/admin/devices',
          query: {'q': _query, 'status': _status, 'page': _page, 'page_size': _pageSize});
      if (!mounted || gen != _gen) return;
      final totals = asMap(r['totals']);
      setState(() {
        _devices = asMaps(r['devices']);
        _total = asInt(r['total']);
        _totals = totals;
        _error = null;
        _loading = false;
      });
    } on AccountApiException catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  bool _converting = false;

  /// Registers every remaining No-Account Device, one server batch at a time.
  Future<void> _convertAll() async {
    setState(() => _converting = true);
    var done = 0;
    var failed = 0;
    String? error;
    try {
      for (var i = 0; i < 200; i++) {
        final r = await widget.api.adminPost('/api/admin/devices/convert-all', const {});
        done += asInt(r['converted']);
        failed += asInt(r['failed']);
        if (asInt(r['remaining']) == 0 || asInt(r['converted']) + asInt(r['failed']) == 0) break;
      }
    } on AccountApiException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    setState(() => _converting = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error ?? 'Registered $done device(s)${failed > 0 ? ', $failed failed' : ''}.')));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'No-Account Devices',
            subtitle:
                'Devices that use the app without signing up. A device gets a caregiver account once it has saved something; its data stays with it.',
            actions: [
              FilledButton.icon(
                onPressed: _converting ? null : _convertAll,
                icon: const Icon(Icons.how_to_reg),
                label: Text(_converting ? 'Registering…' : 'Register all now'),
              ),
              SquareIconButton(icon: Icons.refresh, tooltip: 'Refresh', onPressed: _load),
            ],
          ),
          CardGrid(minWidth: 210, children: [
            StatCard(
                label: 'Identified devices',
                value: '${asInt(_totals['total'])}',
                icon: Icons.devices_other,
                color: AdminColors.trial,
                hint: 'Every device that opened the app online'),
            StatCard(
                label: 'Active devices',
                value: '${asInt(_totals['active'])}',
                icon: Icons.bolt,
                color: AdminColors.good,
                hint: 'Used in the last ${asInt(_totals['active_days'])} days'),
            StatCard(
                label: 'Converted to accounts',
                value: '${asInt(_totals['converted'])}',
                icon: Icons.link,
                color: AdminColors.good,
                hint:
                    '${fmtPercent(asInt(_totals['converted']), asInt(_totals['total']))} of all devices'),
            StatCard(
                label: 'Credentials confirmed',
                value: '${asInt(_totals['confirmed'])}',
                icon: Icons.verified_user_outlined,
                hint: '${asInt(_totals['pending'])} waiting for their owner'),
          ]),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in const [
              ['', 'All'],
              ['none', 'Not converted'],
              ['pending', 'Account ready'],
              ['confirmed', 'Confirmed'],
              ['registered', 'Registered by hand'],
            ])
              ChoiceChip(
                label: Text(f[1]),
                selected: _status == f[0],
                onSelected: (_) {
                  _status = f[0];
                  _page = 1;
                  _load();
                },
              ),
          ]),
          const SizedBox(height: 18),
          SizedBox(
            width: 320,
            height: 40,
            child: TextField(
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                prefixIcon: const Icon(Icons.search, size: 19),
                hintText: 'Search device ID or name',
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AdminColors.line)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AdminColors.line)),
              ),
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), () {
                  if (!mounted || v.trim() == _query) return;
                  _query = v.trim();
                  _page = 1;
                  _load();
                });
              },
            ),
          ),
          const SizedBox(height: 14),
          Expanded(child: _table()),
        ],
      ),
    );
  }

  Widget _table() {
    if (_loading && _devices.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _devices.isEmpty) {
      return ErrorState(_error!, onRetry: _load);
    }
    String n(Object? v) => v is num ? '${v.toInt()}' : '—';
    return Panel(
      padding: EdgeInsets.zero,
      child: Expanded(
        child: Column(
          children: [
            Expanded(
              child: _devices.isEmpty
                  ? EmptyState(_query.isEmpty && _status.isEmpty
                      ? 'No device has opened the app online yet.'
                      : 'No devices match this filter.')
                  : LayoutBuilder(builder: (context, c) {
                      return ClipRRect(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                        child: SingleChildScrollView(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minWidth: c.maxWidth),
                              child: DataTable(
                                showCheckboxColumn: false,
                                dataRowMinHeight: 56,
                                dataRowMaxHeight: 60,
                                headingRowHeight: 44,
                                columnSpacing: 32,
                                horizontalMargin: 20,
                                dividerThickness: 0.7,
                                headingRowColor:
                                    WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                                headingTextStyle: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.6,
                                    color: AdminColors.muted),
                                columns: [
                                  for (final h in const [
                                    'Device',
                                    'First seen',
                                    'Last activity',
                                    'Images',
                                    'Status',
                                    'Username',
                                    'Converted',
                                    'Words',
                                    '',
                                  ])
                                    DataColumn(label: Text(h.toUpperCase())),
                                ],
                                rows: [
                                  for (final d in _devices)
                                    DataRow(
                                        onSelectChanged: (_) => showDialog<void>(
                                            context: context,
                                            builder: (_) => DeviceContentDialog(
                                                api: widget.api, id: '${d['id']}')),
                                        cells: [
                                      DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                                        const Icon(Icons.devices_other,
                                            size: 20, color: AdminColors.muted),
                                        const SizedBox(width: 10),
                                        Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('${d['id']}',
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w600)),
                                            if ('${d['name']}'.isNotEmpty)
                                              Text('${d['name']}',
                                                  style: const TextStyle(
                                                      fontSize: 12,
                                                      color: AdminColors.muted)),
                                          ],
                                        ),
                                      ])),
                                      DataCell(Text(fmtDate(asIntOrNull(d['first_seen'])))),
                                      DataCell(Text(ago(asIntOrNull(d['last_activity'])))),
                                      DataCell(Text(n(d['images']))),
                                      DataCell(_conversionPill('${d['conversion']}')),
                                      DataCell(Text('${d['username'] ?? '—'}')),
                                      DataCell(Text(fmtDate(asIntOrNull(d['converted_at'])))),
                                      DataCell(Text(n(d['custom_words']))),
                                      const DataCell(Icon(Icons.chevron_right, color: AdminColors.muted)),
                                    ]),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 12, 6),
              child: PagerBar(
                page: _page,
                pageSize: _pageSize,
                total: _total,
                onPage: (p) {
                  _page = p;
                  _load();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _conversionPill(String status) {
  switch (status) {
    case 'confirmed':
      return const Pill('Confirmed', color: AdminColors.good);
    case 'pending':
      return const Pill('Account ready', color: AdminColors.trial);
    case 'registered':
      return const Pill('Registered', color: AdminColors.free);
    default:
      return const Pill('Not converted', color: AdminColors.muted);
  }
}

String _firstText(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v is String && v.trim().isNotEmpty) return v.trim();
  }
  return '';
}

/// Shows the custom words, categories and favourites a device added.
class DeviceContentDialog extends StatelessWidget {
  const DeviceContentDialog({super.key, required this.api, required this.id});

  final AccountApi api;
  final String id;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text('Device $id',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close)),
              ]),
              const SizedBox(height: 6),
              Expanded(
                child: AsyncPanel<Map<dynamic, dynamic>>(
                  minHeight: 160,
                  load: () => api.adminGet('/api/admin/devices/$id/content'),
                  builder: (context, r) {
                    final items = asMaps(r['items']);
                    final cats = asMaps(r['categories']);
                    final favs = asMaps(r['favorites']);
                    if (items.isEmpty && cats.isEmpty && favs.isEmpty) {
                      return const EmptyState('This device has not added any items yet.');
                    }
                    return ListView(shrinkWrap: true, children: [
                      _head('Custom words', items.length),
                      for (final it in items) _ItemTile(api: api, item: it),
                      _head('Categories', cats.length),
                      for (final c in cats)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.folder_outlined, size: 20),
                          title: Text(_firstText(c, ['name_en', 'name_am', 'name_om', 'name_ti']).isEmpty
                              ? 'Category ${c['id']}'
                              : _firstText(c, ['name_en', 'name_am', 'name_om', 'name_ti'])),
                        ),
                      _head('Favorites', favs.length),
                      for (final f in favs)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.star_outline, size: 20),
                          title: Text('${f['tile_key']}'),
                        ),
                    ]);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _head(String t, int n) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
        child: Text('${t.toUpperCase()}  ·  $n',
            style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AdminColors.muted)),
      );
}

class _ItemTile extends StatefulWidget {
  const _ItemTile({required this.api, required this.item});
  final AccountApi api;
  final Map<String, dynamic> item;

  @override
  State<_ItemTile> createState() => _ItemTileState();
}

class _ItemTileState extends State<_ItemTile> {
  AudioPlayer? _player;
  bool _playing = false;

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  String? get _image => widget.api.mediaUrl(
      _firstText(widget.item, ['image_path', 'symbol_path']));
  String? get _audio => widget.api.mediaUrl(_firstText(
      widget.item, ['audio_path', 'audio_am', 'audio_en', 'audio_om', 'audio_ti']));

  Future<void> _toggle() async {
    final url = _audio;
    if (url == null) return;
    final p = _player ??= AudioPlayer()
      ..onPlayerComplete.listen((_) {
        if (mounted) setState(() => _playing = false);
      });
    if (_playing) {
      await p.stop();
      if (mounted) setState(() => _playing = false);
      return;
    }
    setState(() => _playing = true);
    try {
      await p.play(UrlSource(url));
    } catch (_) {
      if (mounted) setState(() => _playing = false);
    }
  }

  void _viewImage(String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: Stack(children: [
          InteractiveViewer(
            child: Image.network(url, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(40), child: Text('Image could not be loaded'))),
          ),
          Positioned(
            right: 4,
            top: 4,
            child: Row(children: [
              IconButton.filledTonal(
                  tooltip: 'Download',
                  onPressed: () => openOrDownload(url, url.split('/').last, download: true),
                  icon: const Icon(Icons.download)),
              const SizedBox(width: 4),
              IconButton.filledTonal(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    final title = _firstText(it, ['label_en', 'label_am', 'label_om', 'label_ti']);
    final image = _image;
    final audio = _audio;
    return ListTile(
      dense: true,
      leading: GestureDetector(
        onTap: image == null ? null : () => _viewImage(image),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(8),
          ),
          clipBehavior: Clip.antiAlias,
          child: image == null
              ? const Icon(Icons.image_not_supported_outlined,
                  size: 20, color: AdminColors.muted)
              : Image.network(image,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.broken_image_outlined, size: 20)),
        ),
      ),
      title: Text(title.isEmpty ? 'Item ${it['id']}' : title),
      subtitle: Text([
        for (final k in ['label_am', 'label_om', 'label_ti'])
          if (_firstText(it, [k]).isNotEmpty &&
              _firstText(it, [k]) != _firstText(it, ['label_en']) &&
              _firstText(it, [k]) != title)
            _firstText(it, [k]),
        if (_firstText(it, ['word_type']).isNotEmpty) _firstText(it, ['word_type']),
      ].join(' · ')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (image != null)
          IconButton(
              tooltip: 'Download image',
              icon: const Icon(Icons.image_outlined, size: 20),
              onPressed: () => openOrDownload(image, image.split('/').last, download: true)),
        if (audio != null) ...[
          IconButton(
              tooltip: _playing ? 'Stop' : 'Play audio',
              icon: Icon(_playing ? Icons.stop_circle_outlined : Icons.play_circle_outline,
                  size: 22),
              onPressed: _toggle),
          IconButton(
              tooltip: 'Download audio',
              icon: const Icon(Icons.download_outlined, size: 20),
              onPressed: () => openOrDownload(audio, audio.split('/').last, download: true)),
        ] else
          const Icon(Icons.volume_off_outlined, size: 18, color: AdminColors.muted),
      ]),
    );
  }
}
