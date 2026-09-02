import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/video_player_embed.dart';

class OfflinePlayerScreen extends StatelessWidget {
  final String title;
  final String fileUri;

  const OfflinePlayerScreen({
    super.key,
    required this.title,
    required this.fileUri,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.ytBackground,
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Column(
        children: [
          VideoPlayerEmbed(
            streamUrl: fileUri,
            poster: '',
            qualities: const [],
            mediaTitle: title,
          ),
          const Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.offline_pin_rounded,
                      color: Colors.greenAccent,
                      size: 38,
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Diputar dari penyimpanan perangkat',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppTheme.ytTextPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Pemutaran ini tidak memakai request API atau data internet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.ytTextSecondary),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
