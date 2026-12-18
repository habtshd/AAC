import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../services/account_api.dart';
import 'admin_file_open.dart';
import 'admin_ui.dart';
import 'admin_widgets.dart';

/// No-Account Devices: every installation the server has seen, how many were
/// turned into registered caregiver accounts, and what happened to each one.
class AdminDevicesView extends StatefulWidget {
  const AdminDevicesView({super.key, required this.api});

  final AccountApi api;

  @override
  State<AdminDevicesView> createState() => _AdminDevicesViewState();
}

class _AdminDevicesViewState extends State<AdminDevicesView> {
  static const _pageSize = 25;

  List<Map<String, dynamic>> _devices = const [];
  Map<String, dynamic> _totals = const {};
  Map<String, dynamic> _analytics = const {};
  int _total = 0;
  int _page = 1;
  String _query = '';
  String _filter = 'all';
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
      final r = await widget.api.adminGet('/api/admin/devices', query: {
        'q': _query,
        'page': _page,
        'page_size': _pageSize,
        if (_filter != 'all') 'status': _filter,
      });
      Map<String, dynamic> analytics = const {};
      try {
        analytics =
            asMap(await widget.api.adminGet('/api/admin/devices/analytics'));
      } on AccountApiException {
        // The list still works without the chart.
      }
      if (!mounted || gen != _gen) return;
      setState(() {
        _devices = asMaps(r['devices']);
        _total = asInt(r['total']);
        _totals = asMap(r['totals']);
        _analytics = analytics;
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

  static String statusLabel(String s) => switch (s) {
        'converted' => 'Converted',
        'linked' => 'Linked to account',
        'registered' => 'Registered by hand',
        _ => 'Not converted',
      };

  static Color statusColor(String s) => switch (s) {
        'converted' => AdminColors.good,
        'linked' => AdminColors.brand,
        'registered' => AdminColors.pro,
        _ => AdminColors.trial,
      };

  @override
  Widget build(BuildContext context) {
    final total = asInt(_totals['total']);
    final converted = asInt(_totals['converted']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHeader(
              title: 'No-Account Devices',
              subtitle:
                  'Each device is recognised by a random installation ID and turned into a registered caregiver account automatically.',
              actions: [
                SquareIconButton(
                    icon: Icons.refresh, tooltip: 'Refresh', onPressed: _load),
              ],
            ),
            CardGrid(minWidth: 200, children: [
              StatCard(
                  label: 'Identified devices',
                  value: '$total',
                  icon: Icons.devices_other,
                  hint: 'Every installation seen online'),
              StatCard(
                  label: 'Active devices',
                  value: '${asInt(_totals['active'])}',
                  icon: Icons.bolt_outlined,
                  color: AdminColors.good,
                  hint: 'Used in the last 30 days'),
              StatCard(
                  label: 'Converted to accounts',
                  value: '$converted',
                  icon: Icons.how_to_reg_outlined,
                  color: AdminColors.brand,
                  hint: '${fmtPercent(converted, total)} of all devices'),
              StatCard(
                  label: 'Linked to an account',
                  value: '${asInt(_totals['linked'])}',
                  icon: Icons.link,
                  hint: 'A signed-in person linked it'),
              StatCard(
                  label: 'Not converted yet',
                  value: '${asInt(_totals['without_account'])}',
                  icon: Icons.hourglass_empty,
                  color: AdminColors.trial,
                  hint: 'Waiting for the next app open'),
              StatCard(
                  label: 'Awaiting setup',
                  value: '${asInt(_totals['awaiting_setup'])}',
                  icon: Icons.key_outlined,
                  color: AdminColors.warn,
                  hint: 'Still on the temporary code'),
            ]),
            const SizedBox(height: 16),
            _conversionPanel(),
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentTabs(
                  selected: _filter,
                  onSelected: (v) {
                    _filter = v;
                    _page = 1;
                    _load();
                  },
                  items: [
                    SegmentItem('all', 'All', count: total),
                    SegmentItem('converted', 'Converted', count: converted),
                    SegmentItem('linked', 'Linked',
                        count: asInt(_totals['linked'])),
                    SegmentItem('registered', 'Registered',
                        count: asInt(_totals['registered'])),
                    SegmentItem('not_converted', 'Not converted',
                        count: asInt(_totals['without_account'])),
                  ],
                ),
                SizedBox(
                  width: 300,
                  height: 40,
                  child: TextField(
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white,
                      prefixIcon: const Icon(Icons.search, size: 19),
                      hintText: 'Search device ID, name or username',
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide:
                              const BorderSide(color: AdminColors.line)),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide:
                              const BorderSide(color: AdminColors.line)),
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
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(height: 560, child: _table()),
          ],
        ),
      ),
    );
  }

  Widget _conversionPanel() {
    final series = asMaps(_analytics['converted_30d']);
    if (series.isEmpty) return const SizedBox.shrink();
    final m = asMap(_analytics['migrations']);
    final last30 = series.fold<int>(0, (a, e) => a + asInt(e['count']));
    final review = asInt(m['needs_review']);
    return Panel(
      key: const Key('admin_devices_conversion_panel'),
      title: 'Conversions to registered accounts',
      subtitle:
          '$last30 device(s) converted in the last 30 days · ${asInt(m['verified'])} migration(s) verified'
          '${review > 0 ? ' · $review need review' : ''} · ${asInt(m['images_moved'])} image(s) moved to accounts',
      child: SizedBox(
        height: 190,
        child: AdminChart(
          kind: ChartKind.bar,
          height: 190,
          labels: [for (final e in series) fmtDay(asInt(e['day']))],
          series: [
            ChartSeries('Converted', AdminColors.brand,
                [for (final e in series) asInt(e['count']).toDouble()]),
          ],
        ),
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
                  ? EmptyState(_query.isEmpty && _filter == 'all'
                      ? 'No devices have opened the app online yet.'
                      : 'No devices match this search.')
                  : LayoutBuilder(builder: (context, c) {
                      return ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16)),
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
                                columnSpacing: 28,
                                horizontalMargin: 20,
                                dividerThickness: 0.7,
                                headingRowColor: WidgetStateProperty.all(
                                    const Color(0xFFF8FAFC)),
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
                                    'Converted on',
                                    '',
                                  ])
                                    DataColumn(label: Text(h.toUpperCase())),
                                ],
                                rows: [
                                  for (final d in _devices)
                                    DataRow(
                                        onSelectChanged: (_) =>
                                            showDialog<void>(
                                                context: context,
                                                builder: (_) =>
                                                    DeviceContentDialog(
                                                        api: widget.api,
                                                        id: '${d['id']}')),
                                        cells: [
                                          DataCell(Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.devices_other,
                                                    size: 20,
                                                    color: AdminColors.muted),
                                                const SizedBox(width: 10),
                                                Text('${d['id']}',
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600)),
                                              ])),
                                          DataCell(Text(fmtDate(asIntOrNull(
                                              d['first_seen_at'] ??
                                                  d['created_at'])))),
                                          DataCell(Text(ago(asIntOrNull(
                                              d['last_activity'])))),
                                          DataCell(Text(n(d['images']))),
                                          DataCell(Pill(
                                              statusLabel('${d['status']}'),
                                              color: statusColor(
                                                  '${d['status']}'))),
                                          DataCell(Text(
                                              (d['username'] ?? '')
                                                      .toString()
                                                      .isEmpty
                                                  ? '—'
                                                  : '${d['username']}',
                                              style: const TextStyle(
                                                  fontWeight:
                                                      FontWeight.w600))),
                                          DataCell(Text(fmtDate(
                                              asIntOrNull(d['converted_at'])))),
                                          const DataCell(Icon(
                                              Icons.chevron_right,
                                              color: AdminColors.muted)),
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

String _firstText(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v is String && v.trim().isNotEmpty) return v.trim();
  }
  return '';
}

/// Shows what a device added, and what happened when it became an account.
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
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                IconButton(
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
                    final device = asMap(r['device']);
                    final header = _AccountSummary(api: api, device: device);
                    if (items.isEmpty && cats.isEmpty && favs.isEmpty) {
                      return ListView(shrinkWrap: true, children: [
                        header,
                        const EmptyState(
                            'This device has not added any items yet.'),
                      ]);
                    }
                    return ListView(shrinkWrap: true, children: [
                      header,
                      _head('Custom words', items.length),
                      for (final it in items) _ItemTile(api: api, item: it),
                      _head('Categories', cats.length),
                      for (final c in cats)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.folder_outlined, size: 20),
                          title: Text(_firstText(c, [
                            'name_en',
                            'name_am',
                            'name_om',
                            'name_ti'
                          ]).isEmpty
                              ? 'Category ${c['id']}'
                              : _firstText(c, [
                                  'name_en',
                                  'name_am',
                                  'name_om',
                                  'name_ti'
                                ])),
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

  String? get _image => widget.api
      .mediaUrl(_firstText(widget.item, ['image_path', 'symbol_path']));
  String? get _audio => widget.api.mediaUrl(_firstText(widget.item,
      ['audio_path', 'audio_am', 'audio_en', 'audio_om', 'audio_ti']));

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
            child: Image.network(url,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(40),
                    child: Text('Image could not be loaded'))),
          ),
          Positioned(
            right: 4,
            top: 4,
            child: Row(children: [
              IconButton.filledTonal(
                  tooltip: 'Download',
                  onPressed: () =>
                      openOrDownload(url, url.split('/').last, download: true),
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
    final title =
        _firstText(it, ['label_en', 'label_am', 'label_om', 'label_ti']);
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
        if (_firstText(it, ['word_type']).isNotEmpty)
          _firstText(it, ['word_type']),
      ].join(' · ')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (image != null)
          IconButton(
              tooltip: 'Download image',
              icon: const Icon(Icons.image_outlined, size: 20),
              onPressed: () =>
                  openOrDownload(image, image.split('/').last, download: true)),
        if (audio != null) ...[
          IconButton(
              tooltip: _playing ? 'Stop' : 'Play audio',
              icon: Icon(
                  _playing
                      ? Icons.stop_circle_outlined
                      : Icons.play_circle_outline,
                  size: 22),
              onPressed: _toggle),
          IconButton(
              tooltip: 'Download audio',
              icon: const Icon(Icons.download_outlined, size: 20),
              onPressed: () =>
                  openOrDownload(audio, audio.split('/').last, download: true)),
        ] else
          const Icon(Icons.volume_off_outlined,
              size: 18, color: AdminColors.muted),
      ]),
    );
  }
}

/// Conversion details for one device, plus the admin recovery action.
class _AccountSummary extends StatefulWidget {
  const _AccountSummary({required this.api, required this.device});
  final AccountApi api;
  final Map<String, dynamic> device;

  @override
  State<_AccountSummary> createState() => _AccountSummaryState();
}

class _AccountSummaryState extends State<_AccountSummary> {
  String? _code;
  String? _error;
  bool _busy = false;

  Future<void> _reset(String accountId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Issue a new temporary code?'),
        content: const Text(
            'The caregiver must then choose their own password again. Their old password stops working. Give the new code only to the account owner.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Issue new code')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.api.adminPost(
          '/api/admin/device-accounts/$accountId/reset-code', const {});
      if (mounted) setState(() => _code = '${r['temp_code']}');
    } on AccountApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.device;
    final status = '${d['status'] ?? ''}';
    final mig = asMap(d['migration']);
    final accountId = (d['account_id'] ?? '').toString();
    final lines = <String>[
      'Status: ${_AdminDevicesViewState.statusLabel(status)}',
      if ((d['username'] ?? '').toString().isNotEmpty)
        'Username: ${d['username']}',
      if (d['converted_at'] != null)
        'Converted: ${fmtDateTime(asIntOrNull(d['converted_at']))}',
      if (d['credentials_confirmed'] == false) 'Still on the temporary code',
      if (mig.isNotEmpty)
        'Migration: ${mig['status']} · ${asInt(mig['images_claimed'])} image(s) moved'
            '${'${mig['detail'] ?? ''}'.isEmpty ? '' : ' · ${mig['detail']}'}',
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in lines) Text(l, style: const TextStyle(fontSize: 13)),
          if (accountId.isNotEmpty) ...[
            const SizedBox(height: 8),
            if (_code != null)
              SelectableText('New temporary code: $_code',
                  key: const Key('admin_new_temp_code'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16))
            else
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('admin_reset_temp_code'),
                  onPressed: _busy ? null : () => _reset(accountId),
                  icon: const Icon(Icons.key_outlined, size: 18),
                  label: const Text('Issue new temporary code'),
                ),
              ),
            if (_error != null)
              Text(_error!,
                  style:
                      const TextStyle(color: AdminColors.bad, fontSize: 12.5)),
          ],
        ],
      ),
    );
  }
}
