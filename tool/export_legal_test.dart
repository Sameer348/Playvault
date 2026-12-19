// Writes the privacy policy and terms as standalone web pages, from the same
// text the app shows (lib/features/legal/legal_content.dart):
//   store/google_play/privacy_policy.html, terms_of_service.html
// Run: flutter test tool/export_legal_test.dart
// (tool/make_legal_pdfs.sh then prints them to PDF.)
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_games_platform/features/legal/legal_content.dart';

String _esc(String s) => const HtmlEscape().convert(s);

String _page(LegalDoc doc, String iconData) {
  final b = StringBuffer();
  for (final s in doc.sections) {
    if (s.heading.isNotEmpty) b.writeln('<h2>${_esc(s.heading)}</h2>');
    for (final p in s.paragraphs) {
      var html = _esc(p);
      for (final e in [kSupportEmail, kPrivacyEmail]) {
        html = html.replaceAll(_esc(e), '<a href="mailto:$e">$e</a>');
      }
      b.writeln('<p>$html</p>');
    }
    if (s.bullets.isNotEmpty) {
      b.writeln('<ul>');
      for (final x in s.bullets) {
        b.writeln('<li>${_esc(x)}</li>');
      }
      b.writeln('</ul>');
    }
  }
  return '''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${doc.title} – Playvault</title>
<style>
  @page { size: A4; margin: 20mm 18mm; }
  :root { color-scheme: light; }
  body { margin: 0; background: #F2EBDD; color: #17211D;
    font: 16px/1.6 -apple-system, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif; }
  main { max-width: 720px; margin: 0 auto; padding: 32px 20px 48px; }
  header { display: flex; align-items: center; gap: 16px; margin-bottom: 8px; }
  header img { width: 64px; height: 64px; border-radius: 15px; }
  h1 { margin: 0; font-size: 28px; letter-spacing: -0.3px; }
  .sub { margin: 2px 0 0; color: #55655B; font-size: 14px; }
  .box { margin: 20px 0 8px; padding: 14px 18px; border-radius: 14px;
    background: #DCE9DF; border: 1px solid #9CC4AC; font-weight: 600; }
  h2 { font-size: 18px; margin: 26px 0 6px; color: #0F4F37; }
  p, li { color: #2B3A33; }
  ul { padding-left: 22px; margin: 6px 0; }
  li { margin: 4px 0; }
  a { color: #237A52; }
  footer { margin-top: 32px; color: #55655B; font-size: 13px; }
  @media print { body { background: #fff; } main { padding: 0; } }
</style>
</head>
<body>
<main>
<header>
  <img src="data:image/png;base64,$iconData" alt="Playvault icon">
  <div>
    <h1>${doc.title}</h1>
    <p class="sub">Playvault – offline games collection (Android and iOS)</p>
  </div>
</header>
<p class="sub">Last updated: $kLegalUpdated · Android package: $kAndroidPackage</p>
<div class="box">${_esc(doc.summary)}</div>
$b<footer>© 2026 Playvault. Contact: <a href="mailto:$kSupportEmail">$kSupportEmail</a></footer>
</main>
</body>
</html>
''';
}

void main() {
  test('export legal pages', () {
    final icon = base64Encode(
      File('store/google_play/icon_512.png').readAsBytesSync(),
    );
    for (final (doc, name) in [
      (privacyPolicy, 'privacy_policy'),
      (termsOfService, 'terms_of_service'),
    ]) {
      File('store/google_play/$name.html')
        ..createSync(recursive: true)
        ..writeAsStringSync(_page(doc, icon));
    }
  });
}
