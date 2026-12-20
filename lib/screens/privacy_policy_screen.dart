import 'package:flutter/material.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const _sections = [
    (
      'About this policy',
      'This policy explains how PandoraX Auto Touch (package '
          'com.pandorax.pandorax_auto_touch), operated by PandoraX, handles '
          'information when you use the Android app.',
    ),
    (
      'Information stored on your device',
      'The app stores your profile names, selected app package identifiers, '
          'tap locations and timing settings, saved swipe paths, floating '
          'control positions, and preferences on your device. Profiles are '
          'stored in the app’s local database; preferences are stored locally. '
          'The app may also query installed launchable apps on your device so '
          'you can choose a target. This information is not sent to PandoraX.',
    ),
    (
      'Accessibility service and screen activity',
      'If you enable the PandoraX accessibility service and start automation, '
          'Android provides foreground app events so the '
          'app can show or hide its floating control and run the taps or swipes '
          'you configured. The service does not retrieve the text or contents '
          'of app windows. Gaming tap points run in foreground user apps and '
          'pause on PandoraX, Home, and system screens. Social gestures run in '
          'the app currently in use.',
    ),
    (
      'Screenshots',
      'On Android 11 or later, triple-tapping the Social floating control '
          'explicitly requests a screenshot. The image is saved on your device '
          'in Pictures/PandoraX. PandoraX does not upload or receive the '
          'screenshot. Screenshots may contain information visible on your '
          'screen; only capture and share them when appropriate. You can delete '
          'them using your device’s photo or file app.',
    ),
    (
      'Collection, use, and sharing',
      'PandoraX Auto Touch has no account system, advertising, analytics, or '
          'app-operated server. The app does not collect or transmit the '
          'profile, gesture, preference, or screenshot information described '
          'above to PandoraX or third parties. We do not sell or share this '
          'information. The app writes operational and error diagnostics to '
          'Android system logs; these can include tap coordinates. The app '
          'does not upload these logs. Android and device services may process '
          'information under their own terms, including when you enable device '
          'backup. Other apps where you use automation receive the taps or '
          'swipes performed in those apps and are governed by their own '
          'privacy policies.',
    ),
    (
      'Retention and deletion',
      'Your profiles and preferences remain on your device until you delete '
          'them or uninstall the app. Uninstalling the app may not delete '
          'screenshots saved separately in Pictures/PandoraX; delete those '
          'yourself using your device’s photo or file app. Device backups, if '
          'enabled, are managed by Android and your backup provider.',
    ),
    (
      'Children',
      'PandoraX Auto Touch is a general-purpose utility and is not specifically '
          'designed for children. The app does not knowingly collect children’s '
          'personal information.',
    ),
    (
      'Changes and contact',
      'We may update this policy when the app or its practices change. The '
          'latest version should be available from the app and its store '
          'listing. For privacy questions, contact '
          'justin.carl.anonuevo.moslares@gmail.com.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(
            'PandoraX Auto Touch',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Last updated: November 13, 2026',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Colors.white60),
          ),
          const SizedBox(height: 20),
          for (final section in _sections) ...[
            Text(
              section.$1,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              section.$2,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
            const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}
