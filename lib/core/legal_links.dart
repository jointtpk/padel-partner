import 'package:url_launcher/url_launcher.dart';
import 'navigation.dart';
import 'messages.dart';

/// Public legal pages, served by Firebase Hosting from `public/`.
class LegalLinks {
  LegalLinks._();

  static const _site = 'https://padelpartner-74b7d.web.app';

  static Future<void> openPrivacy() => _open('privacy.html');
  static Future<void> openTerms() => _open('terms.html');

  static Future<void> _open(String page) => onlyOnce(page, () async {
        final opened = await launchUrl(Uri.parse('$_site/$page'),
                mode: LaunchMode.externalApplication)
            .catchError((Object _) => false);
        if (!opened) showNote(message: "Couldn't open your browser. Please try again.");
      });
}
