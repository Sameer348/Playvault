/// The privacy policy and terms of service. The in-app screens and the
/// hosted web pages (tool/export_legal_test.dart) are both built from this
/// file, so they can never disagree.
library;

const kSupportEmail = 'officiallsatyammishra@gmail.com';
const kPrivacyEmail = 'jaanzunair48@gmail.com';
const kLegalUpdated = '20 December 2026';
const kAndroidPackage = 'com.playvault.offlinegames';

class LegalSection {
  const LegalSection(this.heading, this.paragraphs, [this.bullets = const []]);
  final String heading;

  /// Shown before [bullets].
  final List<String> paragraphs;
  final List<String> bullets;
}

class LegalDoc {
  const LegalDoc({
    required this.title,
    required this.summary,
    required this.sections,
  });
  final String title;

  /// One-paragraph plain summary shown in a highlighted box at the top.
  final String summary;
  final List<LegalSection> sections;
}

const privacyPolicy = LegalDoc(
  title: 'Privacy Policy',
  summary:
      'Playvault works completely offline. It does not collect any personal '
      'information, and nothing is sent from your device to us or to anyone '
      'else. It has no ads, no accounts, no analytics and no tracking.',
  sections: [
    LegalSection(
      '1. Information we collect',
      ['None. The app does not collect personal or device information.'],
      [
        'No account, sign-in or registration.',
        'No name, email address, phone number, contacts, photos, camera, '
            'microphone or location.',
        'No advertising ID and no device identifiers.',
        'No advertising, analytics, crash-reporting or tracking software, and no '
            'third-party SDKs that collect data.',
        'No internet access: the Android app does not request the INTERNET '
            'permission, so it cannot connect to any server.',
      ],
    ),
    LegalSection(
      '2. Information stored only on your device',
      [
        'To remember your games, the app keeps a small amount of data in its '
            'private storage on your device:',
      ],
      [
        'best scores, wins and fastest times for each game;',
        'games you have started, so "Continue" can resume them;',
        'your favorite games and the games you played recently;',
        'your settings: sound, music, haptic feedback and theme.',
      ],
    ),
    LegalSection('', [
      'This data never leaves your device. App backup is turned off on '
          'Android, so it is not copied to the cloud.',
    ]),
    LegalSection('3. Permissions', [
      'The app requests no user permissions. Haptic feedback uses the normal '
          'system touch feedback, which needs no permission. The app does not '
          'use the internet, location, camera, microphone, contacts, '
          'notifications or files.',
    ]),
    LegalSection('4. Sharing and selling of data', [
      'Because no data is collected, nothing is shared with or sold to anyone.',
    ]),
    LegalSection('5. Data security', [
      'Your game data stays in the app\'s private storage on your device, '
          'which other apps cannot read.',
    ]),
    LegalSection('6. Deleting your data', [
      'Open Settings → Reset all progress in the app, or uninstall the app. '
          'Either one permanently removes all saved data. On Android you can '
          'also use Settings → Apps → Playvault → Storage → Clear data.',
    ]),
    LegalSection('7. Children\'s privacy', [
      'The games are suitable for everyone. The app collects no information '
          'from anyone, including children under 13.',
    ]),
    LegalSection('8. Changes to this policy', [
      'If this policy changes, the new version will be published at the same '
          'link and in the app, and the "Last updated" date will change.',
    ]),
    LegalSection('9. Contact', [
      'If you have any questions about this privacy policy, contact us at '
          '$kSupportEmail or $kPrivacyEmail.',
    ]),
  ],
);

const termsOfService = LegalDoc(
  title: 'Terms of Service',
  summary:
      'Playvault is a free collection of offline games. Play it for fun on '
      'your own devices. There are no purchases, no ads and no accounts.',
  sections: [
    LegalSection('1. Accepting these terms', [
      'By installing or using Playvault you agree to these terms. If you do '
          'not agree, please uninstall the app.',
    ]),
    LegalSection(
      '2. Using the app',
      [
        'You may install and use the app on devices you own or control, for '
            'your personal, non-commercial entertainment.',
      ],
      [
        'Do not copy, sell, rent or redistribute the app or its parts.',
        'Do not reverse engineer or modify the app, except where the law '
            'allows it.',
        'Do not use the app for anything unlawful.',
      ],
    ),
    LegalSection('3. Price, ads and purchases', [
      'The app is free. It contains no advertising and no in-app purchases, '
          'and it never asks for payment details.',
    ]),
    LegalSection('4. Your data', [
      'The app works offline and keeps your progress only on your device, as '
          'described in the Privacy Policy. If you uninstall the app, reset '
          'it, or lose or replace your device, your progress is lost and '
          'cannot be recovered by us.',
    ]),
    LegalSection('5. Ownership', [
      'The app, its games, artwork, text and code belong to the developer of '
          'Playvault. Classic games such as chess, checkers, mancala and '
          'solitaire are traditional games; our versions of them are our own '
          'work. These terms do not give you any rights to our name or logo.',
    ]),
    LegalSection('6. No warranty', [
      'The app is provided "as is" and "as available". We work hard to make '
          'it reliable, but we do not promise that it will be free of errors '
          'or work on every device.',
    ]),
    LegalSection('7. Limitation of liability', [
      'To the extent the law allows, we are not liable for any indirect or '
          'incidental loss, including lost game progress, arising from your '
          'use of the app. Nothing in these terms limits rights you have '
          'under consumer protection law that cannot be limited.',
    ]),
    LegalSection('8. Health and safety', [
      'Take regular breaks. Some games use moving images and quick timing; if '
          'you feel unwell, stop playing.',
    ]),
    LegalSection('9. Changes to the app and these terms', [
      'We may update the app and these terms. The current version is always '
          'available in the app and at the same link, with a new "Last '
          'updated" date. Using the app after a change means you accept it.',
    ]),
    LegalSection('10. Contact', [
      'Questions about these terms? Contact us at $kSupportEmail.',
    ]),
  ],
);
