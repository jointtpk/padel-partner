import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../core/models/padel_score.dart';
import '../../core/models/tournament.dart';
import '../../core/services/tournament_service.dart';
import '../../core/theme/tokens.dart';
import 'tournament_widgets.dart';
import '../../core/navigation.dart';

/// Creates a tournament, or changes [existing] before its draw.
class TournamentFormScreen extends StatefulWidget {
  const TournamentFormScreen({super.key, this.existing});
  final Tournament? existing;

  @override
  State<TournamentFormScreen> createState() => _TournamentFormScreenState();
}

class _TournamentFormScreenState extends State<TournamentFormScreen> {
  // Kept for the whole form, so that trying again can't create a second one.
  late final _id = widget.existing?.id ?? TournamentService.newId();
  late final _name = TextEditingController(text: _old?.name);
  late final _club = TextEditingController(text: _old?.club);
  late final _area = TextEditingController(text: _old?.area);
  late final _about = TextEditingController(text: _old?.description);

  TournamentDetails? get _old => widget.existing?.details;

  late var _format = _old?.format ?? TournamentFormat.knockout;
  late var _maxTeams = _old?.maxTeams ?? 8;
  late var _inviteOnly = _old?.inviteOnly ?? false;
  late var _startsOn = _day(_old?.startsOn) ?? _nextSaturday();
  late var _endsOn = _day(_old?.endsOn) ?? _plusDays(_startsOn, 1);
  late var _registerBy = _day(_old?.registerBy) ?? _plusDays(_startsOn, -2);
  late var _dayStart = _clock(_old?.dayStart ?? '10:00');
  late var _dayEnd = _clock(_old?.dayEnd ?? '22:00');
  late var _courts = _old?.courts ?? 2;
  late var _matchMinutes = _old?.matchMinutes ?? 60;
  late var _scoring = _old?.scoring ?? const ScoringRules();

  static DateTime? _day(String? s) => s == null ? null : DateTime.parse(s);
  static DateTime _plusDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
  static DateTime _nextSaturday() {
    final d = _plusDays(DateTime.now(), 7);
    return _plusDays(d, (DateTime.saturday - d.weekday) % 7);
  }

  static TimeOfDay _clock(String s) =>
      TimeOfDay(hour: int.parse(s.substring(0, 2)), minute: int.parse(s.substring(3)));
  static String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  static String _iso(DateTime d) => DateFormat('yyyy-MM-dd', 'en_US').format(d);

  @override
  void dispose() {
    for (final c in [_name, _club, _area, _about]) {
      c.dispose();
    }
    super.dispose();
  }

  TournamentDetails get _details => TournamentDetails(
        name: _name.text.trim(),
        club: _club.text.trim(),
        area: _area.text.trim(),
        description: _about.text.trim(),
        format: _format,
        maxTeams: _maxTeams,
        inviteOnly: _inviteOnly,
        startsOn: _iso(_startsOn),
        endsOn: _iso(_endsOn),
        registerBy: _iso(_registerBy),
        dayStart: _hhmm(_dayStart),
        dayEnd: _hhmm(_dayEnd),
        courts: _courts,
        matchMinutes: _matchMinutes,
        scoring: _scoring,
      );

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _club.text.trim().isEmpty) {
      tournamentToast('Please add the tournament name and the club.');
      return;
    }
    final ok = await tryAction(() => TournamentService.instance
        .run('save', _id, {'details': _details.toMap()}));
    if (!ok || !mounted) return;
    if (widget.existing != null) {
      goBack();
    } else {
      Get.offNamed(Routes.tournament, arguments: _id);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.paper,
        body: Column(children: [
          TournamentHeader(title: widget.existing == null ? 'New tournament' : 'Edit tournament'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                const SectionTitle('About'),
                TournamentField(controller: _name, label: 'Tournament name', hint: 'Winter Cup', maxLength: 80),
                const SizedBox(height: 10),
                TournamentField(controller: _club, label: 'Club', maxLength: 200),
                const SizedBox(height: 10),
                TournamentField(controller: _area, label: 'Area and city (optional)', maxLength: 200),
                const SizedBox(height: 10),
                TournamentField(
                  controller: _about,
                  label: 'Entry fee, prizes, rules (optional)',
                  maxLength: 1000,
                  maxLines: 4,
                  capitalization: TextCapitalization.sentences,
                ),
                const SectionTitle('Who can enter'),
                _choice<bool>(_inviteOnly, const {false: 'Anyone', true: 'Invite only'},
                    (v) => _inviteOnly = v),
                _hint(_inviteOnly
                    ? 'Only players you invite, or who have your link or code, can enter.'
                    : 'Everyone can find it in the app and enter until it is full.'),
                const SectionTitle('Format'),
                _choice<TournamentFormat>(_format,
                    {for (final f in TournamentFormat.values) f: f.label}, (v) {
                  _format = v;
                  _maxTeams = _maxTeams.clamp(v.minTeams, v.maxTeams);
                }),
                _hint(_format.about),
                const SizedBox(height: 10),
                _stepper('Teams, at most', _maxTeams, _format.minTeams, _format.maxTeams,
                    (v) => _maxTeams = v),
                const SectionTitle('Dates'),
                _dateRow('First day', _startsOn, (d) {
                  final length = _endsOn.difference(_startsOn).inDays;
                  _startsOn = d;
                  _endsOn = _plusDays(d, length);
                  if (_registerBy.isAfter(d)) _registerBy = d;
                }),
                _dateRow('Last day', _endsOn, (d) => _endsOn = d, first: _startsOn),
                _dateRow('Registration closes after', _registerBy, (d) => _registerBy = d,
                    last: _startsOn),
                const SectionTitle('Schedule'),
                Row(children: [
                  Expanded(child: _timeBox('Play from', _dayStart, (t) => _dayStart = t)),
                  const SizedBox(width: 10),
                  Expanded(child: _timeBox('until', _dayEnd, (t) => _dayEnd = t)),
                ]),
                const SizedBox(height: 10),
                _stepper('Courts', _courts, 1, 12, (v) => _courts = v),
                _stepper('Minutes per match', _matchMinutes, 15, 180,
                    (v) => _matchMinutes = v, step: 5),
                _fits(),
                const SectionTitle('Scoring'),
                _choice<int>(_scoring.bestOf, const {1: 'One set', 3: 'Best of 3'},
                    (v) => _setScoring(bestOf: v)),
                const SizedBox(height: 10),
                _choice<int>(_scoring.setTo, const {6: 'Sets to 6', 4: 'Mini-sets to 4'},
                    (v) => _setScoring(setTo: v)),
                const SizedBox(height: 10),
                _choice<String>(
                    _scoring.deuce,
                    const {'golden': 'Golden point', 'star': 'Star point', 'advantage': 'Advantage'},
                    (v) => _setScoring(deuce: v)),
                _hint(switch (_scoring.deuce) {
                  'golden' => 'At deuce, one point decides the game.',
                  'star' => 'Two advantages, then one point decides the game.',
                  _ => 'After deuce, win by two points.',
                }),
                if (_scoring.bestOf == 3) ...[
                  const SizedBox(height: 10),
                  _choice<String>(
                      _scoring.decider,
                      const {'super': 'Tie-break to 10', 'set': 'Full third set'},
                      (v) => _setScoring(decider: v)),
                  _hint('What is played at one set all.'),
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: ActionButton(
                    widget.existing == null ? 'Create tournament' : 'Save changes',
                    onPressed: _save),
              ),
            ),
          ),
        ]),
      );

  void _setScoring({int? bestOf, int? setTo, String? deuce, String? decider}) =>
      _scoring = ScoringRules(
        bestOf: bestOf ?? _scoring.bestOf,
        setTo: setTo ?? _scoring.setTo,
        deuce: deuce ?? _scoring.deuce,
        decider: decider ?? _scoring.decider,
      );

  Widget _fits() {
    final needed = _format.matchCount(_maxTeams);
    final slots = _details.matchSlots;
    final short = slots < needed;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        short
            ? 'A full draw has $needed matches, but only $slots fit. Add a court '
                'or a day, or shorten the matches.'
            : 'A full draw has $needed matches. There is room for $slots.',
        style: AppFonts.body(12,
            color: short ? AppColors.hot : AppColors.ink.withOpacity(0.7), height: 1.35),
      ),
    );
  }

  Widget _hint(String text) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(text,
            style: AppFonts.body(12, color: AppColors.ink.withOpacity(0.7), height: 1.35)),
      );

  Widget _choice<T>(T value, Map<T, String> options, void Function(T) set) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final MapEntry(key: option, value: label) in options.entries)
            ChoiceChip(
              label: Text(label),
              selected: option == value,
              onSelected: (_) => setState(() => set(option)),
              showCheckmark: false,
              backgroundColor: Colors.white,
              selectedColor: AppColors.ball,
              labelStyle: AppFonts.body(13, weight: FontWeight.w600),
              side: BorderSide(color: option == value ? AppColors.ball : AppColors.line),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              shape: const StadiumBorder(),
            ),
        ],
      );

  Widget _stepper(String label, int value, int min, int max, void Function(int) set,
          {int step = 1}) =>
      Row(children: [
        Expanded(child: Text(label, style: AppFonts.body(14))),
        IconButton(
          tooltip: 'Fewer: $label',
          onPressed: value <= min
              ? null
              : () => setState(() => set((value - step).clamp(min, max))),
          icon: const Icon(Icons.remove_circle_outline_rounded),
        ),
        SizedBox(
          width: 44,
          child: Text('$value', textAlign: TextAlign.center, style: AppFonts.display(16)),
        ),
        IconButton(
          tooltip: 'More: $label',
          onPressed: value >= max
              ? null
              : () => setState(() => set((value + step).clamp(min, max))),
          icon: const Icon(Icons.add_circle_outline_rounded),
        ),
      ]);

  Widget _dateRow(String label, DateTime value, void Function(DateTime) set,
      {DateTime? first, DateTime? last}) {
    final from = first ?? _plusDays(DateTime.now(), 0);
    final to = last ?? _plusDays(from, 365);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: AppFonts.body(14)),
      trailing: Text(DateFormat('EEE d MMM yyyy').format(value),
          style: AppFonts.body(14, color: AppColors.blue800, weight: FontWeight.w700)),
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: value.isBefore(from) ? from : (value.isAfter(to) ? to : value),
          firstDate: from,
          lastDate: to.isBefore(from) ? from : to,
        );
        if (picked != null) setState(() => set(picked));
      },
    );
  }

  Widget _timeBox(String label, TimeOfDay value, void Function(TimeOfDay) set) => TournamentCard(
        padding: 14,
        onTap: () async {
          final picked = await showTimePicker(context: context, initialTime: value);
          if (picked != null) setState(() => set(picked));
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: AppFonts.mono(11, color: AppColors.ink.withOpacity(0.7))),
          Text(value.format(context), style: AppFonts.display(16)),
        ]),
      );
}
