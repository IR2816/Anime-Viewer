import 'package:flutter/material.dart';

/// App controls stay outside the provider's video and fullscreen controls.
class PlayerFrame extends StatelessWidget {
  const PlayerFrame({
    super.key,
    required this.child,
    required this.serverName,
    required this.locked,
    required this.onSelectServer,
    required this.onToggleLock,
    this.isLandscape = false,
    this.onToggleLandscape,
    this.blockedPopups = 0,
  });

  final Widget child;
  final String serverName;
  final bool locked;
  final int blockedPopups;
  final bool isLandscape;
  final VoidCallback onSelectServer;
  final VoidCallback onToggleLock;
  final VoidCallback? onToggleLandscape;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          key: const ValueKey('player-viewport'),
          aspectRatio: 16 / 9,
          child: ColoredBox(
            color: Colors.black,
            child: AbsorbPointer(absorbing: locked, child: child),
          ),
        ),
        Material(
          key: const ValueKey('player-toolbar'),
          color: Theme.of(context).colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: locked ? null : onSelectServer,
                    child: Row(
                      children: [
                        const Icon(Icons.tune_rounded, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Server: $serverName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.expand_more_rounded, size: 20),
                      ],
                    ),
                  ),
                ),
                if (blockedPopups > 0)
                  Tooltip(
                    message: '$blockedPopups pop-up diblokir',
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(Icons.shield_outlined, size: 20),
                    ),
                  ),
                if (onToggleLandscape != null)
                  IconButton(
                    tooltip: isLandscape
                        ? 'Kembali ke potret'
                        : 'Putar layar lanskap',
                    onPressed: onToggleLandscape,
                    isSelected: isLandscape,
                    selectedIcon: const Icon(
                      Icons.screen_lock_portrait_rounded,
                    ),
                    icon: const Icon(Icons.screen_rotation_rounded, size: 20),
                  ),
                IconButton(
                  tooltip: locked
                      ? 'Buka kunci kontrol'
                      : 'Kunci sentuhan player',
                  onPressed: onToggleLock,
                  isSelected: locked,
                  selectedIcon: const Icon(Icons.lock_rounded),
                  icon: const Icon(Icons.lock_open_rounded),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
