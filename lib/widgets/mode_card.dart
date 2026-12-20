import 'package:flutter/material.dart';
import 'package:pandorax_auto_touch/models/automation_profile.dart';

class ModeCard extends StatelessWidget {
  const ModeCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.profileCount,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
  final int profileCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: const Color(0xFFB8F34A), size: 25),
              const Spacer(),
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 5),
              Text(
                description,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white60,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '$profileCount ${profileCount == 1 ? 'profile' : 'profiles'}',
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(color: Colors.white54),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String modeLabel(AutomationMode mode) =>
    mode == AutomationMode.gaming ? 'Gaming Mode' : 'Social Media Mode';
