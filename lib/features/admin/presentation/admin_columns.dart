import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/admin_layout.dart';
import 'admin_frame.dart';

/// Ancho máximo de cada columna de un formulario o detalle en pantalla grande
/// (spec 020, RF-15).
const adminMaxColumnWidth = 600.0;

/// Separación entre las dos columnas de un formulario o detalle.
const _columnGap = 24.0;

/// Las columnas de tarjetas para un ancho [available]: en pantalla pequeña,
/// siempre una (spec 020, RF-2, RF-13).
int _cardColumns(BuildContext context, double available, double spacing) {
  if (!AdminLayout.of(context).isLarge) return 1;
  final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
  return adminColumns(available, textScale, spacing: spacing);
}

int _rowCount(int itemCount, int columns) =>
    (itemCount + columns - 1) ~/ columns;

/// La fila [row] de la rejilla: [columns] huecos del mismo ancho, con alturas
/// libres y alineados arriba (D-3). Los que sobran quedan vacíos.
Widget _cardRow(
  BuildContext context, {
  required int row,
  required int columns,
  required int itemCount,
  required IndexedWidgetBuilder itemBuilder,
  required double spacing,
}) {
  if (columns == 1) return itemBuilder(context, row);
  final first = row * columns;
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var slot = 0; slot < columns; slot++) ...[
        if (slot > 0) SizedBox(width: spacing),
        Expanded(
          child: first + slot < itemCount
              ? itemBuilder(context, first + slot)
              : const SizedBox(),
        ),
      ],
    ],
  );
}

/// Las tarjetas en las columnas que quepan, en orden de izquierda a derecha y
/// de arriba abajo (spec 020, RF-12 a RF-14). Para listas que ya se desplazan.
class AdminCardGrid extends StatelessWidget {
  const AdminCardGrid({super.key, required this.children, this.spacing = 12});

  final List<Widget> children;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _cardColumns(context, constraints.maxWidth, spacing);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var row = 0; row < _rowCount(children.length, columns); row++)
              Padding(
                padding: EdgeInsets.only(top: row > 0 ? spacing : 0),
                child: _cardRow(
                  context,
                  row: row,
                  columns: columns,
                  itemCount: children.length,
                  itemBuilder: (_, index) => children[index],
                  spacing: spacing,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// [AdminCardGrid] como sliver: construye las filas según se ven.
class SliverAdminCardGrid extends StatelessWidget {
  const SliverAdminCardGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.spacing = 12,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final columns = _cardColumns(
          context,
          constraints.crossAxisExtent,
          spacing,
        );
        return SliverList.separated(
          itemCount: _rowCount(itemCount, columns),
          separatorBuilder: (_, _) => SizedBox(height: spacing),
          itemBuilder: (context, row) => _cardRow(
            context,
            row: row,
            columns: columns,
            itemCount: itemCount,
            itemBuilder: itemBuilder,
            spacing: spacing,
          ),
        );
      },
    );
  }
}

/// Los grupos de un formulario o un detalle (spec 020, RF-15). En pantalla
/// pequeña, [first], [second] y [footer] seguidos, como en el móvil; en
/// pantalla grande, en dos columnas si caben y, si no, en una, sin pasar de
/// [adminMaxColumnWidth]. Los grupos conservan su estado al recolocarse
/// (RF-20).
class AdminTwoColumns extends StatefulWidget {
  const AdminTwoColumns({
    super.key,
    required this.first,
    required this.second,
    this.footer = const [],
    this.gap = 0,
  });

  final List<Widget> first;
  final List<Widget> second;

  /// Debajo de los dos grupos, a todo su ancho.
  final List<Widget> footer;

  /// El hueco entre [first] y [second] cuando van uno debajo del otro.
  final double gap;

  @override
  State<AdminTwoColumns> createState() => _AdminTwoColumnsState();
}

class _AdminTwoColumnsState extends State<AdminTwoColumns> {
  final _firstKey = GlobalKey();
  final _secondKey = GlobalKey();
  final _footerKey = GlobalKey();

  Widget _group(GlobalKey key, String name, List<Widget> children) =>
      KeyedSubtree(
        key: key,
        child: Column(
          key: ValueKey(name),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final layout = AdminLayout.of(context);
    final first = _group(_firstKey, 'admin-column-first', widget.first);
    final second = _group(_secondKey, 'admin-column-second', widget.second);
    final footer = KeyedSubtree(
      key: _footerKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: widget.footer,
      ),
    );

    if (!layout.twoColumns) {
      final stacked = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          first,
          SizedBox(height: widget.gap),
          second,
          footer,
        ],
      );
      if (!layout.isLarge) return stacked;
      return Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: adminMaxColumnWidth),
          child: stacked,
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(
          adminMaxColumnWidth,
          (constraints.maxWidth - _columnGap) / 2,
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: width, child: first),
                const SizedBox(width: _columnGap),
                SizedBox(width: width, child: second),
              ],
            ),
            SizedBox(width: width * 2 + _columnGap, child: footer),
          ],
        );
      },
    );
  }
}
