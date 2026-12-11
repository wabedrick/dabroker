import 'package:flutter/material.dart';
import 'booking_list_screen.dart';

class HostBookingListScreen extends StatelessWidget {
  const HostBookingListScreen({super.key, this.lodgingId, this.lodgingTitle});
  final String? lodgingId, lodgingTitle;
  @override
  Widget build(BuildContext context) => BookingListScreen(
    isHost: true,
    lodgingId: lodgingId,
    lodgingTitle: lodgingTitle,
  );
}
