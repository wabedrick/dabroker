import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class SiteVisitData {
  final String propertyTitle;
  final String dateString;
  final String timeSlot;
  final String? note;
  final String status; // 'pending', 'confirmed', 'declined'

  const SiteVisitData({
    required this.propertyTitle,
    required this.dateString,
    required this.timeSlot,
    this.note,
    this.status = 'pending',
  });

  static SiteVisitData? tryParse(String message) {
    if (!message.contains('[SITE VISIT REQUEST]')) return null;

    try {
      final lines = message.split('\n');
      String property = 'Property viewing';
      String date = '';
      String time = 'Flexible';
      String? note;
      String status = 'pending';

      for (final line in lines) {
        final trimmed = line.trim();
        if (trimmed.startsWith('Property:')) {
          property = trimmed.replaceFirst('Property:', '').trim();
        } else if (trimmed.startsWith('Date:')) {
          date = trimmed.replaceFirst('Date:', '').trim();
        } else if (trimmed.startsWith('Time:')) {
          time = trimmed.replaceFirst('Time:', '').trim();
        } else if (trimmed.startsWith('Note:')) {
          note = trimmed.replaceFirst('Note:', '').trim();
        } else if (trimmed.startsWith('Status:')) {
          final s = trimmed.replaceFirst('Status:', '').trim().toLowerCase();
          status = switch (s) {
            'confirmed' => 'confirmed',
            'declined' || 'canceled' || 'cancelled' => 'declined',
            _ => 'pending',
          };
        }
      }

      return SiteVisitData(
        propertyTitle: property,
        dateString: date.isNotEmpty ? date : 'Scheduled Date',
        timeSlot: time,
        note: note,
        status: status,
      );
    } catch (_) {
      return null;
    }
  }
}

class SiteVisitCard extends StatelessWidget {
  final SiteVisitData data;
  final bool isSender;
  final VoidCallback? onConfirm;

  const SiteVisitCard({
    super.key,
    required this.data,
    required this.isSender,
    this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isConfirmed = data.status == 'confirmed';
    final isDeclined = data.status == 'declined';

    final statusColor = isConfirmed
        ? Colors.green.shade700
        : isDeclined
        ? colorScheme.error
        : Colors.amber.shade800;

    final statusText = isConfirmed
        ? 'CONFIRMED'
        : isDeclined
        ? 'DECLINED'
        : 'PENDING CONFIRMATION';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isConfirmed
              ? Colors.green.shade400
              : colorScheme.outlineVariant,
          width: isConfirmed ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(15),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: statusColor.withAlpha(25),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(15),
              ),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.calendar_month_rounded,
                      size: 18,
                      color: statusColor,
                    ),
                    const SizedBox(width: 6),
                    const Flexible(
                      child: Text(
                        'SITE VISIT REQUEST',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    statusText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Details Body
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.propertyTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.event_outlined,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        data.dateString,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.access_time_outlined,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        data.timeSlot,
                        style: TextStyle(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                if (data.note != null && data.note!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withAlpha(80),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.notes_rounded,
                          size: 14,
                          color: colorScheme.outline,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            data.note!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 8),

                // Fast Action Buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          Clipboard.setData(
                            ClipboardData(
                              text:
                                  'Site Visit: ${data.propertyTitle} on ${data.dateString} (${data.timeSlot})',
                            ),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Site visit details copied to clipboard',
                              ),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 14),
                        label: const Text(
                          'Copy Details',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(
                            0xFF25D366,
                          ), // WhatsApp Brand Green
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () async {
                          final msg = Uri.encodeComponent(
                            'Hello, regarding our site visit request for "${data.propertyTitle}" on ${data.dateString} (${data.timeSlot}):',
                          );
                          final url = Uri.parse('https://wa.me/?text=$msg');
                          if (await canLaunchUrl(url)) {
                            await launchUrl(
                              url,
                              mode: LaunchMode.externalApplication,
                            );
                          }
                        },
                        icon: const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 14,
                        ),
                        label: const Text(
                          'WhatsApp',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
