import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:token_bar/app/theme.dart';
import 'package:token_bar/ui/widgets/provider_badge.dart';

void main() {
  Future<void> pumpBadges(WidgetTester tester, List<String> ids, {required ThemeData theme}) {
    return tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Row(children: [for (final id in ids) ProviderBadge(providerId: id, size: 32)]),
        ),
      ),
    );
  }

  for (final entry in {'light': AppTheme.light(), 'dark': AppTheme.dark()}.entries) {
    testWidgets('${entry.key}: the three official providers render SvgPictures', (tester) async {
      await pumpBadges(tester, const ['deepseek', 'moonshot', 'openrouter'], theme: entry.value);
      await tester.pump();

      expect(find.byType(SvgPicture), findsNWidgets(3));
    });

    testWidgets('${entry.key}: an unknown provider shows its initial', (tester) async {
      await pumpBadges(tester, const ['unknown-service'], theme: entry.value);
      await tester.pump();

      expect(find.byType(SvgPicture), findsNothing);
      expect(find.text('U'), findsOneWidget);
    });
  }

  testWidgets('bundled logos are recoloured as silhouettes', (tester) async {
    await pumpBadges(tester, const ['deepseek', 'moonshot', 'openrouter'], theme: AppTheme.light());
    await tester.pump();

    final svgs = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).toList();
    for (final svg in svgs) {
      expect(svg.colorFilter, isNotNull);
    }
  });
}
