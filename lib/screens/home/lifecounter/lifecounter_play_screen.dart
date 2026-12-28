// ignore_for_file: use_build_context_synchronously

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:icons_flutter/icons_flutter.dart';

import '../../../services/localization_service.dart';
import 'package:multi_split_view/multi_split_view.dart';
import '../../../services/life_counter/lifecounter_model.dart';
import '../../../services/life_counter/lifecounter_controller.dart';
import 'widgets/hold_repeat_ink_well.dart';
import 'widgets/lifecounter_menu.dart';
import 'widgets/lifecounter_random.dart';
import 'widgets/player_panel.dart';
import '../../../theme/pixel_grid.dart';

class LifecounterPlayScreen extends StatefulWidget {
  const LifecounterPlayScreen({super.key, required this.controller});

  final LifecounterController controller;
  @override
  State<LifecounterPlayScreen> createState() => _LifecounterPlayScreenState();
}

class _LifecounterPlayScreenState extends State<LifecounterPlayScreen> {
  LifecounterGame? _game;
  bool _loading = true;
  int? _commanderDamageTargetIndex;
  bool _showManaBar = false;
  bool _showCounters = false;
  static const _manaBarHeight = 40.0;

  /// Distance of the resting menu button's center from the table corner.
  static const _menuInset = 28.0;
  final List<int> _manaCounts = List<int>.filled(6, 0);
  // commanderDamage persisted on `_currentGame.commanderDamage` as [source][target] -> [slot0, slot1?]

  @override
  void initState() {
    super.initState();
    _loadGame();
  }

  Future<void> _loadGame() async {
    final game = await widget.controller.loadGame();
    if (!mounted) return;

    if (game == null) {
      context.go('/lifecounter');
      return;
    }

    setState(() {
      _game = game;
      _loading = false;
    });
  }

  LifecounterGame get _currentGame => _game!;

  Future<void> _save() async {
    if (_game == null) return;
    _game!.normalizeCommanderDamageSlots();
    await widget.controller.saveGame(_game!);
  }

  void _changeLife(int index, int delta) {
    setState(() {
      _currentGame.currentLives[index] =
          (_currentGame.currentLives[index] + delta).clamp(-999, 9999);
    });
    _save();
  }

  void _changeTax(int index, int delta) {
    setState(() {
      _currentGame.commanderTax[index] =
          (_currentGame.commanderTax[index] + delta).clamp(0, 9999);
    });
    _save();
  }

  void _changePartnerTax(int index, int delta) {
    setState(() {
      _currentGame.partnerTax[index] = (_currentGame.partnerTax[index] + delta)
          .clamp(0, 9999);
    });
    _save();
  }

  void _changeCounter(int playerIndex, int counterIndex, int delta) {
    setState(() {
      _currentGame.playerCounters[playerIndex][counterIndex] =
          (_currentGame.playerCounters[playerIndex][counterIndex] + delta)
              .clamp(0, 9999);
    });
    _save();
  }

  void _resetPlayer(int index) {
    setState(() {
      _currentGame.currentLives[index] = _currentGame.startLife;
    });
    _save();
  }

  // Helper to build a configured PlayerPanel for index `i`.
  Widget _buildPlayer(int i, int quarterTurns) {
    return Padding(
      padding: const EdgeInsets.all(3.0 / 2),
      child: AspectRatio(
        aspectRatio: 3 / 2,
        child: PlayerPanel(
          index: i,
          life: _currentGame.currentLives[i],
          quarterTurns: quarterTurns,
          onIncrement: (d) => _changeLife(i, d),
          onReset: () => _resetPlayer(i),
          commanderTax: _currentGame.commanderTax[i],
          onTaxChange: (d) => _changeTax(i, d),
          partnerEnabled: _currentGame.partnerEnabled[i],
          onPartnerChanged: (v) {
            setState(() {
              _currentGame.partnerEnabled[i] = v;
              _currentGame.normalizeCommanderDamageSlots();
            });
            _save();
          },
          partnerTax: _currentGame.partnerTax[i],
          onPartnerTaxChange: (d) => _changePartnerTax(i, d),
          playerName: _currentGame.playerNames[i],
          panelColor: _currentGame.playerColors[i],
          counters: _currentGame.playerCounters[i],
          onCounterChange: (counterIndex, delta) =>
              _changeCounter(i, counterIndex, delta),
          showCounters: _showCounters,
          onCountersClosed: () => setState(() => _showCounters = false),
          isMonarch: _currentGame.monarchPlayerIndex == i,
          onMonarchPressed: () => _toggleMonarch(i),
          onPlayerNameChanged: (name) {
            setState(() {
              _currentGame.playerNames[i] = name;
            });
            _save();
          },
          onPanelColorChanged: (color) {
            setState(() {
              _currentGame.playerColors[i] = color;
            });
            _save();
          },
          onCommanderPressed: () => _toggleCommanderDamage(i),
          showCommanderOverlay: _commanderDamageTargetIndex != null,
          onCommanderOverlayTap: () => _clearCommanderDamage(),
          commanderDamageFromSource: _commanderDamageTargetIndex != null
              ? _getCommanderDamageValues(
                  i,
                  _commanderDamageTargetIndex!,
                  _currentGame.partnerEnabled[_commanderDamageTargetIndex!],
                )
              : null,
          isCommanderTarget:
              _commanderDamageTargetIndex != null &&
              _commanderDamageTargetIndex == i,
          onCommanderOverlayAdjust: (d, slot) {
            if (_commanderDamageTargetIndex == null) return;
            _applyCommanderDamage(i, _commanderDamageTargetIndex!, d, slot);
          },
          lost: _isPlayerLost(i),
        ),
      ),
    );
  }

  void _toggleCommanderDamage(int targetIndex) {
    setState(() {
      if (_commanderDamageTargetIndex == targetIndex) {
        _commanderDamageTargetIndex = null;
      } else {
        _commanderDamageTargetIndex = targetIndex;
      }
    });
  }

  void _clearCommanderDamage() {
    setState(() {
      _commanderDamageTargetIndex = null;
    });
  }

  void _toggleMonarch(int playerIndex) {
    setState(() {
      _currentGame.monarchPlayerIndex =
          _currentGame.monarchPlayerIndex == playerIndex ? null : playerIndex;
    });
    _save();
  }

  bool _isPlayerLost(int target) {
    if (target < 0 || target >= _currentGame.playerCount) return false;
    if (_currentGame.currentLives[target] <= 0) return true;
    for (var source = 0; source < _currentGame.playerCount; source++) {
      final slots = _currentGame.commanderDamage[source][target];
      for (final v in slots) {
        if (v >= 21) return true;
      }
    }
    return false;
  }

  /// Ensure all commanderDamage[source][target] slot lists match at least the expected number of slots for the target (1 or 2 depending on partnerEnabled).
  List<int> _getCommanderDamageValues(
    int source,
    int target,
    bool targetHasPartner,
  ) {
    if (source < 0 || source >= _currentGame.playerCount) {
      return targetHasPartner ? [0, 0] : [0];
    }
    if (target < 0 || target >= _currentGame.playerCount) {
      return targetHasPartner ? [0, 0] : [0];
    }
    final values = _currentGame.commanderDamage[source][target];
    if (values.isEmpty) return targetHasPartner ? [0, 0] : [0];
    if (targetHasPartner && values.length == 1) return [values[0], 0];
    return values;
  }

  /// Apply commander damage from [source] to [target] for the given [slot] (0 or 1), adjusting the target's life accordingly.
  void _applyCommanderDamage(int source, int target, int delta, int slot) {
    setState(() {
      // Ensure structure and slots are normalized via model
      _currentGame.normalizeCommanderDamageSlots();
      final list = _currentGame.commanderDamage[source][target];
      while (list.length <= slot) {
        list.add(0);
      }
      _currentGame.commanderDamage[source][target][slot] =
          (_currentGame.commanderDamage[source][target][slot] + delta).clamp(
            0,
            9999,
          );
      // Apply life change to the target: damage reduces life by delta (negative delta restores life)
      _currentGame.currentLives[target] =
          (_currentGame.currentLives[target] - delta).clamp(0, 9999);
    });
    _save();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _game == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.max,
              children: [
                // Animated mana bar that slides down
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: _showManaBar ? _manaBarHeight : 0.0,
                  curve: Curves.easeInOut,
                  child: ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: 1.0,
                      child: Container(
                        color: Theme.of(context).colorScheme.surface,
                        padding: const EdgeInsets.symmetric(horizontal: 2.0),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.start,
                            children: List<Widget>.generate(6, (i) {
                              final colors = [
                                Colors.grey.shade200,
                                Colors.blue,
                                Colors.black,
                                Colors.red,
                                Colors.green,
                                Colors.grey,
                              ];

                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4.0,
                                  vertical: 2.0,
                                ),
                                child: SizedBox(
                                  child: Material(
                                    color: colors[i],
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6.0),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 2.0,
                                        vertical: 2.0,
                                      ),
                                      child: Builder(
                                        builder: (ctx) {
                                          final textColor = (i == 0 || i == 5)
                                              ? Colors.black87
                                              : Colors.white;
                                          return SizedBox(
                                            width: 55,
                                            height: 32,
                                            child: Stack(
                                              children: [
                                                Positioned.fill(
                                                  child: Row(
                                                    children: [
                                                      Expanded(
                                                        child: InkWell(
                                                          onTap: () {
                                                            setState(() {
                                                              _manaCounts[i] =
                                                                  (_manaCounts[i] -
                                                                          1)
                                                                      .clamp(
                                                                        0,
                                                                        9999,
                                                                      );
                                                            });
                                                          },
                                                          onLongPress: () {
                                                            setState(() {
                                                              _manaCounts[i] =
                                                                  0;
                                                            });
                                                          },
                                                          child: Align(
                                                            alignment: Alignment
                                                                .centerLeft,
                                                            child: Padding(
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                    horizontal:
                                                                        0.0,
                                                                  ),
                                                              child: Icon(
                                                                Icons
                                                                    .remove_circle_outline,
                                                                size: 16,
                                                                color:
                                                                    textColor,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      Expanded(
                                                        child: HoldRepeatInkWell(
                                                          onTap: () {
                                                            setState(() {
                                                              _manaCounts[i] =
                                                                  (_manaCounts[i] +
                                                                          1)
                                                                      .clamp(
                                                                        0,
                                                                        9999,
                                                                      );
                                                            });
                                                          },
                                                          onLongPress: () {
                                                            setState(() {
                                                              _manaCounts[i] =
                                                                  _manaCounts[i] +
                                                                  5;
                                                            });
                                                          },
                                                          child: Align(
                                                            alignment: Alignment
                                                                .centerRight,
                                                            child: Padding(
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                    horizontal:
                                                                        0.0,
                                                                  ),
                                                              child: Icon(
                                                                Icons
                                                                    .add_circle_outline,
                                                                size: 16,
                                                                color:
                                                                    textColor,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                Center(
                                                  child: IgnorePointer(
                                                    child: Text(
                                                      '${_manaCounts[i]}',
                                                      style:
                                                          PixelGrid.of(
                                                            context,
                                                          ).label.copyWith(
                                                            color: textColor,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Builder(
                    builder: (ctx) {
                      final count = _currentGame.playerCount;
                      const double gap = 2.0;
                      return Padding(
                        padding: const EdgeInsets.all(gap),
                        child: _buildSeatLayout(count, _currentGame.seatLayout),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Positioned.fill(child: _buildTableMenu()),
        ],
      ),
    );
  }

  /// The menu button rests in the top left corner of the table (below the
  /// mana bar when it is open), and moves to the center of the table when
  /// opened. In every seat layout that corner holds an empty slot of the
  /// first player panel, so the button covers nothing there.
  Widget _buildTableMenu() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final padding = MediaQuery.paddingOf(context);
        final top = padding.top + (_showManaBar ? _manaBarHeight : 0);
        final bottom = constraints.maxHeight - padding.bottom;
        final centerX =
            padding.left +
            (constraints.maxWidth - padding.left - padding.right) / 2;

        return LifecounterMenu(
          anchor: Offset(padding.left + _menuInset, top + _menuInset),
          openCenter: Offset(centerX, (top + bottom) / 2),
          tooltip: appLocalizations.translate('lifecounter.menu'),
          items: _menuItems(),
        );
      },
    );
  }

  List<LifecounterMenuItem> _menuItems() {
    final loc = appLocalizations;
    return [
      LifecounterMenuItem(
        icon: Icons.arrow_back,
        label: loc.translate('back'),
        onPressed: () => context.go('/lifecounter'),
      ),
      LifecounterMenuItem(
        icon: Icons.refresh,
        label: loc.translate('lifecounter.resetGame'),
        onPressed: () => _confirmReset(),
      ),
      LifecounterMenuItem(
        icon: Icons.landscape_rounded,
        label: loc.translate('lifecounter.mana'),
        active: _showManaBar,
        onPressed: () => setState(() => _showManaBar = !_showManaBar),
      ),
      LifecounterMenuItem(
        icon: Icons.casino,
        label: loc.translate('lifecounter.random.title'),
        onPressed: () => showRandomPicker(
          context,
          maxPlayers: _currentGame.playerCount,
          playerNames: _currentGame.playerNames,
        ),
      ),
      LifecounterMenuItem(
        icon: MaterialCommunityIcons.counter,
        label: loc.translate('lifecounter.counters'),
        active: _showCounters,
        onPressed: () => setState(() => _showCounters = !_showCounters),
      ),
    ];
  }

  Widget _buildSeatLayout(int count, String layout) {
    switch ('$count:$layout') {
      case '1:option1':
        return Center(child: _buildPlayer(0, 1));
      case '2:option2':
        return _verticalPlayers([0, 1], 1);
      case '2:option1':
        return _verticalPlayersWithTurns([0, 1], [2, 0]);
      case '3:option2':
        return _horizontalSides(
          left: [0, 1],
          leftQuarter: 1,
          right: [2],
          rightQuarter: 3,
        );
      case '3:option1':
        return _verticalAreas(
          [
            (context) => _horizontalPlayersWithTurns([0, 1], [1, 3]),
            (context) => _buildPlayer(2, 0),
          ],
          flexes: [3, 2],
        );
      case '4:option2':
        return _verticalAreas(
          [
            (context) => _buildPlayer(0, 2),
            (context) => _horizontalPlayersWithTurns([1, 2], [1, 3]),
            (context) => _buildPlayer(3, 0),
          ],
          flexes: [2, 3, 2],
        );
      case '4:option1':
        return _horizontalSides(
          left: [0, 1],
          leftQuarter: 1,
          right: [2, 3],
          rightQuarter: 3,
        );
      case '5:option2':
        return _verticalAreas(
          [
            (context) => _horizontalSides(
              left: [0, 1],
              leftQuarter: 1,
              right: [2, 3],
              rightQuarter: 3,
            ),
            (context) => _buildPlayer(4, 0),
          ],
          flexes: [7, 3],
        );
      case '5:option1':
        return _horizontalSides(
          left: [0, 1, 2],
          leftQuarter: 1,
          right: [3, 4],
          rightQuarter: 3,
        );
      case '6:option1':
      default:
        return _horizontalSides(
          left: List<int>.generate((count / 2).ceil(), (i) => i),
          leftQuarter: 1,
          right: List<int>.generate(
            count - (count / 2).ceil(),
            (i) => (count / 2).ceil() + i,
          ),
          rightQuarter: 3,
        );
    }
  }

  Widget _verticalPlayers(List<int> indices, int quarterTurns) {
    return _verticalPlayersWithTurns(
      indices,
      List<int>.filled(indices.length, quarterTurns),
    );
  }

  Widget _verticalPlayersWithTurns(List<int> indices, List<int> turns) {
    return _verticalAreas(
      List<WidgetBuilder>.generate(
        indices.length,
        (index) =>
            (context) => _buildPlayer(indices[index], turns[index]),
      ),
    );
  }

  Widget _verticalAreas(List<WidgetBuilder> builders, {List<int>? flexes}) {
    return MultiSplitView(
      axis: Axis.vertical,
      initialAreas: builders
          .asMap()
          .entries
          .map(
            (entry) => Area(
              flex: flexes == null ? null : flexes[entry.key].toDouble(),
              builder: (context, area) => entry.value(context),
            ),
          )
          .toList(),
    );
  }

  Widget _horizontalPlayersWithTurns(List<int> indices, List<int> turns) {
    return MultiSplitView(
      axis: Axis.horizontal,
      initialAreas: List<Area>.generate(
        indices.length,
        (index) => Area(
          builder: (context, area) =>
              _buildPlayer(indices[index], turns[index]),
        ),
      ),
    );
  }

  Widget _horizontalSides({
    required List<int> left,
    required int leftQuarter,
    required List<int> right,
    required int rightQuarter,
  }) {
    return MultiSplitView(
      axis: Axis.horizontal,
      initialAreas: [
        Area(builder: (context, area) => _verticalPlayers(left, leftQuarter)),
        Area(builder: (context, area) => _verticalPlayers(right, rightQuarter)),
      ],
    );
  }

  @override
  void dispose() {
    // Ensure latest state is persisted when leaving the screen.
    _save();
    super.dispose();
  }

  /// Reset the game state to initial values for all players.
  void _resetGame() {
    setState(() {
      for (var i = 0; i < _currentGame.playerCount; i++) {
        _currentGame.currentLives[i] = _currentGame.startLife;
        _currentGame.commanderTax[i] = 0;
        _currentGame.partnerTax[i] = 0;
        for (var s = 0; s < _currentGame.playerCount; s++) {
          _currentGame.commanderDamage[s][i] = List<int>.filled(
            _currentGame.partnerEnabled[i] ? 2 : 1,
            0,
          );
        }
      }
    });
    _save();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          appLocalizations.translate('lifecounter.gameReset') !=
                  'lifecounter.gameReset'
              ? appLocalizations.translate('lifecounter.gameReset')
              : 'Game reset',
        ),
      ),
    );
  }

  /// Show a confirmation dialog before resetting the game state.
  Future<void> _confirmReset() async {
    final loc = appLocalizations;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          loc.translate('lifecounter.resetGame') != 'lifecounter.resetGame'
              ? loc.translate('lifecounter.resetGame')
              : 'Reset game',
        ),
        content: Text(
          loc.translate('lifecounter.resetConfirm') !=
                  'lifecounter.resetConfirm'
              ? loc.translate('lifecounter.resetConfirm')
              : 'Are you sure you want to reset all players to start life?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              loc.translate('cancel') != 'cancel'
                  ? loc.translate('cancel')
                  : 'Cancel',
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              loc.translate('confirm') != 'confirm'
                  ? loc.translate('confirm')
                  : 'Reset',
            ),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (ok == true) {
      _resetGame();
    }
  }
}
