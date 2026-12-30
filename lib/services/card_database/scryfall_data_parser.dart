import 'dart:convert';
import 'dart:isolate';

import 'package:drift/drift.dart';

import 'package:http/http.dart' as http;
import 'dart:io';
import 'dart:async';

import 'database.dart';
import 'scryfall_download.dart';

/// Stores the current progress of the Scryfall data parsing process.
class ParserProgress {
  final int? current;
  final int? total;
  final String? currentType;
  final int? cardsParsed;
  final bool isRunning;

  ParserProgress({
    this.current,
    this.total,
    this.currentType,
    this.cardsParsed,
    required this.isRunning,
  });
}

/// Contains the parsed cards and faces of a single data chunk.
class ParseChunkResult {
  final List<ScryfallCardsCompanion> cards;
  final List<ScryfallCardFacesCompanion> faces;
  final int parsedCount;
  ParseChunkResult(this.cards, this.faces, this.parsedCount);
}

/// Parses Scryfall bulk data and stores the extracted data in the local database.
///
/// Large card datasets are processed in chunks and parsed in separate isolates to avoid blocking the main Flutter isolate.
class ScryfallDataParser {
  ScryfallDataParser({
    AppDatabase? database,
    ScryfallDownloadService? downloadService,
  }) : _database = database ?? AppDatabase(),
       _downloadService = downloadService ?? ScryfallDownloadService();

  final AppDatabase _database;
  final ScryfallDownloadService _downloadService;

  static const Set<String> _cardBulkTypes = {'all_cards', 'oracle_cards'};

  final _progressController = StreamController<ParserProgress>.broadcast();

  /// Stream of progress updates emitted during parsing.
  Stream<ParserProgress> get progressStream => _progressController.stream;

  Future<void> parseAllCardData() async {
    // By default, parse only "all_cards", which contains all card data.
    // For testing only parse german and english cards (add Setting later)
    _progressController.add(
      ParserProgress(current: 0, total: 4, isRunning: true),
    );
    await parseBulkData('all_cards', ['en', 'de']);
    _progressController.add(
      ParserProgress(current: 1, total: 4, isRunning: true),
    );
    await parseTagsBulkData('art_tags');
    _progressController.add(
      ParserProgress(current: 2, total: 4, isRunning: true),
    );
    await parseTagsBulkData('oracle_tags');
    _progressController.add(
      ParserProgress(current: 3, total: 4, isRunning: true),
    );
    await parseSetsData();
    _progressController.add(
      ParserProgress(current: 4, total: 4, isRunning: false),
    );
  }

  // ==============================================================================
  // Parsing for card bulk data
  // ============================================================================

  /// Parse the bulk data of type [bulkDataType] and store it in the database, filtering by [langs] if provided.
  Future<void> parseBulkData(String bulkDataType, List<String> langs) async {
    if (!_cardBulkTypes.contains(bulkDataType)) {
      throw ArgumentError.value(
        bulkDataType,
        'bulkDataType',
        'Only card bulk data types can be parsed into the card database',
      );
    }

    final bulkDataFilePath = await _downloadService.getBulkDataFilePath(
      bulkDataType,
    );
    final bulkDataFile = File(bulkDataFilePath);
    if (!await bulkDataFile.exists()) {
      throw StateError('Bulk data file not found: $bulkDataFilePath');
    }

    final standardPrints = await _loadStandardPrints();

    const chunkSize = 17500;
    var parsedCount = 0;

    _progressController.add(
      ParserProgress(
        cardsParsed: 0,
        currentType: bulkDataType,
        isRunning: true,
      ),
    );

    await _database.transaction(() async {
      // Building the index once at the end is faster than updating it for
      // every card.
      await _database.dropSearchIndex();
      await _database.delete(_database.scryfallCardFaces).go();
      await _database.delete(_database.scryfallCards).go();

      Future<ParseChunkResult>? pendingParse;

      Future<void> awaitAndFlushPending() async {
        if (pendingParse == null) return;
        final result = await pendingParse;
        if (result.cards.isEmpty && result.faces.isEmpty) {
          return;
        }

        await _database.batch((batch) {
          for (final card in result.cards) {
            batch.insert(
              _database.scryfallCards,
              card,
              mode: InsertMode.insert,
            );
          }
          for (final face in result.faces) {
            batch.insert(
              _database.scryfallCardFaces,
              face,
              mode: InsertMode.insert,
            );
          }
        });
        parsedCount += result.parsedCount;
        _progressController.add(
          ParserProgress(
            cardsParsed: parsedCount,
            currentType: bulkDataType,
            isRunning: true,
          ),
        );
      }

      var buffer = <String>[];

      final streamRead = bulkDataFile.openRead();
      var stream = streamRead
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      if (bulkDataFile.path.endsWith('.gz')) {
        stream = streamRead
            .transform(gzip.decoder)
            .transform(utf8.decoder)
            .transform(const LineSplitter());
      }

      await for (final line in stream) {
        final trimmedLine = line.trim();
        if (trimmedLine.isEmpty) {
          continue;
        }
        buffer.add(trimmedLine);

        if (buffer.length >= chunkSize) {
          final chunkToParse = buffer;
          buffer = <String>[];

          final newParseFuture = _runParseChunk(
            chunkToParse,
            langs,
            standardPrints,
          );

          await awaitAndFlushPending();

          pendingParse = newParseFuture;
        }
      }

      if (buffer.isNotEmpty) {
        final chunkToParse = buffer;
        final newParseFuture = _runParseChunk(
          chunkToParse,
          langs,
          standardPrints,
        );
        await awaitAndFlushPending();
        pendingParse = newParseFuture;
      }

      await awaitAndFlushPending();
      await _database.createSearchIndex();
    });

    _progressController.add(
      ParserProgress(
        cardsParsed: parsedCount,
        currentType: bulkDataType,
        isRunning: false,
      ),
    );
  }

  /// Run the parsing of a chunk of [lines] in a separate isolate, filtering by [langs].
  static Future<ParseChunkResult> _runParseChunk(
    List<String> lines,
    List<String> langs,
    Set<String> standardPrints,
  ) {
    return Isolate.run(
      () => parseChunk(lines, langs, standardPrints: standardPrints),
    );
  }

  /// Loads the prints that Scryfall shows by default. The oracle_cards file
  /// contains exactly one print for every card.
  Future<Set<String>> _loadStandardPrints() async {
    final file = File(
      await _downloadService.getBulkDataFilePath('oracle_cards'),
    );
    // Without the file, the cards are only ranked by their appearance.
    if (!await file.exists()) return const {};

    final path = file.path;
    return Isolate.run(() async {
      final bytes = File(path).openRead();
      final lines =
          (path.endsWith('.gz') ? bytes.transform(gzip.decoder) : bytes)
              .transform(utf8.decoder)
              .transform(const LineSplitter());
      return {
        await for (final line in lines)
          if (line.trim().isNotEmpty)
            _printKey((json.decode(line) as Map).cast<String, dynamic>()),
      };
    });
  }

  /// Identifies a print in all languages.
  static String _printKey(Map<String, dynamic> card) =>
      '${card['set']}/${card['collector_number']}';

  /// How suitable a [card] is to represent all of its prints.
  static int _printRank(Map<String, dynamic> card, Set<String> standardPrints) {
    if (standardPrints.contains(_printKey(card))) return PrintRank.standard;

    const specialFrames = {'showcase', 'extendedart', 'inverted', 'etched'};
    const specialSetTypes = {
      'box',
      'funny',
      'masterpiece',
      'memorabilia',
      'promo',
    };
    // The List and Secret Lair
    const specialSets = {'plst', 'mb1', 'fmb1', 'sld', 'slz'};
    final isSpecial =
        card['border_color'] == 'borderless' ||
        _boolValue(card, 'full_art') ||
        _boolValue(card, 'textless') ||
        _boolValue(card, 'promo') ||
        _boolValue(card, 'variation') ||
        _stringListField(card, 'frame_effects').any(specialFrames.contains) ||
        specialSetTypes.contains(card['set_type']) ||
        specialSets.contains(card['set']);
    return isSpecial ? PrintRank.special : PrintRank.normal;
  }

  /// Parse a chunk of [lines] and return the parsed cards and faces, filtering by [langs].
  ///
  /// [standardPrints] are the prints that represent their card in a search.
  static ParseChunkResult parseChunk(
    List<String> lines,
    List<String> langs, {
    Set<String> standardPrints = const {},
  }) {
    final cards = <ScryfallCardsCompanion>[];
    final faces = <ScryfallCardFacesCompanion>[];
    var parsedCount = 0;

    for (final trimmedLine in lines) {
      final decoded = json.decode(trimmedLine);
      if (decoded is! Map) {
        throw FormatException('Expected one JSON object per line');
      }

      final record = decoded.cast<String, dynamic>();
      if (_boolValue(record, 'digital')) {
        continue;
      }
      if (langs.isNotEmpty && !langs.contains(record['lang'])) {
        continue;
      }

      parsedCount++;
      cards.add(_mapCard(record, standardPrints));
      faces.addAll(_mapFaces(record));
    }

    return ParseChunkResult(cards, faces, parsedCount);
  }

  /// Reversible cards (the same card on both sides) only have fields like the
  /// Oracle ID and the type on their faces, so they are taken from the front.
  static Map<String, dynamic> _withFrontFaceFields(Map<String, dynamic> card) {
    if (card['layout'] != 'reversible_card') return card;
    final front = _listField(card, 'card_faces').firstOrNull;
    if (front is! Map) return card;
    return {
      ...card,
      for (final key in const ['oracle_id', 'type_line', 'cmc', 'colors'])
        key: card[key] ?? front[key],
    };
  }

  /// Map a single [card] to a [ScryfallCardsCompanion] for database insertion.
  static ScryfallCardsCompanion _mapCard(
    Map<String, dynamic> record,
    Set<String> standardPrints,
  ) {
    final card = _withFrontFaceFields(record);
    final imageUris = _objectField(card, 'image_uris');
    final legalities = _objectField(card, 'legalities');
    final prices = _objectField(card, 'prices');
    final relatedUris = _objectField(card, 'related_uris');
    final purchaseUris = _objectField(card, 'purchase_uris');
    final allParts = _listField(card, 'all_parts');

    final colors = _stringListField(card, 'colors');
    final colorIdentity = _stringListField(card, 'color_identity');
    final producedMana = _stringListField(card, 'produced_mana');
    final keywords = _stringListField(card, 'keywords');
    final frameEffects = _stringListField(card, 'frame_effects');
    final artistIds = _stringListField(card, 'artist_ids');
    final multiverseIds = _dynamicListField(card, 'multiverse_ids');
    final cardFaces = _listField(card, 'card_faces');

    final hasCardFaces = cardFaces.isNotEmpty;
    final hasColorIndicator = card.containsKey('color_indicator');

    return ScryfallCardsCompanion.insert(
      scryfallId: _stringValue(card, 'id'),
      oracleId: Value(_stringField(card, 'oracle_id')),
      tcgplayerId: Value(_stringField(card, 'tcgplayer_id')),
      cardmarketId: Value(_stringField(card, 'cardmarket_id')),
      multiverseIdsJson: Value(_encodeJsonOrNull(multiverseIds)),

      layout: _stringValue(card, 'layout'),

      name: _stringValue(card, 'name'),
      printedName: Value<String?>(_stringField(card, 'printed_name')),
      flavorName: Value<String?>(_stringField(card, 'flavor_name')),

      setId: _stringValue(card, 'set_id'),
      setCode: _stringValue(card, 'set'),
      setName: _stringValue(card, 'set_name'),
      setType: _stringValue(card, 'set_type'),
      setUri: _stringValue(card, 'set_uri'),
      setSearchUri: _stringValue(card, 'set_search_uri'),
      scryfallSetUri: _stringValue(card, 'scryfall_set_uri'),

      collectorNumber: _stringValue(card, 'collector_number'),
      lang: _stringValue(card, 'lang'),
      rarity: _stringValue(card, 'rarity'),
      rarityValue: Value(_rarityValue(_stringValue(card, 'rarity'))),
      releasedAt: _stringValue(card, 'released_at'),
      releasedAtYear: Value(
        DateTime.tryParse(_stringValue(card, 'released_at'))?.year ?? 0,
      ),

      scryfallUri: _stringValue(card, 'scryfall_uri'),
      uri: _stringValue(card, 'uri'),
      rulingsUri: _stringValue(card, 'rulings_uri'),
      printsSearchUri: _stringValue(card, 'prints_search_uri'),

      typeLine: _stringField(card, 'type_line') ?? '',
      printedTypeLine: Value<String?>(_stringField(card, 'printed_type_line')),
      manaCost: Value(_stringField(card, 'mana_cost')),
      oracleText: Value(_stringField(card, 'oracle_text')),
      printedText: Value<String?>(_stringField(card, 'printed_text')),
      flavorText: Value(_stringField(card, 'flavor_text')),

      colorsJson: Value(_encodeJsonOrNull(colors)),
      colorMask: _colorMask(colors),
      colorIdentityJson: Value(_encodeJsonOrNull(colorIdentity)),
      colorIdentityMask: _colorMask(colorIdentity),
      producedManaJson: Value(_encodeJsonOrNull(producedMana)),
      producedManaMask: _colorMask(producedMana),

      power: Value(_stringField(card, 'power')),
      toughness: Value(_stringField(card, 'toughness')),
      loyalty: Value(_stringField(card, 'loyalty')),
      defense: Value(_stringField(card, 'defense')),
      cmc: _doubleValue(card, 'cmc'),

      keywordsJson: Value(_encodeJsonOrNull(keywords)),
      hasCardFaces: Value(hasCardFaces),
      hasColorIndicator: Value(hasColorIndicator),
      borderColor: Value(_stringValue(card, 'border_color')),
      frame: Value(_stringValue(card, 'frame')),
      frameEffectsJson: Value(_encodeJsonOrNull(frameEffects)),
      securityStamp: Value(_stringField(card, 'security_stamp')),

      highresImage: Value(_boolValue(card, 'highres_image')),
      imageStatus: Value(_stringValue(card, 'image_status')),
      imageUpdatedAt: Value(_stringValue(card, 'image_updated_at')),
      imageSmall: Value(_stringField(imageUris, 'small')),
      imageNormal: Value(_stringField(imageUris, 'normal')),
      imageLarge: Value(_stringField(imageUris, 'large')),
      imagePng: Value(_stringField(imageUris, 'png')),
      imageArtCrop: Value(_stringField(imageUris, 'art_crop')),
      imageBorderCrop: Value(_stringField(imageUris, 'border_crop')),
      artist: Value(_stringValue(card, 'artist')),
      artistIdsJson: Value(_encodeJsonOrNull(artistIds)),
      illustrationId: Value(_stringField(card, 'illustration_id')),
      watermark: Value(_stringField(card, 'watermark')),

      fullArt: Value(_boolValue(card, 'full_art')),
      textless: Value(_boolValue(card, 'textless')),
      booster: Value(_boolValue(card, 'booster')),
      storySpotlight: Value(_boolValue(card, 'story_spotlight')),
      promo: Value(_boolValue(card, 'promo')),
      reprint: Value(_boolValue(card, 'reprint')),
      printRank: Value(_printRank(card, standardPrints)),
      variation: Value(_boolValue(card, 'variation')),
      reserved: Value(_boolValue(card, 'reserved')),
      gameChanger: Value(_boolValue(card, 'game_changer')),
      oversized: Value(_boolValue(card, 'oversized')),
      nonfoil: Value(_boolValue(card, 'nonfoil')),
      foil: Value(_boolValue(card, 'foil')),
      etched: Value(_containsString(card, 'finishes', 'etched')),
      glossy: Value(_containsString(card, 'finishes', 'glossy')),
      paper: Value(_containsString(card, 'games', 'paper')),

      legalStandard: Value(_stringField(legalities, 'standard')),
      legalFuture: Value(_stringField(legalities, 'future')),
      legalHistoric: Value(_stringField(legalities, 'historic')),
      legalTimeless: Value(_stringField(legalities, 'timeless')),
      legalGladiator: Value(_stringField(legalities, 'gladiator')),
      legalPioneer: Value(_stringField(legalities, 'pioneer')),
      legalModern: Value(_stringField(legalities, 'modern')),
      legalLegacy: Value(_stringField(legalities, 'legacy')),
      legalPauper: Value(_stringField(legalities, 'pauper')),
      legalVintage: Value(_stringField(legalities, 'vintage')),
      legalPenny: Value(_stringField(legalities, 'penny')),
      legalCommander: Value(_stringField(legalities, 'commander')),
      legalOathbreaker: Value(_stringField(legalities, 'oathbreaker')),
      legalStandardBrawl: Value(_stringField(legalities, 'standardbrawl')),
      legalBrawl: Value(_stringField(legalities, 'brawl')),
      legalCompetitiveBrawl: Value(
        _stringField(legalities, 'competitivebrawl'),
      ),
      legalAlchemy: Value(_stringField(legalities, 'alchemy')),
      legalPauperCommander: Value(_stringField(legalities, 'paupercommander')),
      legalDuel: Value(_stringField(legalities, 'duel')),
      legalOldSchool: Value(_stringField(legalities, 'oldschool')),
      legalPremodern: Value(_stringField(legalities, 'premodern')),
      legalPredh: Value(_stringField(legalities, 'predh')),
      legalTlr: Value(_stringField(legalities, 'tlr')),

      pricesUsd: Value(_stringField(prices, 'usd')),
      pricesUsdFoil: Value(_stringField(prices, 'usd_foil')),
      pricesUsdEtched: Value(_stringField(prices, 'usd_etched')),
      pricesEur: Value(_stringField(prices, 'eur')),
      pricesEurFoil: Value(_stringField(prices, 'eur_foil')),
      pricesTix: Value(_stringField(prices, 'tix')),

      relatedGathererUri: Value(_stringField(relatedUris, 'gatherer')),
      relatedTcgplayerInfiniteArticlesUri: Value(
        _stringField(relatedUris, 'tcgplayer_infinite_articles'),
      ),
      relatedTcgplayerInfiniteDecksUri: Value(
        _stringField(relatedUris, 'tcgplayer_infinite_decks'),
      ),
      relatedEdhrecUri: Value(_stringField(relatedUris, 'edhrec')),

      purchaseTcgplayerUri: Value(_stringField(purchaseUris, 'tcgplayer')),
      purchaseCardmarketUri: Value(_stringField(purchaseUris, 'cardmarket')),
      purchaseCardhoarderUri: Value(_stringField(purchaseUris, 'cardhoarder')),

      cardBackId: Value(_stringField(card, 'card_back_id')),
      allPartsJson: Value(_encodeJsonOrNull(allParts)),
    );
  }

  /// Map the faces of a [card] to a list of [ScryfallCardFacesCompanion] for database insertion.
  static List<ScryfallCardFacesCompanion> _mapFaces(Map<String, dynamic> card) {
    final cardFaces = _listField(card, 'card_faces');
    if (cardFaces.isEmpty) {
      return const <ScryfallCardFacesCompanion>[];
    }

    return [
      for (var index = 0; index < cardFaces.length; index++)
        if (cardFaces[index] is Map)
          _mapFace(
            cardId: _stringValue(card, 'id'),
            faceIndex: index,
            face: cardFaces[index].cast<String, dynamic>(),
          ),
    ];
  }

  /// Map a single [face] of a card to a [ScryfallCardFacesCompanion] for database insertion.
  static ScryfallCardFacesCompanion _mapFace({
    required String cardId,
    required int faceIndex,
    required Map<String, dynamic> face,
  }) {
    final imageUris = _objectField(face, 'image_uris');
    final colors = _stringListField(face, 'colors');
    final colorIndicator = _stringListField(face, 'color_indicator');

    return ScryfallCardFacesCompanion.insert(
      cardId: cardId,
      faceIndex: faceIndex,

      name: _stringValue(face, 'name'),
      printedName: Value<String?>(_stringField(face, 'printed_name')),
      flavorName: Value<String?>(_stringField(face, 'flavor_name')),

      manaCost: Value(_stringField(face, 'mana_cost')),
      typeLine: Value(_stringField(face, 'type_line')),
      printedTypeLine: Value<String?>(_stringField(face, 'printed_type_line')),
      oracleText: Value(_stringField(face, 'oracle_text')),
      printedText: Value<String?>(_stringField(face, 'printed_text')),
      flavorText: Value(_stringField(face, 'flavor_text')),

      colorsJson: Value(_encodeJsonOrNull(colors)),
      colorMask: _colorMask(colors),
      colorIndicatorJson: Value(_encodeJsonOrNull(colorIndicator)),
      colorIndicatorMask: _colorMask(colorIndicator),

      power: Value(_stringField(face, 'power')),
      toughness: Value(_stringField(face, 'toughness')),
      loyalty: Value(_stringField(face, 'loyalty')),
      defense: Value(_stringField(face, 'defense')),
      cmc: _doubleValue(face, 'cmc'),

      artist: Value(_stringField(face, 'artist')),
      artistId: Value(_stringField(face, 'artist_id')),
      illustrationId: Value(_stringField(face, 'illustration_id')),
      highresImage: Value(_boolValue(face, 'highres_image')),
      imageStatus: Value(_stringField(face, 'image_status')),
      imageSmall: Value(_stringField(imageUris, 'small')),
      imageNormal: Value(_stringField(imageUris, 'normal')),
      imageLarge: Value(_stringField(imageUris, 'large')),
      imagePng: Value(_stringField(imageUris, 'png')),
      imageArtCrop: Value(_stringField(imageUris, 'art_crop')),
      imageBorderCrop: Value(_stringField(imageUris, 'border_crop')),
      watermark: Value(_stringField(face, 'watermark')),
    );
  }

  // ==============================================================================
  // Parsing for art_tags and oracle_tags
  // ============================================================================

  /// Parse the bulk data of type [bulkDataType] (either 'art_tags' or 'oracle_tags') and store it in the database.
  Future<void> parseTagsBulkData(String bulkDataType) async {
    final bulkDataFilePath = await _downloadService.getBulkDataFilePath(
      bulkDataType,
    );
    final bulkDataFile = File(bulkDataFilePath);
    if (!await bulkDataFile.exists()) {
      throw StateError('Bulk data file not found: $bulkDataFilePath');
    }

    final tagType = bulkDataType == 'art_tags' ? 'illustration' : 'oracle';

    final streamRead = bulkDataFile.openRead();
    var stream = streamRead
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    if (bulkDataFile.path.endsWith('.gz')) {
      stream = streamRead
          .transform(gzip.decoder)
          .transform(utf8.decoder)
          .transform(const LineSplitter());
    }

    _progressController.add(
      ParserProgress(
        cardsParsed: 0,
        currentType: bulkDataType,
        isRunning: true,
      ),
    );

    final tags = <ScryfallTagsCompanion>[];
    await for (final line in stream) {
      final trimmedLine = line.trim();
      if (trimmedLine.isEmpty) {
        continue;
      }
      final decoded = json.decode(trimmedLine);
      if (decoded is! Map) {
        throw FormatException('Expected one JSON object per line');
      }
      final record = decoded.cast<String, dynamic>();
      tags.add(mapTag(record));
    }

    await _database.transaction(() async {
      await (_database.delete(
        _database.scryfallTags,
      )..where((t) => t.type.equals(tagType))).go();
      await _database.batch((batch) {
        for (final tag in tags) {
          batch.insert(_database.scryfallTags, tag, mode: InsertMode.insert);
        }
      });
    });

    _progressController.add(
      ParserProgress(
        cardsParsed: tags.length,
        currentType: bulkDataType,
        isRunning: true,
      ),
    );
  }

  /// Map a single [tag] to a [ScryfallTagsCompanion] for database insertion.
  static ScryfallTagsCompanion mapTag(Map<String, dynamic> tag) {
    return ScryfallTagsCompanion.insert(
      scryfallId: _stringValue(tag, 'id'),
      label: _stringValue(tag, 'label'),
      slug: _stringValue(tag, 'slug'),
      description: _stringField(tag, 'description') ?? '',
      type: _stringValue(tag, 'type'),
      parentIdsJson: _stringListField(tag, 'parent_ids'),
      childIdsJson: _stringListField(tag, 'child_ids'),
      aliasesJson: _stringListField(tag, 'aliases'),
      taggedJson: _taggedIdsField(tag),
    );
  }

  /// Extract the list of tagged IDs from a [tag] and return them as a list of strings.
  static List<String> _taggedIdsField(Map<String, dynamic> tag) {
    final taggings = _listField(tag, 'taggings');
    final ids = <String>[];
    for (final entry in taggings) {
      if (entry is Map) {
        final map = entry.cast<String, dynamic>();
        final id = map['oracle_id'] ?? map['illustration_id'];
        if (id != null) ids.add(id.toString());
      }
    }
    return ids;
  }

  // ==============================================================================
  // Parsing sets
  // ============================================================================

  /// Parse the sets data from Scryfall and store it in the database.
  Future<void> parseSetsData() async {
    final client = http.Client();
    try {
      final request = http.Request(
        'GET',
        Uri.parse('https://api.scryfall.com/sets'),
      );
      request.headers.addAll({
        'User-Agent': 'AetherVault/1.0',
        'Accept': 'application/json;q=0.9,*/*;q=0.8',
      });

      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw Exception('Failed to fetch sets data: ${response.statusCode}');
      }

      final responseBody = await response.stream.bytesToString();
      final decoded = json.decode(responseBody);
      if (decoded is! Map || !decoded.containsKey('data')) {
        throw FormatException('Invalid sets data format');
      }

      final sets = <ScryfallSetsCompanion>[];
      for (final setData in decoded['data']) {
        if (setData is Map) {
          final setRecord = setData.cast<String, dynamic>();
          sets.add(
            ScryfallSetsCompanion.insert(
              scryfallId: _stringValue(setRecord, 'id'),
              code: _stringValue(setRecord, 'code'),
              name: _stringValue(setRecord, 'name'),
              releasedAt: _stringValue(setRecord, 'released_at'),
              setType: _stringValue(setRecord, 'set_type'),
              cardCount: _doubleValue(setRecord, 'card_count').toInt(),
              parentSetCode: Value(_stringField(setRecord, 'parent_set_code')),
              blockCode: Value(_stringField(setRecord, 'block_code')),
              blockName: Value(_stringField(setRecord, 'block')),
              nonfoilOnly: _boolValue(setRecord, 'nonfoil_only'),
              foilOnly: _boolValue(setRecord, 'foil_only'),
              iconSvgUri: _stringValue(setRecord, 'icon_svg_uri'),
            ),
          );
        }
      }

      // Replace the old sets, otherwise parsing again fails on duplicates.
      await _database.transaction(() async {
        await _database.delete(_database.scryfallSets).go();
        await _database.batch((batch) {
          batch.insertAll(_database.scryfallSets, sets);
        });
      });
    } finally {
      client.close();
    }
  }

  // ==============================================================================
  // Helper functions
  // ============================================================================

  /// Get a nested object field from [source] by [key], returning it as a [Map<String, dynamic>] if it exists, or null otherwise.
  static Map<String, dynamic>? _objectField(
    Map<String, dynamic> source,
    String key,
  ) {
    final value = source[key];
    return value is Map ? value.cast<String, dynamic>() : null;
  }

  /// Get a list field from [source] by [key], returning it as a [List<dynamic>] if it exists, or an empty list otherwise.
  static List<dynamic> _listField(Map<String, dynamic> source, String key) {
    final value = source[key];
    return value is List ? value : const <dynamic>[];
  }

  /// Get a list field from [source] by [key], returning it as a [List<String>] if it exists, or an empty list otherwise.
  static List<String> _stringListField(
    Map<String, dynamic> source,
    String key,
  ) {
    return _listField(
      source,
      key,
    ).map((value) => value.toString()).toList(growable: false);
  }

  /// Get a list field from [source] by [key], returning it as a [List<String>] if it exists, or an empty list otherwise.
  static List<String> _dynamicListField(
    Map<String, dynamic> source,
    String key,
  ) {
    return _stringListField(source, key);
  }

  /// Get a string value from [source] by [key], throwing a [FormatException] if the key is missing.
  static String _stringValue(Map<String, dynamic> source, String key) {
    final value = source[key];
    if (value == null) {
      throw FormatException('Missing required Scryfall field: $key');
    }
    return value.toString();
  }

  /// Get a string value from [source] by [key], returning it as a nullable string if it exists, or null otherwise.
  static String? _stringField(Map<String, dynamic>? source, String key) {
    final value = source?[key];
    if (value == null) {
      return null;
    }
    return value.toString();
  }

  /// Get a double value from [source] by [key], returning it as a double if it exists, or 0.0 otherwise.
  static double _doubleValue(Map<String, dynamic> source, String key) {
    final value = source[key];
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      return double.tryParse(value) ?? 0.0;
    }
    return 0.0;
  }

  /// Get a boolean value from [source] by [key], returning it as a boolean if it exists, or false otherwise.
  static bool _boolValue(Map<String, dynamic> source, String key) {
    return source[key] == true;
  }

  /// Check if [source] contains [expected] in the list field specified by [key].
  static bool _containsString(
    Map<String, dynamic> source,
    String key,
    String expected,
  ) {
    final values = _stringListField(source, key);
    return values.contains(expected);
  }

  /// Convert a list of [colors] to a bitmask representation, where each color corresponds to a specific bit.
  static Value<int> _colorMask(List<String> colors) {
    var mask = 0;
    for (final color in colors) {
      switch (color.toLowerCase()) {
        case 'w':
          mask |= 1;
          break;
        case 'u':
          mask |= 2;
          break;
        case 'b':
          mask |= 4;
          break;
        case 'r':
          mask |= 8;
          break;
        case 'g':
          mask |= 16;
          break;
      }
    }
    return Value(mask);
  }

  /// Convert a rarity string to an integer value.
  static int _rarityValue(String rarity) {
    switch (rarity.toLowerCase()) {
      case 'common':
        return 1;
      case 'uncommon':
        return 2;
      case 'rare':
        return 3;
      case 'mythic':
        return 4;
      default:
        return 0;
    }
  }

  /// Encode a JSON object to a string, or return null if the [value] is null.
  static String? _encodeJsonOrNull(Object? value) {
    if (value == null) {
      return null;
    }
    return jsonEncode(value);
  }

  /// Dispose of the parser by closing the progress stream controller.
  void dispose() {
    _progressController.close();
  }
}
