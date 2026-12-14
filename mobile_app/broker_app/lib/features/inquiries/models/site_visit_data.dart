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
