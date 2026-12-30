import 'package:drift/drift.dart';
import 'dart:convert';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import 'scryfall_query.dart';

// The database.g.dart file is generated with the build_runner: dart run build_runner build or dart run build_runner watch
part 'database.g.dart';

class StringListConverter extends TypeConverter<List<String>, String> {
  const StringListConverter();

  @override
  List<String> fromSql(String fromDb) {
    return List<String>.from(json.decode(fromDb));
  }

  @override
  String toSql(List<String> value) {
    return json.encode(value);
  }
}

// ==============================================================================
// Scryfall Database Tables
// ==============================================================================

/// Stores the card data imported from Scryfall.
///
/// The index contains every column that the search needs. SQLite then only
/// reads the small index instead of the whole table, which is about five times
/// faster. A search filter or result that uses another column still works, but
/// is slow until the column is added here.
@TableIndex(
  name: 'scryfall_cards_search',
  columns: {
    #lang,
    #releasedAt,
    #scryfallId,
    #oracleId,
    #layout,
    #name,
    #printedName,
    #flavorName,
    #setCode,
    #setType,
    #collectorNumber,
    #rarity,
    #rarityValue,
    #manaCost,
    #typeLine,
    #printedTypeLine,
    #oracleText,
    #printedText,
    #flavorText,
    #colorMask,
    #colorIdentityMask,
    #producedManaJson,
    #producedManaMask,
    #power,
    #toughness,
    #loyalty,
    #cmc,
    #keywordsJson,
    #hasCardFaces,
    #borderColor,
    #frame,
    #frameEffectsJson,
    #securityStamp,
    #highresImage,
    #imageNormal,
    #artist,
    #illustrationId,
    #watermark,
    #fullArt,
    #booster,
    #promo,
    #reprint,
    #reserved,
    #gameChanger,
    #nonfoil,
    #foil,
    #etched,
    #glossy,
    #legalStandard,
    #legalFuture,
    #legalHistoric,
    #legalTimeless,
    #legalGladiator,
    #legalPioneer,
    #legalModern,
    #legalLegacy,
    #legalPauper,
    #legalVintage,
    #legalPenny,
    #legalCommander,
    #legalOathbreaker,
    #legalStandardBrawl,
    #legalBrawl,
    #legalAlchemy,
    #legalPauperCommander,
    #legalDuel,
    #legalOldSchool,
    #legalPremodern,
    #legalPredh,
    #pricesUsd,
    #pricesUsdFoil,
    #pricesUsdEtched,
    #pricesEur,
    #pricesEurFoil,
    #pricesTix,
  },
)
class ScryfallCards extends Table {
  TextColumn get scryfallId => text()();
  TextColumn get oracleId => text().nullable()();
  TextColumn get tcgplayerId => text().nullable()();
  TextColumn get cardmarketId => text().nullable()();
  TextColumn get multiverseIdsJson => text().nullable()();

  TextColumn get layout => text()();

  TextColumn get name => text()();
  TextColumn get printedName => text().nullable()();
  TextColumn get flavorName => text().nullable()();

  TextColumn get setId => text()();
  TextColumn get setCode => text()();
  TextColumn get setName => text()();
  TextColumn get setType => text()();
  TextColumn get setUri => text()();
  TextColumn get setSearchUri => text()();
  TextColumn get scryfallSetUri => text()();

  TextColumn get collectorNumber => text()();
  TextColumn get lang => text()();
  TextColumn get rarity => text()();
  IntColumn get rarityValue => integer().withDefault(const Constant(0))();
  TextColumn get releasedAt => text()();
  IntColumn get releasedAtYear => integer().withDefault(const Constant(0))();

  TextColumn get scryfallUri => text()();
  TextColumn get uri => text()();
  TextColumn get rulingsUri => text()();
  TextColumn get printsSearchUri => text()();

  TextColumn get manaCost => text().nullable()();
  TextColumn get typeLine => text()();
  TextColumn get printedTypeLine => text().nullable()();
  TextColumn get oracleText => text().nullable()();
  TextColumn get printedText => text().nullable()();
  TextColumn get flavorText => text().nullable()();

  TextColumn get colorsJson => text().nullable()();
  IntColumn get colorMask => integer().withDefault(const Constant(0))();
  TextColumn get colorIdentityJson => text().nullable()();
  IntColumn get colorIdentityMask => integer().withDefault(const Constant(0))();
  TextColumn get producedManaJson => text().nullable()();
  IntColumn get producedManaMask => integer().withDefault(const Constant(0))();

  TextColumn get power => text().nullable()();
  TextColumn get toughness => text().nullable()();
  TextColumn get loyalty => text().nullable()();
  TextColumn get defense => text().nullable()();
  RealColumn get cmc => real()();

  TextColumn get keywordsJson => text().nullable()();
  BoolColumn get hasCardFaces => boolean().withDefault(const Constant(false))();
  BoolColumn get hasColorIndicator =>
      boolean().withDefault(const Constant(false))();
  TextColumn get borderColor => text().nullable()();
  TextColumn get frame => text().nullable()();
  TextColumn get frameEffectsJson => text().nullable()();
  TextColumn get securityStamp => text().nullable()();

  BoolColumn get highresImage => boolean().withDefault(const Constant(false))();
  TextColumn get imageStatus => text().nullable()();
  TextColumn get imageUpdatedAt => text().nullable()();
  TextColumn get imageSmall => text().nullable()();
  TextColumn get imageNormal => text().nullable()();
  TextColumn get imageLarge => text().nullable()();
  TextColumn get imagePng => text().nullable()();
  TextColumn get imageArtCrop => text().nullable()();
  TextColumn get imageBorderCrop => text().nullable()();
  TextColumn get artist => text().nullable()();
  TextColumn get artistIdsJson => text().nullable()();
  TextColumn get illustrationId => text().nullable()();
  TextColumn get watermark => text().nullable()();

  BoolColumn get fullArt => boolean().withDefault(const Constant(false))();
  BoolColumn get textless => boolean().withDefault(const Constant(false))();
  BoolColumn get booster => boolean().withDefault(const Constant(false))();
  BoolColumn get storySpotlight =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get promo => boolean().withDefault(const Constant(false))();
  BoolColumn get reprint => boolean().withDefault(const Constant(false))();
  BoolColumn get variation => boolean().withDefault(const Constant(false))();
  BoolColumn get reserved => boolean().withDefault(const Constant(false))();
  BoolColumn get gameChanger => boolean().withDefault(const Constant(false))();
  BoolColumn get oversized => boolean().withDefault(const Constant(false))();
  BoolColumn get nonfoil => boolean().withDefault(const Constant(false))();
  BoolColumn get foil => boolean().withDefault(const Constant(false))();
  BoolColumn get etched => boolean().withDefault(const Constant(false))();
  BoolColumn get glossy => boolean().withDefault(const Constant(false))();
  BoolColumn get paper => boolean().withDefault(const Constant(false))();

  TextColumn get legalStandard => text().nullable()();
  TextColumn get legalFuture => text().nullable()();
  TextColumn get legalHistoric => text().nullable()();
  TextColumn get legalTimeless => text().nullable()();
  TextColumn get legalGladiator => text().nullable()();
  TextColumn get legalPioneer => text().nullable()();
  TextColumn get legalModern => text().nullable()();
  TextColumn get legalLegacy => text().nullable()();
  TextColumn get legalPauper => text().nullable()();
  TextColumn get legalVintage => text().nullable()();
  TextColumn get legalPenny => text().nullable()();
  TextColumn get legalCommander => text().nullable()();
  TextColumn get legalOathbreaker => text().nullable()();
  TextColumn get legalStandardBrawl => text().nullable()();
  TextColumn get legalBrawl => text().nullable()();
  TextColumn get legalCompetitiveBrawl => text().nullable()();
  TextColumn get legalAlchemy => text().nullable()();
  TextColumn get legalPauperCommander => text().nullable()();
  TextColumn get legalDuel => text().nullable()();
  TextColumn get legalOldSchool => text().nullable()();
  TextColumn get legalPremodern => text().nullable()();
  TextColumn get legalPredh => text().nullable()();
  TextColumn get legalTlr => text().nullable()();

  TextColumn get pricesUsd => text().nullable()();
  TextColumn get pricesUsdFoil => text().nullable()();
  TextColumn get pricesUsdEtched => text().nullable()();
  TextColumn get pricesEur => text().nullable()();
  TextColumn get pricesEurFoil => text().nullable()();
  TextColumn get pricesTix => text().nullable()();

  TextColumn get relatedGathererUri => text().nullable()();
  TextColumn get relatedTcgplayerInfiniteArticlesUri => text().nullable()();
  TextColumn get relatedTcgplayerInfiniteDecksUri => text().nullable()();
  TextColumn get relatedEdhrecUri => text().nullable()();

  TextColumn get purchaseTcgplayerUri => text().nullable()();
  TextColumn get purchaseCardmarketUri => text().nullable()();
  TextColumn get purchaseCardhoarderUri => text().nullable()();

  TextColumn get cardBackId => text().nullable()();
  TextColumn get allPartsJson => text().nullable()();

  @override
  Set<Column> get primaryKey => {scryfallId};
}

/// Stores the individual faces of multi-faced Scryfall cards.
class ScryfallCardFaces extends Table {
  // Links each face to its parent card.
  TextColumn get cardId => text().references(ScryfallCards, #scryfallId)();
  IntColumn get faceIndex => integer()();

  TextColumn get name => text()();
  TextColumn get printedName => text().nullable()();
  TextColumn get flavorName => text().nullable()();

  TextColumn get manaCost => text().nullable()();
  TextColumn get typeLine => text().nullable()();
  TextColumn get printedTypeLine => text().nullable()();
  TextColumn get oracleText => text().nullable()();
  TextColumn get printedText => text().nullable()();
  TextColumn get flavorText => text().nullable()();

  TextColumn get colorsJson => text().nullable()();
  IntColumn get colorMask => integer().withDefault(const Constant(0))();
  TextColumn get colorIndicatorJson => text().nullable()();
  IntColumn get colorIndicatorMask =>
      integer().withDefault(const Constant(0))();

  TextColumn get power => text().nullable()();
  TextColumn get toughness => text().nullable()();
  TextColumn get loyalty => text().nullable()();
  TextColumn get defense => text().nullable()();
  RealColumn get cmc => real()();

  TextColumn get artist => text().nullable()();
  TextColumn get artistId => text().nullable()();
  TextColumn get illustrationId => text().nullable()();
  BoolColumn get highresImage => boolean().withDefault(const Constant(false))();
  TextColumn get imageStatus => text().nullable()();
  TextColumn get imageSmall => text().nullable()();
  TextColumn get imageNormal => text().nullable()();
  TextColumn get imageLarge => text().nullable()();
  TextColumn get imagePng => text().nullable()();
  TextColumn get imageArtCrop => text().nullable()();
  TextColumn get imageBorderCrop => text().nullable()();
  TextColumn get watermark => text().nullable()();

  @override
  Set<Column> get primaryKey => {cardId, faceIndex};
}

class ScryfallTags extends Table {
  TextColumn get scryfallId => text()();
  TextColumn get label => text()();
  TextColumn get slug => text()();
  TextColumn get description => text()();
  TextColumn get type => text()();

  TextColumn get parentIdsJson => text().map(const StringListConverter())();
  TextColumn get childIdsJson => text().map(const StringListConverter())();
  TextColumn get aliasesJson => text().map(const StringListConverter())();
  TextColumn get taggedJson => text().map(const StringListConverter())();

  @override
  Set<Column> get primaryKey => {scryfallId};
}

/// Stores the set data imported from Scryfall.
class ScryfallSets extends Table {
  TextColumn get scryfallId => text()();
  TextColumn get code => text()();
  TextColumn get name => text()();
  TextColumn get releasedAt => text()();
  TextColumn get setType => text()();
  IntColumn get cardCount => integer()();
  TextColumn get parentSetCode => text().nullable()();
  BoolColumn get nonfoilOnly => boolean()();
  BoolColumn get foilOnly => boolean()();
  TextColumn get blockCode => text().nullable()();
  TextColumn get blockName => text().nullable()();
  TextColumn get iconSvgUri => text()();

  @override
  Set<Column> get primaryKey => {scryfallId};
}

// ==============================================================================
// Collection Tables
// ==============================================================================

// Comming soon...

// =============================================================================
// Deck Tables
// =============================================================================

// Comming soon...

// ==============================================================================
// AppDatabase and Queries
// ==============================================================================

@DriftDatabase(
  tables: [ScryfallCards, ScryfallCardFaces, ScryfallTags, ScryfallSets],
)
/// Provides access to the application's local Drift database.
class AppDatabase extends _$AppDatabase {
  AppDatabase._internal([QueryExecutor? executor])
    : super(executor ?? _openConnection());

  /// Creates a separate database on [executor], e.g. an in-memory one in tests.
  AppDatabase.forTesting(super.executor);

  static AppDatabase? _instance;

  factory AppDatabase() {
    return _instance ??= AppDatabase._internal();
  }

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      // Scryfall data doesn't need to be migrated. Will be deleted and redownloaded.
      await m.deleteTable('scryfall_card_faces');
      await m.deleteTable('scryfall_cards');
      await m.deleteTable('scryfall_tags');
      await m.deleteTable('scryfall_sets');
      await m.createTable(scryfallCardFaces);
      await m.createTable(scryfallCards);
      await m.createTable(scryfallTags);
      await m.createTable(scryfallSets);
      // Other tables probably need migration. Add here :)
      // Collection, decks etc
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA journal_mode = WAL;');
      await customStatement('PRAGMA synchronous = NORMAL;');
      await customStatement('PRAGMA temp_store = MEMORY;');
      await customStatement('PRAGMA cache_size = -50000;'); // 50 MB
      await customStatement('PRAGMA mmap_size = 268435456;'); // 256 MB
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'app_database',
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationDocumentsDirectory,
      ),
    );
  }

  // =============================================================================
  // Custom queries
  // =============================================================================

  /// Drops the index for the card search before many cards are inserted.
  Future<void> dropSearchIndex() =>
      customStatement('DROP INDEX IF EXISTS scryfall_cards_search');

  /// Creates the index for the card search, see [ScryfallCards].
  Future<void> createSearchIndex() =>
      createMigrator().createIndex(scryfallCardsSearch);

  /// Get a single card by its Scryfall ID.
  Future<ScryfallCard?> getCardById(String scryfallId) async {
    return (select(
      scryfallCards,
    )..where((tbl) => tbl.scryfallId.equals(scryfallId))).getSingleOrNull();
  }

  /// Get all printed variants that share an Oracle ID.
  Future<List<ScryfallCard>> getCardVariantsByOracleId(String oracleId) async {
    return (select(scryfallCards)
          ..where((tbl) => tbl.oracleId.equals(oracleId))
          ..orderBy([
            (tbl) => OrderingTerm(expression: tbl.releasedAt),
            (tbl) => OrderingTerm(expression: tbl.setName),
          ]))
        .get();
  }

  /// Get all card faces associated with a specific card ID, ordered by face index.
  Future<List<ScryfallCardFace>> getCardFacesByCardId(String cardId) async {
    return (select(scryfallCardFaces)
          ..where((tbl) => tbl.cardId.equals(cardId))
          ..orderBy([(t) => OrderingTerm(expression: t.faceIndex)]))
        .get();
  }

  /// Get cards based on Scryfall syntax, search scope, and ordering preferences.
  ///
  /// Runs in a separate isolate, since processing large results would block
  /// the UI.
  Future<List<CardSearchResult>> getCardsByScryfallSyntax(
    String syntax,
    String searchScope,
    String orderBy,
    String orderDir,
  ) => _searchInBackground(this, syntax, searchScope, orderBy, orderDir);

  /// Static, so the closure sent to the isolate can't capture the database.
  static Future<List<CardSearchResult>> _searchInBackground(
    AppDatabase database,
    String syntax,
    String searchScope,
    String orderBy,
    String orderDir,
  ) {
    return database.computeWithDatabase(
      connect: AppDatabase._internal,
      computation: (db) =>
          db._searchCards(syntax, searchScope, orderBy, orderDir),
    );
  }

  Future<List<CardSearchResult>> _searchCards(
    String syntax,
    String searchScope,
    String orderBy,
    String orderDir,
  ) async {
    final tokens = tokenizeScryfallSyntax(syntax);
    final hasLangFilter = containsLangFilter(tokens);
    final hideExtras = !includesExtras(tokens);

    final oracleTagSlugs = collectOracleTagLookups(tokens);
    final illustrationTagSlugs = collectIllustrationTagLookups(tokens);
    final oracleTagIds = await _resolveTagLookups(oracleTagSlugs, 'oracle');
    final illustrationTagIds = await _resolveTagLookups(
      illustrationTagSlugs,
      'illustration',
    );

    final knownTypes = await _resolveKnownTypes(collectTypeLookups(tokens));
    final allSets = await select(scryfallSets).get();

    final t = scryfallCards;
    Expression<bool> buildFilter() {
      // The cheap default filters come first, so that SQLite can skip most
      // rows before it evaluates the query.
      Expression<bool> expr = const Constant(true);
      if (!hasLangFilter) {
        expr = expr & t.lang.equals('en');
      }
      if (hideExtras) {
        expr = expr & isExtraCard(t).not();
      }
      if (tokens.isNotEmpty) {
        final query = cheapFiltersFirst(tokens)
            .map(
              (tok) => compileQueryToken(
                t,
                tok,
                oracleTagIds,
                illustrationTagIds,
                allSets,
                knownTypes,
                this,
              ),
            )
            .reduce((a, b) => a & b);
        expr = expr & query;
      }
      return expr;
    }

    final query = selectOnly(t)
      ..addColumns([
        t.scryfallId,
        t.oracleId,
        t.name,
        t.releasedAt,
        t.setCode,
        t.rarityValue,
        t.colorMask,
        t.cmc,
        t.power,
        t.toughness,
        t.imageNormal,
        t.hasCardFaces,
      ])
      ..where(buildFilter())
      ..orderBy([
        OrderingTerm(expression: t.releasedAt, mode: OrderingMode.desc),
      ]);

    final cards = await query
        .map(
          (row) => CardSearchResult(
            scryfallId: row.read(t.scryfallId)!,
            oracleId: row.read(t.oracleId),
            name: row.read(t.name)!,
            releasedAt: row.read(t.releasedAt)!,
            setCode: row.read(t.setCode)!,
            rarityValue: row.read(t.rarityValue)!,
            colorMask: row.read(t.colorMask)!,
            cmc: row.read(t.cmc)!,
            power: row.read(t.power),
            toughness: row.read(t.toughness),
            imageNormal: row.read(t.imageNormal),
            hasCardFaces: row.read(t.hasCardFaces)!,
          ),
        )
        .get();
    scopeCards(cards, searchScope);
    sortCards(cards, orderBy, orderDir, allSets);
    return cards;
  }

  /// Get those of the [types] that exist as whole words in a type line. The
  /// others are incomplete (e.g. `t:gob`) and match the start of a word.
  Future<Set<String>> _resolveKnownTypes(Set<String> types) async {
    final result = <String>{};
    for (final type in types) {
      final query = selectOnly(scryfallCards)
        ..addColumns([scryfallCards.scryfallId])
        ..where(typeLineMatches(scryfallCards.typeLine, type, wholeWord: true))
        ..limit(1);
      if (await query.getSingleOrNull() != null) result.add(type);
    }
    return result;
  }

  /// Resolve tag lookups for a set of [slugs] and a specific [tagType], returning a map of slugs to their associated tag IDs.
  Future<Map<String, List<String>>> _resolveTagLookups(
    Set<String> slugs,
    String tagType,
  ) async {
    if (slugs.isEmpty) return {};

    final allTags = await (select(
      scryfallTags,
    )..where((t) => t.type.equals(tagType))).get();
    final byId = {for (final tag in allTags) tag.scryfallId: tag};

    final result = <String, List<String>>{};
    for (final slug in slugs) {
      final roots = allTags.where(
        (t) => t.slug == slug || t.aliasesJson.contains(slug),
      );
      if (roots.isEmpty) continue;

      final ids = <String>{};
      final visited = <String>{};
      final queue = [for (final r in roots) r.scryfallId];

      while (queue.isNotEmpty) {
        final currentId = queue.removeLast();
        if (!visited.add(currentId)) continue;
        final row = byId[currentId];
        if (row == null) continue;
        ids.addAll(row.taggedJson);
        queue.addAll(row.childIdsJson);
      }

      if (ids.isNotEmpty) result[slug] = ids.toList();
    }
    return result;
  }
}
