import 'package:drift/drift.dart';
import 'dart:convert';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../collection/collection_enums.dart';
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

/// Values of [ScryfallCards.printRank]. If a search shows every card only once,
/// it shows the matching print with the lowest rank.
abstract final class PrintRank {
  /// The print that Scryfall shows by default.
  static const standard = 0;
  static const normal = 1;

  /// Promos, borderless or showcase cards, special products etc.
  static const special = 2;
}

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
    #printRank,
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

  /// How suitable this print is to represent the card, see [PrintRank].
  IntColumn get printRank =>
      integer().withDefault(const Constant(PrintRank.normal))();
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
//
// IDs are UUIDs generated on the client. Rows are never deleted directly:
// they are marked with isDeleted and synced, and only purged afterwards.
// A null folderId / parentId means the item lives in the (implicit) root.

/// A box, a deck or a board inside a deck.
@TableIndex(name: 'folders_parent', columns: {#parentId})
class Folders extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withDefault(const Constant(''))();
  TextColumn get parentId => text().nullable()();
  IntColumn get folderType => integer().map(FolderType.converter)();
  BoolColumn get isPrivate => boolean().withDefault(const Constant(false))();
  TextColumn get color => text().nullable()();

  /// Deck only.
  TextColumn get format => text().nullable()();

  /// Deck only.
  IntColumn get bracket => integer().nullable()();
  TextColumn get description => text().nullable()();

  /// Unix time in milliseconds.
  IntColumn get addedAt => integer()();

  // Sync
  /// Server version of this row, null if it was never synced.
  IntColumn get versionAt => integer().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// 0 = synced. Every local change increments it.
  IntColumn get dirtyRevision => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// One physical card (or a placeholder inside a deck, if [isOwned] is false).
@TableIndex(name: 'collection_entries_folder', columns: {#folderId})
@TableIndex(name: 'collection_entries_scryfall', columns: {#scryfallId})
class CollectionEntries extends Table {
  TextColumn get id => text()();

  /// No foreign key: the Scryfall tables are wiped and re-downloaded.
  TextColumn get scryfallId => text()();
  TextColumn get folderId => text().nullable()();
  BoolColumn get isProxy => boolean().withDefault(const Constant(false))();
  BoolColumn get isAltered => boolean().withDefault(const Constant(false))();
  BoolColumn get isSigned => boolean().withDefault(const Constant(false))();
  BoolColumn get isOwned => boolean().withDefault(const Constant(true))();
  IntColumn get quality => integer().map(CardQuality.converter)();
  IntColumn get finish => integer().map(CardFinish.converter)();

  /// Unix time in milliseconds. Stays the same when the card is moved.
  IntColumn get addedAt => integer()();

  // Sync
  IntColumn get versionAt => integer().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  IntColumn get dirtyRevision => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

// =============================================================================
// Deck Tables
// =============================================================================

// Decks are folders (FolderType.deck) with board folders inside, see Folders.

// ==============================================================================
// AppDatabase and Queries
// ==============================================================================

@DriftDatabase(
  tables: [
    ScryfallCards,
    ScryfallCardFaces,
    ScryfallTags,
    ScryfallSets,
    Folders,
    CollectionEntries,
  ],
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

  /// Version history:
  /// 1: Scryfall tables
  /// 2: Collection tables (Folders, CollectionEntries)
  @override
  int get schemaVersion => 3;

  /// The last schema version that changed the Scryfall tables. Upgrades from
  /// an older version drop and recreate them (the data gets re-downloaded).
  /// Bump this to the new [schemaVersion] whenever a Scryfall table changes.
  static const _lastScryfallSchemaChange = 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      // Scryfall data doesn't need to be migrated. Will be deleted and redownloaded.
      if (from < _lastScryfallSchemaChange) {
        await m.deleteTable('scryfall_card_faces');
        await m.deleteTable('scryfall_cards');
        await m.deleteTable('scryfall_tags');
        await m.deleteTable('scryfall_sets');
        await m.createTable(scryfallCardFaces);
        await m.createTable(scryfallCards);
        await m.createTable(scryfallTags);
        await m.createTable(scryfallSets);
      }

      // User data: never drop these tables, always migrate step by step.
      if (from < 2) {
        await m.createTable(folders);
        await m.createTable(collectionEntries);
        await m.createIndex(foldersParent);
        await m.createIndex(collectionEntriesFolder);
        await m.createIndex(collectionEntriesScryfall);
      }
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

  /// Whether card data was imported. It's missing after the first start and
  /// after an update that changed the Scryfall tables.
  Future<bool> hasCards() async {
    final query = selectOnly(scryfallCards)
      ..addColumns([scryfallCards.scryfallId])
      ..limit(1);
    return await query.getSingleOrNull() != null;
  }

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

  /// Get several cards by their Scryfall IDs, keyed by ID. Unknown IDs are
  /// missing from the result.
  Future<Map<String, ScryfallCard>> getCardsByIds(List<String> ids) async {
    if (ids.isEmpty) return {};
    final rows = await (select(
      scryfallCards,
    )..where((tbl) => tbl.scryfallId.isIn(ids))).get();
    return {for (final row in rows) row.scryfallId: row};
  }

  /// The image of the first face for each of the given cards (for cards
  /// without a top-level image, like double-faced cards), keyed by card ID.
  Future<Map<String, String>> getFrontFaceImages(List<String> cardIds) async {
    if (cardIds.isEmpty) return {};
    final rows =
        await (select(scryfallCardFaces)
              ..where(
                (tbl) => tbl.cardId.isIn(cardIds) & tbl.imageNormal.isNotNull(),
              )
              ..orderBy([(t) => OrderingTerm(expression: t.faceIndex)]))
            .get();
    final result = <String, String>{};
    for (final face in rows) {
      result.putIfAbsent(face.cardId, () => face.imageNormal!);
    }
    return result;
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
        // The first print of a card is the one that represents it.
        OrderingTerm(expression: t.printRank),
        OrderingTerm(expression: t.releasedAt, mode: OrderingMode.desc),
        // English before German
        OrderingTerm(expression: t.lang, mode: OrderingMode.desc),
        OrderingTerm(expression: t.collectorNumber.cast<int>()),
        OrderingTerm(expression: t.collectorNumber),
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

  /// All printings whose name (case-insensitive) is one of [names]. Also
  /// matches the printed (e.g. German) name and the front face of
  /// double-faced cards ("Delver of Secrets" finds "Delver of Secrets // ...").
  Future<List<ScryfallCard>> findCardsByNames(Iterable<String> names) async {
    final lowerNames = names.map((name) => name.toLowerCase()).toSet().toList();
    final result = <ScryfallCard>[];
    // Stay well below SQLite's limit for variables per statement.
    const chunkSize = 500;
    for (var start = 0; start < lowerNames.length; start += chunkSize) {
      final chunk = lowerNames.sublist(
        start,
        (start + chunkSize).clamp(0, lowerNames.length),
      );
      final placeholders = List.filled(chunk.length, '?').join(', ');
      final rows = await customSelect(
        'SELECT * FROM scryfall_cards '
        'WHERE lower(name) IN ($placeholders) '
        'OR lower(printed_name) IN ($placeholders) '
        "OR (instr(name, ' // ') > 0 AND "
        "lower(substr(name, 1, instr(name, ' // ') - 1)) IN ($placeholders))",
        variables: [
          for (var i = 0; i < 3; i++)
            for (final name in chunk) Variable<String>(name),
        ],
        readsFrom: {scryfallCards},
      ).get();
      result.addAll(rows.map((row) => scryfallCards.map(row.data)));
    }
    return result;
  }

  /// All printings with one of the given (set code, collector number) pairs,
  /// in any language.
  Future<List<ScryfallCard>> findCardsBySetAndNumber(
    Iterable<(String, String)> printings,
  ) async {
    final pairs = printings.toSet().toList();
    final result = <ScryfallCard>[];
    const chunkSize = 300;
    for (var start = 0; start < pairs.length; start += chunkSize) {
      final chunk = pairs.sublist(
        start,
        (start + chunkSize).clamp(0, pairs.length),
      );
      final query = select(scryfallCards)
        ..where(
          (t) => chunk
              .map(
                (pair) =>
                    t.setCode.equals(pair.$1.toLowerCase()) &
                    t.collectorNumber.equals(pair.$2),
              )
              .reduce((a, b) => a | b),
        );
      result.addAll(await query.get());
    }
    return result;
  }

  /// Of the cards [ids], returns the ones matching the Scryfall [syntax].
  ///
  /// Unlike [getCardsByScryfallSyntax], no default filters (language, tokens,
  /// promos, ...) apply: everything the user owns can be found. Throws a
  /// [FormatException] for invalid syntax.
  Future<Set<String>> filterCardIdsByScryfallSyntax(
    String syntax,
    Iterable<String> ids,
  ) async {
    return filterCardIdsByTokens(tokenizeScryfallSyntax(syntax), ids);
  }

  /// Like [filterCardIdsByScryfallSyntax], for already parsed [tokens]
  /// (all of them must match).
  Future<Set<String>> filterCardIdsByTokens(
    List<QueryToken> tokens,
    Iterable<String> ids,
  ) async {
    final idList = ids.toList();
    if (idList.isEmpty) return {};
    if (tokens.isEmpty) return idList.toSet();

    final oracleTagIds = await _resolveTagLookups(
      collectOracleTagLookups(tokens),
      'oracle',
    );
    final illustrationTagIds = await _resolveTagLookups(
      collectIllustrationTagLookups(tokens),
      'illustration',
    );
    final knownTypes = await _resolveKnownTypes(collectTypeLookups(tokens));
    final allSets = await select(scryfallSets).get();

    final matches = tokens
        .map(
          (token) => compileQueryToken(
            scryfallCards,
            token,
            oracleTagIds,
            illustrationTagIds,
            allSets,
            knownTypes,
            this,
          ),
        )
        .reduce((a, b) => a & b);
    final query = selectOnly(scryfallCards)
      ..addColumns([scryfallCards.scryfallId])
      ..where(scryfallCards.scryfallId.isIn(idList) & matches);
    final rows = await query.get();
    return {for (final row in rows) row.read(scryfallCards.scryfallId)!};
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
