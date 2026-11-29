import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart' as m_ui;
import 'package:provider/provider.dart';
import 'package:zeta/pages/space/components/mindmap_node_widget.dart';
import 'package:zeta/pages/space/models/mindmap.dart';
import 'package:zeta/pages/space/models/mindmap_node.dart';
import 'package:zeta/pages/space/providers/space_provider.dart';
import 'package:zeta/pages/space/services/mindmap_layout_engine.dart';
import 'package:zeta/providers/theme_provider.dart';

class _MockThemeProvider extends ChangeNotifier implements ThemeProvider {
  @override
  bool isDarkMode(BuildContext context) => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StatefulFakeSpaceProvider extends ChangeNotifier implements SpaceProvider {
  MindMap _map;
  String? _selectedNodeId;
  String? _editingNodeId;

  _StatefulFakeSpaceProvider(this._map);

  @override
  MindMap? get activeMindMap => _map;
  @override
  String? get selectedNodeId => _selectedNodeId;
  @override
  String? get editingNodeId => _editingNodeId;
  @override
  String? get draggedNodeId => null;
  @override
  String? get hoverTargetId => null;
  @override
  bool get isHoverReparent => false;
  @override
  bool get isHoverAbove => false;
  @override
  bool get isInvalidDrop => false;

  MindMapNode nodeById(String id) =>
      _map.nodes.firstWhere((n) => n.id == id);

  @override
  void selectNode(String? id) {
    _selectedNodeId = id;
    notifyListeners();
  }

  @override
  void toggleRevisionMode(String id) {
    _updateStyle(
      id,
      (s) => s.copyWith(revisionEnabled: !s.revisionEnabled),
    );
  }

  @override
  void incrementRevisionCount(String id) {
    _updateStyle(
      id,
      (s) => s.copyWith(
        revisionEnabled: true,
        revisionCount: s.revisionCount + 1,
      ),
    );
  }

  @override
  void decrementRevisionCount(String id) {
    _updateStyle(
      id,
      (s) => s.revisionCount > 0
          ? s.copyWith(revisionCount: s.revisionCount - 1)
          : s,
    );
  }

  @override
  void setRevisionTarget(String id, int target) {
    _updateStyle(
      id,
      (s) => s.copyWith(revisionTarget: target.clamp(1, 99)),
    );
  }

  void _updateStyle(
    String id,
    MindMapNodeStyle Function(MindMapNodeStyle style) updater,
  ) {
    final nodes = _map.nodes
        .map((n) => n.id == id ? n.copyWith(style: updater(n.style)) : n)
        .toList();
    _map = _map.copyWith(nodes: nodes);
    notifyListeners();
  }

  @override
  void toggleNodeCollapsed(String id) {}
  @override
  void toggleNodeChecked(String id) {}
  @override
  void toggleNodeCheckbox(String id) {}
  @override
  void startEditingNode(String id) {
    _editingNodeId = id;
    notifyListeners();
  }
  @override
  void stopEditingNode() {
    _editingNodeId = null;
    notifyListeners();
  }
  @override
  void updateNodeContent(String id, String content) {}
  @override
  void beginNodeResize() {}
  @override
  void updateNodeWidth(String id, double width) {}
  @override
  void startDragNode(String id) {}
  @override
  void endDragNode() {}
  @override
  void updateDragHover({
    required String? targetId,
    required bool isReparent,
    required bool isAbove,
  }) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget buildCanvasNodeHarness({
    required _StatefulFakeSpaceProvider provider,
    required String nodeId,
    Rect bounds = const Rect.fromLTWH(120, 120, 240, 56),
    bool hasChildren = false,
    int childCount = 0,
    bool isVertical = false,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SpaceProvider>.value(value: provider),
        ChangeNotifierProvider<ThemeProvider>(
          create: (_) => _MockThemeProvider(),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: const [
          m_ui.DefaultMaterialLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: const [Locale('en', 'US')],
        home: Scaffold(
          body: Consumer<SpaceProvider>(
            builder: (context, p, _) {
              final node = (p as _StatefulFakeSpaceProvider).nodeById(nodeId);
              return Stack(
                children: [
                  MindMapNodeWidget(
                    node: node,
                    bounds: bounds,
                    branchColor: const Color(0xFFC3CBFF),
                    hasChildren: hasChildren,
                    childCount: childCount,
                    isVertical: isVertical,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  group('MindMapNodeStyle revision model tests', () {
    test('defaults and JSON round-trip preserve revision fields', () {
      const defaults = MindMapNodeStyle();
      expect(defaults.revisionEnabled, isFalse);
      expect(defaults.revisionCount, equals(0));
      expect(defaults.revisionTarget, equals(5));
      expect(defaults.revisionProgress, equals(0.0));
      expect(defaults.isRevisionGoalMet, isFalse);

      final legacy = MindMapNodeStyle.fromJson(const {'hasCheckbox': true});
      expect(legacy.revisionEnabled, isFalse);
      expect(legacy.revisionCount, equals(0));
      expect(legacy.revisionTarget, equals(5));

      const active = MindMapNodeStyle(
        revisionEnabled: true,
        revisionCount: 3,
        revisionTarget: 5,
      );
      expect(active.revisionProgress, closeTo(0.6, 0.001));
      expect(active.isRevisionGoalMet, isFalse);

      final decoded = MindMapNodeStyle.fromJson(active.toJson());
      expect(decoded, equals(active));
    });

    test('fromJson clamps negative count and invalid target', () {
      final decoded = MindMapNodeStyle.fromJson(const {
        'revisionEnabled': true,
        'revisionCount': -3,
        'revisionTarget': 0,
      });
      expect(decoded.revisionCount, equals(0));
      expect(decoded.revisionTarget, equals(5));
    });
  });

  group('MindMapLayoutEngine revision sizing and dual-pill spacing', () {
    test('parent with revisionEnabled widens horizontal gap and edge start offset for dual pills', () {
      const revParentMap = MindMap(
        id: 'm2',
        title: 'Map 2',
        createdAtMs: 1,
        updatedAtMs: 1,
        nodes: [
          MindMapNode(
            id: 'root',
            parentId: null,
            orderIndex: 0,
            content: 'Root',
            style: MindMapNodeStyle(revisionEnabled: true, revisionCount: 1),
          ),
          MindMapNode(id: 'c1', parentId: 'root', orderIndex: 0, content: 'Child'),
        ],
      );

      final result = MindMapLayoutEngine.computeLayout(
        mindMap: revParentMap,
        defaultEdgeColor: Colors.blue,
      );
      final rootBounds = result.nodeBounds['root']!;
      final childBounds = result.nodeBounds['c1']!;
      final edge = result.edges.single;

      expect(
        childBounds.left - rootBounds.right,
        closeTo(MindMapLayoutEngine.levelGap + 42.0, 0.01),
      );
      expect(edge.startPoint.dx, closeTo(rootBounds.right + 84.0, 0.01));
    });
  });

  group('MindMapNodeWidget revision pill, card progress, and context menu', () {
    testWidgets('pill shows only + next to collapse pill, node omits icon x/y, and tap increments count', (tester) async {
      final provider = _StatefulFakeSpaceProvider(
        const MindMap(
          id: 'm',
          title: 'Study',
          createdAtMs: 1,
          updatedAtMs: 1,
          nodes: [
            MindMapNode(id: 'root', parentId: null, orderIndex: 0, content: 'Root'),
            MindMapNode(
              id: 'n1',
              parentId: 'root',
              orderIndex: 0,
              content: 'Cell Biology',
              style: MindMapNodeStyle(
                revisionEnabled: true,
                revisionCount: 2,
                revisionTarget: 5,
              ),
            ),
            MindMapNode(id: 'c1', parentId: 'n1', orderIndex: 0, content: 'Mitosis'),
          ],
        ),
      );

      await tester.pumpWidget(
        buildCanvasNodeHarness(
          provider: provider,
          nodeId: 'n1',
          hasChildren: true,
          childCount: 1,
        ),
      );
      await tester.pumpAndSettle();

      // Both collapse chevron and revision + pill are present; pill has no count text
      expect(find.byIcon(Symbols.chevron_left_rounded), findsOneWidget);
      expect(find.byIcon(Symbols.add_rounded), findsOneWidget);
      expect(find.text('2'), findsNothing);

      // Inside the node card there is no icon + x/y badge; progress uses fill sweep + bottom track
      expect(find.byIcon(Symbols.replay_rounded), findsNothing);
      expect(find.text('2/5'), findsNothing);
      expect(find.byType(FractionallySizedBox), findsWidgets);

      // Collapse pill is to the left of the revision + pill
      final collapseCenter = tester.getCenter(find.byIcon(Symbols.chevron_left_rounded));
      final revisionCenter = tester.getCenter(find.byIcon(Symbols.add_rounded));
      expect(revisionCenter.dx, greaterThan(collapseCenter.dx));

      // Tap the + pill to increment revision count
      await tester.tap(find.byIcon(Symbols.add_rounded));
      await tester.pumpAndSettle();

      expect(provider.nodeById('n1').style.revisionCount, equals(3));
    });

    testWidgets('context menu keeps quick action, removes duplicate checkbox entry, and opens Revision submenu', (tester) async {
      final provider = _StatefulFakeSpaceProvider(
        const MindMap(
          id: 'm',
          title: 'Study',
          createdAtMs: 1,
          updatedAtMs: 1,
          nodes: [
            MindMapNode(
              id: 'n1',
              parentId: 'root',
              orderIndex: 0,
              content: 'Organic Chem',
              style: MindMapNodeStyle(
                revisionEnabled: false,
                revisionCount: 0,
                revisionTarget: 5,
              ),
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        buildCanvasNodeHarness(provider: provider, nodeId: 'n1'),
      );
      await tester.pumpAndSettle();

      // Right-click (secondary tap) on the node card to open context menu
      final nodeCenter = tester.getCenter(find.text('Organic Chem'));
      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.addPointer(location: nodeCenter);
      addTearDown(gesture.removePointer);
      await gesture.down(nodeCenter);
      await gesture.up();
      await tester.pumpAndSettle();

      // Horizontal quick action row keeps Checkbox and Revision; duplicate checkbox entry is removed
      expect(find.text('Checkbox'), findsOneWidget);
      expect(find.text('Remove Checkbox'), findsNothing);
      expect(find.text('Add Checkbox'), findsNothing);
      expect(find.text('Revision'), findsNWidgets(2)); // quick action + submenu item

      // Open the Revision submenu entry (the second 'Revision' text)
      await tester.tap(find.text('Revision').last);
      await tester.pumpAndSettle();

      // Submenu shows Revision Mode toggle, Revisions count, and - / + steppers
      expect(find.text('Revision Mode'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      expect(find.text('Revisions'), findsOneWidget);
      expect(find.text('0/5'), findsOneWidget);

      // Enable revision mode from submenu
      await tester.tap(find.text('Revision Mode'));
      await tester.pumpAndSettle();
      expect(provider.nodeById('n1').style.revisionEnabled, isTrue);
      expect(find.text('On'), findsOneWidget);
      expect(find.text('Goal'), findsOneWidget);

      // Increase revision count via submenu + button
      await tester.tap(find.byTooltip('Increase revision count'));
      await tester.pumpAndSettle();
      expect(provider.nodeById('n1').style.revisionCount, equals(1));
      expect(find.text('1/5'), findsOneWidget);

      // Decrease revision count via submenu - button
      await tester.tap(find.byTooltip('Decrease revision count'));
      await tester.pumpAndSettle();
      expect(provider.nodeById('n1').style.revisionCount, equals(0));
      expect(find.text('0/5'), findsOneWidget);
    });
  });
}
