import 'package:drift/drift.dart';
import 'database.dart';

/// Reasons why a query can't be executed. The names are also the l10n keys
/// under `search.errors`.
enum ScryfallQueryError {
  /// The query is not finished yet, e.g. a missing closing parenthesis.
  incomplete,
  unexpectedToken,
  unknownFilter,
  unknownFormat,
  unknownIsValue,
  unknownSet,
  invalidNumber,
  invalidRarity,
  invalidMana,
  invalidDate,
  invalidRegex,
}

/// Thrown when a query can't be parsed or compiled.
class ScryfallQueryException extends FormatException {
  const ScryfallQueryException(this.error, [this.value = '']) : super(value);

  final ScryfallQueryError error;

  /// The part of the query that caused the error.
  final String value;

  @override
  String toString() => 'ScryfallQueryException: ${error.name} "$value"';
}

/// Supported comparison operators for Scryfall filters.
enum FilterOp { eq, ne, gt, gte, lt, lte, contains }

/// Maps a Scryfall operator to its corresponding filter operation.
FilterOp _mapOp(String s) => switch (s) {
  ':' => FilterOp.contains,
  '=' => FilterOp.eq,
  '!=' => FilterOp.ne,
  '>' => FilterOp.gt,
  '>=' => FilterOp.gte,
  '<' => FilterOp.lt,
  '<=' => FilterOp.lte,
  _ => throw FormatException('Unknown operator: $s'),
};

/// Base class for parsed Scryfall query tokens.
sealed class QueryToken {}

/// Represents a single Scryfall filter such as `type:creature`.
class FilterToken extends QueryToken {
  final String key;
  final FilterOp op;
  final String value;
  final bool isNegated;

  /// Whether [value] is a regular expression, written as `o:/.../`.
  final bool isRegex;
  FilterToken({
    required this.key,
    required this.op,
    required this.value,
    this.isNegated = false,
    this.isRegex = false,
  });

  @override
  String toString() => '${isNegated ? '-' : ''}$key${op.name}$value';
}

/// Represents multiple query tokens combined with AND or OR.
class ListToken extends QueryToken {
  final bool isOR;
  final List<QueryToken> tokens;
  final bool isNegated;
  ListToken({required this.isOR, required this.tokens, this.isNegated = false});
}

// =============================================================================
// Utility functions
// =============================================================================

/// Splits a query into tokens while preserving quoted values and parentheses.
List<String> _splitTokens(String input) {
  final tokens = <String>[];
  final buf = StringBuffer();

  void flush() {
    if (buf.isNotEmpty) {
      tokens.add(buf.toString());
      buf.clear();
    }
  }

  var i = 0;
  while (i < input.length) {
    final c = input[i];
    if (c == ' ' || c == '\t' || c == '\n') {
      flush();
      i++;
    } else if (c == '"') {
      buf.write(c);
      i++;
      while (i < input.length && input[i] != '"') {
        buf.write(input[i]);
        i++;
      }
      if (i < input.length) {
        buf.write('"');
        i++;
      }
    } else if (c == '/' && RegExp(r'\w[:=]$').hasMatch(buf.toString())) {
      // Regular expression: read up to the next unescaped slash.
      final end = RegExp(r'/(?:[^/\\]|\\.)*/').matchAsPrefix(input, i)?.end;
      if (end == null) {
        throw const ScryfallQueryException(ScryfallQueryError.incomplete);
      }
      buf.write(input.substring(i, end));
      i = end;
    } else if (c == '(') {
      if (buf.toString() == '-') {
        buf.clear();
        tokens.add('-(');
      } else {
        flush();
        tokens.add('(');
      }
      i++;
    } else if (c == ')') {
      flush();
      tokens.add(')');
      i++;
    } else {
      buf.write(c);
      i++;
    }
  }
  flush();
  return tokens;
}

/// Parses a Scryfall query string into a list of query tokens.
List<QueryToken> tokenizeScryfallSyntax(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return [];
  if ('"'.allMatches(trimmed).length.isOdd) {
    throw const ScryfallQueryException(ScryfallQueryError.incomplete);
  }
  // Scryfall ignores the separator of double-faced names like `Fire // Ice`.
  final tokens = _splitTokens(trimmed).where((t) => t != '//').toList();
  if (tokens.isEmpty) return [];
  final root = _TokenParser(tokens).parse();
  if (root is ListToken && !root.isOR && !root.isNegated) return root.tokens;
  return [root];
}

/// Checks whether the query contains a language filter.
bool containsLangFilter(List<QueryToken> tokens) {
  bool check(QueryToken t) {
    if (t is FilterToken) return t.key == 'lang' || t.key == 'language';
    if (t is ListToken) return t.tokens.any(check);
    return false;
  }

  return tokens.any(check);
}

/// Moves slow text searches and negated filters to the end, so that SQLite only
/// has to evaluate them for the cards that the other filters leave over.
List<QueryToken> cheapFiltersFirst(List<QueryToken> tokens) {
  const textKeys = {'name', 'o', 'oracle', 'fo', 'fulloracle'};
  int cost(QueryToken token) =>
      (token is FilterToken && token.isNegated ||
              token is ListToken && token.isNegated
          ? 1
          : 0) +
      (token is ListToken ||
              token is FilterToken && textKeys.contains(token.key)
          ? 2
          : 0);
  return [for (var i = 0; i <= 3; i++) ...tokens.where((t) => cost(t) == i)];
}

/// Types that only exist on extra cards, which are hidden by default.
const Set<String> _extraTypes = {
  'token',
  'emblem',
  'plane',
  'phenomenon',
  'scheme',
  'vanguard',
  'dungeon',
  'card',
};

/// Checks whether the query asks for cards that are hidden by default (see
/// [isExtraCard]). Like on Scryfall, this is the case for `include:extras`,
/// filters for sets, blocks, artists and watermarks, and types like `t:token`.
bool includesExtras(List<QueryToken> tokens) {
  bool check(QueryToken t) {
    if (t is ListToken) return !t.isNegated && t.tokens.any(check);
    if (t is! FilterToken || t.isNegated) return false;
    return switch (t.key) {
      'include' => t.value.toLowerCase() == 'extras',
      's' || 'e' || 'set' || 'edition' => true,
      'b' || 'block' || 'g' || 'group' => true,
      'a' || 'artist' || 'wm' || 'watermark' => true,
      't' || 'type' => _extraTypes.contains(t.value.toLowerCase()),
      'is' => t.value.toLowerCase() == 'funny',
      _ => false,
    };
  }

  return tokens.any(check);
}

/// Matches playtest cards from Mystery Booster, Unknown Event and MagicCon.
Expression<bool> _isPlaytestCard($ScryfallCardsTable t) =>
    t.setCode.isIn(const ['cmb1', 'cmb2', 'unk', 'punk']) |
    (t.setCode.equals('mb2') &
        t.collectorNumber.cast<int>().isBiggerOrEqualValue(501)) |
    (t.setCode.isIn(const ['pf24', 'pf25', 'pf26']) &
        t.legalVintage.equals('not_legal'));

/// Matches cards that aren't part of the normal game: tokens, art cards,
/// oversized cards, playtest cards and holiday promos. Regular promos and
/// Un-sets don't count as extras.
Expression<bool> isExtraCard($ScryfallCardsTable t) {
  return t.layout.isIn(const [
        'token',
        'double_faced_token',
        'emblem',
        'art_series',
        'planar',
        'scheme',
        'vanguard',
      ]) |
      t.typeLine.equals('Card') |
      t.typeLine.like('Token %') |
      t.setType.isIn(const ['memorabilia', 'minigame']) |
      _isPlaytestCard(t) |
      // Holiday promos ("ph17") and similar joke cards
      t.setCode.isIn(const ['ulst', 'hho', 'h17', 'phtr']) |
      (t.setType.equals('funny') & t.setCode.like('ph__'));
}

const Map<String, String> _isValueToOracleTagSlug = {
  'frenchvanilla': 'french-vanilla',
  'manland': 'creatureland',
  'creatureland': 'creatureland',
};

/// Collects all Oracle Tag values referenced by the query.
Set<String> collectOracleTagLookups(List<QueryToken> tokens) {
  final result = <String>{};
  void visit(QueryToken t) {
    if (t is FilterToken) {
      if (t.key == 'function' ||
          t.key == 'tag' ||
          t.key == 'oracletag' ||
          t.key == 'otag') {
        result.add(t.value.toLowerCase());
      }
      final mappedSlug = _isValueToOracleTagSlug[t.value.toLowerCase()];
      if ((t.key == 'is' || t.key == 'not') && mappedSlug != null) {
        result.add(mappedSlug);
      }
    } else if (t is ListToken) {
      t.tokens.forEach(visit);
    }
  }

  tokens.forEach(visit);
  return result;
}

/// Collects all Illustration Tag values referenced by the query.
Set<String> collectIllustrationTagLookups(List<QueryToken> tokens) {
  final result = <String>{};
  void visit(QueryToken t) {
    if (t is FilterToken &&
        (t.key == 'art' || t.key == 'atag' || t.key == 'arttag')) {
      result.add(t.value.toLowerCase());
    } else if (t is ListToken) {
      t.tokens.forEach(visit);
    }
  }

  tokens.forEach(visit);
  return result;
}

/// The part of a card that the search results need. Loading only these columns
/// keeps large result lists fast.
class CardSearchResult {
  const CardSearchResult({
    required this.scryfallId,
    required this.oracleId,
    required this.name,
    required this.releasedAt,
    required this.setCode,
    required this.rarityValue,
    required this.colorMask,
    required this.cmc,
    required this.power,
    required this.toughness,
    required this.imageNormal,
    required this.hasCardFaces,
  });

  final String scryfallId;
  final String? oracleId;
  final String name;
  final String releasedAt;
  final String setCode;
  final int rarityValue;
  final int colorMask;
  final double cmc;
  final String? power;
  final String? toughness;
  final String? imageNormal;
  final bool hasCardFaces;
}

/// Collects all type values referenced by the query.
Set<String> collectTypeLookups(List<QueryToken> tokens) {
  final result = <String>{};
  void visit(QueryToken t) {
    if (t is FilterToken && (t.key == 't' || t.key == 'type')) {
      if (!t.isRegex) result.add(_typeValue(t.value));
    } else if (t is ListToken) {
      t.tokens.forEach(visit);
    }
  }

  tokens.forEach(visit);
  return result;
}

/// Lowercases a type and maps the old name "Tribal" to "Kindred".
String _typeValue(String value) {
  final v = value.toLowerCase();
  return v == 'tribal' ? 'kindred' : v;
}

/// Matches [value] at the start of a word in a type line. With [wholeWord],
/// the word also has to end there, so `t:rat` doesn't find Pirates and
/// `t:plane` doesn't find Planeswalkers.
Expression<bool> typeLineMatches(
  Expression<String> typeLine,
  String value, {
  required bool wholeWord,
}) {
  final padded = const Constant(' ') + typeLine + const Constant(' ');
  return padded.like(wholeWord ? '% $value %' : '% $value%');
}

/// Applies the selected search scope to the result cards.
void scopeCards(List<CardSearchResult> cards, String searchScope) {
  if (searchScope == 'one_card') {
    final seen = <String, CardSearchResult>{};
    for (final card in cards) {
      if (card.oracleId == null) continue;
      final key = card.oracleId!;
      seen.putIfAbsent(key, () => card);
    }
    cards
      ..clear()
      ..addAll(seen.values);
  }
}

/// Sorts cards according to the requested Scryfall sort order.
void sortCards(
  List<CardSearchResult> cards,
  String orderBy,
  String orderDir,
  List<ScryfallSet> allSets,
) {
  final setReleases = {
    if (orderBy == 'set')
      for (final set in allSets) set.code: set.releasedAt,
  };

  Comparable<Object> sortKey(CardSearchResult card) =>
      switch (orderBy) {
            'released_at' => card.releasedAt,
            'set' => setReleases[card.setCode] ?? '',
            'rarity' => card.rarityValue,
            'color' => card.colorMask,
            'cmc' => card.cmc,
            'power' => double.tryParse(card.power ?? '') ?? 0.0,
            'toughness' => double.tryParse(card.toughness ?? '') ?? 0.0,
            _ => card.name,
          }
          as Comparable<Object>;

  // Compute every key only once instead of once per comparison.
  final keyed = [for (final card in cards) (key: sortKey(card), card: card)];
  final direction = orderDir == 'desc' ? -1 : 1;
  keyed.sort((a, b) => direction * a.key.compareTo(b.key));

  for (var i = 0; i < keyed.length; i++) {
    cards[i] = keyed[i].card;
  }
}

/// Negates [expr] and treats SQL NULL as false, so rows with NULL columns
/// (e.g. printed_type_line on English cards) are matched by the negation.
Expression<bool> _sqlNot(Expression<bool> expr) =>
    coalesce<bool>([expr, const Constant(false)]).not();

// =============================================================================
// Parser
// =============================================================================

final _filterRe = RegExp(
  r'^(-)?(\w+)(:|>=|<=|=|!=|>|<)(?:"([^"]*)"|/(.+)/|(\S+))$',
);

/// Parses tokenized Scryfall syntax into a query token tree.
class _TokenParser {
  final List<String> tokens;
  int pos = 0;
  _TokenParser(this.tokens);

  /// Parses the complete token list.
  QueryToken parse() {
    final result = _parseOr();
    if (pos != tokens.length) {
      throw ScryfallQueryException(
        ScryfallQueryError.unexpectedToken,
        tokens[pos],
      );
    }
    return result;
  }

  /// Parses OR expressions and their operands.
  QueryToken _parseOr() {
    final terms = [_parseAnd()];
    while (pos < tokens.length && tokens[pos].toUpperCase() == 'OR') {
      pos++;
      terms.add(_parseAnd());
    }
    return terms.length == 1
        ? terms.first
        : ListToken(isOR: true, tokens: terms);
  }

  /// Parses AND expressions and implicit adjacent terms.
  QueryToken _parseAnd() {
    final terms = <QueryToken>[];
    while (pos < tokens.length &&
        tokens[pos].toUpperCase() != 'OR' &&
        tokens[pos] != ')') {
      terms.add(_parseTerm());
    }
    if (terms.isEmpty) {
      if (pos >= tokens.length) {
        throw const ScryfallQueryException(ScryfallQueryError.incomplete);
      }
      throw ScryfallQueryException(
        ScryfallQueryError.unexpectedToken,
        tokens[pos],
      );
    }
    return terms.length == 1
        ? terms.first
        : ListToken(isOR: false, tokens: terms);
  }

  /// Parses a single filter or parenthesized expression.
  QueryToken _parseTerm() {
    final tok = tokens[pos];

    if (tok == '(' || tok == '-(') {
      pos++;
      final inner = _parseOr();
      if (pos >= tokens.length || tokens[pos] != ')') {
        throw const ScryfallQueryException(ScryfallQueryError.incomplete);
      }
      pos++;
      return _negate(inner, tok == '-(');
    }

    pos++;
    final m = _filterRe.firstMatch(tok);
    if (m != null) {
      return FilterToken(
        key: m.group(2)!.toLowerCase(),
        op: _mapOp(m.group(3)!),
        value: m.group(4) ?? m.group(5) ?? m.group(6)!,
        isNegated: m.group(1) != null,
        isRegex: m.group(5) != null,
      );
    }

    var value = tok;
    final negated = value.startsWith('-');
    if (negated) value = value.substring(1);
    // `!"Lightning Bolt"` only matches the exact name.
    final isExact = value.length > 1 && value.startsWith('!');
    if (isExact) value = value.substring(1);
    if (value.startsWith('"') && value.endsWith('"') && value.length >= 2) {
      value = value.substring(1, value.length - 1);
    }
    return FilterToken(
      key: 'name',
      op: isExact ? FilterOp.eq : FilterOp.contains,
      value: value,
      isNegated: negated,
    );
  }

  /// Applies negation to a query token.
  QueryToken _negate(QueryToken t, bool negated) {
    if (!negated) return t;
    return switch (t) {
      FilterToken f => FilterToken(
        key: f.key,
        op: f.op,
        value: f.value,
        isNegated: !f.isNegated,
        isRegex: f.isRegex,
      ),
      ListToken l => ListToken(
        isOR: l.isOR,
        tokens: l.tokens,
        isNegated: !l.isNegated,
      ),
    };
  }
}

// ==============================================================================
// Compiler for compiling QueryToken into a Drift Expression
// ==============================================================================

const Map<String, int> _colorBits = {'w': 1, 'u': 2, 'b': 4, 'r': 8, 'g': 16};

/// Converts a color name, nickname, or color combination into a bit mask.
int _colorMaskFromValue(String value) {
  final v = value.toLowerCase();
  const nicknames = {
    'white': 1,
    'blue': 2,
    'black': 4,
    'red': 8,
    'green': 16,
    'colorless': 0,
    'c': 0,
    // Guilds
    'azorius': 3, // w u
    'dimir': 6, // u b
    'rakdos': 12, // b r
    'gruul': 24, // r g
    'selesnya': 17, // g w
    'orzhov': 5, // w b
    'izzet': 10, // u r
    'golgari': 20, // b g
    'boros': 9, // r w
    'simic': 18, // g u
    // Strixhaven Colleges
    'prismari': 10, // u r
    'lorehold': 9, // w r
    'silverquill': 5, // w b
    'quandrix': 18, // g u
    'witherbloom': 20, // b g
    // Shards
    'esper': 7, // w u b
    'grixis': 14, // u b r
    'jund': 28, // b r g
    'naya': 25, // r g w
    'bant': 19, // g w u
    // Wedges
    'abzan': 21, // w b g
    'jeskai': 11, // w u r
    'sultai': 22, // u b g
    'mardu': 13, // w b r
    'temur': 26, // u r g
    // Four-Color
    'chaos': 30, // u b r g
    'aggression': 29, // w b r g
    'altruism': 27, // w u r g
    'growth': 23, // w u b g
    'artifice': 15, // w u b r
    // Nephilim-Nicknames
    'glint-eye': 30, // u b r g
    'dune-brood': 29, // w b r g
    'ink-treader': 27, // w u r g
    'witch-maw': 23, // w u b g
    'yore-tiller': 15, // w u b r
    // Five-Color
    'five': 31, // w u b r g
    'five-color': 31, // w u b r g
  };
  if (nicknames.containsKey(v)) return nicknames[v]!;

  var mask = 0;
  for (final ch in v.split('')) {
    mask |= _colorBits[ch] ?? 0;
  }
  return mask;
}

/// Returns the database column containing legality for the given format.
GeneratedColumn<String> _legalityColumn($ScryfallCardsTable t, String format) {
  return switch (format.toLowerCase()) {
    'standard' => t.legalStandard,
    'future' => t.legalFuture,
    'historic' => t.legalHistoric,
    'timeless' => t.legalTimeless,
    'gladiator' => t.legalGladiator,
    'pioneer' => t.legalPioneer,
    'modern' => t.legalModern,
    'legacy' => t.legalLegacy,
    'pauper' => t.legalPauper,
    'vintage' => t.legalVintage,
    'penny' => t.legalPenny,
    'edh' => t.legalCommander,
    'commander' => t.legalCommander,
    'oathbreaker' => t.legalOathbreaker,
    'standardbrawl' => t.legalStandardBrawl,
    'brawl' => t.legalBrawl,
    'alchemy' => t.legalAlchemy,
    'paupercommander' => t.legalPauperCommander,
    'duel' => t.legalDuel,
    'oldschool' => t.legalOldSchool,
    'premodern' => t.legalPremodern,
    'predh' => t.legalPredh,
    _ => throw ScryfallQueryException(ScryfallQueryError.unknownFormat, format),
  };
}

/// Builds a numeric comparison expression from a filter value.
Expression<bool> _numericExpression(
  Expression<double> col,
  FilterOp op,
  String rawValue,
) {
  final n = double.tryParse(rawValue);
  if (n == null) {
    throw ScryfallQueryException(ScryfallQueryError.invalidNumber, rawValue);
  }
  return switch (op) {
    FilterOp.contains => col.equals(n),
    FilterOp.eq => col.equals(n),
    FilterOp.ne => col.equals(n).not(),
    FilterOp.gt => col.isBiggerThanValue(n),
    FilterOp.gte => col.isBiggerOrEqualValue(n),
    FilterOp.lt => col.isSmallerThanValue(n),
    FilterOp.lte => col.isSmallerOrEqualValue(n),
  };
}

/// The number in a power, toughness or loyalty column. `*` counts as 0 and the
/// power of Infinity Elemental (∞) is bigger than any other.
Expression<double> _statValue(Expression<String> col) =>
    FunctionCallExpression<String>('REPLACE', [
      col,
      const Constant('∞'),
      const Constant('1e99'),
    ]).cast<double>();

/// Builds a numeric comparison for values stored as strings.
Expression<bool> _numericStringExpression(
  Expression<String> col,
  FilterOp op,
  String rawValue,
) {
  // Convert * to 0, since Scryfall treats * as 0 for comparison purposes
  final n = rawValue == '*' ? 0.0 : double.tryParse(rawValue);
  if (n == null) {
    throw ScryfallQueryException(ScryfallQueryError.invalidNumber, rawValue);
  }
  final number = _statValue(col);
  final expr = switch (op) {
    FilterOp.contains => number.equals(n),
    FilterOp.eq => number.equals(n),
    FilterOp.ne => number.equals(n).not(),
    FilterOp.gt => number.isBiggerThanValue(n),
    FilterOp.gte => number.isBiggerOrEqualValue(n),
    FilterOp.lt => number.isSmallerThanValue(n),
    FilterOp.lte => number.isSmallerOrEqualValue(n),
  };
  return col.isNull().not() & expr;
}

/// Values of Scryfall's rarity field in ascending order. `special` (e.g. the
/// timeshifted cards) and `bonus` are not printed rarities, but Scryfall uses
/// them in its data.
const List<String> _rarityOrder = [
  'common',
  'uncommon',
  'rare',
  'special',
  'mythic',
  'bonus',
];

/// Builds a comparison expression for the ordered rarity values.
Expression<bool> _rarityCompareExpression(
  Expression<String> col,
  FilterOp op,
  String rawValue,
) {
  final v = rawValue.toLowerCase();
  final index = _rarityOrder.indexWhere((r) => r == v || r[0] == v);
  if (index < 0) {
    throw ScryfallQueryException(ScryfallQueryError.invalidRarity, rawValue);
  }
  return switch (op) {
    FilterOp.contains || FilterOp.eq => col.equals(_rarityOrder[index]),
    FilterOp.ne => col.equals(_rarityOrder[index]).not(),
    FilterOp.gt => col.isIn(_rarityOrder.sublist(index + 1)),
    FilterOp.gte => col.isIn(_rarityOrder.sublist(index)),
    FilterOp.lt => col.isIn(_rarityOrder.sublist(0, index)),
    FilterOp.lte => col.isIn(_rarityOrder.sublist(0, index + 1)),
  };
}

/// Builds a color or color identity comparison from a bit mask.
Expression<bool> _colorMaskExpression(
  Expression<int> col,
  FilterOp op,
  String rawValue,
  bool isIdentity,
) {
  final v = rawValue.toLowerCase();

  if (v == 'c' || v == 'colorless') {
    final isColorless = col.equals(0);
    return op == FilterOp.ne ? isColorless.not() : isColorless;
  }

  Expression<int> bitAsInt(int bit) {
    final hasBit = col.bitwiseAnd(Constant(bit)).equals(bit);
    return const Constant(1).iif(hasBit, const Constant(0));
  }

  Expression<int> colorPopcount =
      bitAsInt(1) + bitAsInt(2) + bitAsInt(4) + bitAsInt(8) + bitAsInt(16);

  if (v == 'm' || v == 'multicolor') {
    final isMulti = colorPopcount.isBiggerOrEqualValue(2);
    return op == FilterOp.ne ? isMulti.not() : isMulti;
  }

  final asNumber = int.tryParse(v);
  if (asNumber != null) {
    final count = colorPopcount;
    return switch (op) {
      FilterOp.contains || FilterOp.eq => count.equals(asNumber),
      FilterOp.ne => count.equals(asNumber).not(),
      FilterOp.gt => count.isBiggerThanValue(asNumber),
      FilterOp.gte => count.isBiggerOrEqualValue(asNumber),
      FilterOp.lt => count.isSmallerThanValue(asNumber),
      FilterOp.lte => count.isSmallerOrEqualValue(asNumber),
    };
  }

  final mask = _colorMaskFromValue(v);
  final maskConst = Constant(mask);
  final isSuperset = col.bitwiseAnd(maskConst).equals(mask);
  final isSubset = col.bitwiseAnd(maskConst).equalsExp(col);
  final isEqual = col.equals(mask);

  return switch (op) {
    FilterOp.contains => isIdentity ? isSubset : isSuperset,
    FilterOp.gte => isSuperset,
    FilterOp.gt => isSuperset & isEqual.not(),
    FilterOp.lte => isSubset,
    FilterOp.lt => isSubset & isEqual.not(),
    FilterOp.eq => isEqual,
    FilterOp.ne => isEqual.not(),
  };
}

/// Builds a comparison for the mana a card can produce. Colorless mana is not
/// part of the bit mask, so it is checked separately.
Expression<bool> _producesExpression(
  $ScryfallCardsTable t,
  FilterOp op,
  String rawValue,
) {
  final v = rawValue.toLowerCase();
  final producesMana = t.producedManaJson.like('%"%');
  final producesColorless = t.producedManaJson.like('%"C"%');

  final wantsColorless =
      v == 'colorless' ||
      (v.contains('c') && RegExp(r'^[wubrgc]+$').hasMatch(v));
  final colors = v == 'colorless' ? '' : v.replaceAll('c', '');

  if (!wantsColorless) {
    final match = _colorMaskExpression(t.producedManaMask, op, v, false);
    final allowsColorless = switch (op) {
      FilterOp.eq || FilterOp.lt || FilterOp.lte => false,
      _ => true,
    };
    return allowsColorless
        ? producesMana & match
        : producesMana & producesColorless.not() & match;
  }

  final mask = _colorMaskFromValue(colors);
  final masked = t.producedManaMask.bitwiseAnd(Constant(mask));
  final isSuperset = producesColorless & masked.equals(mask);
  final isSubset = producesMana & masked.equalsExp(t.producedManaMask);
  final isEqual = producesColorless & t.producedManaMask.equals(mask);
  return switch (op) {
    FilterOp.contains || FilterOp.gte => isSuperset,
    FilterOp.gt => isSuperset & isEqual.not(),
    FilterOp.lte => isSubset,
    FilterOp.lt => isSubset & isEqual.not(),
    FilterOp.eq => isEqual,
    FilterOp.ne => producesMana & isEqual.not(),
  };
}

/// What cards call themselves in their text, besides their name.
const List<String> _selfReferences = [
  'creature',
  'land',
  'artifact',
  'enchantment',
  'spell',
  'permanent',
  'card',
  'token',
  'Aura',
  'Case',
  'Class',
  'Equipment',
  'Fortification',
  'Mount',
  'Room',
  'Saga',
  'Siege',
  'Spacecraft',
  'Vehicle',
];

/// Matches the value of [f] in a card text. Scryfall's `~` placeholder stands
/// for the card itself: its name, its short name ("Aurelia" for "Aurelia, the
/// Warleader") or a phrase like "this creature".
///
/// Reminder text (in parentheses) is ignored unless [withReminderText] is set.
Expression<bool> _textExpression(
  Expression<String> textCol,
  Expression<String> nameCol,
  FilterToken f, {
  required bool withReminderText,
}) {
  final text = f.value.contains('~')
      ? _replaceSelfReferences(textCol, nameCol)
      : textCol;

  // The next parenthesis after the match must not be a closing one.
  const outsideParentheses = r'(?![^()]*\))';
  final ignoreReminder =
      !withReminderText &&
      !f.value.contains(f.isRegex ? r'\(' : '(') &&
      !f.value.contains(f.isRegex ? r'\)' : ')');

  if (f.isRegex) {
    return _regexExpression(
      text,
      f.value,
      suffix: ignoreReminder ? outsideParentheses : '',
    );
  }

  // Replacing is slow, so first check that the parts around `~` are there.
  final contains = f.value
      .split('~')
      .where((part) => f.value.contains('~') && part.isNotEmpty)
      .map((part) => textCol.like('%$part%'))
      .followedBy([text.like('%${f.value}%')])
      .reduce((a, b) => a & b);
  if (!ignoreReminder) return contains;
  // LIKE is much faster, so the regex only has to check the remaining rows.
  return contains &
      text.regexp(
        '${RegExp.escape(f.value)}$outsideParentheses',
        caseSensitive: false,
      );
}

/// Matches a regular expression entered by the user.
Expression<bool> _regexExpression(
  Expression<String> col,
  String pattern, {
  String suffix = '',
}) {
  try {
    RegExp(pattern);
  } on FormatException {
    throw ScryfallQueryException(ScryfallQueryError.invalidRegex, pattern);
  }
  return col.regexp(
    '(?:$pattern)$suffix',
    multiLine: true,
    caseSensitive: false,
  );
}

/// Replaces everything a card calls itself in [textCol] with `~`.
Expression<String> _replaceSelfReferences(
  Expression<String> textCol,
  Expression<String> nameCol,
) {
  Expression<String> replace(Expression<String> col, Expression<String> what) =>
      FunctionCallExpression<String>('REPLACE', [
        col,
        what,
        const Constant('~'),
      ]);

  // "Aurelia" for "Aurelia, the Warleader", "Sharuum" for "Sharuum the
  // Hegemon". Empty for other names, which makes REPLACE a no-op.
  Expression<String> nameBefore(String separator) =>
      FunctionCallExpression<String>('SUBSTR', [
        nameCol,
        const Constant(1),
        FunctionCallExpression<int>('INSTR', [nameCol, Constant(separator)]) -
            const Constant(1),
      ]);

  var text = replace(textCol, nameCol);
  text = replace(text, nameBefore(','));
  text = replace(text, nameBefore(' the '));
  for (final reference in _selfReferences) {
    text = replace(text, Constant('this $reference'));
    text = replace(text, Constant('This $reference'));
  }
  return text;
}

const Map<String, String> _nameReplacements = {
  "'": '', '’': '', ',': '', //
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ñ': 'n', 'ç': 'c', 'ß': 'ss', 'æ': 'ae',
  'Á': 'a', 'À': 'a', 'Â': 'a', 'Ä': 'a', 'Å': 'a',
  'É': 'e', 'Í': 'i', 'Ó': 'o', 'Ö': 'o',
  'Ú': 'u', 'Û': 'u', 'Ü': 'u', 'Æ': 'ae',
};

/// Matches a card name, ignoring accents, apostrophes and commas, so that
/// `jotun` finds "Jötun Grunt" and `urzas saga` finds "Urza's Saga".
Expression<bool> _nameExpression(Expression<String> col, FilterToken f) {
  if (f.isRegex) return _regexExpression(col, f.value);

  var value = f.value;
  Expression<String> withoutPunctuation = col;
  Expression<String> withoutAccents = col;
  for (final MapEntry(key: from, value: to) in _nameReplacements.entries) {
    value = value.replaceAll(from, to);
    Expression<String> replace(Expression<String> name) =>
        FunctionCallExpression<String>('REPLACE', [
          name,
          Constant(from),
          Constant(to),
        ]);
    withoutAccents = replace(withoutAccents);
    if (from == "'" || from == ',') {
      withoutPunctuation = replace(withoutPunctuation);
    }
  }

  final wildcard = f.op == FilterOp.eq ? '' : '%';
  final pattern = '$wildcard$value$wildcard';
  // Replacing is slow, so only do it for names that contain such characters.
  final hasPunctuation = col.like("%'%") | col.like('%,%');
  final hasAccents = FunctionCallExpression<bool>('GLOB', [
    const Constant('*[^ -~]*'),
    col,
  ]);
  return col.like('$wildcard${f.value}$wildcard') |
      (hasPunctuation & withoutPunctuation.like(pattern)) |
      (hasAccents & withoutAccents.like(pattern));
}

/// Builds a comparison between power and toughness values.
Expression<bool> _powerToughnessCompareExpression(
  Expression<String> col,
  FilterOp op,
  Expression<String> otherCol,
) {
  final colNum = col.cast<double>();
  final otherColNum = otherCol.cast<double>();
  return switch (op) {
    FilterOp.contains || FilterOp.eq => colNum.equalsExp(otherColNum),
    FilterOp.ne => colNum.equalsExp(otherColNum).not(),
    FilterOp.gt => colNum.isBiggerThan(otherColNum),
    FilterOp.gte => colNum.isBiggerOrEqual(otherColNum),
    FilterOp.lt => colNum.isSmallerThan(otherColNum),
    FilterOp.lte => colNum.isSmallerOrEqual(otherColNum),
  };
}

/// Layouts whose colors, power etc. are only stored on the faces. Both parts of
/// a meld card are cards of their own and have these values themselves.
const List<String> _twoSidedLayouts = [
  'transform',
  'modal_dfc',
  'reversible_card',
  'double_faced_token',
];

/// Applies a card condition and falls back to matching card faces when needed.
Expression<bool> _withFaceFallback(
  $ScryfallCardsTable t,
  AppDatabase db,
  Expression<bool> cardMatch,
  Expression<bool> faceCondition,
) {
  final needsFaceValues = t.layout.isIn(_twoSidedLayouts);
  return (needsFaceValues & _anyFaceMatches(db, t.scryfallId, faceCondition)) |
      (needsFaceValues.not() & cardMatch);
}

/// Resolves a date, `now`/`today` or a set code to an ISO date (yyyy-mm-dd).
String _parseDate(String value, List<ScryfallSet> allSets) {
  final v = value.toLowerCase();
  if (v == 'now' || v == 'today') {
    return DateTime.now().toIso8601String().substring(0, 10);
  }
  for (final set in allSets) {
    if (set.code.toLowerCase() == v) return set.releasedAt;
  }
  final date = DateTime.tryParse(value);
  if (date == null) {
    throw ScryfallQueryException(ScryfallQueryError.invalidDate, value);
  }
  return date.toIso8601String().substring(0, 10);
}

/// Builds a date comparison expression. ISO dates can be compared as text.
Expression<bool> _dateCompareExpression(
  Expression<String> col,
  FilterOp op,
  String date,
) {
  return switch (op) {
    FilterOp.contains || FilterOp.eq => col.equals(date),
    FilterOp.ne => col.equals(date).not(),
    FilterOp.gt => col.isBiggerThanValue(date),
    FilterOp.gte => col.isBiggerOrEqualValue(date),
    FilterOp.lt => col.isSmallerThanValue(date),
    FilterOp.lte => col.isSmallerOrEqualValue(date),
  };
}

const Map<String, String> _hybridCanonicalOrder = {
  'UW': 'WU', 'BU': 'UB', 'RB': 'BR', 'GR': 'RG', 'WG': 'GW', // allied
  'BW': 'WB', 'RU': 'UR', 'GB': 'BG', 'WR': 'RW', 'UG': 'GU', // enemy
};

/// Parses a mana cost into canonical mana symbols.
List<String> _parseManaSymbols(String value) {
  if (value.contains('{')) {
    final matches = RegExp(r'\{([^}]+)\}').allMatches(value);
    return matches.map((m) {
      var symbol = m.group(1)!.toUpperCase();

      String canonicalizeColorPair(String twoColors) {
        return _hybridCanonicalOrder[twoColors] ?? twoColors;
      }

      final phyrexianHybrid = RegExp(
        r'^([WUBRG])/([WUBRG])/P$',
      ).firstMatch(symbol);
      if (phyrexianHybrid != null) {
        final pair = canonicalizeColorPair(
          '${phyrexianHybrid.group(1)}${phyrexianHybrid.group(2)}',
        );
        symbol = '${pair[0]}/${pair[1]}/P';
      } else if (RegExp(r'^[WUBRG]/[WUBRG]$').hasMatch(symbol)) {
        final pair = canonicalizeColorPair(symbol.replaceAll('/', ''));
        symbol = '${pair[0]}/${pair[1]}';
      }

      return '{$symbol}';
    }).toList();
  }
  final upper = value.toUpperCase();
  const validChars = 'WUBRGCSXYZP';
  final symbols = <String>[];
  final digitBuf = StringBuffer();

  void flushDigits() {
    if (digitBuf.isNotEmpty) {
      symbols.add('{${digitBuf.toString()}}');
      digitBuf.clear();
    }
  }

  for (final c in upper.split('')) {
    if (int.tryParse(c) != null) {
      digitBuf.write(c);
    } else if (validChars.contains(c)) {
      flushDigits();
      symbols.add('{$c}');
    } else {
      throw ScryfallQueryException(ScryfallQueryError.invalidMana, value);
    }
  }
  flushDigits();
  return symbols;
}

/// Removes the given mana symbols from a database expression.
Expression<String> _stripSymbols(
  Expression<String> col,
  Iterable<String> symbols,
) {
  var expr = col;
  for (final s in symbols) {
    expr = FunctionCallExpression<String>('REPLACE', [
      expr,
      Constant(s),
      const Constant(''),
    ]);
  }
  return expr;
}

/// Builds a mana cost comparison from parsed mana symbols.
Expression<bool> _manaCostExpression(
  Expression<String> col,
  FilterOp op,
  String rawValue,
) {
  // Generic mana is compared by its amount: {3}{W}{W} contains {2}{W}{W}.
  var generic = 0;
  final counts = <String, int>{};
  for (final s in _parseManaSymbols(rawValue)) {
    final amount = int.tryParse(s.substring(1, s.length - 1)) ?? 0;
    if (amount > 0) {
      generic += amount;
    } else {
      counts[s] = (counts[s] ?? 0) + 1;
    }
  }

  Expression<int> occurrenceDiff(String symbol) {
    return FunctionCallExpression<int>('LENGTH', [col]) -
        FunctionCallExpression<int>('LENGTH', [
          _stripSymbols(col, [symbol]),
        ]);
  }

  Expression<bool> all(Iterable<Expression<bool>> conditions) =>
      conditions.fold(const Constant(true), (a, b) => a & b);

  final genericSymbols = [for (var i = 1; i <= 20; i++) '{$i}'];
  Expression<int> genericAmount = const Constant(0);
  for (var i = 1; i <= genericSymbols.length; i++) {
    genericAmount =
        genericAmount +
        Constant(i).iif(col.contains(genericSymbols[i - 1]), const Constant(0));
  }

  final hasAll =
      all(
        counts.entries.map(
          (e) => occurrenceDiff(
            e.key,
          ).isBiggerOrEqualValue(e.value * e.key.length),
        ),
      ) &
      genericAmount.isBiggerOrEqualValue(generic);
  final matchesExactCounts =
      all(
        counts.entries.map(
          (e) => occurrenceDiff(e.key).equals(e.value * e.key.length),
        ),
      ) &
      genericAmount.equals(generic);
  final atMostCounts =
      all(
        counts.entries.map(
          (e) => occurrenceDiff(
            e.key,
          ).isSmallerOrEqualValue(e.value * e.key.length),
        ),
      ) &
      genericAmount.isSmallerOrEqualValue(generic);
  final noOtherSymbols = _stripSymbols(col, [
    ...counts.keys,
    ...genericSymbols,
  ]).equals('');

  final isSubset = col.equals('').not() & noOtherSymbols & atMostCounts;
  final isEqual = col.equals('').not() & matchesExactCounts & noOtherSymbols;

  return switch (op) {
    FilterOp.contains => hasAll,
    FilterOp.eq => isEqual,
    FilterOp.ne => isEqual.not(),
    FilterOp.gte => hasAll,
    FilterOp.gt => hasAll & isEqual.not(),
    FilterOp.lte => isSubset,
    FilterOp.lt => isSubset & isEqual.not(),
  };
}

/// Checks whether a mana cost contains a hybrid mana symbol.
Expression<bool> _hasHybridSymbol(Expression<String> manaCost) {
  return manaCost.like('%W/U%') |
      manaCost.like('%W/B%') |
      manaCost.like('%B/R%') |
      manaCost.like('%B/G%') |
      manaCost.like('%U/B%') |
      manaCost.like('%U/R%') |
      manaCost.like('%R/G%') |
      manaCost.like('%R/W%') |
      manaCost.like('%G/W%') |
      manaCost.like('%G/U%') |
      // Hybrids with generic or colorless mana, e.g. {2/W} and {C/W}
      manaCost.like('%{2/%') |
      manaCost.like('%{C/%');
}

/// The type line of the front face, or the whole one for one-sided cards.
Expression<String> _frontTypeLine($ScryfallCardsTable t) =>
    FunctionCallExpression<String>('SUBSTR', [
      t.typeLine,
      const Constant(1),
      FunctionCallExpression<int>('INSTR', [
        t.typeLine + const Constant(' // '),
        const Constant(' // '),
      ]),
    ]);

/// Matches cards that can be a commander because of their type. Only the front
/// face counts, and the result of a meld isn't a card in a deck.
Expression<bool> _isLegendaryCommanderType($ScryfallCardsTable t) {
  final type = _frontTypeLine(t);
  final isMeldResult =
      t.layout.equals('meld') & t.oracleText.like('%meld%').not();
  return type.like('%Legendary%') &
      isMeldResult.not() &
      (type.like('%Creature%') |
          type.like('%Vehicle%') |
          (type.like('%Spacecraft%') & t.power.isNotNull()));
}

/// Builds the expression for an Scryfall `is:` or `not:` filter.
Expression<bool> _isExpression(
  $ScryfallCardsTable t,
  String value,
  Map<String, List<String>> oracleTagIds,
  AppDatabase db,
) {
  // Unsupported:
  // - newinpauper
  // - planeswalker_deck, league, buyabox, giftbox, intro_pack, gameday, prerelease, release, fnm, judge_gift, arena_league, player_rewards, media_insert, instore, convention, set_promo
  // - universesbeyond, default, atypical, new
  // - unique
  // - digital, alchemy, rebalanced, spotlight, scryfallpreview
  // - colorshifted
  switch (value.toLowerCase()) {
    // Mana Costs
    case 'hybrid':
      return _withFaceFallback(
        t,
        db,
        _hasHybridSymbol(t.manaCost),
        _hasHybridSymbol(db.scryfallCardFaces.manaCost),
      );
    case 'phyrexian':
      return _withFaceFallback(
        t,
        db,
        t.manaCost.like('%/P}%') | t.oracleText.like('%/P}%'),
        db.scryfallCardFaces.manaCost.like('%/P}%') |
            db.scryfallCardFaces.oracleText.like('%/P}%'),
      );
    // Multi-faced Cards
    case 'adventure':
      return t.layout.equals('adventure');
    case 'split' || 'flip' || 'transform' || 'meld' || 'leveler' || 'mdfc':
      return t.layout.equals(
        value.toLowerCase().replaceAll('mdfc', 'modal_dfc'),
      );
    case 'dfc':
      return t.layout.equals('transform') | t.layout.equals('modal_dfc');
    case 'meldpart':
      final cardMelds =
          t.oracleText.like('%melds with%') |
          t.oracleText.like('%meld them into%');
      final faceMelds =
          db.scryfallCardFaces.oracleText.like('%melds with%') |
          db.scryfallCardFaces.oracleText.like('%meld them into%');
      return t.layout.equals('meld') &
          (cardMelds | _anyFaceMatches(db, t.scryfallId, faceMelds));
    case 'meldresult':
      final cardMelds =
          t.oracleText.like('%melds with%') |
          t.oracleText.like('%meld them into%');
      final faceMelds =
          db.scryfallCardFaces.oracleText.like('%melds with%') |
          db.scryfallCardFaces.oracleText.like('%meld them into%');
      return t.layout.equals('meld') &
          (cardMelds | _anyFaceMatches(db, t.scryfallId, faceMelds)).not();
    // Spells, Permanents, and Effects
    case 'spell':
      // Everything that can be cast. Lands are played instead, but the
      // adventure of a land is a spell. Only the front face counts, since
      // the back of a transforming card can't be cast.
      final frontType = _frontTypeLine(t);
      const notCastable = [
        'Land',
        'Token',
        'Emblem',
        'Card',
        'Dungeon',
        'Stickers',
        'Conspiracy',
        'Plane',
        'Phenomenon',
        'Scheme',
        'Vanguard',
        'Attraction',
        'Contraption',
      ];
      return t.layout.equals('adventure') |
          notCastable
              .map((type) => typeLineMatches(frontType, type, wholeWord: true))
              .reduce((a, b) => a | b)
              .not();
    case 'permanent':
      return t.typeLine.like('%Creature%') |
          t.typeLine.like('%Artifact%') |
          t.typeLine.like('%Enchantment%') |
          t.typeLine.like('%Planeswalker%') |
          t.typeLine.like('%Land%') |
          t.typeLine.like('%Battle%');
    case 'historic':
      return t.typeLine.like('%Artifact%') |
          t.typeLine.like('%Legendary%') |
          t.typeLine.like('%Saga%');
    case 'party':
      final typeMatch =
          t.typeLine.like('%Cleric%') |
          t.typeLine.like('%Rogue%') |
          t.typeLine.like('%Warrior%') |
          t.typeLine.like('%Wizard%');
      // Only creatures can be in a party, unlike with outlaws.
      return t.typeLine.like('%Creature%') &
          (typeMatch | t.keywordsJson.like('%"Changeling"%'));
    case 'outlaw':
      final typeMatch =
          t.typeLine.like('%Rogue%') |
          t.typeLine.like('%Warlock%') |
          t.typeLine.like('%Assassin%') |
          t.typeLine.like('%Pirate%') |
          t.typeLine.like('%Mercenary%');
      return typeMatch | t.keywordsJson.like('%"Changeling"%');
    case 'modal':
      // "Choose one —" followed by a list of modes. Choosing between two names
      // when a card enters ("choose Abzan or Mardu") doesn't make it modal.
      Expression<bool> isModal(Expression<String> text) =>
          (text.like('%choose%') &
              text.regexp(
                r'chooses? (one|two|three|four|five|six|any|up to|x|both|a |'
                r'that many)[^\n]*\n(•|\{P\})',
                caseSensitive: false,
              )) |
          text.like('Spree%') |
          text.like('Tiered%');
      return _cardOrAnyFace(
        db,
        t.scryfallId,
        isModal(t.oracleText),
        isModal(db.scryfallCardFaces.oracleText),
      );
    case 'vanilla':
      // Text that only consists of a reminder doesn't count.
      Expression<bool> hasText(Expression<String> text) =>
          coalesce([text, const Constant('')]).equals('').not() &
          text.regexp(r'^\([^()]*\)$').not();
      final faceText = db.scryfallCardFaces.oracleText;
      final facesVanilla = _anyFaceMatches(
        db,
        t.scryfallId,
        hasText(faceText),
      ).not();
      // On adventures, only the creature has to be vanilla.
      final adventureVanilla =
          t.layout.equals('adventure') &
          _anyFaceMatches(db, t.scryfallId, _sqlNot(hasText(faceText)));
      return t.typeLine.like('%Creature%') &
          t.typeLine.like('%Land%').not() &
          ((t.hasCardFaces.not() & _sqlNot(hasText(t.oracleText))) |
              (t.hasCardFaces & (facesVanilla | adventureVanilla)));
    case 'frenchvanilla':
      return _tagExpression(
        t,
        'french-vanilla',
        true,
        oracleTagIds,
        const {},
        db,
      );
    case 'bear':
      final ptMatch = _withFaceFallback(
        t,
        db,
        t.power.equals('2') & t.toughness.equals('2'),
        db.scryfallCardFaces.power.equals('2') &
            db.scryfallCardFaces.toughness.equals('2'),
      );
      return ptMatch & t.cmc.equals(2);
    // Extra Cards and Funny Cards
    case 'funny':
      // Un-sets also contain cards that are legal in eternal formats.
      return (t.setType.equals('funny') |
              t.borderColor.equals('silver') |
              _isPlaytestCard(t)) &
          t.legalVintage.equals('not_legal');
    // Sets and Blocks
    case 'booster':
      return t.booster.equals(true);
    case 'promo':
      return t.promo.equals(true);
    case 'datestamped':
    case 'prerelease':
      // Prerelease cards have a date stamp and a number like "123s".
      return t.promo.equals(true) & t.collectorNumber.like('%s');
    case 'unique':
      // Cards that only appeared in one set
      final other = db.alias(db.scryfallCards, 'other');
      final printedOnce = db.selectOnly(other)
        ..addColumns([other.oracleId])
        ..where(other.lang.equals('en') & other.oracleId.isNotNull())
        ..groupBy([
          other.oracleId,
        ], having: other.setCode.count(distinct: true).equals(1));
      return t.oracleId.isInQuery(printedOnce);
    // Format Legality
    case 'commander':
      return _legalityColumn(t, 'commander').equals('legal') &
          (_cardOrAnyFace(
                db,
                t.scryfallId,
                t.oracleText.like('%can be your commander%'),
                db.scryfallCardFaces.oracleText.like('%can be your commander%'),
              ) |
              _isLegendaryCommanderType(t) |
              t.typeLine.like('%background%') |
              t.name.equals('Grist, the Hunger Tide'));
    case 'brawler':
      return _legalityColumn(t, 'brawl').equals('legal') &
          (_isLegendaryCommanderType(t) |
              (_frontTypeLine(t).like('Legendary%Planeswalker%') &
                  (t.layout.equals('meld') & t.oracleText.like('%meld%').not())
                      .not()));
    case 'oathbreaker':
      return _legalityColumn(t, 'oathbreaker').equals('legal') &
          t.typeLine.like('%planeswalker%') &
          t.typeLine.like('%creature%').not() &
          t.typeLine.like('%battle%').not() &
          t.layout.equals('meld').not();
    case 'companion':
      return _cardOrAnyFace(
        db,
        t.scryfallId,
        t.oracleText.like('%Companion — %'),
        db.scryfallCardFaces.oracleText.like('%Companion — %'),
      );
    case 'duelcommander':
      return _legalityColumn(t, 'duel').equals('legal') &
          (_cardOrAnyFace(
                db,
                t.scryfallId,
                t.oracleText.like('%can be your commander%'),
                db.scryfallCardFaces.oracleText.like('%can be your commander%'),
              ) |
              _isLegendaryCommanderType(t) |
              t.name.equals('Grist, the Hunger Tide'));
    case 'partner':
      // Everything that allows a second commander.
      return t.typeLine.like('%Legendary%') &
          (t.keywordsJson.like('%"Partner%') |
              t.keywordsJson.like('%"Friends forever"%') |
              t.keywordsJson.like('%"Choose a background"%') |
              t.keywordsJson.like('%"Doctor\'s companion"%') |
              t.typeLine.like('%Background%') |
              t.typeLine.like('%Time Lord Doctor%'));
    case 'gamechanger':
      return t.gameChanger.equals(true);
    case 'reserved':
      return t.reserved.equals(true);
    // Border, Frame, Foil & Resolution
    case 'showcase':
      return t.frameEffectsJson.like('%"showcase"%');
    case 'extended' || 'extendedart':
      return t.frameEffectsJson.like('%"extendedart"%');
    case 'borderless':
      return t.borderColor.equals('borderless');
    case 'full' || 'fullart':
      return t.fullArt.equals(true);
    case 'nonfoil':
      return t.nonfoil.equals(true);
    case 'foil':
      return t.foil.equals(true);
    case 'etched':
      return t.etched.equals(true);
    case 'glossy':
      return t.glossy.equals(true);
    case 'hires':
      return t.highresImage.equals(true);
    // Reprints
    case 'reprint':
      return t.reprint.equals(true);
    // Shortcuts and Nicknames
    case 'bikeland':
    case 'cycleland':
    case 'bicycleland':
      return t.oracleText.regexp(
        r'\(\{T\}: Add \{[WUBRG]\} or \{[WUBRG]\}\.\)\nThis land enters tapped\.\nCycling \{2\} \(\{2\}, Discard this card: Draw a card\.\)',
      );
    case 'bondland':
    case 'crowdland':
    case 'bbdland':
    case 'battlebondland':
      return t.oracleText.regexp(
        r'This land enters tapped unless you have two or more opponents\.\n\{T\}: Add \{[WUBRG]\} or \{[WUBRG]\}\.',
      );
    case 'bounceland':
    case 'karoo':
      return t.oracleText.regexp(
            r"When this land enters, return a land you control to its owner['’]s hand\.",
          ) |
          t.oracleText.regexp(
            r"When this land enters, sacrifice it unless you return an untapped (Plains|Island|Swamp|Mountain|Forest) you control to its owner['’]s hand\.",
          );
    case 'canopyland':
    case 'canland':
      return t.oracleText.regexp(
        r'\{T\}, Pay 1 life: Add \{[WUBRG]\} or \{[WUBRG]\}\.\n\{1\}, \{T\}, Sacrifice this land: Draw a card\.',
      );
    case 'checkland':
      return t.oracleText.regexp(
        r'This land enters tapped unless you control (an|a) (Plains|Island|Swamp|Mountain|Forest) or (an|a) (Plains|Island|Swamp|Mountain|Forest)\.\n\{T\}: Add \{[WUBRG]\} or \{[WUBRG]\}\.',
      );
    case 'creatureland':
    case 'manland':
      return _tagExpression(
        t,
        'creatureland',
        true,
        oracleTagIds,
        const {},
        db,
      );
    case 'dual':
      return t.oracleText.regexp(
        r'^\(\{T\}: Add \{[WUBRG]\} or \{[WUBRG]\}\.\)$',
      );
    case 'fastland':
      return t.oracleText.regexp(
        r'This land enters tapped unless you control two or fewer other lands\.\n\{T\}: Add \{[WUBRG]\}\ or \{[WUBRG]\}\.',
      );
    case 'fetchland':
      return t.oracleText.regexp(
        r'\{T\}, Pay 1 life, Sacrifice this land: Search your library for (an|a) (Plains|Island|Swamp|Mountain|Forest) or (Plains|Island|Swamp|Mountain|Forest) card, put it onto the battlefield, then shuffle\.',
      );
    case 'filterland':
      return t.typeLine.like('%Land%') &
          (t.oracleText.regexp(
                r'\{T\}: Add \{C\}\.\n\{[WUBRG]/[WUBRG]\}, \{T\}: Add \{[WUBRG]\}\{[WUBRG]\}, \{[WUBRG]\}\{[WUBRG]\}, or \{[WUBRG]\}\{[WUBRG]\}\.',
              ) |
              t.oracleText.regexp(
                r'\{1\}, \{T\}: Add \{[WUBRG]\}\{[WUBRG]\}\.',
              ) |
              t.name.like('%Cascading Cataracts%') |
              t.name.like('%Crystal Quarry%'));
    case 'gainland':
      return t.oracleText.regexp(
        r'This land enters tapped\.\nWhen this land enters, you gain 1 life\.\n\{T\}: Add \{[WUBRG]\} or \{[WUBRG]\}\.',
      );
    case 'painland':
      return t.oracleText.regexp(
        r'^\{T\}: Add \{C\}\.\n\{T\}: Add \{[WUBRG]\} or \{[WUBRG]\}\. This land deals 1 damage to you\.',
      );
    case 'pathway':
      return t.typeLine.equals('Land // Land');
    case 'scryland':
      return t.oracleText.regexp(
        r'This land enters tapped\.\nWhen this land enters, scry 1\. \(Look at the top card of your library\. You may put that card on the bottom\.\)\n\{T\}: Add \{[WUBRG]\} or \{[WUBRG]\}\.',
      );
    case 'surveilland':
      return t.oracleText.regexp(
        r'\(\{T\}: Add \{[WUBRG]\} or \{[WUBRG]\}\.\)\nThis land enters tapped\.\nWhen this land enters, surveil 1\. \(Look at the top card of your library\. You may put it into your graveyard\.\)',
      );
    case 'shadowland':
    case 'snarl':
      return t.oracleText.regexp(
        r"As this land enters, you may reveal (an|a) (Plains|Island|Swamp|Mountain|Forest) or (Plains|Island|Swamp|Mountain|Forest) card from your hand\. If you don['’]t, this land enters tapped\.\n\{T\}: Add \{[WUBRG]\} or \{[WUBRG]\}\.",
      );
    case 'shockland':
      return t.oracleText.regexp(
        r"\(\{T\}: Add \{[WUBRG]\} or \{[WUBRG]\}\.\)\nAs this land enters, you may pay 2 life\. If you don['’]t, it enters tapped\.",
      );
    case 'slowland':
      return t.oracleText.regexp(
        r'This land enters tapped unless you control two or more other lands\.\n\{T\}: Add \{[WUBRG]\} or \{[WUBRG]\}\.',
      );
    case 'storageland':
      return t.oracleText.like('%storage counter%') & t.typeLine.like('%Land%');
    case 'tangoland':
    case 'battleland':
      return t.oracleText.regexp(
        r'\(\{T\}: Add \{[WUBRG]\} or \{[WUBRG]\}\.\)\nThis land enters tapped unless you control two or more basic lands\.',
      );
    case 'tricycleland':
    case 'trikeland':
    case 'triome':
      return t.oracleText.regexp(
        r'\(\{T\}: Add \{[WUBRG]\}, \{[WUBRG]\}, or \{[WUBRG]\}\.\)\nThis land enters tapped\.\nCycling \{3\} \(\{3\}, Discard this card: Draw a card\.\)',
      );
    case 'triland':
      return t.oracleText.regexp(
        r'This land enters tapped\.\n\{T\}: Add \{[WUBRG]\}, \{[WUBRG]\}, or \{[WUBRG]\}\.',
      );
    case 'masterpiece':
      return t.setType.equals('masterpiece');
    // Default
    default:
      throw ScryfallQueryException(ScryfallQueryError.unknownIsValue, value);
  }
}

/// Builds a tag lookup expression for Oracle or Illustration Tags.
Expression<bool> _tagExpression(
  $ScryfallCardsTable t,
  String tag,
  bool isOracleTag,
  Map<String, List<String>> oracleTagIds,
  Map<String, List<String>> illustrationTagIds,
  AppDatabase db,
) {
  final lookup = isOracleTag ? oracleTagIds : illustrationTagIds;
  final ids = lookup[tag.toLowerCase()] ?? const <String>[];
  if (ids.isEmpty) return const Constant(false);
  if (isOracleTag) return t.oracleId.isIn(ids);
  // Two-sided cards only have illustrations on their faces.
  return t.illustrationId.isIn(ids) |
      (t.hasCardFaces &
          _anyFaceMatches(
            db,
            t.scryfallId,
            db.scryfallCardFaces.illustrationId.isIn(ids),
          ));
}

/// Compares the price of a card. Like on Scryfall, the foil or etched price only
/// counts if there is no price for a nonfoil version.
Expression<bool> _priceExpression(
  List<Expression<String>> prices,
  FilterOp op,
  String value,
) => _numericStringExpression(coalesce(prices), op, value);

/// Builds a set expression for a block or set group.
Expression<bool> _blockAndGroupExpression(
  $ScryfallCardsTable t,
  String code,
  List<ScryfallSet> allSets,
  bool isBlock,
) {
  List<String> sets;
  if (isBlock) {
    sets = allSets
        .where(
          (s) =>
              s.blockCode?.toLowerCase() == code.toLowerCase() ||
              s.blockName?.toLowerCase() == code.toLowerCase(),
        )
        .map((s) => s.code.toLowerCase())
        .toList();
  } else {
    greatestAncestorSetCode(String code) {
      final set = allSets.firstWhere(
        (s) => s.code.toLowerCase() == code.toLowerCase(),
        orElse: () =>
            throw ScryfallQueryException(ScryfallQueryError.unknownSet, code),
      );
      if (set.parentSetCode == null) return set.code.toLowerCase();
      return greatestAncestorSetCode(set.parentSetCode!);
    }

    // Get all sets that have the same greatest ancestor set code
    final ancestorCode = greatestAncestorSetCode(code);
    if (ancestorCode == null) {
      throw ScryfallQueryException(ScryfallQueryError.unknownSet, code);
    }
    sets = allSets
        .where((s) => greatestAncestorSetCode(s.code) == ancestorCode)
        .map((s) => s.code.toLowerCase())
        .toList();
  }
  if (sets.isEmpty) {
    throw ScryfallQueryException(ScryfallQueryError.unknownSet, code);
  }
  return t.setCode.isIn(sets);
}

/// Checks whether any face of a card matches the given condition.
Expression<bool> _anyFaceMatches(
  AppDatabase db,
  Expression<String> cardId,
  Expression<bool> condition,
) {
  final facesQuery = db.selectOnly(db.scryfallCardFaces)
    ..addColumns([db.scryfallCardFaces.cardId])
    ..where(db.scryfallCardFaces.cardId.equalsExp(cardId) & condition);
  return existsQuery(facesQuery);
}

/// Matches a card or any of its faces against the given conditions.
Expression<bool> _cardOrAnyFace(
  AppDatabase db,
  Expression<String> cardId,
  Expression<bool> cardCondition,
  Expression<bool> faceCondition,
) {
  return cardCondition | _anyFaceMatches(db, cardId, faceCondition);
}

/// Compiles a single filter token into a Drift database expression.
Expression<bool> _compileFilter(
  $ScryfallCardsTable t,
  FilterToken f,
  Map<String, List<String>> oracleTagIds,
  Map<String, List<String>> illustrationTagIds,
  List<ScryfallSet> allSets,
  Set<String> knownTypes,
  AppDatabase db,
) {
  // Unsupported filters (from the original scryfall syntax):
  // - edhrecrank (not included in scryfall data)
  // - cube (not included in scryfall data)
  // - game (paper only)
  // - new (way to complicated to be worth it)
  const regexKeys = {
    'name',
    't',
    'type',
    'o',
    'oracle',
    'fo',
    'fulloracle',
    'ft',
    'flavor',
  };
  if (f.isRegex && !regexKeys.contains(f.key)) {
    throw ScryfallQueryException(ScryfallQueryError.invalidRegex, f.value);
  }

  switch (f.key) {
    case 'name':
      final nameMatch =
          _nameExpression(t.name, f) |
          _nameExpression(t.printedName, f) |
          _nameExpression(t.flavorName, f);
      if (f.op != FilterOp.eq && !f.isRegex) {
        // Translated names of double-faced cards are only on the faces.
        return nameMatch |
            (t.hasCardFaces &
                _anyFaceMatches(
                  db,
                  t.scryfallId,
                  _nameExpression(db.scryfallCardFaces.printedName, f),
                ));
      }
      return nameMatch |
          _anyFaceMatches(
            db,
            t.scryfallId,
            _nameExpression(db.scryfallCardFaces.name, f),
          );

    // Colors and Color Identity
    case 'c':
    case 'color':
      final cardMatch = _colorMaskExpression(t.colorMask, f.op, f.value, false);
      final faceMatch = _anyFaceMatches(
        db,
        t.scryfallId,
        _colorMaskExpression(
          db.scryfallCardFaces.colorMask,
          f.op,
          f.value,
          false,
        ),
      );
      final needsFaceColors = t.layout.isIn(_twoSidedLayouts);
      return (needsFaceColors & faceMatch) |
          (needsFaceColors.not() & cardMatch);

    case 'id':
    case 'identity':
    case 'commander':
      return _colorMaskExpression(t.colorIdentityMask, f.op, f.value, true);

    // Card Types
    case 't':
    case 'type':
      if (f.isRegex) {
        return _regexExpression(t.typeLine, f.value) |
            _regexExpression(t.printedTypeLine, f.value);
      }
      final type = _typeValue(f.value);
      return typeLineMatches(
            t.typeLine,
            type,
            wholeWord: knownTypes.contains(type),
          ) |
          // Translated type lines compound words ("Drachenkrieger"), so the
          // value may also be the start of a word.
          typeLineMatches(t.printedTypeLine, f.value, wholeWord: false) |
          (t.hasCardFaces &
              _anyFaceMatches(
                db,
                t.scryfallId,
                typeLineMatches(
                  db.scryfallCardFaces.printedTypeLine,
                  f.value,
                  wholeWord: false,
                ),
              ));

    // Card Text
    case 'o':
    case 'oracle':
    case 'fo':
    case 'fulloracle':
      final full = f.key.startsWith('f');
      Expression<bool> match(
        Expression<String> text,
        Expression<String> name, {
        // Like Scryfall, always include the reminder text of printed texts.
        bool isPrinted = false,
      }) => _textExpression(text, name, f, withReminderText: full || isPrinted);
      final cardMatch =
          match(t.oracleText, t.name) |
          match(t.printedText, t.name, isPrinted: true);
      final faces = db.scryfallCardFaces;
      final faceMatch =
          match(faces.oracleText, faces.name) |
          match(faces.printedText, faces.name, isPrinted: true);
      return cardMatch | _anyFaceMatches(db, t.scryfallId, faceMatch);

    case 'kw':
    case 'keyword':
      return t.keywordsJson.like('%"${f.value}"%');

    // Mana Costs
    case 'm':
    case 'mana':
      final cardMatch = _manaCostExpression(t.manaCost, f.op, f.value);
      final faceMatch = _anyFaceMatches(
        db,
        t.scryfallId,
        _manaCostExpression(db.scryfallCardFaces.manaCost, f.op, f.value),
      );
      return (t.hasCardFaces & faceMatch) | (t.hasCardFaces.not() & cardMatch);

    case 'cmc':
    case 'mv':
    case 'manavalue':
      final parity = f.value.toLowerCase();
      if (parity == 'even' || parity == 'odd') {
        return t.cmc
            .cast<int>()
            .bitwiseAnd(const Constant(1))
            .equals(parity == 'odd' ? 1 : 0);
      }
      return _numericExpression(t.cmc, f.op, f.value);

    case 'produces':
      return _producesExpression(t, f.op, f.value);

    // Power, Toughness, and Loyalty
    case 'pow':
    case 'power':
      if (f.value == 'tou' || f.value == 'toughness') {
        return _withFaceFallback(
          t,
          db,
          _powerToughnessCompareExpression(t.power, f.op, t.toughness),
          _powerToughnessCompareExpression(
            db.scryfallCardFaces.power,
            f.op,
            db.scryfallCardFaces.toughness,
          ),
        );
      }
      return _withFaceFallback(
        t,
        db,
        _numericStringExpression(t.power, f.op, f.value),
        _numericStringExpression(db.scryfallCardFaces.power, f.op, f.value),
      );

    case 'tou':
    case 'toughness':
      if (f.value == 'pow' || f.value == 'power') {
        return _withFaceFallback(
          t,
          db,
          _powerToughnessCompareExpression(t.toughness, f.op, t.power),
          _powerToughnessCompareExpression(
            db.scryfallCardFaces.toughness,
            f.op,
            db.scryfallCardFaces.power,
          ),
        );
      }
      return _withFaceFallback(
        t,
        db,
        _numericStringExpression(t.toughness, f.op, f.value),
        _numericStringExpression(db.scryfallCardFaces.toughness, f.op, f.value),
      );

    case 'pt':
    case 'powtou':
      final faces = db.scryfallCardFaces;
      return _withFaceFallback(
        t,
        db,
        _numericExpression(
          _statValue(t.power) + _statValue(t.toughness),
          f.op,
          f.value,
        ),
        _numericExpression(
          _statValue(faces.power) + _statValue(faces.toughness),
          f.op,
          f.value,
        ),
      );

    case 'loy':
    case 'loyalty':
      return _withFaceFallback(
        t,
        db,
        _numericStringExpression(t.loyalty, f.op, f.value),
        _numericStringExpression(db.scryfallCardFaces.loyalty, f.op, f.value),
      );

    // Rarity
    case 'r':
    case 'rarity':
      return _rarityCompareExpression(t.rarity, f.op, f.value);

    // Sets and Blocks
    case 's':
    case 'e':
    case 'set':
    case 'edition':
      return t.setCode.equals(f.value.toLowerCase());

    case 'cn':
    case 'number':
      if (f.op == FilterOp.contains || f.op == FilterOp.eq) {
        return t.collectorNumber.equals(f.value.toLowerCase());
      }
      return _numericStringExpression(t.collectorNumber, f.op, f.value);

    case 'b':
    case 'block':
      return _blockAndGroupExpression(t, f.value, allSets, true);

    case 'g':
    case 'group':
      return _blockAndGroupExpression(t, f.value, allSets, false);

    case 'st':
    case 'set_type':
      return t.setType.equals(f.value.toLowerCase());

    // Format Legality
    case 'f':
    case 'format':
    case 'legality':
    case 'legal':
      return _legalityColumn(t, f.value).equals('legal');

    case 'banned':
      return _legalityColumn(t, f.value).equals('banned');

    case 'restricted':
      return _legalityColumn(t, f.value).equals('restricted');

    // USD/EUR/TIX Price
    case 'usd':
      return _priceExpression(
        [t.pricesUsd, t.pricesUsdFoil, t.pricesUsdEtched],
        f.op,
        f.value,
      );

    case 'eur':
      return _priceExpression([t.pricesEur, t.pricesEurFoil], f.op, f.value);

    case 'tix':
      return _numericStringExpression(t.pricesTix, f.op, f.value);

    // Artist, Flavor Text and Watermark
    case 'a':
    case 'artist':
      return t.artist.like('%${f.value}%');

    case 'ft':
    case 'flavor':
      if (f.isRegex) return _regexExpression(t.flavorText, f.value);
      return t.flavorText.like('%${f.value}%');

    case 'wm':
    case 'watermark':
      return _cardOrAnyFace(
        db,
        t.scryfallId,
        t.watermark.like('%${f.value}%'),
        db.scryfallCardFaces.watermark.like('%${f.value}%'),
      );

    // Border, Frame, Foil & Resolution
    case 'border':
      return t.borderColor.equals(f.value.toLowerCase());

    case 'frame':
      return t.frame.equals(f.value.toLowerCase()) |
          t.frameEffectsJson.like('%"${f.value.toLowerCase()}"%');

    case 'stamp':
      return t.securityStamp.equals(f.value.toLowerCase());

    // Year
    case 'year':
      final year = (f.value == 'now' || f.value == 'today')
          ? DateTime.now().year.toString()
          : f.value;
      return _numericExpression(
        t.releasedAt.substr(1, 4).cast<double>(),
        f.op,
        year,
      );

    case 'date':
      return _dateCompareExpression(
        t.releasedAt,
        f.op,
        _parseDate(f.value, allSets),
      );

    // Tagger Tags
    case 'art':
    case 'atag':
    case 'arttag':
      return _tagExpression(
        t,
        f.value,
        false,
        oracleTagIds,
        illustrationTagIds,
        db,
      );

    case 'function':
    case 'tag':
    case 'otag':
    case 'oracletag':
      return _tagExpression(
        t,
        f.value,
        true,
        oracleTagIds,
        illustrationTagIds,
        db,
      );

    // Handled by includesExtras
    case 'include':
      if (f.value.toLowerCase() == 'extras') return const Constant(true);
      throw ScryfallQueryException(ScryfallQueryError.unknownFilter, 'include');

    // Languages
    case 'lang':
    case 'language':
      if (f.value.toLowerCase() == 'any') return const Constant(true);
      final language = switch (f.value.toLowerCase()) {
        'english' || 'eng' => 'en',
        'german' || 'deutsch' || 'ger' => 'de',
        final code => code,
      };
      return t.lang.equals(language);

    // Is and Not
    case 'is':
      return _isExpression(t, f.value, oracleTagIds, db);
    case 'not':
      return _sqlNot(_isExpression(t, f.value, oracleTagIds, db));

    default:
      throw ScryfallQueryException(ScryfallQueryError.unknownFilter, f.key);
  }
}

/// Compiles a parsed query token tree into a Drift database expression.
Expression<bool> compileQueryToken(
  $ScryfallCardsTable t,
  QueryToken token,
  Map<String, List<String>> oracleTagIds,
  Map<String, List<String>> illustrationTagIds,
  List<ScryfallSet> allSets,
  Set<String> knownTypes,
  AppDatabase db,
) {
  if (token is ListToken) {
    if (token.tokens.isEmpty) return const Constant(true);
    final compiled = token.tokens
        .map(
          (tok) => compileQueryToken(
            t,
            tok,
            oracleTagIds,
            illustrationTagIds,
            allSets,
            knownTypes,
            db,
          ),
        )
        .toList();
    final combined = compiled.reduce((a, b) => token.isOR ? (a | b) : (a & b));
    return token.isNegated ? _sqlNot(combined) : combined;
  }
  final f = token as FilterToken;
  final expr = _compileFilter(
    t,
    f,
    oracleTagIds,
    illustrationTagIds,
    allSets,
    knownTypes,
    db,
  );
  return f.isNegated ? _sqlNot(expr) : expr;
}
