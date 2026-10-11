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

/// Shows the sync state in a top bar. Tapping opens the sync panel.
///
/// It needs a bounded slot (for example a `Flexible` in a `Row`). When icon
/// and label fit that slot at normal size it shows both; otherwise it shows
/// the icons only and keeps the words in a tooltip and the semantics. The
/// label is never scaled down.
class SyncStatusIndicator extends ConsumerWidget {
  const SyncStatusIndicator({super.key, this.share});

  /// The most this indicator may take, as a share of the screen width. Bars
  /// whose other items are not flexible pass it so that the indicator drops
  /// its words before it can push them off the bar. Null means the slot it
  /// is given is the only limit.
  final double? share;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncControllerProvider);
    final (icon, color) = _stateOf(status);
    final attention = status.failed > 0
        ? '${status.failed} perlu perhatian'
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
        final fullWidth =
            _padding * 2 +
            _iconSize +
            _gap +
            _textWidth(context, status.label, labelStyle) +
            (attention == null
                ? 0
                : _groupGap +
                      _iconSize +
                      _gap +
                      _textWidth(context, attention, attentionStyle));
        final screenLimit = share == null
            ? double.infinity
            : MediaQuery.sizeOf(context).width * share!;
        final limit = constraints.maxWidth < screenLimit
            ? constraints.maxWidth
            : screenLimit;
        final showLabels = limit >= fullWidth;

        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: limit),
          child: Semantics(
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
                      Icon(icon, size: _iconSize, color: color),
                      if (showLabels) ...[
                        const SizedBox(width: _gap),
                        Text(status.label, maxLines: 1, style: labelStyle),
                      ],
                      if (attention != null) ...[
                        const SizedBox(width: _groupGap),
                        const Icon(
                          Icons.error_outline,
                          size: _iconSize,
                          color: AppColors.red,
                        ),
                        if (showLabels) ...[
                          const SizedBox(width: _gap),
                          Text(attention, maxLines: 1, style: attentionStyle),
                        ],
                      ],
                    ],
                  ),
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
    // A little slack so a fractional pixel never wraps the label.
    return painter.width + 2;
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
