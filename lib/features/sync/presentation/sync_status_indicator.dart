import 'package:calon_mantoe/app/theme/app_colors.dart';
import 'package:calon_mantoe/features/sync/application/sync_providers.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_status.dart';
import 'package:calon_mantoe/features/sync/presentation/sync_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _padding = 10.0;
const _iconSize = 20.0;
const _gap = 6.0;
const _groupGap = 10.0;

/// How much of the sync state fits a slot.
enum SyncIndicatorMode {
  /// Status words plus "{n} perlu perhatian".
  full,

  /// Status words plus the red attention icon with its count.
  medium,

  /// Icons only.
  iconsOnly,
}

/// Picks the richest mode whose width fits [slotWidth]. Words are preferred
/// over the attention text: the status words stay until they themselves no
/// longer fit.
SyncIndicatorMode syncIndicatorMode({
  required double slotWidth,
  required double fullWidth,
  required double mediumWidth,
}) {
  if (slotWidth >= fullWidth) return SyncIndicatorMode.full;
  if (slotWidth >= mediumWidth) return SyncIndicatorMode.medium;
  return SyncIndicatorMode.iconsOnly;
}

/// Shows the sync state in a top bar. Tapping opens the sync panel.
///
/// It needs a bounded slot (for example a `Flexible` in a `Row`); the slot is
/// the only thing that decides the mode (see [syncIndicatorMode]). Nothing is
/// ever scaled. In the narrowest slots only the attention icon is kept. The
/// full text always stays in the tooltip and the semantics.
class SyncStatusIndicator extends ConsumerWidget {
  const SyncStatusIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncControllerProvider);
    final (icon, color) = _stateOf(status);
    final needsAttention = status.attention;
    final attention = needsAttention > 0
        ? '$needsAttention perlu perhatian'
        : null;
    final semanticsLabel = attention == null
        ? status.label
        : '${status.label}. $attention';
    final labelStyle = TextStyle(color: color, fontWeight: FontWeight.w700);
    const attentionStyle = TextStyle(
      color: AppColors.red,
      fontWeight: FontWeight.w700,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final statusWidth =
            _padding * 2 +
            _iconSize +
            _gap +
            _textWidth(context, status.label, labelStyle);
        final attentionGroup = _groupGap + _iconSize + _gap;
        final mode = syncIndicatorMode(
          slotWidth: constraints.maxWidth,
          fullWidth: attention == null
              ? statusWidth
              : statusWidth +
                    attentionGroup +
                    _textWidth(context, attention, attentionStyle),
          mediumWidth: attention == null
              ? statusWidth
              : statusWidth +
                    attentionGroup +
                    _textWidth(context, '$needsAttention', attentionStyle),
        );
        final showStatusWords = mode != SyncIndicatorMode.iconsOnly;
        // Too narrow even for both icons: keep only the one that matters
        // most, the attention icon.
        final attentionIconOnly =
            mode == SyncIndicatorMode.iconsOnly &&
            attention != null &&
            constraints.maxWidth < _padding * 2 + _iconSize * 2 + _groupGap;
        final attentionText = switch (mode) {
          SyncIndicatorMode.full => attention,
          SyncIndicatorMode.medium => '$needsAttention',
          SyncIndicatorMode.iconsOnly => null,
        };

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
                padding: const EdgeInsets.symmetric(
                  horizontal: _padding,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!attentionIconOnly)
                      Icon(icon, size: _iconSize, color: color),
                    if (showStatusWords) ...[
                      const SizedBox(width: _gap),
                      Text(status.label, maxLines: 1, style: labelStyle),
                    ],
                    if (attention != null) ...[
                      if (!attentionIconOnly) const SizedBox(width: _groupGap),
                      const Icon(
                        Icons.error_outline,
                        size: _iconSize,
                        color: AppColors.red,
                      ),
                      if (attentionText != null) ...[
                        const SizedBox(width: _gap),
                        Text(attentionText, maxLines: 1, style: attentionStyle),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  double _textWidth(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    // A little slack so a fractional pixel never wraps the label.
    return width + 2;
  }

  (IconData, Color) _stateOf(SyncStatus status) {
    if (status.network == NetworkState.offline) {
      return (Icons.cloud_off_outlined, AppColors.muted);
    }
    final waiting = status.waiting > 0 || status.network == NetworkState.slow;
    return waiting
        ? (Icons.cloud_upload_outlined, AppColors.ink)
        : (Icons.cloud_done_outlined, AppColors.green);
  }
}
