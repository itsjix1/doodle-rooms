import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/challenge/domain/challenge.dart';
import 'package:doodle_rooms/features/challenge/domain/server_clock.dart';
import 'package:doodle_rooms/features/challenge/presentation/add_idea_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

ChallengeCandidate _candidate(String id, int votes) => ChallengeCandidate(
  id: id,
  authorId: null,
  mood: PromptMood.cozy,
  textAr: 'ع $id',
  textEn: 'E $id',
  ownText: null,
  votes: {for (var i = 0; i < votes; i++) 'v$i'},
);

void main() {
  // Answers of the functions in supabase/migrations/*_challenge_*.sql, as a
  // database gave them.
  group('answers of the server', () {
    final answers = jsonDecode(
      File('test/features/challenge/server_answers.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final [ana, ben, cem] = (answers['users'] as List).cast<String>();
    ChallengeSnapshot snapshot(String name) =>
        ChallengeSnapshot.fromJson(answers[name] as Map<String, dynamic>);

    test('picking', () {
      final ChallengeSnapshot(:round!, :serverNow) = snapshot('picking');
      expect(serverNow.isUtc, isTrue);
      expect(round.phase, ChallengePhase.picking);
      expect(round.isVersus, isTrue);
      expect(round.endsAt, isNull);
      expect(round.ready, {ben});
      final [card, own] = round.candidates;
      expect(card.mood, PromptMood.eerie);
      expect(card.authorId, isNull);
      expect(card.isOwnIdea, isFalse);
      expect(card.text('ar'), card.textAr);
      expect(card.text('en'), card.textEn);
      expect(own.isOwnIdea, isTrue);
      expect(own.mood, isNull);
      expect(own.text('ar'), 'A cat on the moon');
      expect(own.votes, {cem});
      expect(round.prompt, same(own));
    });

    test('drawing and reveal', () {
      final ChallengeSnapshot(:round!, :serverNow) = snapshot('drawing');
      expect(round.phase, ChallengePhase.drawing);
      expect(round.endsAt!.difference(round.startedAt!).inMinutes, 10);
      expect(round.endsAt!.difference(serverNow).inMinutes, 9);

      final revealed = snapshot('reveal').round!;
      expect(revealed.isAtLeast(round.number, round.revision), isTrue);
      expect(round.isAtLeast(revealed.number, revealed.revision), isFalse);
      final drawing = revealed.drawingOf(ben)!;
      expect(drawing.count(ChallengeBadge.colors), 1);
      expect(drawing.count(ChallengeBadge.funny), 0);
      expect(revealed.badgeFrom(ana, ChallengeBadge.colors)!.id, drawing.id);
      expect(revealed.badgeFrom(cem, ChallengeBadge.colors), isNull);
    });

    test('history and strokes', () {
      final history = [
        for (final raw in answers['history'] as List)
          ChallengeRound.fromJson(raw as Map<String, dynamic>),
      ];
      expect(history.single.number, 1);
      expect(history.single.drawings, hasLength(2));
      final rows = (answers['strokes'] as List).cast<Map<String, dynamic>>();
      expect(rows, hasLength(3));
      for (final row in rows) {
        expect(Stroke.fromJson(row).seq, isNotNull);
        expect(
          history.single.drawings.map((d) => d.id),
          contains(row['drawing_id']),
        );
      }
    });

    test('what a later version adds does not break this one', () {
      final raw = jsonDecode(
        jsonEncode((answers['reveal'] as Map)['round']),
      ) as Map<String, dynamic>;
      (raw['candidates'] as List).first['mood'] = 'spooky';
      ((raw['drawings'] as List).last['badges'] as List).add({
        'badge': 'tiny',
        'giver_id': ana,
      });
      final round = ChallengeRound.fromJson(raw);
      expect(round.candidates.first.mood, isNull);
      expect(round.drawings.last.badges, hasLength(1));
    });
  });

  test('most votes win, and the earliest idea when they are equal', () {
    ChallengeRound round(List<int> votes) => ChallengeRound(
      id: 'r',
      number: 1,
      mode: ChallengeMode.team,
      minutes: 10,
      phase: ChallengePhase.picking,
      revision: 1,
      candidateId: null,
      startedAt: null,
      endsAt: null,
      extended: false,
      candidates: [
        for (final (i, count) in votes.indexed) _candidate('c$i', count),
      ],
      ready: const {},
      extensionVotes: const {},
      drawings: const [],
    );
    expect(round([0, 0]).prompt!.id, 'c0');
    expect(round([0, 1, 1]).prompt!.id, 'c1');
    expect(round([1, 1, 2]).prompt!.id, 'c2');
    expect(round([]).prompt, isNull);
  });

  test('own ideas are one clean line', () {
    expect(normalizeIdea('  cat\n\ton  the moon\u0007 '), 'cat on  the moon');
    expect(normalizeIdea(' \n '), '');
  });

  test('typing an idea stops at 60 characters, whole emoji only', () {
    const formatter = IdeaLengthFormatter();
    TextEditingValue value(String text) => TextEditingValue(text: text);
    final full = 'x' * 60;
    expect(
      formatter.formatEditUpdate(value(full), value('${full}y')).text,
      full,
    );
    final pasted = formatter.formatEditUpdate(
      value(''),
      value('${'x' * 59}👨‍👩‍👧'),
    );
    expect(pasted.text, 'x' * 59);
    expect(pasted.selection.baseOffset, 59);
  });

  group('the server clock', () {
    final start = DateTime.utc(2026, 12, 19, 18);

    test('knows the time within half a request', () {
      final server = ServerClock();
      expect(server.isSet, isFalse);
      // The server is an hour ahead; its answer took 100 + 300 ms.
      const ahead = Duration(hours: 1);
      server.addSample(
        sentAt: start,
        serverNow: start.add(ahead + const Duration(milliseconds: 100)),
        receivedAt: start.add(const Duration(milliseconds: 400)),
      );
      expect(server.isSet, isTrue);
      expect((server.offset - ahead).inMilliseconds.abs(), 100);
      // A quick answer narrows it down, a slow one does not spoil it.
      for (final (there, back) in [(10, 10), (900, 5)]) {
        server.addSample(
          sentAt: start,
          serverNow: start.add(ahead + Duration(milliseconds: there)),
          receivedAt: start.add(Duration(milliseconds: there + back)),
        );
        expect((server.offset - ahead).inMilliseconds.abs(), lessThan(11));
      }
      withClock(Clock.fixed(start), () {
        expect(server.now().difference(start).inMinutes, 60);
      });
    });

    test('starts over when the clock of the device was changed', () {
      final server = ServerClock()
        ..addSample(
          sentAt: start,
          serverNow: start,
          receivedAt: start.add(const Duration(milliseconds: 50)),
        );
      final later = start.add(const Duration(minutes: 20));
      server.addSample(
        sentAt: later,
        serverNow: start.add(const Duration(minutes: 1)),
        receivedAt: later.add(const Duration(milliseconds: 50)),
      );
      expect(server.offset.inMinutes, -19);
    });

    test('ignores a request during which the clock was set back', () {
      final server = ServerClock()
        ..addSample(
          sentAt: start,
          serverNow: start,
          receivedAt: start.subtract(const Duration(seconds: 5)),
        );
      expect(server.isSet, isFalse);
    });
  });
}
