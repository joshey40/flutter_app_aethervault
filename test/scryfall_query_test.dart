import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app_aethervault/services/card_database/database.dart';
import 'package:flutter_app_aethervault/services/card_database/scryfall_query.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('tokenizeScryfallSyntax', () {
    test('parses a simple filter', () {
      final tokens = tokenizeScryfallSyntax('type:creature');

      expect(tokens, hasLength(1));
      final token = tokens.single as FilterToken;

      expect(token.key, 'type');
      expect(token.op, FilterOp.contains);
      expect(token.value, 'creature');
      expect(token.isNegated, isFalse);
    });

    test('parses all comparison operators', () {
      final tokens = tokenizeScryfallSyntax(
        'cmc:3 cmc=4 cmc!=5 cmc>6 cmc>=7 cmc<8 cmc<=9',
      );

      expect(tokens, hasLength(7));

      final expected = [
        FilterOp.contains,
        FilterOp.eq,
        FilterOp.ne,
        FilterOp.gt,
        FilterOp.gte,
        FilterOp.lt,
        FilterOp.lte,
      ];

      for (var i = 0; i < tokens.length; i++) {
        expect((tokens[i] as FilterToken).op, expected[i]);
      }
    });

    test('treats adjacent filters as AND', () {
      final tokens = tokenizeScryfallSyntax('type:creature color:red');

      expect(tokens, hasLength(2));
      expect((tokens[0] as FilterToken).key, 'type');
      expect((tokens[1] as FilterToken).key, 'color');
    });

    test('parses OR expressions', () {
      final tokens = tokenizeScryfallSyntax('type:creature OR type:instant');

      expect(tokens, hasLength(1));
      final list = tokens.single as ListToken;

      expect(list.isOR, isTrue);
      expect(list.tokens, hasLength(2));
    });

    test('respects parentheses', () {
      final tokens = tokenizeScryfallSyntax(
        '(type:creature OR type:instant) color:red',
      );

      expect(tokens, hasLength(2));

      final alternatives = tokens[0] as ListToken;
      expect(alternatives.isOR, isTrue);
      expect(alternatives.tokens, hasLength(2));

      final color = tokens[1] as FilterToken;
      expect(color.key, 'color');
      expect(color.value, 'red');
    });

    test('parses negated filters', () {
      final tokens = tokenizeScryfallSyntax('-type:creature');

      final token = tokens.single as FilterToken;

      expect(token.key, 'type');
      expect(token.isNegated, isTrue);
    });

    test('parses negated parenthesized expressions', () {
      final tokens = tokenizeScryfallSyntax('-(type:creature OR type:instant)');

      final token = tokens.single as ListToken;

      expect(token.isOR, isTrue);
      expect(token.isNegated, isTrue);
    });

    test('keeps quoted values together', () {
      final tokens = tokenizeScryfallSyntax('name:"Lightning Bolt"');

      final token = tokens.single as FilterToken;

      expect(token.key, 'name');
      expect(token.value, 'Lightning Bolt');
    });

    test('treats a bare value as a name filter', () {
      final tokens = tokenizeScryfallSyntax('Lightning');

      final token = tokens.single as FilterToken;

      expect(token.key, 'name');
      expect(token.op, FilterOp.contains);
      expect(token.value, 'Lightning');
    });

    test('returns an empty list for an empty query', () {
      expect(tokenizeScryfallSyntax('   '), isEmpty);
    });

    test('treats an invalid filter as a name search', () {
      final tokens = tokenizeScryfallSyntax('type:');

      expect(tokens, hasLength(1));

      final token = tokens.single as FilterToken;
      expect(token.key, 'name');
      expect(token.op, FilterOp.contains);
      expect(token.value, 'type:');
    });

    test('rejects unmatched parentheses', () {
      expect(
        () => tokenizeScryfallSyntax('(type:creature'),
        throwsFormatException,
      );
    });
  });

  group('query helper functions', () {
    test('detects language filters', () {
      final tokens = tokenizeScryfallSyntax('type:creature lang:de');

      expect(containsLangFilter(tokens), isTrue);
    });

    test('detects type filters only when they are not negated', () {
      expect(
        containsTypeFilter(tokenizeScryfallSyntax('-type:creature')),
        isFalse,
      );
      expect(
        containsTypeFilter(tokenizeScryfallSyntax('type:creature')),
        isTrue,
      );
    });

    test('detects set filters only when they are not negated', () {
      expect(containsSetFilter(tokenizeScryfallSyntax('-set:abc')), isFalse);
      expect(containsSetFilter(tokenizeScryfallSyntax('set:abc')), isTrue);
    });

    test('collects Oracle Tag lookups', () {
      final tokens = tokenizeScryfallSyntax(
        'otag:draw function:ramp is:frenchvanilla',
      );

      expect(
        collectOracleTagLookups(tokens),
        containsAll(['draw', 'ramp', 'french-vanilla']),
      );
    });

    test('collects Illustration Tag lookups', () {
      final tokens = tokenizeScryfallSyntax('art:dragon atag:angel');

      expect(
        collectIllustrationTagLookups(tokens),
        containsAll(['dragon', 'angel']),
      );
    });
  });

  group('query errors', () {
    Matcher throwsQueryError(ScryfallQueryError error, [String value = '']) =>
        throwsA(
          isA<ScryfallQueryException>()
              .having((e) => e.error, 'error', error)
              .having((e) => e.value, 'value', value),
        );

    test('reports unfinished queries as incomplete', () {
      for (final query in [
        '(t:elf',
        '(',
        '-(',
        't:elf OR',
        'o:"draw a',
        '"serra',
      ]) {
        expect(
          () => tokenizeScryfallSyntax(query),
          throwsQueryError(ScryfallQueryError.incomplete),
          reason: query,
        );
      }
    });

    test('reports misplaced tokens', () {
      expect(
        () => tokenizeScryfallSyntax('t:elf)'),
        throwsQueryError(ScryfallQueryError.unexpectedToken, ')'),
      );
      expect(
        () => tokenizeScryfallSyntax('OR t:elf'),
        throwsQueryError(ScryfallQueryError.unexpectedToken, 'OR'),
      );
    });
  });

  group('sortCards', () {
    CardSearchResult card(
      String id, {
      String set = 'aaa',
      double cmc = 0,
      String? power,
    }) => CardSearchResult(
      scryfallId: id,
      oracleId: id,
      name: id,
      releasedAt: '2026-01-01',
      setCode: set,
      rarityValue: 1,
      colorMask: 0,
      cmc: cmc,
      power: power,
      toughness: null,
      imageNormal: null,
      hasCardFaces: false,
    );

    ScryfallSet scryfallSet(String code, String releasedAt) => ScryfallSet(
      scryfallId: code,
      code: code,
      name: code,
      releasedAt: releasedAt,
      setType: 'expansion',
      cardCount: 1,
      nonfoilOnly: false,
      foilOnly: false,
      iconSvgUri: '',
    );

    List<String> sorted(
      List<CardSearchResult> cards,
      String orderBy, [
      String orderDir = 'asc',
      List<ScryfallSet> sets = const [],
    ]) {
      sortCards(cards, orderBy, orderDir, sets);
      return cards.map((c) => c.scryfallId).toList();
    }

    test('sorts by name in both directions', () {
      expect(sorted([card('b'), card('a')], 'name'), ['a', 'b']);
      expect(sorted([card('a'), card('b')], 'name', 'desc'), ['b', 'a']);
    });

    test('sorts power as a number and treats * as 0', () {
      expect(
        sorted([
          card('ten', power: '10'),
          card('two', power: '2'),
          card('star', power: '*'),
        ], 'power'),
        ['star', 'two', 'ten'],
      );
    });

    test('sorts by set release and accepts unknown sets', () {
      expect(
        sorted(
          [card('new', set: 'new'), card('old', set: 'old'), card('?')],
          'set',
          'asc',
          [scryfallSet('new', '2025-01-01'), scryfallSet('old', '1993-08-05')],
        ),
        ['?', 'old', 'new'],
      );
    });
  });

  group('database search', () {
    late AppDatabase db;

    Future<void> insertCard(
      String name, {
      required String typeLine,
      String? printedTypeLine,
    }) => db
        .into(db.scryfallCards)
        .insert(
          ScryfallCardsCompanion.insert(
            scryfallId: name,
            oracleId: Value(name),
            layout: 'normal',
            name: name,
            typeLine: typeLine,
            printedTypeLine: Value(printedTypeLine),
            setId: '',
            setCode: '',
            setName: '',
            setType: 'expansion',
            setUri: '',
            setSearchUri: '',
            scryfallSetUri: '',
            collectorNumber: '',
            lang: 'en',
            rarity: '',
            releasedAt: '2026-01-01',
            scryfallUri: '',
            uri: '',
            rulingsUri: '',
            printsSearchUri: '',
            cmc: 0,
          ),
        );

    Future<List<String>> search(String query) async {
      final cards = await db.getCardsByScryfallSyntax(
        query,
        'one_card',
        'name',
        'asc',
      );
      return cards.map((c) => c.name).toList();
    }

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      await insertCard('Elf', typeLine: 'Creature — Elf');
      await insertCard(
        'Goblin',
        typeLine: 'Creature — Goblin',
        printedTypeLine: 'Kreatur — Goblin',
      );
      await insertCard('Relic', typeLine: 'Artifact');
    });

    tearDown(() => db.close());

    test('negated filters match cards with empty columns', () async {
      expect(await search('t:creature'), ['Elf', 'Goblin']);
      expect(await search('-t:creature'), ['Relic']);
      expect(await search('-t:goblin'), ['Elf', 'Relic']);
      expect(await search('-(t:goblin OR t:artifact)'), ['Elf']);
    });

    test('reports unknown filters and values', () async {
      final expected = {
        'foo:bar': (ScryfallQueryError.unknownFilter, 'foo'),
        'f:nope': (ScryfallQueryError.unknownFormat, 'nope'),
        'is:nope': (ScryfallQueryError.unknownIsValue, 'nope'),
        'pow>x': (ScryfallQueryError.invalidNumber, 'x'),
        'r:nope': (ScryfallQueryError.invalidRarity, 'nope'),
        'm:q': (ScryfallQueryError.invalidMana, 'q'),
        'b:nope': (ScryfallQueryError.unknownSet, 'nope'),
      };

      for (final MapEntry(key: query, value: (error, value))
          in expected.entries) {
        await expectLater(
          search(query),
          throwsA(
            isA<ScryfallQueryException>()
                .having((e) => e.error, 'error', error)
                .having((e) => e.value, 'value', value),
          ),
          reason: query,
        );
      }
    });
  });
}
