import 'package:flutter/material.dart';

/// Searches the actual local controls, so labels and callbacks cannot drift.
class SettingsSearchList extends StatefulWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  const SettingsSearchList({super.key, required this.children, this.padding});
  @override
  State<SettingsSearchList> createState() => _SettingsSearchListState();
}

class _SettingsSearchListState extends State<SettingsSearchList> {
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _text(Widget? widget) {
    if (widget is Text) {
      return widget.data ?? widget.textSpan?.toPlainText() ?? '';
    }
    if (widget is ListTile) {
      return '${_text(widget.title)} ${_text(widget.subtitle)}';
    }
    if (widget is SwitchListTile) {
      return '${_text(widget.title)} ${_text(widget.subtitle)}';
    }
    return '';
  }

  List<Widget> _results(List<Widget> children, String query) {
    final results = <Widget>[];
    for (final child in children) {
      if (child is ExpansionTile) {
        final heading = '${_text(child.title)} ${_text(child.subtitle)}'
            .toLowerCase();
        final items = heading.contains(query)
            ? child.children
            : _results(child.children, query);
        if (items.isNotEmpty) {
          results.add(
            Padding(padding: const EdgeInsets.all(16), child: child.title),
          );
          results.addAll(items);
        }
      } else if ((child is ListTile || child is SwitchListTile) &&
          _text(child).toLowerCase().contains(query)) {
        results.add(child);
      }
    }
    return results;
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final children = query.isEmpty
        ? widget.children
        : _results(widget.children, query);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Cari setelan',
              hintText: 'Subtitle, kualitas, PiP…',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian setelan',
                      onPressed: () => setState(() => _search.clear()),
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            key: ValueKey(query.isEmpty ? 'all-settings' : 'search-settings'),
            padding: widget.padding,
            children: children.isEmpty
                ? [
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Setelan tidak ditemukan. Coba kata lain.'),
                    ),
                  ]
                : children,
          ),
        ),
      ],
    );
  }
}
