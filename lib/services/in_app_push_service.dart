import 'package:flutter/material.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

enum InAppPushAccent { danger, warning, info }

class InAppPushService {
  InAppPushService._();

  static final InAppPushService instance = InAppPushService._();

  OverlayEntry? _entry;

  void dismiss() {
    _entry?.remove();
    _entry = null;
  }

  void show({
    required String title,
    required String body,
    InAppPushAccent accent = InAppPushAccent.info,
  }) {
    final navigator = appNavigatorKey.currentState;
    final overlay = navigator?.overlay;
    if (overlay == null) {
      return;
    }
    dismiss();
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => _InAppPushLayer(
        title: title,
        body: body,
        accent: accent,
        onRequestRemove: () {
          entry.remove();
          if (_entry == entry) {
            _entry = null;
          }
        },
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }
}

class _InAppPushLayer extends StatefulWidget {
  const _InAppPushLayer({
    required this.title,
    required this.body,
    required this.accent,
    required this.onRequestRemove,
  });

  final String title;
  final String body;
  final InAppPushAccent accent;
  final VoidCallback onRequestRemove;

  @override
  State<_InAppPushLayer> createState() => _InAppPushLayerState();
}

class _InAppPushLayerState extends State<_InAppPushLayer>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _slide;
  late Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, -1.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _fade = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    _controller.forward();
    Future<void>.delayed(const Duration(seconds: 5), () {
      if (mounted) {
        _close();
      }
    });
  }

  Future<void> _close() async {
    if (!mounted) {
      return;
    }
    await _controller.reverse();
    if (!mounted) {
      return;
    }
    widget.onRequestRemove();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _accentColor(Brightness brightness) {
    switch (widget.accent) {
      case InAppPushAccent.danger:
        return const Color(0xFFE53935);
      case InAppPushAccent.warning:
        return const Color(0xFFFFC107);
      case InAppPushAccent.info:
        return const Color(0xFF42A5F5);
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + 10;
    final accent = _accentColor(Theme.of(context).brightness);
    return Positioned(
      top: top,
      left: 12,
      right: 12,
      child: FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _slide,
          child: Material(
            elevation: 12,
            borderRadius: BorderRadius.circular(16),
            color: const Color(0xF02C2C2C),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _close,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: accent.withValues(alpha: 0.55)),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.kitchen_outlined, color: accent, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Семейный холодильник',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.55),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.body,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.25,
                                color: Colors.white.withValues(alpha: 0.88),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: _close,
                        icon: Icon(Icons.close, size: 18, color: Colors.white.withValues(alpha: 0.45)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
