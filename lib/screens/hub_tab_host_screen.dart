import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Общая оболочка с вкладками для совмещённых разделов хаба.
class HubTabHostScreen extends StatefulWidget {
  const HubTabHostScreen({
    super.key,
    required this.title,
    required this.tabs,
    required this.pages,
    this.initialIndex = 0,
  }) : assert(tabs.length == pages.length && tabs.length >= 2);

  final String title;
  final List<String> tabs;
  final List<Widget> pages;
  final int initialIndex;

  @override
  State<HubTabHostScreen> createState() => _HubTabHostScreenState();
}

class _HubTabHostScreenState extends State<HubTabHostScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: widget.tabs.length,
      vsync: this,
      initialIndex: widget.initialIndex.clamp(0, widget.tabs.length - 1),
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = HubTheme.textOf(context);
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: text,
        title: Text(widget.title),
        bottom: TabBar(
          controller: _tabs,
          labelColor: HubTheme.primary,
          unselectedLabelColor: HubTheme.mutedTextOf(context),
          indicatorColor: HubTheme.primary,
          tabs: [for (final t in widget.tabs) Tab(text: t)],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: widget.pages,
      ),
    );
  }
}
