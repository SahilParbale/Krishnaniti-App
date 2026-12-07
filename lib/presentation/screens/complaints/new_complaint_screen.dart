import 'package:flutter/material.dart';
import 'new_complaint_bottom_sheet.dart';

class NewComplaintScreen extends StatelessWidget {
  final String initialTab;
  final String initialCategory;
  final bool hidePersonalHelp;
  final String? prefillVoterId;
  final String? prefillVoterName;

  const NewComplaintScreen({
    super.key,
    this.initialTab = 'Complaints',
    this.initialCategory = 'Other',
    this.hidePersonalHelp = false,
    this.prefillVoterId,
    this.prefillVoterName,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: NewComplaintBottomSheet(
          initialTab: initialTab,
          initialCategory: initialCategory,
          hidePersonalHelp: hidePersonalHelp,
          prefillVoterId: prefillVoterId,
          prefillVoterName: prefillVoterName,
        ),
      ),
    );
  }
}
