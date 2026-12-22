import 'package:url_launcher/url_launcher.dart';

/// Public legal pages, served by Firebase Hosting from `public/`.
class LegalLinks {
  LegalLinks._();

  static const _site = 'https://padelpartner-74b7d.web.app';

  static Future<void> openPrivacy() => _open('privacy.html');
  static Future<void> openTerms() => _open('terms.html');

  static Future<void> _open(String page) =>
      launchUrl(Uri.parse('$_site/$page'), mode: LaunchMode.externalApplication);
}
