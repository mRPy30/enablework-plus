import 'package:flutter/material.dart';

import 'admin_ui.dart';

class ConsoleFrame extends StatelessWidget {
  const ConsoleFrame({
    super.key,
    required this.title,
    required this.navigation,
    required this.topBar,
    required this.content,
    required this.onSignOut,
  });
  final String title;
  final Widget Function(bool compact) navigation;
  final Widget topBar;
  final Widget content;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 900;
      return Scaffold(
        backgroundColor: AdminUi.bg,
        appBar: compact
            ? AppBar(
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                foregroundColor: AdminUi.ink,
                shape: const Border(bottom: BorderSide(color: AdminUi.border)),
                title: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                actions: [
                  IconButton(
                    tooltip: 'Sign out',
                    onPressed: onSignOut,
                    icon: const Icon(Icons.logout),
                  ),
                ],
              )
            : null,
        drawer: compact
            ? Drawer(backgroundColor: Colors.white, child: navigation(true))
            : null,
        body: Row(
          children: [
            if (!compact) SizedBox(width: 264, child: navigation(false)),
            Expanded(
              child: Column(
                children: [
                  if (!compact) topBar,
                  Expanded(
                    child: SafeArea(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.all(compact ? 16 : 28),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1320),
                            child: content,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
