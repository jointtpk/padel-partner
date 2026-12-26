import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/tournament.dart';
import '../../core/services/deep_link_service.dart';
import '../../core/services/tournament_service.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/share_origin.dart';
import 'tournament_widgets.dart';

/// Says whether the scores are also on the web, and where. While they aren't,
/// only the organiser sees this.
class WebScoresCard extends StatelessWidget {
  const WebScoresCard({super.key, required this.tournament, required this.isOrganiser});
  final Tournament tournament;
  final bool isOrganiser;

  @override
  Widget build(BuildContext context) {
    final on = tournament.webScores;
    if (!on && !isOrganiser) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TournamentCard(
        padding: 14,
        onTap: () => showTournamentSheet<void>('Scoreboard on the web',
            WebScoresSheet(tournament: tournament, isOrganiser: isOrganiser)),
        child: Row(children: [
          Icon(Icons.public_rounded, color: on ? AppColors.success : AppColors.blue800),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Scoreboard on the web', style: AppFonts.body(14, weight: FontWeight.w700)),
              Text(
                  on
                      ? 'On. Anyone with the link can follow, without the app.'
                      : 'Off. Turn it on to let anyone follow in a browser.',
                  style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.7), height: 1.35)),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.ink),
        ]),
      ),
    );
  }
}

class WebScoresSheet extends StatefulWidget {
  const WebScoresSheet({super.key, required this.tournament, required this.isOrganiser});
  final Tournament tournament;
  final bool isOrganiser;

  @override
  State<WebScoresSheet> createState() => _WebScoresSheetState();
}

class _WebScoresSheetState extends State<WebScoresSheet> {
  late bool _on = widget.tournament.webScores;
  bool _saving = false;

  // Never with the invite code, which would let whoever has it enter.
  late final _url = DeepLinkService.tournamentUrl(widget.tournament.id);

  Future<void> _set(bool on) async {
    setState(() {
      _on = on;
      _saving = true;
    });
    final saved = await tryAction(() =>
        TournamentService.instance.run('setWebScores', widget.tournament.id, {'on': on}));
    if (!mounted) return;
    setState(() {
      if (!saved) _on = !on;
      _saving = false;
    });
  }

  Future<void> _share(BuildContext button) async {
    try {
      await Share.share(sharePositionOrigin: shareOrigin(button),
          'Live scores of ${widget.tournament.details.name}: $_url');
    } catch (e) {
      debugPrint('WebScoresSheet: $e');
      tournamentToast("Couldn't open sharing. Please try again.");
    }
  }

  /// Inside the app, because the phone would open the link itself in the app.
  Future<void> _look() async {
    try {
      await launchUrl(Uri.parse('$_url?preview=1'), mode: LaunchMode.inAppWebView);
    } catch (e) {
      debugPrint('WebScoresSheet: $e');
      tournamentToast("Couldn't open the page. Copy the link and open it in a browser.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final note = AppFonts.body(13, color: AppColors.ink.withOpacity(0.75), height: 1.4);
    final ready = _on && !_saving;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.isOrganiser) ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Show the scores on the web',
              style: AppFonts.body(15, weight: FontWeight.w700)),
          value: _on,
          activeTrackColor: AppColors.blue800,
          onChanged: _saving ? null : _set,
        ),
        Text(
          "Anyone with the link sees the teams, matches and live scores, with players' "
          'first names only. Tell your players before you turn it on.',
          style: note,
        ),
      ] else
        Text('Anyone can follow the live scores at this address, without the app.', style: note),
      if (_on) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.blue50, borderRadius: BorderRadius.circular(12)),
          child: SelectableText(_url, style: AppFonts.body(13, weight: FontWeight.w600)),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: ActionButton('Copy link', icon: Icons.copy_rounded, primary: false,
                onPressed: !ready ? null : () async {
              await Clipboard.setData(ClipboardData(text: _url));
              tournamentToast('Link copied.');
            }),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Builder(
              builder: (button) => ActionButton('Share', icon: Icons.ios_share_rounded, primary: false,
                  onPressed: !ready ? null : () => _share(button)),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        ActionButton('See the scoreboard', icon: Icons.public_rounded, color: AppColors.blue800,
            onPressed: !ready ? null : _look),
      ],
    ]);
  }
}
