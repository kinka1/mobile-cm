import 'package:calon_mantoe/app/theme/app_colors.dart';
import 'package:calon_mantoe/features/sync/application/sync_providers.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_status.dart';
import 'package:calon_mantoe/features/sync/presentation/sync_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Below this width the indicator shows icons only, so it fits the top bar.
const _compactWidth = 600.0;

/// Shows the sync state in the top bar. Tapping opens the sync panel.
class SyncStatusIndicator extends ConsumerWidget {
  const SyncStatusIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncControllerProvider);
    final compact = MediaQuery.sizeOf(context).width < _compactWidth;
    final (icon, color) = _stateOf(status);
    final attention = status.failed > 0
        ? '${status.failed} perlu perhatian'
        : null;
    final semanticsLabel = attention == null
        ? status.label
        : '${status.label}. $attention';

    return Semantics(
      button: true,
      label: semanticsLabel,
      excludeSemantics: true,
      child: Tooltip(
        message: semanticsLabel,
        child: InkWell(
          onTap: () => showSyncPanel(context),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            // Scales down instead of overflowing when a bar leaves little room.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 20, color: color),
                  if (!compact) ...[
                    const SizedBox(width: 6),
                    Text(
                      status.label,
                      maxLines: 1,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  if (attention != null) ...[
                    const SizedBox(width: 10),
                    const Icon(
                      Icons.error_outline,
                      size: 20,
                      color: AppColors.red,
                    ),
                    if (!compact) ...[
                      const SizedBox(width: 6),
                      Text(
                        attention,
                        maxLines: 1,
                        style: const TextStyle(
                          color: AppColors.red,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  (IconData, Color) _stateOf(SyncStatus status) {
    if (status.network == NetworkState.offline) {
      return (Icons.cloud_off_outlined, AppColors.muted);
    }
    final waiting = status.pending > 0 || status.network == NetworkState.slow;
    return waiting
        ? (Icons.cloud_upload_outlined, AppColors.ink)
        : (Icons.cloud_done_outlined, AppColors.green);
  }
}
